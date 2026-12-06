#!/usr/bin/env bash
# Chapitre gomod par le vrai go, D-G3 (cadrage-gomod-binaire.md, GM19 et GM20) : go mod download, puis go mod vendor et
# go mod verify, hors réseau, chacun avec un GOMODCACHE neuf nourri par un proxy file://.
#   go-oras, go-yq : proxys sortie de closure (sans .info), sortie de Hermeto, sortie de Hermeto sans ses .info ;
#   sample-app     : sortie closure du rejeu donné.
# Environnement de GM14 (go 1.26.10 de outils:go-toolchain, GOTOOLCHAIN=local, GOSUMDB=off, CGO_ENABLED=0, unshare -rn),
# GOFLAGS « -mod=readonly -buildvcs=false » puis « -mod=mod -buildvcs=false » (comme poc/packaging/sources.sh).
# Usage : bash gomod_cmds.sh <dossier du rejeu 24> <dossier neuf>
set -u
R=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
GO=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
mkdir -p "$W"
"$GO" version
info() {  # $1 trace, $2 proxy : .info ouverts et absents (chemins uniques)
  python3 -I - "$1" "$2" <<'EOF'
import re, sys
trace, proxy = sys.argv[1], sys.argv[2]
ok, absent, pending = set(), set(), {}
for l in open(trace, errors="replace"):
    pid = l.split(" ", 1)[0]
    m = re.search(r'openat\([^,]*, "([^"]*)"', l)
    if m and "<unfinished" in l:
        pending[pid] = m.group(1); continue
    if "openat resumed>" in l and pid in pending:
        p = pending.pop(pid)
    elif m:
        p = m.group(1)
    else:
        continue
    if p.startswith(proxy + "/") and p.endswith(".info"):
        (absent if "ENOENT" in l else ok).add(p)
print(f".info ouverts {len(ok)}, absents {len(absent)}")
EOF
}
lancer() {  # $1 dossier de passage, $2 sources, $3 proxy, $4 GOFLAGS, $5 commande (chaîne)
  local d=$1; mkdir -p "$d/maison"; cp -r "$2" "$d/src"
  local avant; avant=$(cd "$d/src" && sha256sum go.mod go.sum 2>/dev/null | sha256sum | cut -c1-16)
  unshare -rn bash -c "cd '$d/src' && env -i PATH="$(dirname "$GO")":/usr/bin:/bin HOME='$d/maison' GOENV=off GOTOOLCHAIN=local CGO_ENABLED=0 \
    GOFLAGS='$4' GOSUMDB=off GOPROXY='file://$3' GOMODCACHE='$d/modcache' GOCACHE='$d/cache' GOPATH='$d/gopath' \
    strace -f -qq -e trace=openat -o '$d.strace' bash -c '$5' > '$d.log' 2>&1"
  local r=$? apres; apres=$(cd "$d/src" && sha256sum go.mod go.sum 2>/dev/null | sha256sum | cut -c1-16)
  local v=""; [ -d "$d/src/vendor" ] && v="vendor $(cd "$d/src/vendor" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -c1-16) ($(find "$d/src/vendor" -type f | wc -l) fichiers)"
  echo "   code $r ; zips dans le cache $(find "$d/modcache/cache/download" -name '*.zip' 2>/dev/null | wc -l) ; $(info "$d.strace" "$3") ; go.mod et go.sum $([ "$avant" = "$apres" ] && echo inchangés || echo CHANGÉS) ; $v ; $(grep -m1 -iE 'error|cannot|missing|verify|not found' "$d.log" | cut -c1-160)"
  chmod -R u+w "$d" 2>/dev/null
  rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath" "$d/src"
}
cas() {  # $1 nom, $2 sources, $3 proxy
  echo "== $1 : .zip $(find "$3" -name '*.zip' | wc -l) ; .info $(find "$3" -name '*.info' | wc -l)"
  for fl in readonly mod; do
    echo " -- GOFLAGS=-mod=$fl : go mod download"
    lancer "$W/$1-$fl-download" "$2" "$3" "-mod=$fl -buildvcs=false" "go mod download"
    echo " -- GOFLAGS=-mod=$fl : go mod vendor && go mod verify"
    lancer "$W/$1-$fl-vendor" "$2" "$3" "-mod=$fl -buildvcs=false" "go mod vendor && go mod verify"
  done
}
for c in go-oras go-yq; do
  H=$F/$c/hermeto/deps/gomod/pkg/mod/cache/download
  S=$W/proxy-$c-sans-info; cp -r "$H" "$S"; find "$S" -name '*.info' -delete
  cas "$c-closure" "$F/$c/src" "$F/$c/nous/deps/gomod/pkg/mod/cache/download"
  cas "$c-hermeto" "$F/$c/src" "$H"
  cas "$c-hermeto-sans-info" "$F/$c/src" "$S"
done
cas sample-app "$R/e2e/src" "$R/e2e/sortie/deps/gomod/pkg/mod/cache/download"
