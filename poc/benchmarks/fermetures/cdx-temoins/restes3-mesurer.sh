#!/usr/bin/env bash
# Restes qui demandent sudo (01/12/2026) : mesures sans privilège, en trois phases, autour de restes3-root.sh.
#   bash restes3-mesurer.sh avant      (préparation et contrôles, rien de posé)
#   sudo bash restes3-root.sh poser
#   bash restes3-mesurer.sh pendant    (seule étape dans la fenêtre)
#   sudo bash restes3-root.sh retirer
#   bash restes3-mesurer.sh apres      (preuve du retrait)
# Chaque phase écrit son propre journal, resultats/cdx-temoin-restes3-<phase>-<n>.log, sortie masquée. Serveurs locaux sur
# 127.0.0.1 seulement, arrêtés en fin de phase : serveur-auth.py en HTTPS auto-signé (18443) et en HTTP (18448), scénario
# generic_e2e_basic_auth ; serveur-miroir.py en HTTP (18446), qui ne journalise que le schéma de l'en-tête Authorization.
# S1 : fetchurl de nixpkgs, mode netrc-env de generic-auth.nix (netrcPhase lit CDX_TEMOIN_U et CDX_TEMOIN_P, déclarées dans
#      netrcImpureEnvVars), certificat du témoin passé par derivationArgs comme en GA3b bis ; serveur 18443.
# S2 : builtin:fetchurl (<nix/fetchurl.nix>), netrc-file du démon (/etc/nix/netrc) ; le netrc se juge en HTTP (18448), car
#      builtin:fetchurl vérifie TLS avec l'autorité du démon (fetchurl.cc l. 21-22, filetransfer.cc l. 554) ; HTTPS (18443)
#      seulement comme refus prévu ; un autre port du même hôte (18446) mesure à qui part le netrc.
# Témoin d'exposition : impure-temoin.nix, dérivation à sortie fixe quelconque qui déclare les deux variables ; son journal
# donne leur longueur, jamais leur valeur.
# Prédictions, commitées avant tout lancement :
#   avant : A0 dérivation de S1 sans identifiant, impureEnvVars nomme CDX_TEMOIN_U et CDX_TEMOIN_P, dérivation de GA1
#             inchangée ; dérivations de builtin:fetchurl sans identifiant ;
#           A1 S1 échoue ; le serveur reçoit 4 requêtes, sans identifiant juste (absente ou fausse : le netrc est écrit avec
#             des valeurs vides ; incertain) ;
#           A2 témoin d'exposition : longueurs 0 et 0 ;
#           A3 builtin:fetchurl en HTTP (18448) échoue ; requêtes sans identifiant, 401 (nombre incertain) ;
#           A4 builtin:fetchurl en HTTPS (18443) échoue sur TLS ; 0 requête HTTP ;
#           A5 builtin:fetchurl sur 18446 réussit, sans en-tête Authorization ;
#           A6 builtins.fetchurl côté client, sur 18446 : réussit, sans en-tête Authorization.
#   pendant (après poser) : P1 S1 réussit ; 1 requête juste, 200 ; 0 identifiant dans la dérivation ;
#           P2 témoin d'exposition : longueurs 12 et 12 ; toute dérivation à sortie fixe, de tout utilisateur admis
#             (allowed-users = *), reçoit donc les valeurs ;
#           P3 builtin:fetchurl en HTTP (18448) réussit ; 1 requête juste, 200 ; 0 identifiant dans la dérivation ;
#           P4 builtin:fetchurl en HTTPS (18443) échoue encore sur TLS ; 0 requête HTTP ;
#           P5 builtin:fetchurl sur 18446 réussit, et le serveur y reçoit un en-tête Authorization Basic : le netrc vaut pour
#             tous les ports de l'hôte ;
#           P6 builtins.fetchurl côté client, sur 18446 : /etc/nix/netrc, chemin par défaut du client aussi, lui est illisible
#             (root, 0600) ; l'appel réussit quand même, sans en-tête Authorization (CURL_NETRC_OPTIONAL, filetransfer.cc
#             l. 567 ; incertain).
#   apres (après retirer) : R0 /etc/nix/netrc et /etc/nix/cdx-temoin.env absents, DropInPaths et EnvironmentFiles vides ;
#           R1 témoin d'exposition : longueurs 0 et 0 ; R2 S1 échoue comme A1 ; R3 builtin:fetchurl en HTTP échoue comme A3.
# (Ajouté après relecture du conseiller, avant tout lancement : A6 et P6 ; « pendant » affiche la commande de retrait au début,
#  à la fin et sur interruption ; « apres » affiche l'état et les longueurs, et sort en erreur si la fenêtre n'est pas fermée.)
set -uo pipefail
source "$(dirname "$0")/commun.sh"
phase=${1:-}
case "$phase" in avant | pendant | apres) ;; *) echo "usage : bash $0 avant|pendant|apres" >&2; exit 2 ;; esac
T=$W/restes3; P=$T/prep; O=$T/sorties-$phase
E=$D/generic-auth.nix; I3=$D/impure-temoin.nix
OSSL=/home/linuxbrew/.linuxbrew/bin/openssl
fenetre() { # 0 si un des réglages du témoin est en place
  [ -e /etc/nix/netrc ] || [ -e /etc/nix/cdx-temoin.env ] || [ -e /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf ] \
    || [ -n "$(systemctl show nix-daemon -p EnvironmentFiles --value)" ]
}
case "$phase" in
  avant)
    if fenetre; then echo "un réglage du témoin est déjà en place : lancer d'abord sudo bash restes3-root.sh retirer" >&2; exit 1; fi
    chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$P" "$O"; chmod 700 "$P"
    assembler generic generic_e2e_basic_auth "$T/basic" > /dev/null
    yq -o=json . "$T/basic/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|' > "$T/basic.json" ;;
  pendant)
    [ -e "$T/basic.json" ] || { echo "lancer d'abord la phase avant" >&2; exit 1; }
    fenetre || { echo "aucun réglage du témoin en place : lancer d'abord sudo bash restes3-root.sh poser" >&2; exit 1; }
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
K=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${K#sha256:}
UB=$(jq -r '.artifacts[0].download_url' "$JB"); CH=${UB#https://127.0.0.1:18443}
UH=http://127.0.0.1:18448$CH; UM=http://127.0.0.1:18446/sha256/$HEX

principal() {
h "phase $phase : état du démon et des réglages"
echo "  $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
for f in /etc/nix/netrc /etc/nix/cdx-temoin.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf; do
  if [ -e "$f" ]; then echo "  $f : $(stat -c '%U:%G %a' "$f")"; else echo "  $f : absent"; fi
done
echo "  URL : S1 $UB ; S2 HTTP $UH ; S2 HTTPS $UB ; autre port $UM"
case "$UB" in https://127.0.0.1:18443/*) ;; *) echo "  URL inattendue : arrêt"; exit 1 ;; esac
for p in 18443 18446 18448; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done

if [ "$phase" = avant ]; then
  h "préparation : fichiers du démon (0600), certificat, roue six, miroir"
  [ "$(printf '%s' "$U$PW" | tr -d 'A-Za-z0-9._-' | wc -c)" = 0 ] || { echo "  caractères hors [A-Za-z0-9._-] : arrêt"; exit 1; }
  (umask 077; printf 'CDX_TEMOIN_U=%s\nCDX_TEMOIN_P=%s\n' "$U" "$PW" > "$P/cdx-temoin.env"; printf 'machine 127.0.0.1 login %s password %s\n' "$U" "$PW" > "$P/netrc")
  echo "  $(stat -c '%n %U %a' "$P/cdx-temoin.env" "$P/netrc" | sed "s|$P/||" | tr '\n' ' ')"
  "$OSSL" req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 \
    -days 2 -keyout "$T/cle.pem" -out "$T/cert.pem" > "$T/openssl.log" 2>&1
  echo "  certificat : code $? ; $("$OSSL" x509 -in "$T/cert.pem" -noout -subject -ext subjectAltName 2> /dev/null | tr -s ' \n' ' ')"
fi
R0=$(nix build --impure --no-link --print-out-paths --expr "(builtins.getFlake \"$NP\").legacyPackages.x86_64-linux.fetchurl { url = \"https://files.pythonhosted.org/packages/py2.py3/s/six/six-1.17.0-py2.py3-none-any.whl\"; hash = \"$K\"; name = \"ga-source-six-1.17.0-py2.py3-none-any.whl\"; }" 2> "$O/source.log")
echo "  roue : ${R0:-aucune} ; sha256 $(sha256sum < "$R0" 2> /dev/null | cut -c1-64) ; verrou $HEX"
mkdir -p "$T/miroir/sha256"; [ -e "$T/miroir/sha256/$HEX" ] || cp "$R0" "$T/miroir/sha256/$HEX"
: > "$O/serveur.jsonl"; : > "$O/miroir.jsonl"
python3 -I "$D/serveur-auth.py" 18443 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" > "$O/serveur-18443.out" 2>&1 & P1=$!
python3 -I "$D/serveur-auth.py" 18448 "$JB" "$R0" "$T/cert.pem" "$T/cle.pem" "$O/serveur.jsonl" http > "$O/serveur-18448.out" 2>&1 & P2=$!
python3 -I "$D/serveur-miroir.py" 18446 "$T/miroir" "$O/miroir.jsonl" > "$O/miroir-18446.out" 2>&1 & P3=$!
trap 'kill $P1 $P2 $P3 2> /dev/null' EXIT
timeout 20 bash -c 'until ss -ltn | grep -q ":18443 " && ss -ltn | grep -q ":18448 " && ss -ltn | grep -q ":18446 "; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18443.out") | $(head -1 "$O/serveur-18448.out") | $(head -1 "$O/miroir-18446.out")"
requetes() { # journal ligne-de-départ
  tail -n +$(($2 + 1)) "$1" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end'
}
s1() { # nom
  local a; a=$(wc -l < "$O/serveur.jsonl")
  local x="(builtins.head (import $E { verrou = \"$JB\"; mode = \"netrc-env\"; prefixe = \"r3-$TAG\"; ca = \"$T/cert.pem\"; }).fichiers)"
  local d; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null)
  local P; P=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$1.log"); local r=$?
  echo "  $1 (S1) : code $r ; sortie ${P:-aucune}"
  grep -iE 'trying|error|curl: \(|cannot download' "$O/$1.log" | head -6 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues : $(requetes "$O/serveur.jsonl" "$a")"
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d") ; impureEnvVars avec CDX_TEMOIN : $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .impureEnvVars? // empty | .[] | select(startswith("CDX_TEMOIN"))] | unique | join(",")')"
}
s2() { # nom URL préfixe
  local a b; a=$(wc -l < "$O/serveur.jsonl"); b=$(wc -l < "$O/miroir.jsonl")
  local x="import <nix/fetchurl.nix> { url = \"$2\"; sha256 = \"$HEX\"; name = \"$3-$TAG-six-1.17.0-py2.py3-none-any.whl\"; }"
  local d; d=$(nix eval --impure --raw --expr "($x).drvPath" 2> /dev/null)
  local P; P=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$1.log"); local r=$?
  echo "  $1 (S2) : code $r ; sortie ${P:-aucune}"
  grep -v '^\s*$' "$O/$1.log" | head -4 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues : serveur $(requetes "$O/serveur.jsonl" "$a") ; autre port $(requetes "$O/miroir.jsonl" "$b")"
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d")"
}
client() { # nom : builtins.fetchurl à l'évaluation, côté client, sur 18446 (aucune authentification demandée)
  local b; b=$(wc -l < "$O/miroir.jsonl")
  local P; P=$(nix eval --impure --raw --expr "builtins.fetchurl { url = \"$UM\"; name = \"r3c-$TAG-six-1.17.0-py2.py3-none-any.whl\"; sha256 = \"$HEX\"; }" 2> "$O/$1.log"); local r=$?
  echo "  $1 (client) : code $r ; sortie ${P:-aucune}"
  grep -v '^\s*$' "$O/$1.log" | head -3 | cut -c1-200 | sed 's/^/    /'
  echo "    requêtes reçues sur 18446 : $(requetes "$O/miroir.jsonl" "$b")"
}
temoin() { # nom
  nix build -L --impure --no-link --expr "import $I3 { phase = \"$TAG\"; }" > "$O/$1.log" 2>&1
  echo "  $1 (témoin d'exposition) : code $? ; $(grep -o 'longueurs reçues : .*' "$O/$1.log" | head -1)"
}

case "$phase" in
  avant)
    h "A0 : dérivations, et contrôle de generic-auth.nix étendu"
    GA1=$(nix eval --impure --raw --expr "(builtins.head (import $E { verrou = \"$W/generic-auth/generic_e2e_basic_auth.json\"; mode = \"curl\"; prefixe = \"ga1\"; }).fichiers).drvPath" 2> /dev/null)
    echo "  dérivation de GA1 $([ -n "$GA1" ] && [ "$GA1" = "$(cat "$W/generic-auth/sorties/ga1.drv")" ] && echo inchangée || echo "CHANGÉE ($GA1)")"
    h "A1 : S1 sans variable dans le démon"; s1 a1
    h "A2 : témoin d'exposition"; temoin a2
    h "A3 : builtin:fetchurl en HTTP, sans netrc du démon"; s2 a3 "$UH" r3h
    h "A4 : builtin:fetchurl en HTTPS"; s2 a4 "$UB" r3s
    h "A5 : builtin:fetchurl sur un autre port"; s2 a5 "$UM" r3m
    h "A6 : builtins.fetchurl côté client"; client a6 ;;
  pendant)
    h "P1 : S1, variables dans l'environnement du démon"; s1 p1
    h "P2 : témoin d'exposition"; temoin p2
    h "P3 : builtin:fetchurl en HTTP, netrc du démon"; s2 p3 "$UH" r3h
    h "P4 : builtin:fetchurl en HTTPS"; s2 p4 "$UB" r3s
    h "P5 : builtin:fetchurl sur un autre port du même hôte"; s2 p5 "$UM" r3m
    h "P6 : builtins.fetchurl côté client, /etc/nix/netrc en place"; client p6 ;;
  apres)
    h "R1 : témoin d'exposition"; temoin r1
    h "R2 : S1"; s1 r2
    h "R3 : builtin:fetchurl en HTTP"; s2 r3 "$UH" r3h ;;
esac
kill $P1 $P2 $P3 2> /dev/null; wait $P1 $P2 $P3 2> /dev/null
h "fin de la phase $phase : ports 18443, 18446 et 18448 encore à l'écoute : $(ss -ltn | grep -cE ':184(43|46|48) ')"
}

n=1; while [ -e "$F/resultats/cdx-temoin-restes3-$phase-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoin-restes3-$phase-$n.log
# (les noms dans le store portent la phase et son numéro : une phase relancée ne retrouve pas les sorties d'une autre)
TAG=$phase-$n
RETRAIT="sudo bash $D/restes3-root.sh retirer"
if [ "$phase" = pendant ]; then
  echo "FENÊTRE OUVERTE : quoi qu'il arrive pendant cette mesure, lancer ensuite  $RETRAIT"
  trap 'echo; echo "Mesure interrompue : lancer maintenant  $RETRAIT"; exit 130' INT TERM
fi
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -4 "$L"
case "$phase" in
  avant) echo "ÉTAPE SUIVANTE : sudo bash $D/restes3-root.sh poser" ;;
  pendant) echo "ÉTAPE SUIVANTE, À FAIRE MAINTENANT : $RETRAIT" ;;
  apres)
    echo "État après le retrait :"
    ferme=1
    for f in /etc/nix/netrc /etc/nix/cdx-temoin.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf; do
      if [ -e "$f" ]; then echo "  $f : PRÉSENT"; ferme=0; else echo "  $f : absent"; fi
    done
    ef=$(systemctl show nix-daemon -p EnvironmentFiles --value); dp=$(systemctl show nix-daemon -p DropInPaths --value)
    echo "  EnvironmentFiles « $ef » ; DropInPaths « $dp »"
    [ -z "$ef" ] && [ -z "$dp" ] || ferme=0
    lg=$(grep -o 'longueurs reçues : .*' "$O/r1.log" 2> /dev/null | head -1)
    echo "  témoin d'exposition : ${lg:-aucune ligne}"
    [ "$lg" = "longueurs reçues : CDX_TEMOIN_U 0 ; CDX_TEMOIN_P 0" ] || ferme=0
    if [ "$ferme" = 1 ]; then echo "FENÊTRE FERMÉE"; else echo "FENÊTRE NON FERMÉE : relancer  $RETRAIT  puis cette phase" >&2; exit 1; fi ;;
esac
