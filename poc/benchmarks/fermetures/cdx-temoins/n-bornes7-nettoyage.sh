#!/usr/bin/env bash
# Bornes restantes, sixième passe, effacement (01/12/2026) : les 5 copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…) ni aux proxys altérés. Le mode lancer n'est joué que sur
# accord du propriétaire. Usage : n-bornes7-nettoyage.sh sec|lancer
# Liste :
#   E5 : l'original invalide sous l'empreinte fausse, et la copie valide sous son vrai hash (« got: » lu au journal
#        n-nix-mismatch-1) ;
#   NV8 : la copie valide, au contenu altéré, sous le « got: » de NV5 (journal n-npm-fetch6-1) ;
#   NC0 : ses dépendances sous NH (nom de npm-fetch.nix), conformes, et sa sortie, recalculée par sa dérivation
#         (npm-consommateur.nix, sur la copie du scénario gardée par n-npm-fetch7.sh).
# Le mode sec relève l'état, les racines, les référents hors de la liste, la taille selon du et, pour un chemin valide, la
# taille de son NAR. Le mode lancer passe la liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis
# relève l'état après. Rien d'autre n'est effacé.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J6=$F/resultats/cdx-temoin-n-npm-fetch6-1.log; JE=$F/resultats/cdx-temoin-n-nix-mismatch-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
G5=$(grep -o '« got: » sha256-[^ ]*' "$J6" | head -1 | awk '{print $4}')
GE=$(grep -o '« got: » sha256-[^ ]*' "$JE" | head -1 | awk '{print $4}')
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi
}
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
SRC=$W/n-npm-fetch7/src
DC0=$(nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$SRC\"; npmDepsHash = \"$NH\"; nom = \"nc0\"; }).drvPath" 2> /dev/null)
L=("$(fixe "$FAUX" cdx-temoin-n-echec-e5)" "$(fixe "$GE" cdx-temoin-n-echec-e5)"
   "$(fixe "$G5" cdx-temoin-n-npm-nv5-npm-deps)"
   "$(fixe "$NH" cdx-temoin-npm-fetch-0-npm-deps)" "$(nix-store -q --outputs "$DC0" 2> /dev/null)")

h "mode $mode ; ${#L[@]} chemins ; NH = $NH ; « got: » de NV5 = $G5 ; « got: » de E5 (journal $(basename "$JE")) = $GE"
for p in "${L[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|"") echo "  ARRÊT : entrée, proxy altéré ou chemin vide dans la liste : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-echec-e5|*/nix/store/*-cdx-temoin-n-npm-nv5-npm-deps|*/nix/store/*-cdx-temoin-npm-fetch-0-npm-deps|*/nix/store/*-cdx-temoin-n-npm-nc0-0) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
done
echo "  place du store avant : $(df -BM --output=used,avail /nix/store | tail -1)"
for p in "${L[@]}"; do
  r=""; f=""; n=""
  if nix path-info "$p" > /dev/null 2>&1; then
    r=$(nix-store -q --roots "$p" 2> /dev/null | wc -l)
    f=$(nix-store -q --referrers "$p" 2> /dev/null | grep -vxF -f <(printf '%s\n' "${L[@]}") | wc -l)
    n=$(nix path-info --json "$p" 2> /dev/null | jq -r '[.. | objects | .narSize? // empty][0]')
  fi
  echo "  $p : $(etat "$p") ; racines ${r:--} ; référents hors liste ${f:--} ; NAR ${n:--} ; $( [ -e "$p" ] && du -sb "$p" | cut -f1 || echo 0) octets selon du ; $( [ -e "$p" ] && find "$p" -type f | wc -l || echo 0) fichiers" | court
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes7-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes7-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes7-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
h "fin"
