#!/usr/bin/env bash
# Restes, cinquième passe (01/12/2026) : un miroir par empreinte qui exige des identifiants, servi par les voies du démon.
# Mesures sans privilège, en trois phases, autour de restes5-root.sh :
#   bash restes5-mesurer.sh avant      (préparation et contrôles, rien de posé ; lance aussi « restes5-root.sh controler »)
#   sudo bash restes5-root.sh poser
#   bash restes5-mesurer.sh pendant    (seule étape dans la fenêtre)
#   sudo bash restes5-root.sh retirer
#   bash restes5-mesurer.sh apres      (preuve du retrait)
# Chaque phase écrit son journal, resultats/cdx-temoin-restes5-<phase>-<n>.log, sortie masquée, et arrête ses serveurs.
# Serveurs, tous sur la boucle locale, scénario generic_e2e_basic_auth du corpus de Hermeto :
#   - serveur-auth.py en HTTP sur 127.0.0.1:18448 : URL principale des essais DB, exige le basique ;
#   - serveur-miroir.py qui exige le basique, sur 127.0.0.2:18446 (dossier miroir-a) et sur 127.0.0.1:18449 (dossier
#     miroir-b), les deux miroirs que la pose donne au démon (hashed-mirrors, dans cet ordre) ;
#   - serveur-miroir.py sans option sur 127.0.0.2:18450 (dossier miroir-a), pour B1 à B3 seulement ;
#   - URL principale fermée : http://127.0.0.1:18447/…, où rien n'écoute.
# Deux voies du démon, celles que nomme le cadrage de la quatrième passe :
#   DA : fetchurl de nixpkgs, netrcImpureEnvVars (mode netrc-env de generic-auth.nix : netrcPhase écrit le netrc avec
#        CDX_TEMOIN_U et CDX_TEMOIN_P, prises dans l'environnement du démon), miroir donné par config.hashedMirrors ;
#   DB : builtin:fetchurl (<nix/fetchurl.nix>), avec le netrc-file du démon (/etc/nix/netrc) et ses hashed-mirrors, posés
#        par NIX_CONFIG dans l'environnement du démon.
# Témoin d'exposition : impure-temoin.nix (longueurs des deux variables, jamais leurs valeurs).
# Prédictions, commitées avant tout lancement :
#   avant (rien de posé) :
#     C0 dérivations de GA1, de S1 (r3-avant-1) et de MA3 inchangées ; dérivation de DA1 : netrcPhase nomme 127.0.0.2,
#        impureEnvVars nomme CDX_TEMOIN_U et CDX_TEMOIN_P, liste de miroirs 127.0.0.2:18446, 0 identifiant ; dérivation de
#        DB1 : builder builtin:fetchurl, outputHashMode flat, sans unpack, 0 identifiant ; restes5-root.sh controler :
#        code 0 ; disposition des miroirs : 18450 sert /sha256/<hex> (200), 18446 répond 401 sans identifiant.
#     B1 builtin:fetchurl, --option hashed-mirrors http://127.0.0.2:18450/ passé par le client, URL principale fermée :
#        avertissement « ignoring the client-specified setting 'hashed-mirrors' » (daemon.cc l. 296-308) ; 0 requête sur
#        18450 ; échec, après les essais relancés de l'URL principale (avertissements « retrying », download-attempts 5).
#     B2 fetchurl de nixpkgs, NIX_HASHED_MIRRORS=http://127.0.0.2:18450 dans l'environnement du client, liste de miroirs
#        vide, URL fermée : 0 requête sur 18450 ; échec (les variables impures viennent de l'environnement du démon).
#     B3 builtins.fetchurl, à l'évaluation, côté client, --option hashed-mirrors http://127.0.0.2:18450/, URL fermée, sans
#        --impure : 0 requête sur 18450 ; échec. Incertain : fetchTree.cc ne lit pas le réglage (L4), mais libfetchers n'est
#        pas lu, et la documentation du réglage nomme builtins.fetchurl.
#     B4 DA1 sans variable dans le démon : échec ; le miroir 127.0.0.2:18446 reçoit 1 HEAD, basique faux (netrc écrit avec
#        des valeurs vides, comme A1), 401 ; ligne « error checking the existence » ; 0 identifiant dans la dérivation.
#     B5 DB1 sans réglage du démon : 0 requête sur 18446 et 18449 ; 18448 reçoit 1 GET sans en-tête, 401, non relancé
#        (filetransfer.cc l. 667-669) ; échec.
#     B6 témoin d'exposition : longueurs 0 et 0.
#   pendant (après poser) :
#     Q0 témoin d'exposition : longueurs 12 et 12 (l'EnvironmentFile est chargé).
#     DA1 netrc-env nommant 127.0.0.2, miroir 127.0.0.2:18446, URL principale fermée : réussite ; le miroir reçoit 1 HEAD et
#        1 GET, basique juste, 200 ; 0 identifiant dans la dérivation (MA2 à MA5 en avaient).
#     DA2 netrc-env nommant 127.0.0.1 (défaut), même miroir : échec ; le miroir reçoit 1 HEAD sans en-tête, 401 ; ligne
#        « error checking the existence » (comme MA4) ; 0 identifiant dans la dérivation.
#     DB1 builtin:fetchurl, URL principale 18448 : les miroirs du démon sont essayés d'abord, par GET, sans HEAD.
#        127.0.0.2:18446 reçoit 1 GET sans en-tête (le netrc ne nomme que 127.0.0.1), 401 ; 127.0.0.1:18449 reçoit 1 GET
#        basique juste, 200 ; réussite ; 0 requête sur 18448 ; 0 identifiant dans la dérivation. Le journal de construction
#        ne nomme ni 127.0.0.2 ni 18446 : l'erreur du premier miroir part en debug (fetchurl.cc l. 85 ; incertain).
#     DB2 comme DB1, fichier retiré du dossier de 18449 : 18446 1 GET sans en-tête, 401 ; 18449 1 GET basique juste, 404 ;
#        18448 1 GET basique juste, 200 ; réussite par l'URL principale ; journal muet sur les miroirs (incertain).
#     DB3 comme DB2, URL principale fermée : 18446 401 ; 18449 404 ; puis l'URL principale, relancée avec avertissements
#        « retrying » ; échec. Le message d'erreur ne nomme que l'URL principale (incertain).
#   apres (après retirer) :
#     R0 fichiers du témoin absents, DropInPaths et EnvironmentFiles vides ; témoin d'exposition 0 et 0.
#     R1 DA1 : échec comme B4.   R2 DB1 : comme B5 (0 requête sur les miroirs, 401 sur 18448).
set -uo pipefail
source "$(dirname "$0")/commun.sh"
phase=${1:-}
case "$phase" in avant | pendant | apres) ;; *) echo "usage : bash $0 avant|pendant|apres" >&2; exit 2 ;; esac
T=$W/restes5; P=$T/prep; O=$T/sorties-$phase
E=$D/generic-auth.nix; I3=$D/impure-temoin.nix
ROUE=six-1.17.0-py2.py3-none-any.whl
ENVF=/etc/nix/cdx-temoin-r5.env; DROP=/etc/systemd/system/nix-daemon.service.d/cdx-temoin-r5.conf
FICHIERS=(/etc/nix/netrc "$ENVF" "$DROP" /etc/nix/cdx-temoin.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf)
fenetre() { # 0 si un des réglages d'un témoin est en place
  local f; for f in "${FICHIERS[@]}"; do [ -e "$f" ] && return 0; done
  [ -n "$(systemctl show nix-daemon -p EnvironmentFiles --value)" ]
}
case "$phase" in
  avant)
    if fenetre; then echo "un réglage de témoin est déjà en place : lancer d'abord sudo bash restes5-root.sh retirer" >&2; exit 1; fi
    chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$P" "$O"; chmod 700 "$P"
    assembler generic generic_e2e_basic_auth "$T/basic" > /dev/null
    yq -o=json . "$T/basic/artifacts.lock.yaml" | sed 's|127\.0\.0\.1:8443/|127.0.0.1:18443/|' > "$T/basic.json" ;;
  pendant)
    [ -e "$T/basic.json" ] || { echo "lancer d'abord la phase avant" >&2; exit 1; }
    [ -e "$DROP" ] && [ -e /etc/nix/netrc ] || { echo "réglages du témoin absents : lancer d'abord sudo bash restes5-root.sh poser" >&2; exit 1; }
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
UH=http://127.0.0.1:18448$CH; UF=http://127.0.0.1:18447/absent/$ROUE
JM=$T/miroir.json
MIROIRS_DEMON="http://127.0.0.2:18446/ http://127.0.0.1:18449/"

principal() {
h "phase $phase : état du démon et des réglages"
echo "  $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
for f in "${FICHIERS[@]}"; do
  if [ -e "$f" ]; then echo "  $f : $(stat -c '%U:%G %a' "$f")"; else echo "  $f : absent"; fi
done
echo "  URL : principale des essais DB $UH ; fermée $UF ; miroirs du démon prévus par la pose : $MIROIRS_DEMON"
case "$UB" in https://127.0.0.1:18443/*) ;; *) echo "  URL inattendue : arrêt"; exit 1 ;; esac
for p in 18446 18447 18448 18449 18450; do [ "$(ss -ltn | grep -cE ":$p ")" = 0 ] || { echo "  port $p déjà pris : arrêt"; exit 1; }; done

if [ "$phase" = avant ]; then
  h "préparation : fichiers du démon (0600, dossier 0700), verrou à URL fermée"
  [ "$(printf '%s' "$U$PW" | tr -d 'A-Za-z0-9._-' | wc -c)" = 0 ] || { echo "  caractères hors [A-Za-z0-9._-] : arrêt"; exit 1; }
  (umask 077
   printf 'CDX_TEMOIN_U=%s\nCDX_TEMOIN_P=%s\nNIX_CONFIG=hashed-mirrors = %s\n' "$U" "$PW" "$MIROIRS_DEMON" > "$P/cdx-temoin-r5.env"
   printf 'machine 127.0.0.1 login %s password %s\n' "$U" "$PW" > "$P/netrc")
  echo "  $(stat -c '%n %U %a' "$P" "$P/cdx-temoin-r5.env" "$P/netrc" | sed "s|$T/||" | tr '\n' ' ')"
  jq --arg u "$UF" '.artifacts[0].download_url = $u' "$JB" > "$JM"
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
python3 -I "$D/serveur-miroir.py" 18450 "$T/miroir-a" "$O/miroir.jsonl" hote=127.0.0.2 > "$O/miroir-18450.out" 2>&1 & P4=$!
trap 'kill $P1 $P2 $P3 $P4 2> /dev/null' EXIT
timeout 20 bash -c 'until [ "$(ss -ltn | grep -cE "127\.0\.0\.1:18448 |127\.0\.0\.2:18446 |127\.0\.0\.1:18449 |127\.0\.0\.2:18450 ")" = 4 ]; do sleep 0.2; done'
echo "  serveurs : $(head -1 "$O/serveur-18448.out") | $(head -1 "$O/miroir-18446.out") | $(head -1 "$O/miroir-18449.out") | $(head -1 "$O/miroir-18450.out")"
echo "  à l'écoute : $(ss -ltn | grep -oE '127\.0\.0\.[0-9]+:184(46|47|48|49|50) ' | sort | tr '\n' ' ')"
requetes() { # journal ligne-de-départ
  tail -n +$(($2 + 1)) "$1" | jq -s -r 'if length == 0 then "aucune" else group_by([.port, .methode, .auth, .statut]) | map("\(.[0].port) \(.[0].methode) auth \(.[0].auth) statut \(.[0].statut) ×\(length)") | join(" ; ") end'
}
nouvelle() { echo "sortie attendue $(basename "$1") ; absente du store avant l'essai : $([ -e "$1" ] && echo NON || echo oui)"; }
journal_lu() { # nom
  echo "    journal : lignes « retrying » $(grep -c 'retrying' "$O/$1.log") ; « ignoring the client-specified setting » $(grep -c 'ignoring the client-specified setting' "$O/$1.log") ; « error checking the existence » $(grep -c 'error checking the existence' "$O/$1.log") ; nommant 127.0.0.2 $(grep -c '127\.0\.0\.2' "$O/$1.log") ; nommant 18449 $(grep -c ':18449' "$O/$1.log") ; nommant 18447 $(grep -c ':18447' "$O/$1.log")"
  grep -iE 'warning|error|ignoring|cannot download|curl: \(' "$O/$1.log" | head -6 | cut -c1-220 | sed 's/^/    /'
}
da() { # nom netrcHote(vide = défaut) [variables d'environnement du client…] : fetchurl de nixpkgs, mode netrc-env, miroir 127.0.0.2:18446
  local n=$1 nh=""; [ -n "$2" ] && nh="netrcHote = \"$2\";"; shift 2
  local x="(builtins.head (import $E { verrou = \"$JM\"; mode = \"netrc-env\"; prefixe = \"$n-$TAG\"; miroirs = [ \"http://127.0.0.2:18446\" ]; $nh }).fichiers)"
  local d o; d=$(nix eval --impure --raw --expr "$x.drvPath" 2> /dev/null); o=$(nix eval --impure --raw --expr "$x.outPath" 2> /dev/null)
  echo "  $(nouvelle "$o")"; echo "$d" > "$O/$n.drv"
  local a; a=$(wc -l < "$O/miroir.jsonl")
  local R; R=$(env "$@" nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/$n.log"); local r=$?
  echo "  code $r ; sortie ${R:-aucune}"; [ -n "$R" ] && echo "    sha256 de la sortie $(sha256sum < "$R" | cut -c1-64)"
  journal_lu "$n"
  echo "    requêtes reçues par les miroirs : $(requetes "$O/miroir.jsonl" "$a")"
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d") ; hôte du netrcPhase : $(nix derivation show "$d" 2> /dev/null | jq -r '.. | objects | .netrcPhase? // empty' | grep -o 'machine [0-9.]*' | head -1) ; impureEnvVars avec CDX_TEMOIN : $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .impureEnvVars? // empty | .[] | select(startswith("CDX_TEMOIN"))] | unique | join(",")')"
  for m in $(nix derivation show "$d" 2> /dev/null | jq -r '.. | strings | select(test("^/nix/store/[^/]*-mirrors-list$"))' | sort -u); do
    echo "    liste des miroirs de la dérivation : $(grep -o '_mirror_hashedMirrors=.*' "$m")"
  done
}
db() { # nom URL [options du client…] : builtin:fetchurl par <nix/fetchurl.nix>
  local n=$1 u=$2; shift 2
  local x="import <nix/fetchurl.nix> { url = \"$u\"; sha256 = \"$HEX\"; name = \"$n-$TAG-$ROUE\"; }"
  local d o; d=$(nix eval --impure --raw --expr "($x).drvPath" 2> /dev/null); o=$(nix eval --impure --raw --expr "($x).outPath" 2> /dev/null)
  echo "  URL principale $u ; $(nouvelle "$o")"; echo "$d" > "$O/$n.drv"
  local a b; a=$(wc -l < "$O/serveur.jsonl"); b=$(wc -l < "$O/miroir.jsonl")
  local R; R=$(nix build -L --impure --no-link --print-out-paths "$@" --expr "$x" 2> "$O/$n.log"); local r=$?
  echo "  code $r ; sortie ${R:-aucune}"; [ -n "$R" ] && echo "    sha256 de la sortie $(sha256sum < "$R" | cut -c1-64)"
  journal_lu "$n"
  echo "    requêtes reçues : URL principale (18448) $(requetes "$O/serveur.jsonl" "$a") ; miroirs $(requetes "$O/miroir.jsonl" "$b")"
  echo "    dérivation $(basename "$d") : identifiants $(compte "$d") ; $(nix derivation show "$d" 2> /dev/null | jq -r '.derivations[] | "builder \(.builder) ; outputHashMode \(.env.outputHashMode // "absent") ; unpack « \(.env.unpack // "absent") » ; executable « \(.env.executable // "absent") »"')"
}
temoin() { # nom
  nix build -L --impure --no-link --expr "import $I3 { phase = \"$TAG\"; }" > "$O/$1.log" 2>&1
  echo "  $1 (témoin d'exposition) : code $? ; $(grep -o 'longueurs reçues : .*' "$O/$1.log" | head -1)"
}

case "$phase" in
  avant)
    h "C0 : contrôles des dérivations, de la préparation et de la disposition des miroirs"
    ctl() { # nom expression-d'appel dérivation-attendue
      local d; d=$(nix eval --impure --raw --expr "(builtins.head (import $E { $2 }).fichiers).drvPath" 2> /dev/null)
      if [ -n "$d" ] && [ "$(basename "$d")" = "$(basename "$3")" ]; then echo "  $1 : inchangée ($(basename "$d"))"; else echo "  $1 : CHANGÉE ($d ; attendue $3)"; fi
    }
    ctl GA1 "verrou = \"$W/generic-auth/generic_e2e_basic_auth.json\"; mode = \"curl\"; prefixe = \"ga1\";" "$(cat "$W/generic-auth/sorties/ga1.drv")"
    S1=$(grep -o '[a-z0-9]\{32\}-r3-avant-1-six-1.17.0-py2.py3-none-any.whl.drv' "$F/resultats/cdx-temoin-restes3-avant-1.log" | head -1)
    ctl S1 "verrou = \"$W/restes3/basic.json\"; mode = \"netrc-env\"; prefixe = \"r3-avant-1\"; ca = \"$W/restes3/cert.pem\";" "${S1:-absente du journal}"
    ctl MA3 "verrou = \"$W/restes4/miroir.json\"; mode = \"netrc\"; prefixe = \"ma3-r4-1\"; miroirs = [ \"http://127.0.0.2:18446\" ]; netrcHote = \"127.0.0.2\";" "$(cat "$W/restes4/sorties/ma3.drv")"
    c0=$(bash "$D/restes5-root.sh" controler 2>&1); rc0=$?
    echo "  restes5-root.sh controler : code $rc0"; printf '%s\n' "$c0" | head -3 | sed 's/^/    /'
    echo "  dossier de surcharge de nix-daemon : $([ -d /etc/systemd/system/nix-daemon.service.d ] && echo présent || echo absent)"
    a=$(wc -l < "$O/miroir.jsonl")
    echo "  disposition : GET 127.0.0.2:18450/sha256/<hex> $(curl -s -o "$T/c0.whl" -w '%{http_code}' "http://127.0.0.2:18450/sha256/$HEX") (sha256 $(sha256sum < "$T/c0.whl" | cut -c1-64)) ; GET 127.0.0.2:18446 sans identifiant $(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.2:18446/sha256/$HEX") ; GET 127.0.0.1:18449 sans identifiant $(curl -s -o /dev/null -w '%{http_code}' "http://127.0.0.1:18449/sha256/$HEX")"
    echo "  requêtes reçues : $(requetes "$O/miroir.jsonl" "$a")"
    h "B1 : builtin:fetchurl, hashed-mirrors passé par le client, URL principale fermée"; db b1 "$UF" --option hashed-mirrors http://127.0.0.2:18450/
    h "B2 : fetchurl de nixpkgs, NIX_HASHED_MIRRORS dans l'environnement du client, liste de miroirs vide, URL fermée"
    x2="(builtins.head (import $E { verrou = \"$JM\"; mode = \"aucune\"; prefixe = \"b2-$TAG\"; miroirs = [ ]; }).fichiers)"
    o2=$(nix eval --impure --raw --expr "$x2.outPath" 2> /dev/null); d2=$(nix eval --impure --raw --expr "$x2.drvPath" 2> /dev/null)
    echo "  $(nouvelle "$o2")"
    a=$(wc -l < "$O/miroir.jsonl")
    R2=$(NIX_HASHED_MIRRORS=http://127.0.0.2:18450 nix build -L --impure --no-link --print-out-paths --expr "$x2" 2> "$O/b2.log"); echo "  code $? ; sortie ${R2:-aucune}"
    journal_lu b2
    echo "    requêtes reçues par les miroirs : $(requetes "$O/miroir.jsonl" "$a")"
    for m in $(nix derivation show "$d2" 2> /dev/null | jq -r '.. | strings | select(test("^/nix/store/[^/]*-mirrors-list$"))' | sort -u); do
      echo "    liste des miroirs de la dérivation : « $(grep -o '_mirror_hashedMirrors=.*' "$m") »"
    done
    h "B3 : builtins.fetchurl à l'évaluation, côté client, hashed-mirrors passé par le client, URL fermée, sans --impure"
    o3=$(nix-store --print-fixed-path sha256 "$HEX" "b3-$TAG-$ROUE"); echo "  $(nouvelle "$o3")"
    a=$(wc -l < "$O/miroir.jsonl")
    R3=$(nix eval --raw --option hashed-mirrors http://127.0.0.2:18450/ --expr "builtins.fetchurl { url = \"$UF\"; sha256 = \"$HEX\"; name = \"b3-$TAG-$ROUE\"; }" 2> "$O/b3.log"); echo "  code $? ; sortie ${R3:-aucune}"
    journal_lu b3
    echo "    requêtes reçues par les miroirs : $(requetes "$O/miroir.jsonl" "$a")"
    h "B4 : DA1 sans variable dans le démon"; da b4 127.0.0.2
    h "B5 : DB1 sans réglage du démon"; db b5 "$UH"
    h "B6 : témoin d'exposition"; temoin b6 ;;
  pendant)
    h "Q0 : témoin d'exposition"; temoin q0
    h "DA1 : netrc-env nommant 127.0.0.2, miroir 127.0.0.2:18446, URL principale fermée"; da da1 127.0.0.2
    h "DA2 : netrc-env nommant 127.0.0.1 (défaut), même miroir"; da da2 ""
    h "DB1 : builtin:fetchurl, miroirs et netrc du démon, URL principale 18448"; db db1 "$UH"
    rm -f "$T/miroir-b/sha256/$HEX"
    h "DB2 : comme DB1, fichier retiré du dossier de 18449 ($(ls "$T/miroir-b/sha256" | wc -l) fichier)"; db db2 "$UH"
    h "DB3 : comme DB2, URL principale fermée"; db db3 "$UF" ;;
  apres)
    h "R0 : témoin d'exposition"; temoin r0
    h "R1 : DA1"; da r1 127.0.0.2
    h "R2 : DB1"; db r2 "$UH" ;;
esac
kill $P1 $P2 $P3 $P4 2> /dev/null; wait $P1 $P2 $P3 $P4 2> /dev/null
h "fin de la phase $phase : ports 18446 à 18450 encore à l'écoute : $(ss -ltn | grep -cE ':184(46|47|48|49|50) ')"
}

n=1; while [ -e "$F/resultats/cdx-temoin-restes5-$phase-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoin-restes5-$phase-$n.log
# (les noms dans le store portent la passe, la phase et son numéro : une phase relancée ne retrouve pas les sorties d'une autre)
TAG=r5-$phase-$n
RETRAIT="sudo bash $D/restes5-root.sh retirer"
if [ "$phase" = pendant ]; then
  echo "FENÊTRE OUVERTE : quoi qu'il arrive pendant cette mesure, lancer ensuite  $RETRAIT"
  trap 'echo; echo "Mesure interrompue : lancer maintenant  $RETRAIT"; exit 130' INT TERM
fi
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -4 "$L"
case "$phase" in
  avant) echo "ÉTAPE SUIVANTE : sudo bash $D/restes5-root.sh poser" ;;
  pendant) echo "ÉTAPE SUIVANTE, À FAIRE MAINTENANT : $RETRAIT" ;;
  apres)
    echo "État après le retrait :"
    ferme=1
    for f in "${FICHIERS[@]}"; do
      if [ -e "$f" ]; then echo "  $f : PRÉSENT"; ferme=0; else echo "  $f : absent"; fi
    done
    ef=$(systemctl show nix-daemon -p EnvironmentFiles --value); dp=$(systemctl show nix-daemon -p DropInPaths --value)
    echo "  EnvironmentFiles « $ef » ; DropInPaths « $dp » ; dossier de surcharge $([ -d /etc/systemd/system/nix-daemon.service.d ] && echo PRÉSENT || echo absent)"
    [ -z "$ef" ] && [ -z "$dp" ] || ferme=0
    lg=$(grep -o 'longueurs reçues : .*' "$O/r0.log" 2> /dev/null | head -1)
    echo "  témoin d'exposition : ${lg:-aucune ligne}"
    [ "$lg" = "longueurs reçues : CDX_TEMOIN_U 0 ; CDX_TEMOIN_P 0" ] || ferme=0
    if [ "$ferme" = 1 ]; then echo "FENÊTRE FERMÉE"; else echo "FENÊTRE NON FERMÉE : relancer  $RETRAIT  puis cette phase" >&2; exit 1; fi ;;
esac
