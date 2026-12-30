#!/usr/bin/env bash
# Mesure N-6 : ce que contiennent les deux binaires en Go 1.26.12 pour les six entrées de chi (et, pour mémoire, les cinq de Go que 1.26.12 corrige).
# Des faits, aucun énoncé : l'ADR 0004 réserve les VEX au propriétaire. Lecture seule, hors réseau ; les binaires ne sont jamais exécutés. Méthode et
# listes de symboles de renouvellement-vex/mesurer.sh ; témoin : le binaire en service (56f3cd7d) et un programme jetable qui lie middleware.
# Le binaire du deb 1.0.0-5 n'existe pas encore : celui-ci est la prédiction de banc.sh. Usage : bash <ce fichier> <journal neuf>
set -uo pipefail; export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain; F=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/reference
B3=$HOME/.cache/supply-chain-poc/w/b03/canon GO=$(mise -C "$PR" which go); L=$HOME/.cache/supply-chain-poc/08/travail/buildkit/app-layout/blobs/sha256
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/mesure.XXXXXX"); trap 'chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"' EXIT; N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }; pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }
extraire() { local l; mkdir "$3"; for l in $(jq -r '.layers[].digest | sub("sha256:"; "")' "$1/$2"); do [ "$(sha "$1/$l")" = "$l" ] && tar -xf "$1/$l" -C "$3"; done; }
{
echo "# mesurer-vex.sh, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"; I=$(pred image)
attendu "manifeste de l'image neuve" "$(sha "$F/app-layout/blobs/sha256/$I")" "$I"; extraire "$F/app-layout/blobs/sha256" "$I" "$W/neuve"; extraire "$L" f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 "$W/service"
attendu "binaire tiré de l'image neuve" "$(sha "$W/neuve/sample-app")" "$(pred binaire_image)"; attendu "binaire prédit du deb" "$(sha "$F/sample-app-deb")" "$(pred binaire_du_deb)"
attendu "binaire en service" "$(sha "$W/service/sample-app" | cut -c1-16)" 56f3cd7d256562be
mkdir "$W/t"; printf 'module t\ngo 1.23\nrequire github.com/go-chi/chi/v5 v5.2.3\n' > "$W/t/go.mod"; cp "$B3/source/go.sum" "$W/t/"
printf 'package main\nimport ("net/http"; "github.com/go-chi/chi/v5"; "github.com/go-chi/chi/v5/middleware")\nfunc main() { r := chi.NewRouter(); r.Use(middleware.RealIP, middleware.RedirectSlashes); _ = http.ListenAndServe(":0", r) }\n' > "$W/t/main.go"
(cd "$W/t" && unshare -rn env GOTOOLCHAIN=local GOFLAGS=-mod=mod GOSUMDB=off GOPROXY="file://$B3/deps/deps/gomod/pkg/mod/cache/download" GOMODCACHE="$W/m" GOCACHE="$W/c" CGO_ENABLED=0 "$GO" build -trimpath -ldflags '-s -w' -o "$W/temoin" .) > "$W/t.log" 2>&1 || tail -3 "$W/t.log"
lie() { grep -c -x -F -e "$1" "$W/s" || true; }
voir() { # libellé binaire attendu-middleware
  echo "## $1 : $("$GO" version "$2" | awk '{print $2}'), sha256 $(sha "$2" | cut -c1-16)…"; strings -n 4 "$2" > "$W/s"
  attendu "témoins liés : net/http.(*Server).Serve, chi.(*Mux).ServeHTTP, chi.NewRouter" "$(lie 'net/http.(*Server).Serve') $(lie 'github.com/go-chi/chi/v5.(*Mux).ServeHTTP') $(lie 'github.com/go-chi/chi/v5.NewRouter')" "1 1 1"
  attendu "chaînes du paquet chi/v5/middleware (chemin ou symbole)" "$(grep -q -E 'chi/v5(@v[^/ ]*)?/middleware' "$W/s" && echo présentes || echo aucune)" "$3"
  [ "$3" = aucune ] || return 0
  attendu "RealIP, RedirectSlashes, ClientIPFromXFF, GetClientIP, SupressNotFound" "$(grep -c -E 'RealIP|RedirectSlashes|ClientIPFromXFF|GetClientIP|SupressNotFound' "$W/s" || true)" 0; }
voir "témoin positif, programme jetable" "$W/temoin" présentes; voir "image en service" "$W/service/sample-app" aucune; voir "image neuve" "$W/neuve/sample-app" aucune; voir "deb, binaire prédit" "$F/sample-app-deb" aucune
"$GO" version -m "$W/neuve/sample-app" | grep -E 'dep|path' | sed 's/^/     /'
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
