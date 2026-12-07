#!/usr/bin/env bash
# Chapitre gomod par le vrai go : GM36 (cadrage-gomod-binaire.md). Façade, mandataire de banc en mode copie (captures du vrai
# Nexus), --redirige sur le zip de go-ini v1.67.0, sous unshare -rn, go-yq. go 1.27.3 de outils:go-1.27.
# Usage : bash gomod_redirige.sh <binaire closure> <dossier neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
G=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
mkdir -p "$W/bin" "$W/maison"; ln -s "$B" "$W/bin/hermeto"
bash "$BANC/ac_banc.sh" "$W/tls"
cp -r "$F/go-yq/depot" "$W/source"
for cas in temoin redirige; do
  o=(); [ $cas = redirige ] && o=(--redirige /github.com/go-ini/ini/@v/v1.67.0.zip)
  unshare -rn bash -c 'ip link set lo up
    python3 -I "$1/mandataire_banc.py" 18443 "$2" "$3.journal" "$4/tls/srv.pem" "$4/tls/srv.key" copie "${@:6}" > /dev/null 2>&1 &
    p=$!; sleep 1
    env -i HOME="$4/maison" PATH="$4/bin:$5:/usr/bin:/bin" SSL_CERT_FILE="$4/tls/ac.pem" \
      HERMETO_GOMOD__PROXY_URL=https://127.0.0.1:18443/repository/go-proxy/ \
      "$4/bin/hermeto" fetch-deps "{\"type\": \"gomod\"}" --source "$4/source" --output "$3/output" > "$3.log" 2>&1
    r=$?; kill $p; wait $p 2>/dev/null; exit $r' _ "$BANC" "$CAP" "$W/$cas" "$W" "$G" "${o[@]}"
  r=$?
  echo "== $cas : code $r ; requêtes $(awk '{print $1}' "$W/$cas.journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; hors du préfixe : $(grep -c ' /hors-prefixe/' "$W/$cas.journal") ; zips écrits $(find "$W/$cas/output/deps/gomod" -name '*.zip' 2>/dev/null | wc -l)"
  grep -E '302|hors-prefixe' "$W/$cas.journal" | head -3
  grep -m2 -E 'ERROR|refused' "$W/$cas.log" | cut -c1-200
done
