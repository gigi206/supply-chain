#!/usr/bin/env bash
# Banc B7 : rejoue depuis leur origine les sources que S1 n'a pas pu tester
# (bloquées en cascade), pour trouver toute autre source instable avant la
# construction longue. Se fait dans le store de l'HÔTE, qui tire de
# cache.nixos.org les outils des fetchers (curl, unzip…) : ce contrôle ne sert
# qu'à vérifier les origines, jamais à alimenter le store vierge.
# Méthode : la FOD est d'abord rendue présente sur l'hôte, puis
# `nix build --rebuild` la refait depuis son URL et compare l'empreinte.
# Témoin : le snapshot tinycc doit échouer (page de défi anti-robot).
# Usage : poc/benchmarks/nix/b7-origines.sh > poc/benchmarks/nix/resultats/b7-origines.log 2>&1
set -uo pipefail
W="$HOME/.cache/supply-chain-poc/nix-b7"
echo "début : $(date -u +%FT%TZ)"
grep -v -E 'stage0-posix-1.9.1-source|hex0-1.9.1' "$W/s1-manquantes.tsv" > "$W/origines.tsv"
echo "sources rejouées : $(wc -l < "$W/origines.tsv") (stage0-posix et hex0 exclus : pas d'URL)"
ok=0; ko=0
while IFS=$'\t' read -r drv out url; do
  if ! nix build --no-link "$drv^*" > /dev/null 2> "$W/o.err"; then
    echo "ABSENTE de l'hôte : $url"; ko=$((ko+1)); continue
  fi
  if nix build --no-link --rebuild "$drv^*" > /dev/null 2> "$W/o.err"; then
    echo "CONFORME : $url"; ok=$((ok+1))
  else
    echo "ÉCHEC : $url : $(grep -m1 -E 'hash mismatch|unable to download|error:' "$W/o.err" | cut -c1-160)"; ko=$((ko+1))
  fi
done < "$W/origines.tsv"
echo "bilan : $ok conformes, $ko en échec"
echo "fin : $(date -u +%FT%TZ)"
