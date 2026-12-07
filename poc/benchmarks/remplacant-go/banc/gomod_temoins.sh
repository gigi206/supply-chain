#!/usr/bin/env bash
# Chapitre gomod par le vrai go : témoins des contrôles propres à closure (cadrage-gomod-binaire.md, B5 et GM32). Un « go » de banc,
# placé seul dans le PATH donné à closure, lance le vrai go par son chemin absolu, puis altère ce qu'il a écrit ; closure doit
# refuser, sans rien écrire sous deps/gomod. Plus deux cas de binaire : go absent du PATH, lien « go » vers un autre binaire.
# Projet : sample-app (gomod seul), réseau réel (proxy.golang.org). Usage : bash gomod_temoins.sh <binaire closure> <dossier neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
GO=${GO_BANC:-$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin/go}
R=$(git rev-parse --show-toplevel)
mkdir -p "$W"
rsync -a --exclude node_modules --exclude dist --exclude /sample-app "$R/poc/sample-app/" "$W/src/"
C=github.com/go-chi/chi/v5/@v/v5.2.3
# $1 nom, $2 texte attendu dans un refus, $3 altération (sh, après le vrai go ; D = cache/download)
temoin() {
  local n=$1 attendu=$2 alt=$3 d=$W/$1
  mkdir -p "$d/bin"
  printf '#!/bin/sh\n%s "$@" || exit $?\nD="$GOMODCACHE/cache/download"\n/bin/chmod -R u+w "$D"\n%s\n' "$GO" "$alt" > "$d/bin/go"
  chmod +x "$d/bin/go"
  verifier "$n" "$attendu" "$d/bin"
}
# $1 nom, $2 texte attendu, $3 PATH de closure
verifier() {
  local n=$1 attendu=$2 d=$W/$1
  PATH=$3 "$B" fetch "$W/src" "$d/sortie" '[{"type": "gomod"}]' > "$d.out" 2> "$d.err"; local r=$?
  local ecrits; ecrits=$(find "$d/sortie/deps/gomod" -type f 2>/dev/null | wc -l)
  local raison; raison=$(python3 -I -c 'import json,sys; print(" | ".join(x["reason"] for x in json.load(open(sys.argv[1]))["refused"]))' "$d/sortie/closure.json" 2>/dev/null)
  local reste; reste=$(find "$d/sortie" -maxdepth 1 -name 'tmp-go' | wc -l)
  if [ $r = 2 ] && [ "$ecrits" = 0 ] && [ "$reste" = 0 ] && grep -qF -- "$attendu" <<< "$raison"; then echo -n "OK "; else echo -n "KO "; fi
  echo "$n : code $r ; fichiers sous deps/gomod $ecrits ; tmp-go laissé $reste ; refus : $(cut -c1-180 <<< "$raison")"
}
"$GO" version
temoin zip-altere "archive: h1 digest mismatch after go" \
  "/usr/bin/python3 -I -c 'import sys; p=sys.argv[1]; b=bytearray(open(p,\"rb\").read()); b[len(b)//2]^=1; open(p,\"wb\").write(b)' \"\$D/$C.zip\""
temoin mod-altere "digest mismatch after go" "printf '// altere\\n' >> \"\$D/$C.mod\""
temoin info-version "Version differs" "printf '{\"Version\":\"v0.0.1\"}' > \"\$D/$C.info\""
temoin zip-hors-sommes "without a line in the sums" "/bin/mkdir -p \"\$D/example.com/extra/@v\" && /bin/cp \"\$D/$C.zip\" \"\$D/example.com/extra/@v/v1.0.0.zip\""
temoin sumdb "go consulted the checksum database" "/bin/mkdir -p \"\$D/sumdb/sum.golang.org/lookup\""
temoin go-sum-change "go changed go.sum" "printf 'example.com/x v1.0.0 h1:AAAA=\\n' >> go.sum"
mkdir -p "$W/vide"; verifier go-absent "go not found in PATH" "$W/vide"
mkdir -p "$W/shim"; ln -s /bin/true "$W/shim/go"; verifier shim "not a go binary" "$W/shim"
echo "sources intactes : $(cmp -s "$R/poc/sample-app/go.sum" "$W/src/go.sum" && cmp -s "$R/poc/sample-app/go.mod" "$W/src/go.mod" && echo oui || echo NON)"
# exécutions pendant un passage sain : closure, puis go seul, sans fils de télémétrie (fichier mode « off » posé par closure)
d=$W/execs; mkdir -p "$d"
PATH=$(dirname "$GO") /usr/bin/strace -f -qq -e trace=execve -o "$d.strace" "$B" fetch "$W/src" "$d/sortie" '[{"type": "gomod"}]' > "$d.out" 2>&1; r=$?
t=$(grep -c 'telemetry \*\*' "$d.strace"); x=$(grep -oE 'execve\("[^"]*"' "$d.strace" | sed 's|.*/||; s|"$||' | sort | uniq -c | tr -s ' ' | tr '\n' ';')
if [ $r = 0 ] && [ "$t" = 0 ]; then echo -n "OK "; else echo -n "KO "; fi
echo "passage sain : code $r ; exécutés :$x fils « ** telemetry ** » $t ; fichiers sous deps/gomod $(find "$d/sortie/deps/gomod" -type f | wc -l)"
