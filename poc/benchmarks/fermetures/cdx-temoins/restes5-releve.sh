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
# (Ajouté après relecture du conseiller, après le journal releve-1 : « bash restes5-releve.sh complement ».)
#   W1 : journaux gardés par Nix (nix log) de b1, b5, db1, db2, db3 : lignes, mentions des miroirs (127.0.0.2, :18446, :18449)
#        et des codes 401 et 404, et ces lignes elles-mêmes (masquées) ; le « sans trace » de DB1 à DB3 était jugé sur
#        l'affichage du client seulement.
#   W2 : identifiants dans les dossiers sorties-* entiers, dans le nix log des témoins d'exposition (b6, q0, r0 de apres-2) et
#        des dérivations sans copie gardée (b2 ; r1 et r2 de apres-1, lues dans son journal).
#   W3 : validité et forme des chemins de sortie des échecs (fichier vide, .lock), pour les dix essais construits.
#   W4 : journal du démon sur la fenêtre, lignes entières (masquées).
if [ "${1:-}" = complement ]; then
  principal() {
    h "W1 : journaux gardés par Nix des essais builtin:fetchurl"
    for f in avant/b1 avant/b5 pendant/db1 pendant/db2 pendant/db3; do
      d=$(cat "$T/sorties-${f%/*}/${f#*/}.drv"); l=$(nix log "$d" 2> /dev/null)
      echo "  $f : nix log $(printf '%s\n' "$l" | wc -l) lignes ; copie du client $(wc -l < "$T/sorties-${f%/*}/${f#*/}.log") lignes ; nommant 127.0.0.2 $(printf '%s\n' "$l" | grep -c '127\.0\.0\.2') ; :18446 $(printf '%s\n' "$l" | grep -c ':18446') ; :18449 $(printf '%s\n' "$l" | grep -c ':18449') ; 401 $(printf '%s\n' "$l" | grep -c '401') ; 404 $(printf '%s\n' "$l" | grep -c '404')"
      printf '%s\n' "$l" | grep -E '127\.0\.0\.2|:18446|:18449|401|404' | cut -c1-220 | sed 's/^/    /'
    done
    echo "  db1, nix log entier :"; nix log "$(cat "$T/sorties-pendant/db1.drv")" 2> /dev/null | cut -c1-200 | sed 's/^/    /'
    h "W2 : identifiants, dossiers et témoins"
    for ph in avant pendant apres; do echo "  sorties-$ph (dossier entier, $(find "$T/sorties-$ph" -type f | wc -l) fichiers) : $(compte "$T/sorties-$ph")"; done
    for x in "b6 r5-avant-1" "q0 r5-pendant-1" "r0 r5-apres-2"; do
      set -- $x; d=$(nix eval --impure --raw --expr "(import $D/impure-temoin.nix { phase = \"$2\"; }).drvPath" 2> /dev/null)
      echo "  témoin $1 ($(basename "$d")) : nix log $(nix log "$d" 2> /dev/null | compte_flux) ; dérivation $(compte "$d") ; $(nix log "$d" 2> /dev/null | grep -o 'longueurs reçues : .*' | head -1)"
    done
    for b in $(grep -o '[a-z0-9]\{32\}-\(b2-r5-avant-1\|r1-r5-apres-1\|r2-r5-apres-1\)-six-1.17.0-py2.py3-none-any.whl.drv' "$F"/resultats/cdx-temoin-restes5-avant-1.log "$F"/resultats/cdx-temoin-restes5-apres-1.log | cut -d: -f2 | sort -u); do
      echo "  $b : nix log $(nix log "/nix/store/$b" 2> /dev/null | compte_flux) ; dérivation $(compte "/nix/store/$b")"
    done
    b2=$(nix eval --impure --raw --expr "(builtins.head (import $D/generic-auth.nix { verrou = \"$T/miroir.json\"; mode = \"aucune\"; prefixe = \"b2-r5-avant-1\"; miroirs = [ ]; }).fichiers).drvPath" 2> /dev/null)
    echo "  b2 ($(basename "$b2")) : nix log $(nix log "$b2" 2> /dev/null | compte_flux) ; dérivation $(compte "$b2")"
    h "W3 : chemins de sortie des essais construits"
    for p in $(find /nix/store -maxdepth 1 -name '*-r5-*-six-1.17.0-py2.py3-none-any.whl*' ! -name '*.drv' | sort -t- -k2); do
      echo "  $(basename "$p") : $(stat -c '%s octets, %U %a' "$p") ; valide $(nix-store --check-validity "$p" 2> /dev/null && echo oui || echo non)"
    done
    h "W4 : journal du démon sur la fenêtre, lignes entières"
    journalctl -u nix-daemon --since "2026-12-01 11:01:30 UTC" --until "2026-12-01 11:02:05 UTC" --no-pager 2>&1 | cut -c1-200 | sed 's/^/  /'
  }
  n=1; while [ -e "$F/resultats/cdx-temoins-restes5-releve-$n.log" ]; do n=$((n + 1)); done
  L=$F/resultats/cdx-temoins-restes5-releve-$n.log
  { date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
  echo "journal : $L"; cat "$L"; exit 0
fi
n=1; while [ -e "$F/resultats/cdx-temoins-restes5-releve-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes5-releve-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; cat "$L"
