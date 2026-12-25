#!/usr/bin/env bash
# Épreuve à blanc de publication_cluster.sh (étapes pousser et essai) : faux kubectl (fonctions), Zot jetable en TLS, clé de Chains jetable. Ni cluster, ni vrai Zot.
# Cas : ok (0 écart), digest (autre artefact), echec (run en échec), muette (Chains ne signe pas), hermeto (énoncé qui cite la fermeture de Hermeto).
# Puis retirer, après le cas ok : OpenBao scellé (rien n'est retiré), objet d'un autre uid (rien n'est retiré), archive absente (rien), conforme (les deux runs, et eux seuls).
# Usage (racine du worktree) : mise exec -- bash publication_epreuve.sh
set -uo pipefail; export LC_ALL=C TZ=Europe/Paris; ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1
umask 077; E=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/epreuve.XXXXXX"); pid=; N=0; KO=0
fin() { [ -z "$pid" ] || { kill "$pid"; wait "$pid"; } 2> /dev/null; rm -r -f --one-file-system -- "${E:?}"; }; trap fin EXIT
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
Z=127.0.0.1:5084; [ "$(ss -ltn | grep -c ':5084 ')" = 0 ] || { echo "port 5084 occupé"; exit 1; }; mkdir "$E/pki"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=ac jetable" -addext keyUsage=critical,keyCertSign,cRLSign -keyout "$E/pki/ac.key" -out "$E/pki/ca.crt" 2> /dev/null
openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=127.0.0.1" -keyout "$E/pki/srv.key" -out "$E/pki/srv.csr" 2> /dev/null
openssl x509 -req -in "$E/pki/srv.csr" -CA "$E/pki/ca.crt" -CAkey "$E/pki/ac.key" -days 2 -extfile <(printf 'subjectAltName=IP:127.0.0.1\nauthorityKeyIdentifier=keyid\n') -out "$E/pki/srv.crt" 2> /dev/null
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$E/chains.key" 2> /dev/null; openssl pkey -in "$E/chains.key" -pubout -out "$E/chains.pub"
mkdir -p "$E/o/secrets"; openssl rand -hex 16 | tr -d '\n' > "$E/o/secrets/zot-poc-ecriture.password"
M=$(cat "$E/o/secrets/zot-poc-ecriture.password") L=$(openssl rand -hex 11) perl -e 'print "poc-ecriture:", crypt($ENV{M}, "\$2b\$05\$$ENV{L}"), "\n"' > "$E/htpasswd"
jq --arg d "$E" '.http.address = "127.0.0.1" | .http.port = "5084" | .http.tls = {cert: ($d + "/pki/srv.crt"), key: ($d + "/pki/srv.key")} | .http.auth.htpasswd.path = ($d + "/htpasswd") | .storage.rootDirectory = ($d + "/depot") | .log = {level: "error"}' "$B/08-trust-plane/stockage/zot.json" > "$E/zot.json"
cat > "$E/registre.py" <<'P'
# artefact, signature factice, énoncés signés, horodatages factices ; usage : registre.py dossier zot genre cas uid-run uid-publier bundle fermeture commit
import base64, hashlib, json, ssl, subprocess, sys, urllib.request
e, zot, g, cas, run, pub, pl, fe, commit = sys.argv[1:]; ctx = ssl.create_default_context(cafile=e + "/pki/ca.crt"); T = "application/vnd.in-toto+json"; OCI = "application/vnd.oci.image.manifest.v1+json"
aut = "Basic " + base64.b64encode(b"poc-ecriture:" + open(e + "/o/secrets/zot-poc-ecriture.password", "rb").read()).decode(); op = urllib.request.build_opener(urllib.request.ProxyHandler({}), urllib.request.HTTPSHandler(context=ctx))
def req(m, u, d=b"", t="application/octet-stream"): return op.open(urllib.request.Request(u if "://" in u else f"https://{zot}{u}", d, {"Authorization": aut, "Content-Type": t}, method=m))
def blob(r, b):
    d = "sha256:" + hashlib.sha256(b).hexdigest(); l = req("POST", f"/v2/{r}/blobs/uploads/").headers["Location"]; req("PUT", l + ("&" if "?" in l else "?") + "digest=" + d, b); return {"digest": d, "size": len(b)}
def manifeste(r, tag, c):
    b = json.dumps({"schemaVersion": 2, "mediaType": OCI, "config": {"mediaType": "application/vnd.oci.image.config.v1+json", **blob(r, b'{"architecture":"","os":"","config":{},"rootfs":{"type":"layers","diff_ids":[]}}')}, "layers": c}).encode()
    d = "sha256:" + hashlib.sha256(b).hexdigest(); req("PUT", f"/v2/{r}/manifests/{tag or d}", b, OCI); return d
def couche(r, x): return [{"mediaType": "application/octet-stream", **blob(r, x)}]
if cas == "artefact": print(manifeste(f"builds/sample-app-{g}", "", couche(f"builds/sample-app-{g}", g.encode()))); sys.exit()
r = f"builds/essai-closure-{g}"; d = manifeste(r, "", couche(r, g.encode() + (b"x" if cas == "digest" else b"")))
def dsse(uid, deps):
    x = {"_type": "https://in-toto.io/Statement/v1", "predicateType": "https://slsa.dev/provenance/v1", "subject": [{"name": "sc-stockage.poc.test:5000/" + r, "digest": {"sha256": d[7:]}}], "predicate": {"buildDefinition": {"buildType": "https://tekton.dev/chains/v2/slsa-tekton",
         "externalParameters": {}, "resolvedDependencies": deps}, "runDetails": {"builder": {"id": "https://supply-chain.example/builders/tekton-chains@v1"}, "metadata": {"invocationID": uid}}}}
    p = json.dumps(x).encode(); s = subprocess.run(["openssl", "dgst", "-sha256", "-sign", e + "/chains.key"], input=b"DSSEv1 %d %s %d %s" % (len(T), T.encode(), len(p), p), capture_output=True, check=True).stdout
    return {"mediaType": "application/vnd.dsse.envelope.v1+json", "annotations": {"dev.cosignproject.cosign/signature": ""}, **blob(r, json.dumps({"payloadType": T, "payload": base64.b64encode(p).decode(), "signatures": [{"keyid": "", "sig": base64.b64encode(s).decode()}]}).encode())}
if cas != "muette":
    f = "50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21" if cas == "hermeto" else fe; k = lambda a, v: {"uri": "x", "digest": {a: v}}
    manifeste(r, f"sha256-{d[7:]}.sig", couche(r, b"sig")); manifeste(r, f"sha256-{d[7:]}.att", [dsse(run, [k("sha256", pl), k("sha256", f), k("sha1", commit)]), dsse(pub, [])])
    for i in "12": manifeste("horodatage/bundles", f"{d[7:]}-{g}{i}", couche("horodatage/bundles", i.encode()))
print(d)
P
cat > "$E/banc.sh" <<P
E=$E; ZOT=$Z; O=$E/o; CA=$E/pki/ca.crt; SORTIE=$E/sortie-\$CAS; CILIUM_PRET=2026-01-01T00:00:00Z
ART[deb]=\$(cat $E/deb); ART[rpm]=\$(cat $E/rpm)
P
cat >> "$E/banc.sh" <<'P'
confiance() { [ -n "${SCELLE:-}" ] && echo scellé || echo descellé; }; pretes() { [ -n "${SCELLE:-}" ] && echo 0/1 || echo 1/1; }; en_cours() { echo aucun; }; declencheurs() { echo sample-app-deb x; }; place() { echo 9000; }; sleep() { :; }
cm() { if [ "$1" = chains.pub ]; then cat "$E/chains.pub"; else echo liste; fi; }
curl() { case "$*" in *audit-zot*) echo '{"status":"success","data":{"result":[{"values":[["1","x"]]}]}}' ;; *) echo '{"status":"success","data":{"result":[]}}' ;; esac; }
etat() { ls "$E/etat-$CAS/$1" > /dev/null 2>&1; }
kubectl() { [[ $1 != --request-timeout* ]] || shift; mkdir -p "$E/etat-$CAS"; local g d f; case "$*" in
  "create -f "*) f=$(jq -r .metadata.name "$3"); g=${f##*-}; d=$(/usr/bin/python3 -I "$E/registre.py" "$E" "$ZOT" "$g" "$CAS" "run-$g" "pub-$g" "${BUNDLE[$g]:7}" "${FERMETURE:7}" "$COMMIT") || return 1; echo "$d" > "$E/etat-$CAS/$f"; echo "$f créé" ;;
  *"-l tekton.dev/pipelineRun="*) jq -n --arg s "$(bon)" '{items: [("preparer", "construire", "publier") as $t | {metadata: {uid: (if $t == "publier" then "pub-'"${n##*-}"'" else $t end), labels: {"tekton.dev/pipelineTask": $t}}, spec: {podTemplate: {runtimeClassName: "kata"}},
      status: {podName: ("'"$n"'-" + $t + "-pod"), conditions: [{type: "Succeeded", status: $s}, {type: "TrustedResourcesVerified", status: "True"}]}}]}' ;;
  *"chains"*"signed"*) [ "$CAS" = muette ] || echo -n true ;;
  *Succeeded*) bon ;;
  "get pipelinerun,taskrun,"*) (cd "$E/etat-$CAS" && ls) | jq -R . | jq -s '{items: ([.[] | select(startswith("closure-")) | {kind: "PipelineRun", metadata: {name: .}}] + [{kind: "PipelineRun", metadata: {name: "closure-prefetch-1"}}])}' ;;
  "get node sc-build "*) echo '{"status":{"conditions":[{"type":"Ready","status":"True"}]}}' ;;
  "get events "*) echo '{"items":[{"involvedObject":{"name":"closure-publie-deb"}}]}' ;;
  "delete pipelinerun -n builds closure-publie-"*) rm -f -- "${E:?}/etat-$CAS/$5"; echo "$5 retiré" ;;
  "get pipelinerun "*"-o name") for f in $5 $6; do ! etat "$f" || echo "$f"; done ;;
  "get pipelinerun "*"-o json") g=${5##*-}; jq -n --arg s "$(bon)" --arg g "$g" --arg d "$(cat "$E/etat-$CAS/$5")" '{metadata: {uid: ($ENV.UID_FAUX // ("run-" + $g)), annotations: {"chains.tekton.dev/signed": "true"}}, status: {conditions: [{type: "Succeeded", status: $s, message: "essai"}, {type: "TrustedResourcesVerified", status: "True"}],
      results: (if $s == "True" then [{name: "IMAGE_URL", value: ("sc-stockage.poc.test:5000/builds/essai-closure-" + $g)}, {name: "IMAGE_DIGEST", value: $d}] else [] end)}}' ;;
  logs*) echo journal ;; *) echo "faux kubectl : $*" >&2; return 1 ;; esac; }
bon() { [ "$CAS" = echec ] && echo -n False || echo -n True; }
P
for cas in ok digest echec muette hermeto; do echo "=== cas $cas"
  rm -r -f -- "${E:?}/depot"; zot serve "$E/zot.json" > "$E/zot.log" 2>&1 & pid=$!; for _ in {1..50}; do curl -sf --noproxy '*' --cacert "$E/pki/ca.crt" "https://$Z/v2/" > /dev/null && break; sleep 0.2; done
  for g in deb rpm; do /usr/bin/python3 -I "$E/registre.py" "$E" "$Z" $g artefact - - - - - > "$E/$g" || exit 1; done
  CAS=$cas BANC=$E/banc.sh ACCORD=épreuve bash "$ici/banc/publication_cluster.sh" pousser essai > "$E/$cas.txt" 2>&1; c=$?; grep -vE '^OK' "$E/$cas.txt" | sed "s#$E#EPREUVE#g; s/^/  | /" | cut -c1-260; kill "$pid"; wait "$pid" 2> /dev/null; pid=
  attendu "$cas : code, bundles poussés, runs créés" "$c $(grep -c '^OK   poussé' "$E/$cas.txt") $(grep -c '^== closure-publie' "$E/$cas.txt")" "$([ $cas = ok ] && echo "0 2 2" || echo "1 2 1")"
  attendu "$cas : écarts relevés" "$(grep '^KO' "$E/$cas.txt" | sed -E 's/^KO   closure-publie-deb[, :]+//; s/ : .*//' | paste -sd'|')" "$(case $cas in ok) ;; digest) echo "résultats|.sig, .att, enveloppes, horodatages neufs|énoncés, clé de Chains" ;; echec) echo "run|tâches|résultats" ;; muette) echo ".sig, .att, enveloppes, horodatages neufs|énoncés, clé de Chains" ;; hermeto) echo "énoncés, clé de Chains" ;; esac)"
  [ $cas = ok ] || continue; for _ in 1 2; do CAS=ok BANC=$E/banc.sh bash "$ici/banc/publication_cluster.sh" evenements > "$E/ev.txt" 2>&1; c=$?; grep -E 'Loki|API|KO' "$E/ev.txt" | sed 's/^/  | /'; sleep 1.1; done
  attendu "evenements deux fois : code, copies distinctes" "$c $(find "$E/sortie-ok" -name 'evenements-builds-*.json' -size +10c | wc -l)" "0 2"
  for v in scelle autre-uid sans-archive conforme; do
    [ $v != sans-archive ] || mv "$E/sortie-ok/att-rpm.json" "$E/att-rpm.json"; [ $v != conforme ] || mv "$E/att-rpm.json" "$E/sortie-ok/"
    (if [ $v = autre-uid ]; then export UID_FAUX=autre; fi; if [ $v = scelle ]; then export SCELLE=1; fi; CAS=ok BANC=$E/banc.sh ACCORD=épreuve bash "$ici/banc/publication_cluster.sh" retirer) > "$E/retirer-$v.txt" 2>&1; c=$?; sed "s#$E#EPREUVE#g; s/^/  | /" "$E/retirer-$v.txt" | cut -c1-200
    attendu "retirer, $v : code, runs restants" "$c $(ls "$E/etat-ok" | wc -l)" "$([ $v = conforme ] && echo "0 0" || echo "1 2")"; done
done
echo "## épreuve : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
