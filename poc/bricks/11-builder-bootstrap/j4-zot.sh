#!/usr/bin/env bash
# Brique 11, jalon J4 : reproduire le binaire officiel de Zot v2.1.22 (zot-linux-amd64 de la release, celui de mise et de
# sc-stockage), méthode de J2 et J3. Choix du propriétaire : « Zot », 03/12/2026 (15:38:24Z).
#   officiel  HÔTE SEUL : binaire de mise contrôlé contre la sha256 épinglée dans la 08 (stockage.sh) ; buildinfo archivé
#   sources   RÉSEAU (accord nommé) : git clone https://github.com/project-zot/zot.git à v2.1.22, profondeur 1, git sans
#             configuration de l'hôte ; tête contrôlée contre vcs.revision
#   modules   RÉSEAU (même accord) : go mod download dans un GOMODCACHE propre à la brique, proxy.golang.org et sum.golang.org,
#             puis go mod verify ; versions comparées aux lignes dep de l'officiel
#   recette   HÔTE SEUL : lignes du Makefile et du workflow de release qui fixent -ldflags, -tags, -buildmode, GOEXPERIMENT
#   construire HÔTE SEUL, HORS RÉSEAU : Go, -buildmode, -tags, GOEXPERIMENT et vcs lus dans le buildinfo ; -ldflags non inscrits
#             par Go avec -trimpath (j3-complements.log) : pris dans LDFLAGS_ZOT, écrit d'après la recette ; sinon NON JUGÉ
#   comparer  sha256 et buildinfo complets
# Rien n'est installé, signé, poussé ni mis en service. Usage (racine du dépôt) :
#   mise exec -- poc/bricks/11-builder-bootstrap/j4-zot.sh <étapes>   (journaux : resultats/j4-<étape>.log)
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/11/j4
TOOLCHAINS=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org
GOLIRE=$TOOLCHAINS/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go
ZOT_SHA=33b9b5bfe05d6788c076de951a01920477dbd6395c330146e23cc2340073e52e   # 08/stockage.sh (mise.lock, zot-linux-amd64 v2.1.22)
ETIQUETTE=v2.1.22
TETE=6bbc7e56db2b                                                          # commit de l'étiquette relevé en J1 (j1-recettes.log)
mkdir -p "$R" "$T"

gitnu() { ( cd "$T" && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 \
  git -c credential.helper= -c advice.detachedHead=false "$@" ); }
reglage() { awk -F'\t' -v k="$1" '$2 == "build" && index($3, k "=") == 1 {print substr($3, length(k) + 2)}' "$T/officiel.bi" \
  | python3 -I -c 'import ast, sys; v = sys.stdin.read().rstrip("\n"); print(ast.literal_eval(v) if v.startswith(chr(34)) else v)'; }

etape_officiel() {
  local b
  b=$(mise which zot) || { echo "NON JUGÉ : zot introuvable dans mise"; return 3; }
  [ "$(sha256sum < "$b" | cut -c1-64)" = "$ZOT_SHA" ] && echo "OK   binaire de mise = sha256 épinglée dans la 08 (${ZOT_SHA:0:12}…)" || { echo "KO   sha256 du binaire de mise"; return 1; }
  cat "$b" > "$T/officiel"
  "$GOLIRE" version -m "$T/officiel" | sed 1d > "$T/officiel.bi"
  { "$GOLIRE" version "$T/officiel" | awk '{print "officiel: " $NF}'; grep -vP '^\tdep\t' "$T/officiel.bi"; } > "$R/j4-officiel-buildinfo.txt"
  echo "buildinfo (sans les lignes dep, archivé dans j4-officiel-buildinfo.txt) :"; sed 's/^/  /' "$R/j4-officiel-buildinfo.txt"
  echo "lignes dep : $(grep -cP '^\tdep\t' "$T/officiel.bi") ; avec somme h1 : $(grep -cP '^\tdep\t.*h1:' "$T/officiel.bi") ; remplacements (=>) : $(grep -cP '^\t=>\t' "$T/officiel.bi")"
  echo "table des symboles : $(readelf -S "$T/officiel" | grep -c '\.symtab') section(s) .symtab ; $(file -b "$T/officiel" | cut -d, -f1-2)"
}

etape_sources() {
  local o rev
  o=$(gitnu config --list --show-origin 2>/dev/null | grep -v '^command line:	\(credential.helper=\|advice.detachedhead=false\)$')
  [ -z "$o" ] && echo "OK   configuration git effective vide : https anonyme, sans réécriture d'adresse" || { echo "KO   configuration git : $o"; return 1; }
  [ -e "$T/src" ] && { echo "NON JUGÉ : $T/src existe déjà"; return 3; }
  gitnu clone -q --depth 1 --single-branch --branch "$ETIQUETTE" https://github.com/project-zot/zot.git "$T/src" || { echo "KO   clone : arrêt, aucune autre source"; return 1; }
  rev=$(reglage vcs.revision)
  [ "$(git -C "$T/src" rev-parse HEAD)" = "$rev" ] && [ "${rev:0:12}" = "$TETE" ] && echo "OK   tête = vcs.revision de l'officiel = commit de l'étiquette relevé en J1 ($rev)" || { echo "KO   tête $(git -C "$T/src" rev-parse HEAD)"; return 1; }
  echo "étiquette $ETIQUETTE : objet $(git -C "$T/src" cat-file -t "refs/tags/$ETIQUETTE") ; blocs de signature : $(git -C "$T/src" cat-file -p "refs/tags/$ETIQUETTE" | grep -c 'BEGIN \(PGP\|SSH\) SIGNATURE') (non vérifiée : aucune clé épinglée)"
  echo "dépôt : $(du -sh "$T/src" | cut -f1) ; vendor : $([ -d "$T/src/vendor" ] && echo présent || echo absent) ; arbre : $([ -z "$(git -C "$T/src" status --porcelain)" ] && echo propre || echo modifié)"
}

etape_modules() {
  local g
  g=$TOOLCHAINS/toolchain@v0.0.1-$("$GOLIRE" version "$T/officiel" | awk '{print $NF}').linux-amd64
  [ -d "$T/src" ] && [ -x "$g/bin/go" ] || { echo "NON JUGÉ : sources ou Go absents"; return 3; }
  # cache de modules propre à la brique ; proxy et base de sommes publics seulement (pas de « direct ») ; aucune variable qui
  # désactiverait la vérification
  ( cd "$T/src" && env -i HOME="$T" PATH="$g/bin:/usr/bin:/bin" GOROOT="$g" GOTOOLCHAIN=local GOFLAGS=-mod=readonly \
      GOMODCACHE="$T/gomodcache" GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org GONOSUMDB= GONOSUMCHECK= GOPRIVATE= \
      GOINSECURE= GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache" go mod download && \
    env -i HOME="$T" PATH="$g/bin:/usr/bin:/bin" GOROOT="$g" GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOMODCACHE="$T/gomodcache" \
      GOPROXY=off GOENV=off GOTELEMETRY=off go mod verify ) 2>&1 | tail -3 | sed 's/^/  /'
  echo "modules téléchargés (zip) : $(find "$T/gomodcache/cache/download" -name '*.zip' | wc -l) ; taille du cache : $(du -sh "$T/gomodcache" | cut -f1)"
  echo "versions des lignes dep de l'officiel absentes du cache : $(grep -P '^\tdep\t' "$T/officiel.bi" | awk -F'\t' '{print $3 "@" $4}' | while read -r m; do p=${m%@*}; v=${m#*@}; e=$(echo "$p" | sed 's/[A-Z]/!\L&/g'); [ -f "$T/gomodcache/cache/download/$e/@v/$v.zip" ] || echo x; done | wc -l)"
}

etape_recette() {
  [ -d "$T/src" ] || { echo "NON JUGÉ : sources absentes"; return 3; }
  echo "## Makefile : variables et cible du binaire"
  grep -nE '^(BUILD_LABELS|EXTENSIONS|LDFLAGS|GO_CMD_TAGS|GOEXPERIMENT|RELEASE_TAG|COMMIT|GO_VERSION|BINARY_|OS|ARCH)\b|ldflags|-buildmode|GOEXPERIMENT|^binary|^\.PHONY: binary' "$T/src/Makefile" | sed 's/^/  /'
  echo "## interface web (étiquette ui) : d'où viennent les fichiers embarqués ?"
  grep -nE 'ZUI|zui|^ui:|^\$\(ZUI|embed' "$T/src/Makefile" | sed 's/^/  /'
  grep -rlE '//go:embed' "$T/src/pkg/extensions" 2>/dev/null | sed "s#$T/src/#  embed : #"
  echo "fichiers présents sous pkg/extensions/build dans le clone : $(find "$T/src/pkg/extensions/build" -type f 2>/dev/null | wc -l)"
  echo "## workflow de release (lignes qui appellent make ou fixent ses variables)"
  grep -rnE 'make (binary|binary-[a-z-]+)|RELEASE_TAG|GOEXPERIMENT|EXTENSIONS|BUILD_LABELS' "$T/src/.github/workflows" 2>/dev/null | sed "s#$T/src/##" | cut -c1-220 | sed 's/^/  /'
}

etape_construire() {
  local g p h pkg tags bm exp
  [ -f "$HOME/.cache/supply-chain-poc/11/j4/reconstruit" ] && find "$HOME/.cache/supply-chain-poc/11/j4/reconstruit" -delete
  [ -n "${LDFLAGS_ZOT:-}" ] || { echo "NON JUGÉ : LDFLAGS_ZOT non fixé (à écrire d'après l'étape recette)"; return 3; }
  g=$TOOLCHAINS/toolchain@v0.0.1-$("$GOLIRE" version "$T/officiel" | awk '{print $NF}').linux-amd64
  p=$(grep -P '^\tpath\t' "$T/officiel.bi" | cut -f3); h=$(grep -P '^\tmod\t' "$T/officiel.bi" | cut -f3); pkg=./${p#"$h"/}
  tags=$(reglage -tags); bm=$(reglage -buildmode); exp=$(reglage GOEXPERIMENT)
  echo "réglages : paquet $pkg ; -buildmode=$bm ; -tags=$tags ; GOEXPERIMENT=$exp ; -trimpath ; CGO_ENABLED=$(reglage CGO_ENABLED) ; -ldflags=[$LDFLAGS_ZOT]"
  awk -F'\t' '$2 == "build" && $3 !~ /^(-ldflags|-tags|CGO_ENABLED|-trimpath|-compiler|-buildmode|GOARCH|GOOS|GOAMD64|GOEXPERIMENT|vcs|vcs\.revision|vcs\.time|vcs\.modified|DefaultGODEBUG)=/ {print "NON APPLIQUÉ : " $3}' "$T/officiel.bi"
  unshare --map-root-user --net env -i HOME="$T" PATH="$g/bin:/usr/bin:/bin" GOROOT="$g" GOTOOLCHAIN=local GOFLAGS=-mod=readonly \
    GOMODCACHE="$T/gomodcache" GOPROXY=off GOSUMDB=off GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache" GOPATH="$T/gopath" GOTMPDIR="$T" \
    CGO_ENABLED="$(reglage CGO_ENABLED)" GOOS=linux GOARCH=amd64 GOAMD64="$(reglage GOAMD64)" GOEXPERIMENT="$exp" \
    bash -c 'cd "$1" && go build -trimpath -buildmode="$2" -tags="$3" -ldflags="$4" -buildvcs=true -o "$5" "$6"' _ \
      "$T/src" "$bm" "$tags" "$LDFLAGS_ZOT" "$T/reconstruit" "$pkg" \
    && echo "OK   construit hors réseau ; sha256 $(sha256sum < "$T/reconstruit" | cut -c1-64)" || echo "KO   construction"
}

etape_comparer() {
  local a b
  [ -s "$T/officiel" ] && [ -s "$T/reconstruit" ] || { echo "NON JUGÉ : binaires absents"; return 3; }
  a=$(sha256sum < "$T/officiel" | cut -c1-64); b=$(sha256sum < "$T/reconstruit" | cut -c1-64)
  echo "officiel    $a ($(stat -c %s "$T/officiel") octets)"; echo "reconstruit $b ($(stat -c %s "$T/reconstruit") octets)"
  if diff <("$GOLIRE" version -m "$T/officiel" | sed 1d) <("$GOLIRE" version -m "$T/reconstruit" | sed 1d) >/dev/null; then echo "OK   buildinfo complets égaux, dep compris"
  else echo "DIFFÉRENT : buildinfo (lignes dep exclues de l'affichage) :"; diff <("$GOLIRE" version -m "$T/officiel" | sed 1d | grep -vP '^\tdep\t') <("$GOLIRE" version -m "$T/reconstruit" | sed 1d | grep -vP '^\tdep\t') | sed 's/^/  /'; fi
  [ "$a" = "$b" ] && echo "OK   binaire reconstruit identique au bit près à l'officiel" || echo "DIFFÉRENT : sha256"
}

for e in "$@"; do
  echo "# j4-zot.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j4-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j4-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j4-$e.log"
done
