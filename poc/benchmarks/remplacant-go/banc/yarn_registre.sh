#!/usr/bin/env bash
# Mesures avant le code du chapitre « yarn 2+ par le vrai registre » (cadrage-yarn-registre.md, YR-A à YR-E).
# yarn 4.18.0 seul, réglages de runYarn (internal/hermeto/yarn.go) sauf le registre, sur une copie de Traefik webui :
#   A : registre de banc en https (registre_tls.py, autorité de ac_banc.sh) sur le deps/npm déjà vérifié de
#       fermetures/reel/yarn-traefik/nous ; A0 sans autorité, A1 httpsCaFilePath, A2 NODE_EXTRA_CA_CERTS,
#       A3 NODE_USE_SYSTEM_CA=1 avec SSL_CERT_FILE ;
#   B : vrai registre (https://registry.yarnpkg.com), noms résolus et connexions relevés par strace, zips comparés à Hermeto ;
#   C : redirection 302 d'une archive vers un second registre de banc (autre port) ;
#   D : archive altérée, D1 react-icons (entrée avec somme), D2 lightningcss-linux-x64-gnu (entrée conditionnelle) ;
#   E : clés du projet admises par closure, relues pour le réseau : E1 enableHardenedMode (banc, puis vrai registre),
#       E2 supportedArchitectures élargi (banc), E3 packageExtensions (vrai registre).
# Usage : bash yarn_registre.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
HZ=$T/hermeto/deps/yarn/cache
P1=18471; P2=18472
bash "$BANC/ac_banc.sh" "$W/tls"
AC=$W/tls/ac.pem

copie() {  # $1 dossier, $2 registre, $3 lignes ajoutées au .yarnrc.yml (réglages de runYarn, registre donné)
  cp -r "$T/src/webui" "$1"; rm -rf "$1/node_modules" "$1/.yarn/cache" "$1/.yarn/install-state.gz"
  { cat "$T/src/webui/.yarnrc.yml"
    printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\n' "$1.glob"
    printf 'checksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "%s"\n' "$2"
    printf 'unsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\n%b' "$3"; } > "$1/.yarnrc.yml.neuf"
  mv "$1/.yarnrc.yml.neuf" "$1/.yarnrc.yml"
}
lancer() {  # $1 dossier, $2… variables en plus ; yarn install --immutable --mode skip-build sous strace (connect, envois, execve)
  local d=$1; shift; mkdir -p "$d.maison"
  (cd "$d" && env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1 "HOME=$d.maison" \
    "XDG_CONFIG_HOME=$d.maison/.config" "$@" timeout 900 strace -f -qq -s 300 -e trace=connect,sendto,sendmmsg,execve -o "$d.strace" \
    yarn install --immutable --mode skip-build > "$d.log" 2>&1)
}
zips() { find "$1.glob/cache" -name '*.zip' 2>/dev/null | wc -l; }
erreur() { grep -o -E 'YN[0-9]{4}: .*' "$1.log" | grep -v -E 'YN0000|YN0085|YN0013' | head -1 | cut -c1-150; }
hors_boucle() {  # connexions inet hors boucle locale (adresse:port), comptées ; et chemins des connexions AF_UNIX
  python3 -I - "$1.strace" <<'EOF'
import collections, re, sys
c, u = collections.Counter(), collections.Counter()
for l in open(sys.argv[1], errors="replace"):
    if "connect(" not in l:
        continue
    m = re.search(r'sin_port=htons\((\d+)\), sin_addr=inet_addr\("([0-9.]+)"\)', l)
    m6 = re.search(r'sin6_port=htons\((\d+)\).*inet_pton\(AF_INET6, "([^"]+)"', l)
    mu = re.search(r'sun_path="([^"]+)"', l)
    if m and not m.group(2).startswith("127."):
        c[f"{m.group(2)}:{m.group(1)}"] += 1
    elif m6 and m6.group(2) != "::1":
        c[f"[{m6.group(2)}]:{m6.group(1)}"] += 1
    elif mu:
        u[mu.group(1)] += 1
print("; ".join(f"{k} ×{n}" for k, n in c.most_common(8)) or "(aucune)", "| unix :", "; ".join(f"{k} ×{n}" for k, n in u.most_common(4)) or "(aucune)")
EOF
}
noms() {  # noms demandés au résolveur (charge des envois vers le port 53)
  python3 -I - "$1.strace" <<'EOF'
import re, sys
noms = set()
for l in open(sys.argv[1], errors="replace"):
    if "send" not in l:
        continue
    for m in re.finditer(r'((?:\\\d{1,3}[A-Za-z0-9-]+){2,})\\0', l):
        noms.add(".".join(re.split(r'\\\d{1,3}', m.group(1))[1:]))
print(" ".join(sorted(noms)) or "(aucun)")
EOF
}
registre() {  # $1 port, $2 journal, $3… options de registre_tls.py
  local p=$1 j=$2; shift 2
  python3 -I "$BANC/registre_tls.py" "$NPM" "$p" "$j" "$W/tls/srv.pem" "$W/tls/srv.key" "$@" &
  sleep 1
}
altere() {  # $1 archive d'origine, $2 archive altérée (un fichier hors package.json reçoit une ligne en plus)
  python3 -I - "$1" "$2" <<'EOF'
import io, sys, tarfile
src, dst = sys.argv[1], sys.argv[2]
with tarfile.open(src) as t, tarfile.open(dst, "w:gz") as o:
    fait = None
    for m in t.getmembers():
        b = t.extractfile(m).read() if m.isfile() else None
        if b is not None and fait is None and not m.name.endswith("package.json"):
            b += b"\n// altere par le banc\n"; m.size = len(b); fait = m.name
        o.addfile(m, io.BytesIO(b) if b is not None else None)
print(f"fichier altéré : {fait}")
EOF
}

echo "== A. autorité (registre de banc https://127.0.0.1:$P1)"
registre $P1 "$W/a.registre.log"; RP=$!
for c in A0 A1 A2 A3; do
  d=$W/$c; rc=""; v=()
  case $c in
    A1) rc="httpsCaFilePath: \"$AC\"\n" ;;
    A2) v=("NODE_EXTRA_CA_CERTS=$AC") ;;
    A3) v=(NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC") ;;
  esac
  copie "$d" "https://127.0.0.1:$P1" "$rc"; lancer "$d" "${v[@]}"; r=$?
  echo "$c : code $r ; zips $(zips "$d") ; $(erreur "$d")"
done
echo "   registre : $(grep -c '^200' "$W/a.registre.log") archives servies, $(grep -c '^404' "$W/a.registre.log") refus"
kill $RP; wait $RP 2>/dev/null

echo "== B. vrai registre (https://registry.yarnpkg.com), sans mandataire"
d=$W/B; copie "$d" "https://registry.yarnpkg.com" ""; lancer "$d"; r=$?
echo "B : code $r ; zips $(zips "$d") ; $(erreur "$d")"
echo "   noms demandés au résolveur : $(noms "$d")"
echo "   connexions hors boucle locale : $(hors_boucle "$d")"
echo "   exécutions : $(grep -c 'execve(' "$d.strace") ; programmes : $(grep -o 'execve("[^"]*"' "$d.strace" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
(cd "$d.glob/cache" && sha256sum -- *.zip | LC_ALL=C sort -k2) > "$W/B.zips.sha"
(cd "$HZ" && sha256sum -- *.zip | LC_ALL=C sort -k2) > "$W/hermeto.zips.sha"
echo "   zips égaux à Hermeto (noms et octets) : $(comm -12 "$W/B.zips.sha" "$W/hermeto.zips.sha" | wc -l) sur $(wc -l < "$W/hermeto.zips.sha") ; différents ou absents : $(comm -3 "$W/B.zips.sha" "$W/hermeto.zips.sha" | wc -l)"

echo "== C. redirection 302 de react-icons vers un second registre (port $P2)"
R=react-icons/-/react-icons-5.7.0.tgz
registre $P1 "$W/c1.registre.log" --redirige "$R" "https://127.0.0.1:$P2/$R"; R1=$!
registre $P2 "$W/c2.registre.log"; R2=$!
d=$W/C; copie "$d" "https://127.0.0.1:$P1" "httpsCaFilePath: \"$AC\"\n"; lancer "$d"; r=$?
echo "C : code $r ; zips $(zips "$d") ; $(erreur "$d") ; 302 : $(grep -c '^302' "$W/c1.registre.log") ; second registre : $(cat "$W/c2.registre.log" | tr '\n' ' ')"
kill $R1 $R2; wait $R1 $R2 2>/dev/null

echo "== D. archives altérées"
L=lightningcss-linux-x64-gnu/-/lightningcss-linux-x64-gnu-1.33.0.tgz
echo "   D1 react-icons : $(altere "$NPM/$R" "$W/d1.tgz")"
echo "   D2 lightningcss-linux-x64-gnu : $(altere "$NPM/$L" "$W/d2.tgz")"
for c in D1 D2; do
  [ $c = D1 ] && x=(--remplace "$R" "$W/d1.tgz") || x=(--remplace "$L" "$W/d2.tgz")
  registre $P1 "$W/$c.registre.log" "${x[@]}"; RP=$!
  d=$W/$c; copie "$d" "https://127.0.0.1:$P1" "httpsCaFilePath: \"$AC\"\n"; lancer "$d"; r=$?
  echo "$c : code $r ; zips $(zips "$d") ; $(erreur "$d") ; archive remplacée servie : $(grep -c 'remplacé' "$W/$c.registre.log")"
  kill $RP; wait $RP 2>/dev/null
done
z=$(ls "$W/D2.glob/cache"/lightningcss-linux-x64-gnu-npm-1.33.0-*.zip 2>/dev/null)
hz=$(ls "$HZ"/lightningcss-linux-x64-gnu-npm-1.33.0-*.zip)
if [ -n "$z" ]; then
  python3 -I - "$z" "$hz" <<'EOF'
import sys, zipfile
a, b = (dict((i.filename, zipfile.ZipFile(p).read(i)) for i in zipfile.ZipFile(p).infolist() if not i.is_dir()) for p in sys.argv[1:3])
print(f"   D2 zip de la mesure face à celui de Hermeto : mêmes chemins {set(a) == set(b)} ; contenus différents : {sorted(k for k in a if k in b and a[k] != b[k])}")
EOF
else echo "   D2 : aucun zip lightningcss-linux-x64-gnu écrit"; fi

echo "== E. clés admises relues pour le réseau"
registre $P1 "$W/e1.registre.log"; RP=$!
d=$W/E1-banc; copie "$d" "https://127.0.0.1:$P1" "httpsCaFilePath: \"$AC\"\nenableHardenedMode: true\n"; lancer "$d"; r=$?
echo "E1 banc : code $r ; zips $(zips "$d") ; $(erreur "$d") ; demandes hors archives : $(grep -v '\.tgz$' "$W/e1.registre.log" | wc -l) (ex. $(grep -v '\.tgz$' "$W/e1.registre.log" | head -2 | tr '\n' ' '))"
d=$W/E2-banc; copie "$d" "https://127.0.0.1:$P1" "httpsCaFilePath: \"$AC\"\nsupportedArchitectures:\n  os: [linux, darwin]\n  cpu: [x64, arm64]\n  libc: [glibc]\n"; lancer "$d"; r=$?
echo "E2 banc : code $r ; zips $(zips "$d") ; conditionnels (rolldown, unrs, lightningcss de plateforme) : $(find "$d.glob/cache" -name '*.zip' | grep -c -E 'binding-|lightningcss-(linux|darwin|win|freebsd|android)')"
kill $RP; wait $RP 2>/dev/null
d=$W/E1-reel; copie "$d" "https://registry.yarnpkg.com" "enableHardenedMode: true\n"; lancer "$d"; r=$?
echo "E1 vrai registre : code $r ; zips $(zips "$d") ; $(erreur "$d") ; noms : $(noms "$d")"
d=$W/E3-reel; copie "$d" "https://registry.yarnpkg.com" "packageExtensions:\n  \"react-icons@*\":\n    dependencies:\n      left-pad: \"1.3.0\"\n"; lancer "$d"; r=$?
echo "E3 vrai registre : code $r ; zips $(zips "$d") ; $(erreur "$d")"
