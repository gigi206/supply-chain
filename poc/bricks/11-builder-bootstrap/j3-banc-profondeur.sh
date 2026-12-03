#!/usr/bin/env bash
# Brique 11, J3, banc hors réseau avant l'accord des clones (risque R4) : un clone de profondeur 1 (--depth 1 --single-branch
# --branch <étiquette>, options exactes de l'étape sources de j3-tekton.sh) reproduit-il le binaire de Chains de J2 ?
# Copie locale du clone de la 08 (src29), étiquette v0.29.9 posée sur la copie seulement, clone file:// de profondeur 1,
# fichier non suivi vide (vcs.modified=true comme l'officiel), go1.27.1 (mise), unshare --net. Attendu : sha256 c564579f…
# Rien n'est gardé ; journal : resultats/j3-banc-profondeur.log
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
B=$HOME/.cache/supply-chain-poc/11/j3-banc
G=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.1.linux-amd64
ATTENDU=c564579fcb687a3daeeca8359fdaaf9d766c435acd96ab5b8f9f4b857ba4d85a
gitnu() { ( cd "$B" && env GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 git -c credential.helper= -c advice.detachedHead=false "$@" ); }
[ -e "$B" ] && { echo "NON JUGÉ : $B existe déjà"; exit 3; }
mkdir -p "$B"
{
  echo "# j3-banc-profondeur.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ) (hôte seul, sans réseau)"
  gitnu clone -q --no-hardlinks "$HOME/.cache/supply-chain-poc/chains-v0300/src29" "$B/copie" && gitnu -C "$B/copie" tag v0.29.9 89219ea5443fe3164715b9a93f7e6fd16d56b38a \
    && echo "OK   copie locale de src29, étiquette v0.29.9 posée sur la copie" || { echo "KO   copie"; exit 1; }
  gitnu clone -q --depth 1 --single-branch --branch v0.29.9 "file://$B/copie" "$B/clone" && echo "OK   clone file:// de profondeur 1, étiquette v0.29.9" || { echo "KO   clone"; exit 1; }
  echo "tête : $(git -C "$B/clone" rev-parse HEAD) ; profondeur : $(git -C "$B/clone" rev-list --count HEAD) commit(s) ; étiquettes : $(git -C "$B/clone" tag | tr '\n' ' ')"
  : > "$B/clone/.arbre-sale-j3"
  unshare --map-root-user --net env -i HOME="$B" PATH="$G/bin:/usr/bin:/bin" GOROOT="$G" GOTOOLCHAIN=local GOFLAGS=-mod=vendor \
    GOPROXY=off GOSUMDB=off GOENV=off GOTELEMETRY=off GOCACHE="$B/gocache" GOPATH="$B/gopath" GOTMPDIR="$B" \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOAMD64=v1 \
    bash -c 'cd "$1" && go version && go build -trimpath -buildvcs=true -o "$2" ./cmd/controller' _ "$B/clone" "$B/bin" \
    && echo "OK   construit hors réseau" || { echo "KO   construction"; exit 1; }
  s=$(sha256sum < "$B/bin" | cut -c1-64)
  "$G/bin/go" version -m "$B/bin" | grep -P '^\S|\tmod\t|vcs\.(time|modified)'
  [ "$s" = "$ATTENDU" ] && echo "OK   sha256 $s = binaire officiel de J2 : la profondeur 1 ne change pas le binaire" || echo "DIFFÉRENT : sha256 $s (attendu $ATTENDU)"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" | tee "$here/resultats/j3-banc-profondeur.log"
chmod -R u+w "$HOME/.cache/supply-chain-poc/11/j3-banc" && find "$HOME/.cache/supply-chain-poc/11/j3-banc" -delete
