#!/usr/bin/env bash
# Ensemble des modules récupérés par Nix (proxyVendor : fichiers .zip) contre les 412 de Hermeto (type=module).
# Puis nettoyage des gros dossiers de travail (copies de source, caches) ; sorties/ et proxyvendor.nix gardés.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
M=$(cat "$O/pv-goModules.txt")
export LC_ALL=C
echo "## date : $(date -u +%FT%TZ)"
# chemin/@v/version.zip -> chemin@version ; décodage « !x » -> « X » (encodage des majuscules du cache)
find "$M" -name '*.zip' | sed -E "s#^$M/##; s#/@v/#@#; s#\.zip\$##" \
  | perl -pe 's/!([a-z])/uc($1)/ge' | tr 'A-Z' 'a-z' | sed 's/+incompatible/%2bincompatible/' | sort -u > "$O/nix-zips.txt"
echo "zips Nix : $(wc -l < "$O/nix-zips.txt") ; Hermeto (type=module) : $(wc -l < "$S/h.txt")"
echo "communs : $(comm -12 "$O/nix-zips.txt" "$S/h.txt" | wc -l) ; Nix seul : $(comm -23 "$O/nix-zips.txt" "$S/h.txt" | wc -l) ; Hermeto seul : $(comm -13 "$O/nix-zips.txt" "$S/h.txt" | wc -l)"
comm -3 "$O/nix-zips.txt" "$S/h.txt" | head -6
echo "## nettoyage"
du -sh "$B"/* 2> /dev/null
chmod -R u+w "$B/pv-gomodcache" 2> /dev/null
rm -rf "$B/pv-gomodcache" "$B/pv-gopath" "$B/gocache" "$B/vendor-src" "$B/pv-src" "$B/pv-src-git" "$B/gomodcache-vide" "$B/gopath"
echo "après :"; du -sh "$B"/* 2> /dev/null
