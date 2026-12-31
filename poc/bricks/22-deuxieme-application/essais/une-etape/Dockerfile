# Brique 22, T-8 : même programme que statique, sources montées au lieu d'être copiées, une seule étape. Image finale vide (scratch).
FROM builder AS build
ARG VERSION
RUN --network=none --mount=type=bind,target=/src,rw mkdir /out && cd /src && gcc -O2 -static -DVERSION="\"${VERSION:?}\"" -o /out/essai essai.c

FROM scratch
COPY --from=build /out/essai /essai
USER 65532:65532
ENTRYPOINT ["/essai"]
