#!/usr/bin/env bash
# Chapitre gomod par le vrai go, D-G3 (cadrage-gomod-binaire.md, GM14 à GM18) : construction hors réseau sur plusieurs proxys
# file:// et fichiers que go lit sous chacun.
#   go-oras, go-yq : sources des fermetures réelles (~/.cache/supply-chain-argo-l3/fermetures/reel), proxys : sortie de closure
#                    (nous, sans .info), sortie de Hermeto (avec .info), sortie de Hermeto copiée sans ses .info ;
#   sample-app     : sources et sortie closure du rejeu donné.
# go 1.26.10 de la tâche outils:go-toolchain, GOTOOLCHAIN=local, GOFLAGS=-mod=readonly -buildvcs=false, GOSUMDB=off,
# CGO_ENABLED=0, caches neufs, unshare -rn, strace -f -e trace=openat ; go build -trimpath -ldflags=-buildid= -o <dossier>/ ./...
# Les caches de construction sont effacés à la fin de chaque cas ; restent traces, journaux et binaires.
# Usage : bash gomod_info.sh <dossier du rejeu 24> <dossier neuf>
set -u
R=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
GO=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
mkdir -p "$W"
"$GO" version
cas() {  # $1 nom, $2 sources, $3 dossier cache/download servi
  local d=$W/$1 P=$3; mkdir -p "$d/maison" "$d/bin"
  cp -r "$2" "$d/src"
  echo "== $1 : .zip $(find "$P" -name '*.zip' | wc -l) ; .mod $(find "$P" -name '*.mod' | wc -l) ; .info $(find "$P" -name '*.info' | wc -l)"
  unshare -rn bash -c "cd '$d/src' && env -i PATH=/usr/bin:/bin HOME='$d/maison' GOENV=off GOTOOLCHAIN=local CGO_ENABLED=0 \
    GOFLAGS='-mod=readonly -buildvcs=false' GOSUMDB=off GOPROXY='file://$P' GOMODCACHE='$d/modcache' GOCACHE='$d/cache' \
    GOPATH='$d/gopath' strace -f -qq -e trace=openat -o '$d.strace' '$GO' build -trimpath -ldflags=-buildid= -o '$d/bin/' ./... > '$d.log' 2>&1"
  echo "   code $? ; $(grep -m1 -E 'error|cannot|missing' "$d.log" | cut -c1-200)"
  (cd "$d/bin" && sha256sum * 2>/dev/null) > "$d.sha256"
  echo "   binaires : $(wc -l < "$d.sha256") ; empreinte de la liste : $(sha256sum < "$d.sha256" | cut -c1-16)"
  python3 -I - "$d.strace" "$P" <<'EOF'
import collections, re, sys
trace, proxy = sys.argv[1], sys.argv[2]
ok, absent = set(), set()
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
    if p.startswith(proxy + "/"):
        (absent if "ENOENT" in l else ok).add(p[len(proxy) + 1:])
def suf(p):
    f = p.rsplit("/", 1)[-1]
    return "list" if f == "list" else (f.rsplit(".", 1)[-1] if "." in f else "(dossier)")
c_ok, c_ab = collections.Counter(map(suf, ok)), collections.Counter(map(suf, absent))
print("   chemins uniques ouverts :", dict(sorted(c_ok.items())), "; absents (ENOENT) :", dict(sorted(c_ab.items())))
import pathlib
served = {str(x.relative_to(proxy)) for x in pathlib.Path(proxy).rglob("*.zip")}
used = {p for p in ok if p.endswith(".zip")}
print(f"   zips servis {len(served)}, pris {len(used)}, pris hors de l'ensemble servi {len(used - served)}")
EOF
  chmod -R u+w "$d/modcache" "$d/cache" "$d/gopath" 2>/dev/null
  rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath" "$d/src"
}
for c in go-oras go-yq; do
  H=$(find "$F/$c/hermeto/deps/gomod/pkg/mod/cache/download" -maxdepth 0)
  S=$W/proxy-$c-sans-info; cp -r "$H" "$S"; find "$S" -name '*.info' -delete
  cas "$c-closure" "$F/$c/src" "$F/$c/nous/deps/gomod/pkg/mod/cache/download"
  cas "$c-hermeto" "$F/$c/src" "$H"
  cas "$c-hermeto-sans-info" "$F/$c/src" "$S"
  echo "   $c : listes de sha256 égales sur les trois proxys : $(cat "$W/$c-closure.sha256" "$W/$c-hermeto.sha256" "$W/$c-hermeto-sans-info.sha256" | sort | uniq -c | awk '$1 != 3' | wc -l | sed 's/^0$/oui/')"
done
cas sample-app "$R/e2e/src" "$R/e2e/sortie/deps/gomod/pkg/mod/cache/download"
