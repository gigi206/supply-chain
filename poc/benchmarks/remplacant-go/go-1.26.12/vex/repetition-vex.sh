#!/usr/bin/env bash
# Répétition à sec du VEX de 96f729be (V-3 à V-6) : vrais signer-vex.sh et scan-outil de la principale (archive du commit PRINCIPALE, celui de
# renouveler.sh), Zot 2.1.22 jetable sur 127.0.0.1 et sans compte, clés jetables, vraie image, vrai prédicat du scan du 30/12, vrai Grype.
# Aucun secret du PoC n'est lu, aucune VM, rien n'est écrit hors du banc. OpenBao et le compte poc-vex ne sont pas exercés ici.
# Usage : mise -C <principale> exec -- bash <chemin absolu> <journal neuf>
set -uo pipefail; export LC_ALL=C COSIGN_PASSWORD=''
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")/.." && pwd); P=/home/gigi/Documents/git/github/gigi206/supply-chain; PRINCIPALE=${PRINCIPALE:-56b6d199}
BASE=$HOME/.cache/supply-chain-argo-l3/remplacant-go; R=$BASE/go-1.26.12/reference
I=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv"); V=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
DOC=$h/vex/documents/sample-app-${I:0:8}.json; ANCIEN=$h/../renouvellement-vex/signes/sample-app-f5e6bcb0.json; T=
fin() { [ -s "$T/zot.pid" ] && kill "$(cat "$T/zot.pid")" 2> /dev/null; sleep 1; chmod -R u+w "$T"; rm -r -f --one-file-system -- "${T:?}"; }
T=$(umask 077 && mktemp -d "$BASE/go-1.26.12/vex-banc.XXXXXX"); trap fin EXIT; N=0 KO=0
att() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
{
echo "# repetition-vex.sh, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD), principale $PRINCIPALE, document sha256 $(sha256sum < "$DOC" | cut -c1-16)"
echo "## V-3 : face au document signé le 29/12"
forme() { jq -S 'del(."@id", .timestamp) | .statements |= map(del(.timestamp, .impact_statement) | .products |= map(del(."@id")))' "$1"; }
att "hors @id, produit, textes et dates : identiques" "$(cmp -s <(forme "$DOC") <(forme "$ANCIEN") && echo oui || echo non)" oui
att "énoncés, dates vides, produit unique" "$(jq -r '"\(.statements | length) \([.timestamp, .statements[].timestamp] | unique | tostring) \([.statements[].products[]."@id"] | unique | join(","))"' "$DOC")" "5 [\"\"] pkg:oci/sample-app@sha256:$I"
att "énoncé pour GO-2026-6824" "$(grep -c -E 'GO-2026-6824|GHSA-rqrp-8cg2-5958' "$DOC")" 0
att "ancien digest ou ancien binaire cités dans le document neuf" "$(grep -c -E 'f5e6bcb0|56f3cd7d|1\.26\.11|vex-binaire\.log, 2026-11' "$DOC")" 0
att "empreinte du binaire citée = celle prédite et mesurée" "$(jq -r '.statements[].impact_statement' "$DOC" | grep -o 'fichier sha256 [0-9a-f]*' | sort -u)" "fichier sha256 $(awk -F'\t' '$1 == "binaire_image" {print substr($2, 1, 16)}' "$h/predits.tsv")"
att "journal cité présent, sans écart, sur ce binaire" "$(jq -r '.statements[].impact_statement' "$DOC" | grep -o 'poc/[^,]*\.log' | sort -u | while read -r f; do tail -1 "$h/../../../../$f" | grep -o '0 écart(s)'; grep -c "^OK   binaire /sample-app : $(awk -F'\t' '$1 == "binaire_image" {print $2}' "$h/predits.tsv")" "$h/../../../../$f"; done | paste -sd' ')" "0 écart(s) 1"
git -C "$P" archive "$PRINCIPALE" poc/bricks/07a-sbom-grype poc/bricks/08-trust-plane/stockage/zot.json | tar -x -C "$T"; R7=$T/poc/bricks/07a-sbom-grype
att "signer-vex.sh et outil : comme à la tête locale de la principale" "$(git -C "$P" diff --quiet "$PRINCIPALE" claude/focused-fermi-ul5y20 -- poc/bricks/07a-sbom-grype/signer-vex.sh poc/bricks/07a-sbom-grype/outil && echo oui || echo non)" oui
(cd "$R7/outil" && CGO_ENABLED=0 GOTOOLCHAIN=local GOPROXY=off GOCACHE=$T/gc GOFLAGS=-mod=mod go build -trimpath -buildvcs=false -ldflags "-s -w -buildid=" -o "$T/scan-outil" .)
att "juge scan-outil (empreinte de l'image en service)" "$(sha256sum < "$T/scan-outil" | cut -c1-16)" 7dde1a8ed457f254
echo "## V-4 : Zot jetable, vraie image, vrai prédicat"
PZ=$(python3 -I -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])'); REG=127.0.0.1:$PZ
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=127.0.0.1 -addext subjectAltName=IP:127.0.0.1 -keyout "$T/tls.key" -out "$T/tls.crt" 2> /dev/null
jq -n --arg t "$T" --arg p "$PZ" '{storage: {rootDirectory: ($t + "/zot")}, http: {address: "127.0.0.1", port: $p, tls: {cert: ($t + "/tls.crt"), key: ($t + "/tls.key")}}, log: {level: "warn", output: ($t + "/zot.log")}}' > "$T/zot.json"
setsid zot serve "$T/zot.json" > "$T/zot.out" 2>&1 < /dev/null & echo $! > "$T/zot.pid"
for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' --cacert "$T/tls.crt" "https://$REG/v2/")" = 200 ] && break; sleep 0.25; done
printf '{"auths":{}}' > "$T/oras.json"; O=(--ca-file "$T/tls.crt" --registry-config "$T/oras.json"); IMG=$REG/builds/sample-app@sha256:$I
oras cp --from-oci-layout "$R/app-layout@sha256:$I" --to-ca-file "$T/tls.crt" --to-registry-config "$T/oras.json" "$REG/builds/sample-app:b" > "$T/cp" 2>&1 || cat "$T/cp"
att "image neuve dans le Zot jetable" "$(oras manifest fetch "${O[@]}" --descriptor "$IMG" 2> /dev/null | jq -r .digest)" "sha256:$I"
(cd "$T" && for c in scanner vex; do cosign generate-key-pair --output-key-prefix $c > /dev/null 2>&1; done); cosign signing-config create --out "$T/vide.json" > /dev/null 2>&1
export CA=$T/tls.crt CLE_SCANNER=$T/scanner.pub CLE_PUBLIQUE=$T/vex.pub SCAN_OUTIL=$T/scan-outil CONFIG_REGISTRE=$T/oras.json CLE=$T/vex.key
sv() { bash "$R7/signer-vex.sh" "$@" 2>&1 | sed "s/$REG/<zot>/g"; return "${PIPESTATUS[0]}"; }
hd=$(date -u +%FT%TZ); jq --arg h "$hd" '.timestamp = $h | .statements |= map(.timestamp = $h)' "$DOC" > "$T/date.json"
o=$(sv verifier "$T/date.json" "$IMG"); att "V-5, aucun scan publié : code, motif" "$? $(grep -c '^REFUS|aucun scan signé vérifié' <<< "$o")" "1 1"
publier_scan() { local f=$T/ps; rm -rf "$f"; mkdir "$f"; cosign attest-blob --key "$T/scanner.key" --signing-config "$T/vide.json" --predicate "$1" --type https://supply-chain.example/scan/v1 --bundle "$f/b.json" --hash "$I" --yes sample-app > "$f/log" 2>&1 || cat "$f/log"
  local d=$REG/builds/scan/sample-app; printf '{}' > "$f/v.json"; (cd "$f" && oras blob push "${O[@]}" "$d" v.json && oras blob push "${O[@]}" "$d" b.json) > "$f/push" 2>&1
  jq -nc --arg b "$(sha256sum < "$f/b.json" | cut -c1-64)" --argjson t "$(wc -c < "$f/b.json")" --argjson s "$(oras manifest fetch "${O[@]}" --descriptor "$IMG")" \
    '"application/vnd.dev.sigstore.bundle.v0.3+json" as $m | {schemaVersion: 2, mediaType: "application/vnd.oci.image.manifest.v1+json", artifactType: $m, config: {mediaType: "application/vnd.oci.empty.v1+json", digest: "sha256:44136fa355b3678a1146ad16f7e8649e94fb4fc21fe77e8310c060f61caaff8a", size: 2}, layers: [{mediaType: $m, digest: ("sha256:" + $b), size: $t}], subject: $s, annotations: {"dev.sigstore.bundle.content": "dsse-envelope", "dev.sigstore.bundle.predicateType": "https://supply-chain.example/scan/v1"}}' > "$f/m.json"
  oras manifest push "${O[@]}" "$d@sha256:$(sha256sum < "$f/m.json" | cut -c1-64)" "$f/m.json" > /dev/null 2>> "$f/push" || cat "$f/push"; }
publier_scan "$h/resultats/scan-96f729be.json"
o=$(sv verifier "$T/date.json" "$IMG"); c=$?; sed 's/^/     /' <<< "$o" | cut -c1-330
att "document jugé : code, exemption à 5 énoncés sans portée large, avis" "$c $(grep -c '^JUGE|exemption, 5 énoncé(s) dont 0 large(s)' <<< "$o") $(grep -c '^AVIS|' <<< "$o")" "0 1 0"
att "scan retenu" "$(grep -o 'scan du [^ ]*' <<< "$o")" "scan du $(jq -r .scannedAt "$h/resultats/scan-96f729be.json")"
echo "## V-5 : témoins refusés"
o=$(sv verifier "$ANCIEN" "$IMG"); att "document du 29/12 pour l'image neuve : code, motif" "$? $(grep -c "^REFUS|énoncé sans produit dont l'@id cite le digest $I" <<< "$o")" "1 1"
jq '.statements[0].products[0].subcomponents[0]."@id" = "pkg:golang/github.com/go-chi/chi@v5.2.4#v5"' "$T/date.json" > "$T/sous.json"; o=$(sv verifier "$T/sous.json" "$IMG"); att "sous-composant absent du scan : code, motif" "$? $(grep -c '^REFUS|sous-composant absent' <<< "$o")" "1 1"
echo "## V-4, suite : signature et publication, clé jetable"
o=$(sv signer "$T/date.json" "$IMG"); att "code, signé, publié" "$? $(grep -c '^SIGNE|' <<< "$o") $(grep -c '^PUBLIE|<zot>/builds/vex/sample-app@' <<< "$o")" "0 1 1"
o=$(sv verifier "$T/date.json" "$IMG"); att "énoncés publiés et relus" "$(sed -n 's/^PUBLIES|\([0-9]*\) .*/\1/p' <<< "$o")" 5
echo "## V-6 : vrai Grype, base du 23/12 (copie)"
cp -R --reflink=auto "$BASE/tri-avis/db" "$T/db"; mkdir "$T/x"; for l in $(jq -r '.layers[].digest[7:]' "$R/app-layout/blobs/sha256/$I"); do tar -xf "$R/app-layout/blobs/sha256/$l" -C "$T/x"; done
export GRYPE_DB_CACHE_DIR=$T/db GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_CHECK_FOR_APP_UPDATE=false
echo "     grype $(grype version -o json 2> /dev/null | jq -r .version), base $(grype db status -o json 2> /dev/null | jq -r .built)"
grype "file:$T/x/sample-app" -q -o cyclonedx-json > "$T/bom0.json" 2> "$T/g.err" || cat "$T/g.err"
jq 'del(.vulnerabilities)' "$T/bom0.json" > "$T/a.json"; "$T/scan-outil" fusion "$T/a.json" "$T/a.json" a b "sc/builds/sample-app@sha256:$I" > "$T/bom.json" 2> "$T/f.err" || cat "$T/f.err"
retenir() { # document → entrées, écartées ; restantes
  local v L=(); rm -rf "$T/vx"; mkdir "$T/vx"; jq -n --slurpfile d "$1" --arg h "$I" '{_type: "https://in-toto.io/Statement/v1", subject: [{name: "sample-app", digest: {sha256: $h}}], predicateType: "https://openvex.dev/ns/v0.2.0", predicate: $d[0]}' > "$T/e.json"
  "$T/scan-outil" vex "$I" "$T/vx" "$T/e.json" > "$T/ret.json" || return 1; for v in "$T"/vx/*; do [ -f "$v" ] && L+=(--vex "$v"); done
  grype "sbom:$T/bom.json" -q -o json --show-suppressed ${L[@]+"${L[@]}"} > "$T/gr.json" 2> "$T/g.err" || cat "$T/g.err"; "$T/scan-outil" predicat "$T/gr.json" base "$T/ret.json" > "$T/pred.json" || return 1
  jq -r '"\(.vulnerabilities | length) \([.vulnerabilities[] | select(.vex)] | length) \([.vulnerabilities[] | select(.vex | not) | .id] | join(","))"' "$T/pred.json"; }
att "document neuf : entrées, écartées, restantes" "$(retenir "$T/date.json")" "6 5 GO-2026-6824"
att "entrées de Grype ici = celles du scan signé" "$(jq -r '.vulnerabilities[].id' "$T/pred.json" | sort | paste -sd,)" "$(jq -r '.vulnerabilities[].id' "$h/resultats/scan-96f729be.json" | sort | paste -sd,)"
jq 'del(.statements[4])' "$T/date.json" > "$T/quatre.json"; att "témoin, sans le cinquième énoncé" "$(retenir "$T/quatre.json")" "6 4 GHSA-rjr7-jggh-pgcp,GO-2026-6824"
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; tail -1 "$J" | grep -q ' contrôles, 0 écart(s)'
