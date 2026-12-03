#!/usr/bin/env bash
# Brique 11, jalon J3 : reproduire les binaires officiels de Tekton Triggers v0.37.2 (4) et Pipelines v1.15.5 (8), méthode de J2
# (Chains, identique au bit près). Choix du propriétaire : « Triggers et Pipelines », 03/12/2026 (15:22:13Z).
#   officiel  HÔTE SEUL : pour chaque image du tsv de la 08, manifeste amd64 et couches lus dans le cache OCI local du miroir
#             (…/08/telechargements/oci/<dépôt>), contrôlés par digest ; binaire ko-app/* extrait ; buildinfo archivé
#   sources   RÉSEAU (accord nommé) : git clone de github.com/tektoncd/<dépôt> à l'étiquette, une seule branche, profondeur 1 ;
#             commit contrôlé contre J1 et contre vcs.revision des binaires officiels
#   construire HÔTE SEUL, HORS RÉSEAU (unshare --net) : par binaire, Go et réglages lus dans son buildinfo, paquet lu dans sa
#             ligne path, modules embarqués (vendor), arbre propre ou rendu « sale » selon vcs.modified
#   comparer  sha256 et buildinfo complets, binaire par binaire
# Rien n'est installé, signé, poussé ni mis en service. Usage (racine du dépôt) :
#   mise exec -- poc/bricks/11-builder-bootstrap/j3-tekton.sh officiel sources construire comparer   (journaux : resultats/j3-<étape>.log)
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/11/j3
O8=$HOME/.cache/supply-chain-poc/08/telechargements/oci
TSV=$repo/poc/bricks/08-trust-plane/resultats/tekton-images.tsv
TOOLCHAINS=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org
GOLIRE=$TOOLCHAINS/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go   # lecture des buildinfo seulement
# dépôt, étiquette, début du commit de l'étiquette relevé en J1 (j1-recettes.log)
CIBLES="triggers:v0.37.2:799a5fbb9c58 pipeline:v1.15.5:7c7d6de97aae"
mkdir -p "$R" "$T/bin" "$T/bi"

composants() { awk -F'\t' 'NR > 1 && $1 ~ /^ghcr.io\/tektoncd\/(triggers|pipeline)\// {print $1 "\t" $3 "\t" $4}' "$TSV"; }

etape_officiel() {
  local src a m dep L l f nom x b n=0
  find "$HOME/.cache/supply-chain-poc/11/j3/bin" -maxdepth 1 -type f -name '*.officiel' -delete
  while IFS=$'\t' read -r src a m; do
    dep=${m#*/}; dep=${dep%@*}; L=$O8/$dep; f=""
    x=${src#ghcr.io/tektoncd/}; b=${x##*/}; b=${b%%:*}; nom=${x%%/*}-${b%-*}   # ex. pipeline-controller (suffixe de hachage de ko retiré)
    [ -f "$L/blobs/sha256/${a#sha256:}" ] || { echo "NON JUGÉ : $src : manifeste absent du cache local"; continue; }
    [ "sha256:$(sha256sum < "$L/blobs/sha256/${a#sha256:}" | cut -c1-64)" = "$a" ] || { echo "KO   $nom : digest du manifeste"; continue; }
    for l in $(jq -r '.layers[].digest' "$L/blobs/sha256/${a#sha256:}"); do
      [ "sha256:$(sha256sum < "$L/blobs/sha256/${l#sha256:}" | cut -c1-64)" = "$l" ] || { echo "KO   $nom : digest de la couche ${l:7:12}"; continue 2; }
      m2=$(tar -tzf "$L/blobs/sha256/${l#sha256:}" 2>/dev/null | grep -E '^(\./|/)?ko-app/[^/]+$' | head -1)
      [ -n "$m2" ] && { tar -xzOf "$L/blobs/sha256/${l#sha256:}" "$m2" > "$T/bin/$nom.officiel" 2>/dev/null; f=$m2; }
    done
    [ -n "$f" ] || { echo "KO   $nom : aucun binaire ko-app/*"; continue; }
    "$GOLIRE" version -m "$T/bin/$nom.officiel" | sed 1d > "$T/bi/$nom.officiel"
    n=$((n + 1))
    echo "OK   $nom : manifeste ${a:7:12}… et couches conformes ; $f ; sha256 $(sha256sum < "$T/bin/$nom.officiel" | cut -c1-64)"
    echo "     $(awk 'NR == 1' <("$GOLIRE" version "$T/bin/$nom.officiel") | awk '{print $NF}') ; $(grep -P '^\tpath\t' "$T/bi/$nom.officiel" | cut -f3) ; $(grep -P '^\tbuild\t' "$T/bi/$nom.officiel" | cut -f3 | grep -v '^vcs.time\|^GOOS\|^GOARCH\|^-compiler\|^-buildmode' | tr '\n' ' ')"
  done < <(composants)
  echo "binaires officiels lus : $n (attendu : 12)"
  echo "couches hors binaire, distinctes sur les 12 images : $(while IFS=$'\t' read -r src a m; do dep=${m#*/}; dep=${dep%@*}; jq -r '.layers[:-1][].digest' "$O8/$dep/blobs/sha256/${a#sha256:}"; done < <(composants) | sort -u | tr '\n' ' ' | sed 's/sha256:\([0-9a-f]\{12\}\)[0-9a-f]*/\1/g')"
  cat "$T"/bi/*.officiel 2>/dev/null | grep -P '^\tbuild\t' | cut -f3 | grep -v '^vcs\.\(revision\|time\)=' | sort | uniq -c | sed 's/^/  réglage : /'
}

# git sans configuration de l'hôte (ni globale, ni système : aucun assistant d'identifiants, aucune règle insteadOf), sans invite
# lancé depuis $T (hors de tout dépôt) : la configuration locale du dépôt courant n'entre pas non plus
gitnu() { ( cd "$T" && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 git -c credential.helper= "$@" ); }
BASE=${SOURCES_BASE:-https://github.com/tektoncd}   # banc de profondeur : SOURCES_BASE=file://<copie locale>

etape_sources() {
  local c d t h rev o
  o=$(gitnu config --list --show-origin 2>/dev/null | grep -v '^command line:	credential.helper=$')
  [ -z "$o" ] && echo "OK   configuration git effective vide (hors credential.helper vidé) : https anonyme, sans réécriture d'adresse" || { echo "KO   configuration git non vide : $o"; return 1; }
  for c in $CIBLES; do
    IFS=: read -r d t h <<< "$c"
    [ -e "$T/src-$d" ] && { echo "NON JUGÉ : $T/src-$d existe déjà (clone d'un passage précédent, à effacer à la main)"; return 3; }
    echo "## git clone $BASE/$d.git, étiquette $t (une branche, profondeur 1, sans identifiants)"
    gitnu -c advice.detachedHead=false clone -q --depth 1 --single-branch --branch "$t" "$BASE/$d.git" "$T/src-$d" \
      || { echo "KO   clone de $d : arrêt, aucune autre source"; return 1; }
    rev=$(cat "$T"/bi/"$d"-*.officiel 2>/dev/null | awk -F'\t' '$2 == "build" && $3 ~ /^vcs.revision=/ {print substr($3, 14)}' | sort -u)
    [ "$(git -C "$T/src-$d" rev-parse --short=12 HEAD)" = "$h" ] && echo "OK   $d : tête = commit de l'étiquette relevé en J1 ($h)" || { echo "KO   $d : tête $(git -C "$T/src-$d" rev-parse --short=12 HEAD)"; return 1; }
    [ -n "$rev" ] && [ "$(git -C "$T/src-$d" rev-parse HEAD)" = "$rev" ] && echo "OK   $d : tête = vcs.revision complet des binaires officiels ($rev)" || { echo "KO   $d : vcs.revision [$rev]"; return 1; }
    echo "     étiquette $t : objet $(git -C "$T/src-$d" cat-file -t "refs/tags/$t") ; blocs de signature dans l'objet : $(git -C "$T/src-$d" cat-file -p "refs/tags/$t" | grep -c 'BEGIN \(PGP\|SSH\) SIGNATURE') (signature non vérifiée : aucune clé épinglée)"
    echo "     étiquettes visibles : $(git -C "$T/src-$d" tag | tr '\n' ' ') ; profondeur : $(git -C "$T/src-$d" rev-list --count HEAD) commit(s) ; vendor : $(du -sh "$T/src-$d/vendor" 2>/dev/null | cut -f1) ; dépôt : $(du -sh "$T/src-$d" | cut -f1)"
    [ -z "$(git -C "$T/src-$d" status --porcelain)" ] && echo "OK   $d : arbre propre" || echo "KO   $d : arbre modifié"
  done
}

reglage() { awk -F'\t' -v k="$2" '$2 == "build" && index($3, k "=") == 1 {print substr($3, length(k) + 2)}' "$1" \
  | python3 -I -c 'import ast, sys; v = sys.stdin.read().rstrip("\n"); print(ast.literal_eval(v) if v.startswith(chr(34)) else v)'; }

etape_construire() {
  local f nom d g goroot ldf cgo trim vcs sale amd p pkg rev h
  find "$HOME/.cache/supply-chain-poc/11/j3/bin" -maxdepth 1 -type f -name '*.reconstruit' -delete
  for f in "$T"/bi/*.officiel; do
    nom=$(basename "$f" .officiel); d=${nom%%-*}
    [ -d "$T/src-$d" ] || { echo "NON JUGÉ : $nom : sources de $d absentes (étape sources)"; continue; }
    g=$(awk 'NR == 1' <("$GOLIRE" version "$T/bin/$nom.officiel") | awk '{print $NF}')
    goroot=$TOOLCHAINS/toolchain@v0.0.1-$g.linux-amd64
    [ -x "$goroot/bin/go" ] || { echo "NON JUGÉ : $nom : $g absent des toolchains locales"; continue; }
    ldf=$(reglage "$f" -ldflags); cgo=$(reglage "$f" CGO_ENABLED); trim=$(reglage "$f" -trimpath); vcs=$(reglage "$f" vcs)
    sale=$(reglage "$f" vcs.modified); amd=$(reglage "$f" GOAMD64); rev=$(reglage "$f" vcs.revision)
    p=$(grep -P '^\tpath\t' "$f" | cut -f3); h=$(grep -P '^\tmod\t' "$f" | cut -f3); pkg=./${p#"$h"/}
    [ "$(git -C "$T/src-$d" rev-parse HEAD)" = "$rev" ] || { echo "KO   $nom : vcs.revision $rev différent de la tête du clone"; continue; }
    awk -F'\t' '$2 == "build" && $3 !~ /^(-ldflags|CGO_ENABLED|-trimpath|-compiler|-buildmode|GOARCH|GOOS|GOAMD64|vcs|vcs\.revision|vcs\.time|vcs\.modified|DefaultGODEBUG)=/ {print "     NON APPLIQUÉ : " $3}' "$f"
    if [ "$sale" = true ]; then : > "$T/src-$d/.arbre-sale-j3"; else find "$T/src-$d" -maxdepth 1 -name .arbre-sale-j3 -delete; fi
    unshare --map-root-user --net env -i HOME="$T" PATH="$goroot/bin:/usr/bin:/bin" GOROOT="$goroot" GOTOOLCHAIN=local GOFLAGS=-mod=vendor \
      GOPROXY=off GOSUMDB=off GOENV=off GOTELEMETRY=off GOCACHE="$T/gocache" GOPATH="$T/gopath" GOTMPDIR="$T" \
      CGO_ENABLED="${cgo:-0}" GOOS=linux GOARCH=amd64 GOAMD64="${amd:-v1}" \
      bash -c 'cd "$1" || exit 1; a=(); [ -n "$2" ] && a+=(-trimpath); [ -n "$3" ] && a+=(-ldflags "$3"); go build "${a[@]}" -buildvcs="$4" -o "$5" "$6"' _ \
        "$T/src-$d" "$([ "$trim" = true ] && echo 1)" "$ldf" "$([ -n "$vcs" ] && echo true || echo false)" "$T/bin/$nom.reconstruit" "$pkg" \
      && echo "OK   $nom : $pkg construit hors réseau en $g ; sha256 $(sha256sum < "$T/bin/$nom.reconstruit" | cut -c1-64)" \
      || echo "KO   $nom : construction de $pkg"
  done
}

etape_comparer() {
  local f nom a b ok=0 n=0
  for f in "$T"/bin/*.officiel; do
    nom=$(basename "$f" .officiel); n=$((n + 1))
    [ -s "$T/bin/$nom.reconstruit" ] || { echo "NON JUGÉ : $nom : pas de binaire reconstruit"; continue; }
    a=$(sha256sum < "$f" | cut -c1-64); b=$(sha256sum < "$T/bin/$nom.reconstruit" | cut -c1-64)
    if diff <("$GOLIRE" version -m "$f" | sed 1d) <("$GOLIRE" version -m "$T/bin/$nom.reconstruit" | sed 1d) >/dev/null; then bi="buildinfo égaux"
    else bi="BUILDINFO DIFFÉRENTS :"$'\n'"$(diff <("$GOLIRE" version -m "$f" | sed 1d) <("$GOLIRE" version -m "$T/bin/$nom.reconstruit" | sed 1d) | sed 's/^/       /')"; fi
    if [ "$a" = "$b" ]; then ok=$((ok + 1)); echo "OK   $nom : identique au bit près ($a, $(stat -c %s "$f") octets) ; $bi"
    else echo "DIFFÉRENT : $nom : officiel $a, reconstruit $b ; $bi"; fi
  done
  echo "bilan : $ok binaires identiques au bit près sur $n"
}

for e in "$@"; do
  echo "# j3-tekton.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j3-$e.log"
  "etape_$e" 2>&1 | sed "s#$HOME#~#g" | grep -v 'Removing leading' | tee -a "$R/j3-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j3-$e.log"
done
