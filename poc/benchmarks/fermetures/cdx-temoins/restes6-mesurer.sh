#!/usr/bin/env bash
# Restes, sixième passe (01/12/2026) : builtin:fetchurl avec un netrc du démon qui nomme l'hôte propre d'un miroir. Le netrc
# du démon ne nomme que 127.0.0.2, l'hôte du premier miroir ; l'URL principale et le second miroir sont sur 127.0.0.1.
# Frère de restes5-mesurer.sh, qui n'est pas touché ; dossier de travail $W/restes6, noms dans le store en r6-….
# Mesures sans privilège, en trois phases, autour de restes6-root.sh :
#   bash restes6-mesurer.sh avant      (préparation et contrôles, rien de posé ; lance aussi « restes6-root.sh controler »)
#   sudo bash restes6-root.sh poser
#   bash restes6-mesurer.sh pendant    (seule étape dans la fenêtre)
#   sudo bash restes6-root.sh retirer
#   bash restes6-mesurer.sh apres      (preuve du retrait)
# Chaque phase écrit son journal, resultats/cdx-temoin-restes6-<phase>-<n>.log, sortie masquée, et arrête ses serveurs.
# Serveurs, tous sur la boucle locale, scénario generic_e2e_basic_auth du corpus de Hermeto :
#   - serveur-auth.py en HTTP sur 127.0.0.1:18448 : URL principale, exige le basique ;
#   - serveur-miroir.py qui exige le basique, sur 127.0.0.2:18446 (dossier miroir-a) et sur 127.0.0.1:18449 (dossier
#     miroir-b), les deux miroirs que la pose donne au démon (hashed-mirrors, dans cet ordre, comme à la cinquième passe).
# Store local (essais L, phase avant seulement) : --store $W/restes6/store-local, sans privilège ni démon ; le client y
# tient lui-même netrc-file et hashed-mirrors. Une sonde hors journal (11:52:49 UTC) y a construit un builtin:fetchurl par
# HTTP sur 127.0.0.2.
# Prédictions, commitées avant tout lancement :
#   avant (rien de posé) :
#     C0 restes6-root.sh controler : code 0 ; dossier de surcharge de nix-daemon absent ; disposition : 18446 sans identifiant
#        401 ; avec le netrc préparé (curl --netrc-file, aucune valeur en ligne de commande) : 18446 200, somme du verrou ;
#        18449 et 18448 401 (le netrc ne nomme que 127.0.0.2) ; écoutes génériques : chaque port sur 0.0.0.0 ou * est
#        joignable par 127.0.0.2 ; ceux sur [::] : incertain (selon IPV6_V6ONLY de chaque prise).
#     B1 builtin:fetchurl, store du démon, sans réglage du démon, URL principale 18448 : 0 requête aux miroirs ; 18448 1 GET
#        sans en-tête, 401, non relancé ; échec (comme B5 et R2 de la cinquième passe).
#     B2 comme B1, le client passe --option hashed-mirrors (les deux miroirs) et --option netrc-file (le netrc préparé) :
#        deux avertissements « ignoring the client-specified setting » (daemon.cc l. 296-308 : ni l'un ni l'autre n'est admis
#        d'un client hors confiance) ; mêmes requêtes que B1 ; échec.
#     L1 store local, mêmes options que B2 : 18446 1 GET basique juste, 200 ; 0 requête sur 18449 et 18448 ; réussite, somme
#        du verrou ; affichage du client muet sur les miroirs ; journal gardé : 18446 nommé, 0 code, 0 identifiant ;
#        0 identifiant dans la dérivation. Incertain : que --option netrc-file atteigne le builtin en store local
#        (derivation-builder.cc l. 1308-1312 lit fileTransferSettings.netrcFile ; son lien avec --option n'est pas lu).
#     L2 comme L1, fichier retiré du dossier de 18446, et --keep-failed : 18446 1 GET basique juste, 404 ; 18449 1 GET sans
#        en-tête, 401 ; 18448 1 GET sans en-tête, 401, non relancé ; échec ; le message ne nomme que l'URL principale, avec
#        « HTTP error 401 » ; 0 ligne « keeping build directory » (derivation-builder.cc l. 2020-2027 : le dossier d'un
#        builtin n'est jamais gardé, « like a copy of netrc »).
#   pendant (après poser) :
#     DC1 builtin:fetchurl, store du démon, réglages du démon, URL principale 18448 : comme L1. 18446 1 GET basique juste,
#        200 ; 0 requête sur 18449 et 18448 ; réussite ; journal gardé : 18446 nommé, 0 code ; 0 identifiant (dérivation,
#        journal gardé, affichage).
#     DC2 comme DC1, fichier retiré du dossier de 18446, et --keep-failed (keepFailed est admis d'un client hors confiance,
#        daemon.cc l. 236) : comme L2. 18446 404 ; 18449 401 sans en-tête ; 18448 401 sans en-tête, non relancé ; échec ;
#        0 ligne « keeping build directory ».
#   apres (après retirer) :
#     R0 fichiers du témoin absents, DropInPaths et EnvironmentFiles vides, dossier de surcharge absent.
#     R1 DC1 : comme B1 (0 requête aux miroirs, 401 sur 18448).
set -uo pipefail
source "$(dirname "$0")/commun.sh"
phase=${1:-}
case "$phase" in avant | pendant | apres) ;; *) echo "usage : bash $0 avant|pendant|apres" >&2; exit 2 ;; esac
T=$W/restes6; P=$T/prep; O=$T/sorties-$phase; SL=$T/store-local
ROUE=six-1.17.0-py2.py3-none-any.whl
DDS=/etc/systemd/system/nix-daemon.service.d
ENVF=/etc/nix/cdx-temoin-r6.env; DROP=$DDS/cdx-temoin-r6.conf
FICHIERS=(/etc/nix/netrc "$ENVF" "$DROP" /etc/nix/cdx-temoin-r5.env "$DDS/cdx-temoin-r5.conf" /etc/nix/cdx-temoin.env "$DDS/cdx-temoin.conf")
fenetre() { # 0 si un des réglages d'un témoin est en place
  local f; for f in "${FICHIERS[@]}"; do [ -e "$f" ] && return 0; done
  [ -n "$(systemctl show nix-daemon -p EnvironmentFiles --value)" ]
}
case "$phase" in
  avant)
    if fenetre; then echo "un réglage de témoin est déjà en place : lancer d'abord sudo bash restes6-root.sh retirer" >&2; exit 1; fi
    chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$P" "$O"; chmod 700 "$P"
    assembler generic generic_e2e_basic_auth "$T/basic" > /dev/null
    yq -o=json . "$T/basic/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|' > "$T/basic.json" ;;
  pendant)
    [ -e "$T/basic.json" ] || { echo "lancer d'abord la phase avant" >&2; exit 1; }
    [ -e "$DROP" ] && [ -e /etc/nix/netrc ] || { echo "réglages du témoin absents : lancer d'abord sudo bash restes6-root.sh poser" >&2; exit 1; }
    chmod -R u+w "$O" 2> /dev/null; rm -rf "$O"; mkdir -p "$O" ;;
  apres)
    [ -e "$T/basic.json" ] || { echo "lancer d'abord la phase avant" >&2; exit 1; }
    chmod -R u+w "$O" 2> /dev/null; rm -rf "$O"; mkdir -p "$O" ;;
esac
JB=$T/basic.json
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() { # fichiers ou dossiers : occurrences du mot de passe et du basique encodé
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
compte_flux() { local t; t=$(cat); echo "mot de passe $(printf '%s' "$t" | grep -F -c -- "$PW") | basique encodé $(printf '%s' "$t" | grep -F -c -- "$B64")"; }
# codes HTTP comptés comme mots isolés : la somme en hexadécimal des URL de miroir peut contenir « 401 » ou « 404 »
CODE401='(^|[^0-9A-Za-z])401([^0-9A-Za-z]|$)'; CODE404='(^|[^0-9A-Za-z])404([^0-9A-Za-z]|$)'
garde() { # journal gardé par Nix, sur l'entrée : lignes, mentions des miroirs et des codes, identifiants
  # (corrigé après le journal cdx-temoin-restes6-avant-1 : le journal gardé colore le code, « [35;1m401 », et le motif de mot
  #  isolé ne le comptait pas ; les codes de couleur sont retirés avant de compter)
  local t; t=$(sed 's/\x1b\[[0-9;]*m//g')
  echo "$(printf '%s\n' "$t" | grep -c .) lignes ; nommant 127.0.0.2 $(printf '%s\n' "$t" | grep -c '127\.0\.0\.2') ; :18446 $(printf '%s\n' "$t" | grep -c ':18446') ; :18449 $(printf '%s\n' "$t" | grep -c ':18449') ; :18448 $(printf '%s\n' "$t" | grep -c ':18448') ; 401 $(printf '%s\n' "$t" | grep -c -E "$CODE401") ; 404 $(printf '%s\n' "$t" | grep -c -E "$CODE404") ; $(printf '%s' "$t" | compte_flux)"
}
K=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${K#sha256:}
UB=$(jq -r '.artifacts[0].download_url' "$JB"); CH=${UB#https://127.0.0.1:18443}
UH=http://127.0.0.1:18448$CH
MIROIRS="http://127.0.0.2:18446/ http://127.0.0.1:18449/"

principal() {
h "phase $phase : état du démon et des réglages"
echo "  $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
for f in "${FICHIERS[@]}"; do
  if [ -e "$f" ]; then echo "  $f : $(stat -c '%U:%G %a' "$f")"; else echo "  $f : absent"; fi
done
echo "  URL principale $UH ; miroirs du démon prévus par la pose : $MIROIRS ; netrc du démon prévu : machine 127.0.0.2"
case "$UB" in https://127.0.0.1:18443/*) ;; *) echo "  URL inattendue : arrêt"; exit 1 ;; esac
for p in 18446 18448 18449; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done

if [ "$phase" = avant ]; then
  h "préparation : fichiers du démon (0600, dossier 0700)"
  [ "$(printf '%s' "$U$PW" | tr -d 'A-Za-z0-9._-' | wc -c)" = 0 ] || { echo "  caractères hors [A-Za-z0-9._-] : arrêt"; exit 1; }
  (umask 077
   printf 'NIX_CONFIG=hashed-mirrors = %s\n' "$MIROIRS" > "$P/cdx-temoin-r6.env"
   printf 'machine 127.0.0.2 login %s password %s\n' "$U" "$PW" > "$P/netrc")
  echo "  $(stat -c '%n %U %a' "$P" "$P/cdx-temoin-r6.env" "$P/netrc" | sed "s|$T/||" | tr '\n' ' ')"
fi
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/$ROUE\"; hash = \"$K\"; name = \"ga-source-$ROUE\"; }" 2> "$O/source.log")
echo "  roue : ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou $HEX"
for m in miroir-a miroir-b; do
  mkdir -p "$T/$m/sha256"; [ -e "$T/$m/sha256/$HEX" ] || { cp "$R0" "$T/$m/sha256/$HEX"; chmod u+w "$T/$m/sha256/$HEX"; }
done
: > "$O/serveur.jsonl"; : > "$O/miroir.jsonl"
python3 -I "$D/serveur-auth.py" 18448 "$JB" "$R0" - - "$O/serveur.jsonl" http > "$O/serveur-18448.out" 2>&1 & P1=$!
python3 -I "$D/serveur-miroir.py" 18446 "$T/miroir-a" "$O/miroir.jsonl" exiger="$JB" hote=127.0.0.2 > "$O/miroir-18446.out" 2>&1 & P2=$!
python3 -I "$D/serveur-miroir.py" 18449 "$T/miroir-b" "$O/miroir.jsonl" exiger="$JB" > "$O/miroir-18449.out" 2>&1 & P3=$!
trap 'kill $P1 $P2 $P3 2> /dev/null' EXIT
timeout 20 bash -c 'until [ "$(ss -ltn | grep -cE "127\.0\.0\.1:18448 |127\.0\.0\.2:18446 |127\.0\.0\.1:18449 ")" = 3 ]; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18448.out") | $(head -1 "$O/miroir-18446.out") | $(head -1 "$O/miroir-18449.out")"
echo "  à l'écoute : $(ss -ltn | grep -oE '127\.0\.0\.[0-9]+:184(46|47|48|49|50) ' | sort | tr '\n' ' ')"
requetes() { # journal ligne-de-départ
  tail -n +$(($2 + 1)) "$1" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end'
}
nouvelle() { echo "sortie attendue $(basename "$1") ; absente du store avant l'essai : $([ -e "$2" ] && echo NON || echo oui)"; }
journal_lu() { # nom : affichage du client (stderr de nix build)
  echo "    affichage du client : $(grep -c . "$O/$1.log") lignes ; « retrying » $(grep -c 'retrying' "$O/$1.log") ; « ignoring the client-specified setting » $(grep -c 'ignoring the client-specified setting' "$O/$1.log") ; « keeping build directory » $(grep -c 'keeping build directory' "$O/$1.log") ; nommant 127.0.0.2 $(grep -c '127\.0\.0\.2' "$O/$1.log") ; :18449 $(grep -c ':18449' "$O/$1.log") ; « HTTP error 401 » $(grep -c 'HTTP error 401' "$O/$1.log")"
  grep -iE 'warning|error|ignoring|keeping|cannot download|curl: \(' "$O/$1.log" | head -6 | cut -c1-220 | sed 's/^/    /'
}
essai() { # nom URL store(vide = celui du démon) [options du client…] : builtin:fetchurl par <nix/fetchurl.nix>
  local n=$1 u=$2 s=$3; shift 3
  local so=() racine=""; [ -n "$s" ] && { so=(--store "$s"); racine=$s; : > "$O/$n.local"; }
  local x="import <nix/fetchurl.nix> { url = \"$u\"; sha256 = \"$HEX\"; name = \"$n-$TAG-$ROUE\"; }"
  local d o; d=$(nix eval "${so[@]}" --impure --raw --expr "($x).drvPath" 2> /dev/null); o=$(nix eval "${so[@]}" --impure --raw --expr "($x).outPath" 2> /dev/null)
  echo "  store : ${s:-celui du démon} ; URL principale $u ; $(nouvelle "$o" "$racine$o")"; echo "$d" > "$O/$n.drv"
  local a b; a=$(wc -l < "$O/serveur.jsonl"); b=$(wc -l < "$O/miroir.jsonl")
  local R; R=$(nix build "${so[@]}" -L --impure --no-link --print-out-paths "$@" --expr "$x" 2> "$O/$n.log"); local r=$?
  echo "  code $r ; sortie ${R:-aucune}"; [ -n "$R" ] && echo "    sha256 de la sortie $(sha256sum < "$racine$R" | cut -c1-64)"
  journal_lu "$n"
  local q; q="URL principale (18448) $(requetes "$O/serveur.jsonl" "$a") ; miroirs $(requetes "$O/miroir.jsonl" "$b")"
  echo "    requêtes reçues : $q"; echo "$q" > "$O/$n.req"
  echo "    journal gardé par Nix : $(nix log "${so[@]}" "$d" 2> /dev/null | garde)"
  echo "    dérivation $(basename "$d") : identifiants $(compte "$racine$d") ; $(nix derivation show "${so[@]}" "$d" 2> /dev/null | jq -r '.derivations[] | "builder \(.builder) ; outputHashMode \(.env.outputHashMode // "absent") ; unpack « \(.env.unpack // "absent") » ; executable « \(.env.executable // "absent") »"')"
}
OPTS=(--option hashed-mirrors "$MIROIRS" --option netrc-file "$P/netrc")

case "$phase" in
  avant)
    h "C0 : contrôles de la préparation, disposition des miroirs, écoutes génériques"
    c0=$(bash "$D/restes6-root.sh" controler 2>&1); rc0=$?
    echo "  restes6-root.sh controler : code $rc0"; printf '%s\n' "$c0" | head -3 | sed 's/^/    /'
    echo "  dossier de surcharge de nix-daemon : $([ -d "$DDS" ] && echo présent || echo absent)"
    a=$(wc -l < "$O/miroir.jsonl"); a2=$(wc -l < "$O/serveur.jsonl")
    echo "  disposition : 18446 sans identifiant $(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.2:18446/sha256/$HEX") ; avec le netrc préparé : 18446 $(curl -s --netrc-file "$P/netrc" -o "$T/c0.whl" -w '%{http_code}' "http://127.0.0.2:18446/sha256/$HEX") (sha256 $(sha256sum < "$T/c0.whl" | cut -c1-64)) ; 18449 $(curl -s --netrc-file "$P/netrc" -o /dev/null -w '%{http_code}' "http://127.0.0.1:18449/sha256/$HEX") ; 18448 $(curl -s --netrc-file "$P/netrc" -o /dev/null -w '%{http_code}' "$UH")"
    echo "  requêtes reçues : miroirs $(requetes "$O/miroir.jsonl" "$a") ; URL principale $(requetes "$O/serveur.jsonl" "$a2")"
    g=$(ss -ltnH | awk '{print $4}' | grep -E '^(0\.0\.0\.0|\[::\]|\*):' | sort -u)
    echo "  écoutes génériques ($(printf '%s\n' "$g" | grep -c .)) : $(printf '%s\n' "$g" | tr '\n' ' ')"
    for fam in '0\.0\.0\.0' '\*' '\[::\]'; do
      ps_=$(printf '%s\n' "$g" | grep -E "^$fam:" | sed 's/.*://' | sort -un); j=0; t=0
      for p in $ps_; do t=$((t + 1)); timeout 2 bash -c "exec 3<>/dev/tcp/127.0.0.2/$p" 2> /dev/null && j=$((j + 1)); done
      echo "    sur ${fam//\\/} : $t port(s), joignables par 127.0.0.2 (connexion TCP seule, rien d'envoyé) : $j ($(printf '%s ' $ps_))"
    done
    echo "  dossier de la cinquième passe, non touché : $(find "$W/restes5" -type f | wc -l) fichiers"
    h "B1 : builtin:fetchurl, store du démon, sans réglage du démon"; essai b1 "$UH" ""
    h "B2 : comme B1, hashed-mirrors et netrc-file passés au démon par le client"; essai b2 "$UH" "" "${OPTS[@]}"
    h "L1 : store local sans privilège, mêmes options, réglages tenus par le client"; essai l1 "$UH" "$SL" "${OPTS[@]}"
    rm -f "$T/miroir-a/sha256/$HEX"
    h "L2 : comme L1, fichier retiré du dossier de 18446 ($(ls "$T/miroir-a/sha256" | wc -l) fichier), --keep-failed"; essai l2 "$UH" "$SL" --keep-failed "${OPTS[@]}" ;;
  pendant)
    h "DC1 : builtin:fetchurl, store du démon, netrc et miroirs du démon"; essai dc1 "$UH" ""
    rm -f "$T/miroir-a/sha256/$HEX"
    h "DC2 : comme DC1, fichier retiré du dossier de 18446 ($(ls "$T/miroir-a/sha256" | wc -l) fichier), --keep-failed"; essai dc2 "$UH" "" --keep-failed ;;
  apres)
    h "R1 : DC1"; essai r1 "$UH" "" ;;
esac
kill $P1 $P2 $P3 2> /dev/null; wait $P1 $P2 $P3 2> /dev/null
h "fin de la phase $phase : ports 18446, 18448 et 18449 encore à l'écoute : $(ss -ltn | grep -cE ':184(46|48|49) ')"
}

n=1; while [ -e "$F/resultats/cdx-temoin-restes6-$phase-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoin-restes6-$phase-$n.log
# (les noms dans le store portent la passe, la phase et son numéro : une phase relancée ne retrouve pas les sorties d'une autre)
TAG=r6-$phase-$n
RETRAIT="sudo bash $D/restes6-root.sh retirer"
if [ "$phase" = pendant ]; then
  echo "FENÊTRE OUVERTE : quoi qu'il arrive pendant cette mesure, lancer ensuite  $RETRAIT"
  trap 'echo; echo "Mesure interrompue : lancer maintenant  $RETRAIT"; exit 130' INT TERM
fi
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -4 "$L"
case "$phase" in
  avant) echo "ÉTAPE SUIVANTE : sudo bash $D/restes6-root.sh poser" ;;
  pendant) echo "ÉTAPE SUIVANTE, À FAIRE MAINTENANT : $RETRAIT" ;;
  apres)
    echo "État après le retrait :"
    ferme=1
    for f in "${FICHIERS[@]}"; do
      if [ -e "$f" ]; then echo "  $f : PRÉSENT"; ferme=0; else echo "  $f : absent"; fi
    done
    ef=$(systemctl show nix-daemon -p EnvironmentFiles --value); dp=$(systemctl show nix-daemon -p DropInPaths --value)
    echo "  EnvironmentFiles « $ef » ; DropInPaths « $dp » ; dossier de surcharge $([ -d "$DDS" ] && echo PRÉSENT || echo absent)"
    [ -z "$ef" ] && [ -z "$dp" ] || ferme=0
    rq=$(cat "$O/r1.req" 2> /dev/null)
    echo "  R1, requêtes : ${rq:-aucune ligne}"
    case "$rq" in *"miroirs aucune") ;; *) ferme=0 ;; esac
    if [ "$ferme" = 1 ]; then echo "FENÊTRE FERMÉE"; else echo "FENÊTRE NON FERMÉE : relancer  $RETRAIT  puis cette phase" >&2; exit 1; fi ;;
esac
