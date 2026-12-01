#!/usr/bin/env bash
# Bornes restantes, effacement (01/12/2026), sur accord du propriétaire (« Oui, efface-les ») : les copies de banc nommées par
# la passe dans le store, gomod et NF, sans toucher aux entrées (ancienne sortie proxyVendor ciqkgcyx… et source iqip331m…).
# Usage : n-bornes2-nettoyage.sh sec|lancer
# Liste : pour GR, GC1, GC2, GC3 et GA, la copie valide (vrai hash) et la copie invalide (hash demandé) ; pour NF0, idem ; les
# sorties de NF1, NF1e et NF2e. Les chemins sont recalculés comme dans n-bornes2-relecture.sh. Le mode sec relève l'état, les
# racines et les référents hors de la liste ; le mode lancer passe la liste entière à nix-store --delete, qui refuse tout
# chemin encore vivant, puis relève l'état après. Rien d'autre n'est effacé (proxys altérés, sources, dérivations, GS1 : gardés).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi
}
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
GA_GOT=$(empreinte_obtenue "$W/n-gosum3/sorties/ga.log"); NH=$(empreinte_obtenue "$W/n-npm-fetch2/sorties/nf0.log")
L=()
for e in "gr $FAUX $VH" "gc1 $FAUX $VH" "gc2 $FAUX $VH" "gc3 $FAUX $VH" "ga $VH $GA_GOT"; do
  set -- $e; for x in "$2" "$3"; do L+=("$(fixe "$x" "cdx-temoin-n-gosum-$1-go-modules")"); done
done
for x in "$FAUX" "$NH"; do L+=("$(fixe "$x" cdx-temoin-npm-fetch-0-npm-deps)"); done
for e in nf1 nf1e nf2e; do
  L+=("$(grep -A1 "\] $e : vraie" "$F/resultats/cdx-temoin-n-npm-fetch2-1.log" | grep -o '/nix/store/[^ ]*' | head -1)")
done

h "mode $mode ; ${#L[@]} chemins"
for p in "${L[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|"") echo "  ARRÊT : entrée ou chemin vide dans la liste : '$p'"; exit 1;; esac
done
echo "  place du store avant : $(df -BM --output=used,avail /nix/store | tail -1)"
for p in "${L[@]}"; do
  r=""; f=""
  if nix path-info "$p" > /dev/null 2>&1; then
    r=$(nix-store -q --roots "$p" 2> /dev/null | wc -l)
    f=$(nix-store -q --referrers "$p" 2> /dev/null | grep -vxF -f <(printf '%s\n' "${L[@]}") | wc -l)
  fi
  echo "  $p : $(etat "$p") ; racines ${r:--} ; référents hors liste ${f:--}" | court
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes2-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes2-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
h "fin"
