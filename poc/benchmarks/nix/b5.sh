#!/usr/bin/env bash
# Banc B5 de Nix, à sec : Go amorcé par gccgo (surcouche de nixos-26.05).
# Prédictions : resultats/b5-predictions.md. Aucune construction. Méthode de
# B4 (b2-analyse.py), comparaison avec la fermeture de B4 (réévaluée ici).
# Usage : poc/benchmarks/nix/b5.sh 2>&1 | tee poc/benchmarks/nix/resultats/b5.log
set -euo pipefail
cd "$(dirname "$0")"
ICI=$PWD
W="$HOME/.cache/supply-chain-poc/nix-b5"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b5"
mkdir -p "$W"
echo "début : $(date -u +%FT%TZ)"
nix --version

[ -f b5/flake.lock ] || nix flake lock ./b5
python3 -c 'import json;n=json.load(open("b5/flake.lock"))["nodes"]["nixpkgs"]["locked"];print("verrou :",n["type"],n["url"],n.get("ref"),n["rev"],n["narHash"])'
python3 -c 'import json;a=json.load(open("b4/flake.lock"))["nodes"]["nixpkgs"]["locked"]["narHash"];b=json.load(open("b5/flake.lock"))["nodes"]["nixpkgs"]["locked"]["narHash"];print("narHash identique à B4 :",a==b)'

# Référence B4, réévaluée (même révision, sans surcouche).
for c in app image; do
  nix derivation show -r --offline "./b4#$c" > "$W/b4-$c.json"
  python3 -I "$ICI/b2-analyse.py" "$W/b4-$c.json" "B4 .#$c (référence)" "$W/b4-$c.noms" > /dev/null
done

# ---------------------------------------------------------------- H1, H4, H5
# Second passage (ajout demandé par le conseiller) : .#image et .#go.
for cible in app image go gccgo; do
  nix derivation show -r --offline "./b5#$cible" > "$W/$cible.json" 2> "$W/$cible.err"
  echo "H5 avertissements ou erreurs pour .#$cible : $(grep -v -c -E '^warning: Git tree .* is dirty$' "$W/$cible.err" || true)"
  python3 -I "$ICI/b2-analyse.py" "$W/$cible.json" "B5 .#$cible" "$W/$cible.noms"
done
echo "H4 dérivations de .#app : B4 $(wc -l < "$W/b4-app.noms"), B5 $(wc -l < "$W/app.noms")"
echo "H4 ajoutées par B5 : $(comm -13 "$W/b4-app.noms" "$W/app.noms" | wc -l) ; retirées : $(comm -23 "$W/b4-app.noms" "$W/app.noms" | wc -l)"
echo "H4 noms ajoutés :"
comm -13 "$W/b4-app.noms" "$W/app.noms" | sed -E 's/^[a-z0-9]{32}-//; s/\.drv$//' | sort | uniq -c | sed 's/^/   /'
echo "H4 noms retirés :"
comm -23 "$W/b4-app.noms" "$W/app.noms" | sed -E 's/^[a-z0-9]{32}-//; s/\.drv$//' | sort | uniq -c | sed 's/^/   /'
echo "H1 GOROOT_BOOTSTRAP de go-1.26.10 : $(python3 -I -c 'import json,sys;d=json.load(open(sys.argv[1]))["derivations"];v=[x for x in d.values() if x["name"]=="go-1.26.10"][0];e={**v.get("env",{}),**(v.get("structuredAttrs") or {})};print(e.get("GOROOT_BOOTSTRAP") or (e.get("env") or {}).get("GOROOT_BOOTSTRAP"))' "$W/app.json")"

echo "H4 dérivations de .#image : B4 $(wc -l < "$W/b4-image.noms"), B5 $(wc -l < "$W/image.noms") ; ajoutées $(comm -13 "$W/b4-image.noms" "$W/image.noms" | wc -l), retirées $(comm -23 "$W/b4-image.noms" "$W/image.noms" | wc -l)"
echo "H4 noms ajoutés à .#image : $(comm -13 "$W/b4-image.noms" "$W/image.noms" | sed -E 's/^[a-z0-9]{32}-//; s/\.drv$//' | sort | tr '\n' ' ')"

# ---------------------------------------------------------------- H2
for cible in app image go; do
  nix derivation show -r --offline "./b5#trace.$cible" 2> "$W/trace-$cible.err" > /dev/null
  echo "H2 paquets non source tracés pour .#$cible :"
  grep -o 'NONSOURCE .*' "$W/trace-$cible.err" | sort | uniq -c | sed 's/^/   /' || echo "   aucun"
done
echo "fin : $(date -u +%FT%TZ)"
