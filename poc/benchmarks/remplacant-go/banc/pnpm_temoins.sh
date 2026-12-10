#!/usr/bin/env bash
# Témoins du chapitre pnpm par le vrai pnpm (cadrage-pnpm-binaire.md, « Prédictions du rejeu complet » et additifs, écrits avant le
# code). Projet de banc P : une seule dépendance, is-number 7.0.0 en archive locale (tarball: file:vendor/…, archive du scénario
# pnpm_e2e_v10 de Hermeto) ; pnpm tourne sans réseau (unshare -rn) sauf PT14 et PT15 (mandataire de banc en mode amont).
#   PT0 base (code 0, une clé) ; PT1 cale de mise ; PT2 patchedDependencies ; PT3 configDependencies ; PT4 entrée git ; PT5 tarball
#   distant ; PT6 archive locale hors du paquet ; PT7 canaris .pnpmfile.cjs et preinstall ; PT8 .npmrc à port mort (strace) ;
#   PT9 parent à pnpm-workspace.yaml ; PT10 overrides gardé, accordé au verrou ; PT11 pnpm de banc qui altère un fichier du magasin
#   après le vrai pnpm ; PT12 index.db altéré après closure fetch (closure env) ; PT13 index.db-wal ajouté (closure env) ;
#   PT14 paquet optionnel altéré (pnpm-ni, archive de @esbuild/linux-s390x altérée) ; PT15 projet épinglé (pnpm-defu) : aucune
#   demande /pnpm/-/ ; PT16 SSL_CERT_FILE sur la seule autorité du banc, sans mandataire (pnpm-defu, réseau) : refus.
# Usage : bash pnpm_temoins.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
TGZ=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/pnpm/scenarios/pnpm_e2e_v10/in/is-number-7.0.0.tgz
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$B" | cut -c1-16) ; pnpm $(sha256sum "$PN/pnpm" | cut -c1-16)"
bash "$BANC/ac_banc.sh" "$W/tls"
PQ='[{"type": "pnpm"}]'

# projet P : $1 dossier, $2 forme (file | git | distant), $3 chemin de l'archive depuis le paquet (défaut vendor/is-number-7.0.0.tgz)
projet() {
  python3 -I - "$1" "$TGZ" "$2" "${3:-vendor/is-number-7.0.0.tgz}" <<'PY'
import base64, hashlib, json, os, shutil, sys
d, tgz, forme, chemin = sys.argv[1:5]
os.makedirs(d, exist_ok=True)
b = open(tgz, "rb").read()
sri = "sha512-" + base64.b64encode(hashlib.sha512(b).digest()).decode()
if forme == "file":
    a = os.path.normpath(os.path.join(d, chemin)); os.makedirs(os.path.dirname(a), exist_ok=True); shutil.copy(tgz, a)
    spec, res = "file:" + chemin, f"{{integrity: {sri}, tarball: file:{chemin}}}"
elif forme == "git":
    spec = "git+https://example.invalid/is-number.git#" + "0" * 40
    res = "{type: git, repo: 'https://example.invalid/is-number.git', commit: " + "0" * 40 + "}"
else:
    spec = "https://example.invalid/is-number-7.0.0.tgz"
    res = f"{{integrity: {sri}, tarball: '{spec}'}}"
kq = f"'is-number@{spec}'" if "#" in spec else f"is-number@{spec}"
q = f"'{spec}'" if "#" in spec else spec  # un « # » dans un scalaire nu est refusé par le lecteur YAML strict : guillemets
open(os.path.join(d, "package.json"), "w").write(json.dumps({"name": "p", "version": "1.0.0", "dependencies": {"is-number": spec}}, indent=2) + "\n")
open(os.path.join(d, "pnpm-lock.yaml"), "w").write(f"""lockfileVersion: '9.0'

settings:
  autoInstallPeers: true
  excludeLinksFromLockfile: false

importers:

  .:
    dependencies:
      is-number:
        specifier: {q}
        version: {q}

packages:

  {kq}:
    resolution: {res}
    version: 7.0.0
    engines: {{node: '>=0.12.0'}}

snapshots:

  {kq}: {{}}
""")
PY
}
# fetch : $1 nom, $2 source, $3 liste de paquets, puis des variables ; HORS=1 : unshare -rn ; STRACE=1 : strace -f (connect, openat) ;
# OPT : options de closure fetch
fetch() {
  local n=$1 s=$2 p=$3; shift 3
  local e=(env -i "HOME=$W/$n.maison" "PATH=$PN:/usr/bin:/bin" "$@")
  local x=(); [ "${STRACE:-0}" = 1 ] && x=(strace -f -e trace=connect,openat -o "$W/$n.strace")
  mkdir -p "$W/$n.maison"
  if [ "${HORS:-0}" = 1 ]; then unshare -rn "${x[@]}" "${e[@]}" "$B" fetch "$s" "$W/$n.out" "$p" ${OPT:-} > "$W/$n.log" 2>&1
  else "${x[@]}" "${e[@]}" "$B" fetch "$s" "$W/$n.out" "$p" ${OPT:-} > "$W/$n.log" 2>&1; fi
}
refus() {  # $1 témoin, $2 nom du cas, $3 code, $4 motif attendu
  local m; m=$(grep -m1 -oE "$4.{0,60}" "$W/$2.log" | sed "s#$W#<W>#g; s#$HOME#~#g")
  if [ "$3" != 0 ] && [ -n "$m" ] && [ ! -e "$W/$2.out/deps/pnpm" ]; then echo "$1 OK : refus (code $3) : $m"
  else echo "$1 KO : code $3 ; attendu « $4 » ; $(grep -m1 -iE 'refus|error' "$W/$2.log" | cut -c1-200)"; fi
}
cles() { python3 -I -c 'import sqlite3,sys; c=sqlite3.connect(f"file:{sys.argv[1]}?mode=ro&immutable=1", uri=True); print(c.execute("select count(*) from package_index").fetchone()[0])' "$1" 2>/dev/null || echo "-"; }

# PT0 base
projet "$W/P" file; HORS=1 fetch PT0 "$W/P" "$PQ"; r=$?
[ $r = 0 ] && echo "PT0 OK base : code 0 ; clés de l'index $(cles "$W/PT0.out/deps/pnpm/store/v11/index.db") ; fichiers du magasin $(find "$W/PT0.out/deps/pnpm/store" -type f | wc -l)" || echo "PT0 KO base : code $r ; $(tail -2 "$W/PT0.log" | tr '\n' ' ' | cut -c1-200)"
# PT1 cale de mise
HORS=1 fetch PT1 "$W/P" "$PQ" "CLOSURE_PNPM=$HOME/.local/share/mise/shims/pnpm"; refus PT1 PT1 $? "which is not a pnpm binary"
# PT2, PT3
for x in PT2:patchedDependencies:"patchedDependencies:\n  is-number@7.0.0: patches/is-number.patch\n" PT3:configDependencies:"configDependencies:\n  canari: 1.0.0+sha512-AAAA\n"; do
  IFS=: read -r t k y <<< "$x"; cp -r "$W/P" "$W/$t-src"; printf "packages: []\n$y" > "$W/$t-src/pnpm-workspace.yaml"
  HORS=1 fetch "$t" "$W/$t-src" "$PQ"; refus "$t" "$t" $? "$k is refused"
done
# PT4, PT5
projet "$W/PT4-src" git; HORS=1 fetch PT4 "$W/PT4-src" "$PQ"; refus PT4 PT4 $? "git and remote tarball entries"
projet "$W/PT5-src" distant; HORS=1 fetch PT5 "$W/PT5-src" "$PQ"; refus PT5 PT5 $? "git and remote tarball entries"
# PT6 : paquet app, archive dans la racine mais hors du paquet
mkdir -p "$W/PT6-src"; projet "$W/PT6-src/app" file ../vendor/is-number-7.0.0.tgz
HORS=1 fetch PT6 "$W/PT6-src" '[{"type": "pnpm", "path": "app"}]'; refus PT6 PT6 $? "outside the package"
# PT7 canaris
cp -r "$W/P" "$W/PT7-src"; C=$W/canaris; mkdir -p "$C"
printf "require('fs').writeFileSync('%s/pnpmfile', 'x'); module.exports = {};\n" "$C" > "$W/PT7-src/.pnpmfile.cjs"
python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); p["scripts"]={"preinstall": "touch " + sys.argv[2] + "/preinstall"}; json.dump(p, open(sys.argv[1],"w"), indent=2)' "$W/PT7-src/package.json" "$C"
HORS=1 fetch PT7 "$W/PT7-src" "$PQ"; r=$?
[ $r = 0 ] && [ -z "$(ls -A "$C")" ] && echo "PT7 OK canaris : code 0 ; canaris écrits : 0" || echo "PT7 KO canaris : code $r ; canaris : $(ls -A "$C" | tr '\n' ' ')"
# PT8 .npmrc à port mort
cp -r "$W/P" "$W/PT8-src"; printf 'registry=http://127.0.0.1:9/\nstore-dir=%s/canari-store\n' "$W" > "$W/PT8-src/.npmrc"
HORS=1 STRACE=1 fetch PT8 "$W/PT8-src" "$PQ"; r=$?
lus=$(grep -E 'openat\(.*tmp-pnpm/[0-9]+/src/\.npmrc"' "$W/PT8.strace" | grep -vc ENOENT)
[ $r = 0 ] && [ "$(grep -c 'htons(9)' "$W/PT8.strace")" = 0 ] && [ "$lus" = 0 ] && [ ! -e "$W/canari-store" ] && echo "PT8 OK .npmrc : code 0 ; connexions au port 9 : 0 ; .npmrc de la copie ouvert : 0 (cherché : $(grep -cE 'openat\(.*tmp-pnpm/[0-9]+/src/\.npmrc"' "$W/PT8.strace"), ENOENT) ; store-dir canari : absent" \
  || echo "PT8 KO .npmrc : code $r ; port 9 : $(grep -c 'htons(9)' "$W/PT8.strace") ; ouvert : $lus ; canari-store : $([ -e "$W/canari-store" ] && echo présent || echo absent)"
# PT9 parent à pnpm-workspace.yaml (PB-P3)
mkdir -p "$W/PT9-parent"; printf "packages:\n  - '**'\n" > "$W/PT9-parent/pnpm-workspace.yaml"; cp -r "$W/P" "$W/PT9-parent/p"
HORS=1 fetch PT9 "$W/PT9-parent/p" "$PQ"; r=$?
[ $r = 0 ] && echo "PT9 OK parent à pnpm-workspace.yaml : code 0" || echo "PT9 KO parent : code $r ; $(grep -m1 -iE 'refus|error' "$W/PT9.log" | cut -c1-200)"
# PT10 overrides gardé : verrou écrit par le vrai pnpm hors réseau
cp -r "$W/P" "$W/PT10-src"; rm "$W/PT10-src/pnpm-lock.yaml"; printf "packages: []\noverrides:\n  canari-absent: 1.0.0\n" > "$W/PT10-src/pnpm-workspace.yaml"
mkdir -p "$W/PT10-gen"/{home,x}
(cd "$W/PT10-src" && unshare -rn env -i HOME="$W/PT10-gen/home" XDG_DATA_HOME="$W/PT10-gen/x" XDG_CACHE_HOME="$W/PT10-gen/x" XDG_STATE_HOME="$W/PT10-gen/x" \
  XDG_CONFIG_HOME="$W/PT10-gen/x" PNPM_HOME="$W/PT10-gen/x" PATH="$PN:/usr/bin:/bin" pnpm_config_fetch_retries=0 \
  pnpm install --lockfile-only --ignore-scripts --pm-on-fail=ignore --store-dir "$W/PT10-gen/store" > "$W/PT10-gen.log" 2>&1)
rm -rf "$W/PT10-src/node_modules"
HORS=1 fetch PT10 "$W/PT10-src" "$PQ"; r=$?
[ $r = 0 ] && grep -q '^overrides:' "$W/PT10-src/pnpm-lock.yaml" && echo "PT10 OK overrides gardé : code 0 ; overrides au verrou : $(grep -A1 '^overrides:' "$W/PT10-src/pnpm-lock.yaml" | tail -1 | tr -s ' ')" \
  || echo "PT10 KO overrides : code $r ; verrou : $(grep -c '^overrides:' "$W/PT10-src/pnpm-lock.yaml" 2>/dev/null) ; $(grep -m1 -iE 'refus|error' "$W/PT10.log" | cut -c1-200)"
# PT11 pnpm de banc : le vrai pnpm, puis un octet ajouté au premier fichier du magasin
mkdir -p "$W/faux"
cat > "$W/faux/pnpm" <<EOF
#!/bin/sh
"$PN/pnpm" "\$@"; r=\$?
s=""; p=""
for a in "\$@"; do [ "\$p" = --store-dir ] && s=\$a; p=\$a; done
if [ -n "\$s" ]; then for f in "\$s"/v11/files/*/*; do /bin/chmod u+w "\$f"; printf x >> "\$f"; break; done; fi
exit \$r
EOF
chmod +x "$W/faux/pnpm"
HORS=1 fetch PT11 "$W/P" "$PQ" "CLOSURE_PNPM=$W/faux/pnpm"; refus PT11 PT11 $? "sha512 differs from its name"
# PT12, PT13 : sur des copies de la sortie de PT0, closure env
for x in PT12:"sha256 differs from closure.json" PT13:"not listed in closure.json"; do
  t=${x%%:*}; m=${x#*:}; cp -a "$W/PT0.out" "$W/$t.out"; i=$W/$t.out/deps/pnpm/store/v11/index.db
  if [ $t = PT12 ]; then chmod u+w "$i"; printf x >> "$i"; else : > "$i-wal"; fi
  "$B" env "$W/$t.out" "$W/$t.travail" > "$W/$t.log" 2>&1; r=$?
  [ $r != 0 ] && grep -q "$m" "$W/$t.log" && [ ! -e "$W/$t.travail/closure.env" ] && echo "$t OK closure env : refus (code $r) : $(grep -m1 -oE "[^ ]*: $m" "$W/$t.log")" || echo "$t KO closure env : code $r ; $(head -2 "$W/$t.log" | tr '\n' ' ' | cut -c1-200)"
done
# PT14, PT15 : mandataire de banc en mode amont (réseau), sous l'autorité du banc
amont() {  # $1 nom, $2 source, puis options du mandataire
  local n=$1 s=$2; shift 2; mkdir -p "$W/$n.amont"
  python3 -I "$BANC/mandataire_banc.py" 18443 "$W/$n.amont" "$W/$n.journal" "$W/tls/srv.pem" "$W/tls/srv.key" amont "$@" > /dev/null 2>&1 &
  local pid=$!; sleep 1
  OPT=--hermeto-proxies fetch "$n" "$s" "$PQ" "SSL_CERT_FILE=$W/tls/ac.pem" "HERMETO_PNPM__PROXY_URL=https://127.0.0.1:18443/repository/npm-proxy/"
  local r=$?; kill $pid; wait $pid 2>/dev/null; return $r
}
cp -r "$F/pnpm-ni/src" "$W/PT14-src"
amont PT14 "$W/PT14-src" --altere /-/linux-s390x-0.25.9.tgz; refus PT14 PT14 $? "1 missing"
cp -r "$F/pnpm-defu/src" "$W/PT15-src"
amont PT15 "$W/PT15-src"; r=$?
[ $r = 0 ] && [ "$(grep -c ' /repository/npm-proxy/pnpm/-/' "$W/PT15.journal")" = 0 ] && echo "PT15 OK épinglé (pnpm 10.33.4) : code 0 ; demandes /pnpm/-/ : 0 ; demandes /pnpm : $(grep -cE ' /repository/npm-proxy/pnpm( |$)' "$W/PT15.journal") ; journal : $(grep -m1 'the package pins' "$W/PT15.log" | cut -c1-120)" \
  || echo "PT15 KO épinglé : code $r ; /pnpm/-/ : $(grep -c ' /repository/npm-proxy/pnpm/-/' "$W/PT15.journal")"
# PT16 : pnpm prend SSL_CERT_FILE comme seules racines (limite acceptée, « Accepter, nommé »)
cp -r "$F/pnpm-defu/src" "$W/PT16-src"; fetch PT16 "$W/PT16-src" "$PQ" "SSL_CERT_FILE=$W/tls/ac.pem"; refus PT16 PT16 $? "UnknownIssuer"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
