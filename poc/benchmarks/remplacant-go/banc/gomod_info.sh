#!/usr/bin/env bash
# Chapitre gomod par le vrai go, D-G3 (cadrage-gomod-binaire.md, GM14 et GM15) : construction hors réseau sur la sortie
# existante de closure (sans .info), et fichiers que go lit sous le proxy file://.
#   go-oras, go-yq : sources et sortie closure des fermetures réelles (~/.cache/supply-chain-argo-l3/fermetures/reel) ;
#   sample-app     : sources et sortie closure du rejeu donné.
# go 1.26.10 de la tâche outils:go-toolchain, GOTOOLCHAIN=local, GOFLAGS=-mod=readonly -buildvcs=false, GOSUMDB=off,
# CGO_ENABLED=0, caches neufs, unshare -rn, strace -f -e trace=openat.
# Usage : bash gomod_info.sh <dossier du rejeu 24> <dossier neuf>
set -u
R=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
GO=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
mkdir -p "$W"
"$GO" version
cas() {  # $1 nom, $2 sources, $3 sortie closure
  local d=$W/$1; mkdir -p "$d/maison"
  cp -r "$2" "$d/src"
  local P=$3/deps/gomod/pkg/mod/cache/download
  echo "== $1 : .zip $(find "$P" -name '*.zip' | wc -l) ; .mod $(find "$P" -name '*.mod' | wc -l) ; .info $(find "$P" -name '*.info' | wc -l)"
  unshare -rn bash -c "cd '$d/src' && env -i PATH=/usr/bin:/bin HOME='$d/maison' GOENV=off GOTOOLCHAIN=local CGO_ENABLED=0 \
    GOFLAGS='-mod=readonly -buildvcs=false' GOSUMDB=off GOPROXY='file://$P' GOMODCACHE='$d/modcache' GOCACHE='$d/cache' \
    GOPATH='$d/gopath' strace -f -qq -e trace=openat -o '$d.strace' '$GO' build ./... > '$d.log' 2>&1"
  echo "   code $? ; $(grep -m1 -E 'error|cannot|missing' "$d.log" | cut -c1-200)"
  python3 -I - "$d.strace" "$P" <<'EOF'
import collections, re, sys
trace, proxy = sys.argv[1], sys.argv[2]
ok, absent = collections.Counter(), collections.Counter()
pending = {}  # strace -f : appel coupé (<unfinished ...>), résultat sur la ligne « resumed »
for l in open(trace, errors="replace"):
    pid = l.split(" ", 1)[0]
    m = re.search(r'openat\([^,]*, "([^"]*)"', l)
    if m and "<unfinished" in l:
        pending[pid] = m.group(1)
        continue
    if "openat resumed>" in l and pid in pending:
        p = pending.pop(pid)
    elif m:
        p = m.group(1)
    else:
        continue
    if not p.startswith(proxy + "/"):
        continue
    suf = "list" if p.endswith("/list") else (p.rsplit(".", 1)[-1] if "." in p.rsplit("/", 1)[-1] else "(dossier)")
    (absent if "ENOENT" in l else ok)[suf] += 1
print("   ouverts :", dict(sorted(ok.items())), "; absents (ENOENT) :", dict(sorted(absent.items())))
EOF
}
cas go-oras "$F/go-oras/src" "$F/go-oras/nous"
cas go-yq "$F/go-yq/src" "$F/go-yq/nous"
cas sample-app "$R/e2e/src" "$R/e2e/sortie"
