#!/usr/bin/env bash
# Bornes restantes, neuvième passe, effacement (02/12/2026) : les copies de banc nommées dans le store, sans toucher aux
# entrées (ancienne sortie proxyVendor ciqkgcyx…, source iqip331m…, sources source-gosum-altere), aux proxys altérés, aux
# sources copiées par les évaluations, ni aux archives récupérées par importNpmLock. Le mode lancer n'est joué que sur
# accord du propriétaire.
# Usage : n-bornes10-nettoyage.sh sec|lancer
# Liste (un chemin absent du store n'y entre pas). Les empreintes sont lues dans les journaux de lancement :
#   gomod : la sortie de T1B (empreinte X, journal n-gosum4-1), les sorties de GH0, GH1, GD0 et GD1, la FOD de GD (V0,
#           nom cdx-temoin-n-gomod9-gd0-…) et le dossier altéré, recalculés par leurs dérivations (n-gomod10.nix) ;
#   npm   : la sortie de NAT (HS, ou le « got: » de NAT si le journal écrit « HS NON REPRODUITE »), l'original de NA0 sous
#           cette empreinte et sa copie sous son « got: », les sorties de NATC et NA1, l'original de NV2 sous l'empreinte
#           fausse et sa copie sous son « got: », la sortie d'IRT.
# Le mode sec relève l'état, les racines, les référents hors de la liste et la taille selon du. Le mode lancer passe la
# liste entière à nix-store --delete, qui refuse tout chemin encore vivant, puis relève l'état après. Les dossiers de
# travail sous ~/.cache ne sont pas touchés par ce script.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
JG=$F/resultats/cdx-temoin-n-gomod10-1.log; JN=$F/resultats/cdx-temoin-n-npm-fetch10-1.log
J4=$F/resultats/cdx-temoin-n-gosum4-1.log; J9=$F/resultats/cdx-temoin-n-gomod9-1.log
J30=$F/resultats/cdx-temoin-npm-fetch-2.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
X=$(grep -o '« got: » de Nix sha256-[^ ]*' "$J4" | head -1 | awk '{print $6}')
V0=$(awk '/\] gv3 : construction/{x=1} /\] gv0 : construction/{x=0} x' "$J9" | grep -o '« got: » au journal[^:]*: sha256-[A-Za-z0-9+/=]*' | grep -o 'sha256-.*' | head -1)
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
HN=$(grep -o 'HS NON REPRODUITE : « got: » de NAT sha256-[^ ]*' "$JN" | awk '{print $NF}' | head -1)
[ -n "$HN" ] && HS=$HN
GA=$(awk '/\] NA0 :/{x=1} /\] NATC :/{x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
G2=$(awk '/\] NV2 :/{x=1} /\] NVC :/{x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
EX="import $D/n-gomod10.nix { vendorHash = \"$VH\"; x = \"$X\"; goSumGr = \"$W/n-gosum4/go.sum-gr\"; proxyAlt = \"$W/n-gosum4/proxy-altere\"; v0 = \"$V0\"; }"
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; }
sortie() { nix-store -q --outputs "$(nix eval --impure --raw --expr "$1" 2> /dev/null)" 2> /dev/null; }
etat() { local p=$1 v; if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi; if [ -e "$p" ]; then echo "présent, $v"; else echo "absent, $v"; fi; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
T=$W/n-npm-fetch10
cons() { echo "(import $D/npm-consommateur.nix { src = \"$T/src-sa\"; npmDepsHash = \"$NH\"; nom = \"$1\"; depsHash = \"$2\"; depsNom = \"$3\"; proxy = \"$4\"; }).drvPath"; }
h "mode $mode ; X = $X ; V0 = $V0 ; HS = $HS$([ -n "$HN" ] && echo ' (« got: » de NAT)') ; GA (NA0) = ${GA:-absente} ; G2 (NV2) = ${G2:-absente}"
C=()
C+=("$(fixe "$X" cdx-temoin-n-gosum-t1b-go-modules)" "$(fixe "$V0" cdx-temoin-n-gomod9-gd0-3.0.0-go-modules)")
for e in 'consoCrochet { nom = "gh0"; modulesT1B = false; }' 'consoCrochet { nom = "gh1"; modulesT1B = true; }' 'consoVendor { nom = "gd0"; altere = false; }' 'consoVendor { nom = "gd1"; altere = true; }' vendorAltere; do
  C+=("$(sortie "(($EX).$e).drvPath")")
done
C+=("$(fixe "$HS" cdx-temoin-n-npm-nat-npm-deps)" "$(fixe "$HS" cdx-temoin-n-npm-na0-npm-deps)")
[ -n "$GA" ] && C+=("$(fixe "$GA" cdx-temoin-n-npm-na0-npm-deps)")
C+=("$(sortie "$(cons natc "$HS" nat http://127.0.0.1:18473)")")
[ -n "$GA" ] && C+=("$(sortie "$(cons na1 "$GA" na0 http://127.0.0.1:18472)")")
C+=("$(fixe "$FAUX" cdx-temoin-n-npm-nv2-npm-deps)")
[ -n "$G2" ] && C+=("$(fixe "$G2" cdx-temoin-n-npm-nv2-npm-deps)")
C+=("$(sortie "(import $D/npm.nix { src = \"$T/src\"; }).modules.drvPath")")
# (ajouté le 02/12/2026 après la relecture indépendante : la sortie des sources de importNpmLock construite par IR1C,
#  npm-yarn-registry-test-1.0.0-sources, manquait ; celle du verrou d'origine (IRT) date du 01/12 et n'est pas de cette
#  passe, elle reste hors liste ; journal n-bornes10-lecture3-1, P10)
C+=("$(sortie "(import $D/npm.nix { src = \"$T/src-ir1\"; }).deps.drvPath")")
L=()
for p in "${C[@]}"; do
  case $p in *ciqkgcyx*|*iqip331m*|*-proxy-altere|*-source-gosum-altere|"") echo "  ARRÊT : entrée, proxy altéré, source ou chemin vide : '$p'"; exit 1;; esac
  case $p in */nix/store/*-cdx-temoin-n-gosum-t1b-go-modules|*/nix/store/*-cdx-temoin-n-gomod9-gd0-3.0.0-go-modules|*/nix/store/*-cdx-temoin-n-gomod10-g[hd][01]-3.0.0|*/nix/store/*-cdx-temoin-n-gomod10-gd1-vendor-altere|*/nix/store/*-cdx-temoin-n-npm-n[av][t02]-npm-deps|*/nix/store/*-cdx-temoin-n-npm-natc-0|*/nix/store/*-cdx-temoin-n-npm-na1-0|*/nix/store/*-cdx-temoin-npm-0|*/nix/store/*-npm-yarn-registry-test-1.0.0-sources) ;; *) echo "  ARRÊT : chemin hors des noms de banc : '$p'"; exit 1;; esac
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
nix-store --delete "${L[@]}" > "$W/n-bornes10-nettoyage.out" 2>&1; r=$?
echo "  code $r"
court < "$W/n-bornes10-nettoyage.out" | cut -c1-200 | sed 's/^/  | /'
rm -f "$W/n-bornes10-nettoyage.out"
h "après"
for p in "${L[@]}"; do echo "  $p : $(etat "$p")" | court; done
for p in /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source /nix/store/*-source-gosum-altere /nix/store/*-proxy-altere; do
  echo "  gardé $p : $(etat "$p")" | court
done
echo "  place du store après : $(df -BM --output=used,avail /nix/store | tail -1)"
