#!/usr/bin/env bash
# Répétition à sec de rejeu-independant.sh : aucun réseau, aucune VM. Un faux replay.sh rend les vrais journaux du rejeu de f5e6bcb0 (24 et 25/11), portés aux valeurs
# de l'image neuve ; faux curl, kubectl et cosign. Le vrai replay.sh, lui, n'est que chargé (étape « hote »). Chaque témoin doit être arrêté pour son motif.
# Usage : mise -C <principale> exec -- bash <chemin absolu>
set -uo pipefail
export LC_ALL=C; h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain; B=poc/bricks/10-independent-replay
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/repetition-w.XXXXXX"); trap 'cd /; rm -r -f --one-file-system -- "${W:?}"' EXIT
export MODELE=$PR/$B/resultats/f5e6bcb0 ETAT=$W/etat CLE=$PR/$B/resultats/vsa-cle-publique.pem; N=0 KO=0
p() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }; NI=$(p image)
export SUBST="s/f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7/$NI/g; s/9539952b-07a7-4a0b-a6e1-084304d0e8af/3e0745a8-7bf4-4ad5-9031-51ef4cb669c8/g; s/1\.26\.11/1.26.12/g
s/4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b/$(awk -F'\t' '$1 == "construire-image" {sub("sha256:", "", $3); print $3}' "$h/signees/refs.tsv")/g; s/8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7/$(p image_de_build)/g
s/56f3cd7d256562bef660f596de462af4105462356858b11f71cd04761c13b5c2/$(p binaire_image)/g; s/8 sur 8/6 sur 6/; s/l'image : 8/l'image : 6/; s/parmi 8/parmi 6/; s/2026-11-24T13:27:42Z/2026-12-30T14:30:52Z/g"
mkdir -p "$W/depot/$B/resultats" "$W/bin" "$ETAT"; cp "$CLE" "$W/depot/$B/resultats/"
cat > "$W/depot/$B/replay.sh" <<'F'
#!/usr/bin/env bash
set -eu; m() { sed "$SUBST" "$MODELE/$1" | sed -e "${ALTERER:-}" > "$RESULTATS_REPLAY/$1"; }; mkdir -p "$RESULTATS_REPLAY"; n=$JALON-$1.log
[ ! -e "$RESULTATS_REPLAY/$n" ] || { echo "REFUS : $n existe déjà"; exit 1; }; echo "$1" >> "$ETAT/appels"; [ "$APP_REEL" = "${IMAGE#*@}" ]
m "$n"; case $1 in vsa) m r5-vsa-enonce.json; m r5-vsa.bundle.json ;; porte_avant) m r5-porte-avant.copie.log ;; porte_apres) m r5-porte-apres.copie.log ;; pousser_vsa) echo 1 > "$ETAT/vsa" ;; esac
cat "$RESULTATS_REPLAY/$n"
F
printf '#!/bin/sh\nn=$(cat "$ETAT/vsa"); [ "$n" = 0 ] && echo "{\\"manifests\\":[]}" || echo "{\\"manifests\\":[{}]}"\n' > "$W/bin/curl"
printf '#!/bin/sh\njq -n --rawfile k "$CLE_SERVIE" "{data: {\\"vsa.pub\\": \\$k}}"\n' > "$W/bin/kubectl"; printf '#!/bin/sh\necho "Verified OK"\n' > "$W/bin/cosign"; printf '#!/bin/sh\necho "$PLACE" | tr " " "\\n"\n' > "$W/bin/ssh"; export PLACE="5000 1800"; chmod +x "$W"/bin/*
export PATH=$W/bin:$PATH DEPOT_ESSAI=$W/depot KUBECONFIG_ESSAI=/dev/null TEL_ESSAI=$W/tel FIN_ESSAI=2026-11-24T13:27:42Z CLE_SERVIE=$CLE
neuf() { rm -r -f --one-file-system -- "${W:?}/rj" "${W:?}/tel" "${W:?}/etat"; mkdir -p "$W/tel" "$ETAT"; echo 0 > "$ETAT/vsa"; : > "$ETAT/appels"; export RJ_ESSAI=$W/rj ALTERER='' ; }
cas() { # nom, code, motif (expression), appels de replay.sh attendus, puis étapes
  local n=$1 c=$2 m=$3 a=$4 r=0 o x; shift 4; bash "$h/rejeu-independant.sh" "$@" > "$W/s" 2>&1 < /dev/null || r=$?; x=$(paste -sd' ' "$ETAT/appels"); o=$(grep -cE -- "$m" "$W/s"); N=$((N + 1))
  if [ "$r" = "$c" ] && [ "$o" -ge 1 ] && [ "$x" = "$a" ]; then echo "OK   $n : code $r, motif trouvé, appels [$x]"; else echo "KO   $n : code $r ($c), motif $o, appels [$x] ([$a])"; KO=$((KO + 1)); tail -5 "$W/s"; fi; }
T1="outils transporter verifier_entrees" T2="$T1 rebuild vsa" T3="$T2 porte_avant" T4="$T3 pousser_vsa porte_apres lire_vsa"
echo "# repetition-rejeu.sh, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"
export ACCORD='répétition à sec'
echo "== déroulé entier"; neuf; cas "chemin nominal" 0 '^## pousser, fin .* 0 écart' "$T4" entrees rebuild vsa porte pousser; grep -E '^(OK|KO|##)' "$W/s" | cut -c1-200 | sed 's/^/       /'
echo "== arrêts voulus"
neuf; ACCORD= cas "sans accord" 2 "ACCORD absent : rien n'est fait" "" entrees
neuf; ALTERER="s/l'image : 6/l'image : 5/" cas "cinq bundles" 1 '^KO   R-2, bundles : 5' "outils transporter verifier_entrees" entrees
neuf; ALTERER='s/go version go1.26.12/go version go1.26.11/' cas "ancienne toolchain" 1 '^KO   R-1, .*go1.26.11' "outils" entrees
neuf; PLACE="900 5000" cas "place insuffisante" 1 'ARRÊT : place' "" entrees
neuf; PLACE="" cas "place illisible" 1 'ARRÊT : place' "" entrees
neuf; cas "rebuild sans R3" 1 'ARRÊT : R3 absente' "" rebuild
neuf; cas "R3 seule" 0 '^## entrees, fin .* 0 écart' "$T1" entrees; FIN_ESSAI=$(date -u +%FT%TZ) cas "moins de 24 h" 1 "ARRÊT : moins de 24 h" "$T1" rebuild
ALTERER='s/verdict=PASSED/verdict=FAILED/' cas "image différente" 1 '^KO   R-4, verdict, image : FAILED' "$T1 rebuild" rebuild
neuf; cas "R3 et R4" 0 '^## rebuild, fin .* 0 écart' "$T1 rebuild" entrees rebuild; ALTERER='s/"PASSED"/"FAILED"/' cas "énoncé FAILED" 1 '^KO   R-5, énoncé' "$T2" vsa
neuf; CLE_SERVIE=/etc/hostname cas "autre clé dans la porte" 1 '^KO   clé de VSA en service' "" porte
neuf; ALTERER="s#image builds/sample-app@sha256:$NI#image builds/sample-app@sha256:f5e6bcb0#" cas "porte sur l'ancienne image" 1 '^KO   image jugée : builds/sample-app@sha256:f5e6bcb0' "porte_avant" porte
neuf; cas "pousser sans porte avant" 1 'ARRÊT : porte avant non jouée' "" pousser
neuf; mkdir -p "$W/rj"; echo x > "$W/rj/r5-porte-avant.copie.log"; echo 1 > "$ETAT/vsa"; cas "VSA déjà dans Zot" 1 "ARRÊT : rien n'est poussé" "" pousser
neuf; mkdir -p "$W/rj"; echo x > "$W/rj/r5-porte-avant.copie.log"; ALTERER='s#|ok|1/1 VSA#|refus|0/1 VSA#' cas "contrôle 6 encore en refus" 1 '^KO   R-7, .*refus\|0/1' "pousser_vsa porte_apres lire_vsa" pousser
echo "== allumage et extinction (faux virsh)"
cat > "$W/bin/virsh" <<'F'
#!/usr/bin/env bash
shift 2; a=$1; shift; f=$ETAT/vm; n=$ETAT/net; touch "$f" "$n"
case $a in list) cat "$f" ;; net-list) cat "$n" ;; dominfo) echo "Max memory:     6291456 KiB" ;; start) echo "$1" >> "$f" ;; shutdown) grep -vx "$1" "$f" > "$f.n"; mv "$f.n" "$f" ;; net-start) echo "$1" >> "$n" ;; net-destroy) grep -vx "$1" "$n" > "$n.n"; mv "$n.n" "$n" ;; esac
F
printf '#!/bin/sh\nprintf 200\n' > "$W/bin/curl"; chmod +x "$W"/bin/*; export MARQUEUR_ESSAI=$W/marque
av() { local n=$1 c=$2 v=$3 r=0; shift 3; bash "$h/../banc/allumer_rejeu.sh" "$@" > "$W/s" 2>&1 < /dev/null || r=$?; N=$((N + 1)); if [ "$r $(paste -sd' ' "$ETAT/vm") / $(paste -sd' ' "$ETAT/net")" = "$c $v" ]; then echo "OK   $n : code $r, reste [$v]"; else echo "KO   $n : $r $(paste -sd' ' "$ETAT/vm") / $(paste -sd' ' "$ETAT/net") ($c $v)"; KO=$((KO + 1)); tail -3 "$W/s"; fi; }
neuf; av "allumer avec Zot" 0 "sc-replay sc-stockage / supply-chain-replay" allumer zot; av "allumer deux fois" 1 "sc-replay sc-stockage / supply-chain-replay" allumer
av "éteindre Zot seul" 0 "sc-replay / supply-chain-replay" eteindre sc-stockage; av "éteindre le reste" 0 " / " eteindre tout; av "éteindre sans marqueur" 1 " / " eteindre tout
echo sc-build > "$ETAT/vm"; av "VM d'autrui allumée" 1 "sc-build / " allumer zot
echo "## bilan : $N cas, $KO écart(s), $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
