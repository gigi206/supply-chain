#!/usr/bin/env bash
# Banc du chapitre C13 (ordre d'arrivée des téléchargements). Avec réseau. Pour chaque cas, N passages de closure fetch et N de
# l'oracle (fermer.py gelé, par oracle_cache.py, cache vide), chacun dans une sortie neuve ; puis, par outil, le nombre de sorties
# distinctes : code, empreinte de chaque fichier de deps/, liste des fichiers (chemin, adresse, purls) et des refus du JSON de sortie
# (closure.json ; fermeture.json de l'oracle), et bom.json entier.
#   doublon-url : deux artefacts generic par adresse, même filename « x.bin », contenus différents (is-number 7.0.0 et
#                 ant-launcher 1.10.14) ;
#   meme-contenu : deux artefacts generic, même filename « x.bin », même archive is-number 7.0.0 servie par deux hôtes relus
#                 (registry.npmjs.org et registry.yarnpkg.com), même empreinte ;
#   doublon : le même artefact (même adresse, même empreinte, même filename) écrit deux fois.
# Usage : bash c13_ordre.sh <binaire closure> <N> <dossier de travail neuf>
set -u
B=$1; N=$2; W=$3
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/cache-vide"
NU=https://registry.npmjs.org/is-number/-/is-number-7.0.0.tgz
YU=https://registry.yarnpkg.com/is-number/-/is-number-7.0.0.tgz
NS=7b75c1057198cf97696909a9bee176c9c5e9bcb5b03bf3ecef2f484defadd51e
AU=https://repo1.maven.org/maven2/org/apache/ant/ant-launcher/1.10.14/ant-launcher-1.10.14.jar
AS=f0909725a7a24e393888f3fbb558347abf506ce2f7ebc581ff26331b94d951a5
verrou() {  # $1 cas, puis paires adresse empreinte
  c=$1; shift; mkdir -p "$W/$c"
  printf 'metadata:\n  version: "1.0"\nartifacts:\n' > "$W/$c/artifacts.lock.yaml"
  while [ $# -gt 0 ]; do
    printf '  - download_url: %s\n    filename: x.bin\n    checksum: "sha256:%s"\n' "$1" "$2" >> "$W/$c/artifacts.lock.yaml"; shift 2
  done
  (cd "$W/$c" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
    git -c user.name=banc -c user.email=banc@example.org commit -q -m p)
}
verrou doublon-url "$NU" "$NS" "$AU" "$AS"
verrou meme-contenu "$NU" "$NS" "$YU" "$NS"
verrou doublon "$NU" "$NS" "$NU" "$NS"
empreinte() {  # $1 sortie, $2 code : une ligne qui résume la sortie
  python3 -I - "$1" "$2" <<'PY'
import hashlib, json, os, pathlib, sys
o, code = pathlib.Path(sys.argv[1]), sys.argv[2]
deps = sorted((str(p.relative_to(o)), hashlib.sha256(p.read_bytes()).hexdigest()[:12]) for p in (o / "deps").rglob("*") if p.is_file()) if (o / "deps").is_dir() else []
j = o / "closure.json" if (o / "closure.json").exists() else o / "fermeture.json"
d = json.loads(j.read_text()) if j.exists() else {}
fs = [(x.get("path", x.get("chemin")), x.get("url"), x.get("purls")) for x in d.get("files", d.get("fichiers", []))]
rs = d.get("refused", d.get("refus", []))
bom = hashlib.sha256((o / "bom.json").read_bytes()).hexdigest()[:12] if (o / "bom.json").exists() else "-"
print(json.dumps({"code": code, "deps": deps, "fichiers": fs, "refus": rs, "bom": bom}, ensure_ascii=False, sort_keys=True))
PY
}
for c in doublon-url meme-contenu doublon; do
  echo "== $c"
  for i in $(seq 1 "$N"); do
    "$B" fetch "$W/$c" "$W/out-$c-closure-$i" '[{"type": "generic"}]' > "$W/$c-closure-$i.log" 2>&1
    empreinte "$W/out-$c-closure-$i" $? >> "$W/$c-closure.sorties"
    python3 -I "$BANC/oracle_cache.py" "$W/cache-vide" "$W/$c" "$W/out-$c-oracle-$i" '[{"type": "generic"}]' > "$W/$c-oracle-$i.log" 2>&1
    empreinte "$W/out-$c-oracle-$i" $? >> "$W/$c-oracle.sorties"
  done
  for outil in closure oracle; do
    echo "$outil : $(sort -u "$W/$c-$outil.sorties" | wc -l) sortie(s) distincte(s) sur $N passages"
    sort "$W/$c-$outil.sorties" | uniq -c | sed 's/^ */   /'
  done
done
