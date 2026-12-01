#!/usr/bin/env bash
# Restes, cinquième passe (01/12/2026) : lectures du cadrage, sans privilège et sans rien poser. Un miroir par empreinte qui
# exige des identifiants, servi par les voies du démon (netrcImpureEnvVars ; builtin:fetchurl avec le netrc-file et les
# hashed-mirrors du démon). Journal resultats/cdx-temoins-restes5-lecture-<n>.log.
# Seul accès réseau : sept fichiers source de Nix 2.34.9, lus sur raw.githubusercontent.com (NixOS/nix, étiquette 2.34.9) et
# gardés dans ~/.cache/supply-chain-argo-l3/nix-src-2.34.9 (texte, jamais exécuté).
#   L1 : démon du poste et fichiers de /etc/nix ; aucun fichier des témoins sudo en place.
#   L2 : NIX_CONFIG appliqué au chargement de la configuration, donc par le démon à son démarrage.
#   L3 : réglages qu'un client hors confiance peut passer au démon.
#   L4 : hashed-mirrors : définition, seul lecteur dans les sources lues (builtin:fetchurl), ordre, erreurs en debug.
#   L5 : relances de filetransfer : 401 non relancé ; refus de connexion relancé, avec avertissement ; nombre d'essais.
#   L6 : fetchurl de nixpkgs : NIX_HASHED_MIRRORS dans impureEnvVars (voie du démon, hors de cette passe).
#   L7 : <nix/fetchurl.nix> : sortie plate sauf unpack ou executable (sinon les miroirs sont sautés).
#   L8 : forme de la ligne NIX_CONFIG : lue par systemd dans un EnvironmentFile (unité éphémère de l'utilisateur, sans
#        privilège), puis par Nix côté client.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
mkdir -p "$NS"
LIGNE='NIX_CONFIG=hashed-mirrors = http://127.0.0.2:18446/ http://127.0.0.1:18449/'
principal() {
h "L1 : démon du poste et /etc/nix"
echo "  $(nix --version) ; $(systemctl show nix-daemon -p KillMode -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
echo "  /etc/nix : $(ls /etc/nix | tr '\n' ' ')"
echo "  nix.custom.conf, lignes hors commentaires : $(grep -v -c -E '^\s*(#|$)' /etc/nix/nix.custom.conf)"
echo "  nix.conf, lignes hors commentaires : $(grep -v -E '^\s*(#|$)' /etc/nix/nix.conf | tr '\n' ';')"
for f in /etc/nix/netrc /etc/nix/cdx-temoin.env /etc/nix/cdx-temoin-r5.env /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf /etc/systemd/system/nix-daemon.service.d/cdx-temoin-r5.conf; do
  echo "  $f : $([ -e "$f" ] && echo PRÉSENT || echo absent)"
done
echo "  réglages vus par le client : $(nix config show 2> /dev/null | grep -E '^(trusted-users|allowed-users|netrc-file|hashed-mirrors|download-attempts) ' | tr '\n' ';')"

h "L2 à L5 : sources de Nix 2.34.9 (texte)"
B=https://raw.githubusercontent.com/NixOS/nix/2.34.9/src
for f in libstore/globals.cc libstore/daemon.cc libstore/include/nix/store/local-settings.hh libstore/builtins/fetchurl.cc \
  libstore/filetransfer.cc libstore/include/nix/store/filetransfer.hh libexpr/primops/fetchTree.cc; do
  o=$NS/$(echo "$f" | tr / _)
  curl -sS --fail -o "$o" "$B/$f"; echo "  $f : code $? ; sha256 $(sha256sum < "$o" | cut -c1-64) ; $(wc -l < "$o") lignes"
done
G=$NS/libstore_globals.cc; DM=$NS/libstore_daemon.cc; LS=$NS/libstore_include_nix_store_local-settings.hh
FU=$NS/libstore_builtins_fetchurl.cc; FT=$NS/libstore_filetransfer.cc; FH=$NS/libstore_include_nix_store_filetransfer.hh
FR=$NS/libexpr_primops_fetchTree.cc
h "L2 : NIX_CONFIG"
grep -n 'void loadConfFile\|NIX_CONFIG\|void initLibStore\|loadConfFile(globalConfig)' "$G" | sed 's/^/  /'
h "L3 : réglages d'un client hors confiance"
sed -n '296,308p' "$DM" | sed 's/^/  /'
h "L4 : hashed-mirrors"
grep -n -A3 '"hashed-mirrors"' "$LS" | sed 's/^/  /'
echo "  lecteurs de hashedMirrors : local-settings.hh $(grep -c 'hashedMirrors' "$LS") ; fetchurl.cc $(grep -c 'hashedMirrors' "$FU") ; fetchTree.cc (builtins.fetchurl) $(grep -c -i 'hashedMirrors\|hashed-mirrors' "$FR")"
sed -n '73,89p' "$FU" | sed 's/^/  /'
h "L5 : relances de filetransfer"
grep -n 'err = Transient;\|err = Forbidden;\|httpStatus == 401\|err == Transient && attempt\|retrying in %d ms' "$FT" | sed 's/^/  /'
grep -n -A1 'Setting<unsigned int> tries' "$FH" | sed 's/^/  /'
echo "  download-attempts vu par le client : $(nix config show download-attempts)"

h "L6 : fetchurl de nixpkgs, NIX_HASHED_MIRRORS"
S=$(nix flake prefetch --json "$NP" 2> /dev/null | jq -r .storePath)
sed -n '114,128p' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/  /'
sed -n '96,98p' "$S/pkgs/build-support/fetchurl/builder.sh" | sed 's/^/  /'

h "L7 : <nix/fetchurl.nix>"
nix-instantiate --eval -E 'builtins.readFile <nix/fetchurl.nix>' 2> /dev/null | sed 's/\\n/\n/g' | grep -n 'builder =\|outputHashMode\|unpack ?\|executable ?' | sed 's/^/  /'

h "L8 : la ligne NIX_CONFIG, lue par systemd puis par Nix"
t=$(mktemp -d "$W/r5-l8.XXXXXX"); printf '%s\n' "$LIGNE" > "$t/env"
v=$(systemd-run --user --quiet --wait --pipe --collect -p EnvironmentFile="$t/env" /usr/bin/env 2> "$t/err" | grep '^NIX_CONFIG='); r=$?
echo "  systemd-run --user : code $r ; valeur lue « ${v#NIX_CONFIG=} » ; identique à la ligne : $([ "$v" = "$LIGNE" ] && echo oui || echo NON)"
head -2 "$t/err" | sed 's/^/    /'
echo "  Nix, côté client, avec cette valeur : hashed-mirrors = « $(NIX_CONFIG="${LIGNE#NIX_CONFIG=}" nix config show hashed-mirrors 2>&1) »"
rm -rf "$t"
}
# (Ajouté après relecture du conseiller, après le journal cdx-temoin-restes5-avant-1 : « bash restes5-lecture.sh L9 » ne lance
#  que L9, la valeur de hashed-mirrors que le client retient quand il reçoit --option, base de la lecture de B3.)
if [ "${1:-}" = L9 ]; then
  principal() {
    h "L9 : hashed-mirrors vu par le client, avec et sans --option"
    echo "  sans option : « $(nix config show hashed-mirrors 2>&1) »"
    echo "  avec --option hashed-mirrors http://127.0.0.2:18450/ : « $(nix config show --option hashed-mirrors http://127.0.0.2:18450/ hashed-mirrors 2>&1) »"
  }
fi
n=1; while [ -e "$F/resultats/cdx-temoins-restes5-lecture-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes5-lecture-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; cat "$L"
