#!/usr/bin/env bash
# Passage à Go 1.26.12 : téléchargement, SUR ACCORD NOMMÉ DU PROPRIÉTAIRE (ACCORD='<sa réponse>', recopiée au journal). Deux étapes :
#   relever  lit seulement : go.dev/dl/?mode=json (sha256, taille, versions stables plus récentes) et sum.golang.org (h1 du module) ;
#   prendre  archive et signature .asc depuis go.dev, module depuis proxy.golang.org par le go de mise (GOTOOLCHAIN, GOSUMDB).
# Un fichier n'entre dans le dossier final qu'une fois vérifié : sha256 et taille publiés, signature par la clé de Google déjà sur
# l'hôte (07d), h1 égal à celui de sum.golang.org relevé avant. Au premier écart : arrêt, dossier provisoire effacé.
# Dossier final : ~/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/telecharge. Rien dans ~/.cache/supply-chain-poc.
# Répétition (REPETITION=1) : serveurs locaux 127.0.0.1 seulement (fausse base de sommes signée comprise), dossier final et relevé donnés par l'appelant.
# Usage (racine du dépôt) : ACCORD='…' bash <ce fichier> relever|prendre <journal>
set -uo pipefail
export LC_ALL=C
E=${1:-} J=${2:-}
: "${ACCORD:?accord du propriétaire requis (téléchargement)}"
case $E in relever|prendre) ;; *) echo "étape : relever ou prendre"; exit 1 ;; esac
[ -n "$J" ] || { echo "journal requis"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
V=1.26.12 PR=/home/gigi/Documents/git/github/gigi206/supply-chain
GODEV=https://go.dev/dl SUM=https://sum.golang.org PROXY=https://proxy.golang.org GOSUM=sum.golang.org
DEST=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/telecharge
if [ "${REPETITION:-}" = 1 ]; then
  V=${V_REP:?} GODEV=${URL_REP:?}/dl SUM=${SUM_REP:?} PROXY=$URL_REP/proxy GOSUM="${CLE_REP:?} $SUM_REP" DEST=${DEST_REP:?}
  case $URL_REP,$SUM_REP in http://127.0.0.1:*,http://127.0.0.1:*) ;; *) echo "répétition : serveur local seulement"; exit 1 ;; esac
fi
A=go$V.linux-amd64.tar.gz M=v0.0.1-go$V.linux-amd64
CLE=$HOME/.cache/supply-chain-poc/07d/asc-cle/google.gpg SOUS_CLE=0E225917414670F4442C250DFD533C07C264648F
GOM=$(mise -C "$PR" which go) || exit 1
T=$DEST.provisoire
code=1
net() { if [ -d "$T" ]; then chmod -R u+w "$T"; rm -r -f --one-file-system -- "${T:?}"; fi; }
ok() { if [ -n "$3" ] && [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : ${2:-vide} (attendu ${3:-introuvable})"; net; return 1; fi; }
tirer() { curl -fsSL --proto '=https,http' --max-time 600 -o "$2" "$1"; }
relever() {
  test ! -e "$DEST" || { echo "existe déjà : $DEST"; return 1; }
  mkdir -p "$DEST" || return 1
  tirer "$GODEV/?mode=json&include=all" "$DEST/go-dl.json" && tirer "$SUM/lookup/golang.org/toolchain@$M" "$DEST/sum.txt" \
    || { echo "KO   lecture impossible"; find "${DEST:?}" -delete; return 1; }
  local s t h1
  s=$(jq -r --arg f "$A" '.[].files[] | select(.filename == $f) | .sha256' "$DEST/go-dl.json")
  t=$(jq -r --arg f "$A" '.[].files[] | select(.filename == $f) | .size' "$DEST/go-dl.json")
  h1=$(awk -v v="$M" '$1 == "golang.org/toolchain" && $2 == v {print $3}' "$DEST/sum.txt")
  if ! [[ $s =~ ^[0-9a-f]{64}$ && $t =~ ^[0-9]+$ && $h1 =~ ^h1:[A-Za-z0-9+/]{43}=$ ]]; then
    echo "KO   relevé incomplet : sha256 « $s », taille « $t », h1 « $h1 »"; find "${DEST:?}" -delete; return 1; fi
  printf 'sha256\t%s\ntaille\t%s\nh1\t%s\n' "$s" "$t" "$h1" | tee "$DEST/releve.tsv"
  echo "versions stables publiées, de la plus récente à la plus ancienne : $(jq -r '[.[] | select(.stable) | .version][:8] | join(", ")' "$DEST/go-dl.json")"
}
prendre() {
  local s t h1
  test -s "$DEST/releve.tsv" || { echo "relevé absent : jouer relever d'abord"; return 1; }
  test ! -e "$DEST/$A" -a ! -e "$DEST/gomodcache" || { echo "déjà pris : $DEST"; return 1; }
  s=$(awk '$1 == "sha256" {print $2}' "$DEST/releve.tsv") t=$(awk '$1 == "taille" {print $2}' "$DEST/releve.tsv") h1=$(awk '$1 == "h1" {print $2}' "$DEST/releve.tsv")
  net; mkdir -p "$T"
  tirer "$GODEV/$A" "$T/$A" && tirer "$GODEV/$A.asc" "$T/$A.asc" || { echo "KO   téléchargement de l'archive"; net; return 1; }
  ok "taille de l'archive" "$(stat -c %s "$T/$A")" "$t" || return 1
  ok "sha256 de l'archive" "$(sha256sum < "$T/$A" | cut -c1-64)" "$s" || return 1
  ok "signature .asc (clé de Google)" "$(gpgv --keyring "$CLE" --status-fd 1 "$T/$A.asc" "$T/$A" 2>/dev/null | awk '$2 == "VALIDSIG" {print $3}')" "$SOUS_CLE" || return 1
  mkdir -p "$T/maison"
  env -i PATH=/usr/bin:/bin HOME="$T/maison" GOMODCACHE="$T/gomodcache" GOTOOLCHAIN="go$V" GOPROXY="$PROXY" GOSUMDB="$GOSUM" "$GOM" version 2>&1 | tail -15
  ok "h1 du module" "$(cat "$T/gomodcache/cache/download/golang.org/toolchain/@v/$M.ziphash" 2>/dev/null)" "$h1" || return 1
  ok "version de la toolchain" "$(env -i HOME="$T/maison" GOTOOLCHAIN=local "$T/gomodcache/golang.org/toolchain@$M/bin/go" version 2>/dev/null)" "go version go$V linux/amd64" || return 1
  mv "$T/$A" "$T/$A.asc" "$T/gomodcache" "$DEST/" && net
  echo "pris dans $DEST : $(du -sm "$DEST" | cut -f1) Mo"
}
{
echo "# telecharger.sh $E, Go $V, $(date -u +%FT%TZ)${REPETITION:+, RÉPÉTITION sur $URL_REP}"
echo "accord du propriétaire (verbatim) : « $ACCORD »"
if "$E"; then code=0; echo "bilan : fait"; else echo "bilan : ARRÊT"; fi
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
exit $code
