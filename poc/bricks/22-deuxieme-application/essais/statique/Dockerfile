# Brique 22, T-5 : recette d'essai en C, lien statique. Image finale vide (scratch).
FROM builder AS build
ARG VERSION
WORKDIR /src
COPY . .
RUN --network=none mkdir /out && gcc -O2 -static -DVERSION="\"${VERSION:?}\"" -o /out/essai essai.c

FROM scratch
COPY --from=build /out/essai /essai
USER 65532:65532
ENTRYPOINT ["/essai"]
