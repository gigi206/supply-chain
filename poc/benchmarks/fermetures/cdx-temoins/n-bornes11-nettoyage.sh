#!/usr/bin/env bash
# Bornes restantes, dixième passe, effacement (02/12/2026) : les copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…, sources source-gosum-altere), aux proxys altérés, ni
# aux sources copiées par les évaluations. Le mode lancer n'est joué que sur accord du propriétaire.
# Usage : n-bornes11-nettoyage.sh sec|lancer
# Liste (un chemin absent du store n'y entre pas). Les empreintes sont lues dans les journaux de lancement :
#   gomod : la sortie de T1B (empreinte X, journal n-gosum4-1), la FOD de GD (V0, nom cdx-temoin-n-gomod9-gd0-…), et, par
#           leurs dérivations (n-gomod11.nix), les sorties de GS0, GS1, GH2, GH3, GD2, GD3, PE0 et PE1, le dossier modifié
#           et la source avec vendor/ ; la FOD des modules et la source de peirates, substituées pour PE0 ;
#   npm   : la sortie de NAT (HS, ou le « got: » de NAT si le journal écrit « HS NON REPRODUITE »), l'original de NH0 et
#           de NAB sous cette empreinte et la copie de NH0 sous son « got: », les sorties de NATC et NH1, l'original de NVT
#           et de NA2T sous l'empreinte fausse et leurs copies sous leurs « got: », les sorties de NVTC et NA2TC,
#           l'original de NA20 sous le « got: » de NA2T et sa copie sous son « got: », la sortie de NA21.
# Le mode sec relève l'état, les racines, les référents hors de la liste et la taille selon du. Le mode lancer passe la
# liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis relève l'état après. Les dossiers de
# travail sous ~/.cache ne sont pas touchés par ce script.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
JN=$F/resultats/cdx-temoin-n-npm-fetch11-1.log
J4=$F/resultats/cdx-temoin-n-gosum4-1.log; J9=$F/resultats/cdx-temoin-n-gomod9-1.log
J30=$F/resultats/cdx-temoin-npm-fetch-2.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J4" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$J9" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
HN=$(grep -o 'HS NON REPRODUITE : « got: » de NAT sha256-[^ ]*' "$JN" | awk '{print $NF}' | head -1)
[ -n "$HN" ] && HS=$HN
got() { awk -v a="] $1 :" -v b="] $2 :" 'index($0, a){x=1} index($0, b){x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1; }
GH=$(got NH0 NAB); GV=$(got NVT NVTC); G2=$(got NA2T NA2TC); G20=$(got NA20 NA21)
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
EX="import $D/n-gomod11.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$W/n-gosum4/go.sum-gr\"; proxyAlt = \"$W/n-gosum4/proxy-altere\"; v0 = \"$V0\"; }"
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
sortie() { nix-store -q --outputs "$(nix eval --impure --raw --expr "$1" 2> /dev/null)" 2> /dev/null; }
etat() { local p=$1 v; if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi; if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
T=$W/n-npm-fetch11
cons() { # source nom empreinte nom-des-dépendances proxy [journalComplet] [version]
  echo "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$5\"; ${6:+journalComplet = true;} ${7:+versionRecup = $7;} }).drvPath"
}
P=http://127.0.0.1:18475; Q=http://127.0.0.1:18476
h "mode $mode ; X = $X ; V0 = $V0 ; HS = $HS$([ -n "$HN" ] && echo ' (« got: » de NAT)') ; NH0 ${GH:-absente} ; NVT ${GV:-absente} ; NA2T ${G2:-absente} ; NA20 ${G20:-absente}"
PSRC=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.src.outPath" 2> /dev/null)
PGM=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.goModules.outPath" 2> /dev/null)
C=()
C+=("$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)" "$(fixe "$V0" cdx-temoin-n-gomod9-gd0-3.0.0-go-modules)")
for e in 'consoCrochet { nom = "gs0"; modulesT1B = false; structures = true; }' 'consoCrochet { nom = "gs1"; modulesT1B = true; structures = true; }' \
         'consoCrochet { nom = "gh2"; modulesT1B = true; srcComplete = true; }' 'consoCrochet { nom = "gh3"; modulesT1B = true; crochet = false; }' \
         'consoVendor { nom = "gd2"; }' 'consoSrcVendor { nom = "gd3"; }' vendorModifie sourceVendor 'peirates { }' 'peirates { sansMod = true; }'; do
  C+=("$(sortie "(($EX).$e).drvPath")")
done
C+=("$PGM" "$PSRC")
C+=("$(fixe "$HS" cdx-temoin-n-npm-nat-npm-deps)" "$(fixe "$HS" cdx-temoin-n-npm-nh0-npm-deps)" "$(fixe "$HS" cdx-temoin-n-npm-nab-npm-deps)")
[ -n "$GH" ] && C+=("$(fixe "$GH" cdx-temoin-n-npm-nh0-npm-deps)")
C+=("$(sortie "$(cons "$T/src-sa" natc "$HS" nat "$Q")")")
[ -n "$GH" ] && C+=("$(sortie "$(cons "$T/src-sa" nh1 "$GH" nh0 "$P")")")
C+=("$(fixe "$FAUX" cdx-temoin-n-npm-nvt-npm-deps)" "$(fixe "$FAUX" cdx-temoin-n-npm-na2t-npm-deps)")
[ -n "$GV" ] && C+=("$(fixe "$GV" cdx-temoin-n-npm-nvt-npm-deps)" "$(sortie "$(cons "$T/src" nvtc "$GV" nvt "$Q" oui 2)")")
if [ -n "$G2" ]; then
  C+=("$(fixe "$G2" cdx-temoin-n-npm-na2t-npm-deps)" "$(sortie "$(cons "$T/src-sa" na2tc "$G2" na2t "$Q" "" 2)")" "$(fixe "$G2" cdx-temoin-n-npm-na20-npm-deps)")
  [ -n "$G20" ] && C+=("$(fixe "$G20" cdx-temoin-n-npm-na20-npm-deps)" "$(sortie "$(cons "$T/src-sa" na21 "$G20" na20 "$P" "" 2)")")
fi
L=()
for p in "${C[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|*-source-gosum-altere|"") echo "  ARRÊT : entrée, proxy altéré, source ou chemin vide : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-gosum-t1b-go-modules|*/nix/store/*-cdx-temoin-n-gomod9-gd0-3.0.0-go-modules|*/nix/store/*-cdx-temoin-n-gomod11-g[shd][0-3]-3.0.0|*/nix/store/*-cdx-temoin-n-gomod11-gd2-vendor-modifie|*/nix/store/*-cdx-temoin-n-gomod11-gd3-source|*/nix/store/*-peirates-1.29a|*/nix/store/*-peirates-1.29a-go-modules|"$PSRC"|*/nix/store/*-cdx-temoin-n-npm-n[ahv][tb0-9]*-npm-deps|*/nix/store/*-cdx-temoin-n-npm-n[ahv]*[0-9c]-0) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
  if [ -e "$p" ] || nix path-info "$p" > /dev/null 2>&1; then L+=("$p"); else echo "  hors liste, absent du store : $p" | court; fi
done
echo "  chemins dans la liste : ${#L[@]} ; place du store avant : $(df -BM --output=used,avail /nix/store | tail -1)"
for p in "${L[@]}"; do
  r=""; f=""
  if nix path-info "$p" > /dev/null 2>&1; then
    r=$(nix-store -q --roots "$p" 2> /dev/null | wc -l)
    f=$(nix-store -q --referrers "$p" 2> /dev/null | grep -vxF -f <(printf '%s\n' "${L[@]}") | wc -l)
  fi
  echo "  $p : $(etat "$p") ; racines ${r:--} ; référents hors liste ${f:--} ; $( [ -e "$p" ] && du -sb "$p" | cut -f1 || echo 0) octets selon du" | court
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes11-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes11-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes11-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-source-gosum-altere /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
