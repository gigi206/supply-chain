#!/usr/bin/env bash
# Y2 à Y5 : FOD fetchYarnBerryDeps (empreinte factice puis réelle), contenu du cache face à Hermeto, --rebuild.
set -uo pipefail
B=$HOME/.cache/supply-chain-argo-l3/test2-temoin
O=$B/sorties
S=/tmp/claude-1000/-home-gigi-Documents-git-github-gigi206-supply-chain/3776de81-f57a-4bf9-ac2a-9640164cba73/scratchpad/test2-out
E=$B/yarn-nix.nix
VH=$(cat "$O/pv-vendorHash.txt")
FAUX=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
H=/home/gigi/test2/hermeto-yarn-output/deps/yarn/cache
export LC_ALL=C
echo "## début : $(date -u +%FT%TZ)"
echo "## passe 1 : empreinte factice"
nix build --impure --no-link --print-out-paths --expr "(import $E { yarnHash = \"$FAUX\"; vendorHash = \"$VH\"; }).offlineCache" > "$O/y2-passe1.log" 2>&1
echo "code passe 1 : $?"
grep -E 'specified:|got:' "$O/y2-passe1.log"
grep -i -E 'error|wrong hash' "$O/y2-passe1.log" | grep -v 'hash mismatch' | head -5
YH=$(grep -E '^ *got:' "$O/y2-passe1.log" | awk '{print $2}' | tail -1)
[ -n "$YH" ] || { tail -25 "$O/y2-passe1.log"; exit 1; }
echo "$YH" > "$O/y2-yarnHash.txt"
echo "## passe 2 : empreinte fixée"
C=$(nix build --impure --no-link --print-out-paths --expr "(import $E { yarnHash = \"$YH\"; vendorHash = \"$VH\"; }).offlineCache" 2> "$O/y2-passe2.log")
echo "code passe 2 : $? ; sortie : $C"
echo "$C" > "$O/y2-offlineCache.txt"
ls "$C"
echo "zips : $(ls "$C/cache" | wc -l) ; taille : $(du -sh "$C" | cut -f1)"
cmp -s "$C/yarn.lock" /home/gigi/test2/traefik/webui/yarn.lock && echo "yarn.lock du cache = verrou" || echo "yarn.lock du cache DIFFÉRENT"
cmp -s "$C/missing-hashes.json" "$B/missing-hashes.json" && echo "missing-hashes.json du cache = celui de la recette" || echo "missing-hashes.json DIFFÉRENT"
echo "## Y3, Y4 : face au cache de Hermeto"
ls "$C/cache" | sort > "$S/nix-yarn-zips.txt"
ls "$H" | sort > "$S/hermeto-yarn-zips.txt"
echo "noms communs : $(comm -12 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt" | wc -l) ; Nix seul : $(comm -23 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt" | wc -l) ; Hermeto seul : $(comm -13 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt" | wc -l)"
echo "Hermeto seul :"; comm -13 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt" | head -5
egal=0; diff=0
while IFS= read -r n; do
  if cmp -s "$C/cache/$n" "$H/$n"; then egal=$((egal + 1)); else diff=$((diff + 1)); echo "différent : $n"; fi
done < <(comm -12 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt")
echo "communs identiques octet pour octet : $egal ; différents : $diff"
echo "Nix seul (exemples) :"; comm -23 "$S/nix-yarn-zips.txt" "$S/hermeto-yarn-zips.txt" | head -4
echo "## Y5 : --rebuild de la FOD"
echo "début rebuild : $(date -u +%FT%TZ)"
nix build --impure --no-link --rebuild --expr "(import $E { yarnHash = \"$YH\"; vendorHash = \"$VH\"; }).offlineCache" > "$O/y2-rebuild.log" 2>&1
echo "code rebuild : $?"; tail -3 "$O/y2-rebuild.log"
echo "## fin : $(date -u +%FT%TZ)"
