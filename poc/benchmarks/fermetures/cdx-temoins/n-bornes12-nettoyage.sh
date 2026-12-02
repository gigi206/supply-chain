#!/usr/bin/env bash
# Bornes restantes, onzième passe, effacement (02/12/2026) : les copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…, interface web 5y4fk35m…, sources source-gosum-altere),
# aux proxys altérés (proxy-altere, proxy-altere-pe), ni aux sources copiées par les évaluations. Le mode lancer n'est
# joué que sur accord du propriétaire.
# Usage : n-bornes12-nettoyage.sh sec|lancer
# Liste (un chemin absent du store n'y entre pas). Les empreintes sont lues dans les journaux de lancement :
#   gomod : T1B (X) et GK (X), PF0 (empreinte de peirates HP), la source de peirates, le chemin demandé de PF1 et de PF2
#           sous HP et la copie de PF2 sous son « got: », fodGd (V0), le dossier modifié, la source avec vendor/, la
#           source d'origine plus vendor/, le chemin demandé de GDF, GDT (hOrig), le chemin demandé de GD5 sous hOrig et sa
#           copie sous son « got: », les sorties de GD4C et de GDP (par leurs dérivations, n-gomod12.nix), celles de GH2S
#           et GH3S ;
#   npm   : NAT, NF2 et NF4 sous HS, les chemins demandés de NF1, NF3 et NF5 sous HS, les copies de NF1 et NF3 sous leurs
#           « got: », la sortie de NF1C.
# Le mode sec relève l'état, les racines, les référents hors de la liste et la taille selon du. Le mode lancer passe la
# liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis relève l'état après. Les dossiers de
# travail sous ~/.cache ne sont pas touchés par ce script.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
JG=$F/resultats/cdx-temoin-n-gomod12-1.log; JN=$F/resultats/cdx-temoin-n-npm-fetch12-1.log
J4=$F/resultats/cdx-temoin-n-gosum4-1.log; J9=$F/resultats/cdx-temoin-n-gomod9-1.log
J30=$F/resultats/cdx-temoin-npm-fetch-2.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J4" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$J9" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
HN=$(grep -o 'HS NON REPRODUITE : « got: » de NAT sha256-[^ ]*' "$JN" | awk '{print $NF}' | head -1)
[ -n "$HN" ] && HS=$HN
HP=sha256-QwESK8ZTlb0boI+PCvoXYbVG6a47Ws1k8nrc7yQWPtE=
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
got() { awk -v a="] $2 :" -v b="] $3 :" 'index($0, a){x=1} index($0, b){x=0} x' "$1" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1; }
GP2=$(got "$JG" pf2 gdf); HG=$(got "$JG" gd5 gd4c); G1=$(got "$JN" NF1 NF1C); G3=$(got "$JN" NF3 NF4)
HO=$(grep -o 'hOrig) : sha256-[^ ]*' "$JG" | awk '{print $3}' | head -1)
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
EX="import $D/n-gomod12.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$W/n-gosum4/go.sum-gr\"; proxyAlt = \"$W/n-gosum4/proxy-altere\"; v0 = \"$V0\"; proxyAltPe = \"$W/n-gomod12/proxy-altere-pe\"; hOrig = \"$HO\"; hGot = \"$HG\"; }"
sortie() { nix-store -q --outputs "$(nix eval --impure --raw --expr "(($EX).$1).drvPath" 2> /dev/null)" 2> /dev/null; }
etat() { local p=$1 v; if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi; if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "mode $mode ; X = $X ; V0 = $V0 ; HP = $HP ; hOrig = ${HO:-ABSENTE} ; HS = $HS$([ -n "$HN" ] && echo ' (« got: » de NAT)') ; PF2 ${GP2:-absente} ; GD5 ${HG:-absente} ; NF1 ${G1:-absente} ; NF3 ${G3:-absente}"
[ -n "$HO" ] && [ -n "$HG" ] || { echo "  ARRÊT : hOrig ou le « got: » de GD5 absent"; exit 1; }
PSRC=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.src.outPath" 2> /dev/null)
PBASE=$(sortie base); PGDP=$(sortie gdp)
echo "  sortie de la recette d'origine (gardée) $(echo "$PBASE" | court) ; sortie de GDP $(echo "$PGDP" | court) ; égales : $([ "$PBASE" = "$PGDP" ] && echo OUI || echo non)"
[ -n "$PGDP" ] && [ "$PBASE" != "$PGDP" ] || { echo "  ARRÊT : sortie de GDP vide ou égale à celle de la recette d'origine"; exit 1; }
C=()
C+=("$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)" "$(fixe "$X" cdx-temoin-n-gomod12-gk-go-modules)")
C+=("$(fixe "$HP" cdx-temoin-n-gomod12-pf0-go-modules)" "$PSRC" "$(fixe "$HP" cdx-temoin-n-gomod12-pf1-go-modules)" "$(fixe "$HP" cdx-temoin-n-gomod12-pf2-go-modules)")
[ -n "$GP2" ] && C+=("$(fixe "$GP2" cdx-temoin-n-gomod12-pf2-go-modules)")
C+=("$(fixe "$V0" cdx-temoin-n-gomod9-gd0-3.0.0-go-modules)" "$(sortie vendorModifie)" "$(sortie sourceVendor)" "$(sortie gdtSource)")
C+=("$(fixe "$VH" cdx-temoin-n-gomod12-gdf-3.0.0-nix-proxyvendor-go-modules)" "$(fixe "$HO" cdx-temoin-n-gomod12-gdt-source)" "$(fixe "$HO" cdx-temoin-n-gomod12-gd5-source)" "$(fixe "$HG" cdx-temoin-n-gomod12-gd5-source)")
C+=("$(sortie gd4c)" "$PGDP" "$(sortie gh2s)" "$(sortie gh3s)")
for c in nat nf1 nf2 nf3 nf4 nf5; do C+=("$(fixe "$HS" "cdx-temoin-n-npm-$c-npm-deps")"); done
[ -n "$G1" ] && C+=("$(fixe "$G1" cdx-temoin-n-npm-nf1-npm-deps)")
[ -n "$G3" ] && C+=("$(fixe "$G3" cdx-temoin-n-npm-nf3-npm-deps)")
NC=$(nix-store -q --outputs "$(nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$W/n-npm-fetch12/src-sa\"; npmDepsHash = \"$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')\"; nom = \"nf1c\"; depsHash = \"$G1\"; depsNom = \"nf1\"; proxy = \"http://127.0.0.1:18478\"; }).drvPath" 2> /dev/null)" 2> /dev/null)
C+=("$NC")
L=()
for p in "${C[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*5y4fk35m*|*-proxy-altere|*-proxy-altere-pe|*-source-gosum-altere|"") echo "  ARRÊT : entrée, proxy altéré, source ou chemin vide : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-gosum-t1b-go-modules|*/nix/store/*-cdx-temoin-n-gomod12-*|*/nix/store/*-cdx-temoin-n-gomod9-gd0-3.0.0-go-modules|*/nix/store/*-cdx-temoin-n-gomod11-gd2-vendor-modifie|*/nix/store/*-cdx-temoin-n-gomod11-gd3-source|*/nix/store/*-cdx-temoin-n-gomod11-gh[23]s-3.0.0|"$PSRC"|"$PGDP"|*/nix/store/*-cdx-temoin-n-npm-n[af][t1-5]-npm-deps|*/nix/store/*-cdx-temoin-n-npm-nf1c-0) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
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
echo "  total selon du : $(du -scb "${L[@]}" 2> /dev/null | tail -1 | cut -f1) octets"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes12-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes12-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes12-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0 /nix/store/*-source-gosum-altere /nix/store/*-proxy-altere /nix/store/*-proxy-altere-pe "$PBASE"; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
