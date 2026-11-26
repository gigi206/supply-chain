#!/usr/bin/env bash
# Banc B4 de Nix, à sec : sample-app évaluée sur nixos-26.05 (stdenv depuis
# hex0), nixpkgs épinglé sur git en clone superficiel. Prédictions :
# resultats/b4-predictions.md. Aucune construction ; seul accès réseau : le
# clone de nixpkgs au verrouillage. Analyse : b2-analyse.py (méthode de B2).
# Usage : poc/benchmarks/nix/b4.sh 2>&1 | tee poc/benchmarks/nix/resultats/b4.log
set -euo pipefail
cd "$(dirname "$0")"
ICI=$PWD
W="$HOME/.cache/supply-chain-poc/nix-b4"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b4"
mkdir -p "$W"

echo "début : $(date -u +%FT%TZ)"
nix --version

# ---------------------------------------------------------------- G1
CACHE="$HOME/.cache/nix"
avant=$(du -sb "$CACHE" | cut -f1)
t0=$(date +%s)
if [ -f b4/flake.lock ]; then
  echo "G1 verrou déjà présent : le clone n'est pas refait (mesure du premier passage, 17:26:26Z, consignée dans resultats/b4.md : ce journal ne la contient pas)"
else
  nix flake lock ./b4
fi
t1=$(date +%s)
apres=$(du -sb "$CACHE" | cut -f1)
echo "G1 durée du verrouillage : $((t1 - t0)) s"
echo "G1 croissance de ~/.cache/nix : $(( (apres - avant) / 1048576 )) Mio (total $((apres / 1048576)) Mio)"
python3 -c 'import json;n=json.load(open("b4/flake.lock"))["nodes"]["nixpkgs"]["locked"];print("G1 verrou :",n["type"],n["url"],n["rev"],n["narHash"],"shallow="+str(n.get("shallow")))'
NPS=$(nix eval --offline --raw --impure --expr "(builtins.getFlake (toString $ICI/b4)).inputs.nixpkgs.outPath")
echo "G1 source dans le store : $NPS, $(nix path-info -S "$NPS" | awk '{print $2}') octets"

# ---------------------------------------------------------------- G2, G3
for cible in app image; do
  nix derivation show -r --offline "./b4#$cible" > "$W/$cible.json"
  python3 -I "$ICI/b2-analyse.py" "$W/$cible.json" "26.05 .#$cible" "$W/$cible.noms"
done
echo "G3 .#image ajoute $(comm -13 "$W/app.noms" "$W/image.noms" | wc -l) dérivations à .#app"
for n in bootstrap-tools busybox hex0-seed; do
  echo "G2 dérivations de .#image dont le nom contient $n : $(grep -c -- "$n" "$W/image.noms" || true)"
done

# ---------------------------------------------------------------- G4
for cible in app image; do
  nix derivation show -r --offline "./b4#trace.$cible" 2> "$W/trace-$cible.err" > /dev/null
  echo "G4 paquets non source tracés pour .#$cible (nombre d'évaluations : nom) :"
  grep -o 'NONSOURCE .*' "$W/trace-$cible.err" | sort | uniq -c | sed 's/^/   /'
done

# ---------------------------------------------------------------- G5
echo "G5 dérivations de build de .#image dont le nom contient musl : $(grep -c musl "$W/image.noms" || true)"
grep musl "$W/image.noms" | sed -E 's/^[a-z0-9]{32}-//; s/\.drv$//' | sort -u | tr '\n' ' ' | sed 's/^/G5 noms : /'
echo
echo "fin : $(date -u +%FT%TZ)"
