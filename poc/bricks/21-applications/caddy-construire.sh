#!/usr/bin/env bash
# Brique 21, étape B, seconde partie : caddy construit deux fois sur l'hôte, sans réseau, et comparé.
# Prédictions : resultats/caddy-construire-predictions.md. Entrées : ~/.cache/supply-chain-poc/21/caddy (caddy-tirer.sh) et l'image de
# build de la plateforme (8c11e856, copie locale). Hôte seul : aucune requête, ni cluster, ni VM, ni Zot, ni signature, rien d'installé.
# BuildKit 0.25.2 du nixpkgs, sans root, comme les bancs de la 04 et de la 07c ; il est arrêté à la fin, par son PID.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-construire.sh
#   passage suivant : PASSAGE=N, journal caddy-construire-passageN.log. Dossier gardé : ~/.cache/supply-chain-poc/21/caddy-b<PASSAGE>
set -uo pipefail
export LC_ALL=C
umask 022
[[ ${PASSAGE:-1} =~ ^[0-9]+$ ]] || { echo "PASSAGE : chiffres seulement" >&2; exit 2; }
here=$PWD/poc/bricks/21-applications
C=$HOME/.cache/supply-chain-poc
O=$C/outils
E=$C/21/caddy
W=$C/21/caddy-b${PASSAGE:-1}
LOG=$here/resultats/caddy-construire${PASSAGE:+-passage$PASSAGE}.log
LAYOUT=$C/08/travail/buildkit/layout/builder
BUILDER=sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7   # tâche signée construire-image (07c)
GODIR=$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64
VERSION=$(sed -n 's/^  [0-9]* lignes ; retenu : \(v[0-9.]*\), .*/\1/p' "$here/resultats/caddy-tirer.log")
FERM=$(sed -n 's/^  empreinte de la liste des fichiers : //p' "$here/resultats/caddy-tirer.log")
bkn=$O/buildkit-nix/bin
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$W" ] || { echo "dossier déjà présent : $W" >&2; exit 2; }
[ -n "$VERSION" ] && [ -n "$FERM" ] || { echo "version ou empreinte illisible dans caddy-tirer.log" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0; pid=; sonde=
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
fin() { [ -z "$sonde" ] || kill "$sonde" 2> /dev/null; [ -z "$pid" ] || { kill "$pid" 2> /dev/null; wait "$pid" 2> /dev/null; }; }
trap fin EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
mkdir -p "$W/bk"
echo "# caddy-construire.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16), recette $(sha "$here/recettes/caddy/Dockerfile" | cut -c1-16)"
echo "caddy $VERSION ; $("$bkn/buildkitd" --version | awk '{print $1, $3}') ; $("$O/runc-nix/bin/runc" --version | head -1) ; $("$GODIR/bin/go" version)"

echo "## B-6 entrées"
egal "fermeture : empreinte relevée au tirage" "$(cd "$E/fermeture/deps" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | cut -c1-64)" "$FERM"
egal "image de build : digest du layout" "$(jq -r '.manifests[0].digest' "$LAYOUT/index.json")" "$BUILDER"
egal "image de build : blobs non conformes" "$(for f in "$LAYOUT"/blobs/sha256/*; do [ "$(sha "$f")" = "${f##*/}" ] || echo x; done | grep -c x)" 0
mkdir -p "$W/src-1" "$W/autre/chemin/src-2"
tar -C "$W/src-1" -xf "$E/src.tar"
tar -C "$W/autre/chemin/src-2" --touch -xf "$E/src.tar"   # dates différentes : elles ne doivent rien changer

echo "## B-7 deux constructions dans BuildKit, sans cache, étape de compilation en --network=none"
"$(mise which rootlesskit)" --state-dir="$W/bk/rk" --net=host "$bkn/buildkitd" --rootless --root "$W/bk/root" --addr "unix://$W/bk/sock" \
  --oci-worker=true --containerd-worker=false --oci-worker-snapshotter=native --oci-worker-binary="$O/runc-nix/bin/runc" > "$W/bk/buildkitd.log" 2>&1 &
pid=$!
for _ in $(seq 30); do "$bkn/buildctl" --addr "unix://$W/bk/sock" debug workers > /dev/null 2>&1 && break; sleep 1; done
taille() { unshare --map-auto --map-root-user du -sm "$W/bk/root" 2> /dev/null | cut -f1; }
construire() { # nom, sources, dépendances
  "$bkn/buildctl" --addr "unix://$W/bk/sock" build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 \
    --opt "build-arg:VERSION=$VERSION" --local context="$2" --local dockerfile="$here/recettes/caddy" --opt filename=Dockerfile \
    --oci-layout magasin="$LAYOUT" --opt "context:builder=oci-layout://magasin@$BUILDER" --local deps="$3" --opt context:deps=local:deps \
    --output "type=oci,dest=$W/$1.tar,rewrite-timestamp=true" > /dev/null 2> "$W/$1.log"
}
digest() { tar -xOf "$1" index.json | jq -r '.manifests[0].digest'; }
( while :; do taille; sleep 1; done > "$W/tailles" ) & sonde=$!
t=$(date +%s); construire image-1 "$W/src-1" "$E/fermeture"; c=$?
kill "$sonde" 2> /dev/null; wait "$sonde" 2> /dev/null; sonde=
egal "première construction : code" "$c" 0
[ "$c" = 0 ] || { grep -E 'ERROR|error' "$W/image-1.log" | tail -5 | cut -c1-300; exit 1; }
echo "  $(($(date +%s) - t)) s ; état de BuildKit, plus grande taille vue : $(sort -n "$W/tailles" | tail -1) Mo (la tâche de la plateforme a un tmpfs de 4096 Mo)"
t=$(date +%s); construire image-2 "$W/autre/chemin/src-2" "$E/fermeture"; egal "seconde construction : code" "$?" 0
echo "  $(($(date +%s) - t)) s"
d1=$(digest "$W/image-1.tar"); d2=$(digest "$W/image-2.tar")
egal "image identique, deux chemins, dates différentes" "$d2" "$d1"

echo "## B-8 image et binaire"
mkdir -p "$W/oci" "$W/extrait"; tar -C "$W/oci" -xf "$W/image-1.tar"
m=$W/oci/blobs/sha256/${d1#sha256:}; cfg=$W/oci/blobs/sha256/$(jq -r '.config.digest[7:]' "$m")
egal "couches" "$(jq '.layers | length' "$m")" 1
egal "utilisateur et point d'entrée" "$(jq -c '[.config.User, .config.Entrypoint]' "$cfg")" '["65532:65532",["/caddy"]]'
tar -C "$W/extrait" -xzf "$W/oci/blobs/sha256/$(jq -r '.layers[0].digest[7:]' "$m")"
egal "contenu de l'image" "$(cd "$W/extrait" && find . -type f | paste -sd' ' -)" ./caddy
x=$W/extrait/caddy
echo "  image $(stat -c %s "$W/image-1.tar") octets ; binaire $(stat -c %s "$x") octets, sha256 $(sha "$x")"
"$GODIR/bin/go" version -m "$x" > "$W/buildinfo"
egal "binaire : Go, cgo, étiquettes" "$(sed -n 's/^.*caddy: //p' "$W/buildinfo" | head -1) $(sed -n 's/^\tbuild\t\(CGO_ENABLED=.*\|-tags=.*\)$/\1/p' "$W/buildinfo" | sort -r | paste -sd' ' -)" \
  "go1.26.11 CGO_ENABLED=0 -tags=nobadger,nomysql,nopgx"
echo "  modules dans le binaire : $(grep -c '^	dep	' "$W/buildinfo")"
essai() { unshare -rn env -i HOME="$W/maison" PATH=/usr/bin:/bin "$@"; }
mkdir -p "$W/maison" "$W/site"; echo "brique 21" > "$W/site/index.html"
egal "caddy version" "$(essai "$x" version)" "$VERSION"
echo "  modules de caddy : $(essai "$x" list-modules 2> /dev/null | grep -cE '^[a-z]')"
# shellcheck disable=SC2016  # $1 et $2 sont ceux du sh lancé
egal "caddy sert un fichier (boucle locale, espace réseau vide)" "$(essai sh -c 'ip link set lo up; "$1" file-server --root "$2" --listen 127.0.0.1:8080 > /dev/null 2>&1 & p=$!
  for _ in 1 2 3 4 5 6 7 8 9 10; do r=$(curl -q -fsS http://127.0.0.1:8080/ 2> /dev/null) && break; sleep 0.5; done; kill $p; echo "$r"' sh "$x" "$W/site")" "brique 21"

echo "## B-9 même binaire hors de BuildKit, deux processeurs : Go de l'image de build, mêmes chemins (/src, /deps, /tmp), sans réseau"
R=$W/racine
mkdir -p "$R/src" "$R/deps" "$R/tmp" "$R/out" "$R/dev" "$R/proc"
for l in $(jq -r '.layers[].digest[7:]' "$LAYOUT/blobs/sha256/${BUILDER#sha256:}"); do tar -C "$R" -xzf "$LAYOUT/blobs/sha256/$l"; done
: > "$R/dev/null"
t=$(date +%s)
# shellcheck disable=SC2016  # variables du sh lancé dans l'espace de noms
unshare -rnm sh -c 'mount --bind "$1" "$3/src" && mount --bind "$2" "$3/deps" && mount --bind /dev/null "$3/dev/null" && mount --rbind /proc "$3/proc" && shift 2 && r=$1 v=$2 &&
  exec taskset -c 0,1 chroot "$r" /bin/env -i PATH=/usr/local/go/bin:/bin HOME=/tmp CGO_ENABLED=0 GOTOOLCHAIN=local GOFLAGS=-mod=readonly GOSUMDB=off \
  GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download GOMODCACHE=/tmp/mod GOCACHE=/tmp/cache /bin/sh -c "cd /src && go build -tags nobadger,nomysql,nopgx -buildvcs=false \
  -ldflags \"-s -w -buildid= -X github.com/caddyserver/caddy/v2.CustomVersion=$v -X main.version=$v\" -o /out/caddy ./cmd/caddy"' \
  sh "$W/src-1" "$E/fermeture" "$R" "$VERSION" > "$W/hors.log" 2>&1; egal "compilation hors de BuildKit : code" "$?" 0
echo "  $(($(date +%s) - t)) s avec 2 processeurs"
egal "binaire hors de BuildKit" "$(sha "$R/out/caddy" 2> /dev/null)" "$(sha "$x")"
echo "## B-11 version de caddy dans le SBOM (Syft de la plateforme, sans réglage)"
SYFT=$(mise which syft)
unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" SYFT_CHECK_FOR_APP_UPDATE=false "$SYFT" scan "oci-dir:$W/oci" -o "cyclonedx-json=$W/sbom.cdx" -q
egal "SBOM : caddy" "$(jq -r '[.components[] | select(.name == "github.com/caddyserver/caddy/v2") | .version] | join(",")' "$W/sbom.cdx")" "$VERSION"
echo "  modules sans version dans le SBOM : $(jq -r '[.components[] | select((.purl // "") | startswith("pkg:golang")) | select((.version // "UNKNOWN") == "UNKNOWN") | .name] | join(" ")' "$W/sbom.cdx")"

echo "## B-10 témoin négatif : fermeture vide"
mkdir -p "$W/vide/deps/gomod/pkg/mod/cache/download"
construire image-vide "$W/src-1" "$W/vide"; c=$?
egal "construction sans fermeture refusée" "$([ "$c" != 0 ] && echo oui || echo non)" oui
egal "motif : module introuvable dans la fermeture" "$(grep -c 'reading file:///deps/.*no such file or directory' "$W/image-vide.log" | awk '{print ($1 > 0) ? "oui" : "non"}')" oui
echo "IMAGE|$d1"
fin; pid=; trap - EXIT
echo "état de BuildKit et racine de B-9 gardés dans le dossier de travail : effacés à la main ensuite, par chemin littéral"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
