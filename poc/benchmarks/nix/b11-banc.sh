#!/usr/bin/env bash
# Banc B11 (26/11/2026) : signature du cache Nix par Transit, sur un OpenBao 2.7.2 JETABLE (mode dev, 127.0.0.1:18200).
# Prédictions P1, T1 à T7 : resultats/b11-predictions.md (écrites et commitées avant). Rien du cluster n'est lu ni écrit.
# Les jetons (racine du mode dev, signataire) restent dans ~/.cache/supply-chain-poc/nix-b11/secrets (0600), lus par
# tools/secrets-depot.sh ; ils ne passent jamais en argument et ne sont jamais affichés. Serveur arrêté à la sortie.
# Usage : poc/benchmarks/nix/b11-banc.sh > poc/benchmarks/nix/resultats/b11.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
ICI=$PWD
BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
BAO_SHA256=9c5f36287c673f386e1533e9c044169a248e4ee50dd54810fa766e95bd41b788
W=$HOME/.cache/supply-chain-poc/nix-b11
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
B8=$HOME/.cache/supply-chain-poc/nix-cache/cache
ANCIENNE=$(cat cache/cle-publique.txt)
NOM=poc-nix-bao-1
A=https://127.0.0.1:18200
echo "début : $(date -u +%FT%TZ)"
[ "$(sha256sum < "$BAO" | cut -c1-64)" = "$BAO_SHA256" ] && echo "OK   bao : sha256 $BAO_SHA256 ; $("$BAO" version)" || { echo "KO   sha256 de bao"; exit 1; }

# Dossier neuf (les stores vierges d'un passage précédent sont en lecture seule).
for d in racine-a racine-b; do [ -d "$W/$d" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b11/$d"; done
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b11"
mkdir -p "$W/tls" "$W/xdg-a" "$W/xdg-b" "$W/ossl"; (umask 077 && mkdir -p "$W/secrets/bao-home")
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$W/audit.log" > "$W/audit.hcl"
# La sortie du mode dev affiche le jeton racine : elle va dans secrets/.
HOME=$W/secrets/bao-home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$W/tls" -dev-listen-address=127.0.0.1:18200 \
  -config="$W/audit.hcl" > "$W/secrets/bao.out" 2>&1 & bp=$!
trap 'kill $bp 2>/dev/null; wait $bp 2>/dev/null' EXIT
for _ in $(seq 80); do [ -s "$W/tls/vault-ca.pem" ] && [ -s "$W/secrets/bao-home/.vault-token" ] && break; sleep 0.25; done
CA=$W/tls/vault-ca.pem
rb() { HOME=$W/secrets/bao-home BAO_ADDR=$A BAO_CACERT=$CA "$BAO" "$@"; }   # racine du banc (jeton lu dans ~/.vault-token)
for _ in $(seq 40); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
echo "OpenBao du banc : $(rb status -format=json | jq -r '"version \(.version), scellé \(.sealed), stockage \(.storage_type)"') ; audit : $(rb audit list -format=json | jq -r 'keys | join(",")')"
# En-têtes curl (0600) : le jeton ne passe ni en argument ni à l'écran.
printf 'X-Vault-Token: %s\n' "$(cat "$W/secrets/bao-home/.vault-token")" > "$W/secrets/racine.entete"
api() { # api <racine|signature> <méthode> <chemin> [corps JSON] : code HTTP en dernière ligne
  local q=$1 m=$2 p=$3; shift 3
  local corps=(); [ -n "${1:-}" ] && corps=(--data-binary "$1")
  curl -s -S -X "$m" --cacert "$CA" -H @"$W/secrets/$q.entete" -H 'Content-Type: application/json' "${corps[@]}" -w '\n%{http_code}\n' "$A/v1/$p"
}
code() { tail -1; }

echo "## P1 : pose (la liste qui serait soumise pour le cluster)"
rb secrets enable -path=nix-transit -description="Banc B11 : signature du cache Nix" transit
rb secrets tune -audit-non-hmac-request-keys=input nix-transit/
echo "     nix-transit/ : audit_non_hmac_request_keys = $(rb read -format=json sys/mounts/nix-transit/tune | jq -c .data.audit_non_hmac_request_keys)"
rb write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false > /dev/null
rb policy write nix-signature b11/nix-signature.hcl
umask 077; rb token create -policy=nix-signature -no-default-policy -ttl=30m -format=json | jq -r .auth.client_token > "$W/secrets/signature.token"; umask 022
printf 'X-Vault-Token: %s\n' "$(cat "$W/secrets/signature.token")" > "$W/secrets/signature.entete"; chmod 600 "$W/secrets/signature.entete"
echo "     clé cache : $(rb read -format=json nix-transit/keys/cache | jq -r '.data | "type=\(.type) exportable=\(.exportable) allow_plaintext_backup=\(.allow_plaintext_backup) deletion_allowed=\(.deletion_allowed) latest_version=\(.latest_version) supports_signing=\(.supports_signing)"')"
printf '{"token":"%s"}' "$(cat "$W/secrets/signature.token")" > "$W/secrets/lookup.json"; chmod 600 "$W/secrets/lookup.json"
echo "     jeton signataire : $(api racine POST auth/token/lookup @"$W/secrets/lookup.json" | sed '$d' | jq -r '.data | "politiques=\(.policies|join(",")) ttl=\(.ttl) utilisations=\(.num_uses)"')"
# Témoins : une autre clé dans nix-transit/, et transit/ avec vex (ecdsa-p256), comme sur le cluster.
rb write -f nix-transit/keys/autre type=ed25519 > /dev/null
rb secrets enable transit > /dev/null; rb write -f transit/keys/vex type=ecdsa-p256 > /dev/null
echo "     témoins : nix-transit/keys = $(rb list -format=json nix-transit/keys | jq -c .) ; transit/keys = $(rb list -format=json transit/keys | jq -c .)"

echo "## T1 : clé publique"
P=$(rb read -format=json nix-transit/keys/cache | jq -r '.data.keys["1"].public_key')
echo "     public_key : $P ($(printf %s "$P" | base64 -d | wc -c) octets décodés)"
PUB="$NOM:$P"; echo "$PUB" > "$W/cle-publique-bao.txt"

echo "## Données : mini-cache sans signature, depuis le store de B7"
K=$(nix path-info --store "$B7" --all | grep -E -- '-kaem-unwrapped-1\.9\.1$' | tail -1)
BW=$(nix path-info --store "$B7" --all | grep -E -- '-binutils-wrapper-2\.46-info$' | tail -1)
H0=$(nix path-info --store "$B7" --all | grep -E -- '-hex0-seed$' | tail -1)
nix copy --from "$B7" --to "file://$W/mini?compression=zstd" "$K" "$BW" "$H0" 2>&1 | tail -1
echo "     narinfo : $(ls "$W/mini"/*.narinfo | wc -l) ; lignes Sig : $(cat "$W/mini"/*.narinfo | grep -c '^Sig:') ; lignes CA : $(cat "$W/mini"/*.narinfo | grep -c '^CA:')"
for f in "$W/mini"/*.narinfo; do echo "     $(sed -n 's/^StorePath: \/nix\/store\/[a-z0-9]*-//p' "$f") : références $(sed -n 's/^References: *//p' "$f" | wc -w)"; done

echo "## T2b puis T2 : signature par lot (sans écrire), puis unitaire (écrite)"
python3 -I b11-signer.py signer "$W/mini" "$NOM" "$A" "$CA" "$W/secrets/signature.token" lot 2 "$W/sigs-lot.txt" lire
python3 -I b11-signer.py signer "$W/mini" "$NOM" "$A" "$CA" "$W/secrets/signature.token" unitaire 0 "$W/sigs-unitaire.txt" ecrire
cmp -s "$W/sigs-lot.txt" "$W/sigs-unitaire.txt" && echo "T2b signatures par lot : IDENTIQUES aux unitaires" || echo "T2b signatures par lot : DIFFÉRENTES"
python3 -I b11-signer.py verifier "$W/mini" "$PUB" "$W/ossl"

echo "## T3 : nix store verify du mini-cache"
XDG_CACHE_HOME=$W/xdg-a nix store verify --store "file://$W/mini" --all --trusted-public-keys "$PUB" 2>&1 | tail -3; echo "     clé $NOM seule : code ${PIPESTATUS[0]}"
XDG_CACHE_HOME=$W/xdg-b nix store verify --store "file://$W/mini" --all --trusted-public-keys "$ANCIENNE" 2>&1 | sed 's/^/     | /' | cut -c1-200; echo "     clé poc-nix-cache-1 seule : code ${PIPESTATUS[0]}"

echo "## T4 : substitution dans un store vierge"
if XDG_CACHE_HOME=$W/xdg-a nix copy --from "file://$W/mini" --to "local?root=$W/racine-a" --option trusted-public-keys "$PUB" --option require-sigs true "$K" "$BW" "$H0" 2> "$W/t4a.err"; then
  echo "     clé $NOM seule : RÉUSSIE ; chemins dans le store : $(nix path-info --store "local?root=$W/racine-a" --all | wc -l)"; else echo "     clé $NOM seule : ÉCHEC : $(grep -m1 error "$W/t4a.err" | cut -c1-200)"; fi
if XDG_CACHE_HOME=$W/xdg-b nix copy --from "file://$W/mini" --to "local?root=$W/racine-b" --option trusted-public-keys "$ANCIENNE" --option require-sigs true "$K" 2> "$W/t4b.err"; then
  echo "     clé poc-nix-cache-1 seule, kaem-unwrapped : ACCEPTÉE"; else echo "     clé poc-nix-cache-1 seule, kaem-unwrapped : REFUSÉE : $(grep -m1 error "$W/t4b.err" | cut -c1-200)"; fi

echo "## T7 : re-signature d'une copie du cache de B8"
avant=$(cat "$B8"/*.narinfo | sha256sum | cut -c1-16)
mkdir -p "$W/cache-b8"; cp -al "$B8/nar" "$W/cache-b8/nar"; cp "$B8/nix-cache-info" "$W/cache-b8/"
for f in "$B8"/*.narinfo; do grep -v '^Sig: ' "$f" > "$W/cache-b8/${f##*/}"; done
echo "     copie : $(ls "$W/cache-b8"/*.narinfo | wc -l) narinfo sans Sig ($(cat "$W/cache-b8"/*.narinfo | grep -c '^Sig:') ligne Sig), NAR par liens physiques"
python3 -I b11-signer.py signer "$W/cache-b8" "$NOM" "$A" "$CA" "$W/secrets/signature.token" lot 250 "$W/sigs-b8.txt" ecrire
python3 -I b11-signer.py verifier "$W/cache-b8" "$PUB" "$W/ossl" | head -3
t0=$(date +%s)
XDG_CACHE_HOME=$W/xdg-a nix store verify --store "file://$W/cache-b8" --all --trusted-public-keys "$PUB" > "$W/t7.out" 2>&1; c=$?
echo "     nix store verify --all, clé $NOM seule : code $c en $(( $(date +%s) - t0 )) s ; $(grep -c -i -E 'error|lacks|untrusted' "$W/t7.out") ligne(s) d'erreur"
tail -2 "$W/t7.out" | sed 's/^/     | /' | cut -c1-200
apres=$(cat "$B8"/*.narinfo | sha256sum | cut -c1-16)
[ "$avant" = "$apres" ] && echo "     cache de B8 inchangé (narinfo $avant)" || echo "KO   cache de B8 modifié : $avant → $apres"

echo "## T5 : ce que permet le jeton nix-signature"
E=$(printf %s 'banc B11' | base64)
t5() { echo "     $1 : HTTP $(api signature "$2" "$3" "${4:-}" | code)"; }
t5 "lecture de nix-transit/keys/cache" GET nix-transit/keys/cache
t5 "signature par cache" POST nix-transit/sign/cache "{\"input\":\"$E\"}"
t5 "signature par nix-transit/autre" POST nix-transit/sign/autre "{\"input\":\"$E\"}"
t5 "signature par transit/vex" POST transit/sign/vex "{\"input\":\"$E\"}"
t5 "export de cache" GET nix-transit/export/signing-key/cache
t5 "configuration de cache (exportable)" POST nix-transit/keys/cache/config '{"exportable":true}'
t5 "sauvegarde de cache" GET nix-transit/backup/cache
t5 "rotation de cache" POST nix-transit/keys/cache/rotate '{}'
t5 "création d'un jeton fils" POST auth/token/create '{}'
t5 "révocation de soi" POST auth/token/revoke-self '{}'
t5 "signature par cache après révocation" POST nix-transit/sign/cache "{\"input\":\"$E\"}"
echo "     clé cache après T5 : $(rb read -format=json nix-transit/keys/cache | jq -r '.data | "exportable=\(.exportable) latest_version=\(.latest_version)"')"

echo "## T6 : journal d'audit du banc"
echo "     témoin : signature de transit/vex par la racine : HTTP $(api racine POST transit/sign/vex "{\"input\":\"$E\"}" | code)"
L=$W/audit.log
u=$(jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/cache" and (.request.data.input != null)) | .request.data.input' "$L" | head -1)
python3 -I b11-signer.py empreintes "$W/mini" > "$W/empreintes.txt"
case $u in hmac-sha256:*) echo "     requête unitaire, input : HMAC" ;; *) d=$(printf %s "$u" | base64 -d 2>/dev/null); grep -q -F -x -- "$d" "$W/empreintes.txt" \
  && echo "     requête unitaire, input : EN CLAIR, décodé égal à une empreinte du mini-cache ($(cut -c1-60 <<< "$d")…)" || echo "     requête unitaire, input : en clair mais pas une empreinte : $(cut -c1-60 <<< "$u")" ;; esac
b=$(jq -r 'select(.type=="request" and .request.path=="nix-transit/sign/cache" and (.request.data.batch_input != null)) | .request.data.batch_input | (if type=="array" then .[0].input else . end)' "$L" | head -1)
case $b in hmac-sha256:*) echo "     requête par lot, batch_input[0].input : HMAC" ;; "") echo "     requête par lot : champ absent" ;; *) echo "     requête par lot, batch_input[0].input : EN CLAIR ($(printf %s "$b" | base64 -d 2>/dev/null | cut -c1-60)…)" ;; esac
r=$(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/cache" and (.response.data.signature != null)) | .response.data.signature' "$L" | head -1)
case $r in hmac-sha256:*) echo "     réponse unitaire, signature : HMAC" ;; *) echo "     réponse unitaire, signature : EN CLAIR" ;; esac
v=$(jq -r 'select(.type=="request" and .request.path=="transit/sign/vex" and .auth.display_name=="root") | .request.data.input' "$L" | head -1)
case $v in hmac-sha256:*) echo "     témoin transit/sign/vex (racine), input : HMAC" ;; *) echo "     témoin transit/sign/vex (racine), input : EN CLAIR" ;; esac
echo "     signatures réussies de nix-transit/sign/cache par identité : $(jq -r 'select(.type=="response" and .request.path=="nix-transit/sign/cache" and ((.error // "")=="")) | .auth.display_name' "$L" | sort | uniq -c | awk '{print $2 " " $1}' | paste -sd, -)"

[ -d "$W/racine-a" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b11/racine-a"
[ -d "$W/racine-b" ] && chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b11/racine-b"
echo "fin : $(date -u +%FT%TZ)"
