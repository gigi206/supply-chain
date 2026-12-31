# Brique 22 : recette de valkey (C), reçue par la tâche commune construire-image. Le code n'est jamais modifié.
# Une seule étape, sources montées : BuildKit recopie l'image de build à chaque étape, et sa place est bornée à 4096 Mo.
# SOURCE_DATE_EPOCH : lu par src/mkreleasehdr.sh, qui inscrirait sinon le nom de la machine et l'heure dans le programme.
# JEMALLOC_CONFIGURE_OPTS : valeurs que jemalloc mesurerait sinon sur la machine de construction (processeur, pages).
# Sans TLS, ni systemd, ni zstd, ni RDMA. Lien dynamique (valkey charge des modules) : la glibc vient de l'image de build.
# Fiches Debian de libc6 et libgcc-s1 dans /var/lib/dpkg/status.d : sans elles, le scan ne voit pas la glibc livrée dans l'image.
# Aucune forme $(...) ici : Tekton et Kubernetes pourraient la remplacer.
FROM builder AS build
ARG VERSION
ARG SOURCE_DATE_EPOCH
RUN --network=none --mount=type=bind,target=/src,rw set -eu; umask 022; cd /src; \
    test -n "${SOURCE_DATE_EPOCH}"; grep -qxF "#define VALKEY_VERSION \"${VERSION:?}\"" src/version.h; \
    export SOURCE_DATE_EPOCH LC_ALL=C JEMALLOC_CONFIGURE_OPTS="--with-lg-vaddr=48 --with-lg-page=12 --with-lg-hugepage=21"; \
    make -C src -j2 MALLOC=jemalloc BUILD_TLS=no BUILD_RDMA=no BUILD_ZSTD=no USE_SYSTEMD=no valkey-server valkey-cli; \
    l=/usr/lib/x86_64-linux-gnu; mkdir -p /out/usr/bin /out/lib64 /out$l /out/usr/share/licenses/valkey /out/data; \
    install -s -m 0755 src/valkey-server src/valkey-cli /out/usr/bin/; \
    install -m 0755 $l/libc.so.6 $l/libm.so.6 $l/libgcc_s.so.1 /out$l/; install -m 0755 $l/ld-linux-x86-64.so.2 /out/lib64/; \
    install -m 0644 COPYING LICENSES/* /out/usr/share/licenses/valkey/; \
    mkdir -p /out/var/lib/dpkg/status.d /out/etc; install -m 0644 /etc/os-release /out/etc/os-release; \
    for p in libc6 libgcc-s1; do dpkg-query -s "$p" > "/out/var/lib/dpkg/status.d/$p"; done; \
    chown 65532:65532 /out/data

FROM scratch
COPY --from=build /out/ /
WORKDIR /data
USER 65532:65532
ENTRYPOINT ["/usr/bin/valkey-server"]
