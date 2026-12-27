#!/usr/bin/env bash
# Image de prefetch pour closure (cadrage-image-prefetch.md, prédictions IV-1 à IV-9, puis ID-1 à ID-9), sur l'hôte seulement : ni cluster,
# ni Zot, ni liste revue. Étapes :
#   closure     Go 1.27.5 contrôlé (dossier et sum.golang.org), closure compilé deux fois depuis deux dossiers
#   entrees     clôture nix du verrou propre à l'image (image-prefetch/flake.lock, accord du propriétaire du 23/12/2026) et contexte
#   construire  BuildKit sans root, éphémère : deux constructions sans cache, puis versions hors réseau
#   essais      closure sur l'hôte (deux fois) et dans l'image, comparaison fichier par fichier, témoins
# Usage (racine du worktree) : bash image_prefetch.sh <étape>…
set -euo pipefail
export LC_ALL=C
W=$(pwd)
BANC=$W/poc/benchmarks/remplacant-go/banc
OUT=$HOME/.cache/supply-chain-poc/outils
T=$HOME/.cache/supply-chain-argo-l3/remplacant-go/image-prefetch-da50a7cc   # image-prefetch : celle de a1f65bbb, publiée, gardée
V=v0.0.1-go1.27.5.linux-amd64
GODIR=$OUT/gomodcache/golang.org/toolchain@$V
GO_REJEU=$OUT/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64   # le go que closure exécute dans rejeu_final.sh
EN_VIGUEUR=da50a7cc3077ff8606faff275c2b1a2b52175a098db8ce49cbf57499797889f9   # etat-en-vigueur.md
NODE_HOTE=$HOME/.local/share/mise/installs/node/22.22.0/bin
IMG=localhost/essai-prefetch-closure:banc
mkdir -p "$T/racines"
ok() { echo "OK   $*"; }
ko() { echo "KO   $*"; }
egal() { [ "$2" = "$3" ] && ok "$1 : $2" || ko "$1 : $2 (attendu : $3)"; }
nix_chemin() { nix build --out-link "$T/racines/$1" --print-out-paths --no-update-lock-file "path:$BANC/image-prefetch#$1"; }

etape_closure() {
  local db h i
  h=$(python3 -I - "$GODIR" "golang.org/toolchain@$V" <<'FIN'
import base64, hashlib, os, sys
d, prefixe = sys.argv[1:]
r = []
for b, _, fs in os.walk(d):
    for f in fs:
        p = os.path.join(b, f)
        n = os.path.relpath(p, d)
        o = os.path.join(b, "_go.mod")   # nom du zip ; go en laisse à l'extraction une copie nommée go.mod
        if f == "go.mod" and os.path.exists(o) and open(o, "rb").read() == open(p, "rb").read():
            continue
        r.append((prefixe + "/" + n, hashlib.sha256(open(p, "rb").read()).hexdigest()))
print("h1:" + base64.b64encode(hashlib.sha256("".join(f"{h}  {n}\n" for n, h in sorted(r)).encode()).digest()).decode())
FIN
)
  db=$(curl -fsS --max-time 30 "https://sum.golang.org/lookup/golang.org/toolchain@$V" | awk -v v="$V" '$2 == v {print $3}')
  egal "Go 1.27.5, dossier extrait face à sum.golang.org" "$h" "$db"
  for i in a b; do
    [ ! -d "$T/src-$i" ] || rm -r -f --one-file-system -- "${T:?}/src-$i"
    cp -r "$W/poc/benchmarks/remplacant-go/fermeture" "$T/src-$i"
    (cd "$T/src-$i" && env -u GOROOT CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod GOTOOLCHAIN=local "$GODIR/bin/go" build -trimpath -buildvcs=false \
      -ldflags='-s -w -buildid=' -o "$T/closure-$i" ./cmd/closure)
  done
  egal "closure compilé deux fois" "$(sha256sum < "$T/closure-a" | cut -c1-64)" "$(sha256sum < "$T/closure-b" | cut -c1-64)"
  egal "closure est le binaire en vigueur" "$(sha256sum < "$T/closure-a" | cut -c1-64)" "$EN_VIGUEUR"
  "$GODIR/bin/go" version -m "$T/closure-a" | grep -E 'closure-a:|GODEBUG|	path'
}

etape_entrees() {
  local c=$T/contexte py gi ca no bb p
  no=$(nix_chemin nodejs_22)
  py=$(nix_chemin python313); gi=$(nix_chemin gitMinimal); ca=$(nix_chemin cacert); bb=$(nix_chemin busybox)
  if [ -d "$c" ]; then chmod -R u+w -- "$c"; rm -r -f --one-file-system -- "$c"; fi
  mkdir -p "$c"
  cp -a "$GODIR" "$c/go"
  cp "$(readlink -f "$bb/bin/busybox")" "$c/busybox"
  cp "$ca/etc/ssl/certs/ca-bundle.crt" "$c/ca-certificates.crt"
  cp "$T/closure-a" "$c/closure"
  nix path-info -r "$py" "$gi" "$ca" "$no" | sort > "$T/cloture.txt"
  # chemin relatif : cp d'uutils 0.12.0 (hôte, mise à jour du 15/12/2026) prend « --parents /chemin/absolu » pour la source elle-même
  (cd / && while read -r p; do cp -a --parents "${p#/}" "$c/"; done < "$T/cloture.txt")
  nix path-info -r --json "$py" "$gi" "$ca" "$no" | jq -r 'if type == "array" then .[] | [.path, .narHash] else to_entries[] | [.key, .value.narHash] end | @tsv' | sort > "$T/nar.tsv"
  while read -r p h; do [ "$(nix hash path "$c$p")" = "$h" ] || echo "$p"; done < "$T/nar.tsv" > "$T/nar-ecarts.txt"
  egal "copies de la clôture différentes de leur narHash, sur $(wc -l < "$T/nar.tsv")" "$(wc -l < "$T/nar-ecarts.txt")" 0
  nix path-info -r --json "$no" > "$T/node.json"
  printf 'py=%s\ngi=%s\nno=%s\n' "$py" "$gi" "$no" > "$T/chemins.env"
  cat "$T/chemins.env"
  nix store verify -r "$py" "$gi" "$ca" "$no" "$bb" && ok "les cinq entrées et leur clôture : contenus et signatures vérifiés par nix store verify"
  echo "clôture nix : $(wc -l < "$T/cloture.txt") chemins, $(du -sm "$c/nix" | cut -f1) Mo ; node : $(nix path-info -r "$no" | wc -l) chemins"
  echo "busybox : $("$bb/bin/busybox" | head -1)"
  echo "npm : $("$no/bin/node" "$no/lib/node_modules/npm/bin/npm-cli.js" --version) ; node : $("$no/bin/node" --version)"
}

etape_construire() {
  local bk=$T/bk i d pid
  . "$T/chemins.env"
  [ ! -e "$bk" ] || unshare -Ur --map-auto rm -r -f --one-file-system -- "$bk"
  mkdir -p "$bk"
  rootlesskit --state-dir="$bk/rk" --net=host "$OUT/buildkit-nix/bin/buildkitd" --rootless --root "$bk/root" --addr "unix://$bk/sock" \
    --oci-worker=true --containerd-worker=false --oci-worker-snapshotter=native --oci-worker-binary="$OUT/runc-nix/bin/runc" \
    > "$bk/buildkitd.log" 2>&1 &
  pid=$!
  for _ in $(seq 60); do "$OUT/buildkit-nix/bin/buildctl" --addr "unix://$bk/sock" debug workers >/dev/null 2>&1 && break; sleep 1; done
  construire() { # cible sortie|-
    "$OUT/buildkit-nix/bin/buildctl" --addr "unix://$bk/sock" build --frontend dockerfile.v0 --no-cache \
      --local context="$T/contexte" --local dockerfile="$BANC/image-prefetch" --opt target="$1" \
      --opt build-arg:PYTHON="$py" --opt build-arg:GIT="$gi" --opt build-arg:NODE="$no" --opt build-arg:SOURCE_DATE_EPOCH=0 \
      ${2:+--output "type=oci,dest=$2,rewrite-timestamp=true"} 2> "$T/build-$1.log"
  }
  for i in a b; do
    construire outils "$T/outils-$i.tar" || { tail -30 "$T/build-outils.log"; kill "$pid"; exit 1; }
    tar -xOf "$T/outils-$i.tar" index.json | jq -r '.manifests[0].digest' > "$T/outils-$i.digest"
    echo "$i : image $(cat "$T/outils-$i.digest") ($(du -m "$T/outils-$i.tar" | cut -f1) Mo)"
  done
  construire essai || { tail -30 "$T/build-essai.log"; kill "$pid"; exit 1; }
  grep -E '^#[0-9]+ [0-9.]+ ' "$T/build-essai.log" | sed 's/^/     /' | tail -7
  kill "$pid"; wait "$pid" 2>/dev/null || true
  egal "image identique sur deux constructions" "$(cat "$T/outils-a.digest")" "$(cat "$T/outils-b.digest")"
}

depot() { # nom dossier : dépôt git d'un commit, dates fixes
  mkdir -p "$E/depot-$1"; cp -r "$2/." "$E/depot-$1/"
  (cd "$E/depot-$1" && git init -q -b main && git add -A -f && GIT_AUTHOR_DATE="@0 +0000" GIT_COMMITTER_DATE="@0 +0000" git -c user.name=banc -c user.email=banc@localhost \
    -c commit.gpgsign=false commit -q -m banc && git rev-parse HEAD > "$E/$1.commit")
}
image() { # nom options-podman… -- commande : forme de la tâche en service, racine en lecture seule en plus
  local n=$1 o=(); shift
  while [ "$1" != -- ]; do o+=("$1"); shift; done; shift
  mkdir -p "$E/tmp-$n" "$E/sortie-$n"
  podman run --rm --userns=keep-id:uid=65532,gid=65532 --user 65532:65532 --cap-drop=ALL --security-opt=no-new-privileges \
    --read-only --read-only-tmpfs=false -v "$E/tmp-$n:/tmp" -v "$E/sortie-$n:/workspace" -v "$E:/entree:ro" -e SOURCE_DATE_EPOCH=0 "${o[@]}" "$IMG" "$@"
}
code() { local d=0; "$@" || d=$?; echo "code $d"; }
arbre() { (cd "$1" && find . \( -type f -o -type l \) -printf '%P\n' | sort | while read -r f; do echo "$f $(sha256sum < "$f" | cut -c1-64)"; done); }
compare() { # titre a b
  arbre "$2" > "$E/a.txt"; arbre "$3" > "$E/b.txt"
  if [ -s "$E/a.txt" ] && cmp -s "$E/a.txt" "$E/b.txt"; then ok "$1 : $(wc -l < "$E/a.txt") fichiers, arbre $(sha256sum < "$E/a.txt" | cut -c1-16)"
  else ko "$1 : $(wc -l < "$E/a.txt") et $(wc -l < "$E/b.txt") fichiers"; diff "$E/a.txt" "$E/b.txt" | head -10 || true; fi
}
hote() { # nom dépôt paquets node git go npm-cli.js|- : closure sur l'hôte, même binaire, copie neuve des sources
  # dossier nommé « depot » comme dans la tâche : closure donne au composant racine du SBOM le nom du dossier des sources
  mkdir "$E/src-$1"; git clone -q "$E/depot-$2" "$E/src-$1/depot"
  local cli=(-u CLOSURE_NPM_CLI); [ "$7" = - ] || cli=("CLOSURE_NPM_CLI=$7")
  env -u GOROOT "${cli[@]}" SOURCE_DATE_EPOCH=0 CLOSURE_GIT="$5" PATH="$6/bin:$4:/usr/bin:/bin" \
    "$T/closure-a" fetch "$E/src-$1/depot" "$E/hote-$1" "$3" 2>&1 | sed "s#$HOME#~#g; s/^/     /" | tail -4
}

etape_essais() {
  E=$T/essais-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$E"
  . "$T/chemins.env"
  local d P='[{"type": "gomod", "path": "."}, {"type": "npm", "path": "web"}]' N='[{"type": "npm", "path": "."}]'
  podman load -q -i "$T/outils-a.tar" > "$E/load.txt"; podman tag "$(sed 's/^Loaded image: //' "$E/load.txt")" "$IMG"
  egal "digest de l'image chargée" "$(podman image inspect --format '{{.Digest}}' "$IMG")" "$(cat "$T/outils-a.digest")"
  mkdir "$E/sample-app"; git archive HEAD:poc/sample-app | tar -x -C "$E/sample-app"
  depot sample "$E/sample-app"
  depot chalk "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git/npm-chalk/src"
  # contrôle du verrou npm : le programme de la tâche en service, extrait tel quel
  awk '/python3 -I - .*<<.FIN.$/ {a=1; next} a && /^ *FIN$/ {exit} a {sub(/^      /, ""); print}' \
    "$W/poc/bricks/06-deb-sbuild/fermetures/prefetch-gomod.yaml" > "$E/controle.py"
  echo "contrôle du verrou : $(wc -l < "$E/controle.py") lignes extraites de la tâche"
  cat > "$E/tache.sh" <<'FIN'
set -eu
export HOME=/tmp GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0
git clone --quiet --no-checkout "/entree/depot-$1" /tmp/depot
git -C /tmp/depot checkout --quiet --detach "$(cat "/entree/$1.commit")"
[ "$3" = non ] || python3 -I - /tmp/depot "$2" < /entree/controle.py
echo "uid $(id -u) ; $(go version) ; node $(node --version) ; $(git --version)"
closure fetch /tmp/depot /workspace/fermeture "$2"
FIN
  # passages indépendants, lancés ensemble ; journaux lus ensuite
  local cli=$no/lib/node_modules/npm/bin/npm-cli.js
  (hote sample sample "$P" "$NODE_HOTE" /usr/bin/git "$GO_REJEU" - > "$E/j-1.txt" 2>&1) &
  (hote sample-go sample "$P" "$NODE_HOTE" /usr/bin/git "$GODIR" - > "$E/j-7.txt" 2>&1) &
  (hote sample-nix sample "$P" "$no/bin" "$gi/bin/git" "$GODIR" "$cli" > "$E/j-2.txt" 2>&1) &
  (code image sample -- sh /entree/tache.sh sample "$P" oui > "$E/j-3.txt" 2>&1) &
  (hote chalk chalk "$N" "$NODE_HOTE" /usr/bin/git "$GODIR" - > "$E/j-4.txt" 2>&1) &
  (hote chalk-nix chalk "$N" "$no/bin" "$gi/bin/git" "$GODIR" "$cli" > "$E/j-5.txt" 2>&1) &
  (code image chalk -- sh /entree/tache.sh chalk "$N" non > "$E/j-6.txt" 2>&1) &
  (code image reseau --network=none -- sh /entree/tache.sh sample "$P" oui > "$E/reseau.txt" 2>&1) &
  (code image git -e CLOSURE_GIT= -- sh /entree/tache.sh chalk "$N" non > "$E/git.txt" 2>&1) &
  (code image node -e PATH="/usr/local/bin:/usr/local/go/bin:$gi/bin:$py/bin:/bin" -- closure fetch /entree/depot-sample /workspace/fermeture "$P" > "$E/node.txt" 2>&1) &
  (code image npm -e CLOSURE_NPM_CLI= -- sh /entree/tache.sh sample "$P" oui > "$E/npm.txt" 2>&1) &
  (code image verrou -- sh /entree/tache.sh chalk "$N" oui > "$E/verrou.txt" 2>&1) &
  wait
  echo "== sample-app"
  for i in 1 7 2 3; do sed 's/^/     /' "$E/j-$i.txt"; echo; done
  compare "IV-4 hôte et image" "$E/hote-sample" "$E/sortie-sample/fermeture"
  compare "IV-4 hôte et hôte avec node et git de nix" "$E/hote-sample" "$E/hote-sample-nix"
  compare "IV-6 hôte, go 1.27.3 et go 1.27.5" "$E/hote-sample" "$E/hote-sample-go"
  echo "== npm-chalk (dépendances git)"
  for i in 4 5 6; do sed 's/^/     /' "$E/j-$i.txt"; echo; done
  compare "IV-5 hôte et image" "$E/hote-chalk" "$E/sortie-chalk/fermeture"
  compare "IV-5 hôte et hôte avec node et git de nix" "$E/hote-chalk" "$E/hote-chalk-nix"
  echo "== témoins"
  cp -r "$E/hote-sample" "$E/altere"; f=$(find "$E/altere/deps" -type f | sort | head -1); chmod u+w "$f"; printf x >> "$f"
  compare "témoin de la comparaison (KO attendu)" "$E/hote-sample" "$E/altere"
  echo "IV-7 sans réseau : $(tail -1 "$E/reseau.txt") ; $(grep -m1 EAI_AGAIN "$E/reseau.txt" | cut -c1-200)"
  echo "IV-7 sans CLOSURE_GIT : $(tail -1 "$E/git.txt") ; $(grep -m1 'git missing' "$E/git.txt" | cut -c1-200)"
  echo "IV-7 sans node : $(tail -1 "$E/node.txt") ; $(grep -m1 'node not found' "$E/node.txt" | cut -c1-200)"
  echo "IV-7 sans CLOSURE_NPM_CLI : $(tail -1 "$E/npm.txt") ; $(grep -m1 'npm-cli.js not found' "$E/npm.txt" | cut -c1-260)"
  echo "IV-8 contrôle du service sur npm-chalk : $(tail -1 "$E/verrou.txt") ; $(grep -m1 '^refusé' "$E/verrou.txt" | cut -c1-200)"
}

etape_facade() { # IV-9 : la ligne de commande de la tâche en service (hermeto fetch-deps), par closure, sur l'hôte et dans l'image
  E=$T/facade-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$E/src" "$E/sample-app"
  . "$T/chemins.env"
  local P='[{"type": "gomod", "path": "."}, {"type": "npm", "path": "web"}]'
  git archive HEAD:poc/sample-app | tar -x -C "$E/sample-app"; depot sample "$E/sample-app"
  git clone -q "$E/depot-sample" "$E/src/depot"
  (env -u GOROOT SOURCE_DATE_EPOCH=0 HERMETO_GOMOD__PROXY_URL=https://proxy.golang.org PATH="$GODIR/bin:$NODE_HOTE:/usr/bin:/bin" "$T/closure-a" hermeto fetch-deps \
    --source "$E/src/depot" --output "$E/hote" "$P" > "$E/hote.txt" 2>&1; echo "code $?" >> "$E/hote.txt") &
  (code image facade -e HERMETO_GOMOD__PROXY_URL=https://proxy.golang.org -- sh -c 'git clone -q /entree/depot-sample /tmp/depot && closure hermeto fetch-deps --source /tmp/depot --output /workspace/fermeture "$1"' sh "$P" \
    > "$E/image.txt" 2>&1) &
  wait
  echo "hôte : $(tail -1 "$E/hote.txt") ; image : $(tail -1 "$E/image.txt")"
  # .build-config.json porte le chemin absolu des sources (abspath) : neutralisé des deux côtés, sur des copies
  cp -r "$E/hote" "$E/n-hote"; cp -r "$E/sortie-facade/fermeture" "$E/n-image"; chmod -R u+w "$E/n-hote" "$E/n-image"
  sed -i "s#$E/src/depot#<sources>#g" "$E/n-hote/.build-config.json"; sed -i "s#/tmp/depot#<sources>#g" "$E/n-image/.build-config.json"
  compare "IV-9 façade, hôte et image, chemin des sources neutralisé" "$E/n-hote" "$E/n-image"
}

for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ)"; done
