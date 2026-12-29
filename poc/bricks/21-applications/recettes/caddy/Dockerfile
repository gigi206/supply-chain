# caddy : binaire compilé sans réseau dans l'image de build de la plateforme (contexte nommé « builder », épinglé par digest),
# fermeture montée en lecture seule (contexte nommé « deps »), image finale minimale. Écrite pour la brique 21 : l'amont n'a pas
# de Dockerfile dans son dépôt. Étiquettes de compilation de l'amont (.goreleaser.yml) ; version par CustomVersion, prévue par
# l'amont (caddy.go) : ses sources ne sont pas modifiées. VERSION est donnée par la pipeline signée.
# Pas de -trimpath, et main.version en plus : Go n'inscrit -ldflags dans le binaire que sans -trimpath, et Syft y lit la version par
# main.version (variable absente de caddy : l'éditeur de liens l'ignore, seule l'option inscrite compte ; vu avec Syft 1.38.0).
# Sans cela, caddy est « UNKNOWN » dans le SBOM et aucun avis le visant n'est vu (resultats/caddy-grype.log). Les
# chemins inscrits sont ceux de l'image de build (/src, /tmp/mod, /usr/local/go) : fixes, donc sans effet sur la reproductibilité.
FROM builder AS build
ARG VERSION
WORKDIR /src
COPY . .
RUN --network=none --mount=type=bind,from=deps,target=/deps \
    GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download GOMODCACHE=/tmp/mod GOCACHE=/tmp/cache \
    go build -tags nobadger,nomysql,nopgx -buildvcs=false \
    -ldflags "-s -w -buildid= -X github.com/caddyserver/caddy/v2.CustomVersion=${VERSION:?} -X main.version=${VERSION:?}" -o /out/caddy ./cmd/caddy

FROM scratch
COPY --from=build /out/caddy /caddy
USER 65532:65532
ENTRYPOINT ["/caddy"]
