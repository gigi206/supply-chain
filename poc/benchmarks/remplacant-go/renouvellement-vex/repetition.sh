#!/usr/bin/env bash
# Répétition à sec de renouveler.sh : Zot 2.1.22 et OpenBao jetables sur 127.0.0.1, clés et mots de passe jetables. Aucun secret du
# PoC n'est lu, aucune VM, aucun réseau. Lancer par : mise -C <principale> exec -- bash <chemin absolu>/repetition.sh
set -uo pipefail; export LC_ALL=C
ici=$(cd "$(dirname "$0")" && pwd); export P=${P:-$HOME/Documents/git/github/gigi206/supply-chain} PRINCIPALE=${PRINCIPALE:-56b6d199}
C=$HOME/.cache/supply-chain-poc; BASE=$HOME/.cache/supply-chain-argo-l3/remplacant-go
T=$(umask 077 && mktemp -d "$BASE/vex-banc.XXXXXX"); n=0; ko=0; bp=
trap 'kill ${bp:-} 2>/dev/null; [ -s "$T/zot.pid" ] && kill "$(cat "$T/zot.pid")" 2>/dev/null; sleep 1; chmod -R u+w "$T"; rm -r -f --one-file-system -- "${T:?}"' EXIT
att() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; ko=$((ko+1)); fi; }
port() { python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'; }
alea() { (umask 077; openssl rand -hex 24 | tr -d '\n' > "$1"); }
echo "# repetition.sh, $(date -u +%FT%TZ), principale $PRINCIPALE"
mkdir -p "$T"/{bin,s,zot,dev,home,w,c/07a,pod}; export COSIGN_PASSWORD=''
git -C "$P" archive "$PRINCIPALE" poc/bricks/07a-sbom-grype poc/bricks/08-trust-plane/stockage/zot.json | tar -x -C "$T/w"; R7=$T/w/poc/bricks/07a-sbom-grype
(cd "$R7/outil" && CGO_ENABLED=0 GOTOOLCHAIN=local GOPROXY=off GOCACHE=$T/gc GOFLAGS=-mod=mod go build -trimpath -buildvcs=false -ldflags "-s -w -buildid=" -o "$T/scan-outil" .)
att "juge" "$(sha256sum < "$T/scan-outil" | cut -c1-16)" 7dde1a8ed457f254

echo "## serveurs jetables"
PB=$(port); PZ=$(port); REG=127.0.0.1:$PZ; BAO=$(type -P bao)
for k in root ecriture scan vex-ancien vex-neuf; do alea "$T/s/$k"; done
printf 'audit "file" "banc" {\n  options {\n    file_path = "%s"\n  }\n}\n' "$T/audit.log" > "$T/audit.hcl"
HOME=$T/home "$BAO" server -dev -dev-tls -dev-tls-cert-dir="$T/dev" -dev-root-token-id="$(cat "$T/s/root")" -dev-listen-address="127.0.0.1:$PB" -config="$T/audit.hcl" > "$T/bao.out" 2>&1 & bp=$!
rb() { HOME=$T/home BAO_ADDR=https://127.0.0.1:$PB BAO_CACERT=$(ls "$T"/dev/*ca.pem) BAO_TOKEN=$(cat "$T/s/root") "$BAO" "$@"; }
for _ in $(seq 60); do rb status > /dev/null 2>&1 && break; sleep 0.25; done
att "OpenBao jetable (le cluster est en 2.7.2)" "$(rb status -format=json | jq -r '"\(.version) \(.sealed)"')" "2.7.4 false"
rb secrets enable transit > /dev/null; rb write -f transit/keys/vex type=ecdsa-p256 > /dev/null; rb read -format=json transit/keys/vex | jq -j '.data.keys["1"].public_key' > "$T/vex.pub"
rb policy write vex-signature "$R7/politique/vex-signature.hcl" > /dev/null; rb auth enable userpass > /dev/null
# proprietaire : mot de passe « perdu » (ancien), le neuf est sur l'hôte
(umask 077; openssl rand -base64 18 | tr -d '\n' > "$T/s/prop-ancien"; openssl rand -base64 18 | tr -d '\n' > "$T/s/prop-neuf")
rb write auth/userpass/users/proprietaire password=@"$T/s/prop-ancien" token_policies=vex-signature token_no_default_policy=true token_ttl=15m token_max_ttl=15m > /dev/null
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$T/tls.key" -out "$T/tls.crt" 2> /dev/null
ligne() { (umask 077; printf '%s:%s\n' "$1" "$(mkpasswd -m bcrypt -R 12 -s < "$2")"); }
(umask 077; { ligne poc-ecriture "$T/s/ecriture"; ligne poc-vex "$T/s/vex-ancien"; ligne poc-scan "$T/s/scan"; } > "$T/htpasswd"; ligne poc-vex "$T/s/vex-neuf" > "$T/s/vex-neuf.ht")
jq --arg t "$T" --arg p "$PZ" '.storage.rootDirectory=$t+"/zot" | .http.address="127.0.0.1" | .http.port=$p | .http.tls={cert:($t+"/tls.crt"),key:($t+"/tls.key")} | .http.auth.htpasswd.path=$t+"/htpasswd" | .log.output=$t+"/zot.log" | (if .log.audit then .log.audit=$t+"/zot-audit.log" else . end)' \
  "$T/w/poc/bricks/08-trust-plane/stockage/zot.json" > "$T/zot.json"
cat > "$T/bin/zot-relance" <<F
#!/usr/bin/env bash
[ -s "$T/zot.pid" ] && { kill "\$(cat "$T/zot.pid")"; while kill -0 "\$(cat "$T/zot.pid")" 2>/dev/null; do sleep 0.1; done; }
setsid $(type -P zot) serve "$T/zot.json" > "$T/zot.out" 2>&1 < /dev/null & echo \$! > "$T/zot.pid"; echo relance >> "$T/relances"
F
printf '#!/usr/bin/env bash\nexec "$@"\n' > "$T/bin/sudo"
printf '#!/usr/bin/env bash\n[ "$*" = "restart zot" ] && exec "%s"; exit 9\n' "$T/bin/zot-relance" > "$T/bin/systemctl"
cat > "$T/bin/kubectl" <<F
#!/usr/bin/env bash
case \$1 in
  exec) while [ "\$1" != -- ]; do shift; done; shift; exec env HOME=$T/pod BAO_ADDR=https://127.0.0.1:$PB BAO_CACERT=$(ls "$T"/dev/*ca.pem) "\$@" ;;
  port-forward) echo "Forwarding from 127.0.0.1:$PB -> 8200"; exec sleep 600 ;;
  get) case \$2 in jobs) cat "$T/jobs.json" ;; pipelineruns*) cat "$T/runs.json" ;; *) exit 9 ;; esac ;;
  *) exit 9 ;;
esac
F
echo '{"items":[{"status":{"succeeded":1}}]}' > "$T/jobs.json"; echo '{"items":[{"status":{"completionTime":"2026-12-28T00:00:00Z"}}]}' > "$T/runs.json"
chmod +x "$T"/bin/*; "$T/bin/zot-relance"
code() { printf 'user = "%s:%s"\n' "$1" "$(cat "$2")" | curl -s -o /dev/null -w '%{http_code}' --cacert "$T/tls.crt" -K - "https://$REG/v2/"; }
for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$T/tls.crt" "https://$REG/v2/")" = 200 ] && break; sleep 0.25; done
att "Zot jetable, comptes d'avant" "$(code poc-ecriture "$T/s/ecriture") $(code poc-vex "$T/s/vex-ancien") $(code poc-vex "$T/s/vex-neuf")" "200 200 401"

conf() { (umask 077; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG" "$({ printf '%s:' "$1"; cat "$2"; } | base64 -w0)" > "$T/s/oras-$3.json"); }
conf poc-ecriture "$T/s/ecriture" e; conf poc-scan "$T/s/scan" s; conf poc-vex "$T/s/vex-ancien" va
IMG=builds/sample-app@sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7; DEB=builds/sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
oras cp --from-oci-layout "$C/08/travail/buildkit/app-layout@${IMG#*@}" --to-ca-file "$T/tls.crt" --to-registry-config "$T/s/oras-e.json" "$REG/${IMG%@*}:b" > "$T/cp1" 2>&1
oras cp --from-oci-layout "$C/07d/openpgp-go-4-entree/layout@${DEB#*@}" --to-ca-file "$T/tls.crt" --to-registry-config "$T/s/oras-e.json" "$REG/${DEB%@*}:b" > "$T/cp2" 2>&1
att "vrais manifestes poussés" "$(for i in $IMG $DEB; do curl -s -o /dev/null -w '%{http_code} ' --cacert "$T/tls.crt" "https://$REG/v2/${i%@*}/manifests/${i#*@}"; done)" "200 200 "

echo "## scan signé à 11 entrées (prédicat du 28/12, sujet changé) et ancien VEX du 01/12"
(cd "$T" && cosign generate-key-pair --output-key-prefix scanner > /dev/null 2>&1); cosign signing-config create --out "$T/vide.json" > /dev/null 2>&1
jq -r .dsseEnvelope.payload "$C/16/u24-s/scan/bundle.json" | base64 -d | jq .predicate > "$T/onze.json"
att "prédicat du 28/12 : entrées" "$(jq '.vulnerabilities | length' "$T/onze.json")" 11
publier_scan() { # image prédicat
  local h=${1##*:} nom=${1#builds/} f=$T/ps; nom=${nom%@*}; rm -rf "$f"; mkdir "$f"
  cosign attest-blob --key "$T/scanner.key" --signing-config "$T/vide.json" --predicate "$2" --type https://supply-chain.example/scan/v1 --bundle "$f/b.json" --hash "$h" --yes "$nom" > "$f/log" 2>&1 || { cat "$f/log"; return 1; }
  local d=$REG/builds/scan/$nom O=(--ca-file "$T/tls.crt" --registry-config "$T/s/oras-s.json"); printf '{}' > "$f/v.json"
  (cd "$f" && oras blob push "${O[@]}" "$d" v.json && oras blob push "${O[@]}" "$d" b.json) > "$f/push" 2>&1
  jq -nc --arg b "$(sha256sum < "$f/b.json" | cut -c1-64)" --argjson t "$(wc -c < "$f/b.json")" --argjson s "$(oras manifest fetch --ca-file "$T/tls.crt" --descriptor "$REG/$1")" \
    '"application/vnd.dev.sigstore.bundle.v0.3+json" as $m | {schemaVersion:2,mediaType:"application/vnd.oci.image.manifest.v1+json",artifactType:$m,config:{mediaType:"application/vnd.oci.empty.v1+json",digest:"sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a",size:2},layers:[{mediaType:$m,digest:("sha256:"+$b),size:$t}],subject:$s,annotations:{"dev.sigstore.bundle.content":"dsse-envelope","dev.sigstore.bundle.predicateType":"https://supply-chain.example/scan/v1"}}' > "$f/m.json"
  oras manifest push "${O[@]}" "$d@sha256:$(sha256sum < "$f/m.json" | cut -c1-64)" "$f/m.json" > /dev/null 2>> "$f/push" || cat "$f/push"
}
publier_scan "$IMG" "$T/onze.json"; publier_scan "$DEB" "$T/onze.json"
cat > "$T/banc.env" <<F
C=$T/c; REG=$REG; CA=$T/tls.crt; CA_BAO=$(ls "$T"/dev/*ca.pem); NOM_TLS=127.0.0.1; RACINE_BAO=$T/s/root; MDP_BAO=$T/s/prop-neuf; MDP_VEX=$T/s/vex-neuf; HT_VEX=$T/s/vex-neuf.ht
BAO=$BAO; BAO_SHA=$(sha256sum < "$BAO" | cut -c1-64); HTPASSWD=$T/htpasswd; ZOT_CONF=$T/w/poc/bricks/08-trust-plane/stockage/zot.json; JOURNAUX=$T/j; SIGNES=$T/signes
CLE_SCANNER_BANC=$T/scanner.pub; CLE_VEX_BANC=$T/vex.pub; export PATH=$T/bin:\$PATH
sur() { bash -c "\$1"; }
F
export CA=$T/tls.crt CLE_SCANNER=$T/scanner.pub CLE_PUBLIQUE=$T/vex.pub SCAN_OUTIL=$T/scan-outil
sv() { bash "$R7/signer-vex.sh" "$@" 2>&1; }
for d in sample-app-f5e6bcb0:$IMG sample-app-deb-17cc214b:$DEB; do git -C "$P" show "$PRINCIPALE:poc/bricks/07a-sbom-grype/vex/${d%%:*}.json" > "$T/ancien-${d%%:*}.json"
  o=$(VAULT_ADDR=https://127.0.0.1:$PB VAULT_CACERT=$(ls "$T"/dev/*ca.pem) VAULT_TOKEN=$(cat "$T/s/root") CONFIG_REGISTRE=$T/s/oras-va.json sv signer "$T/ancien-${d%%:*}.json" "$REG/${d#*:}")
  att "ancien VEX du 01/12 publié (${d%%:*})" "$(grep -c '^PUBLIE|' <<< "$o")" 1; grep '^ECHEANCE|énoncé 0' <<< "$o"; done

R="env BANC=$T/banc.env bash $ici/renouveler.sh"
bilan() { grep -E '^(KO|arrêt|## bilan)' "$T/o"; }
echo "## RV-7 : mot de passe d'OpenBao changé par la racine"
$R mdp-bao > "$T/o" 2>&1; att "sans ACCORD : refus" "$?" 2
clef() { rb read -format=json transit/keys/vex | jq -c .data.keys | sha256sum; }; k0=$(clef)
ACCORD=banc $R mdp-bao > "$T/o" 2>&1; att "mdp-bao : code" "$?" 0; bilan
entrer() { HOME=$T/home BAO_ADDR=https://127.0.0.1:$PB BAO_CACERT=$(ls "$T"/dev/*ca.pem) "$BAO" login -method=userpass -no-store -format=json username=proprietaire password=@"$1" > /dev/null 2>&1; echo $?; }
att "ancien mot de passe refusé, neuf accepté" "$(entrer "$T/s/prop-ancien") $(entrer "$T/s/prop-neuf")" "2 0"; att "clé vex inchangée" "$(clef)" "$k0"
att "changement visible dans l'audit" "$(jq -r 'select(.type=="response") | .request.path' "$T/audit.log" | grep -c -x auth/userpass/users/proprietaire/password)" 1
cp "$T/vex.pub" "$T/vex.vrai"; openssl ecparam -genkey -name prime256v1 -noout 2> /dev/null | openssl pkey -pubout > "$T/vex.pub"
ACCORD=banc $R mdp-bao > "$T/o" 2>&1; att "témoin, autre clé vex : arrêt avant écriture" "$? $(grep -c "rien n'est écrit" "$T/o") $(jq -r 'select(.type=="response") | .request.path' "$T/audit.log" | grep -c -x auth/userpass/users/proprietaire/password)" "1 1 1"; cp "$T/vex.vrai" "$T/vex.pub"

echo "## RV-8 : ligne poc-vex de Zot"
cp "$T/htpasswd" "$T/ht0"; { grep -v '^poc-vex:' "$T/ht0"; cat "$T/s/vex-neuf.ht"; } > "$T/ht1"; cat "$T/ht1" > "$T/htpasswd"; sleep 3
echo "RELEVÉ sans redémarrage, 3 s après l'écriture : ancien $(code poc-vex "$T/s/vex-ancien"), neuf $(code poc-vex "$T/s/vex-neuf")"
cat "$T/ht0" > "$T/htpasswd"; "$T/bin/zot-relance"; sleep 2; r0=$(wc -l < "$T/relances")
echo "## RV-13 : mdp-zot refuse si un travail est en cours ou si la copie existe"
refus() { ACCORD=banc $R mdp-zot > "$T/o" 2>&1; att "$1 : code, arrêt, seul écart, fichier intact" "$? $(grep -c "rien n'est écrit" "$T/o") $(grep -c '^KO' "$T/o") $(grep -c "^KO   $2" "$T/o") $(cmp -s "$T/ht0" "$T/htpasswd" && echo intact)" "1 1 1 1 intact"; }
cp "$T/jobs.json" "$T/jobs.ok"; echo '{"items":[{"status":{"active":1}}]}' > "$T/jobs.json"; refus "Job de scan actif" "Jobs de scan actifs"; cp "$T/jobs.ok" "$T/jobs.json"
cp "$T/runs.json" "$T/runs.ok"; echo '{"items":[{"status":{}}]}' > "$T/runs.json"; refus "run Tekton en cours" "Jobs de scan actifs"; printf '' > "$T/runs.json"; refus "cluster muet" "Jobs de scan actifs"; cp "$T/runs.ok" "$T/runs.json"
echo x > "$T/htpasswd.avant-vex"; refus "copie .avant-vex présente" "copie .avant-vex"; rm "$T/htpasswd.avant-vex"
echo "## RV-8, suite"
ACCORD=banc $R mdp-zot > "$T/o" 2>&1; att "mdp-zot : code" "$?" 0; bilan
att "redémarrages demandés" "$(($(wc -l < "$T/relances") - r0))" 0
att "ancien refusé, neuf accepté, poc-ecriture gardé" "$(code poc-vex "$T/s/vex-ancien") $(code poc-vex "$T/s/vex-neuf") $(code poc-ecriture "$T/s/ecriture")" "401 200 200"
echo "## RV-14 : releve"
$R releve > "$T/o" 2>&1; att "releve sans ACCORD : refus" "$?" 2

echo "## RV-2, RV-3 : renouvellement des deux documents"
for d in sample-app-f5e6bcb0 sample-app-deb-17cc214b; do
  ACCORD=banc $R signer "$ici/documents/$d.json" 0000000000000000 > "$T/o" 2>&1; att "$d, mauvaise empreinte : rien signé" "$? $(grep -c "rien n'est signé" "$T/o")" "1 1"
  ACCORD=banc $R signer "$ici/documents/$d.json" "$(sha256sum < "$ici/documents/$d.json" | cut -c1-16)" > "$T/o" 2>&1; att "$d signé : code" "$?" 0; grep -E '^(KO|SIGNE|PUBLIE|ECHEANCE|OK   (relecture|aucun avis))' "$T/o" | sed "s/$REG/<zot>/g"; done
echo "## RV-4 : témoin, document pas plus récent"
o=$(sv verifier "$T/ancien-sample-app-f5e6bcb0.json" "$REG/$IMG"); att "document du 01/12 rejugé après le neuf : code, avis de renouvellement" "$? $(grep -c '^AVIS|renouvellement' <<< "$o")" "0 5"

echo "## RV-6 : variante avec GO-2026-6824"
dater() { jq --arg h "$(date -u +%FT%TZ)" '.timestamp=$h | .statements |= map(.timestamp=$h)' "$1"; }
for d in sample-app-f5e6bcb0:$IMG sample-app-deb-17cc214b:$DEB; do dater "$ici/documents/${d%%:*}-avec-6824.json" > "$T/six.json"; o=$(sv verifier "$T/six.json" "$REG/${d#*:}"); att "${d%%:*} : 6 énoncés face aux 11 entrées" "$? $(grep -c '^JUGE|exemption, 6 ' <<< "$o")" "0 1"; done
h=$(date -u +%FT%TZ); jq --arg h "$h" '.scannedAt=$h | .vulnerabilities |= map(select(.id != "GO-2026-6824"))' "$T/onze.json" > "$T/dix.json"; publier_scan "$IMG" "$T/dix.json"
dater "$ici/documents/sample-app-f5e6bcb0-avec-6824.json" > "$T/six.json"; o=$(sv verifier "$T/six.json" "$REG/$IMG"); att "témoin, scan sans cette entrée : refus" "$? $(grep -c "REFUS|énoncé dont aucun nom" <<< "$o")" "1 1"

echo "## RV-5 : vrai Grype 0.104.1 (base du 30/11, copie), puis scan-outil predicat"
cp -R "$HOME/.cache/supply-chain-argo-l3/cdx-temoins/grype/db" "$T/db"; mkdir "$T/x"; tar -xf "$C/08/travail/buildkit/app-layout/blobs/sha256/$(jq -r '.layers[0].digest[7:]' "$C/08/travail/buildkit/app-layout/blobs/sha256/${IMG##*:}")" -C "$T/x"
export GRYPE_DB_CACHE_DIR=$T/db GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_CHECK_FOR_APP_UPDATE=false
grype "file:$T/x/sample-app" -q -o cyclonedx-json > "$T/bom0.json" 2> "$T/g.err" || cat "$T/g.err"
# même composant container que le scanner (scan-outil fusion)
jq 'del(.vulnerabilities)' "$T/bom0.json" > "$T/a.json"; "$T/scan-outil" fusion "$T/a.json" "$T/a.json" a b "sc/$IMG" > "$T/bom.json" 2> "$T/f.err" || cat "$T/f.err"
retenir() { rm -rf "$T/vx"; mkdir "$T/vx"; local i=0 f L=(); for f in "$@"; do i=$((i+1)); jq -n --slurpfile d "$f" --arg h "${IMG##*:}" '{_type:"https://in-toto.io/Statement/v1",subject:[{name:"sample-app",digest:{sha256:$h}}],predicateType:"https://openvex.dev/ns/v0.2.0",predicate:$d[0]}' > "$T/e$i.json"; L+=("$T/e$i.json"); done
  "$T/scan-outil" vex "${IMG##*:}" "$T/vx" "${L[@]}" > "$T/ret.json"; V=(); while read -r f; do V+=(--vex "$f"); done < <(jq -r '.retenus[].fichier' "$T/ret.json"); [ -f "${V[1]:-/}" ] || for f in "${!V[@]}"; do [ "${V[f]}" = --vex ] || V[f]=$T/vx/$(basename "${V[f]}"); done
  grype "sbom:$T/bom.json" -q -o json --show-suppressed "${V[@]}" > "$T/gr.json" 2> "$T/g.err" || cat "$T/g.err"; "$T/scan-outil" predicat "$T/gr.json" base "$T/ret.json" > "$T/pred.json" || return 1; jq -r '[(.vulnerabilities|length), ([.vulnerabilities[]|select(.vex)]|length)]|join(" ")' "$T/pred.json"; }
dater "$ici/documents/sample-app-f5e6bcb0.json" > "$T/neuf.json"; tn=$(jq -r .timestamp "$T/neuf.json")
att "témoin sans VEX utile (ancien seul) : entrées, écartées" "$(retenir "$T/ancien-sample-app-f5e6bcb0.json")" "5 5"; jq -c '[.vulnerabilities[].vex]|unique' "$T/pred.json"
att "ancien et neuf : entrées, écartées" "$(retenir "$T/ancien-sample-app-f5e6bcb0.json" "$T/neuf.json")" "5 5"; jq -c '[.vulnerabilities[].vex]|unique' "$T/pred.json"
att "date retenue = document neuf" "$(jq -c '[.vulnerabilities[].vex | tostring] | unique | length' "$T/pred.json") $(jq -c '[.vulnerabilities[].vex|tostring]|unique' "$T/pred.json" | grep -c "$tn")" "1 1"
jq '(.statements[] | select(.vulnerability.name=="GO-2026-5777").vulnerability) |= {name:"GHSA-rjr7-jggh-pgcp",aliases:["GO-2026-5777"]}' "$T/neuf.json" > "$T/alias.json"
att "entrée nommée par le seul alias du VEX : écartée aussi" "$(retenir "$T/alias.json")" "5 5"
jq 'del(.statements[4])' "$T/neuf.json" > "$T/quatre.json"; att "témoin, 4 énoncés : 4 écartées" "$(retenir "$T/quatre.json")" "5 4"

echo "## RV-10 à RV-12 : VEX de plus de 30 jours, du scan jusqu'à la règle de la porte"
jq --arg h 2026-11-15T12:00:00Z '.timestamp=$h | .statements |= map(.timestamp=$h)' "$ici/documents/sample-app-f5e6bcb0.json" > "$T/vieux.json"
att "VEX daté du 15/11 : entrées, écartées" "$(retenir "$T/vieux.json")" "5 5"; jq -c '[.vulnerabilities[].vex]|unique' "$T/pred.json"; cp "$T/pred.json" "$T/pred-vieux.json"
retenir "$T/neuf.json" > /dev/null; cp "$T/pred.json" "$T/pred-neuf.json"
mkdir "$T/porte"; cp "$R7/politique/porte/scan.rego" "$T/porte/"
S=$(mise -C "$P" exec -- yq -o=json -I=0 '.sources[0].ruleData' "$R7/politique/porte/policy-scan.yaml"); echo "seuils en service : $S"
juger() { # prédicat, filtre jq : codes refusés par la règle, dates du scan et de la base ramenées à maintenant (seul l'âge du VEX est jugé)
  jq --arg h "$(date -u +%FT%TZ)" --arg d "${IMG##*:}" "(.scannedAt=\$h | .scanner.db.built=\$h | $2) as \$p | {digest:\$d,statements:[{predicateType:\"https://supply-chain.example/scan/v1\",subject:[{name:\"sample-app\",digest:{sha256:\$d}}],predicate:\$p}]}" "$1" > "$T/porte/entree.json"
  printf 'package banc_test\n\nimport rego.v1\n\nimport data.scan\n\ntest_codes if {\n\tc := {d.code | some d in scan.deny with input as %s with data.rule_data__configuration__ as %s}\n\tprint("CODES", c)\n}\n' "$(jq -c . "$T/porte/entree.json")" "$S" > "$T/porte/banc_test.rego"
  (cd "$T/porte" && ec opa test -v scan.rego banc_test.rego 2>&1) > "$T/porte/o"; grep -q '^PASS: 1/1' "$T/porte/o" && sed -n 's/^ *CODES //p' "$T/porte/o" || { echo ILLISIBLE; tail -5 "$T/porte/o"; }; }
kev='.vulnerabilities |= (.[0].kev = true)'
att "témoin, entrée KEV sans VEX : refus" "$(juger "$T/pred-neuf.json" "$kev | .vulnerabilities[0] |= del(.vex)")" '{"scan.kev_without_vex"}'
att "VEX du 15/11, aucune KEV : refus" "$(juger "$T/pred-vieux.json" .)" 'set()'
att "VEX du 15/11, une entrée devenue KEV" "$(juger "$T/pred-vieux.json" "$kev")" '{"scan.kev_without_vex"}'
att "VEX neuf, une entrée devenue KEV" "$(juger "$T/pred-neuf.json" "$kev")" 'set()'

echo "## RV-9 : fuites"
f=0; for s in "$T"/s/root "$T"/s/prop-* "$T"/s/vex-ancien "$T"/s/vex-neuf; do m=$(grep -l -r -F -f "$s" "$T/j" "$T/o" "$T/audit.log" "$T/zot.log" "$T/zot.out" "$T/zot-audit.log" "$T/bao.out" 2> /dev/null | grep -v "$( [ "$(basename "$s")" = root ] && echo bao.out || echo ^rien)"); [ -z "$m" ] || { f=$((f+1)); echo "     $(basename "$s") : $m"; }; done
cp "$T/s/vex-neuf" "$T/j/temoin-fuite"; att "témoin, fuite injectée : vue" "$(grep -l -r -F -f "$T/s/vex-neuf" "$T/j" | wc -l)" 1; rm "$T/j/temoin-fuite"
att "mots de passe et jeton absents des journaux" "$f" 0
echo "## bilan : $n contrôles, $ko écart(s), $(date -u +%FT%TZ)"; [ "$ko" = 0 ]
