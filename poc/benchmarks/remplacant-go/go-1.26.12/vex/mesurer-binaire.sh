#!/usr/bin/env bash
# Mesure citée par les énoncés VEX de 96f729be (V-1, V-2) : paquets, fichiers et fonctions de chi dans le binaire /sample-app de l'image.
# Critères de 07c-reconstruction-go/vex-binaire.sh, §4. Lecture seule, hors réseau ; le binaire n'est jamais exécuté.
# Usage : bash <ce fichier> <journal neuf>
set -uo pipefail; export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")/.." && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain; R=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12
B3=$HOME/.cache/supply-chain-poc/w/b03/canon; Z=$B3/deps/deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.zip; GO=$(mise -C "$PR" which go)
W=$(mktemp -d "$R/vex-mesure.XXXXXX"); trap 'chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"' EXIT; N=0 KO=0
att() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }; pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }
criteres() { # binaire → une ligne « clé valeur » par critère
  strings -n 4 "$1" > "$W/s"; local m
  echo "témoins $(grep -c -x -F 'github.com/go-chi/chi/v5.(*Mux).ServeHTTP' "$W/s") $(grep -c -x -F 'github.com/go-chi/chi/v5.(*Mux).routeHTTP' "$W/s") $(grep -c -x -F 'net/http.(*Server).Serve' "$W/s")"
  echo "paquets $(grep -v '@' "$W/s" | sed -n 's#^\(github.com/go-chi/[^.(]*\)[.(].*#\1#p' | sort -u | paste -sd,)"
  echo "fichiers $(grep -o 'github.com/go-chi/chi/v5@v5[^ ]*\.go' "$W/s" | sort -u | sed 's#^github.com/go-chi/chi/v5@v5.2.3/##' | paste -sd,)"
  echo "chemin_ou_symbole_middleware $(grep -c -E 'chi/v5(@v[^/ ]*)?/middleware' "$W/s")"
  echo "mot_middleware_hors_middlewares $(sed 's/[Mm]iddlewares//g' "$W/s" | grep -ci middleware)"
  for m in RealIP RedirectSlashes ClientIPFromXFF GetClientIP; do echo "$m $(grep -c "$m" "$W/s")"; done; }
{
echo "# mesurer-binaire.sh, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"
I=$(pred image) L=$R/reference/app-layout/blobs/sha256; mkdir "$W/fs" "$W/chi" "$W/t"
att "manifeste de l'image" "$(sha "$L/$I")" "$I"
for l in $(jq -r '.layers[].digest[7:]' "$L/$I"); do att "couche ${l:0:16}" "$(sha "$L/$l")" "$l"; tar -xf "$L/$l" -C "$W/fs"; done
att "point d'entrée" "$(jq -c .config.Entrypoint "$L/$(jq -r '.config.digest[7:]' "$L/$I")")" '["/sample-app"]'
att "binaire /sample-app" "$(sha "$W/fs/sample-app")" "$(pred binaire_image)"
echo "## modules liés (go version -m)"; "$GO" version -m "$W/fs/sample-app" | sed "s#$W/##; s/^/     /"
att "Go du binaire" "$("$GO" version "$W/fs/sample-app" | awk '{print $2}')" go1.26.12
echo "## V-1, binaire de l'image"; criteres "$W/fs/sample-app" | tee "$W/c" | sed 's/^/     /'; c() { sed -n "s/^$1 //p" "$W/c"; }
att "témoins liés : chi.(*Mux).ServeHTTP, chi.(*Mux).routeHTTP, net/http.(*Server).Serve" "$(c témoins)" "1 1 1"
att "paquets de chi liés" "$(c paquets)" github.com/go-chi/chi/v5
att "fichiers sources de chi" "$(c fichiers)" chain.go,chi.go,context.go,mux.go,path_value.go,pattern.go,tree.go
att "chemin ou symbole chi/v5/middleware" "$(c chemin_ou_symbole_middleware)" 0; att "« middleware » hors de « middlewares »" "$(c mot_middleware_hors_middlewares)" 0
for m in RealIP RedirectSlashes ClientIPFromXFF GetClientIP; do att "$m, toutes les chaînes" "$(c $m)" 0; done
echo "## V-1, programme témoin qui lie middleware"; printf 'module t\ngo 1.23\nrequire github.com/go-chi/chi/v5 v5.2.3\n' > "$W/t/go.mod"; cp "$B3/source/go.sum" "$W/t/"
printf 'package main\nimport ("net/http"; "github.com/go-chi/chi/v5"; "github.com/go-chi/chi/v5/middleware")\nfunc main() { r := chi.NewRouter(); r.Use(middleware.RealIP, middleware.RedirectSlashes); _ = http.ListenAndServe(":0", r) }\n' > "$W/t/main.go"
(cd "$W/t" && unshare -rn env GOTOOLCHAIN=local GOFLAGS=-mod=mod GOSUMDB=off GOPROXY="file://$B3/deps/deps/gomod/pkg/mod/cache/download" GOMODCACHE="$W/m" GOCACHE="$W/g" CGO_ENABLED=0 "$GO" build -trimpath -ldflags '-s -w' -o "$W/temoin" .) > "$W/t.log" 2>&1 || tail -3 "$W/t.log"
criteres "$W/temoin" | tee "$W/c" | sed 's/^/     /'
att "témoin : paquets de chi liés" "$(c paquets)" github.com/go-chi/chi/v5,github.com/go-chi/chi/v5/middleware
att "témoin : chemin ou symbole, RealIP, RedirectSlashes, tous vus" "$([ "$(c chemin_ou_symbole_middleware)" -gt 0 ] && [ "$(c RealIP)" -gt 0 ] && [ "$(c RedirectSlashes)" -gt 0 ] && echo oui || echo non)" oui
echo "## V-2, source de chi 5.2.3 (archive du module) et de sample-app"; unzip -q "$Z" -d "$W/chi"; cd "$W/chi/github.com/go-chi/chi/v5@v5.2.3" || exit 1
att "somme h1 de l'archive = go.sum" "$(cat "${Z%.zip}.ziphash")" "$(awk '$1 == "github.com/go-chi/chi/v5" && $2 == "v5.2.3" {print $3}' "$B3/source/go.sum")"
for m in RealIP RedirectSlashes ClientIPFromXFF GetClientIP; do echo "     $m : $(grep -rl --include='*.go' "$m" . | sort | paste -sd' ')"; done
att "RealIP, RedirectSlashes : fichiers qui les définissent" "$(grep -rlE --include='*.go' '^func (RealIP|RedirectSlashes)\(' . | sort | paste -sd' ')" "./middleware/realip.go ./middleware/strip.go"
att "ClientIPFromXFF, GetClientIP : fichiers qui les citent" "$(grep -rlE --include='*.go' 'ClientIPFromXFF|GetClientIP' . | wc -l)" 0
att "paquets de chi importés par sample-app" "$(grep -ho '"github.com/go-chi/[^"]*"' "$B3/source/main.go" | sort -u | paste -sd,)" '"github.com/go-chi/chi/v5"'
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; tail -1 "$J" | grep -q ' contrôles, 0 écart(s)'
