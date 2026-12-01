#!/usr/bin/env bash
# Bornes restantes, sixième passe (01/12/2026) : FOD dont le constructeur aboutit sous une empreinte qui ne concorde pas, et
# fichier de certificats qu'elle voit (ssl-cert-file du démon). Mesurés sur une dérivation témoin sans réseau
# (nix-echec.nix, reussir = true), construite par le démon du poste. Sans privilège.
# Usage : n-nix-mismatch.sh sec|lancer
#   E5 : FOD sous l'empreinte fausse de commun.sh ; le constructeur relève /etc/ssl, crée $out/a/jeton, sort avec le code 0.
#   E6 : E5, même nom, sous le « got: » de E5 recopié comme empreinte (la marche que le crochet npm indique).
# Le mode sec vérifie que E1 à E3, recalculées avec nix-echec.nix complété, gardent les dérivations du journal
# n-nix-echec-1. Il évalue E5, vérifie que son chemin demandé est absent et relève les deux fichiers candidats du poste. Le
# mode lancer construit E5, puis relève les deux chemins, celui de l'empreinte demandée et celui du vrai hash : jeton,
# validité, dériveur, inode et liens du fichier jeton, empreinte NAR. Il construit ensuite E6. Ne sont comptées que les
# lignes du journal préfixées par le nom de la dérivation (Nix répète la fin du journal dans son message d'erreur).
# (complété après le premier passage à sec, n-nix-mismatch-sec-1 : E6, l'option empreinte de nix-echec.nix, et le contrôle
#  que E5 garde la dérivation de ce passage)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-nix-mismatch; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
dv() { nix eval --impure --raw --expr "(import $D/nix-echec.nix { nom = \"$1\"; fixe = $2; creer = $3;${4:+ reussir = $4;}${5:+ empreinte = \"$5\";} }).drvPath" 2>> "$O/eval.err"; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-echec-$2" 2> /dev/null; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s)$([ -f "$p/a/jeton" ] && echo ", jeton $(cat "$p/a/jeton"), inode $(stat -c %i "$p/a/jeton"), liens $(stat -c %h "$p/a/jeton")")"; else echo "absent, $v"; fi
}
C1=/etc/ssl/certs/ca-certificates.crt; C2=/nix/var/nix/profiles/default/etc/ssl/certs/ca-bundle.crt
s16() { [ -e "$1" ] && sha256sum < "$1" | cut -c1-16; }
J=$F/resultats/cdx-temoin-n-nix-echec-1.log

h "mode $mode"
for x in "E1 e1 true true" "E2 e2 true false" "E3 e3 false true"; do
  set -- $x; d=$(dv "$2" "$3" "$4")
  echo "  $1 recalculée avec nix-echec.nix complété : $(echo "$d" | court) ; égale à celle du journal $(basename "$J") : $(grep -qF "  $1 : $(echo "$d" | court) " "$J" && echo oui || echo NON)"
done
D5=$(dv e5 true true true); S5=$(nix-store -q --outputs "$D5")
echo "  E5 égale à celle du premier passage à sec (n-nix-mismatch-sec-1) : $(grep -qF "  E5 : $(echo "$D5" | court) " "$F/resultats/cdx-temoin-n-nix-mismatch-sec-1.log" && echo oui || echo NON)"
echo "  E5 : $(echo "$D5" | court) -> $(echo "$S5" | court) ; outputHash $(nix derivation show "$D5" | jq -r '.derivations | to_entries[0].value.env.outputHash // "absent"') ; creer $(nix derivation show "$D5" | jq -r '.derivations | to_entries[0].value.env.creer')"
echo "    sortie égale au chemin fixe de l'empreinte fausse : $([ "$S5" = "$(fixe "$FAUX" e5)" ] && echo oui || echo NON) ; chemin : $(etat "$S5") ; dossier .chroot : $([ -e "$D5.chroot" ] && echo PRÉSENT || echo absent)"
echo "    à sec : $(nix build --dry-run "$D5^*" 2>&1 | grep -E 'will be (built|fetched)' | tr '\n' ' ')"
echo "    texte du constructeur : « exit 0 » $(nix derivation show "$D5" | jq -r '.derivations | to_entries[0].value.args[1]' | grep -c '^exit 0$') ; « exit 1 » $(nix derivation show "$D5" | jq -r '.derivations | to_entries[0].value.args[1]' | grep -c '^exit 1$')"
echo "  poste : candidat 1 $C1 : $(stat -L -c %s "$C1" 2> /dev/null) octets, sha256 $(s16 "$C1") ; candidat 2 $C2 : $(stat -L -c %s "$C2" 2> /dev/null) octets, sha256 $(s16 "$C2") ; identiques : $(cmp -s "$C1" "$C2" && echo OUI || echo non)"
echo "  réglages vus par le client : $(nix config show 2> /dev/null | grep -E '^(sandbox|ssl-cert-file|auto-optimise-store) ' | court | tr '\n' ';')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "E5 : FOD, le constructeur aboutit sous l'empreinte fausse"
debut=$(date +%s)
nix build -L --no-link --print-out-paths "$D5^*" > "$O/e5.out" 2> "$O/e5.log"; r=$?
P5() { sed 's/\x1b\[[0-9;]*m//g' "$O/e5.log" | grep "^cdx-temoin-n-echec-e5> " | sed "s/^cdx-temoin-n-echec-e5> //"; }
echo "  code $r ; durée $(( $(date +%s) - debut )) s ; sortie imprimée : « $(court < "$O/e5.out" | tr '\n' ' ') » ; « hash mismatch in fixed-output derivation » : $(grep -c 'hash mismatch in fixed-output derivation' "$O/e5.log") ; « failed with exit code » : $(grep -c 'failed with exit code' "$O/e5.log") ; lignes « ne: » préfixées : $(P5 | grep -c '^ne: ')"
P5 | grep '^ne: ' | court | cut -c1-300 | sed 's/^/    | /'
sed 's/\x1b\[[0-9;]*m//g' "$O/e5.log" | grep -E 'specified:|got:' | sed 's/^ */    ! /'
G=$(empreinte_obtenue "$O/e5.log"); SG=""; [ -n "$G" ] && SG=$(fixe "$G" e5)
JJ=$(P5 | grep '^ne: jeton ' | awk '{print $3}')
echo "  « got: » $G ; jeton du journal $JJ"
echo "  chemin demandé (empreinte fausse) $(echo "$S5" | court) : $(etat "$S5")"
echo "  chemin du vrai hash $(echo "${SG:-aucun}" | court) : $([ -n "$SG" ] && etat "$SG") ; dériveur $([ -n "$SG" ] && nix-store -q --deriver "$SG" 2> /dev/null | court) ; égal à E5 : $([ -n "$SG" ] && [ "$(nix-store -q --deriver "$SG" 2> /dev/null)" = "$D5" ] && echo oui || echo NON)"
if [ -n "$SG" ] && [ -f "$S5/a/jeton" ] && [ -f "$SG/a/jeton" ]; then
  echo "  jetons : demandé = journal $([ "$(cat "$S5/a/jeton")" = "$JJ" ] && echo oui || echo NON) ; vrai hash = journal $([ "$(cat "$SG/a/jeton")" = "$JJ" ] && echo oui || echo NON) ; fichiers identiques (cmp) $(cmp -s "$S5/a/jeton" "$SG/a/jeton" && echo oui || echo NON) ; même inode $([ "$(stat -c %i "$S5/a/jeton")" = "$(stat -c %i "$SG/a/jeton")" ] && echo OUI || echo non)"
  echo "  empreinte NAR (nix hash path) : demandé $(nix hash path "$S5" 2>&1) ; vrai hash $(nix hash path "$SG" 2>&1) ; enregistrée $(nix path-info --json "$SG" 2> /dev/null | jq -r '[.. | objects | .narHash? // empty][0]' 2> /dev/null) ; « got: » $G"
fi
X=$(P5 | grep '^ne: ca-certificates.crt :' | grep -o 'sha256 [0-9a-f]*' | awk '{print $2}')
echo "  fichier de certificats vu par la FOD : sha256 $X ; égal au candidat 1 ($C1) : $([ -n "$X" ] && [ "$X" = "$(s16 "$C1")" ] && echo oui || echo non) ; au candidat 2 : $([ -n "$X" ] && [ "$X" = "$(s16 "$C2")" ] && echo oui || echo non)"
echo "  dossier .chroot : $([ -e "$D5.chroot" ] && echo PRÉSENT || echo absent)"

h "E6 : E5, même nom, sous le « got: » de E5 recopié"
if [ -z "$G" ]; then echo "  E6 non lancée : pas de « got: » relevé pour E5"; h "fin"; exit 0; fi
D6=$(dv e5 true true true "$G"); S6=$(nix-store -q --outputs "$D6")
echo "  E6 : $(echo "$D6" | court) ; différente de E5 : $([ "$D6" != "$D5" ] && echo oui || echo NON) ; outputHash $(nix derivation show "$D6" | jq -r '.derivations | to_entries[0].value.env.outputHash') ; sortie $(echo "$S6" | court), égale au chemin du vrai hash de E5 : $([ "$S6" = "$SG" ] && echo oui || echo NON)"
echo "  avant : $(etat "$S6")"
echo "  à sec : « $(nix build --dry-run "$D6^*" 2>&1 | grep -E 'will be (built|fetched)' | tr '\n' ' ') »"
debut=$(date +%s)
nix build -L --no-link --print-out-paths "$D6^*" > "$O/e6.out" 2> "$O/e6.log"; r=$?
echo "  code $r ; durée $(( $(date +%s) - debut )) s ; sortie imprimée : « $(court < "$O/e6.out" | tr '\n' ' ') » ; lignes « building » : $(grep -c "building '/nix/store/" "$O/e6.log") ; lignes « ne: » préfixées : $(sed 's/\x1b\[[0-9;]*m//g' "$O/e6.log" | grep -c '^cdx-temoin-n-echec-e5> ne: ')"
echo "  après : $(etat "$S6") ; jeton égal à celui du journal de E5 : $([ -f "$S6/a/jeton" ] && [ "$(cat "$S6/a/jeton")" = "$JJ" ] && echo oui || echo NON) ; dériveur $(nix-store -q --deriver "$S6" 2> /dev/null | court) (E5 : $(echo "$D5" | court))"
h "fin"
