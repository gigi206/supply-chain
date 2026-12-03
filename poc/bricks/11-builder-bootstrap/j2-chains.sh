#!/usr/bin/env bash
# Brique 11, jalon J2 : reproduire le binaire officiel du contrôleur de Tekton Chains v0.29.9 (méthode du précédent Kyverno,
# kyverno-correctif-c-reproduction.log de la 08). Cible choisie par le propriétaire : « Chains v0.29.9 », 03/12/2026 (14:33:27Z).
#   officiel   LECTURE ANONYME du miroir Zot (aucune écriture), ou, avec SOURCE=layout (passage 2), du cache OCI local du miroir : manifeste amd64 de l'image en service
#              amont/tektoncd/chains/…/cmd/controller@sha256:2200972d…, digest contrôlé ; couche qui porte ko-app/controller ;
#              binaire extrait sous ~/.cache, sha256, `go version -m` (Go, réglages, vcs) archivés
#   construire LOCAL ET HORS RÉSEAU (unshare --net) : clone local du clone de la 08 (src29), au commit de l'étiquette v0.29.9,
#              arbre propre ; Go et réglages lus dans le buildinfo de l'officiel (Go parmi les toolchains locales de mise,
#              sinon NON JUGÉ) ; modules embarqués (vendor) ; sha256 et `go version -m` archivés
#   comparer   sha256 des deux binaires ; si différents, diff des deux buildinfo
# Rien n'est installé, construit dans le cluster, signé, ni poussé. Usage (racine du dépôt) :
#   mise exec -- poc/bricks/11-builder-bootstrap/j2-chains.sh officiel construire comparer   (journaux : resultats/j2-<étape>.log)
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=${RESULTATS:-$here/resultats}   # banc à sec : RESULTATS=<dossier du scratchpad>, avec un buildinfo fictif
T=$HOME/.cache/supply-chain-poc/11/j2
SRC08=$HOME/.cache/supply-chain-poc/chains-v0300/src29   # clone de la 08 au commit de l'étiquette (lu le 03/12)
TETE_COURTE=89219ea5443f                                   # commit de l'étiquette v0.29.9 relevé en J1 (j1-recettes.log)
REG_HOTE=192.168.161.13:5000                               # Zot depuis l'hôte (valeur de 08/commun.sh)
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt         # autorité du PoC (08/commun.sh, P)
DEPOT=amont/tektoncd/chains/github.com/tektoncd/chains/cmd/controller
AMD64=sha256:2200972dcead7b8b84f301f87616b33766afb8bd80b7bf50fd3deda487f0ae5a   # tekton-images.tsv (08), digest_amd64
TOOLCHAINS=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org
# variante du passage 2 : SOURCE=layout lit le manifeste et les couches dans le cache OCI local qu'emploie le miroir de la 08
# (08/commun.sh, miroir() : …/08/telechargements/oci/<dépôt>), sans réseau ; mêmes contrôles par digest qu'avec Zot
SOURCE=${SOURCE:-zot}
LAYOUT=$HOME/.cache/supply-chain-poc/08/telechargements/oci/$DEPOT
COUCHES_19="bf5998ea3644 deef28583639 7d13a28e25a6"   # préfixes des couches officielles relevés par la 19 (o4-correctif_image.log)
GOLIRE=$TOOLCHAINS/toolchain@v0.0.1-go1.26.11.linux-amd64/bin/go   # lecture des buildinfo seulement (go version -m)
mkdir -p "$R" "$T"

etape_officiel() {
  local l n=0 c m
  [ -f "$HOME/.cache/supply-chain-poc/11/j2/officiel" ] && find "$HOME/.cache/supply-chain-poc/11/j2/officiel" -delete   # reste d'un passage
  if [ "$SOURCE" = layout ]; then
    echo "## manifeste : cache OCI local du miroir de la 08, $(echo "$LAYOUT" | sed "s#$HOME#~#")@$AMD64 (hôte seul, aucun réseau)"
    # passage 3 : les blobs du cache OCI sont en lecture seule et cp en gardait le mode, d'où un refus de réécrire au passage
    # suivant ; on écrit désormais par redirection, après effacement des copies d'un passage précédent
    find "$HOME/.cache/supply-chain-poc/11/j2" -maxdepth 1 \( -name manifeste.json -o -name 'couche-*.tgz' \) -delete
    cat "$LAYOUT/blobs/sha256/${AMD64#sha256:}" > "$T/manifeste.json" || { echo "NON JUGÉ : manifeste absent du cache local"; return 3; }
  else
  # lecture ANONYME : configuration docker vide (aucun identifiant de l'hôte) ; un refus de Zot s'arrête en NON JUGÉ
  mkdir -p "$T/docker-vide"; export DOCKER_CONFIG=$T/docker-vide SSL_CERT_FILE=$CA
  [ -z "$(ls -A "$T/docker-vide")" ] && echo "OK   configuration docker vide : lecture anonyme" || { echo "KO   configuration docker non vide"; return 1; }
  echo "## manifeste : $REG_HOTE/$DEPOT@$AMD64 (lecture anonyme)"
  crane manifest "$REG_HOTE/$DEPOT@$AMD64" > "$T/manifeste.json" || { echo "NON JUGÉ : manifeste illisible (VM arrêtée ou lecture anonyme refusée) ; arrêt, rien d'autre tenté"; return 3; }
  fi
  [ "sha256:$(sha256sum < "$T/manifeste.json" | cut -c1-64)" = "$AMD64" ] && echo "OK   digest du manifeste conforme" || { echo "KO   digest du manifeste"; return 1; }
  echo "couches : $(jq -r '[.layers[].digest[7:19]] | join(" ")' "$T/manifeste.json")"
  [ "$(jq -r '[.layers[].digest[7:19]] | join(" ")' "$T/manifeste.json")" = "$COUCHES_19" ] && echo "OK   couches égales aux préfixes relevés par la 19 ($COUCHES_19)" || { echo "KO   couches différentes de celles de la 19"; return 1; }
  for l in $(jq -r '.layers[].digest' "$T/manifeste.json"); do
    n=$((n + 1))
    if [ "$SOURCE" = layout ]; then cat "$LAYOUT/blobs/sha256/${l#sha256:}" > "$T/couche-$n.tgz" || { echo "KO   couche $n absente du cache local"; return 1; }
    else crane blob "$REG_HOTE/$DEPOT@$l" > "$T/couche-$n.tgz" || { echo "KO   couche $n illisible"; return 1; }; fi
    [ "sha256:$(sha256sum < "$T/couche-$n.tgz" | cut -c1-64)" = "$l" ] && c="digest conforme" || { echo "KO   digest de la couche $n"; return 1; }
    m=$(tar -tzf "$T/couche-$n.tgz" | grep -E '^(\./|/)?ko-app/controller$' | head -1)   # ko écrit « ko-app/… » (couche Kyverno de la 08) ; ./ ou / tolérés
    if [ -n "$m" ]; then
      tar -xzOf "$T/couche-$n.tgz" "$m" > "$T/officiel"
      echo "OK   $m dans la couche $n (${l:7:12}…, $c) ; mode et propriétaire : $(tar -tvzf "$T/couche-$n.tgz" "$m" | awk '{print $1, $2}')"
    else echo "--   couche $n (${l:7:12}…, $c) : pas de ko-app/controller"; fi
  done
  [ -s "$T/officiel" ] || { echo "KO   binaire officiel introuvable"; return 1; }
  echo "sha256 officiel : $(sha256sum < "$T/officiel" | cut -c1-64)"
  "$GOLIRE" version -m "$T/officiel" | sed "s#$T/##" | grep -v '^\s*dep\s' > "$R/j2-officiel-buildinfo.txt"
  echo "buildinfo (sans les lignes dep, archivé dans j2-officiel-buildinfo.txt) :"; sed 's/^/  /' "$R/j2-officiel-buildinfo.txt"
  echo "modules dep déclarés : $("$GOLIRE" version -m "$T/officiel" | grep -c '^\s*dep\s')"
}

reglage() { # valeur d'un réglage « build » du buildinfo ; go version -m met entre guillemets les valeurs à espaces
  awk -F'\t' -v k="$1" '$2 == "build" && index($3, k "=") == 1 {print substr($3, length(k) + 2)}' "$R/j2-officiel-buildinfo.txt" \
    | python3 -I -c 'import ast, sys; v = sys.stdin.read().rstrip("\n"); print(ast.literal_eval(v) if v.startswith(chr(34)) else v)'
}

etape_construire() {
  local g goroot ldf cgo trim vcs b mv sale amd
  [ -f "$HOME/.cache/supply-chain-poc/11/j2/reconstruit" ] && find "$HOME/.cache/supply-chain-poc/11/j2/reconstruit" -delete   # reste d'un passage ou d'un banc
  [ -s "$R/j2-officiel-buildinfo.txt" ] || { echo "NON JUGÉ : étape officiel non faite"; return 3; }
  g=$(awk 'NR == 1 {print $2}' "$R/j2-officiel-buildinfo.txt")
  goroot=$TOOLCHAINS/toolchain@v0.0.1-$g.linux-amd64
  [ -x "$goroot/bin/go" ] && echo "OK   Go de l'officiel ($g) présent en local : toolchain de mise" || { echo "NON JUGÉ : $g absent des toolchains locales (téléchargement à demander)"; return 3; }
  echo "empreinte du module golang.org/toolchain $g (ziphash, vérifiée par sum.golang.org au téléchargement) : $(cat "$TOOLCHAINS/../cache/download/golang.org/toolchain/@v/v0.0.1-$g.linux-amd64.ziphash" 2>/dev/null || echo absente)"
  ldf=$(reglage -ldflags); cgo=$(reglage CGO_ENABLED); trim=$(reglage -trimpath); vcs=$(reglage vcs); sale=$(reglage vcs.modified); amd=$(reglage GOAMD64)
  echo "réglages appliqués : -ldflags=[${ldf}] CGO_ENABLED=[${cgo}] -trimpath=[${trim}] GOAMD64=[${amd}] vcs=[${vcs}] vcs.modified=[${sale}]"
  echo "réglages NON APPLIQUÉS (présents dans l'officiel, à juger en cas d'écart) :"
  # DefaultGODEBUG n'est pas un réglage : Go le déduit de la directive go du go.mod et de sa propre version (diagnostic du 03/12)
  awk -F'\t' '$2 == "build" && $3 !~ /^(-ldflags|CGO_ENABLED|-trimpath|-compiler|-buildmode|GOARCH|GOOS|GOAMD64|vcs|vcs\.revision|vcs\.time|vcs\.modified|DefaultGODEBUG)=/ {print "  " $3; n++} END {if (!n) print "  aucun"}' "$R/j2-officiel-buildinfo.txt"
  awk -F'\t' '$2 == "build" && $3 ~ /^DefaultGODEBUG=/ {print "  (déduit par Go, non appliqué : " $3 ")"}' "$R/j2-officiel-buildinfo.txt"
  [ -d "$HOME/.cache/supply-chain-poc/11/j2/src" ] && find "$HOME/.cache/supply-chain-poc/11/j2/src" -delete
  git -c advice.detachedHead=false clone -q --no-hardlinks "$SRC08" "$T/src" && git -C "$T/src" -c advice.detachedHead=false checkout -q --detach "$TETE_COURTE" || { echo "KO   clone local"; return 1; }
  [ "$(git -C "$T/src" rev-parse --short=12 HEAD)" = "$TETE_COURTE" ] && echo "OK   tête $TETE_COURTE (étiquette v0.29.9, J1)" || { echo "KO   tête"; return 1; }
  [ -z "$(git -C "$T/src" status --porcelain)" ] && echo "OK   arbre propre (dossiers de banc de la 08 absents du clone)" || { echo "KO   arbre modifié"; return 1; }
  # version du module principal : Go la tire des étiquettes du dépôt ; le clone de la 08 n'en a aucune (banc à sec du 03/12 :
  # pseudo-version v0.0.0-…-89219ea5443f). Si l'officiel porte une version d'étiquette, on pose cette étiquette en local.
  mv=$(awk -F'\t' '$2 == "mod" {print $4; exit}' "$R/j2-officiel-buildinfo.txt")
  echo "version du module principal dans l'officiel : [${mv}]"
  if [[ $mv =~ ^(v[0-9]+\.[0-9]+\.[0-9]+)(\+dirty)?$ ]]; then
    git -C "$T/src" tag "${BASH_REMATCH[1]}" HEAD && echo "OK   étiquette locale ${BASH_REMATCH[1]} posée sur $TETE_COURTE (rien de lu ni d'écrit ailleurs)"
  fi
  # arbre « sale » : comme pour Kyverno (08), l'officiel peut porter vcs.modified=true ; un fichier non suivi, hors des paquets
  # compilés, suffit à le reproduire (avec -trimpath et vendor, son contenu n'entre pas dans le binaire)
  if [ "$sale" = true ]; then
    : > "$T/src/.arbre-sale-j2" && echo "OK   arbre rendu « sale » par un fichier non suivi vide (.arbre-sale-j2), comme l'officiel"
  fi
  b=$T/reconstruit
  # hors réseau : espace de noms réseau vide ; aucun proxy, aucune toolchain automatique, modules du dossier vendor
  unshare --map-root-user --net env -i HOME="$T" PATH="$goroot/bin:/usr/bin:/bin" GOROOT="$goroot" GOTOOLCHAIN=local GOFLAGS=-mod=vendor \
    GOPROXY=off GOSUMDB=off GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache" GOPATH="$T/gopath" GOTMPDIR="$T" \
    CGO_ENABLED="${cgo:-0}" GOOS=linux GOARCH=amd64 GOAMD64="${amd:-v1}" \
    bash -c 'cd "$1" || exit 1; a=(); [ -n "$2" ] && a+=(-trimpath); [ -n "$3" ] && a+=(-ldflags "$3"); go version && go build "${a[@]}" -buildvcs="$4" -o "$5" ./cmd/controller' _ \
      "$T/src" "$([ "$trim" = true ] && echo 1)" "$ldf" "$([ -n "$vcs" ] && echo true || echo false)" "$b" \
    && echo "OK   construit hors réseau" || { echo "KO   construction"; return 1; }
  echo "sha256 reconstruit : $(sha256sum < "$b" | cut -c1-64)"
  "$GOLIRE" version -m "$b" | sed "s#$T/##" | grep -v '^\s*dep\s' > "$R/j2-reconstruit-buildinfo.txt"
  echo "modules dep déclarés : $("$GOLIRE" version -m "$b" | grep -c '^\s*dep\s')"
}

etape_comparer() {
  local a b
  [ -s "$T/officiel" ] && [ -s "$T/reconstruit" ] || { echo "NON JUGÉ : binaires absents"; return 3; }
  a=$(sha256sum < "$T/officiel" | cut -c1-64); b=$(sha256sum < "$T/reconstruit" | cut -c1-64)
  echo "officiel    $a ($(stat -c %s "$T/officiel") octets)"
  echo "reconstruit $b ($(stat -c %s "$T/reconstruit") octets)"
  # passage 4 : égalité des buildinfo complets (dep compris) dans le script, et non plus ajoutée à la main
  diff <("$GOLIRE" version -m "$T/officiel" | sed 1d) <("$GOLIRE" version -m "$T/reconstruit" | sed 1d) >/dev/null \
    && echo "OK   buildinfo complets égaux, dep compris (lus par $("$GOLIRE" version | awk '{print $3}'))" || echo "DIFFÉRENT : buildinfo complets"
  if [ "$a" = "$b" ]; then echo "OK   binaire reconstruit identique au bit près à l'officiel"
  else
    echo "DIFFÉRENT : diff des buildinfo (officiel, puis reconstruit)"
    diff <(sed 1d "$R/j2-officiel-buildinfo.txt") <(sed 1d "$R/j2-reconstruit-buildinfo.txt") | sed 's/^/  /'
    "$GOLIRE" version -m "$T/officiel" | grep '^\s*dep\s' > "$T/dep-o"; "$GOLIRE" version -m "$T/reconstruit" | grep '^\s*dep\s' > "$T/dep-r"
    diff -q "$T/dep-o" "$T/dep-r" >/dev/null && echo "modules dep : identiques" || echo "modules dep : différents ($(diff "$T/dep-o" "$T/dep-r" | grep -c '^[<>]') lignes)"
  fi
}

for e in "$@"; do
  echo "# j2-chains.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), SOURCE=$SOURCE" | tee "$R/j2-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j2-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j2-$e.log"
done
