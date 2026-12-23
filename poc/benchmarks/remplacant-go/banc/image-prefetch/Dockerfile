# Essai d'image de prefetch pour closure (cadrage-image-prefetch.md) : banc sur l'hôte, jamais publiée, jamais signée. Même forme
# que poc/bricks/03-deps-closure/Dockerfile.prefetch : aucune image de base, aucun réseau pendant la construction.
#   - clôture nix de nodejs_22, gitMinimal, python313 et cacert (nixpkgs épinglé du banc B) ; busybox statique ;
#   - Go 1.27.3 (golang.org/toolchain, contrôlé face à sum.golang.org) ; closure, compilé par ce même Go.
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
    GOTOOLCHAIN=local \
    CGO_ENABLED=0
USER 65532:65532

# Versions, hors réseau (cible « essai »). closure sans argument sort en 64.
FROM outils AS essai
ARG NODE
RUN --network=none go version && node --version && node ${NODE}/lib/node_modules/npm/bin/npm-cli.js --version \
 && git --version && python3 --version && { closure 2>/dev/null; [ $? = 64 ]; } && echo "closure : usage, code 64"
