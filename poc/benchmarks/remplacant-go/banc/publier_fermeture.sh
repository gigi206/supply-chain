#!/usr/bin/env bash
# La version 2 signée de publier-fermeture (26/11, fermer.py) suffit-elle à closure ? À sec : ni cluster, ni vrai Zot, rien de signé
# (cadrage-publier-fermeture.md, PF-1 à PF-8). Réseau : proxy.golang.org et registry.npmjs.org, pour les deux passages de closure.
# Usage (racine du worktree) : bash publier_fermeture.sh
set -uo pipefail
export LC_ALL=C KUBECONFIG=/dev/null
W=$(pwd); RG=$W/poc/benchmarks/remplacant-go; B=$W/poc/bricks; R=$HOME/.cache/supply-chain-argo-l3/remplacant-go
V1=$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml; V2=$W/poc/benchmarks/fermetures/tache/publier-fermeture.v2.signee.yaml
PUB=$HOME/.cache/supply-chain-poc/08/pki/taches.pub; MIROIR=$HOME/.cache/supply-chain-argo-l3/tache/forgejo/sample-app.git
GO5=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.5.linux-amd64
HERMETO=$HOME/.cache/supply-chain-poc/08/travail/construction/relu-fermeture   # fermeture de Hermeto relue de Zot le 01/12, lue seulement
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; PAQUETS='[{"type": "gomod"}, {"type": "npm", "path": "web"}]'; LOCALE=localhost/essai-publier-fermeture:banc
N=0; KO=0
egal() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); fi; }
h() { sha256sum < "$1" | cut -c1-64; }
T=$(mktemp -d "$R/publier.XXXXXX"); IMG=
fin() { [ -z "$IMG" ] || podman rmi -f "$IMG" "$LOCALE" > /dev/null 2>&1; chmod -R u+w "${T:?}"; rm -r -f --one-file-system -- "${T:?}"; }; trap fin EXIT
echo "# publier_fermeture.sh, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
for v in "$V1" "$V2"; do egal "${v##*/}, clé des tâches" "$(tkn task verify "$v" -K "$PUB" 2>&1 | grep -c 'passes verification')" 1; done

echo "## PF-1 sortie de closure sur l'hôte"
. "$R/image-prefetch/chemins.env"
ferme() { # <sources> <sortie>
  env -u GOROOT CLOSURE_GIT="$gi/bin/git" CLOSURE_NPM_CLI="$no/lib/node_modules/npm/bin/npm-cli.js" SOURCE_DATE_EPOCH="$(git -C "$1" log -1 --format=%ct)" \
    PATH="$GO5/bin:$no/bin:/usr/bin:/bin" "$R/en-vigueur/closure-a1f65bbb" fetch "$1" "$2" "$PAQUETS" > "$2.txt" 2>&1; }
mkdir -p "$T/s" "$T/r"; for x in s r; do git clone -q "$MIROIR" "$T/$x/sample-app"; git -C "$T/$x/sample-app" checkout -q --detach "$COMMIT"; done
ferme "$T/s/sample-app" "$T/saine"; egal "code, fermeture saine" $? 0
egal bom.json "$(h "$T/saine/bom.json")" c506711358ce5f08178c6544dd58837195530ae396468ff7c89e4a821390580f
egal bom.spdx.json "$(h "$T/saine/bom.spdx.json")" 1270c99aff6f152dc035bec775193d7087f4322913e847544ea05533625e4bf2
egal closure.json "$(h "$T/saine/closure.json")" 7fcd4ed9352ff9144573f37ac7b35c8c359f90993bc90aa11f3647245b2b05b2
gs=$(git -C "$T/r/sample-app" ls-files | grep 'go.sum$' | head -1); /usr/bin/python3 -I - "$T/r/sample-app/$gs" <<'P'
import re, sys
t = open(sys.argv[1]).read()
n, k = re.subn(r"(v\d\S* h1:)(.)", lambda m: m[1] + ("A" if m[2] != "A" else "B"), t, count=1)
assert k == 1 and n != t; open(sys.argv[1], "w").write(n)
P
ferme "$T/r/sample-app" "$T/refusee"; egal "code, go.sum modifié ($gs)" $? 2

echo "## PF-3 chemins des sorties de closure gardées sur l'hôte"
find "$R" -maxdepth 7 -name closure.json -printf '%h\n' | grep -v "^$T" | sort > "$T/sorties"
while read -r d; do find "$d/deps/gomod" "$d/deps/npm" -type f -printf '%P\n' 2>/dev/null; done < "$T/sorties" > "$T/chemins"
egal "chemins avec espace, « : » ou *?[ (sur $(wc -l < "$T/chemins") chemins, $(wc -l < "$T/sorties") sorties)" "$(grep -c '[][:space:]:*?[]' "$T/chemins")" 0

SBOM_ZOT=$(mise which zot) SBOM_COSIGN=$(mise which cosign) SBOM_ORAS=$(mise which oras); export SBOM_ZOT SBOM_COSIGN SBOM_ORAS
/usr/bin/unshare -rnmpf --kill-child /usr/bin/python3 -I "$RG/banc/publier_fermeture.py" "$T" "$V1" "$V2"; egal "partie publication, code" $? 0

echo "## PF-4 consommateurs, sans réseau, sur l'arbre relu et sur la fermeture de Hermeto"
IMG=$(podman load -q -i "$R/image-prefetch/outils-a.tar" | sed 's/^Loaded image: //'); podman tag "$IMG" "$LOCALE"
etape() { /usr/bin/python3 -I - "$1" "$2" <<'P'
import sys, yaml
s, = [p["script"] for p in yaml.safe_load(open(sys.argv[1], encoding="utf-8"))["spec"]["steps"] if p["name"] == "assemblage"]
s = s.replace("$(workspaces.sortie.path)", "/workspace/sortie")
assert not any(x in s for x in ("$(params.", "$(results.", "$(workspaces."))
open(sys.argv[2], "w", encoding="utf-8").write(s)
P
chmod 555 "$2"; }
etape "$B/06-deb-sbuild/deb/preparer-deb.signee.yaml" "$T/deb.sh"; etape "$B/05-rpm-mock/construction/preparer-rpm.signee.yaml" "$T/rpm.sh"
cat > "$T/image.sh" <<'S'
#!/bin/sh
# la commande RUN de construire-image, telle quelle ; deps/ monté où BuildKit le monte
set -eu
cp -r /workspace/sortie/entrees/src /tmp/src; cd /tmp/src; export HOME=/tmp
GOPROXY=file:///deps/deps/gomod/pkg/mod/cache/download GOMODCACHE=/tmp/mod GOCACHE=/tmp/cache CGO_ENABLED=0 \
  go build -trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0" -o /workspace/sortie/sample-app .
rm -r /workspace/sortie/entrees/src
S
chmod 555 "$T/image.sh"
for v in deb rpm image; do
  for f in closure hermeto; do
    d=$T/$v-$f; mkdir -p "$d/entrees/src" "$d/entrees/packaging" "$d/entrees/fermeture" "$d-tmp"
    git --git-dir="$MIROIR" archive "$COMMIT" | tar -x -C "$d/entrees/src"
    [ $f = closure ] && src=$T/relue || src=$HERMETO
    cp -r "$src" "$d/entrees/sources"; cp -r "$W/poc/packaging/debian" "$W"/poc/packaging/{verrou-deb.txt,verrou-rpm.json,sample-app.spec} "$d/entrees/packaging/"
    if [ $v = image ]; then mkdir -p "$d/entrees/src/web/dist"; echo banc > "$d/entrees/src/web/dist/index.html"; fi
    podman run --rm --network=none --cpus=1 --memory=512m --memory-swap=512m --cap-drop=ALL --security-opt=no-new-privileges --userns=keep-id:uid=65532,gid=65532 --user=65532 \
      -v "$d:/workspace/sortie" -v "$d-tmp:/tmp" -v "$src:/deps:ro" -v "$T/$v.sh:/script:ro" --entrypoint /script "$LOCALE" > "$d.txt" 2>&1; echo "code $?" >> "$d.txt"
    egal "$v, fermeture de $f" "$(tail -1 "$d.txt")" "code 0"; tail -3 "$d.txt" | head -2 | cut -c1-220 | sed 's/^/     /'
  done
  if [ $v = image ]; then egal "binaire de la voie image, closure = Hermeto" "$(h "$T/image-closure/sample-app")" "$(h "$T/image-hermeto/sample-app")"
  else N=$((N + 1)); if diff -r "$T/$v-closure/entrees" "$T/$v-hermeto/entrees" > "$T/diff"; then echo "OK   $v, entrées égales à l'octet : $(find "$T/$v-closure/entrees" -type f | wc -l) fichiers"; else echo "KO   $v, entrées différentes"; head "$T/diff"; KO=$((KO + 1)); fi; fi
done

echo "## PF-8 le compte de s4b.sh:304 (« 8 6 1 » avec Hermeto)"
egal "compte avec closure" "$(find "$T/relue" -type f | wc -l) $(find "$T/relue/deps/gomod" -type f | wc -l) $(find "$T/relue/deps/npm" -type f | wc -l)" "7 3 1"
echo "## bilan : $N contrôles, $KO écart(s), fin $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
