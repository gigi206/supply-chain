#!/usr/bin/env bash
# Répétition de construire.sh, VM éteintes (C-3) : sans accord, trop tôt, ou au moindre écart, rien n'est créé. Faux kubectl et faux ssh : ils
# notent chaque appel et échouent. Usage : bash <ce fichier> <journal neuf>
set -uo pipefail
export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain
[ -z "$(virsh -c qemu:///system list --name | tr -d '\n')" ] || { echo "une VM est allumée"; exit 1; }
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" rep-construire.XXXXXX); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
mkdir "$W/bin"; for x in kubectl ssh; do printf '#!/bin/sh\necho "%s $*" >> %s\necho faux >&2\nexit 1\n' $x "$W/appels" > "$W/bin/$x"; chmod 755 "$W/bin/$x"; done
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
jouer() { : > "$W/appels"; X=0; mise -C "$PR" exec -- env KUBECONFIG_ESSAI=/dev/null PATH_ESSAI="$W/bin" "${@:2}" bash -c 'export PATH=$PATH_ESSAI:$PATH; exec bash "$0" $1' "$h/construire.sh" "$1" > "$W/s" 2>&1 < /dev/null || X=$?; }
crees() { grep -E '^kubectl .*(create|apply|delete|patch|replace)' "$W/appels" | grep -vc -- '--dry-run=server'; }
{
echo "# répétition de construire.sh, $(date -u +%FT%TZ), script $(sha256sum < "$h/construire.sh" | cut -c1-12), vérificateur $(sha256sum < "$h/verifier_prov.py" | cut -c1-12)"
jouer hote; sed 's/^/  /' "$W/s"; attendu "hote : code, appels au cluster" "$X $(wc -l < "$W/appels")" "0 0"
jouer construire; attendu "sans accord : code, motif, appels au cluster" "$X $(grep -c '^ACCORD absent' "$W/s") $(wc -l < "$W/appels")" "2 1 0"
jouer construire ACCORD=essai; attendu "sans CILIUM_PRET : arrêt, appels" "$([ $X != 0 ] && echo arrêt) $(grep -c 'heure UTC de' "$W/s") $(wc -l < "$W/appels")" "arrêt 1 0"
jouer construire ACCORD=essai CILIUM_PRET="$(date -u +%FT%TZ)"; attendu "trop tôt : arrêt, appels" "$X $(grep -c 'moins de dix minutes' "$W/s") $(wc -l < "$W/appels")" "1 1 0"
jouer construire ACCORD=essai CILIUM_PRET="$(date -u -d '-20 min' +%FT%TZ)"
attendu "cluster absent : code, motif, relevé joué, créations" "$X $(grep -c "rien n'est créé" "$W/s") $([ "$(wc -l < "$W/appels")" -gt 10 ] && echo oui) $(crees)" "1 1 oui 0"
attendu "   contrôles du relevé conformes par erreur" "$(grep '^OK' "$W/s" | wc -l)" 0; grep '^OK' "$W/s"
jouer "releve hote"; attendu "hote avec une autre étape : refus" "$X" 64
jouer inconnue; attendu "étape inconnue : refus" "$X" 64
attendu "dossiers de travail restants" "$(find "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" -maxdepth 1 -name 'construire.*' | wc -l)" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
