#!/usr/bin/env bash
# Banc Argo, jalon 1b de l'ADR 0008 (D6, à sec) : fermeture native par go mod download, puis f5e6bcb0 construite sur l'hôte,
# hors réseau, par bench.sh de la 04 inchangé. Prédictions FN1 à FN8 du README, écrites avant ce script (c7ca02b7).
# Lus seulement : source canon et web/dist de la 03 (~/.cache/supply-chain-poc/w/b03), f-1 (fermeture de Hermeto publiée par
# le service, 03/f2/f-1), toolchain Go 1.26.11, buildkit-nix, runc-nix et busybox de ~/.cache/supply-chain-poc/outils.
# Réseau : proxy.golang.org, à l'étape FN2 seulement. Tout le reste sous ~/.cache/supply-chain-argo-l3/1b, effacé à la fin ;
# rien dans Zot ni dans le cluster.
# Usage (racine du dépôt) : bash poc/benchmarks/argo/fermeture-native.sh <journal>
set -uo pipefail
export LC_ALL=C
J=$1
W=$HOME/.cache/supply-chain-argo-l3/1b
RKS=$HOME/.cache/supply-chain-argo-l3/1b-rk   # état de rootlesskit pour l'effacement, hors de W
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
test ! -e "$RKS" || { echo "existe déjà : $RKS"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
P=$HOME/.cache/supply-chain-poc
O=$P/outils
B03=$P/w/b03
F1=$P/03/f2/f-1
GR=$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
G=$GR/bin/go
bkn=$O/buildkit-nix/bin
RK=$(mise which rootlesskit)
ORAS=$(mise which oras)
B04=$PWD/poc/bricks/04-hermetic-repro/bench.sh
# Valeurs attendues, lues dans banc-hote.log de la 07c (l. 12, 13, 23) et dans fermeture-1.digest de la 03.
IMG=sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
BIN=56f3cd7d256562bef660f596de462af4105462356858b11f71cd04761c13b5c2
BLD=sha256:06359cd61741fd74fe06d2787a5ca6c5a70a353ae89aaee22b3866209ecd5d4a
F1D=sha256:74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd
DL=deps/gomod/pkg/mod/cache/download
CHI=github.com/go-chi/chi/v5/@v
# Environnement de Go réduit : ni fichier de configuration, ni GOFLAGS, ni GOROOT hérités ; temporaires sous W.
BASE=(PATH=/usr/bin:/bin HOME="$W/home" GOPATH="$W/gopath" TMPDIR="$W/tmp" GOENV=off GOTOOLCHAIN=local CGO_ENABLED=0)
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
pid=
fin() { [ -z "$pid" ] || { kill "$pid" 2>/dev/null; wait "$pid" 2>/dev/null; }; pid=; }
trap fin EXIT
empreintes() { (cd "$1" && find . -type f | sed 's#^\./##' | sort | while read -r f; do printf '  %s %s %s\n' "$(sha256sum < "$f" | cut -c1-16)" "$(stat -c %s "$f")" "$f"; done); }
# Compilation hors BuildKit, sans réseau, options du Dockerfile de la 04 (comme banc-hote.sh de la 07c) ; $1 = fermeture.
compiler() {
  mkdir -p "$2/src" "$2/mod" "$2/cache"
  cp -a "$B03/canon/source/." "$2/src/"; cp -a "$B03/build-apres/web/dist" "$2/src/web/"
  (cd "$2/src" && unshare -rn env -i "${BASE[@]}" GOFLAGS=-mod=readonly GOSUMDB=off GOPROXY="file://$1/$DL" GOMODCACHE="$2/mod" \
    GOCACHE="$2/cache" "$G" build -trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o "$2/sample-app" .) > "$2/build.log" 2>&1
}
# Commande de publier-fermeture (08, politique/taches/publier-fermeture.yaml), vers un layout OCI local ; $1 = fermeture.
artefact() {
  local l=$2
  (cd "$1" || exit 1
  set --
  for p in $(find . -type f ! -name bom.json | sed 's#^\./##' | LC_ALL=C sort); do
    set -- "$@" "$p:application/vnd.supply-chain.deps-closure.file.v1"
  done
  HOME="$W/home" "$ORAS" push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type application/vnd.supply-chain.deps-closure.v1 \
    --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$l:fermeture" "$@")
}
mkdir -p "$W/home" "$W/gopath" "$W/tmp" "$W/dl"
{
echo "# jalon 1b, fermeture native, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), $("$G" version | awk '{print $3}'), buildkit $("$bkn/buildkitd" --version | awk '{print $3}'), $("$RK" --version), oras $("$ORAS" version | awk '/^Version/ {print $2}')"
echo "## entrées lues"
attendu "f-1 : digest publié par le service" "$(cat "$P/03/f2/fermeture-1.digest")" "$F1D"
attendu "f-1 : fichiers" "$(find "$F1" -type f | wc -l)" 7
cp -a "$B03/canon/source" "$W/dl/src"
avant=$(cd "$W/dl/src" && sha256sum go.mod go.sum)
echo "$avant" | sed 's/^/  /'

echo "## FN1 : téléchargement sans réseau (unshare -rn)"
(cd "$W/dl/src" && unshare -rn env -i "${BASE[@]}" GOFLAGS=-modcacherw GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org \
  GOMODCACHE="$W/dl/temoin" GOCACHE="$W/dl/cache" "$G" mod download -json) > "$W/dl/temoin.json" 2> "$W/dl/temoin.err"
c=$?
attendu "FN1 code non nul sans réseau" "$([ "$c" -ne 0 ] && echo oui || echo "non ($c)")" oui
attendu "FN1 aucun .zip" "$(find "$W/dl/temoin" -name '*.zip' 2>/dev/null | wc -l)" 0
echo "  erreur : $(jq -r '.Error // empty' "$W/dl/temoin.json" 2>/dev/null | head -c 220) $(head -c 160 "$W/dl/temoin.err")"

echo "## FN2 : go mod download, réseau vers proxy.golang.org"
t=$(date +%s)
echo "  début $(date -u +%FT%TZ)"
(cd "$W/dl/src" && env -i "${BASE[@]}" GOFLAGS=-modcacherw GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org \
  GOMODCACHE="$W/dl/mod" GOCACHE="$W/dl/cache" "$G" mod download -json) > "$W/dl/dl.json" 2> "$W/dl/dl.err"
c=$?
echo "  fin $(date -u +%FT%TZ), code $c en $(( $(date +%s) - t )) s ; stderr : $(head -c 200 "$W/dl/dl.err")"
jq -c '{Path, Version, Sum, GoModSum, Error}' "$W/dl/dl.json" | sed 's/^/  /'
attendu "FN2 code" "$c" 0
apres=$(cd "$W/dl/src" && sha256sum go.mod go.sum)
attendu "FN2 go.mod et go.sum inchangés" "$([ "$avant" = "$apres" ] && echo oui || echo non)" oui
attendu "FN2 Sum du zip = go.sum" "$(jq -r .Sum "$W/dl/dl.json")" "$(awk '$2 == "v5.2.3" {print $3}' "$W/dl/src/go.sum")"
attendu "FN2 GoModSum = go.sum" "$(jq -r .GoModSum "$W/dl/dl.json")" "$(awk '$2 == "v5.2.3/go.mod" {print $3}' "$W/dl/src/go.sum")"
(cd "$W/dl/mod/cache/download" && find . -type f | sed 's#^\./##' | sort) > "$W/dl/fichiers.txt"
echo "  fichiers de cache/download : $(wc -l < "$W/dl/fichiers.txt")"
sed 's/^/    /' "$W/dl/fichiers.txt"
attendu "FN2 fichiers de chi v5.2.3 / fichiers" "$(grep -c -F "$CHI/" "$W/dl/fichiers.txt")/$(wc -l < "$W/dl/fichiers.txt")" 6/6
attendu "FN2 sumdb/" "$(test -e "$W/dl/mod/cache/download/sumdb" && echo présent || echo absent)" absent
mkdir -p "$W/fermeture/$(dirname "$DL")"
cp -a "$W/dl/mod/cache/download" "$W/fermeture/$DL"
echo "  fermeture native (sha256, octets, chemin) :"
empreintes "$W/fermeture"

echo "## FN3 : fichier par fichier face à f-1"
for f in v5.2.3.zip v5.2.3.mod v5.2.3.ziphash v5.2.3.lock v5.2.3.info list; do
  a=$W/fermeture/$DL/$CHI/$f; b=$F1/$DL/$CHI/$f
  attendu "FN3 $f" "$(cmp -s "$a" "$b" && echo égal || echo "différent ($(stat -c %s "$a" 2>/dev/null) o, $(sha256sum < "$a" 2>/dev/null | cut -c1-16))")" égal
done
for f in v5.2.3.info list; do
  cmp -s "$W/fermeture/$DL/$CHI/$f" "$F1/$DL/$CHI/$f" || { echo "  natif $f : $(cat "$W/fermeture/$DL/$CHI/$f")"; echo "  f-1 $f : $(cat "$F1/$DL/$CHI/$f")"; }
done
attendu "FN3 .build-config.json" "$(find "$W/fermeture" -name .build-config.json | wc -l)" 0
attendu "FN3 bom.json" "$(find "$W/fermeture" -name bom.json | wc -l)" 0
echo "  f-1 : $(find "$F1" -type f | wc -l) fichiers ; fermeture native : $(find "$W/fermeture" -type f | wc -l) fichiers"

echo "## FN4 : compilation hors BuildKit, sans réseau"
compiler "$W/fermeture" "$W/c1"; c=$?
echo "  fermeture native : code $c ; $(tail -c 200 "$W/c1/build.log")"
attendu "FN4 binaire depuis la fermeture native" "$(sha256sum < "$W/c1/sample-app" 2>/dev/null | cut -c1-64)" "$BIN"
mkdir -p "$W/alt"
cp -a "$W/fermeture" "$W/alt/a"; cp -a "$W/fermeture" "$W/alt/b"
chmod -R u+w "$W/alt"
# a : un octet du zip inversé (zip invalide) ; b : un octet d'un fichier du zip changé, zip réécrit valide (seul go.sum le voit)
python3 -I - "$W/alt/a/$DL/$CHI/v5.2.3.zip" "$W/alt/b/$DL/$CHI/v5.2.3.zip" <<'PY'
import sys, zipfile
p = sys.argv[1]
b = bytearray(open(p, "rb").read()); b[len(b) // 2] ^= 1; open(p, "wb").write(b)
q = sys.argv[2]
with zipfile.ZipFile(q) as z:
    infos = [(i, z.read(i.filename)) for i in z.infolist()]
n = next(k for k, (i, d) in enumerate(infos) if i.filename.endswith("/README.md"))
i, d = infos[n]; d = bytearray(d); d[0] ^= 1; infos[n] = (i, bytes(d))
with zipfile.ZipFile(q, "w", zipfile.ZIP_DEFLATED) as z:
    for i, d in infos:
        z.writestr(i, d)
print("  zip b : octet 0 de", i.filename, "changé ;", len(infos), "entrées réécrites")
PY
for v in a b; do
  compiler "$W/alt/$v" "$W/c-$v"; c=$?
  attendu "FN4 zip altéré ($v) : refus sans binaire" "$([ "$c" -ne 0 ] && [ ! -e "$W/c-$v/sample-app" ] && echo oui || echo "non ($c)")" oui
  echo "  $v : $(grep -m1 -E 'checksum|SECURITY|zip|verifying' "$W/c-$v/build.log" | head -c 220)"
done
attendu "FN4 zip réécrit (b) : checksum mismatch" "$(grep -q 'checksum mismatch' "$W/c-b/build.log" && echo oui || echo non)" oui

echo "## FN5 : démon BuildKit rootless sous rootlesskit --net=none"
X=$W/b03
mkdir -p "$X/canon" "$X/build-apres/web" "$W/bk"
cp -a "$B03/canon/source" "$X/canon/source"
cp -a "$B03/build-apres/web/dist" "$X/build-apres/web/dist"
cp "$W/c1/sample-app" "$X/build-apres/sample-app"
cp -a "$W/fermeture" "$X/canon/deps"
reseau=none
demarrer() {
  "$RK" --state-dir="$W/bk/rk-$1" --net="$1" "$bkn/buildkitd" --rootless --root "$W/bk/root-$1" \
    --addr "unix://$W/bk/buildkitd.sock" --oci-worker=true --containerd-worker=false --oci-worker-snapshotter=native \
    --oci-worker-binary="$O/runc-nix/bin/runc" > "$W/bk/buildkitd-$1.log" 2>&1 &
  pid=$!
  for _ in $(seq 1 30); do "$bkn/buildctl" --addr "unix://$W/bk/buildkitd.sock" debug workers >/dev/null 2>&1 && return 0; sleep 1; done
  return 1
}
if demarrer none; then
  attendu "FN5 démon sous --net=none" prêt prêt
else
  attendu "FN5 démon sous --net=none" "non prêt ($(tail -c 300 "$W/bk/buildkitd-none.log" | tr '\n' ' '))" prêt
  fin; rm -f "$W/bk/buildkitd.sock"
  reseau=host
  demarrer host || { echo "KO   démon sous --net=host non prêt non plus"; KO=$((KO + 1)); }
fi
echo "  réseau du démon : $reseau"
mkdir -p "$W/temoin-ctx"
cp "$O/busybox/bin/busybox" "$W/temoin-ctx/busybox"
printf 'FROM scratch\nCOPY busybox /bin/busybox\nRUN ["/bin/busybox", "wget", "-T", "5", "-q", "-O", "/dev/null", "http://proxy.golang.org/"]\n' > "$W/temoin-ctx/Dockerfile"
BUILDKIT_HOST="unix://$W/bk/buildkitd.sock" "$bkn/buildctl" build --frontend dockerfile.v0 --no-cache --local context="$W/temoin-ctx" \
  --local dockerfile="$W/temoin-ctx" > /dev/null 2> "$W/temoin-ctx/build.log"; c=$?
attendu "FN5 RUN sans --network=none : échec" "$([ "$c" -ne 0 ] && echo oui || echo "non ($c)")" oui
echo "  $(grep -m1 -o 'wget: [^"]*' "$W/temoin-ctx/build.log" | head -c 120)"

echo "## FN6 : bench.sh de la 04 inchangé, fermeture native seule dans canon/deps"
attendu "FN6 liens dans le dossier" "$(find "$X" -type l | wc -l)" 0
attendu "FN6 .build-config.json dans le dossier" "$(find "$X" -name .build-config.json | wc -l)" 0
echo "  contexte deps (sha256, octets, chemin) :"
empreintes "$X/canon/deps"
t=$(date +%s)
env BUILDKIT_HOST="unix://$W/bk/buildkitd.sock" BUILDCTL="$bkn/buildctl" BUSYBOX="$O/busybox/bin/busybox" \
  GOROOT_DIR="$GR" B03="$X" WORKDIR="$W/b04" bash "$B04" > "$W/b04.log" 2>&1; c=$?
echo "  bench.sh : code $c en $(( $(date +%s) - t )) s"
grep -E '^(OK|KO)' "$W/b04.log" | cut -c1-230 | sed 's/^/  /'
d=$(grep -o 'image sample-app identique sur 2 builds sans cache, 2 chemins (sha256:[0-9a-f]*' "$W/b04.log" | grep -o 'sha256:.*')
b=$(grep -o 'image de build identique sur 2 builds (sha256:[0-9a-f]*' "$W/b04.log" | grep -o 'sha256:.*')
attendu "FN6 bench.sh : code" "$c" 0
attendu "FN6 bench.sh : KO" "$(grep -c '^KO' "$W/b04.log")" 0
attendu "FN6 image de build" "$b" "$BLD"
attendu "FN6 IMAGE SAMPLE-APP = SERVICE" "$d" "$IMG"
attendu "FN6 binaire de l'image" "$(sha256sum < "$W/b04/extrait/sample-app" 2>/dev/null | cut -c1-64)" "$BIN"
echo "IMAGE|$d|démon --net=$reseau"

if [ "$d" != "$IMG" ]; then
  echo "## FN7 : témoin, fermeture de Hermeto de la 03 sur le même démon"
  X2=$W/b03-hermeto
  mkdir -p "$X2/canon" "$X2/build-apres/web"
  cp -a "$B03/canon/source" "$X2/canon/source"; cp -a "$B03/build-apres/web/dist" "$X2/build-apres/web/dist"
  cp "$W/c1/sample-app" "$X2/build-apres/sample-app"; cp -a "$B03/canon/deps" "$X2/canon/deps"
  env BUILDKIT_HOST="unix://$W/bk/buildkitd.sock" BUILDCTL="$bkn/buildctl" BUSYBOX="$O/busybox/bin/busybox" \
    GOROOT_DIR="$GR" B03="$X2" WORKDIR="$W/b04-hermeto" bash "$B04" > "$W/b04-hermeto.log" 2>&1
  grep -E '^(OK|KO)' "$W/b04-hermeto.log" | cut -c1-230 | sed 's/^/  /'
else
  echo "## FN7 : pas de témoin (FN6 rend f5e6bcb0)"
fi
fin

echo "## FN8 : digest d'artefact, commande de publier-fermeture vers un layout OCI local"
n1=$(artefact "$W/fermeture" "$W/layout-1"); n2=$(artefact "$W/fermeture" "$W/layout-2"); h=$(artefact "$F1" "$W/layout-f1")
attendu "FN8 fermeture native : même digest deux fois" "$([ -n "$n1" ] && [ "$n1" = "$n2" ] && echo oui || echo "non ($n1 / $n2)")" oui
attendu "FN8 fermeture native : couches" "$(jq '.layers | length' "$W/layout-1/blobs/sha256/${n1#sha256:}" 2>/dev/null)" 6
attendu "FN8 fermeture native : digest différent de 74c265e7" "$([ -n "$n1" ] && [ "$n1" != "$F1D" ] && echo oui || echo non)" oui
attendu "FN8 témoin : f-1 par la même commande" "$h" "$F1D"
echo "DIGEST NATIF|$n1"
echo "  couches de la fermeture native : $(jq -r '[.layers[].annotations["org.opencontainers.image.title"]] | join(", ")' "$W/layout-1/blobs/sha256/${n1#sha256:}" 2>/dev/null)"
echo "## bilan : $N cas, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
fin
chmod -R u+w "$W" 2>/dev/null
rm -rf -- "${W:?}" 2>/dev/null || { "$RK" --state-dir="$RKS" --net=none rm -rf -- "$W"; rm -rf -- "${RKS:?}"; }
{ test -e "$W" && echo "reste : $W" || echo "dossier de travail effacé"; } >> "$J"
sed -i "s#$HOME#~#g" "$J"
cat "$J"
