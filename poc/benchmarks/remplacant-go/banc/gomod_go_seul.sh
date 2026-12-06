#!/usr/bin/env bash
# Chapitre gomod par le vrai go : go seul, sans code de closure (cadrage-gomod-binaire.md, GM1 à GM8, GM13, GM3b, GM21).
# Environnement de la section 2 du cadrage (env -i, GOTOOLCHAIN=local, GOENV=off, GOFLAGS vide, GOVCS=*:off, GOAUTH=off…),
# go 1.26.10 de outils:go-toolchain ; chaque passage : copie neuve des sources, caches neufs, strace -f execve et openat.
#   réseau réel (proxy.golang.org) : GM8, GM13, GM1, GM6 sur go-oras, go-yq, sample-app ; GM21 sur le scénario vendor ;
#   hors réseau (unshare -rn, proxy file:// sur la sortie de Hermeto de go-oras) : GM2, GM3, GM3b, GM4, GM5, GM7.
# Usage : bash gomod_go_seul.sh <dossier du rejeu 24> <dossier neuf>
set -u
R=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
GO=${GO_BANC:-$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go}
GODIR=$(dirname "$GO")
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
HI=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/gomod/scenarios
HO=$F/go-oras/hermeto/deps/gomod/pkg/mod/cache/download
mkdir -p "$W"
"$GO" version
# $1 nom, $2 sources, $3 réseau (oui|non), $4… : affectations en plus (après celles de la section 2, donc prioritaires), puis « -- » et la commande
passage() {
  local n=$1 src=$2 net=$3; shift 3
  local d=$W/$n extra=()
  while [ "$1" != "--" ]; do extra+=("$1"); shift; done; shift
  mkdir -p "$d/maison"; cp -r "$src" "$d/src"
  local avant; avant=$(cd "$d/src" && sha256sum go.mod go.sum 2>/dev/null | sha256sum | cut -c1-16)
  local pre=(); [ "$net" = non ] && pre=(unshare -rn)
  (cd "$d/src" && "${pre[@]}" env -i PATH="$GODIR" HOME="$d/maison" GOENV=off GOTOOLCHAIN=local GOFLAGS= \
    GOPROXY=https://proxy.golang.org GONOPROXY= GOPRIVATE= GONOSUMDB= GOINSECURE= 'GOVCS=*:off' GOSUMDB=sum.golang.org \
    GOAUTH=off GOCACHEPROG= GO111MODULE=on GOWORK=off CGO_ENABLED=0 GOMODCACHE="$d/modcache" GOCACHE="$d/cache" \
    GOPATH="$d/gopath" GOTMPDIR="$d/maison" "${extra[@]}" \
    /usr/bin/strace -f -qq -e trace=execve,openat -o "$d.strace" "$@" > "$d.out" 2> "$d.err")
  local r=$?
  local apres; apres=$(cd "$d/src" && sha256sum go.mod go.sum 2>/dev/null | sha256sum | cut -c1-16)
  local dl=$d/modcache/cache/download
  echo "== $n : code $r ; exécutés : $(grep -oE 'execve\("[^"]*"' "$d.strace" | sed 's|.*/||; s|"$||' | sort -u | tr '\n' ' ')"
  echo "   zips $(find "$dl" -name '*.zip' 2>/dev/null | wc -l) ; .info $(find "$dl" -name '*.info' 2>/dev/null | wc -l) ; sumdb/ $([ -d "$dl/sumdb" ] && echo PRÉSENT || echo absent) ; go.mod et go.sum $([ "$avant" = "$apres" ] && echo inchangés || echo CHANGÉS) ; chaîne cherchée (hors chemin du binaire go) $(grep -v "$GODIR" "$d.strace" | grep -c 'golang.org/toolchain/@v')"
  echo "   $(head -c 220 "$d.err" | tr '\n' ' ')"
  (cd "$dl" 2>/dev/null && find . -name '*.zip' | sed 's|^\./||; s|/@v/| |; s|\.zip$||' | LC_ALL=C sort) > "$d.zips"
  chmod -R u+w "$d" 2>/dev/null
  rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath"
}
zips_hermeto() { (cd "$F/$1/hermeto/deps/gomod/pkg/mod/cache/download" && find . -name '*.zip' | sed 's|^\./||; s|/@v/| |; s|\.zip$||' | LC_ALL=C sort); }

echo "#### réseau réel : GM8, GM13, GM1, GM6"
for c in go-oras go-yq; do
  passage "$c-reseau" "$F/$c/src" oui -- go mod download -json
  echo "   GM8 $c : zips de go $(wc -l < "$W/$c-reseau.zips") ; égaux à la sortie de Hermeto : $(zips_hermeto $c | cmp -s - "$W/$c-reseau.zips" && echo oui || echo NON)"
done
passage sample-app-reseau "$R/e2e/src" oui -- go mod download -json
echo "#### GM21 : scénario vendor de Hermeto"
passage vendor-reseau "$HI/gomod_correct_vendor_passes_vendor_check/in" oui -- go mod download -json
echo "   modules de vendor/modules.txt (lignes « # ») : $(grep -c '^# ' "$HI/gomod_correct_vendor_passes_vendor_check/in/vendor/modules.txt")"

echo "#### hors réseau, proxy file:// (sortie de Hermeto de go-oras)"
# GM2 : VCS
passage gm2-temoin "$F/go-oras/src" non GOPROXY="file://$HO,direct" GOVCS= PATH="$GODIR:/usr/bin:/bin" -- go mod download -json github.com/exemple-banc/absent@v1.0.0
passage gm2-protege "$F/go-oras/src" non GOPROXY="file://$HO" -- go mod download -json github.com/exemple-banc/absent@v1.0.0
# GM3 et GM3b : chaîne d'outils
mkdir -p "$W/src-toolchain" "$W/src-go199"
cp -r "$F/go-oras/src/." "$W/src-toolchain/"; printf '\ntoolchain go1.99.0\n' >> "$W/src-toolchain/go.mod"
cp -r "$F/go-oras/src/." "$W/src-go199/"; sed -i 's/^go 1\.26\.7$/go 1.99.0/' "$W/src-go199/go.mod"; grep -c '^go 1.99.0$' "$W/src-go199/go.mod"
passage gm3-local "$W/src-toolchain" non GOPROXY="file://$HO" -- go mod download -json
passage gm3-auto "$W/src-toolchain" non GOPROXY="file://$HO" GOTOOLCHAIN=auto -- go mod download -json
passage gm3b-local "$W/src-go199" non GOPROXY="file://$HO" -- go mod download -json
passage gm3b-auto "$W/src-go199" non GOPROXY="file://$HO" GOTOOLCHAIN=auto -- go mod download -json
# GM4 : GOAUTH (commande canari), requête HTTPS impossible sous unshare -rn
printf '#!/bin/sh\necho appel >> %s/canari-goauth\n' "$W" > "$W/canari-goauth.sh"; chmod +x "$W/canari-goauth.sh"
passage gm4-temoin "$F/go-oras/src" non GOAUTH="$W/canari-goauth.sh" -- go mod download -json
echo "   GM4 témoin : canari $([ -e "$W/canari-goauth" ] && echo DÉCLENCHÉ || echo muet)"; rm -f "$W/canari-goauth"
passage gm4-protege "$F/go-oras/src" non -- go mod download -json
echo "   GM4 protégé : canari $([ -e "$W/canari-goauth" ] && echo DÉCLENCHÉ || echo muet)"
# GM5 : fichier de go env -w
printf 'GOPROXY=direct\nGOFLAGS=-mod=mod\n' > "$W/goenv-banc"
echo "   GM5 témoin (GOENV=fichier) : $(env -i PATH="$GODIR" HOME="$W" GOENV="$W/goenv-banc" "$GO" env GOPROXY GOFLAGS | tr '\n' ' ')"
echo "   GM5 protégé (GOENV=off)    : $(env -i PATH="$GODIR" HOME="$W" GOENV=off "$GO" env GOPROXY GOFLAGS | tr '\n' ' ')"
# GM7 : zip altéré dans le proxy
A=$W/proxy-altere; cp -r "$HO" "$A"
Z=$A/dario.cat/mergo/@v/v1.0.2.zip; chmod u+w "$Z"
python3 -I - "$Z" <<'EOF'
import sys, zipfile
p = sys.argv[1]; src = zipfile.ZipFile(p); items = [(i, src.read(i.filename)) for i in src.infolist()]; src.close()
with zipfile.ZipFile(p, "w") as z:
    done = False
    for i, b in items:
        if not done and i.filename.endswith(".go"):
            b += b"\n// altere par le banc\n"; done = True; print("fichier changé :", i.filename)
        z.writestr(i, b)
EOF
passage gm7-altere "$F/go-oras/src" non GOPROXY="file://$A" -- go mod download -json
