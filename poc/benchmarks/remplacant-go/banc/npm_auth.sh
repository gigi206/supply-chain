#!/usr/bin/env bash
# Mesures NB-ID (cadrage-npm-binaire.md) : identifiants du mandataire npm passés au vrai npm par le userconfig de la copie
# (clé //<hôte>:<port>/<chemin>/:_auth, fichier 0600), registre de banc qui exige l'authentification (--exige-auth).
# Identifiants CANARIS du banc, écrits par ce script, jamais des identifiants réels.
#   ID0 sans identifiants ; ID1 identifiants justes ; ID2 mot de passe faux ;
#   ID3 redirection d'une archive vers 127.0.0.1 sur un autre port, hors du préfixe ;
#   ID4 redirection vers 127.0.0.2 (autre nom d'hôte) ;
#   ID5 entrée https hors registre (127.0.0.1, autre port) avec les identifiants posés ;
#   fuite : chaque canari (identifiant, mot de passe, base64) cherché dans tout le dossier, hors userconfig et fichier exigé.
# Usage : bash npm_auth.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git
P1=18481; P2=18482
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
# second certificat, pour 127.0.0.2 (ID4), signé par la même autorité de banc
(cd "$W/tls" && openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=127.0.0.2 -keyout srv2.key -out srv2.csr 2>/dev/null \
  && sed 's/IP:127.0.0.1/IP:127.0.0.2/' ext > ext2 && openssl x509 -req -in srv2.csr -CA ac.pem -CAkey ac.key -CAcreateserial -days 2 -extfile ext2 -out srv2.pem 2>/dev/null)
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
B64=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0); B64F=$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)
umask 077; printf 'Basic %s' "$B64" > "$W/exige"; umask 022
python3 -I "$BANC/npm_reg_banc.py" "$F/npm-fecha/src/package-lock.json" "$F/npm-fecha/nous/deps/npm" "$W/reg" | sed 's/^/  /'
ln -s . "$W/reg/prefixe"
: > "$W/p1.log"; : > "$W/p2.log"; : > "$W/p3.log"; : > "$W/p4.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" --exige-auth "$W/exige" \
  --redirige prefixe/fecha/-/fecha-4.2.3.tgz "https://127.0.0.1:$P2/fecha/-/fecha-4.2.3.tgz" \
  --redirige prefixe/fecha/-/fecha-4.2.2.tgz "https://127.0.0.2:$P2/fecha/-/fecha-4.2.2.tgz" &
S1=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P2" "$W/p2.log" "$W/tls/srv.pem" "$W/tls/srv.key" &
S2=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P2" "$W/p3.log" "$W/tls/srv2.pem" "$W/tls/srv2.key" --hote 127.0.0.2 &
S3=$!
python3 -I "$BANC/registre_tls.py" "$W/reg" "$((P1 + 2))" "$W/p4.log" "$W/tls/srv.pem" "$W/tls/srv.key" --exige-auth "$W/exige" &
S4=$!; sleep 1
REG="https://127.0.0.1:$((P1 + 2))/prefixe/"   # registre sans redirection (ID0, ID1, ID2, ID5)
REGR="https://127.0.0.1:$P1/prefixe/"          # registre à redirections (ID3, ID4)

npmci() {  # $1 dossier de cas, $2 registre, $3 contenu du userconfig ; sortie : code
  local c=$1; mkdir -p "$c/maison"; : > "$c/vg"
  umask 077; printf '%s' "$3" > "$c/vu"; umask 022
  (cd "$c/copie" && env -i "PATH=/usr/bin:/bin" "HOME=$c/maison" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" timeout 600 \
    "$NODE/node" "$CLI" ci --ignore-scripts --no-audit --no-fund --include=dev --include=optional --include=peer \
    --prefix "$c/copie" --userconfig "$c/vu" --globalconfig "$c/vg" --cache "$c/cache" --registry "$2" \
    --update-notifier=false > "$c/log" 2>&1)
  echo "$?"
}
cle() {  # $1 registre : clé du userconfig pour ce registre, sans le schéma
  printf '%s' "${1#https:}"
}
cas() {  # $1 nom, $2 registre, $3 base64 (vide : aucun identifiant), $4… options de npm_vrais_projet.py
  local n=$1 reg=$2 b=$3; shift 3; local c=$W/$n
  python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$c" "$@" > /dev/null
  local uc=""; [ -n "$b" ] && uc="$(cle "$reg"):_auth=$b"
  local n1 n2 n3 n4; n1=$(wc -l < "$W/p1.log"); n2=$(wc -l < "$W/p2.log"); n3=$(wc -l < "$W/p3.log"); n4=$(wc -l < "$W/p4.log")
  local r; r=$(npmci "$c" "$reg" "$uc")
  echo "$n : code $r ; $(grep -m1 -E 'npm error code' "$c/log") ; droits du userconfig $(stat -c %a "$c/vu")"
  for p in 1 2 3 4; do
    local avant; eval "avant=\$n$p"
    tail -n +"$((avant + 1))" "$W/p$p.log" | sed -E 's/ \[[^]]*\]$//' | sed "s/^/  p$p : /"
  done
}

echo "== NB-ID"
cas ID0 "$REG" ""
cas ID1 "$REG" "$B64"
cas ID2 "$REG" "$B64F"
cas ID3-ID4 "$REGR" "$B64"
U="https://127.0.0.1:$P2/externe/fecha-git.tgz"
python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-fecha" "$W/ext-src" --https-sans "$U" > /dev/null
mkdir -p "$W/reg/externe"; cp "$W/ext-src/externe.tgz" "$W/reg/externe/fecha-git.tgz"
SRI="sha256-$(openssl dgst -sha256 -binary "$W/reg/externe/fecha-git.tgz" | base64 -w0)"
cas ID5 "$REG" "$B64" --https-sans "$U" --sri "$SRI"
kill $S1 $S2 $S3 $S4; wait $S1 $S2 $S3 $S4 2>/dev/null

echo "== fuite des canaris (hors */vu et exige)"
for s in "$LOGIN" "$MDP" "$FAUX" "$B64" "$B64F"; do
  n=$(grep -r -l -a -F -- "$s" "$W" 2>/dev/null | grep -v -E '/vu$|/exige$' | sed "s|$W/||" | tr '\n' ' ')
  echo "  canari ${s:0:10}… : ${n:-aucun fichier}"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
