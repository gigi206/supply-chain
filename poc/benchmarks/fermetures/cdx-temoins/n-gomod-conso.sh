#!/usr/bin/env bash
# Bornes restantes, septième passe, gomod (01/12/2026) : la construction qui consomme la FOD goModules de T1B.
# T1B (deuxième passe des bornes restantes, journal n-gosum4-1) : contenu altéré de cloud.google.com/go/auth/oauth2adapt
# v0.3.1, ligne h1 du zip retirée de go.sum, GOSUMDB=off, vendorHash relevé sur le contenu altéré : go et Nix acceptent,
# la FOD est valide. Seule la FOD avait été mesurée. Usage : n-gomod-conso.sh sec|lancer
#   GC0 : source de T1B (go.sum sans la ligne), modules d'origine (ancienne sortie, non altérée) : témoin apparié ;
#   GC1 : source de T1B, FOD de T1B : le consommateur tel que T1B le laisse ;
#   GC2 : source d'origine (go.sum avec la ligne), FOD de T1B : go.sum rétabli, la FOD gardée sous la même empreinte.
# Le go.sum de GR et le proxy altéré sont refaits par n-gosum4.sh en mode sec (sans construction) ; la dérivation de T1B
# recalculée doit être celle du journal n-gosum4-1. Le mode sec ne construit rien. Le mode lancer construit GC0, GC1 et
# GC2, chacun sous une garde de 1800 s, avec --max-jobs 1 et --cores 6. Ne sont comptées que les lignes du journal de
# Nix préfixées par le nom de la dérivation (Nix répète la fin du journal dans son message d'erreur).
# (corrigé le 01/12/2026, après le passage à sec n-gomod-conso-sec-1 : la FOD de T1B a des attributs structurés (module.nix, l. 103) ; sa
#  source se lit dans structuredAttrs, et non dans env, où le passage comparait une valeur absente)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-gomod-conso; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
J=$F/resultats/cdx-temoin-n-gosum4-1.log
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J" | head -1 | awk '{print $6}')
GR=$W/n-gosum4/go.sum-gr; ALT=$W/n-gosum4/proxy-altere
MOD=cloud.google.com/go/auth/oauth2adapt
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
ev() { nix eval --impure --raw --expr "((import $D/n-gomod-conso.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$GR\"; proxyAlt = \"$ALT\"; $1 }).$2).drvPath" 2>> "$O/eval.err"; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présente || echo absente), valide"; else echo "$([ -e "$1" ] && echo présente || echo absente), invalide"; fi; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }

h "mode $mode ; X, « got: » de T0 (journal $(basename "$J")) : $X ; vendorHash de X3' : $VH"
h "go.sum de GR et proxy altéré refaits par n-gosum4.sh sec"
bash "$D/n-gosum4.sh" sec > "$O/gosum4-sec.log" 2>&1; echo "  code $?"
grep -E 'module :|GR : ligne|zip altéré : fichier|h1 du zip altéré|identique|inchangée|proxy altéré dans le store|fin du mode sec' "$O/gosum4-sec.log" | court | cut -c1-220 | sed 's/^/  /'
echo "  go.sum de GR : $([ -f "$GR" ] && echo présent || echo ABSENT) ; lignes du module dans go.sum de GR : $(grep -c "^$MOD " "$GR") ; dans go.sum d'origine : $(grep -c "^$MOD " /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/go.sum)"

h "dérivations"
D1B=$(ev "" t1b); DB=$(ev "" base); DN=$(ev "" conso)
A1B=$(grep -o 'dérivation : /nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv' "$J" | head -1 | awk '{print $3}')
echo "  T1B recalculée : $(echo "$D1B" | court) ; égale à celle du journal : $([ "$D1B" = "$A1B" ] && echo oui || echo NON)"
P1B=$(nix-store -q --outputs "$D1B"); echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B")"
DX=$(nix eval --impure --raw --expr "(import $F/test2-temoins/proxyvendor.nix { vendorHash = \"$VH\"; }).drvPath" 2>> "$O/eval.err")
echo "  recette d'origine : $(echo "$DB" | court) ; égale à proxyvendor.nix évalué seul : $([ "$DB" = "$DX" ] && echo oui || echo NON) ; sortie $(nix-store -q --outputs "$DB" | court) : $(etat "$(nix-store -q --outputs "$DB")")"
echo "  témoin neutre (goModules remis à sa valeur) : égal à la recette d'origine : $([ "$DN" = "$DB" ] && echo oui || echo NON)"
declare -A DV
DV[gc0]=$(ev 'nom = "gc0"; sourceGr = true;' conso)
DV[gc1]=$(ev 'nom = "gc1"; sourceGr = true; modulesT1B = true;' conso)
DV[gc2]=$(ev 'nom = "gc2"; modulesT1B = true;' conso)
envj "$DB" > "$O/base.json"; envj "$D1B" > "$O/t1b.json"
for n in gc0 gc1 gc2; do
  envj "${DV[$n]}" > "$O/$n.json"
  echo "  $n : $(echo "${DV[$n]}" | court) ; clés d'env qui diffèrent de la recette d'origine : $(diffenv "$O/base.json" "$O/$n.json")"
  echo "    goModules $(jq -r .env.goModules "$O/$n.json" | court) (ancienne sortie : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$ANCIEN" ] && echo oui || echo non) ; sortie de T1B : $([ "$(jq -r .env.goModules "$O/$n.json")" = "$P1B" ] && echo oui || echo non)) ; src égale à celle de T1B : $([ "$(jq -r .env.src "$O/$n.json")" = "$(jq -r ".structuredAttrs.src // .env.src" "$O/t1b.json")" ] && echo oui || echo non) ; à celle d'origine : $([ "$(jq -r .env.src "$O/$n.json")" = "$(jq -r .env.src "$O/base.json")" ] && echo oui || echo non) ; GOFLAGS « $(jq -r .env.GOFLAGS "$O/$n.json") » ; subPackages « $(jq -r '.env.subPackages // "absent"' "$O/$n.json") »"
  echo "    à sec : « $(nix build --dry-run "${DV[$n]}^*" 2>&1 | grep -A4 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

releve() { # cas
  local n; n=$(jq -r .env.pname "$O/$1.json")
  echo "  lignes préfixées par $n : $(prefixees "$1" "$n" | wc -l)"
  for m in 'missing go.sum entry' 'checksum mismatch' 'SECURITY ERROR' 'downloaded:' "$MOD"; do printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$n" | grep -c -- "$m")"; done
  prefixees "$1" "$n" | grep -E 'missing go.sum|verifying|downloaded:|go.sum:|SECURITY|imported by|error' | awk '!vu[$0]++' | head -8 | court | cut -c1-300 | sed 's/^/    | /'
  echo "  lignes préfixées par cdx-temoin-n-gosum-t1b-go-modules : $(prefixees "$1" cdx-temoin-n-gosum-t1b-go-modules | wc -l)"
}
for n in gc0 gc1 gc2; do
  h "$n : construction"
  s=$(nix-store -q --outputs "${DV[$n]}"); echo "  sortie attendue $(echo "$s" | court) : $(etat "$s") ; sortie de T1B : $(etat "$P1B")"
  debut=$(date +%s)
  timeout 1800 nix build -L --no-link --max-jobs 1 --cores 6 --print-out-paths "${DV[$n]}^*" > "$O/$n.out" 2> "$O/$n.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$n.log") ; dont T1B : $(grep -c "building '/nix/store/[a-z0-9]*-cdx-temoin-n-gosum-t1b-go-modules.drv'" "$O/$n.log")"
  releve "$n"
  echo "  sortie $(echo "$s" | court) : $(etat "$s")"
  echo "  sortie de T1B $(echo "$P1B" | court) : $(etat "$P1B") ; dériveur $(nix-store -q --deriver "$P1B" 2> /dev/null | court)$([ -e "$P1B" ] && echo " ; zip du module égal au zip altéré : $(cmp -s "$P1B/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON) ; .ziphash $(cat "$P1B/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent)")"
done
h "fin"
