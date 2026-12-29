# caddy : binaire compilé sans réseau dans l'image de build de la plateforme (contexte nommé « builder », épinglé par digest),
# fermeture montée en lecture seule (contexte nommé « deps »), image finale minimale. Écrite pour la brique 21 : l'amont n'a pas
# de Dockerfile dans son dépôt. Étiquettes de compilation de l'amont (.goreleaser.yml) ; version par CustomVersion, prévue par
# l'amont (caddy.go) : ses sources ne sont pas modifiées. VERSION est donnée par la pipeline signée.
FROM builder AS build
ARG VERSION
WORKDIR /src
COPY . .
RUN --network=none --mount=type=bind,from=deps,target=/deps \
    GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download GOMODCACHE=/tmp/mod GOCACHE=/tmp/cache \
    go build -tags nobadger,nomysql,nopgx -trimpath -buildvcs=false \
    -ldflags "-s -w -buildid= -X github.com/caddyserver/caddy/v2.CustomVersion=${VERSION:?}" -o /out/caddy ./cmd/caddy

FROM scratch
COPY --from=build /out/caddy /caddy
USER 65532:65532
ENTRYPOINT ["/caddy"]
