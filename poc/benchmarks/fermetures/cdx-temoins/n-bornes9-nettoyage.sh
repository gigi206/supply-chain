#!/usr/bin/env bash
# Bornes restantes, huitième passe, effacement (01/12/2026) : les copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…, sources source-gosum-altere), aux proxys altérés, ni aux
# sources copiées par les évaluations. Le mode lancer n'est joué que sur accord du propriétaire.
# Usage : n-bornes9-nettoyage.sh sec|lancer
# Liste (un chemin absent du store n'y entre pas). Les empreintes sont lues dans les journaux de lancement :
#   GV3 : la copie de la FOD en mode vendor sous son « got: » (V0), et l'original sous l'empreinte fausse ;
#   T1B : la sortie, reconstruite par GM1 (empreinte X, journal n-gosum4-1) ;
#   GM0, GM1 : les sorties, recalculées par leurs dérivations ;
#   NE0 : l'original sous NH et la copie au contenu altéré sous G9 (nom ni1) ;
#   NR0 : l'original sous l'empreinte fausse et la copie sous son « got: » (nom nr0).
# Relevés sans être effacés : les sorties de GV0, GV2, GM2, NE1 et NRC, et les chemins demandés par GV0, GV2 et NG1, qui
# doivent être absents ou invalides.
# Le mode sec relève l'état, les racines, les référents hors de la liste, la taille selon du et, pour un chemin valide, la
# taille de son NAR. Le mode lancer passe la liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis
# relève l'état après. Les dossiers de travail sous ~/.cache ne sont pas touchés par ce script.
# (corrigé le 01/12/2026 après le passage à sec n-bornes9-nettoyage-sec-1, arrêté par sa garde sur un chemin vide : G9 et
#  le « got: » de NR0 étaient lus au 3e champ de « « got: » sha256-… », qui est « » » ; c'est le 4e)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
JG=$F/resultats/cdx-temoin-n-gomod9-1.log; JN=$F/resultats/cdx-temoin-n-npm-fetch9-1.log
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J4=$F/resultats/cdx-temoin-n-gosum4-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J4" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$JG" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
G9=$(grep -o '« got: » sha256-[A-Za-z0-9+/=]* ; égal au G9' "$JN" | awk '{print $4}' | head -1)
GR0=$(awk '/\] NR0 :/{x=1} /\] NRC :/{x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi
}
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
EX="import $D/n-gomod9.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$W/n-gosum4/go.sum-gr\"; proxyAlt = \"$W/n-gosum4/proxy-altere\"; }"
sortie() { nix-store -q --outputs "$(nix eval --impure --raw --expr "(($EX).$1).drvPath" 2> /dev/null)" 2> /dev/null; }
h "mode $mode ; V0 (GV3) = ${V0:-absente} ; G9 (NE0) = ${G9:-absente} ; « got: » de NR0 = ${GR0:-absente} ; X = $X ; NH = $NH"
C=()
[ -n "$V0" ] && C+=("$(fixe "$V0" cdx-temoin-n-gomod9-gv3-3.0.0-go-modules)")
C+=("$(fixe "$FAUX" cdx-temoin-n-gomod9-gv3-3.0.0-go-modules)" "$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)")
C+=("$(sortie 'consoMod { nom = "gm0"; sourceGr = true; modulesT1B = false; }')" "$(sortie 'consoMod { nom = "gm1"; sourceGr = true; modulesT1B = true; }')")
C+=("$(fixe "$NH" cdx-temoin-n-npm-ni1-npm-deps)")
[ -n "$G9" ] && C+=("$(fixe "$G9" cdx-temoin-n-npm-ni1-npm-deps)")
C+=("$(fixe "$FAUX" cdx-temoin-n-npm-nr0-npm-deps)")
[ -n "$GR0" ] && C+=("$(fixe "$GR0" cdx-temoin-n-npm-nr0-npm-deps)")
L=()
for p in "${C[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|*-source-gosum-altere|"") echo "  ARRÊT : entrée, proxy altéré, source ou chemin vide : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-gomod9-gv3-3.0.0-go-modules|*/nix/store/*-cdx-temoin-n-gosum-t1b-go-modules|*/nix/store/*-cdx-temoin-n-gomod9-gm[01]-3.0.0|*/nix/store/*-cdx-temoin-n-npm-ni1-npm-deps|*/nix/store/*-cdx-temoin-n-npm-nr0-npm-deps) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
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
echo "  relevés, non effacés (absents ou invalides attendus) :"
for c in gv0 gv2; do echo "    chemin demandé par $c : $(etat "$(fixe "$FAUX" "cdx-temoin-n-gomod9-$c-3.0.0-go-modules")")"; done
echo "    sortie de GM2 : $(etat "$(sortie 'consoMod { nom = "gm2"; sourceGr = false; modulesT1B = true; }')")"
for c in ne1 nrc; do g=(/nix/store/*-cdx-temoin-n-npm-$c-0); echo "    sortie de ${c^^} : ${#g[@]} chemin(s) dans le store"; done
echo "    chemin demandé par NG1 : $(etat "$(fixe "$FAUX" cdx-temoin-n-npm-ng1-npm-deps)")"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "effacement : nix-store --delete, liste entière"
nix-store --delete "${L[@]}" > "$W/n-bornes9-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes9-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes9-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-source-gosum-altere /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
