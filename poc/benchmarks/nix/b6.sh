#!/usr/bin/env bash
# Banc B6 de Nix : construction réelle de la chaîne Go de B5 (gccgo -> 1.20.14
# -> 1.22.12 -> 1.24.13 -> 1.26.10), stdenv et gccgo substitués depuis
# cache.nixos.org. Puis comparaison fichier par fichier avec le go-1.26.10 de
# nixpkgs (amorcé par le binaire go.dev). Prédictions : resultats/b6-predictions.md.
# Usage : poc/benchmarks/nix/b6.sh > poc/benchmarks/nix/resultats/b6.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
W="$HOME/.cache/supply-chain-poc/nix-b6"
mkdir -p "$W"
echo "début : $(date -u +%FT%TZ)"

# K1 à K3 : construction, journal complet de Nix à part (volumineux).
if nix build --no-link --print-out-paths -L ./b5#go > "$W/go-b5.out" 2> "$W/build.log"; then
  echo "K1-K3 construction : RÉUSSIE à $(date -u +%FT%TZ)"
else
  echo "K1-K3 construction : ÉCHEC à $(date -u +%FT%TZ)"
  grep -E '^error|error:|failed' "$W/build.log" | head -20
  tail -40 "$W/build.log"
  exit 1
fi
GO_B5=$(cat "$W/go-b5.out")
echo "go de B5 : $GO_B5"
nix-store -q --tree "$(nix path-info --derivation ./b5#go)" | grep -E 'go-amorce|gccgo' | head -8 | sed 's/^/arbre : /'
# Fermeture d'exécution : aucune trace de l'amorce attendue (disallowedReferences).
# Premier passage (17:39:48Z) : ce grep sans résultat arrêtait le script (pipefail).
echo "chaîne dans la fermeture d'exécution de go : $(nix path-info -r "$GO_B5" | grep -c -E 'go-amorce|gccgo' || true)"
"$GO_B5/bin/go" version

# K4 : go-1.26.10 de nixpkgs, même révision, amorcé par le binaire go.dev.
GO_NIX=$(nix build --no-link --print-out-paths --impure --expr \
  "(builtins.getFlake (toString $PWD/b4)).inputs.nixpkgs.legacyPackages.x86_64-linux.go_1_26")
echo "go de nixpkgs : $GO_NIX"
"$GO_NIX/bin/go" version
python3 -I - "$GO_B5" "$GO_NIX" <<'PY'
import hashlib, os, sys
a, b = sys.argv[1], sys.argv[2]
motif = b"/nix/store/" + b"x" * 32 + b"-go-1.26.10"
def empreintes(racine):
    res = {}
    for d, _, fs in os.walk(racine):
        for f in fs:
            p = os.path.join(d, f)
            rel = os.path.relpath(p, racine)
            if os.path.islink(p):
                res[rel] = "lien:" + os.readlink(p).replace(racine, "@")
                continue
            data = open(p, "rb").read().replace(racine.encode(), motif)
            res[rel] = hashlib.sha256(data).hexdigest()
    return res
ea, eb = empreintes(a), empreintes(b)
communs = sorted(set(ea) & set(eb))
diff = [f for f in communs if ea[f] != eb[f]]
print(f"K4 fichiers : B5 {len(ea)}, nixpkgs {len(eb)}, communs {len(communs)}, "
      f"seulement B5 {len(set(ea) - set(eb))}, seulement nixpkgs {len(set(eb) - set(ea))}")
print(f"K4 fichiers communs différents (chemins de store neutralisés) : {len(diff)}")
for f in diff[:30]:
    print("   " + f)
PY
echo "fin : $(date -u +%FT%TZ)"
