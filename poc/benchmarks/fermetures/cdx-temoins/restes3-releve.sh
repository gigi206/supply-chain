#!/usr/bin/env bash
# Restes qui demandent sudo, relevé après la fenêtre (01/12/2026), demandé par la relecture du conseiller. Lecture seule, sans
# sudo : identifiants dans les journaux de construction gardés par Nix et dans les journaux du témoin, état final du démon,
# longueur des identifiants d'essai. Aucune valeur affichée.
source "$(dirname "$0")/commun.sh"
T=$W/restes3; O=$T/sorties-pendant
JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
compte() { # texte sur l'entrée standard
  local t; t=$(cat)
  echo "mot de passe $(printf '%s' "$t" | grep -c -F -- "$PW") | nom $(printf '%s' "$t" | grep -c -F -- "$U") | basique encodé $(printf '%s' "$t" | grep -c -F -- "$B64")"
}

h "V1 : longueur des identifiants d'essai du scénario"
echo "  nom ${#U} caractères ; mot de passe ${#PW} caractères"

h "V2 : journaux de construction gardés par Nix, dérivations de la phase pendant"
I3=$(nix eval --impure --raw --expr "(import $D/impure-temoin.nix { phase = \"pendant-1\"; }).drvPath" 2> /dev/null)
for d in /nix/store/8j6r1y5cww3vdwvslxvfwcxky3gjf8jd-r3-pendant-1-six-1.17.0-py2.py3-none-any.whl.drv "$I3" \
         /nix/store/cia4xs6x43dbf2pya9rm0smxfdiwnjh2-r3h-pendant-1-six-1.17.0-py2.py3-none-any.whl.drv \
         /nix/store/82qnl1q38nh8ws4mzm2c7qljiawkwzyj-r3s-pendant-1-six-1.17.0-py2.py3-none-any.whl.drv \
         /nix/store/m6p2xkzfm236gpr8pb74m897s320njvw-r3m-pendant-1-six-1.17.0-py2.py3-none-any.whl.drv; do
  l=$(nix log "$d" 2> /dev/null); echo "  $(basename "$d") : journal Nix $(printf '%s' "$l" | wc -l) lignes ; $(printf '%s' "$l" | compte)"
done
echo "  ligne du témoin d'exposition dans le journal Nix : $(nix log "$I3" 2> /dev/null | grep -o 'longueurs reçues : .*')"

h "V3 : journaux et sorties du témoin, phase pendant (~/.cache)"
for f in "$O"/*.log "$O"/*.out "$O"/*.jsonl; do echo "  $(basename "$f") : $(compte < "$f")"; done

h "V4 : état final du démon et de /etc"
echo "  /etc/nix : $(ls /etc/nix | tr '\n' ' ')"
echo "  nix-daemon.service.d : $(if [ -e /etc/systemd/system/nix-daemon.service.d ]; then ls /etc/systemd/system/nix-daemon.service.d | tr '\n' ' '; else echo absent; fi)"
echo "  EnvironmentFiles « $(systemctl show nix-daemon -p EnvironmentFiles --value) » ; DropInPaths « $(systemctl show nix-daemon -p DropInPaths --value) » ; actif $(systemctl is-active nix-daemon.service)"
M=$(systemctl show -p MainPID --value nix-daemon); echo "  processus fils du démon : $( (pgrep -P "$M" || true) | wc -l) ; démarré $(systemctl show nix-daemon -p ActiveEnterTimestamp --value)"
h "fin"
