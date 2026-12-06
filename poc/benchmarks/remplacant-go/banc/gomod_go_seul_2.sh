#!/usr/bin/env bash
# Chapitre gomod par le vrai go : mesures de go seul qui manquaient avant le code (cadrage-gomod-binaire.md, GM22 à GM25).
# Environnement de la section 2 du cadrage, go 1.26.10 de outils:go-toolchain ; chaque passage : copie neuve des sources,
# caches neufs ; le dossier cache/download est analysé (gomod_controle.py) avant d'être effacé.
#   GM22 : go-oras, go-yq, réseau réel : .mod et zips face à go.sum, .mod et .info face à la sortie de Hermeto ;
#   GM23 : scénario gomod_workspaces du corpus de Hermeto (paquet workspace_modules/hello), réseau réel ;
#   GM24 : mandataire de banc en mode copie (captures du vrai Nexus), sous unshare -rn, sans puis avec SSL_CERT_FILE ;
#   GM25 : go-oras, une ligne h1: de zip retirée de go.sum, réseau réel.
# Usage : bash gomod_go_seul_2.sh <dossier neuf>   (port 18443 libre dans l'espace réseau neuf de GM24)
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
GO=${GO_BANC:-$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin/go}
GODIR=$(dirname "$GO")
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
HI=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/gomod/scenarios
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
mkdir -p "$W"
"$GO" version
# $1 nom, $2 sources (copiées), $3 sous-dossier où lancer go, $4 réseau (oui|non), $5 sommes (go.sum, go.work.sum : chemins
# relatifs à la copie, séparés par « : »), $6 sortie de Hermeto à comparer (cache/download, ou « - »), puis affectations en plus,
# « -- » et la commande
passage() {
  local n=$1 src=$2 sous=$3 net=$4 sommes=$5 herm=$6; shift 6
  local d=$W/$n extra=()
  while [ "$1" != "--" ]; do extra+=("$1"); shift; done; shift
  mkdir -p "$d/maison"; cp -r "$src" "$d/src"
  local avant; avant=$(cd "$d/src" && find . -name go.mod -o -name go.sum -o -name go.work -o -name go.work.sum | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c1-16)
  local pre=(); [ "$net" = non ] && pre=(unshare -rn)
  (cd "$d/src/$sous" && "${pre[@]}" env -i PATH="$GODIR" HOME="$d/maison" GOENV=off GOTOOLCHAIN=local GOFLAGS= \
    GOPROXY=https://proxy.golang.org GONOPROXY= GOPRIVATE= GONOSUMDB= GOINSECURE= 'GOVCS=*:off' GOSUMDB=sum.golang.org \
    GOAUTH=off GOCACHEPROG= GO111MODULE=on GOWORK=off CGO_ENABLED=0 GOMODCACHE="$d/modcache" GOCACHE="$d/cache" \
    GOPATH="$d/gopath" GOTMPDIR="$d/maison" "${extra[@]}" "$@" > "$d.out" 2> "$d.err")
  local r=$?
  local apres; apres=$(cd "$d/src" && find . -name go.mod -o -name go.sum -o -name go.work -o -name go.work.sum | LC_ALL=C sort | xargs sha256sum | sha256sum | cut -c1-16)
  echo "== $n : code $r ; go.mod, go.sum, go.work, go.work.sum $([ "$avant" = "$apres" ] && echo inchangés || echo CHANGÉS)"
  echo "   $(head -c 240 "$d.err" | tr '\n' ' ')"
  local s=() x rel  # sommes lues dans les sources d'origine (celles d'avant go), jamais dans la copie
  IFS=: read -r -a rel <<< "$sommes"
  for x in "${rel[@]}"; do s+=("$src/$x"); done
  python3 -I "$BANC/gomod_controle.py" "$d/modcache/cache/download" "$herm" "$d.zips" "${s[@]}"
  chmod -R u+w "$d" 2>/dev/null
  rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath"
}

echo "#### GM22 : réseau réel, .mod et zips face à go.sum et à la sortie de Hermeto"
for c in go-oras go-yq; do
  passage "$c" "$F/$c/src" . oui go.sum "$F/$c/hermeto/deps/gomod/pkg/mod/cache/download" -- go mod download -json
done

echo "#### GM23 : scénario gomod_workspaces (go.work de la copie)"
passage workspaces "$HI/gomod_workspaces/in" workspace_modules/hello oui \
  workspace_modules/echo/go.sum:workspace_modules/hello/go.sum:workspace_modules/hi/hiii/go.sum:workspace_modules/go.work.sum - \
  GOWORK="$W/workspaces/src/workspace_modules/go.work" -- go mod download -json
python3 -I - "$HI/gomod_workspaces/out/bom.json" "$W/workspaces.zips" <<'EOF'
import json, sys, urllib.parse
b = json.load(open(sys.argv[1]))
attendu = set()
for c in b["components"]:
    p = c["purl"]
    if "type=module" not in p or "git.example.invalid" in p:
        continue
    nom, ver = urllib.parse.unquote(p.split("?")[0].removeprefix("pkg:golang/")).rsplit("@", 1)
    attendu.add(f"{nom} {ver}")
pris = set(open(sys.argv[2]).read().split("\n")) - {""}
print(f"   GM23 : modules non locaux de Hermeto {len(attendu)} ; zips de go {len(pris)} ; égaux {'oui' if attendu == pris else 'NON'}"
      + ("" if attendu == pris else f" ; Hermeto seul {sorted(attendu - pris)} ; go seul {sorted(pris - attendu)}"))
EOF

echo "#### GM24 : mandataire de banc en mode copie (captures), go-yq, sous unshare -rn"
bash "$BANC/ac_banc.sh" "$W/tls"
for cas in sans-ac avec-ac; do
  ac=(); [ $cas = avec-ac ] && ac=(SSL_CERT_FILE="$W/tls/ac.pem")
  d=$W/gm24-$cas; mkdir -p "$d/maison"; cp -r "$F/go-yq/src" "$d/src"
  unshare -rn bash -c '
    ip link set lo up 2>/dev/null
    python3 -I "$1/mandataire_banc.py" 18443 "$2" "$3.journal" "$4/tls/srv.pem" "$4/tls/srv.key" copie > /dev/null 2>&1 &
    p=$!; sleep 1; shift 4
    "$@"; r=$?; kill $p; wait $p 2>/dev/null; exit $r' _ "$BANC" "$CAP" "$d" "$W" \
    bash -c 'cd "$1/src" && shift && exec "$@"' _ "$d" env -i PATH="$GODIR" HOME="$d/maison" GOENV=off GOTOOLCHAIN=local GOFLAGS= \
      GOPROXY=https://127.0.0.1:18443/repository/go-proxy/ GONOPROXY= GOPRIVATE= GONOSUMDB= GOINSECURE= 'GOVCS=*:off' \
      GOSUMDB=sum.golang.org GOAUTH=off GOCACHEPROG= GO111MODULE=on GOWORK=off CGO_ENABLED=0 GOMODCACHE="$d/modcache" \
      GOCACHE="$d/cache" GOPATH="$d/gopath" GOTMPDIR="$d/maison" "${ac[@]}" go mod download -json > "$d.out" 2> "$d.err"
  echo "== gm24-$cas : code $? ; requêtes au mandataire $(wc -l < "$d.journal" 2>/dev/null || echo 0) : $(cut -d' ' -f1 "$d.journal" 2>/dev/null | sort | uniq -c | tr '\n' ' ')"
  echo "   première requête : $(head -1 "$d.journal" 2>/dev/null) ; $(head -c 240 "$d.err" | tr '\n' ' ')"
  chmod -R u+w "$d" 2>/dev/null; rm -r -f --one-file-system -- "$d/modcache" "$d/cache" "$d/gopath"
done

echo "#### GM25 : go-oras, ligne h1: du zip de dario.cat/mergo v1.0.2 retirée de go.sum"
mkdir -p "$W/src-gm25"; cp -r "$F/go-oras/src/." "$W/src-gm25/"
grep -c '^dario.cat/mergo v1.0.2 h1:' "$W/src-gm25/go.sum"
sed -i '/^dario\.cat\/mergo v1\.0\.2 h1:/d' "$W/src-gm25/go.sum"
grep -c '^dario.cat/mergo v1.0.2' "$W/src-gm25/go.sum"
passage gm25 "$W/src-gm25" . oui go.sum - -- go mod download -json
echo "   GM25 : zip de mergo présent dans la liste de go : $(grep -c '^dario.cat/mergo v1.0.2$' "$W/gm25.zips")"
