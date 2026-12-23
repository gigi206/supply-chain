# Image de prefetch pour closure (cadrage-image-prefetch.md) : banc sur l'hôte, jamais publiée, jamais signée. Même forme
# que poc/bricks/03-deps-closure/Dockerfile.prefetch : aucune image de base, aucun réseau pendant la construction.
#   - clôture nix de nodejs_22, gitMinimal, python313 et cacert, busybox statique : flake.lock de ce dossier, propre à l'image ;
#   - Go 1.27.5 (golang.org/toolchain, contrôlé face à sum.golang.org) ; closure, compilé par ce même Go.
# CLOSURE_NPM_CLI : dans ce nixpkgs, bin/node est un lien vers nodejs-slim, sans npm à côté ; closure lit ce chemin.
# python3 sert au contrôle du verrou npm de la tâche, pas à closure. Contexte et arguments : banc/image_prefetch.sh.
ARG PYTHON
ARG GIT
ARG NODE

FROM scratch AS racine
COPY busybox /bin/busybox
RUN ["/bin/busybox", "--install", "-s", "/bin"]
RUN --network=none mkdir -m 1777 /tmp

FROM scratch AS outils
ARG PYTHON
ARG GIT
ARG NODE
COPY --from=racine /bin /bin
COPY --from=racine /tmp /tmp
COPY nix /nix
COPY go /usr/local/go
COPY ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY closure /usr/local/bin/closure
ENV PATH=/usr/local/bin:/usr/local/go/bin:${NODE}/bin:${GIT}/bin:${PYTHON}/bin:/bin \
    HOME=/tmp \
    SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt \
    CLOSURE_GIT=${GIT}/bin/git \
    CLOSURE_NPM_CLI=${NODE}/lib/node_modules/npm/bin/npm-cli.js \
    GOTOOLCHAIN=local \
    CGO_ENABLED=0
USER 65532:65532

# Versions, hors réseau (cible « essai »). closure sans argument sort en 64.
FROM outils AS essai
ARG NODE
RUN --network=none go version && node --version && node ${NODE}/lib/node_modules/npm/bin/npm-cli.js --version \
 && git --version && python3 --version && { closure 2>/dev/null; [ $? = 64 ]; } && echo "closure : usage, code 64"
