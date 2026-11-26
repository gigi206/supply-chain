#!/usr/bin/env bash
# Banc B7, sources : télécharge toutes les FOD de ./b5#go dans le store vierge
# de B7, sans substitut ni miroir (S1), puis retente les seules FOD en échec
# avec le miroir de nixpkgs indexé par empreinte (S2). Aucune construction
# n'est demandée, mais Nix tente celles dont dépendent les fetchers qui ont
# besoin d'un stdenv (843 dérivations annoncées au passage de 17:51:39Z).
# Prédictions : resultats/b7-predictions.md (additif).
# Usage : poc/benchmarks/nix/b7-sources.sh > poc/benchmarks/nix/resultats/b7-sources.log 2>&1
set -uo pipefail
cd "$(dirname "$0")"
W="$HOME/.cache/supply-chain-poc/nix-b7"
S="local?root=$W/racine"
echo "début : $(date -u +%FT%TZ)"

nix derivation show -r --store "$S" ./b5#go > "$W/go.json" 2>/dev/null
# Liste des FOD : dérivation, chemin de sortie, URL (env ou structuredAttrs).
python3 -I - "$W/go.json" > "$W/fod.tsv" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
d = d.get("derivations", d)
for k, v in sorted(d.items()):
    o = v.get("outputs", {})
    if len(o) != 1 or not next(iter(o.values())).get("hash"):
        continue
    e = dict(v.get("env", {}))
    for a, b in (v.get("structuredAttrs") or {}).items():
        e.setdefault(a, " ".join(b) if isinstance(b, list) and all(isinstance(x, str) for x in b) else b)
    sortie = e.get("out") or next(iter(o.values())).get("path", "")
    url = (e.get("urls") or e.get("url") or "-")
    url = url.split()[0] if isinstance(url, str) and url.split() else "-"
    print(f"/nix/store/{k.rsplit('/',1)[-1]}\t{sortie}\t{url}")
PY
echo "FOD de ./b5#go : $(wc -l < "$W/fod.tsv")"

manquantes() { # liste les FOD dont la sortie n'est pas valide dans le store vierge
  while IFS=$'\t' read -r drv out url; do
    nix path-info --store "$S" "$out" > /dev/null 2>&1 || printf '%s\t%s\t%s\n' "$drv" "$out" "$url"
  done < "$W/fod.tsv"
}

# S1 : sans substitut ni miroir.
cut -f1 "$W/fod.tsv" | sed 's/$/^*/' | xargs nix build --store "$S" --option substituters "" \
  --option hashed-mirrors "" --keep-going --no-link > /dev/null 2> "$W/s1.log"
manquantes > "$W/s1-manquantes.tsv"
echo "S1 FOD en échec sans miroir : $(wc -l < "$W/s1-manquantes.tsv")"
grep -E "hash mismatch|unable to download|HTTP error" "$W/s1.log" | cut -c1-200 | sed 's/^/   /' | head -20
cut -f1,3 "$W/s1-manquantes.tsv" | sed 's/^/S1 manquante : /'

# S2 : les seules FOD en échec, avec le miroir de nixpkgs indexé par empreinte.
if [ -s "$W/s1-manquantes.tsv" ]; then
  cut -f1 "$W/s1-manquantes.tsv" | sed 's/$/^*/' | xargs nix build --store "$S" --option substituters "" \
    --option hashed-mirrors "http://tarballs.nixos.org/" --keep-going --no-link > /dev/null 2> "$W/s2.log"
  grep -i -E "tarballs.nixos.org|hash mismatch|unable to download" "$W/s2.log" | cut -c1-200 | sed 's/^/   /' | head -20
  manquantes > "$W/s2-manquantes.tsv"
  echo "S2 FOD encore en échec avec le miroir : $(wc -l < "$W/s2-manquantes.tsv")"
  cut -f1,3 "$W/s2-manquantes.tsv" | sed 's/^/S2 manquante : /'
fi
echo "fin : $(date -u +%FT%TZ)"
