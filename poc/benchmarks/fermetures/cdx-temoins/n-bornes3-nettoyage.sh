#!/usr/bin/env bash
# Bornes restantes, deuxième passe, effacement (01/12/2026), sur accord du propriétaire (« Oui, efface-les ») : les 6 copies de
# banc nommées dans le store, sans toucher aux entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…) ni aux proxys
# altérés (sj2wpjg6… et les trois de la passe précédente). Usage : n-bornes3-nettoyage.sh sec|lancer
# Liste : T0, copie valide (empreinte X) et copie invalide (empreinte fausse) ; T1B ; NV0, copie valide et copie invalide ; NV1.
# Les chemins sont recalculés comme dans n-bornes3-relecture.sh. Le mode sec relève l'état, les racines et les référents hors de
# la liste ; le mode lancer passe la liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis relève
# l'état après. Rien d'autre n'est effacé.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
JG=$F/resultats/cdx-temoin-n-gosum4-1.log; JN=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi
}
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
X=$(grep -o 'got: » de Nix sha256-[^ ]*' "$JG" | head -1 | awk '{print $5}')
NH=$(grep -o '« got: » sha256-[^ ]*' "$JN" | tail -1 | awk '{print $4}')
L=("$(fixe "$X" cdx-temoin-n-gosum-t0-go-modules)" "$(fixe "$FAUX" cdx-temoin-n-gosum-t0-go-modules)"
   "$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)"
   "$(fixe "$NH" cdx-temoin-npm-fetch-0-npm-deps)" "$(fixe "$FAUX" cdx-temoin-npm-fetch-0-npm-deps)"
   "$(grep -o '^  dérivation : /nix/store/[^ ]*construction[^ ]*\.drv' "$JN" | awk '{print $3}' | xargs -r nix-store -q --outputs)")

h "mode $mode ; ${#L[@]} chemins ; X = $X ; NV0 = $NH"
for p in "${L[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|"") echo "  ARRÊT : entrée, proxy altéré ou chemin vide dans la liste : '$p'"; exit 1;; esac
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
nix-store --delete "${L[@]}" > "$W/n-bornes3-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes3-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
h "fin"
