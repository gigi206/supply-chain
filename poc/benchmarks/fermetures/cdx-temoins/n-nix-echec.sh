#!/usr/bin/env bash
# Bornes restantes, cinquième passe (01/12/2026) : chemin demandé après l'échec du constructeur, et /etc d'une FOD, mesurés
# sur des dérivations témoins sans réseau (nix-echec.nix), construites par le démon du poste. Sans privilège.
# Usage : n-nix-echec.sh sec|lancer
#   E1 : FOD, empreinte fausse, le constructeur crée $out/a/jeton puis échoue ;
#   E2 : FOD, empreinte fausse, le constructeur échoue sans créer $out ;
#   E3 : dérivation ordinaire, le constructeur crée $out/a/jeton puis échoue ;
#   E4 : E1 reconstruite telle quelle, son chemin invalide étant encore là.
# Le mode sec évalue les dérivations, vérifie que leurs chemins sont absents et que rien n'est à récupérer, et relève le
# poste. Ne sont comptées que les lignes du journal préfixées par le nom de la dérivation (Nix répète la fin du journal
# dans son message d'erreur).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-nix-echec; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
dv() { nix eval --impure --raw --expr "(import $D/nix-echec.nix { nom = \"$1\"; fixe = $2; creer = $3; }).drvPath" 2>> "$O/eval.err"; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s)$([ -f "$p/a/jeton" ] && echo ", jeton $(cat "$p/a/jeton")")"; else echo "absent, $v"; fi
}
D1=$(dv e1 true true); D2=$(dv e2 true false); D3=$(dv e3 false true)
S1=$(nix-store -q --outputs "$D1"); S2=$(nix-store -q --outputs "$D2"); S3=$(nix-store -q --outputs "$D3")

h "mode $mode"
for x in "E1 $D1 $S1 e1" "E2 $D2 $S2 e2" "E3 $D3 $S3 e3"; do
  set -- $x
  echo "  $1 : $(echo "$2" | court) -> $(echo "$3" | court) ; outputHash $(nix derivation show "$2" | jq -r '.derivations | to_entries[0].value.env.outputHash // "absent"') ; creer $(nix derivation show "$2" | jq -r '.derivations | to_entries[0].value.env.creer')"
  echo "    chemin : $(etat "$3") ; dossier .chroot : $([ -e "$2.chroot" ] && echo PRÉSENT || echo absent)"
  echo "    à sec : $(nix build --dry-run "$2^*" 2>&1 | grep -E 'will be (built|fetched)' | tr '\n' ' ')"
done
echo "  sortie de E1 égale au chemin fixe de l'empreinte fausse : $([ "$S1" = "$(nix-store --print-fixed-path --recursive sha256 "$FAUX" cdx-temoin-n-echec-e1)" ] && echo oui || echo NON) ; de E2 : $([ "$S2" = "$(nix-store --print-fixed-path --recursive sha256 "$FAUX" cdx-temoin-n-echec-e2)" ] && echo oui || echo NON)"
echo "  poste : /etc/hosts $(wc -l < /etc/hosts) lignes, sha256 $(sha256sum < /etc/hosts | cut -c1-16) ; /etc/resolv.conf $([ -e /etc/resolv.conf ] && echo "présent, lignes nameserver $(grep -c '^nameserver' /etc/resolv.conf)" || echo absent) ; /etc/services $([ -e /etc/services ] && echo présent || echo absent) ; ligne hosts de nsswitch.conf « $(grep '^hosts:' /etc/nsswitch.conf | tr -s ' ') » ; store réel : $(ls -A /nix/store | wc -l) entrées"
echo "  réglages vus par le client : $(nix config show 2> /dev/null | grep -E '^(sandbox|sandbox-fallback|ssl-cert-file) ' | court | tr '\n' ';')"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

construire() { # cas dérivation nom sortie
  local debut r
  debut=$(date +%s)
  nix build -L --no-link "$2^*" > /dev/null 2> "$O/$1.log"; r=$?
  echo "  code $r ; durée $(( $(date +%s) - debut )) s ; « failed with exit code 1 » : $(grep -c 'failed with exit code 1' "$O/$1.log") ; lignes « ne: » préfixées : $(sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -c "^cdx-temoin-n-echec-$3> ne: ")"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^cdx-temoin-n-echec-$3> ne: " | sed "s/^cdx-temoin-n-echec-$3> //" | court | cut -c1-300 | sed 's/^/    | /'
  echo "  chemin $(echo "$4" | court) : $(etat "$4") ; dossier .chroot : $([ -e "$2.chroot" ] && echo PRÉSENT || echo absent)"
}
jeton_journal() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^cdx-temoin-n-echec-$2> ne: jeton " | awk '{print $4}'; }

h "E1 : FOD, crée \$out puis échoue"
construire e1 "$D1" e1 "$S1"; J1=$(jeton_journal e1 e1)
echo "  jeton du journal égal à celui du chemin : $([ -n "$J1" ] && [ -f "$S1/a/jeton" ] && [ "$J1" = "$(cat "$S1/a/jeton")" ] && echo oui || echo NON)"
h "E2 : FOD, échoue sans créer \$out"
construire e2 "$D2" e2 "$S2"
h "E3 : dérivation ordinaire, crée \$out puis échoue"
construire e3 "$D3" e3 "$S3"; J3=$(jeton_journal e3 e3)
echo "  jeton du journal égal à celui du chemin : $([ -n "$J3" ] && [ -f "$S3/a/jeton" ] && [ "$J3" = "$(cat "$S3/a/jeton")" ] && echo oui || echo NON)"
h "E4 : E1 reconstruite, son chemin invalide étant présent"
echo "  avant : $(etat "$S1")"
construire e4 "$D1" e1 "$S1"; J4=$(jeton_journal e4 e1)
echo "  jeton de E4 égal à celui du chemin : $([ -n "$J4" ] && [ -f "$S1/a/jeton" ] && [ "$J4" = "$(cat "$S1/a/jeton")" ] && echo oui || echo NON) ; différent de celui de E1 : $([ -n "$J4" ] && [ "$J4" != "$J1" ] && echo oui || echo NON)"
h "fin"
