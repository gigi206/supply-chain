#!/usr/bin/env bash
# Bornes restantes, septième passe, effacement (01/12/2026) : les copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…, source de T1B source-gosum-altere), aux proxys altérés
# ni aux sources copiées par les évaluations. Le mode lancer n'est joué que sur accord du propriétaire.
# Usage : n-bornes8-nettoyage.sh sec|lancer
# Liste (un chemin absent du store n'y entre pas) :
#   T1B : la sortie, reconstruite par GC1 (empreinte X, journal n-gosum4-1) ;
#   NS0 : l'original sous l'empreinte fausse, et la copie sous son vrai hash (NH) ;
#   NV9 : l'original sous NH, et la copie au contenu altéré sous G9 (journal n-npm-fetch8-1) ;
#   NC0 : ses dépendances sous NH (nom de npm-fetch.nix) et sa sortie, recalculée par sa dérivation.
# Relevés sans être effacés : la copie au store du verrou NS (source src-ns) et ses référents ; les sorties de GC0 à GC2 et
# de NIC1, et le chemin demandé par NS1, qui doivent être absents.
# Le mode sec relève l'état, les racines, les référents hors de la liste, la taille selon du et, pour un chemin valide, la
# taille de son NAR. Le mode lancer passe la liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis
# relève l'état après. Rien d'autre n'est effacé.
# (corrigé le 01/12/2026, après le passage à sec n-bornes8-nettoyage-sec-1 : sous nullglob, posé par commun.sh, un motif sans
#  correspondance laissait ls -d sans argument, qui écrit « . » ; chaque sortie absente comptait donc 1 chemin. Le compte
#  se fait maintenant sur un tableau)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J8=$F/resultats/cdx-temoin-n-npm-fetch8-1.log; J4=$F/resultats/cdx-temoin-n-gosum4-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
G9=$(grep -o '^  G9 : sha256-[^ ]*' "$J8" | head -1 | awk '{print $3}')
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J4" | head -1 | awk '{print $6}')
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi
}
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
T=$W/n-npm-fetch8
DC0=$(nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$T/src\"; npmDepsHash = \"$NH\"; nom = \"nc0\"; }).drvPath" 2> /dev/null)
C=("$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)"
   "$(fixe "$FAUX" cdx-temoin-n-npm-ns0-npm-deps)" "$(fixe "$NH" cdx-temoin-n-npm-ns0-npm-deps)"
   "$(fixe "$NH" cdx-temoin-n-npm-ni1-npm-deps)" "$(fixe "$G9" cdx-temoin-n-npm-ni1-npm-deps)"
   "$(fixe "$NH" cdx-temoin-npm-fetch-0-npm-deps)" "$(nix-store -q --outputs "$DC0" 2> /dev/null)")
L=()
h "mode $mode ; NH = $NH ; G9 (journal $(basename "$J8")) = $G9 ; X (journal $(basename "$J4")) = $X"
for p in "${C[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|*-source-gosum-altere|"") echo "  ARRÊT : entrée, proxy altéré, source ou chemin vide : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-gosum-t1b-go-modules|*/nix/store/*-cdx-temoin-n-npm-ns0-npm-deps|*/nix/store/*-cdx-temoin-n-npm-ni1-npm-deps|*/nix/store/*-cdx-temoin-npm-fetch-0-npm-deps|*/nix/store/*-cdx-temoin-n-npm-nc0-0) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
  if [ -e "$p" ] || nix path-info "$p" > /dev/null 2>&1; then L+=("$p"); else echo "  hors liste, absent du store : $p" | court; fi
done
echo "  chemins dans la liste : ${#L[@]} ; place du store avant : $(df -BM --output=used,avail /nix/store | tail -1)"
for p in "${L[@]}"; do
  r=""; f=""; n=""
  if nix path-info "$p" > /dev/null 2>&1; then
    r=$(nix-store -q --roots "$p" 2> /dev/null | wc -l)
    f=$(nix-store -q --referrers "$p" 2> /dev/null | grep -vxF -f <(printf '%s\n' "${L[@]}") | wc -l)
    n=$(nix path-info --json "$p" 2> /dev/null | jq -r '[.. | objects | .narSize? // empty][0]')
  fi
  echo "  $p : $(etat "$p") ; racines ${r:--} ; référents hors liste ${f:--} ; NAR ${n:--} ; $( [ -e "$p" ] && du -sb "$p" | cut -f1 || echo 0) octets selon du ; $( [ -e "$p" ] && find "$p" -type f | wc -l || echo 0) fichiers" | court
done
SN=$(nix eval --impure --raw --expr "builtins.toString (builtins.path { path = /. + \"$T/src-ns\"; })" 2> /dev/null)
echo "  gardée : copie au store du verrou NS $(echo "$SN" | court) : $(etat "$SN") ; référents $(nix-store -q --referrers "$SN" 2> /dev/null | court | tr '\n' ' ')"
for c in gc0 gc1 gc2; do g=(/nix/store/*-cdx-temoin-n-gomod-$c-3.0.0-nix-proxyvendor); echo "  sortie de $c : ${#g[@]} chemin(s) dans le store"; done
g=(/nix/store/*-cdx-temoin-n-npm-nic1-0)
echo "  sortie de NIC1 : ${#g[@]} chemin(s) ; chemin demandé par NS1 : $(etat "$(fixe "$FAUX" cdx-temoin-n-npm-ns1-npm-deps)")"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes8-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes8-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes8-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-source-gosum-altere /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
