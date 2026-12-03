#!/usr/bin/env bash
# Brique 11, jalon J4 : reproduire le binaire officiel de Zot v2.1.22 (zot-linux-amd64 de la release, celui de mise et de
# sc-stockage), méthode de J2 et J3. Choix du propriétaire : « Zot », 03/12/2026 (15:38:24Z).
#   officiel  HÔTE SEUL : binaire de mise contrôlé contre la sha256 épinglée dans la 08 (stockage.sh) ; buildinfo archivé
#   sources   RÉSEAU (accord nommé) : git clone https://github.com/project-zot/zot.git à v2.1.22, profondeur 1, git sans
#             configuration de l'hôte ; tête contrôlée contre vcs.revision
#   modules   RÉSEAU (même accord) : go mod download de la LISTE FERMÉE des 473 module@version de l'officiel, dans un GOMODCACHE
#             propre à la brique, proxy.golang.org et sum.golang.org, go mod verify, h1 comparés aux ziphash ;
#             modules-graphe : repli nommé dans le même accord (graphe entier du go.mod)
#   modules-controle HÔTE SEUL : sommes h1 des lignes dep de l'officiel comparées aux ziphash du cache
#   zui       RÉSEAU (accord nommé à part) : zui.tgz de la release épinglée par ZUI_VERSION, comme la cible ui du Makefile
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

genv() { env -i HOME="$T" PATH="$1/bin:/usr/bin:/bin" GOROOT="$1" GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOMODCACHE="$T/gomodcache" \
  GONOSUMDB= GONOSUMCHECK= GOPRIVATE= GOINSECURE= GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache" "${@:2}"; }

etape_modules() { # LISTE FERMÉE : les 473 module@version des lignes dep de l'officiel ; sortie brute gardée sous ~/.cache (chemins
  # de modules au nom de comptes) ; le journal ne porte que des comptes. Repli, même accord : étape modules-graphe.
  local g c n k
  g=$TOOLCHAINS/toolchain@v0.0.1-$("$GOLIRE" version "$T/officiel" | awk '{print $NF}').linux-amd64
  [ -d "$T/src" ] && [ -x "$g/bin/go" ] || { echo "NON JUGÉ : sources ou Go absents"; return 3; }
  echo "espace libre sous ~/.cache avant : $(df -h --output=avail "$T" | tail -1 | tr -d ' ')"
  grep -P '^\tdep\t' "$T/officiel.bi" | awk -F'\t' '{print $3 "@" $4}' > "$T/liste-dep.txt"
  echo "liste fermée : $(wc -l < "$T/liste-dep.txt") module@version"
  ( cd "$T/src" && genv "$g" GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org xargs -a "$T/liste-dep.txt" go mod download ) > "$T/modules-brut.txt" 2>&1
  c=$?; [ "$c" = 0 ] && echo "OK   go mod download (liste fermée) : code 0" || { echo "KO   go mod download : code $c ($(wc -l < "$T/modules-brut.txt") lignes gardées hors git) ; arrêt"; return 1; }
  etape_modules_controle
  echo "modules (zip) dans le cache : $(find "$T/gomodcache/cache/download" -name '*.zip' | wc -l) ; taille du cache : $(du -sh "$T/gomodcache" | cut -f1)"
  [ -z "$(git -C "$T/src" status --porcelain)" ] && echo "OK   arbre resté propre après modules" || echo "KO   arbre modifié après modules (go.mod ou go.sum ?)"
}

etape_modules_controle() { # HÔTE SEUL. Passage 1 : « go mod verify » n'accepte pas d'argument (code 123) et la lecture des
  # lignes dep décalait les champs (IFS tabulation : la tabulation de tête est absorbée) ; d'où ce contrôle local séparé
  local n=0 k=0 m v h e f
  while IFS=$'\t' read -r _ m v h; do
    e=$(echo "$m" | sed 's/[A-Z]/!\L&/g'); f=$T/gomodcache/cache/download/$e/@v/$v.ziphash
    if [ -f "$f" ] && [ "$(cat "$f")" = "$h" ]; then n=$((n + 1)); else k=$((k + 1)); fi
  done < <(grep -P '^\tdep\t' "$T/officiel.bi")
  echo "sommes h1 des 473 lignes dep de l'officiel égales au ziphash du cache : $n ; absentes ou différentes : $k"
  echo "(chaque ziphash est écrit par go mod download après contrôle contre go.sum et sum.golang.org)"
}

etape_modules_graphe() { # REPLI, nommé dans le même accord : graphe entier du go.mod, si construire réclame d'autres modules
  local g c
  g=$TOOLCHAINS/toolchain@v0.0.1-$("$GOLIRE" version "$T/officiel" | awk '{print $NF}').linux-amd64
  ( cd "$T/src" && genv "$g" GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org go mod download ) > "$T/graphe-brut.txt" 2>&1
  c=$?; [ "$c" = 0 ] && echo "OK   go mod download (graphe entier) : code 0" || { echo "KO   code $c ; arrêt"; return 1; }
  echo "modules (zip) dans le cache : $(find "$T/gomodcache/cache/download" -name '*.zip' | wc -l) ; taille : $(du -sh "$T/gomodcache" | cut -f1)"
  [ -z "$(git -C "$T/src" status --porcelain)" ] && echo "OK   arbre resté propre" || echo "KO   arbre modifié"
}

etape_recette() {
  [ -d "$T/src" ] || { echo "NON JUGÉ : sources absentes"; return 3; }
  echo "## Makefile : variables (début de fichier) et règle binary entière"
  grep -nE '^[A-Z_]+ *[:?]?=' "$T/src/Makefile" | grep -E 'COMMIT|TAG|LDFLAGS|BUILD|LABEL|EXTENSION|GO|ZUI|BINARY|OS|ARCH|VERSION|TOOLS' | sed 's/^/  /'
  awk '/^binary:/ {f=1} f {print "  " NR ": " $0} f && /^$/ {exit}' "$T/src/Makefile"
  echo "## workflow de release (lignes qui appellent make ou fixent ses variables)"
  grep -rnE 'make (binary|binary-[a-z-]+)|RELEASE_TAG|GOEXPERIMENT|EXTENSIONS|BUILD_LABELS|fetch-depth' "$T/src/.github/workflows" 2>/dev/null | sed "s#$T/src/##" | cut -c1-220 | sed 's/^/  /'
  echo "## interface web (étiquette ui) : d'où viennent les fichiers embarqués ?"
  grep -nE 'ZUI|zui|^ui:' "$T/src/Makefile" | sed 's/^/  /'
  grep -rlE '//go:embed' "$T/src/pkg/extensions" 2>/dev/null | sed "s#$T/src/#  embed : #"
  echo "fichiers présents sous pkg/extensions/build dans le clone : $(find "$T/src/pkg/extensions/build" -type f 2>/dev/null | wc -l) ; règle d'exclusion git : $(git -C "$T/src" check-ignore -v pkg/extensions/build/index.html 2>/dev/null || echo aucune)"
}

etape_zui() { # RÉSEAU (accord nommé à part) : fichiers de l'interface web, comme la cible ui du Makefile (ZUI_VERSION épinglé)
  local v
  v=$(awk -F':= *' '/^ZUI_VERSION *:=/ {print $2}' "$T/src/Makefile")
  [ -n "$v" ] || { echo "NON JUGÉ : ZUI_VERSION introuvable"; return 3; }
  [ -e "$T/src/pkg/extensions/build" ] && { echo "NON JUGÉ : pkg/extensions/build existe déjà"; return 3; }
  ( cd "$T" && env -i PATH=/usr/bin:/bin HOME="$T" curl -fsS --proto '=https' --max-time 300 -o "$T/zui.tgz" "https://github.com/project-zot/zui/releases/download/$v/zui.tgz" ) \
    || { echo "KO   téléchargement de zui.tgz ($v) : arrêt, aucune autre source"; return 1; }
  echo "zui.tgz ($v) : $(stat -c %s "$T/zui.tgz") octets ; sha256 $(sha256sum < "$T/zui.tgz" | cut -c1-64) (aucune somme publiée relevée : vérifié seulement par l'égalité finale du binaire)"
  echo "membres : $(tar -tzf "$T/zui.tgz" | wc -l) ; premier niveau : $(tar -tzf "$T/zui.tgz" | cut -d/ -f1 | sort -u | tr '\n' ' ')"
  tar -xzf "$T/zui.tgz" -C "$T/src/pkg/extensions/" && echo "OK   extrait sous pkg/extensions/ (dossier exclu par .gitignore)"
  [ -z "$(git -C "$T/src" status --porcelain)" ] && echo "OK   arbre toujours propre pour git" || echo "KO   arbre modifié"
}

etape_construire() {
  local g p h pkg tags bm exp
  [ -f "$HOME/.cache/supply-chain-poc/11/j4/reconstruit" ] && find "$HOME/.cache/supply-chain-poc/11/j4/reconstruit" -delete
  [ -n "${LDFLAGS_ZOT:-}" ] || { echo "NON JUGÉ : LDFLAGS_ZOT non fixé (à écrire d'après l'étape recette)"; return 3; }
  [ -f "$T/src/pkg/extensions/build/index.html" ] || { echo "NON JUGÉ : fichiers de l'interface absents (étape zui)"; return 3; }
  g=$TOOLCHAINS/toolchain@v0.0.1-$("$GOLIRE" version "$T/officiel" | awk '{print $NF}').linux-amd64
  p=$(grep -P '^\tpath\t' "$T/officiel.bi" | cut -f3); h=$(grep -P '^\tmod\t' "$T/officiel.bi" | cut -f3); pkg=./${p#"$h"/}
  tags=$(reglage -tags); bm=$(reglage -buildmode); exp=$(reglage GOEXPERIMENT)
  [ "$(git -C "$T/src" rev-parse HEAD)" = "$(reglage vcs.revision)" ] && echo "OK   tête = vcs.revision" || { echo "KO   tête différente de vcs.revision"; return 1; }
  [ -z "$(git -C "$T/src" status --porcelain)" ] && echo "OK   arbre propre (vcs.modified=false dans l'officiel)" || { echo "KO   arbre modifié"; return 1; }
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
  "etape_${e//-/_}" 2>&1 | sed "s#$HOME#~#g" | tee -a "$R/j4-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j4-$e.log"
done
