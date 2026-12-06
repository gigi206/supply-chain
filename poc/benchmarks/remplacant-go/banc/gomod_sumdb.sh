#!/usr/bin/env bash
# Chapitre gomod par le vrai go : second hôte sum.golang.org derrière un mandataire, et GOSUMDB=off (cadrage-gomod-binaire.md,
# GM26 à GM28). Environnement de la section 2 avec SSL_CERT_FILE (autorité du banc), go 1.27.3 de outils:go-1.27 (ou GO_BANC).
#   go-oras, ligne « github.com/russross/blackfriday/v2 v2.1.0/go.mod h1: » retirée de go.sum (module sans zip : la porte
#   d'avant go ne la voit pas) ;
#   GM26 (a) mandataire en mode amont, (b) mode copie sans les réponses sumdb/ ; GM27 = (b) avec GOSUMDB=off ;
#   GM28 hors réseau, proxy file:// à zip altéré, GOSUMDB=off.
# Connexions de go relevées par strace -f -e trace=connect. Usage : bash gomod_sumdb.sh <dossier neuf>   (port 18443 libre)
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
GO=${GO_BANC:-$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go}
GODIR=$(dirname "$GO")
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
HO=$F/go-oras/hermeto/deps/gomod/pkg/mod/cache/download
PORT=18443
mkdir -p "$W"
"$GO" version
bash "$BANC/ac_banc.sh" "$W/tls"
mkdir -p "$W/src-ampute"; cp -r "$F/go-oras/src/." "$W/src-ampute/"
L='github.com/russross/blackfriday/v2 v2.1.0/go.mod h1:'
echo "lignes retirées : $(grep -c "^$L" "$W/src-ampute/go.sum")"
grep -v "^$L" "$F/go-oras/src/go.sum" > "$W/src-ampute/go.sum"
connexions() {  # $1 trace strace : connexions hors boucle locale (adresse:port), puis DNS
  python3 -I - "$1" <<'EOF'
import collections, re, sys
hors, loc = collections.Counter(), collections.Counter()
for l in open(sys.argv[1], errors="replace"):
    m = re.search(r'connect\(\d+, \{sa_family=AF_INET6?, sin6?_port=htons\((\d+)\).*?(?:inet_addr\("([^"]+)"\)|inet_pton\(AF_INET6, "([^"]+)")', l)
    if not m:
        continue
    port, a = m.group(1), m.group(2) or m.group(3)
    (loc if a.startswith("127.") or a == "::1" else hors)[f"{a}:{port}"] += 1
print(f"   connexions de go : boucle locale {dict(loc)} ; hors boucle locale {dict(hors) or 'aucune'}")
EOF
}
# $1 nom, $2 GOPROXY, $3 réseau (oui|non), puis affectations en plus
passage() {
  local n=$1 proxy=$2 net=$3; shift 3
  local d=$W/$n; mkdir -p "$d/maison"; cp -r "$W/src-ampute" "$d/src"
  local pre=(); [ "$net" = non ] && pre=(unshare -rn)
  (cd "$d/src" && "${pre[@]}" env -i PATH="$GODIR" HOME="$d/maison" GOENV=off GOTOOLCHAIN=local GOFLAGS= GOPROXY="$proxy" \
    GONOPROXY= GOPRIVATE= GONOSUMDB= GOINSECURE= 'GOVCS=*:off' GOSUMDB=sum.golang.org GOAUTH=off GOCACHEPROG= GO111MODULE=on \
    GOWORK=off CGO_ENABLED=0 GOMODCACHE="$d/modcache" GOCACHE="$d/cache" GOPATH="$d/gopath" GOTMPDIR="$d/maison" \
    SSL_CERT_FILE="$W/tls/ac.pem" "$@" /usr/bin/strace -f -qq -e trace=connect -o "$d.strace" go mod download -json > "$d.out" 2> "$d.err")
  echo "== $n : code $? ; sumdb/ $([ -d "$d/modcache/cache/download/sumdb" ] && echo "PRÉSENT ($(find "$d/modcache/cache/download/sumdb" -type f | wc -l) fichiers)" || echo absent)"
  grep -m2 '"Error"' "$d.out" | cut -c1-220; head -c 200 "$d.err" | tr '\n' ' '; echo
  connexions "$d.strace"
  [ -f "$d.journal" ] && echo "   mandataire : $(wc -l < "$d.journal") requêtes ; sumdb : $(grep '/sumdb/' "$d.journal" | sort | uniq -c | head -4 | tr '\n' ';')"
  python3 -I "$BANC/gomod_controle.py" "$d/modcache/cache/download" - "$d.zips" "$W/src-ampute/go.sum"
  chmod -R u+w "$d" 2>/dev/null; rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath"
}
mandataire() {  # $1 copie, $2 mode, $3 journal
  python3 -I "$BANC/mandataire_banc.py" "$PORT" "$1" "$3" "$W/tls/srv.pem" "$W/tls/srv.key" "$2" > /dev/null 2>&1 &
  echo $! > "$W/mandataire.pid"; sleep 1
}
arreter() { kill "$(cat "$W/mandataire.pid")" 2>/dev/null; wait "$(cat "$W/mandataire.pid")" 2>/dev/null; }
M=https://127.0.0.1:$PORT/repository/go-proxy/

echo "#### GM26 (a) : mandataire en mode amont"
mandataire "$W/copie" amont "$W/gm26a.journal"; passage gm26a "$M" oui; arreter
echo "   réponses sumdb gardées dans la copie : $(find "$W/copie/go-proxy/sumdb" -type f 2>/dev/null | wc -l) fichiers ; retirées pour (b)"
rm -r -f --one-file-system -- "$W/copie/go-proxy/sumdb"
echo "#### GM26 (b) : mode copie sans sumdb/, réseau ouvert"
mandataire "$W/copie" copie "$W/gm26b.journal"; passage gm26b "$M" oui; arreter
echo "#### GM27 : comme (b), GOSUMDB=off"
mandataire "$W/copie" copie "$W/gm27.journal"; passage gm27 "$M" oui GOSUMDB=off; arreter

echo "#### GM28 : hors réseau, zip altéré dans un proxy file://, ligne h1: présente, GOSUMDB=off"
A=$W/proxy-altere; cp -r "$HO" "$A"; chmod -R u+w "$A"
python3 -I - "$A/dario.cat/mergo/@v/v1.0.2.zip" <<'EOF'
import sys, zipfile
p = sys.argv[1]; src = zipfile.ZipFile(p); items = [(i, src.read(i.filename)) for i in src.infolist()]; src.close()
with zipfile.ZipFile(p, "w") as z:
    done = False
    for i, b in items:
        if not done and i.filename.endswith(".go"):
            b += b"\n// altere par le banc\n"; done = True; print("fichier changé :", i.filename)
        z.writestr(i, b)
EOF
d=$W/gm28; mkdir -p "$d/maison"; cp -r "$F/go-oras/src" "$d/src"
(cd "$d/src" && unshare -rn env -i PATH="$GODIR" HOME="$d/maison" GOENV=off GOTOOLCHAIN=local GOFLAGS= GOPROXY="file://$A" \
  GONOPROXY= GOPRIVATE= GONOSUMDB= GOINSECURE= 'GOVCS=*:off' GOSUMDB=off GOAUTH=off GOCACHEPROG= GO111MODULE=on GOWORK=off \
  CGO_ENABLED=0 GOMODCACHE="$d/modcache" GOCACHE="$d/cache" GOPATH="$d/gopath" GOTMPDIR="$d/maison" go mod download -json > "$d.out" 2> "$d.err")
echo "== gm28 : code $? ; $(grep -m1 -o '"Error": "[^"]*' "$d.out" | cut -c1-260)"
grep -c 'SECURITY ERROR' "$d.out" | sed 's/^/   lignes « SECURITY ERROR » : /'
chmod -R u+w "$d" 2>/dev/null; rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath"
