#!/usr/bin/env bash
# Restes, cinquième passe (01/12/2026) : relevé après la fenêtre (posée à 11:01:33 UTC, retirée à 11:01:58 UTC), en lecture
# seule. Journal resultats/cdx-temoins-restes5-releve-<n>.log, sortie masquée, comptes seulement.
#   V1 : identifiants dans les journaux de construction gardés par Nix (nix log) des dérivations de chaque phase, et dans leurs
#        copies dans ~/.cache.
#   V2 : identifiants dans les sorties et journaux des serveurs, et dans les sorties construites pendant la fenêtre.
#   V3 : journal du démon pendant la fenêtre (journalctl), s'il est lisible sans privilège : lignes et identifiants.
#   V4 : état final : fichiers de /etc, propriétés de l'unité, ports, contenu de la préparation (droits seulement).
source "$(dirname "$0")/commun.sh"
T=$W/restes5; P=$T/prep; JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() {
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
compte_flux() { local t; t=$(cat); echo "mot de passe $(printf '%s' "$t" | grep -F -c -- "$PW") | basique encodé $(printf '%s' "$t" | grep -F -c -- "$B64")"; }
principal() {
h "V1 : journaux de construction, gardés par Nix et copiés"
for ph in avant pendant apres; do
  for f in "$T/sorties-$ph"/*.drv; do
    d=$(cat "$f"); n=$(basename "$f" .drv)
    echo "  $ph/$n : nix log ($(nix log "$d" 2> /dev/null | wc -l) lignes) $(nix log "$d" 2> /dev/null | compte_flux) ; copie $(compte "$T/sorties-$ph/$n.log")"
  done
done
h "V2 : serveurs et sorties"
for ph in avant pendant apres; do echo "  $ph : sorties et journaux des serveurs $(compte "$T/sorties-$ph"/*.out "$T/sorties-$ph"/*.jsonl)"; done
for o in $(find /nix/store -maxdepth 1 -name '*-r5-pendant-1-six-1.17.0-py2.py3-none-any.whl' ! -name '*.drv'); do
  echo "  sortie $(basename "$o") : sha256 $(sha256sum < "$o" | cut -c1-64) ; $(compte "$o")"
done
h "V3 : journal du démon pendant la fenêtre"
j=$(journalctl -u nix-daemon --since "2026-12-01 11:01:30 UTC" --until "2026-12-01 11:02:05 UTC" --no-pager 2>&1); r=$?
echo "  journalctl : code $r ; $(printf '%s\n' "$j" | wc -l) lignes ; $(printf '%s' "$j" | compte_flux)"
printf '%s\n' "$j" | grep -v -i 'accepted connection\|^-- ' | head -8 | cut -c1-200 | sed 's/^/    /'
h "V4 : état final"
for f in /etc/nix/netrc /etc/nix/cdx-temoin-r5.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin-r5.conf /etc/systemd/system/nix-daemon.service.d; do
  echo "  $f : $([ -e "$f" ] && echo PRÉSENT || echo absent)"
done
echo "  /etc/nix : $(ls /etc/nix | tr '\n' ' ')"
echo "  unité : $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID -p ActiveState | tr '\n' ' ')"
echo "  ports 18446 à 18450 à l'écoute : $(ss -ltn | grep -cE ':184(46|47|48|49|50) ')"
echo "  préparation : $(stat -c '%n %a' "$P" "$P"/* | sed "s|$T/||" | tr '\n' ' ')"
}
n=1; while [ -e "$F/resultats/cdx-temoins-restes5-releve-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes5-releve-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; cat "$L"
