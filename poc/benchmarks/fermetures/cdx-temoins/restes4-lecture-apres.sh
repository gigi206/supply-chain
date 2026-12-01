#!/usr/bin/env bash
# Restes, quatrième passe (01/12/2026) : lectures après le journal cdx-temoin-restes4-1, en lecture seule, sur les sorties
# gardées dans ~/.cache. Journal resultats/cdx-temoins-restes4-lecture-<n>.log, sortie masquée.
#   C1 : fin du journal de sbomnix pour BP6a (message d'échec).
#   C2 : entrées sources de la dérivation de BP6b, et mentions de chacune dans son SBOM : sbomnix écarte-t-il toutes les
#        entrées sources, ou seulement le fichier de BP1 ?
#   C3 : lignes « trying » et « error checking » de MA1 : celles du journal de construction et celles du résumé d'erreur.
#   C4 : chemin de BP4 sous sa vraie somme : dériveur, taille, somme.
source "$(dirname "$0")/commun.sh"
T=$W/restes4; O=$T/sorties; JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
HEX=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${HEX#sha256:}
principal() {
h "C1 : sbomnix pour BP6a, fin du journal ($(wc -l < "$O/bp6a.log") lignes)"
tail -6 "$O/bp6a.log" | cut -c1-240 | sed 's/^/  /'
h "C2 : entrées sources de la dérivation de BP6b, et mentions dans son SBOM"
R6=$(find /nix/store -maxdepth 1 -name '*-bp6-r4-1' ! -name '*.drv' | head -1); D6=$(nix-store -q --deriver "$R6")
echo "  sortie $(basename "$R6") ; dérivation $(basename "$D6")"
for s in $(nix derivation show "$D6" | jq -r '.. | objects | .srcs? // empty | .[]'); do
  b=$(basename "$s"); echo "  $b : mentions dans le SBOM $(grep -c -F "$b" "$O/bp6b.cdx.json") ; nom seul $(grep -c -F "${b#*-}" "$O/bp6b.cdx.json")"
done
echo "  dérivations d'entrée de BP6b : $(nix derivation show "$D6" | jq -r '[.. | objects | .drvs? // empty | keys[]] | length')"
for d in $(nix derivation show "$D6" | jq -r '.. | objects | .drvs? // empty | keys[]'); do
  b=$(basename "$d" .drv); echo "  $b : mentions dans le SBOM $(grep -c -F "${b#*-}" "$O/bp6b.cdx.json")"
done
echo "  composant racine du SBOM : $(jq -r '.metadata.component | "\(.name) \(.version // "")"' "$O/bp6b.cdx.json")"
h "C3 : MA1, lignes « trying » et « error checking », numérotées"
grep -n -E 'trying http://127.0.0.1:18447|error checking the existence' "$O/ma1.log" | cut -c1-160 | sed 's/^/  /'
echo "  lignes du journal de MA1 : $(wc -l < "$O/ma1.log") ; ligne du résumé d'erreur de Nix : $(grep -n -m1 '^error: builder for' "$O/ma1.log" | cut -d: -f1)"
h "C4 : BP4, chemin de la vraie somme sous le nom bp4"
F4=$(nix-store --print-fixed-path sha256 "$HEX" "bp4-r4-1-six-1.17.0-py2.py3-none-any.whl")
echo "  $(basename "$F4") : présent $([ -e "$F4" ] && echo oui || echo non) ; dériveur $(nix-store -q --deriver "$F4" 2>&1) ; sha256 $(sha256sum < "$F4" | cut -c1-64) ; racines $(nix-store -q --roots "$F4" 2> /dev/null | wc -l)"
}
n=1; while [ -e "$F/resultats/cdx-temoins-restes4-lecture-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes4-lecture-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; cat "$L"
