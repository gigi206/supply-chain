#!/usr/bin/env bash
# Brique 21, avant l'étape C : quelle version de caddy le SBOM porte-t-il, selon la façon de compiler ou de scanner ?
# Constat de départ : dans l'image abd91cbc, Syft donne « UNKNOWN » au module github.com/caddyserver/caddy/v2 (Go y inscrit
# « (devel) »). Sans version, aucun avis visant caddy lui-même ne peut être rapproché. Hôte seul, sans réseau ; rien n'est modifié
# hors de resultats/caddy-version-scan.log et de ~/.cache/supply-chain-poc/21/caddy-vs (effacé à la fin).
# Attendus, écrits avant le passage (hypothèses tirées de la forme du binaire, aucune essayée) :
#   V0  image abd91cbc, Syft tel quel                                       UNKNOWN (déjà vu)
#   V1  même image, Syft cherche une version dans le contenu du binaire      incertain
#   V2  sans -trimpath (Go inscrit alors -ldflags), CustomVersion seule      incertain
#   V3  sans -trimpath, avec -X main.version en plus                         v2.11.9 probable
#   V4  petit module qui dépend de caddy, remplacé par les sources du commit incertain (forme que l'amont emploie, sans replace)
#   T   témoin : une dépendance ordinaire garde sa version dans chaque cas
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-version-scan.sh
set -uo pipefail
export LC_ALL=C
here=$PWD/poc/bricks/21-applications
C=$HOME/.cache/supply-chain-poc
E=$C/21/caddy
W=$C/21/caddy-vs
LOG=$here/resultats/caddy-version-scan.log
G=$C/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64/bin
V=v2.11.9
M=github.com/caddyserver/caddy/v2
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
mkdir -p "$W/maison" "$W/src" "$W/cache" "$W/mod" "$W/enveloppe" "$W/v0" "$W/v2" "$W/v3" "$W/v4"
tar -C "$W/src" -xf "$E/src.tar"
SYFT=$(mise which syft)
echo "# caddy-version-scan.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), syft $("$SYFT" version | awk '/^Version/ {print $2}')"
go_() { # dossier, arguments : go sans réseau, fermeture seule
  (cd "$1" && shift && unshare -rn env -i PATH="$G:/usr/bin:/bin" HOME="$W/maison" CGO_ENABLED=0 GOTOOLCHAIN=local GOSUMDB=off GONOSUMDB='*' \
    GOPROXY="file://$E/fermeture/deps/gomod/pkg/mod/cache/download" GOMODCACHE="$W/mod" GOCACHE="$W/cache" go "$@")
}
releve() { # cas, dossier du binaire, réglage de Syft
  local s=$W/$1.json
  unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" SYFT_CHECK_FOR_APP_UPDATE=false ${3:+"$3"} "$SYFT" scan "dir:$2" -q -o json > "$s"
  echo "$1 | go : $("$G/go" version -m "$2/caddy" | awk -F'\t' -v m="$M" '($2 == "mod" || $2 == "dep") && $3 == m {print $2, $4} $2 == "=>" {print "=>", $3, $4}' | paste -sd' ') | syft : $(jq -r --arg m "$M" '[.artifacts[] | select((.name | test("caddy")) or (.version == "UNKNOWN")) | "\(.name) \(.version) \(.purl)"] | join(" ; ")' "$s") | témoin chi : $(jq -r '[.artifacts[] | select(.name == "github.com/go-chi/chi/v5") | .version] | join(",")' "$s")"
}
X="-X $M.CustomVersion=$V"
cp "$C/21/caddy-b1/extrait/caddy" "$W/v0/caddy"
releve V0 "$W/v0"
releve V1 "$W/v0" SYFT_GOLANG_MAIN_MODULE_VERSION_FROM_CONTENTS=true
go_ "$W/src" build -mod=readonly -tags nobadger,nomysql,nopgx -buildvcs=false -ldflags "-s -w -buildid= $X" -o "$W/v2/caddy" ./cmd/caddy; echo "V2 compilation : code $?"
releve V2 "$W/v2"
go_ "$W/src" build -mod=readonly -tags nobadger,nomysql,nopgx -buildvcs=false -ldflags "-s -w -buildid= $X -X main.version=$V" -o "$W/v3/caddy" ./cmd/caddy; echo "V3 compilation : code $?"
releve V3 "$W/v3"
cp "$W/src/cmd/caddy/main.go" "$W/enveloppe/main.go"; cp "$W/src/go.sum" "$W/enveloppe/go.sum"
# go.mod de l'enveloppe : exigences de caddy, plus caddy lui-même à sa version, remplacé par les sources du commit
sed -e 's#^module .*#module caddy#' "$W/src/go.mod" > "$W/enveloppe/go.mod"
go_ "$W/enveloppe" mod edit -require="$M@$V" -replace="$M@$V=../src"
go_ "$W/enveloppe" build -mod=mod -tags nobadger,nomysql,nopgx -trimpath -buildvcs=false -ldflags "-s -w -buildid=" -o "$W/v4/caddy" . 2>&1 | tail -3 | cut -c1-300
releve V4 "$W/v4"
for c in v0 v2 v3 v4; do echo "$c : caddy version → $(unshare -rn env -i HOME="$W/maison" "$W/$c/caddy" version)"; done
chmod -R u+w "$W/mod"; find "$HOME/.cache/supply-chain-poc/21/caddy-vs" -delete
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
