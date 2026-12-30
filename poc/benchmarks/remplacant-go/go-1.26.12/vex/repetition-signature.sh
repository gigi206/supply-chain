#!/usr/bin/env bash
# Répétition à sec de la signature du VEX de 96f729be par le vrai renouveler.sh (V-7 à V-10). OpenBao 2.7.2 et Zot 2.1.22 jetables sur 127.0.0.1,
# clés et mots de passe jetables ; kubectl est un faux. Montage repris de renouvellement-vex/repetition.sh. Aucun secret du PoC n'est lu, aucune VM.
# Usage : mise -C <principale> exec -- bash <chemin absolu> <journal neuf>
set -uo pipefail; export LC_ALL=C COSIGN_PASSWORD=''
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")/.." && pwd); RV=$(cd "$h/../renouvellement-vex" && pwd); P=/home/gigi/Documents/git/github/gigi206/supply-chain; PRINCIPALE=56b6d199
BASE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12; BAO=$HOME/.cache/supply-chain-poc/07a/bao-2.7.2/bao
I=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv"); DOC=$h/vex/documents/sample-app-${I:0:8}.json; EMP=3926af2cfce7d36d
T=$(umask 077 && mktemp -d "$BASE/vex-sig.XXXXXX"); bp=; N=0 KO=0
trap 'kill ${bp:-} 2> /dev/null; [ -s "$T/zot.pid" ] && kill "$(cat "$T/zot.pid")" 2> /dev/null; sleep 1; chmod -R u+w "$T"; rm -r -f --one-file-system -- "${T:?}"' EXIT
att() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
port() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
{
echo "# repetition-signature.sh, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD), renouveler.sh $(sha256sum < "$RV/renouveler.sh" | cut -c1-12), document $(sha256sum < "$DOC" | cut -c1-16)"
mkdir -p "$T"/{bin,s,zot,dev,home,w,c,pod,j,signes}; git -C "$P" archive "$PRINCIPALE" poc/bricks/07a-sbom-grype poc/bricks/08-trust-plane/stockage/zot.json | tar -x -C "$T/w"; R7=$T/w/poc/bricks/07a-sbom-grype
PB=$(port) PZ=$(port); REG=127.0.0.1:$PZ; for k in root ecriture scan vex prop; do (umask 077; openssl rand -hex 24 | tr -d '\n' > "$T/s/$k"); done
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$T/audit.log" > "$T/audit.hcl"
HOME=$T/home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$T/dev" -dev-root-token-id="$(cat "$T/s/root")" -dev-listen-address="127.0.0.1:$PB" -config="$T/audit.hcl" > "$T/bao.out" 2>&1 & bp=$!
rb() { HOME=$T/home BAO_ADDR=https://127.0.0.1:$PB BAO_CACERT=$(ls "$T"/dev/*ca.pem) BAO_TOKEN=$(cat "$T/s/root") "$BAO" "$@"; }
for _ in $(seq 60); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
att "OpenBao jetable, version du cluster" "$(rb status -format=json | jq -r '"\(.version) \(.sealed)"')" "2.7.2 false"
rb secrets enable transit > /dev/null; rb write -f transit/keys/vex type=ecdsa-p256 > /dev/null; rb read -format=json transit/keys/vex | jq -j '.data.keys["1"].public_key' > "$T/vex.pub"
rb policy write vex-signature "$R7/politique/vex-signature.hcl" > /dev/null; rb auth enable userpass > /dev/null
rb write auth/userpass/users/proprietaire password=@"$T/s/prop" token_policies=vex-signature token_no_default_policy=true token_ttl=15m token_max_ttl=15m > /dev/null
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$T/tls.key" -out "$T/tls.crt" 2> /dev/null
ligne() { (umask 077; printf '%s:%s\n' "$1" "$(mkpasswd -m bcrypt -R 5 -s < "$2")"); }; (umask 077; { ligne poc-ecriture "$T/s/ecriture"; ligne poc-vex "$T/s/vex"; ligne poc-scan "$T/s/scan"; } > "$T/htpasswd")
jq --arg t "$T" --arg p "$PZ" '.storage.rootDirectory=$t+"/zot" | .http.address="127.0.0.1" | .http.port=$p | .http.tls={cert:($t+"/tls.crt"),key:($t+"/tls.key")} | .http.auth.htpasswd.path=$t+"/htpasswd" | .log.output=$t+"/zot.log" | (if .log.audit then .log.audit=$t+"/zot-audit.log" else . end)' "$T/w/poc/bricks/08-trust-plane/stockage/zot.json" > "$T/zot.json"
setsid zot serve "$T/zot.json" > "$T/zot.out" 2>&1 < /dev/null & echo $! > "$T/zot.pid"
cat > "$T/bin/kubectl" <<F
#!/usr/bin/env bash
[ "\$1" = port-forward ] && { echo "Forwarding from 127.0.0.1:$PB -> 8200"; exec sleep 600; }; echo "appel inattendu : \$*" >> "$T/inattendus"; exit 9
F
chmod +x "$T/bin/kubectl"; for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$T/tls.crt" "https://$REG/v2/")" = 200 ] && break; sleep 0.25; done
conf() { (umask 077; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG" "$({ printf '%s:' "$1"; cat "$2"; } | base64 -w0)" > "$T/s/oras-$3.json"); }; conf poc-ecriture "$T/s/ecriture" e; conf poc-scan "$T/s/scan" s
IMG=builds/sample-app@sha256:$I; oras cp --from-oci-layout "$BASE/reference/app-layout@sha256:$I" --to-ca-file "$T/tls.crt" --to-registry-config "$T/s/oras-e.json" "$REG/builds/sample-app:b" > "$T/cp" 2>&1 || cat "$T/cp"
(cd "$T" && cosign generate-key-pair --output-key-prefix scanner > /dev/null 2>&1); cosign signing-config create --out "$T/vide.json" > /dev/null 2>&1
f=$T/ps; mkdir "$f"; cosign attest-blob --key "$T/scanner.key" --signing-config "$T/vide.json" --predicate "$h/resultats/scan-96f729be.json" --type https://supply-chain.example/scan/v1 --bundle "$f/b.json" --hash "$I" --yes sample-app > "$f/log" 2>&1 || cat "$f/log"
O=(--ca-file "$T/tls.crt" --registry-config "$T/s/oras-s.json"); d=$REG/builds/scan/sample-app; printf '{}' > "$f/v.json"; (cd "$f" && oras blob push "${O[@]}" "$d" v.json && oras blob push "${O[@]}" "$d" b.json) > "$f/push" 2>&1
jq -nc --arg b "$(sha256sum < "$f/b.json" | cut -c1-64)" --argjson t "$(wc -c < "$f/b.json")" --argjson s "$(oras manifest fetch --ca-file "$T/tls.crt" --descriptor "$REG/$IMG")" \
  '"application/vnd.dev.sigstore.bundle.v0.3+json" as $m | {schemaVersion: 2, mediaType: "application/vnd.oci.image.manifest.v1+json", artifactType: $m, config: {mediaType: "application/vnd.oci.empty.v1+json", digest: "sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a", size: 2}, layers: [{mediaType: $m, digest: ("sha256:" + $b), size: $t}], subject: $s, annotations: {"dev.sigstore.bundle.content": "dsse-envelope", "dev.sigstore.bundle.predicateType": "https://supply-chain.example/scan/v1"}}' > "$f/m.json"
oras manifest push "${O[@]}" "$d@sha256:$(sha256sum < "$f/m.json" | cut -c1-64)" "$f/m.json" > /dev/null 2>> "$f/push" || cat "$f/push"
cat > "$T/banc.env" <<F
C=$T/c; REG=$REG; CA=$T/tls.crt; CA_BAO=$(ls "$T"/dev/*ca.pem); NOM_TLS=127.0.0.1; RACINE_BAO=/nonexistant; MDP_BAO=$T/s/prop; MDP_VEX=$T/s/vex; HT_VEX=/nonexistant
HTPASSWD=/nonexistant; JOURNAUX=$T/j; SIGNES=$T/signes; CLE_SCANNER_BANC=$T/scanner.pub; CLE_VEX_BANC=$T/vex.pub; export PATH=$T/bin:\$PATH
sur() { echo "ssh appelé" >> "$T/inattendus"; return 9; }
F
S="env BANC=$T/banc.env bash $RV/renouveler.sh signer $DOC"
publies() { curl -sS --cacert "$T/tls.crt" "https://$REG/v2/builds/vex/sample-app/referrers/sha256:$I" | jq -r '.manifests // [] | length'; }
signatures() { jq -r 'select(.type == "response") | .request.path' "$T/audit.log" | grep -c '^transit/sign/vex'; }
echo "## V-7"; $S $EMP > "$T/o" 2>&1; att "sans ACCORD : code, publiés, signatures" "$? $(publies) $(signatures)" "2 0 0"
ACCORD=banc $S 0000000000000000 > "$T/o" 2>&1; att "autre empreinte : code, arrêt, publiés, signatures" "$? $(grep -c "rien n'est signé" "$T/o") $(publies) $(signatures)" "1 1 0 0"
echo "## V-8"; ACCORD=banc $S $EMP > "$T/o" 2>&1; att "signer : code" "$?" 0; sed "s/$REG/<zot>/g; s#$T#<banc>#g; s/^/     /" "$T/o" | cut -c1-260
att "bilan" "$(sed -n 's/^## bilan : \(.* écart(s)\),.*/\1/p' "$T/o")" "13 contrôle(s), 0 écart(s)"; att "énoncés publiés avant ; après" "$(sed -n 's/^énoncés déjà publiés et vérifiés : //p' "$T/o") $(sed -n 's/^OK   relecture.* : //p' "$T/o")" "0 5"
sd() { jq -S 'del(.timestamp) | .statements |= map(del(.timestamp))' "$1"; }; att "copie signée = document, dates à part" "$(cmp -s <(sd "$T/signes/$(basename "$DOC")") <(sd "$DOC") && echo oui || echo non)" oui
echo "## V-9"; vus() { jq -r --arg p "$1" 'select(.type == "response" and ((.auth.policies // []) | index($p))) | .request.path' "$T/audit.log" | grep -c "^$2"; }
att "OpenBao, session du propriétaire : connexions, signatures, révocations" "$(vus vex-signature auth/userpass/login/proprietaire) $(vus vex-signature transit/sign/vex) $(vus vex-signature auth/token/revoke-self)" "1 1 1"
# passage 1 : comptée avec la précédente ; le serveur de développement révoque lui-même son premier jeton racine au démarrage
att "OpenBao, racine : révocations (démarrage du serveur de développement), signatures" "$(vus root auth/token/revoke-self) $(vus root transit/sign/vex)" "1 0"
att "Zot : manifestes écrits par poc-vex" "$(jq -r 'select(.action == "PUT" and .subject == "poc-vex") | .object' "$T/zot-audit.log" | grep '/manifests/' | sed 's#/manifests/.*##' | sort | uniq -c | awk '{print $1, $2}' | paste -sd,)" "1 /v2/builds/vex/sample-app"
att "appels à kubectl hors redirection, ou à ssh" "$(cat "$T/inattendus" 2> /dev/null | wc -l)" 0
echo "## V-10"; fuites() { for s in root prop vex; do grep -l -r -F -f "$T/s/$s" "$T/j" "$T/o" "$T/signes" "$T/audit.log" "$T/zot.log" "$T/zot-audit.log" 2> /dev/null; done | wc -l; }
att "mots de passe et jeton absents des sorties" "$(fuites)" 0; cp "$T/s/vex" "$T/j/temoin"; att "témoin, fuite injectée : vue" "$(fuites)" 1
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; tail -1 "$J" | grep -q ' contrôles, 0 écart(s)'
