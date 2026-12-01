#!/usr/bin/env bash
# Restes, sixième passe (01/12/2026) : relevé après la fenêtre, en lecture seule, par la session. Écrit avant la fenêtre, avec
# les compléments que la cinquième passe a dû ajouter après coup (relevé restes5-releve-2). Journal
# resultats/cdx-temoins-restes6-releve-<n>.log, sortie masquée, comptes seulement.
#   V1 : journaux gardés par Nix (nix log) de toutes les dérivations de la passe, store du démon et store local : lignes,
#        mentions des miroirs et des codes 401 et 404, identifiants ; et leurs copies (affichage du client).
#   V2 : identifiants dans les dossiers sorties-* entiers, dans le store local entier, et dans les sorties construites.
#   V3 : chemins de sortie de la passe : taille, propriétaire, droits, validité (fichiers vides et .lock des échecs).
#   V4 : journal du démon sur la fenêtre (de 60 s avant le début de pendant-1 à 5 s après la fin du dernier journal apres),
#        lignes entières, masquées.
#   V5 : état final : fichiers de /etc, propriétés de l'unité, ports, préparation (droits seulement), dossier de la
#        cinquième passe (nombre de fichiers, à comparer à celui de la phase avant).
source "$(dirname "$0")/commun.sh"
T=$W/restes6; P=$T/prep; SL=$T/store-local; JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() {
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
compte_flux() { local t; t=$(cat); echo "mot de passe $(printf '%s' "$t" | grep -F -c -- "$PW") | basique encodé $(printf '%s' "$t" | grep -F -c -- "$B64")"; }
CODE401='(^|[^0-9A-Za-z])401([^0-9A-Za-z]|$)'; CODE404='(^|[^0-9A-Za-z])404([^0-9A-Za-z]|$)'
garde() { # (codes de couleur retirés avant de compter : voir garde() dans restes6-mesurer.sh)
  local t; t=$(sed 's/\x1b\[[0-9;]*m//g')
  echo "$(printf '%s\n' "$t" | grep -c .) lignes ; nommant 127.0.0.2 $(printf '%s\n' "$t" | grep -c '127\.0\.0\.2') ; :18446 $(printf '%s\n' "$t" | grep -c ':18446') ; :18449 $(printf '%s\n' "$t" | grep -c ':18449') ; 401 $(printf '%s\n' "$t" | grep -c -E "$CODE401") ; 404 $(printf '%s\n' "$t" | grep -c -E "$CODE404") ; $(printf '%s' "$t" | compte_flux)"
}
dernier() { # préfixe : chemin du journal de plus haut numéro
  local n=1; while [ -e "$F/resultats/$1-$((n + 1)).log" ]; do n=$((n + 1)); done; echo "$F/resultats/$1-$n.log"
}
principal() {
h "V1 : journaux gardés par Nix, toutes les dérivations de la passe"
for ph in avant pendant apres; do
  for f in "$T/sorties-$ph"/*.drv; do
    d=$(cat "$f"); n=$(basename "$f" .drv); so=(); [ -e "$T/sorties-$ph/$n.local" ] && so=(--store "$SL")
    echo "  $ph/$n ($([ ${#so[@]} = 0 ] && echo "store du démon" || echo "store local")) : nix log $(nix log "${so[@]}" "$d" 2> /dev/null | garde) ; copie $(compte "$T/sorties-$ph/$n.log")"
  done
done
for j in "$F"/resultats/cdx-temoin-restes6-apres-*.log; do
  for b in $(grep -o '[a-z0-9]\{32\}-r1-r6-apres-[0-9]*-six-1.17.0-py2.py3-none-any.whl.drv' "$j" | sort -u); do
    echo "  $(basename "$j" .log) : $b : nix log $(nix log "/nix/store/$b" 2> /dev/null | garde) ; dérivation $(compte "/nix/store/$b")"
  done
done
h "V2 : identifiants, dossiers et sorties"
for ph in avant pendant apres; do echo "  sorties-$ph (dossier entier, $(find "$T/sorties-$ph" -type f | wc -l) fichiers) : $(compte "$T/sorties-$ph")"; done
echo "  store local entier ($(find "$SL" -type f 2> /dev/null | wc -l) fichiers) : $(compte "$SL")"
h "V3 : chemins de sortie de la passe"
for p in $(find /nix/store -maxdepth 1 -name '*-r6-*-six-1.17.0-py2.py3-none-any.whl*' ! -name '*.drv' | sort -t- -k2); do
  echo "  store du démon : $(basename "$p") : $(stat -c '%s octets, %U %a' "$p") ; valide $(nix-store --check-validity "$p" 2> /dev/null && echo oui || echo non) ; $(compte "$p")"
done
for p in $(find "$SL/nix/store" -maxdepth 1 -name '*-r6-*-six-1.17.0-py2.py3-none-any.whl*' ! -name '*.drv' 2> /dev/null | sort); do
  echo "  store local : $(basename "$p") : $(stat -c '%s octets, %U %a' "$p") ; valide $(nix path-info --store "$SL" "/nix/store/$(basename "$p")" > /dev/null 2>&1 && echo oui || echo non) ; $(compte "$p")"
done
h "V4 : journal du démon sur la fenêtre"
jp=$F/resultats/cdx-temoin-restes6-pendant-1.log; ja=$(dernier cdx-temoin-restes6-apres)
if [ -e "$jp" ] && [ -e "$ja" ]; then
  de=$(date -u -d "$(head -1 "$jp") - 60 seconds" +'%Y-%m-%d %H:%M:%S'); a=$(date -u -d "$(tail -1 "$ja") + 5 seconds" +'%Y-%m-%d %H:%M:%S')
  j=$(journalctl -u nix-daemon --since "$de UTC" --until "$a UTC" --no-pager 2>&1); r=$?
  echo "  de $de à $a UTC ($(basename "$ja" .log)) : journalctl code $r ; $(printf '%s\n' "$j" | wc -l) lignes ; $(printf '%s' "$j" | compte_flux)"
  printf '%s\n' "$j" | cut -c1-200 | sed 's/^/    /'
else
  echo "  journal pendant-1 ou apres absent : rien à relever"
fi
h "V5 : état final"
for f in /etc/nix/netrc /etc/nix/cdx-temoin-r6.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin-r6.conf /etc/systemd/system/nix-daemon.service.d; do
  echo "  $f : $([ -e "$f" ] && echo PRÉSENT || echo absent)"
done
echo "  /etc/nix : $(ls /etc/nix | tr '\n' ' ')"
echo "  unité : $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID -p ActiveState | tr '\n' ' ')"
echo "  ports 18446, 18448 et 18449 à l'écoute : $(ss -ltn | grep -cE ':184(46|48|49) ')"
echo "  préparation : $(stat -c '%n %a' "$P" "$P"/* | sed "s|$T/||" | tr '\n' ' ')"
echo "  dossier de la cinquième passe : $(find "$W/restes5" -type f | wc -l) fichiers"
}
n=1; while [ -e "$F/resultats/cdx-temoins-restes6-releve-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes6-releve-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; cat "$L"
