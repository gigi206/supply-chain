#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon P, étape sec : contrôles sur l'hôte avant toute signature (UP-1 à UP-6, resultats/u24-p-predictions.md).
# Ni réseau, ni clé, ni cluster, ni Zot. Accord : celui du 18/11 (lancements locaux). Écrit : le journal, et le dossier de travail
# ~/.cache/supply-chain-poc/16/u24-p-sec (effacé à la fin, même en échec).
# Les lignes PACKAGING PRÉDIT et FERMETURE PRÉDITE seront lues par les étapes suivantes.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-p-sec.sh
set -euo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C=$HOME/.cache/supply-chain-poc
T=$C/16/u24-p-sec
J=$R/resultats/u24-p-sec.log
REG=sc-stockage.poc.test:5000
PKG=$R/ubuntu2404/packaging
PKG07=poc/bricks/07d-deb-go126/packaging
PI=$R/ubuntu2404/pipelines/prefetch-deb-sample-app.yaml
PI12=$R/debian12/pipelines/prefetch-deb-sample-app.yaml
PIB=$R/ubuntu2404/racine-debian13/pipelines/builder-sbuild.yaml
OUT=$R/u24-p-outils.py
FG=poc/bricks/07d-deb-go126/fermeture-go.sh
RB=poc/bricks/07d-deb-go126/rejeu-bloc.sh
DG4=poc/bricks/07d-deb-go126/deb-go-4.sh
JB=$R/resultats/u24-r13-b-build.log
INDEX12=main/binary-amd64/Packages.xz,main/i18n/Translation-en.xz
INDEX=main/binary-amd64/Packages.xz,universe/binary-amd64/Packages.xz
IR=$C/16/u24/noble/InRelease
IRS=$C/16/u24/noble-security/InRelease
for x in "$J" "$T"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
ECARTS=0
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }
param() { N=$2 M=$3 yq '.spec.tasks[] | select(.name == strenv(N)) | .params[] | select(.name == strenv(M)) | .value' "$1"; }
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
fichiers_pkg() { (cd "$1" && { find debian -type f; echo verrou-deb.txt; } | sort); }
pousser_pkg() { # dossier cible : digest ; commande de pousser() de deb-go-4.sh, dans un layout local
  local d=$1 f=() x
  while IFS= read -r x; do f+=("$x:$TYPE_PKG.file"); done < <(fichiers_pkg "$d")
  (cd "$d" && oras push --oci-layout --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE_PKG" \
    --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$2" "${f[@]}")
}
plat='def p: paths(scalars) as $c | ($c | map(tostring) | join(".")) + "=" + (getpath($c) | tostring); p'
nettoyer() { [ ! -e "$HOME/.cache/supply-chain-poc/16/u24-p-sec" ] || find "$HOME/.cache/supply-chain-poc/16/u24-p-sec" -delete; echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/u24-p-sec" ] && echo non || echo oui)"; }
principal() {
  local f x d1 d2 n
  echo "# u24-p-sec.sh, $(date -u +%FT%TZ), HEAD $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16), outil $(sha "$OUT" | cut -c1-16)"
  attendu "arbre de travail propre hors 01-forgejo-sync" "$PROPRE" 0
  mkdir -p "$T/l" "$T/a" "$T/b"
  echo "## UP-1 packaging"
  attendu "fichiers" "$(fichiers_pkg "$PKG" | paste -sd' ')" "$(fichiers_pkg "$PKG07" | paste -sd' ')"
  attendu "fichiers différents de la 07d" "$(for f in $(fichiers_pkg "$PKG"); do cmp -s "$PKG/$f" "$PKG07/$f" || echo "$f"; done | paste -sd' ')" "debian/changelog debian/control debian/rules verrou-deb.txt"
  attendu "changelog : 07d à la suite de l'entrée neuve" "$(tail -c "$(stat -c %s "$PKG07/debian/changelog")" "$PKG/debian/changelog" | cmp -s - "$PKG07/debian/changelog" && echo égal || echo différent)" égal
  attendu "changelog : source, version, suite, date" "$(for x in Source Version Distribution Timestamp; do dpkg-parsechangelog -l "$PKG/debian/changelog" -S$x; done | paste -sd' ')" "sample-app 1.0.0-4~ubuntu2404u1 noble 1798374651"
  attendu "control : lignes retirées et ajoutées" "$(diff "$PKG07/debian/control" "$PKG/debian/control" | grep '^[<>]' | paste -sd'|')" "< Build-Depends: debhelper-compat (= 13), nodejs|> Build-Depends: debhelper-compat (= 13)"
  attendu "rules : lignes retirées et ajoutées, hors commentaires" "$(diff "$PKG07/debian/rules" "$PKG/debian/rules" | grep '^[<>]' | grep -v '^> #' | tr -d '\t' | paste -sd'|')" \
    "> export DPKG_DEB_COMPRESSOR_TYPE := xz|< cd web && node build.mjs|> cd web && /usr/local/bin/node build.mjs"
  attendu "verrou = celui de L2c" "$(cmp -s "$PKG/verrou-deb.txt" "$R/ubuntu2404/verrou-deb.txt" && echo égal || echo différent)" égal
  TYPE_PKG=$(sed -n 's/^TYPE=\(application\/[a-z0-9.-]*\) .*/\1/p' "$DG4")
  attendu "témoin : packaging de la 07d = PKGGO" "$(pousser_pkg "$PKG07" "$T/l/t:s")" "$(sed -n 's/^PKGGO=\(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$DG4")"
  d1=$(pousser_pkg "$PKG" "$T/l/a:s"); d2=$(pousser_pkg "$PKG" "$T/l/b:s")
  attendu "packaging noble : deux layouts, même digest" "$d2" "$d1"
  echo "PACKAGING PRÉDIT : $REG/entrees/sample-app/packaging-deb@$d1"
  echo "## UP-2 témoins de l'outil"
  attendu "fermeture de Debian 13" "$(python3 -I "$OUT" verrou "$T/m" "$T/c" "$PKG07/verrou-deb.txt" "$INDEX12" "trixie=$C/06/rejeu-entrees/s1-06/hote/InRelease")" "$(sed -n 's/^FERMETURE_ATTENDUE=\(sha256:[0-9a-f]\{64\}\)$/\1/p' "$RB")"
  attendu "fermeture de Debian 12" "$(python3 -I "$OUT" verrou "$T/m" "$T/c" "$R/debian12/verrou-deb.txt" "$INDEX12" "bookworm=$C/16/d12/bookworm/InRelease" "bookworm-security=$C/16/d12/bookworm-security/InRelease")" \
    "$(sed -n 's/^OK   P-18 IMAGE_DIGEST = FERMETURE PRÉDITE : \(sha256:[0-9a-f]\{64\}\)$/\1/p' "$R/resultats/d12-p-fermeture.log")"
  echo "## UP-3 fermeture noble"
  attendu "InRelease de noble et de noble-security = pipeline" "$(sha "$IR") $(sha "$IRS")" "$(param "$PI" prefetch-noble inrelease) $(param "$PI" prefetch-noble inrelease-securite)"
  d1=$(python3 -I "$OUT" verrou "$T/noble.json" "$T/noble.c" "$PKG/verrou-deb.txt" "$INDEX" "noble=$IR" "noble-security=$IRS")
  attendu "digest calculé" "$d1" sha256:b150110fbbf6b81fd50c63eb3d41c26e8547e53177b3a1aa64df8f59d43c2550
  attendu "couches, octets, octets distincts" "$(awk '{n++; s += $3; if (!v[$2]++) d += $3} END {print n, s, d}' "$T/noble.c")" "162 157642449 138605033"
  attendu "paquets et octets sous pool/main ; autres" "$(awk '$1 ~ /^miroir\/pool\/main\/.*\.deb$/ {n++; s += $3; next} $1 !~ /^miroir\/dists\// {a++} END {print n, s, a + 0}' "$T/noble.c")" "152 119185640 0"
  attendu "ordre du calcul = LC_ALL=C" "$(cut -d' ' -f1 "$T/noble.c" | sort -c 2>&1 && echo trié)" trié
  echo "FERMETURE PRÉDITE : $REG/builds/fermetures/sample-app-ubuntu2404@$d1"
  echo "## UP-4 index : calcul contre le journal de prefetch-noble à B"
  attendu "quatre index (suite, chemin, sha256, octets)" "$(sed -n 's/^miroir\/dists\///p' "$T/noble.c" | grep 'Packages.xz ' | sort | paste -sd'|')" \
    "$(sed -n 's/^.*index \(noble[^ ]*\) : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets (InRelease).*/\1 \2 \3/p' "$JB" | sort -u | paste -sd'|')"
  echo "## UP-5 pipeline"
  attendu "tâches" "$(yq '.spec.tasks[].name' "$PI" | paste -sd' ') ; publier après $(yq '.spec.tasks[1].runAfter[]' "$PI" | paste -sd' ')" "prefetch-noble publier ; publier après prefetch-noble"
  for x in instantane inrelease instantane-securite inrelease-securite ca-sha256; do attendu "$x = pipeline du constructeur" "$(param "$PI" prefetch-noble "$x")" "$(param "$PIB" prefetch-noble "$x")"; done
  attendu "bundle de prefetch-noble = pipeline du constructeur" "$(bref "$PI" prefetch-noble)" "$(bref "$PIB" prefetch-noble)"
  attendu "bundle de publier = pipeline de Debian 12" "$(bref "$PI" publier)" "$(bref "$PI12" publier)"
  attendu "dépôt" "$(param "$PI" publier depot)" "$REG/builds/fermetures/sample-app-ubuntu2404"
  attendu "liste = colonnes 4 à 6 du verrou" "$(param "$PI" prefetch-noble liste | grep . | cmp -s - <(awk '!/^#/ && NF {print $4, $5, $6}' "$PKG/verrou-deb.txt") && echo égale || echo différente)" égale
  attendu "sélecteur de la politique 443" "$(yq '.spec.endpointSelector.matchLabels | to_entries | map(.key + "=" + .value) | join(" ")' "$R/ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml")" "tekton.dev/task=prefetch-deb tekton.dev/pipelineTask=prefetch-noble"
  attendu "mentions de Debian (snapshot, bookworm, deb12)" "$(grep -cE 'snapshot\.debian|bookworm|deb12' "$PI" || true)" 0
  echo "## UP-6 PipelineRun rendu par pr_json de fermeture-go.sh (bundle provisoire, digest nul)"
  python3 -I - "$FG" "$T/pr_json.sh" << 'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:n.index('\n}\n', i) + 3])
PY
  n=$REG/tekton/pipelines/prefetch-deb-sample-app@sha256:$(printf '0%.0s' {1..64})
  # shellcheck disable=SC1091
  for x in a:p-16-u24-fermeture-1:"$n" b:p-16-d12-fermeture-1:"${n/%0/1}"; do
    ( D=$T/${x%%:*}; x=${x#*:}; echo "${x#*:}" > "$D/pipeline.ref"; . "$T/pr_json.sh"; T=$D NS=builds pr_json "${x%%:*}" )
  done
  jq -r "$plat" "$T/a/pr-p-16-u24-fermeture-1.json" | sort > "$T/a/plat"; jq -r "$plat" "$T/b/pr-p-16-d12-fermeture-1.json" | sort > "$T/b/plat"
  attendu "chemins différents du rendu de Debian 12" "$(comm -3 "$T/a/plat" "$T/b/plat" | tr -d '\t' | cut -d= -f1 | sort -u | paste -sd' ')" "metadata.name spec.pipelineRef.params.0.value"
  echo "ni réseau, ni clé, ni cluster, ni Zot dans cette étape"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] && echo "# fin de l'étape sec : $(date -u +%FT%TZ)"
}
PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
exit "${PIPESTATUS[0]}"
