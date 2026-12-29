#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I3 : image de build de la voie D en Go 1.26.12, poussée dans Zot sous une étiquette NEUVE (go1.26.12).
# SUR ACCORD NOMMÉ (ACCORD='<réponse>', recopiée au journal). Lit, sans l'afficher, le mot de passe du compte poc-ecriture.
# Copie de 07c/pousser-builder.sh : assemblage deux fois sur un registre jetable local, digest exigé = predits.tsv, puis layout OCI et
# crane push avec vérification TLS. Rien n'est poussé si un contrôle a échoué. 8c11e856 (Go 1.26.11) reste : caddy en dépend. Il est
# cherché par DIGEST : depuis le rejeu du 01/12, voie-d.sh l'a poussé sous « a » et « b », pas sous « go1.26.11 » (étiquette de la 07c).
# Toutes les étiquettes présentes avant doivent garder leur digest après.
# Répétition (REPETITION=1) : cible Z_REP sur 127.0.0.1 seulement, faux mot de passe donné par MDP_REP ; TLS non exercé.
# Usage (racine du dépôt) : ACCORD='…' bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=${1:?journal}; : "${ACCORD:?accord du propriétaire requis (écriture dans Zot)}"
h=$(cd "$(dirname "$0")" && pwd); racine=$(git -C "$h" rev-parse --show-toplevel); PR=/home/gigi/Documents/git/github/gigi206/supply-chain
V=1.26.12 B=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12 W=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/pousser-builder
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
O=$HOME/.cache/supply-chain-poc/outils BUSYBOX=$HOME/.cache/supply-chain-poc/outils/busybox/bin/busybox R=127.0.0.1:5078
GR=$B/telecharge/gomodcache/golang.org/toolchain@v0.0.1-go$V.linux-amd64
ATT=sha256:$(awk -F'\t' '$1 == "image_de_build" {print $2}' "${PREDITS:-$h/predits.tsv}")
ANCIEN=sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7
HOTE=192.168.161.13:5000 MDP=$HOME/.cache/supply-chain-poc/08/secrets/zot-poc-ecriture.password ins=()
export SSL_CERT_FILE=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
if [ "${REPETITION:-}" = 1 ]; then
  HOTE=${Z_REP:?} MDP=${MDP_REP:?} ins=(--insecure); case $HOTE in 127.0.0.1:*) ;; *) echo "répétition : 127.0.0.1 seulement"; exit 1 ;; esac
elif [ -n "${PREDITS:-}" ]; then echo "PREDITS : répétition seulement"; exit 1; fi
Z=$HOTE/plateforme/builder-go-voie-d
CR=$(mise -C "$PR" which crane) ZO=$(mise -C "$PR" which zot)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
pid=; fin() { [ -z "$pid" ] || kill "$pid" 2>/dev/null; rm -r -f -- "${W:?}/docker"; }; trap fin EXIT
mkdir -p "$W/zot/data" "$W/vide"
anon() { env DOCKER_CONFIG="$W/vide" "$CR" "$@"; }
{
echo "# image de build Go $V vers $Z, $(date -u +%FT%TZ), $(git -C "$racine" rev-parse --short=8 HEAD)${REPETITION:+, RÉPÉTITION}"
echo "accord du propriétaire (verbatim) : « $ACCORD »"
umask 022
jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5078"' "$racine/poc/bricks/03-deps-closure/zot-config.json" > "$W/zot/config.json"
"$ZO" serve "$W/zot/config.json" > "$W/zot/log" 2>&1 & pid=$!
for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" >/dev/null 2>&1 && break; sleep 1; done
for i in a b; do
  q=$W/$i; r=$q/racine; mkdir -p "$r/bin" "$r/usr/local" "$r/tmp"; install -m 0755 "$BUSYBOX" "$r/bin/busybox"
  for a in $("$BUSYBOX" --list); do [ "$a" = busybox ] || ln -s busybox "$r/bin/$a"; done
  cp -a "$GR" "$r/usr/local/go"; chmod -R u+w "$r/usr/local/go"; chmod 1777 "$r/tmp"
  tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 --owner=0 --group=0 \
    --numeric-owner -C "$r" -cf "$q/couche.tar" bin tmp usr
  "$CR" append --insecure --oci-empty-base -f "$q/couche.tar" -t "$R/builder:$i" >/dev/null 2>"$W/err" || cat "$W/err"
  "$CR" mutate --insecure "$R/builder:$i" --set-platform linux/amd64 -t "$R/builder:$i" -e PATH=/usr/local/go/bin:/bin -e HOME=/tmp \
    -e CGO_ENABLED=0 -e GOTOOLCHAIN=local -e GOFLAGS=-mod=readonly -e GOSUMDB=off >/dev/null 2>"$W/err" || cat "$W/err"
  attendu "assemblage $i = digest prédit" "$("$CR" digest --insecure "$R/builder:$i")" "$ATT"
  chmod -R u+w "$q"; rm -r -f --one-file-system -- "${q:?}"
done
echo "## $Z"
tags=$(anon ls "${ins[@]}" "$Z" 2>"$W/err") || cat "$W/err"
attendu "étiquette go$V absente avant" "$(grep -cx "go$V" <<< "$tags")" 0
attendu "image de build de Go 1.26.11 présente, par digest" "$(anon digest "${ins[@]}" "$Z@$ANCIEN" 2>/dev/null || echo absente)" "$ANCIEN"
etat() { local t; for t in $(anon ls "${ins[@]}" "$Z" 2>/dev/null | sort); do [ "$t" = "go$V" ] || echo "$t=$(anon digest "${ins[@]}" "$Z:$t" 2>/dev/null | cut -c8-19)"; done | paste -sd" "; }
avant=$(etat); echo "étiquettes avant : $avant"
if [ "$KO" = 0 ]; then
  (umask 077 && mkdir -p "$W/docker" && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$HOTE" "$(printf '%s:%s' poc-ecriture "$(cat "$MDP")" | base64 -w0)" > "$W/docker/config.json")
  "$CR" pull --insecure --format=oci "$R/builder@$ATT" "$W/layout" > "$W/err" 2>&1 || cat "$W/err"
  DOCKER_CONFIG=$W/docker "$CR" push "${ins[@]}" "$W/layout" "$Z:go$V" > "$W/err" 2>&1; c=$?
  rm -r -f -- "${W:?}/docker"; [ $c = 0 ] || tail -2 "$W/err"
  attendu "poussée" "$c" 0
  attendu "relue en anonyme par étiquette" "$(anon digest "${ins[@]}" "$Z:go$V" 2>&1)" "$ATT"
  attendu "couche relue = couche assemblée" "$(anon manifest "${ins[@]}" "$Z@$ATT" | jq -r '.layers[0].digest')" "$("$CR" manifest --insecure "$R/builder@$ATT" | jq -r '.layers[0].digest')"
  attendu "autres étiquettes inchangées" "$(etat)" "$avant"
  attendu "image de build de Go 1.26.11 toujours là" "$(anon digest "${ins[@]}" "$Z@$ANCIEN" 2>/dev/null || echo absente)" "$ANCIEN"
else echo "RIEN POUSSÉ : écart avant la poussée"; fi
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
fin; pid=; chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' "$J"
