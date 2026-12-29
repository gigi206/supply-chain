#!/usr/bin/env bash
# Mesure, sur les deux binaires livrés, les symboles cités par les six entrées neuves. Lecture seule, copies locales, aucun réseau.
# Les binaires ne sont jamais exécutés. La recherche porte sur la table des noms de fonctions, qui contient aussi les fonctions inlinées.
set -uo pipefail; export LC_ALL=C
P=${P:-$HOME/Documents/git/github/gigi206/supply-chain}; C=$HOME/.cache/supply-chain-poc
ici=$(cd "$(dirname "$0")" && pwd); W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/vex-mesure.XXXXXX"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
GO=$(mise -C "$P" which go); n=0; ko=0
att() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=$((ko+1)); fi; }
echo "# mesurer.sh, $(date -u +%FT%TZ)"
mkdir "$W/img" "$W/deb" "$W/outil"
L=$C/08/travail/buildkit/app-layout/blobs/sha256; M=$L/f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
att "manifeste de l'image" "$(sha256sum < "$M" | cut -c1-8)" f5e6bcb0
for l in $(jq -r '.layers[].digest | sub("sha256:"; "")' "$M"); do att "couche $l" "$(sha256sum < "$L/$l" | cut -c1-64)" "$l"; tar -xf "$L/$l" -C "$W/img"; done
F=$C/07d/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb
att "fichier deb" "$(sha256sum < "$F" | cut -c1-64)" b87f58bde5308977bc4ef4f3aebd05c9ab14cfa4626fe2b3ecd669a6acd347cf
dpkg-deb -x "$F" "$W/deb"
att "binaire de l'image" "$(sha256sum < "$W/img/sample-app" | cut -c1-64)" 56f3cd7d256562bef660f596de462af4105462356858b11f71cd04761c13b5c2
att "binaire du deb" "$(sha256sum < "$W/deb/usr/bin/sample-app" | cut -c1-64)" ce1a65029261632b1c816b467159e3a11a9f313f0373ef82133cb0f3f271ed24
cp "$ici/outil/main.go" "$ici/outil/go.mod" "$W/outil/"; (cd "$W/outil" && GOTOOLCHAIN=local GOPROXY=off GOFLAGS=-mod=mod GOCACHE=$W/c "$GO" build -o ../appels .) || ko=$((ko+1))
for x in img/sample-app deb/usr/bin/sample-app; do
  echo "## $x : $("$GO" version "$W/$x" | awk '{print $2}')"; strings -n 4 "$W/$x" > "$W/c.txt"
  lie() { grep -c -x -F -e "$1" "$W/c.txt" || true; }
  att "témoin lié : net/http.(*Server).Serve" "$(lie 'net/http.(*Server).Serve')" 1
  att "témoin lié : chi.(*Mux).ServeHTTP" "$(lie 'github.com/go-chi/chi/v5.(*Mux).ServeHTTP')" 1
  att "témoin inliné mais nommé : chi.NewRouter" "$(lie 'github.com/go-chi/chi/v5.NewRouter')" 1
  while IFS='|' read -r id att_n p s; do t=0; for f in $s; do t=$((t + $(lie "$p.$f"))); done; att "$id, $p : symboles listés présents" "$t" "$att_n"; done <<'T'
GO-2026-6824|0|github.com/go-chi/chi/v5/middleware|SupressNotFound
GO-2026-7037|0|mime/multipart|(*Part).FileName (*Part).FormName (*Part).parseContentDisposition (*Reader).ReadForm
GO-2026-7037|0|net/http|(*Request).FormFile (*Request).FormValue (*Request).MultipartReader (*Request).ParseForm (*Request).ParseMultipartForm (*Request).PostFormValue (*Request).multipartReader parsePostForm
GO-2026-7037|0|net/http/httputil|(*ReverseProxy).ServeHTTP (*ReverseProxy).flushInterval
GO-2026-7039|0|mime/multipart|(*Part).FileName (*Part).FormName (*Part).parseContentDisposition (*Reader).ReadForm
GO-2026-7049|0|net/http|(*Client).CloseIdleConnections (*Client).Do (*Client).Get (*Client).Head (*Client).Post (*Client).PostForm (*ClientConn).Close (*ClientConn).RoundTrip Get Head Post PostForm (*Transport).CloseIdleConnections (*Transport).NewClientConn (*Transport).RoundTrip (*Transport).dialConn (*http1ClientConn).Close (*http1ClientConn).RoundTrip (*persistConn).addTLS
GO-2026-7051|0|net/http|(*Request).write http2authorityAddr idnaASCII
GO-2026-7051|0|net/http/internal/httpcommon|EncodeHeaders
GO-2026-7052|3|net/http|(*http2responseWriterState).declareTrailer (*http2responseWriterState).promoteUndeclaredTrailers (*http2responseWriterState).writeChunk
GO-2026-7052|0|net/http/httputil|(*ReverseProxy).ServeHTTP
T
  att "chaîne « SupressNotFound » (toutes les chaînes)" "$(grep -c SupressNotFound "$W/c.txt" || true)" 0
  att "chemin ou symbole chi/v5…/middleware (toutes les chaînes)" "$(grep -c -E 'chi/v5(@v[^/ ]*)?/middleware' "$W/c.txt" || true)" 0
  att "GO-2026-7051 : code IDNA embarqué lié (vendor/…/idna.(*Profile).process)" "$(lie 'vendor/golang.org/x/net/idna.(*Profile).process')" 1
  echo "appelants directs, indicatif (ni appels indirects, ni fonctions inlinées) :"; "$W/appels" "$W/$x" 'net/idna.(*Profile).process' 'httpproxy.idnaASCII' 'promoteUndeclaredTrailers' | grep -v -E '^(##|fonctions|appels)' | sed 's/^/  /'
done
echo "## bilan : $n contrôles, $ko écart(s)"; [ "$ko" = 0 ]
