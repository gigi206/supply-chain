#!/usr/bin/env bash
# Jalon B19 (27/11/2026) : reproductibilité des sorties intermédiaires. Compare les NarHash des chemins construits sur place
# (« ultimate », hors .drv) communs à deux stores de banc. Sources (CA) comprises, comptées à part.
# Usage : poc/benchmarks/nix/repro-intermediaires.sh <store A> <store B>   (noms de dossiers sous ~/.cache/supply-chain-poc)
set -euo pipefail
export LC_ALL=C
T=$(mktemp -d); trap 'rm -rf -- "$T"' EXIT
echo "début : $(date -u +%FT%TZ) ; $1 contre $2"
for n in "$1" "$2"; do nix path-info --store "local?root=$HOME/.cache/supply-chain-poc/$n/racine" --all --json --json-format 1 > "$T/$n.json"; done
python3 -I - "$T/$1.json" "$T/$2.json" <<'PY'
import json, sys
a, b = (json.load(open(f)) for f in sys.argv[1:3])
ua = {p: v for p, v in a.items() if v.get("ultimate") and not p.endswith(".drv")}
ub = {p: v for p, v in b.items() if v.get("ultimate") and not p.endswith(".drv")}
com = sorted(set(ua) & set(ub)); diff = [p for p in com if ua[p]["narHash"] != ub[p]["narHash"]]
ca = sum(1 for p in com if ua[p].get("ca"))
print("construits sur place : A %d ; B %d ; communs %d (sources CA %d, sorties construites %d) ; NarHash différents : %d"
      % (len(ua), len(ub), len(com), ca, len(com) - ca, len(diff)))
for p in diff: print("  DIFFÉRENT " + p)
PY
echo "fin : $(date -u +%FT%TZ)"
