#!/usr/bin/env bash
# Brique 22, étape C, première partie : sources de valkey sur l'hôte. SEULE partie de C qui joint le réseau.
# Plan, prédictions et arrêts : resultats/c-predictions.md. Accord du propriétaire requis avant tout lancement sans ESSAI=1.
# Hôte joint, en anonyme et en https : github.com seulement (liste des tags, puis clone d'un seul tag de valkey-io/valkey). Redirections
# refusées. Rien d'installé, ni cluster, ni VM, ni Zot, ni signature. Aucun code de valkey n'est exécuté ici.
# Écrit seulement sous ~/.cache/supply-chain-poc/22/valkey (sources de tiers : jamais dans git ni dans le journal).
# Usage (racine du dépôt) : ACCORD="<réponse et heure>" bash poc/bricks/22-deuxieme-application/valkey-tirer.sh
#   essai à sec : ESSAI=1 (dépôt fabriqué, aucune interface réseau) ; passage suivant : PASSAGE=N
set -uo pipefail
export LC_ALL=C
umask 077
if [ "${ESSAI:-0}" = 1 ] && [ -z "${SANS_RESEAU:-}" ]; then SANS_RESEAU=1 exec unshare -rn bash "$0"; fi
here=$PWD/poc/bricks/22-deuxieme-application
ORIGINE=https://github.com/valkey-io/valkey.git
W=$HOME/.cache/supply-chain-poc/22/valkey
LOG=$here/resultats/c-valkey-tirer${PASSAGE:+-passage$PASSAGE}.log
if [ "${ESSAI:-0}" = 1 ]; then W=$W-essai; LOG=$W.log; ORIGINE=file://$W/origine
else [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : la réponse du propriétaire et son heure" >&2; exit 2; }; fi
[ ! -e "$W" ] || { echo "dossier déjà présent : $W" >&2; exit 2; }
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
exec > >(sed -u -E -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
arret() { echo "ARRÊT $1"; echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO, arrêté"; exit 1; }
mkdir -p "$W/maison"
# Environnement vidé : ni jeton, ni configuration git de l'hôte
g() { env -i PATH=/usr/bin:/bin HOME="$W/maison" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 \
  timeout 900 git -c http.followRedirects=false -c advice.detachedHead=false "$@"; }
if [ "${ESSAI:-0}" = 1 ]; then
  mkdir -p "$W/origine/src"; o=$W/origine
  printf '#!/bin/sh\necho essai\n' > "$o/src/mkreleasehdr.sh"; printf '#define VALKEY_VERSION "9.2.10"\n' > "$o/src/version.h"; : > "$o/src/commands.def"; : > "$o/COPYING"
  g -C "$o" init -q; g -C "$o" add -A; g -C "$o" -c user.name=essai -c user.email=poc@supply-chain.invalid commit -qm essai
  for t in 9.2.9 9.2.10 9.3.0-rc1 v9.9.9 8.0.0; do g -C "$o" tag "$t"; done
fi
echo "# valkey-tirer.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), essai à sec : ${ESSAI:-0}"
echo "accord : ${ACCORD:-aucun (essai)}"
echo "## C-1 version : dernier tag stable N.N.N"
g ls-remote --tags "$ORIGINE" > "$W/tags" 2> "$W/tags.err" || { head -c 300 "$W/tags.err"; arret "lecture des tags"; }
TAG=$(sed -n 's#^[0-9a-f]\{40\}\trefs/tags/\([0-9]*\.[0-9]*\.[0-9]*\)$#\1#p' "$W/tags" | sort -V | tail -1)
[ -n "$TAG" ] || arret "aucun tag stable"
OBJET=$(awk -v r="refs/tags/$TAG" '$2 == r {print $1}' "$W/tags"); PELE=$(awk -v r="refs/tags/$TAG^{}" '$2 == r {print $1}' "$W/tags")
echo "  $(wc -l < "$W/tags") lignes ; retenu : $TAG, objet $OBJET, commit pelé ${PELE:-aucun (tag léger)}"
echo "## C-2 sources"
g clone -q --bare --depth 1 --branch "$TAG" "$ORIGINE" "$W/amont.git" 2> "$W/clone.err" || { head -c 300 "$W/clone.err"; arret "clone"; }
COMMIT=$(g -C "$W/amont.git" rev-parse "$TAG^{commit}")
egal "commit du clone = commit annoncé par ls-remote" "$COMMIT" "${PELE:-$OBJET}"
g -C "$W/amont.git" fsck --no-dangling > "$W/fsck" 2>&1; egal "git fsck du clone" "$?" 0
if [ "$(g -C "$W/amont.git" cat-file -t "$OBJET")" = tag ]; then
  s=$(g -C "$W/amont.git" cat-file tag "$OBJET" | sed -n 's/^-----BEGIN \(PGP\|SSH\) SIGNATURE-----$/\1/p'); echo "  tag annoté ; signature : ${s:-aucune} (présence seulement, non vérifiée)"
else echo "  tag léger : aucune signature possible"; fi
echo "  signature du commit : $(g -C "$W/amont.git" cat-file commit "$COMMIT" | grep -c '^gpgsig ') (présence seulement, non vérifiée)"
mkdir "$W/src"; g -C "$W/amont.git" archive --format=tar "$COMMIT" > "$W/src.tar"; tar -C "$W/src" -xf "$W/src.tar"
echo "  arbre $(g -C "$W/amont.git" rev-parse "$COMMIT^{tree}") ; $(stat -c %s "$W/src.tar") octets, $(find "$W/src" -type f | wc -l) fichiers, archive sha256 $(sha256sum < "$W/src.tar" | cut -c1-64)"
echo "## C-3 relevé, sans rien exécuter"
[ ! -e "$W/src/.gitmodules" ] || arret "sous-modules git : sources cachées, non prévues"
egal "version écrite dans src/version.h" "$(sed -n 's/^#define VALKEY_VERSION "\(.*\)"$/\1/p' "$W/src/src/version.h")" "$TAG"
echo "  commands.def livré : $([ -e "$W/src/src/commands.def" ] && echo oui || echo non) ; licence : $(ls "$W/src" | grep -iE '^(copying|license)' | paste -sd' ' -)"
echo "  bibliothèques embarquées : $(find "$W/src/deps" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' 2> /dev/null | sort | paste -sd' ' -)"
echo "  fichiers binaires : $(find "$W/src" -type f -exec file --mime-encoding {} + | grep -c ': *binary$')"
echo "  appels au réseau dans les Makefile et scripts de construction :"; grep -rnE 'git clone|curl |wget ' --include='Makefile*' --include='*.mk' "$W/src" | sed "s#$W/src/#    #" | cut -c1-160
echo "  src/mkreleasehdr.sh : $(wc -l < "$W/src/src/mkreleasehdr.sh") lignes ; sources de variation : $(grep -oE 'uname -n|hostname|date|git [a-z-]+|SOURCE_DATE_EPOCH' "$W/src/src/mkreleasehdr.sh" | sort -u | paste -sd', ' -)"
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
