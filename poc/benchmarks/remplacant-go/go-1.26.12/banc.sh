#!/usr/bin/env bash
# Passage à Go 1.26.12 : banc de l'hôte, hors réseau et hors VM. Construit sample-app avec deux versions de Go :
#   témoin : ses valeurs connues (connus.tsv) doivent être redonnées, sinon rien n'est cru ;
#   cible  : digests PRÉDITS de l'image, de l'image de build de la voie D et du binaire du deb ; si la cible est elle-même
#            connue (répétition), ses valeurs sont exigées aussi.
# Méthodes : bench.sh de la brique 04, inchangé ; assemblage de voie-d.sh (racine_builder, tar_det, crane) recopié de
# 07c/predire-builder.sh ; debian/rules de la 07d pour le binaire du deb. Lecture seule de ~/.cache/supply-chain-poc.
# Rien dans le vrai Zot : registre jetable sur 127.0.0.1:5078. Dossier de travail effacé à la fin (GARDER=1 : gardé).
# Usage (racine du dépôt) : bash <ce fichier> <témoin> <cible> <journal>     [MODCACHE_CIBLE=<cache des modules de la cible>]
set -uo pipefail
export LC_ALL=C
VT=$1 VC=$2 J=$3
h=$(cd "$(dirname "$0")" && pwd); racine=$(git -C "$h" rev-parse --show-toplevel)
PR=/home/gigi/Documents/git/github/gigi206/supply-chain; [ -d "$PR/poc" ] || { echo "principale absente"; exit 1; }
W=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/banc-$VT-$VC
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
O=$HOME/.cache/supply-chain-poc/outils
MC=${MODCACHE_CIBLE:-$O/gomodcache}
B03=$HOME/.cache/supply-chain-poc/w/b03
ORIG=$HOME/.cache/supply-chain-poc/07d/deb-go-4/lintian/src/sample-app_1.0.0.orig.tar.gz
BASE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/tri-avis/db
BUSYBOX=$O/busybox/bin/busybox bkn=$O/buildkit-nix/bin R=127.0.0.1:5078
outil() { mise -C "$PR" which "$1"; }
CRANE=$(outil crane) ZOT=$(outil zot) GRYPE=$(outil grype) RK=$(outil rootlesskit) GOM=$(outil go)
for x in "$CRANE" "$ZOT" "$GRYPE" "$RK" "$GOM" "$BUSYBOX" "$bkn/buildkitd"; do test -x "$x" || { echo "outil absent : $x"; exit 1; }; done
goroot() { local c=$O/gomodcache; [ "$1" = "$VC" ] && c=$MC; echo "$c/golang.org/toolchain@v0.0.1-go$1.linux-amd64"; }
for v in "$VT" "$VC"; do test -x "$(goroot "$v")/bin/go" || { echo "toolchain absente : $(goroot "$v")"; exit 1; }; done
connu() { awk -F'\t' -v v="$1" -v c="$2" '$1 == v {print $c}' "$h/connus.tsv"; }
[ -n "$(connu "$VT" 2)" ] || { echo "témoin $VT sans valeurs connues"; exit 1; }
[ "$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)" -ge 20 ] || { echo "moins de 20 Go libres"; exit 1; }
mkdir -p "$W/bk" "$W/zot/data" "$W/maison" "$W/db"
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
releve() { # libellé version colonne valeur : exigée si connue, sinon affichée comme prédiction
  local c; c=$(connu "$2" "$3")
  if [ -n "$c" ] && [ "$c" != - ]; then attendu "$1 en Go $2 = valeur connue" "${4:0:${#c}}" "$c"; else echo "PRÉDIT|$2|$1|$4"; fi; }
pids=()
fin() { local p; for p in "${pids[@]}"; do kill "$p" 2>/dev/null; done; }
trap fin EXIT
tar_det() { local d=$1 o=$2; shift 2
  tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime \
    --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$d" -cf "$o" "$@"; }
racine_builder() { local a
  mkdir -p "$1/bin" "$1/usr/local" "$1/tmp"
  install -m 0755 "$BUSYBOX" "$1/bin/busybox"
  for a in $("$BUSYBOX" --list); do [ "$a" = busybox ] || ln -s busybox "$1/bin/$a"; done
  cp -a "$2" "$1/usr/local/go"; chmod -R u+w "$1/usr/local/go"; chmod 1777 "$1/tmp"; }
hors() { unshare -rnm sh -c 'mount --bind "$1" "$2" && mount -o remount,ro,bind "$2" && shift 2 && exec "$@"' sh "$BASE" "$W/db" \
  env -i PATH=/usr/bin:/bin HOME="$W/maison" GRYPE_CHECK_FOR_APP_UPDATE=false GRYPE_DB_CACHE_DIR="$W/db" GRYPE_DB_AUTO_UPDATE=false \
  GRYPE_DB_VALIDATE_AGE=false "$@"; }
sha() { sha256sum < "$1" | cut -c1-64; }
{
echo "# banc de l'hôte, témoin Go $VT, cible Go $VC, $(date -u +%FT%TZ), $(git -C "$racine" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "buildkit $("$bkn/buildkitd" --version | awk '{print $3}'), crane $("$CRANE" version), $("$GRYPE" --version), $(tar --version | head -1)"
umask 022
for v in "$VT" "$VC"; do attendu "toolchain $v" "$(env -u GOROOT -u GOBIN GOTOOLCHAIN=local "$(goroot "$v")/bin/go" version)" "go version go$v linux/amd64"; done

echo "## image : bench.sh de la brique 04 (deux constructions sans cache, deux chemins)"
"$RK" --state-dir="$W/bk/rk" --net=host "$bkn/buildkitd" --rootless --root "$W/bk/root" --addr "unix://$W/bk/s" --oci-worker=true \
  --containerd-worker=false --oci-worker-snapshotter=native --oci-worker-binary="$O/runc-nix/bin/runc" > "$W/bk/buildkitd.log" 2>&1 &
pids+=($!)
for _ in $(seq 1 30); do "$bkn/buildctl" --addr "unix://$W/bk/s" debug workers >/dev/null 2>&1 && break; sleep 1; done
for v in "$VT" "$VC"; do
  mkdir -p "$W/hors-$v/src"
  cp -a "$B03/canon/source/." "$W/hors-$v/src/"; cp -a "$B03/build-apres/web/dist" "$W/hors-$v/src/web/"
  (cd "$W/hors-$v/src" && unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOSUMDB=off \
    GOPROXY="file://$B03/canon/deps/deps/gomod/pkg/mod/cache/download" GOMODCACHE="$W/hors-$v/mod" GOCACHE="$W/hors-$v/cache" \
    "$(goroot "$v")/bin/go" build -trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o "$W/hors-$v/sample-app" .) > "$W/hors-$v/log" 2>&1
  # le cache de la 03 a perdu build-apres/sample-app : l'étape 3 de bench.sh reçoit le binaire compilé ici, de la même version
  b=$W/b03-$v; mkdir -p "$b/build-apres/web"; cp -a "$B03/build-apres/web/dist" "$b/build-apres/web/"; ln -s "$B03/canon" "$b/canon"; cp "$W/hors-$v/sample-app" "$b/build-apres/"
  t=$(date +%s)
  env BUILDKIT_HOST="unix://$W/bk/s" BUILDCTL="$bkn/buildctl" BUSYBOX="$BUSYBOX" GOROOT_DIR="$(goroot "$v")" B03="$b" WORKDIR="$W/b04-$v" \
    bash "$racine/poc/bricks/04-hermetic-repro/bench.sh" > "$W/b04-$v.log" 2>&1; c=$?; echo "Go $v : code $c en $(( $(date +%s) - t )) s"
  grep -E '^(OK|KO)' "$W/b04-$v.log" | cut -c1-170 | sed 's/^/  /'
  d=$(sed -n 's/^OK .*sur 2 builds sans cache, 2 chemins (\(sha256:[0-9a-f]*\))$/\1/p' "$W/b04-$v.log")
  attendu "Go $v : image identique sur deux constructions" "$([ -n "$d" ] && echo oui || echo non)" oui
  attendu "Go $v : bench.sh complet (code, OK, KO ; 5 étapes dont deux négatifs)" "$c $(grep -c '^OK' "$W/b04-$v.log") $(grep -c '^KO' "$W/b04-$v.log")" "0 5 0"
  releve "image" "$v" 2 "$d"
  x=$W/b04-$v/extrait/sample-app
  releve "binaire de l'image" "$v" 3 "$(sha "$x")"
  attendu "Go $v : binaire hors BuildKit, sans réseau = binaire de l'image" "$(sha "$W/hors-$v/sample-app")" "$(sha "$x")"
  attendu "Go $v : version lue dans le binaire" "$("$GOM" version "$x" | awk '{print $2}')" "go$v"
done
fin; pids=()

echo "## binaire du deb : debian/rules de la 07d sur l'hôte, sans réseau (GOPROXY=off, vendor)"
for v in "$VT" "$VC"; do
  mkdir -p "$W/deb-$v"; tar -xzf "$ORIG" -C "$W/deb-$v"; s=$W/deb-$v/sample-app-1.0.0
  mkdir -p "$s/web/dist"; cp -a "$B03/build-apres/web/dist/." "$s/web/dist/"
  (cd "$s" && unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" GOTOOLCHAIN=local GOPROXY=off CGO_ENABLED=0 GOFLAGS="-mod=vendor -buildvcs=false -trimpath" \
    GOCACHE="$W/deb-$v/cache" GOPATH="$W/deb-$v/gopath" "$(goroot "$v")/bin/go" build -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o sample-app .) > "$W/deb-$v/log" 2>&1
  echo "Go $v : code $? ; $(tail -1 "$W/deb-$v/log") ; avant strip : $(sha "$s/sample-app" | cut -c1-16)"
  strip --remove-section=.comment --remove-section=.note "$s/sample-app"   # dh_strip le fait après la compilation
  releve "binaire du deb" "$v" 5 "$(sha "$s/sample-app")"
done

echo "## image de build de la voie D (registre jetable $R)"
jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5078"' "$racine/poc/bricks/03-deps-closure/zot-config.json" > "$W/zot/config.json"
"$ZOT" serve "$W/zot/config.json" > "$W/zot/zot.log" 2>&1 &
pids+=($!)
for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" >/dev/null 2>&1 && break; sleep 1; done
for v in "$VT" "$VC"; do
  for i in a b; do
    q=$W/bld-$v-$i
    racine_builder "$q/racine" "$(goroot "$v")"
    tar_det "$q/racine" "$q/couche.tar" bin tmp usr
    "$CRANE" append --insecure --oci-empty-base -f "$q/couche.tar" -t "$R/builder:$v-$i" >/dev/null 2>"$W/crane.err" || cat "$W/crane.err"
    "$CRANE" mutate --insecure "$R/builder:$v-$i" --set-platform linux/amd64 -t "$R/builder:$v-$i" -e PATH=/usr/local/go/bin:/bin -e HOME=/tmp \
      -e CGO_ENABLED=0 -e GOTOOLCHAIN=local -e GOFLAGS=-mod=readonly -e GOSUMDB=off >/dev/null 2>"$W/crane.err" || cat "$W/crane.err"
    echo "Go $v, $i : couche de $(stat -c %s "$q/couche.tar") octets"
    chmod -R u+w "$q"; rm -r -f --one-file-system -- "${q:?}"
  done
  d=$("$CRANE" digest --insecure "$R/builder:$v-a")
  attendu "Go $v : image de build identique sur deux assemblages" "$([ -n "$d" ] && [ "$d" = "$("$CRANE" digest --insecure "$R/builder:$v-b")" ] && echo oui || echo non)" oui
  releve "image de build de la voie D" "$v" 4 "$d"
done
fin; pids=()

echo "## scan Grype hors ligne, base du $(python3 -I -c 'import sqlite3,sys; print(sqlite3.connect("file:"+sys.argv[1]+"?mode=ro&immutable=1",uri=True).execute("select build_timestamp from db_metadata").fetchone()[0])' "$BASE/6/vulnerability.db")"
CINQ="GO-2026-7037,GO-2026-7039,GO-2026-7049,GO-2026-7051,GO-2026-7052"
CHI="GHSA-3fxj-6jh8-hvhx,GHSA-j6qf-3m9c-vwj3,GHSA-mqqf-5wvp-8fh8,GHSA-rjr7-jggh-pgcp,GO-2026-5775,GO-2026-6824"
for v in "$VT" "$VC"; do
  hors "$GRYPE" -q -o json "oci-dir:$W/b04-$v/app-layout" > "$W/grype-$v.json" 2> "$W/grype-$v.err" || { echo "Grype : échec"; tail -3 "$W/grype-$v.err"; }
  echo "Go $v : $(jq -r '[.matches[] | "\(.artifact.name) \(.vulnerability.id)"] | unique | "\(length) entrées : \(join(", "))"' "$W/grype-$v.json")"
  attendu "Go $v : entrées de chi" "$(jq -r '[.matches[] | select(.artifact.name | test("chi")) | .vulnerability.id] | unique | join(",")' "$W/grype-$v.json")" "$CHI"
  vus=$(jq -r --arg c "$CINQ" '[.matches[].vulnerability.id] | unique | map(select(. as $i | $c | split(",") | index($i))) | join(",")' "$W/grype-$v.json")
  autres=$(jq '[.matches[] | select(.artifact.name | test("chi") | not) | .vulnerability.id] | unique | length' "$W/grype-$v.json")
  if [ -n "$(connu "$v" 2)" ]; then attendu "Go $v (antérieur au correctif) : les cinq avis de Go sont vus" "$vus" "$CINQ"
  else attendu "Go $v : aucune entrée hors de chi" "$autres" 0; fi
done
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
fin; pids=()
if [ -z "${GARDER:-}" ]; then chmod -R u+w "$W" 2>/dev/null; rm -r -f --one-file-system -- "${W:?}" 2>/dev/null || unshare -r rm -r -f --one-file-system -- "${W:?}"; fi
sed -i "s#$HOME#~#g" "$J"
cat "$J"
grep -q ', 0 écart(s)' "$J"
