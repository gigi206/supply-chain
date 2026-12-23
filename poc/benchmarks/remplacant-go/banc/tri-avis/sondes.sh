#!/usr/bin/env bash
# Rejoue toutes les sondes du tri, en parallèle ; chaque journal porte les heures de sa propre commande.
# Usage : bash sondes.sh <dossier de travail> <closure>
set -u
T=$1 C=$2; ici=$(cd "$(dirname "$0")" && pwd); O=$T/sondes; F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
. ~/.cache/supply-chain-argo-l3/remplacant-go/image-prefetch/chemins.env
N=$(ls -d /nix/store/*-nodejs-slim-22.24.0-npm)/lib/node_modules/npm/node_modules
rm -r -f -- "${O:?}"; mkdir -p "$O/j"
s() { local n=$1; shift; { echo "== $n, début $(date -u +%FT%TZ)"; "$@"; echo "== $n, code $?, fin $(date -u +%FT%TZ)"; } > "$O/j/$n.txt" 2>&1; }
pax() { local c; for c in temoin blocage profond ancetre descendant; do "$no/bin/node" "$ici/pax.cjs" "$N" "$O/pax" "$c"; done; }
modules() { local p; for p in "chalk $F/git/npm-chalk/src" "setup-node $F/npm-setup-node/depot"; do bash "$ici/npmci.sh" "$ici" "${p#* }" "${p%% *}" 2>&1 | grep -E '^code|chargés|^  [^ ]+ +[0-9]+$'; done; }
appels() {
  local f s R=$T/racine/nix/store
  for s in catopen glob; do echo "$s, hors glibc : $(while read -r f; do case $f in *glibc-2.44*) ;; *) objdump -T "$f" 2>/dev/null | grep -qE "\*UND\*.* $s\$" && basename "$f" ;; esac; done < "$O/symb/elf2.txt" | tr '\n' ' ')"; done
  for f in git-http-push git-remote-http; do echo "$f, fonctions d'expat : $(objdump -T "$(find "$R" -path '*git-core*' -name $f -type f | head -1)" | grep -oE 'XML_[A-Za-z]+' | sort -u | tr '\n' ' ')"; done
  for f in "$R"/*nodejs-slim-22*/bin/node "$R"/*icu4c*/lib/libicui18n.so.78.3; do echo "$(basename "$f"), ucnv_* : $(objdump -T "$f" 2>/dev/null | grep -oE 'ucnv_[a-zA-Z]+' | sort -u | tr '\n' ' ')"; done
  echo "setuid ou setgid dans les couches : $(for f in "$T"/oci/blobs/sha256/*; do tar -tvf "$f" 2>/dev/null; done | grep -cE '^-(..[sS]|.....[sS])')"
  echo "locales : $(ls "$R"/*glibc*/lib/locale | tr '\n' ' ') ; ldd, login, mount hors busybox : $(find "$R" -not -path '*busybox*' \( -name ldd -o -name login -o -name mount \) | wc -l)"
}
correctifs() {
  local P c; P=$(ls /nix/store/s6y2jn1xlb88hj54n7xfj3130mhr3h15-source/pkgs/development/libraries/glibc/2.44-master.patch)
  for c in 100290 115819 18374 19499 77117 80489 84243 8674 89092 97399; do echo "CVE-2026-$c : $(grep -nE "CVE-2026-$c" "$P" | grep -vE '^[0-9]+: ?-' | head -2 | cut -c1-150 | tr '\n' ' ')"; done
  echo "CVE-2026-19542 : tdelete, pile fixe $(grep -c 'enum { stacksize = 2 \* UINTPTR_WIDTH }' "$P")"; echo "CVE-2026-86805 : $(grep -c 'elf: Open the normalized \$ORIGIN rpath in AT_SECURE programs (BZ 34360)' "$P")"
}
preuves() {
  local G=$T/racine/usr/local/go
  echo "paquets golang.org/x/text liés dans closure : $(cd "$ici/../../fermeture" && env GOROOT="$G" GOTOOLCHAIN=local GOPROXY=off GOCACHE="$O/cache-go" CGO_ENABLED=0 "$G/bin/go" list -deps ./cmd/closure | grep -oE 'x/text/.*' | tr '\n' ' ')"
  echo "norm.Iter dans les sources de Go, hors du paquet norm : $(grep -rnE 'norm\.Iter' "$G/src" --include='*.go' | grep -vc '/unicode/norm/')"
  echo "fonctions de norm employées par idna : $(grep -ohE 'norm\.NFC\.[A-Za-z]+' "$G/src/vendor/golang.org/x/net/idna/idna.go" | sort -u | tr '\n' ' ')"
  echo "chemins du magasin sans composant Nix : $(comm -23 <(ls "$T/racine/nix/store" | sort -u) <(jq -r '.artifacts[]|select(.type=="nix")|.metadata.path // .locations[0].path' "$T/sbom-image.json" | grep -oE '[a-z0-9]{32}-[^/]+' | sort -u) | wc -l)"
  echo "binaires qui chargent libmount, hors util-linux : $(while read -r f; do case $f in *util-linux*) ;; *) objdump -p "$f" 2>/dev/null | grep -q 'NEEDED.*libmount' && basename "$f" ;; esac; done < "$O/symb/elf2.txt" | wc -l)"
}
symb() { mkdir -p "$O/symb"; bash "$ici/symb.sh" "$T/racine" "$O/symb"; appels; preuves; }
s filtre "$no/bin/node" "$ici/filtre.cjs" "$N" "$O/filtre" & s modules modules & s symboles symb & s norm bash "$ici/normessai.sh" & s correctifs correctifs & s encodage bash "$ici/encodage.sh" "$O/encodage" "$T/racine" &
{ s pax pax; s closure bash "$ici/piege.sh" "$O/piege" "$O/pax" "$C"; } &
wait; cat "$O"/j/{filtre,pax,closure,encodage,modules,symboles,norm,correctifs}.txt
