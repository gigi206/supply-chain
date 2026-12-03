#!/usr/bin/env bash
# Brique 11, après J3 : compléments locaux demandés par la relecture du conseiller (hôte seul, sans réseau)
#   1. Go inscrit-il -ldflags dans le buildinfo quand -trimpath est actif ? (programme d'une ligne, go1.27.3 de mise)
#   2. lignes build complètes de zot et ec (mise), et présence de la table des symboles
#   3. classement des couches autres que le binaire des 13 images de Tekton : contenu de premier niveau, taille, partage
#   4. identité du go1.27.3 employé en J3 (module de mise, tâche outils:go-1.27) : ziphash et trace sumdb
# Journal : resultats/j3-complements.log ; rien n'est gardé.
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
T=$HOME/.cache/supply-chain-poc/11/complements
M=$HOME/.cache/supply-chain-poc/outils/gomodcache
G=$M/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64
O8=$HOME/.cache/supply-chain-poc/08/telechargements/oci
TSV=$repo/poc/bricks/08-trust-plane/resultats/tekton-images.tsv
[ -e "$T" ] && { echo "NON JUGÉ : $T existe déjà"; exit 3; }
mkdir -p "$T/p"
{
  echo "# j3-complements.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) (hôte seul, sans réseau)"
  echo "## 1. -ldflags et -trimpath (go1.27.3)"
  printf 'module exemple\n\ngo 1.27\n' > "$T/p/go.mod"; printf 'package main\n\nvar v string\n\nfunc main() { println(v) }\n' > "$T/p/main.go"
  for o in "-trimpath" ""; do
    unshare --map-root-user --net env -i HOME="$T" PATH="$G/bin:/usr/bin:/bin" GOROOT="$G" GOTOOLCHAIN=local GOPROXY=off GOENV=off \
      GOTELEMETRY=off GOCACHE="$T/gocache" GOFLAGS=-buildvcs=false CGO_ENABLED=0 bash -c 'cd "$1" && go build $2 -ldflags "-s -w -X main.v=1" -o "$3"' _ "$T/p" "$o" "$T/b" \
      || { echo "KO   construction ($o)"; continue; }
    echo "options [${o:-sans -trimpath}] -ldflags \"-s -w -X main.v=1\" : lignes build inscrites : $("$G/bin/go" version -m "$T/b" | grep -P '^\tbuild\t' | cut -f3 | tr '\n' ' ')"
  done
  echo "## 2. zot et ec (mise) : lignes build complètes, table des symboles"
  for n in zot ec; do
    b=$(mise which "$n" 2>/dev/null)
    echo "$n : $("$G/bin/go" version -m "$b" | grep -P '^\tbuild\t' | cut -f3 | grep -v '^vcs.time' | tr '\n' ' ')"
    echo "$n : $(file -b "$b" | grep -o 'not stripped\|stripped' | head -1) ; sections .symtab : $(readelf -S "$b" 2>/dev/null | grep -c '\.symtab')"
  done
  echo "## 3. couches autres que la dernière, sur les 13 images de Tekton (Chains compris)"
  awk -F'\t' 'NR > 1 && $1 ~ /^ghcr.io\/tektoncd\// {print $1 "\t" $3 "\t" $4}' "$TSV" | while IFS=$'\t' read -r src a m; do
    dep=${m#*/}; dep=${dep%@*}; mf=$O8/$dep/blobs/sha256/${a#sha256:}
    echo "manifeste ${src##*/} : annotations $(jq -c '.annotations // {}' "$mf" | cut -c1-200)"
    jq -r '.layers[:-1][] | "\(.digest[7:])\t\(.size)"' "$mf" | while IFS=$'\t' read -r d s; do
      printf '%s\t%s\t%s\t%s\n' "${d:0:12}" "$s" "${src##*/}" "$O8/$dep/blobs/sha256/$d"
    done
  done > "$T/couches.tsv" 2>&1
  grep '^manifeste' "$T/couches.tsv" | sort | uniq -c | sort -rn | head -3 | sed 's/^/  /'
  grep -v '^manifeste' "$T/couches.tsv" | sort -u -k1,1 | while IFS=$'\t' read -r d s img f; do
    echo "couche $d : $s octets ; images : $(grep -c "^$d	" "$T/couches.tsv") ; premier niveau : $(tar -tzf "$f" 2>/dev/null | sed 's#^\./##; s#^/##' | cut -d/ -f1-2 | sort -u | head -8 | tr '\n' ' ')"
  done
  echo "## 4. go1.27.3 employé en J3 : module de mise (tâche outils:go-1.27)"
  echo "ziphash : $(cat "$M/cache/download/golang.org/toolchain/@v/v0.0.1-go1.27.3.linux-amd64.ziphash")"
  echo "trace sumdb : $(grep 'toolchain v0.0.1-go1.27.3.linux-amd64 h1:' "$M/cache/download/sumdb/sum.golang.org/lookup/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64" 2>/dev/null || echo absente)"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" | tee "$here/resultats/j3-complements.log"
chmod -R u+w "$HOME/.cache/supply-chain-poc/11/complements" && find "$HOME/.cache/supply-chain-poc/11/complements" -delete
