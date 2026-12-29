#!/usr/bin/env bash
# Brique 21, étape B, première partie : sources et fermeture de caddy sur l'hôte. SEULE partie de B qui joint le réseau.
# Prédictions et arrêts : resultats/caddy-tirer-predictions.md. Accord du propriétaire requis avant tout lancement sans ESSAI=1.
# Hôtes joints, en anonyme et en https : github.com (tags et clone de caddyserver/caddy), proxy.golang.org et sum.golang.org
# (modules Go, par Hermeto 0.64.0 et Go 1.26.11 déjà sur l'hôte), et storage.googleapis.com si proxy.golang.org y renvoie Go (une
# connexion mesurée en F1 de la 03). Rien d'installé, ni cluster, ni VM, ni Zot, ni signature.
# Écrit seulement sous ~/.cache/supply-chain-poc/21/caddy (sources et modules de tiers : jamais dans git ni dans le journal).
# Usage (racine du dépôt) : ACCORD="<réponse et heure>" bash poc/bricks/21-applications/caddy-tirer.sh
#   essai à sec : ESSAI=1 (dépôt fabriqué depuis sample-app, modules du cache de la 03, aucune interface réseau)
#   passage suivant : PASSAGE=N, après avoir écarté le dossier du passage précédent
set -uo pipefail
export LC_ALL=C
umask 077
if [ "${ESSAI:-0}" = 1 ] && [ -z "${SANS_RESEAU:-}" ]; then SANS_RESEAU=1 exec unshare -rn bash "$0"; fi
here=$PWD/poc/bricks/21-applications
C=$HOME/.cache/supply-chain-poc
O=$C/outils
GODIR=$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64/bin
HERMETO=$O/hermeto/bin/hermeto
ORIGINE=https://github.com/caddyserver/caddy.git
PROXY=https://proxy.golang.org
W=$C/21/caddy
LOG=$here/resultats/caddy-tirer${PASSAGE:+-passage$PASSAGE}.log
GOMAX=1.26.11
if [ "${ESSAI:-0}" = 1 ]; then
  W=$C/21/caddy-essai; LOG=$W.log; ORIGINE=file://$W/origine; PROXY=file://$C/w/b03/canon/deps/deps/gomod/pkg/mod/cache/download
else
  [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : la réponse du propriétaire et son heure" >&2; exit 2; }
fi
[ ! -e "$W" ] || { echo "dossier déjà présent : $W" >&2; exit 2; }
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ -x "$GODIR/go" ] && [ -x "$HERMETO" ] || { echo "Go 1.26.11 ou Hermeto absent" >&2; exit 2; }
exec > >(sed -u -E -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
arret() { echo "ARRÊT $1"; echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO, arrêté"; exit 1; }
mkdir -p "$W/maison"
# Environnement vidé : ni jeton, ni configuration git de l'hôte, ni GOROOT de mise
propre() { env -i PATH="$GODIR:/usr/bin:/bin" HOME="$W/maison" LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0 "$@"; }
g() { propre git -c http.followRedirects=false -c advice.detachedHead=false "$@"; }
if [ "${ESSAI:-0}" = 1 ]; then
  mkdir "$W/origine"; tar -C "$C/w/b03/canon/source" --exclude=.git -cf - . | tar -C "$W/origine" -xf -
  g -C "$W/origine" init -q; g -C "$W/origine" add -A
  g -C "$W/origine" -c user.name=essai -c user.email=poc@supply-chain.invalid commit -qm essai
  for t in v2.0.9 v2.0.10 v2.1.0-beta.1; do g -C "$W/origine" tag "$t"; done
fi
echo "# caddy-tirer.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), essai à sec : ${ESSAI:-0}"
echo "accord : ${ACCORD:-aucun (essai)}"
echo "$(propre go version) ; $("$HERMETO" --version | head -1) ; $(git --version)"

echo "## B-1 version : dernier tag stable v2.x.y"
g ls-remote --tags "$ORIGINE" > "$W/tags" 2> "$W/tags.err" || { head -c 300 "$W/tags.err"; arret "lecture des tags"; }
TAG=$(sed -n 's#^[0-9a-f]\{40\}\trefs/tags/\(v2\.[0-9]*\.[0-9]*\)$#\1#p' "$W/tags" | sort -V | tail -1)
[ -n "$TAG" ] || arret "aucun tag stable"
OBJET=$(awk -v r="refs/tags/$TAG" '$2 == r {print $1}' "$W/tags"); PELE=$(awk -v r="refs/tags/$TAG^{}" '$2 == r {print $1}' "$W/tags")
echo "  $(wc -l < "$W/tags") lignes ; retenu : $TAG, objet $OBJET, commit pelé ${PELE:-aucun (tag léger)}"

echo "## B-2 sources"
propre timeout 900 git -c http.followRedirects=false clone -q --bare --depth 1 --branch "$TAG" "$ORIGINE" "$W/amont.git" 2> "$W/clone.err" || { head -c 300 "$W/clone.err"; arret "clone"; }
COMMIT=$(g -C "$W/amont.git" rev-parse "$TAG^{commit}")
egal "commit du clone = commit annoncé par ls-remote" "$COMMIT" "${PELE:-$OBJET}"
g -C "$W/amont.git" fsck --no-dangling > "$W/fsck" 2>&1; egal "git fsck du clone" "$?" 0
if [ "$(g -C "$W/amont.git" cat-file -t "$OBJET")" = tag ]; then
  s=$(g -C "$W/amont.git" cat-file tag "$OBJET" | sed -n 's/^-----BEGIN \(PGP\|SSH\) SIGNATURE-----$/\1/p')
  echo "  tag annoté ; signature : ${s:-aucune} (présence seulement, non vérifiée)"
else echo "  tag léger : aucune signature possible"; fi
echo "  signature du commit : $(g -C "$W/amont.git" cat-file commit "$COMMIT" | grep -c '^gpgsig ') (présence seulement, non vérifiée)"
mkdir "$W/src"; g -C "$W/amont.git" archive --format=tar "$COMMIT" > "$W/src.tar"; tar -C "$W/src" -xf "$W/src.tar"
echo "  arbre $(g -C "$W/amont.git" rev-parse "$COMMIT^{tree}") ; archive $(stat -c %s "$W/src.tar") octets, $(find "$W/src" -type f | wc -l) fichiers"

echo "## B-3 relevé des sources, avant tout téléchargement de module"
GOV=$(sed -n 's/^go \([0-9.]*\)$/\1/p' "$W/src/go.mod"); TCH=$(sed -n 's/^toolchain go\([0-9.]*\)$/\1/p' "$W/src/go.mod")
echo "  module $(sed -n 's/^module //p' "$W/src/go.mod") ; go ${GOV:-absent} ; toolchain ${TCH:-absente} ; replace : $(grep -c '^replace\|^	.* => ' "$W/src/go.mod") ; go.work : $([ -e "$W/src/go.work" ] && echo oui || echo non) ; vendor : $([ -d "$W/src/vendor" ] && echo oui || echo non)"
echo "  go.sum : $(wc -l < "$W/src/go.sum" 2> /dev/null || echo absent) lignes ; package.json : $(find "$W/src" -name package.json | wc -l) ; Dockerfile : $(find "$W/src" -iname '*dockerfile*' | wc -l) ; sous-modules : $([ -e "$W/src/.gitmodules" ] && echo oui || echo non)"
echo "  paquets main, hors tests :"; grep -rlE '^package main$' --include='*.go' --exclude='*_test.go' "$W/src" | xargs -r -n1 dirname | sort -u | sed "s#$W/src#    .#"
echo "  import \"C\" : $(grep -rlE '^\s*(import )?"C"$' --include='*.go' "$W/src" | wc -l) fichier(s)"
for v in "$GOV" "$TCH"; do
  [ -z "$v" ] || [ "$(printf '%s\n%s\n' "$v" "$GOMAX" | sort -V | tail -1)" = "$GOMAX" ] || arret "go.mod demande Go $v, l'image de build a $GOMAX : à décider par le propriétaire, aucun changement de tag"
done
[ -n "$GOV" ] || arret "directive go absente"
[ ! -e "$W/src/.gitmodules" ] || arret "sous-modules git : sources cachées, non prévues"

echo "## B-4 fermeture par Hermeto, mêmes réglages que la tâche prefetch-gomod"
g clone -q "file://$W/amont.git" "$W/depot" 2> "$W/clone2.err" || arret "clone local"
g -C "$W/depot" checkout -q --detach "$COMMIT"
t=$(date +%s)
propre HERMETO_GOMOD__PROXY_URL="$PROXY" timeout 1800 "$HERMETO" fetch-deps --source "$W/depot" --output "$W/fermeture" '{"type": "gomod"}' > "$W/hermeto.log" 2>&1
c=$?; egal "code d'Hermeto" "$c" 0
[ "$c" = 0 ] || { tail -5 "$W/hermeto.log" | cut -c1-300; arret "Hermeto a refusé"; }
kio=$(du -sk "$W/fermeture/deps" | cut -f1)
echo "  $(($(date +%s) - t)) s ; $(find "$W/fermeture/deps" -type f | wc -l) fichiers, $kio Kio ; modules (.zip) : $(find "$W/fermeture/deps" -name '*.zip' | wc -l)"
egal "chaîne d'outils téléchargée (golang.org/toolchain dans la fermeture)" "$(find "$W/fermeture" "$W/maison" -path '*golang.org/toolchain*' | head -1 | grep -c .)" 0
egal "chaîne d'outils installée par Hermeto dans son cache" "$(find "$W/maison" -path '*bin/go' | grep -c .)" 0
egal "go.mod et go.sum inchangés dans le clone" "$(g -C "$W/depot" status --porcelain | wc -l)" 0
egal "fermeture sous 1 Gio (volume actuel de la plateforme)" "$([ "$kio" -lt 1048576 ] && echo oui || echo non)" oui
(cd "$W/fermeture/deps" && find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$W/fermeture.sha256"
echo "  empreinte de la liste des fichiers : $(sha256sum < "$W/fermeture.sha256" | cut -c1-64)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
