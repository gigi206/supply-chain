#!/usr/bin/env bash
# Bornes restantes, deuxième passe, après relecture du conseiller (01/12/2026) : le cas qui manquait aux « trois conditions »
# de T1B. Usage : n-gosum5.sh sec|lancer
#   GL : go.sum d'origine (la ligne h1 du zip de cloud.google.com/go/auth/oauth2adapt@v0.3.1 est présente), zip altéré servi
#        par le proxy file:// de n-gosum4 placé avant l'ancienne sortie, GOSUMDB=off, empreinte fausse.
# Le proxy altéré est le dossier gardé de n-gosum4 (ZipInfo d'origine) ; le mode sec vérifie qu'il donne le même chemin du
# store que pour T0 et T1B (sj2wpjg6…), et que la sortie demandée n'existe pas.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum5; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
ALT=$W/n-gosum4/proxy-altere
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
MOD=cloud.google.com/go/auth/oauth2adapt
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "mode $mode"
echo "  ligne du zip dans le go.sum d'origine : $(grep -c "^$MOD v0.3.1 h1:" "$SRC/go.sum") ($(grep "^$MOD v0.3.1 h1:" "$SRC/go.sum" | awk '{print substr($3, 1, 12)}')…)"
echo "  zip du proxy altéré : $(sha256sum < "$ALT/$MOD/@v/v0.3.1.zip" | cut -c1-16)… ; dossier gardé de n-gosum4 : $([ -d "$ALT" ] && echo présent || echo ABSENT)"
d=$(nix eval --impure --raw --expr "(import $E { nom = \"gl\"; vendorHash = \"$FAUX\"; releverSumdb = true; releveTolerant = true; envSup = { GOSUMDB = \"off\"; }; proxyAlt = \"$ALT\"; }).drvPath" 2>> "$O/eval.err")
echo "  gl : $d"
echo "  proxy altéré dans le store : $(nix-store -q --references "$d" | grep -- '-proxy-altere$' | court)"
echo "  source : $(nix-store -q --references "$d" | grep -c -- "$(basename "$SRC")") référence à la source d'origine (go.sum inchangé)"
q=$(nix-store --print-fixed-path --recursive sha256 "$FAUX" cdx-temoin-n-gosum-gl-go-modules)
echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo PRÉSENT || echo absent)"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "gl : construction"
nix build -L --no-link "$d^*" > /dev/null 2> "$O/gl.log"; r=$?
got=$(empreinte_obtenue "$O/gl.log"); echo "  code $r ; « got: » de Nix ${got:-absent}"
l=$O/gl.log
echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$l") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$l") ; « hash mismatch in fixed-output » : $(grep -c 'hash mismatch in fixed-output' "$l") ; lignes « building » : $(grep -c "building '/nix/store/" "$l")"
sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -o 'gs-\(env\|sumdb\): .*' | awk '!vu[$0]++' | sed 's/^/  /'
sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -E 'verifying|downloaded:|go.sum:|SECURITY|got:|specified:' | grep -v 'gs-' | awk '!vu[$0]++' | head -8 | court | cut -c1-240 | sed 's/^/    | /'
echo "  chemin demandé : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"
h "fin"
