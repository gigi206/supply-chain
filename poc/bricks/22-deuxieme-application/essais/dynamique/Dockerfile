# Brique 22, T-5 : recette d'essai en C, lien dynamique, glibc de l'image de build. Image finale vide (scratch).
FROM builder AS build
ARG VERSION
WORKDIR /src
COPY . .
RUN --network=none mkdir /out && gcc -O2 -DVERSION="\"${VERSION:?}\"" -o /out/essai essai.c

FROM scratch
COPY --from=build /out/essai /essai
COPY --from=build /usr/lib/x86_64-linux-gnu/libc.so.6 /usr/lib/x86_64-linux-gnu/libc.so.6
COPY --from=build /usr/lib/x86_64-linux-gnu/ld-linux-x86-64.so.2 /lib64/ld-linux-x86-64.so.2
USER 65532:65532
ENTRYPOINT ["/essai"]
