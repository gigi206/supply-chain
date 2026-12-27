#!/usr/bin/env bash
# closure dans Tekton, passage dans le cluster (cadrage-tekton.md, TC-1 à TC-11 le 25/12/2026 ; T2-1 à T2-9 pour l'image 6f9359b1). Méthode de benchmarks/fermetures/{bundles,
# pipelinerun-essai}.sh (27/11/2026, non touchés). Rien n'est signé ici ; la clé des tâches n'est jamais lue.
#   hote       HÔTE SEUL, jamais avec une autre étape : run rendu et jugé par les règles Kyverno du dépôt ; poussée et contrôle de provenance joués sur un Zot
#              jetable en TLS, avec les droits de stockage/zot.json et un mot de passe jetable
#   --- CLUSTER ALLUMÉ ---
#   releve     lecture seule : cluster, OpenBao, Chains, TSA, arriéré de signature, Zot, règles, témoins s4b-sources-1 et -2
#   admission  kubectl create --dry-run=server du run et d'un témoin par tag : rien n'est créé
#   reprise    ACCORD (option A) : OpenBao descellé et contrôlé, pods de la TSA et de Chains recréés, jeton témoin
#   pousser    ACCORD, ÉCRIT DANS ZOT DÉFINITIVEMENT : deux bundles au tag neuf « closure-da50a7cc » (compte poc-ecriture)
#   essai      ACCORD, ÉCRIT DANS LE CLUSTER ET DANS ZOT : le PipelineRun ; OPTION=A (Chains et horodatage exigés) ou B (non couverts)
#   loki       lecture seule, avant l'extinction : manifestes écrits dans Zot depuis DEPUIS (epoch), par compte ; OPTION
# Usage (racine du worktree) : [ACCORD='…'] [OPTION=A|B] mise exec -- bash tekton_cluster.sh <étape>…   Arrêt à la première étape en écart.
set -uo pipefail
export LC_ALL=C TZ=Europe/Paris; unset SOURCE_DATE_EPOCH   # le digest d'un bundle dépend du fuseau (tkn)
ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1
O=$HOME/.cache/supply-chain-poc/08; PKI=$O/pki; PUB=$PKI/taches.pub; CA=$PKI/ca-poc.crt; REG=sc-stockage.poc.test:5000; ZOT=192.168.161.13:5000
MDP=$O/secrets/zot-poc-ecriture.password; TAG=closure-da50a7cc; NOM=prefetch-sources-sample-app; RUN=closure-prefetch-2; RUN1=closure-prefetch-1
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
P1=tekton/tasks/prefetch-gomod; P2=tekton/tasks/publier-fermeture; P3=tekton/pipelines/$NOM
D1=sha256:6a97118d4241c997e8246c649fbf43422b185d3ee168067b16e0679a225e71ff; D2=sha256:0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0
D3=sha256:c8a081d255a7d337f01fea88539f4b2975ae517de9d1ce4ad598abb6d7367297
A1=sha256:fc02f34e5c76131c124e5a9e9eeca6a3cbe400c4ec4bc26b2ec1a541f874dcd7; A3=sha256:b55e2ccad50f0af65f5785b0e9f87add3f55043b4388eee83ead79dff0a7e98c   # essai du 25/12/2026, tag « closure »
# dépôt|fichier signé|sha256 du fichier|digest prévu du bundle
A_POUSSER="$P1|$ici/pod/prefetch-gomod.closure-da50a7cc.signee.yaml|a29d3000ead86778424d4480c9b2f16e830b1e2a8b481f4e303e936d8d94a93f|$D1
$P3|$ici/pod/$NOM.closure-da50a7cc.signee.yaml|3c780e4d94a7fa3a3de87339a16b78383eecb86554c04b65c18a8cc2a12777b9|$D3"
SORTIE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/tekton-reel-2   # copie du run et des attestations, hors de git
NB=2   # publier-fermeture ne change pas : son bundle $D2 est dans Zot depuis le 25/12/2026
E1=sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f; E2=sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
E3=sha256:d35343581a0558e37dee592e058693109104728bfd1ba7797ff1ee60fcf83b71
SERVICE="$P1:s4b|$E1
$P1:f2|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
$P2:f2|$E2
$P3:s4b|$E3
$P1:closure|$A1
$P2:closure|$D2
$P3:closure|$A3"
ESSAI=builds/fermetures/essai; FERMETURE=sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372   # pod du 25/12/2026
I1=plateforme/outils-prefetch-closure@sha256:6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265
J1=plateforme/outils-prefetch-closure@sha256:92150d0717177a7e9f2eec6c017b588842b579777d49c94b65f0442fd4d7df40   # essai du 25/12/2026
I2=plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0
I0=plateforme/outils-prefetch@sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc
S_DEPOT=builds/fermetures/sample-app-sources; S_FERMETURE=sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
RENDU=9249ed79bb837bac5e1b9a0e195579e9d69b4137fa71fb38bc4d12606144a7b6   # sha256 (jq -S) du run rendu, objet de l'accord, épinglé après l'étape hote
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH=(ssh -i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0; KO=0; pid=
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : cette étape écrit"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
digest() { # « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seulement
  anonyme crane digest "$ZOT/$1" 2> "$W/crane.err" || { grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err" && echo absent || echo "non concluant"; }; }
photo() { local d t; for d in "$P1" "$P2" "$P3"; do for t in $(anonyme crane ls "$ZOT/$d" 2> /dev/null | sort); do echo "$d:$t|$(digest "$d:$t")"; done; done; }
verifie() { tkn "$1" verify "$2" -K "$3" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
genre() { case $1 in tekton/pipelines/*) echo pipeline ;; *) echo task ;; esac; }
couche() { local l; l=$(anonyme crane manifest "$ZOT/$1" | jq -r 'if (.layers | length) == 1 then .layers[0].digest else "couches" end')
  rm -r -f -- "${W:?}/c"; mkdir "$W/c"; anonyme crane blob "$ZOT/${1%@*}@$l" | tar -xz -C "$W/c" 2> /dev/null; ls "$W/c" | paste -sd' ' -; }
egaux() { /usr/bin/python3 -I -c 'import sys, yaml; a, b = (yaml.safe_load(open(f)) for f in sys.argv[1:]); print("égal" if a == b else "différent")' "$1" "$2"; }
tags_de() { anonyme crane ls "$ZOT/$1" 2> /dev/null | grep -cE "^sha256-${2#sha256:}\.$3$"; }
horodatages() { anonyme crane ls "$ZOT/horodatage/bundles" 2> /dev/null | grep -c "^${1#sha256:}-"; }

rendre() { # nom bundle : forme de pr_json (s4b.sh), celle des runs du service
  jq -n --arg n "$1" --arg b "$2" --arg p "$NOM" --arg c "$COMMIT" --arg u "$DEPOT_GIT" '{apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"},
    spec: {pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: $p}, {name: "kind", value: "pipeline"}]},
      workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}],
      taskRunTemplate: {serviceAccountName: "build", podTemplate: {nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}}},
      params: [{name: "commit", value: $c}, {name: "depot", value: $u}]}}'; }
rendu() { rendre "$RUN" "$REG/$P3@$D3" > "$W/pr.json"; rendre "$RUN" "$REG/$P3:$TAG" > "$W/temoin.json"
  local h; h=$(jq -S . "$W/pr.json" | sha256sum | cut -c1-64); if [ -n "$RENDU" ]; then attendu "run rendu, objet de l'accord" "$h" "$RENDU"; else echo "     run rendu, à épingler : $h"; fi; }

fichiers() { local d f s a; while IFS='|' read -r d f s a; do
    attendu "${f##*/}" "$(sha256sum < "$f" | cut -c1-64) $(verifie "$(genre "$d")" "$f" "$PUB")" "$s acceptée"; done <<< "$A_POUSSER"; }
pousser_tout() { # registre en $ZOT, compte dans $W/auth : gardes des trois d'abord, puis une poussée à la fois, relue
  local d f s a; photo > "$W/avant.txt"
  while IFS='|' read -r d f s a; do [ "$(digest "$d:$TAG") $(digest "$d@$a")" = "absent absent" ] || { echo "refus : $d:$TAG ou son digest existe déjà, rien n'est poussé"; return 1; }; done <<< "$A_POUSSER"
  while IFS='|' read -r d f s a; do
    DOCKER_CONFIG=$W/auth SSL_CERT_FILE=$CA tkn bundle push "$ZOT/$d:$TAG" -f "$f" < /dev/null > "$W/tkn.out" 2>&1 || { echo "échec : $(grep -v '^$' "$W/tkn.out" | tail -1 | cut -c1-160)"; return 1; }
    [ "$(digest "$d:$TAG")" = "$a" ] || { echo "écart : $d:$TAG -> $(digest "$d:$TAG")"; return 1; }; echo "poussé : $d:$TAG -> $a"
  done <<< "$A_POUSSER"; }
relus() { local d f s a; while IFS='|' read -r d f s a; do
    attendu "$d@${a:7:12}, objet du bundle" "$(couche "$d@$a")" "${d##*/}"; attendu "   égal au fichier signé, clé des tâches" "$(egaux "$W/c/${d##*/}" "$f") $(verifie "$(genre "$d")" "$W/c/${d##*/}" "$PUB")" "égal acceptée"; done <<< "$A_POUSSER"
  photo > "$W/apres.txt"; attendu "tags changés, hors les neufs" "$(diff "$W/avant.txt" "$W/apres.txt" | grep '^[<>]' | grep -cvE "^> [^|]*:$TAG\|")" 0
  attendu "tags neufs" "$(diff "$W/avant.txt" "$W/apres.txt" | grep -c '^>')" "$NB"; }
auth() { mkdir -p "$W/auth"; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$ZOT" "$(printf 'poc-ecriture:%s' "$(cat "$1")" | base64 -w0)" > "$W/auth/config.json"; }

provenance() { # dépôt digest clé « uid du run, puis autres uids » pipeline tâche1 tâche2 image1 image2 : une ligne d'écart par défaut, sinon « conforme »
  anonyme cosign verify-attestation --key "$3" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" "$ZOT/$1@$2" > "$W/att.json" 2> "$W/cosign.err" || { echo "enveloppes refusées"; return; }
  /usr/bin/python3 -I - "$W/att.json" "$REG" "$1" "$2" "$COMMIT" "$DEPOT_GIT" "${@:4}" <<'P'
import base64, json, sys
f, reg, depot, d, commit, git, uids, pl, t1, t2, i1, i2 = sys.argv[1:]
e = [json.loads(base64.b64decode(json.loads(l)["payload"])) for l in open(f) if l.strip()]; uids = uids.split(); ko = []
def inv(x): m = x["predicate"]["runDetails"]["metadata"]; return m.get("invocationID") or m.get("invocationId")
if sorted(map(inv, e)) != sorted(uids): ko.append(f"énoncés {sorted(map(inv, e))}, attendus {sorted(uids)}")
for x in e:
    if [(s["name"], s["digest"]["sha256"]) for s in x["subject"]] != [(f"{reg}/{depot}", d[7:])]: ko.append(f"sujet {x['subject']}")
    if x["predicate"]["runDetails"]["builder"]["id"] != "https://supply-chain.example/builders/tekton-chains@v1": ko.append("constructeur")
for x in [x for x in e if inv(x) == uids[0]]:
    b = x["predicate"]["buildDefinition"]
    if b["buildType"] != "https://tekton.dev/chains/v2/slsa-tekton": ko.append("buildType")
    vu = sorted((r.get("name") or "-", r.get("uri") or "-", *sorted(r["digest"].values())) for r in b["resolvedDependencies"])
    oci = lambda i: ("-", f"oci://{reg}/" + i.split("@")[0], i.split(":")[-1])
    att = sorted([("pipeline", f"{reg}/tekton/pipelines/prefetch-sources-sample-app", pl[7:]), ("pipelineTask", f"{reg}/tekton/tasks/prefetch-gomod", t1[7:]),
                  ("pipelineTask", f"{reg}/tekton/tasks/publier-fermeture", t2[7:]), oci(i1), oci(i2), ("inputs/result", "git+" + git, commit)])
    ko += [f"dépendance en trop {r}" for r in vu if r not in att] + [f"dépendance absente {r}" for r in att if r not in vu]
    if len(vu) != 6: ko.append(f"{len(vu)} dépendances")
print("conforme" if not ko else " ; ".join(ko))
P
}

etape_hote() {
  export KUBECONFIG=/dev/null; local c n zot s x; zot=$(command -v zot) || arret "zot absent (mise exec)"
  echo "== TC-1 run rendu"; rendu
  rendre s4b-sources-2 "$REG/$P3@$E3" | jq -S . > "$W/s4b.json"; attendu "gabarit rendu aux valeurs du service, face au run du 01/12" "$(jq -S . "$O/travail/s4b-06/pr-s4b-sources-2.json" | cmp -s - "$W/s4b.json" && echo égal || echo différent)" égal
  diff "$W/s4b.json" <(jq -S . "$W/pr.json") | grep '^[<>]' | sed 's/^/     /' > "$W/diff.txt"; cat "$W/diff.txt"; attendu "lignes changées face au service" "$(grep -c '<' "$W/diff.txt") $(grep -c '>' "$W/diff.txt")" "2 2"
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  for n in pr temoin; do c=0; kyverno apply "$B/08-trust-plane/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml" --resource "$W/$n.json" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/$n.txt" 2>&1 || c=$?
    attendu "règles Kyverno du dépôt, $n" "$([ "$c" = 0 ] && echo admis || echo refusé)" "$([ "$n" = pr ] && echo admis || echo refusé)"; echo "     $(grep -E '^pass:' "$W/$n.txt" || tail -1 "$W/$n.txt")"; done
  attendu "témoin par tag : règle qui refuse" "$(grep -c 'tekton-references' "$W/temoin.txt" | sed 's/^[1-9][0-9]*$/citée/')" citée

  attendu "images citées par les deux tâches signées" "$(grep -ohE "$REG/[^ \"]*@sha256:[0-9a-f]{64}" "$ici"/pod/{prefetch-gomod.closure-da50a7cc,publier-fermeture.closure}.signee.yaml | sort -u | paste -sd" " -)" "$REG/$I2 $REG/$I1"

  echo "== TC-2 poussée sur un Zot jetable"; [ "$(ss -ltn | grep -c ':5079 ')" = 0 ] || arret "port 5079 occupé"
  mkdir "$W/pki" "$W/depot"; ZOT=127.0.0.1:5079
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=ac jetable" -addext keyUsage=critical,keyCertSign,cRLSign -keyout "$W/pki/ac.key" -out "$W/pki/ca.crt" 2> /dev/null
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=127.0.0.1" -keyout "$W/pki/srv.key" -out "$W/pki/srv.csr" 2> /dev/null
  openssl x509 -req -in "$W/pki/srv.csr" -CA "$W/pki/ca.crt" -CAkey "$W/pki/ac.key" -days 2 -extfile <(printf 'subjectAltName=IP:127.0.0.1\nauthorityKeyIdentifier=keyid\n') -out "$W/pki/srv.crt" 2> /dev/null; CA=$W/pki/ca.crt
  openssl rand -hex 16 | tr -d '\n' > "$W/mdp"; MDPJ=$(cat "$W/mdp") SEL=$(openssl rand -hex 11) perl -e 'print "poc-ecriture:", crypt($ENV{MDPJ}, "\$2b\$05\$$ENV{SEL}"), "\n"' > "$W/htpasswd"
  jq --arg d "$W" '.http.address = "127.0.0.1" | .http.port = "5079" | .http.tls = {cert: ($d + "/pki/srv.crt"), key: ($d + "/pki/srv.key")} | .http.auth.htpasswd.path = ($d + "/htpasswd")
    | .storage.rootDirectory = ($d + "/depot") | .log = {level: "info"}' "$B/08-trust-plane/stockage/zot.json" > "$W/zot.json"
  "$zot" serve "$W/zot.json" > "$W/zot.log" 2>&1 & pid=$!
  for _ in {1..50}; do curl -sf --noproxy '*' --cacert "$CA" "https://$ZOT/v2/" > /dev/null && break; sleep 0.2; done
  fichiers; mkdir "$W/auth"; echo '{}' > "$W/auth/config.json"
  attendu "sans mot de passe" "$(pousser_tout | cut -d' ' -f1)" échec; attendu "   rien n'est écrit" "$(photo | wc -l)" 0
  auth "$W/mdp"
  for x in "$P1:s4b|$B/06-deb-sbuild/fermetures/prefetch-gomod.signee.yaml" "$P1:f2|$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml" "$P2:f2|$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml" "$P3:s4b|$O/travail/s4b-06/$NOM-signee.yaml" \
    "$P1:closure|$ici/pod/prefetch-gomod.closure.signee.yaml" "$P2:closure|$ici/pod/publier-fermeture.closure.signee.yaml" "$P3:closure|$ici/pod/$NOM.closure.signee.yaml"; do
    DOCKER_CONFIG=$W/auth SSL_CERT_FILE=$CA tkn bundle push "$ZOT/${x%%|*}" -f "${x#*|}" < /dev/null > /dev/null 2>&1; done
  attendu "tags en service refaits aux digests connus" "$(photo | sort)" "$(sort <<< "$SERVICE")"
  DOCKER_CONFIG=$W/auth SSL_CERT_FILE=$CA tkn bundle push "$ZOT/$P3:$TAG" -f "$O/travail/s4b-06/$NOM-signee.yaml" < /dev/null > /dev/null 2>&1
  attendu "dernier tag occupé : refus avant la première écriture" "$(pousser_tout | cut -d' ' -f1) $(digest "$P1:$TAG") $(digest "$P2:$TAG") $(digest "$P3:$TAG")" "refus absent absent $E3"
  kill "$pid"; wait "$pid" 2> /dev/null; rm -r -f -- "${W:?}/depot/$P3"; "$zot" serve "$W/zot.json" >> "$W/zot.log" 2>&1 & pid=$!
  for _ in {1..50}; do curl -sf --noproxy '*' --cacert "$CA" "https://$ZOT/v2/" > /dev/null && break; sleep 0.2; done
  attendu "dépôt de la pipeline vidé (préparation)" "$(digest "$P3:$TAG")" absent
  c=0; pousser_tout > "$W/pousse.txt" || c=$?; sed 's/^/     /' "$W/pousse.txt"; attendu "poussées, code" "$c" 0; relus
  attendu "seconde poussée" "$(pousser_tout | cut -d' ' -f1)" refus

  echo "== TC-3 contrôle de provenance, attestations faites ici"
  for x in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$x.key" 2> /dev/null; openssl pkey -in "$W/$x.key" -pubout -out "$W/$x.pub"; done
  /usr/bin/python3 -I - "$W" "$ZOT" "$REG" "$ESSAI" "$COMMIT" "$DEPOT_GIT" "$D3" "$D1" "$D2" "$I1" "$I2" "$W/mdp" "$CA" <<'P' > "$W/sujet"
import base64, hashlib, json, ssl, subprocess, sys, urllib.request
w, zot, reg, depot, commit, git, pl, t1, t2, i1, i2, mdp, ca = sys.argv[1:]; ctx = ssl.create_default_context(cafile=ca)
aut = "Basic " + base64.b64encode(b"poc-ecriture:" + open(mdp, "rb").read()).decode(); op = urllib.request.build_opener(urllib.request.ProxyHandler({}), urllib.request.HTTPSHandler(context=ctx))
def req(m, u, d=b"", t="application/octet-stream"): return op.open(urllib.request.Request(u if "://" in u else f"https://{zot}{u}", d, {"Authorization": aut, "Content-Type": t}, method=m))
def blob(b):
    d = "sha256:" + hashlib.sha256(b).hexdigest(); l = req("POST", f"/v2/{depot}/blobs/uploads/").headers["Location"]; req("PUT", l + ("&" if "?" in l else "?") + "digest=" + d, b); return {"digest": d, "size": len(b)}
OCI = "application/vnd.oci.image.manifest.v1+json"
def manifeste(tag, couches):
    b = json.dumps({"schemaVersion": 2, "mediaType": OCI, "config": {"mediaType": "application/vnd.oci.image.config.v1+json", **blob(b'{"architecture":"","os":"","config":{},"rootfs":{"type":"layers","diff_ids":[]}}')}, "layers": couches}).encode()
    d = "sha256:" + hashlib.sha256(b).hexdigest(); req("PUT", f"/v2/{depot}/manifests/{tag or d}", b, OCI); return d
sujet = manifeste("", [{"mediaType": "application/octet-stream", **blob(b"sujet")}]); T = "application/vnd.in-toto+json"
def dep(n, u, a, d): return {**({"name": n} if n else {}), "uri": u, "digest": {a: d}}
def enonce(uid, tache=t1, plus=()):
    oci = lambda i: dep("", f"oci://{reg}/" + i.split("@")[0], "sha256", i.split(":")[-1])
    r = [dep("pipeline", f"{reg}/tekton/pipelines/prefetch-sources-sample-app", "sha256", pl[7:]), dep("pipelineTask", f"{reg}/tekton/tasks/prefetch-gomod", "sha256", tache[7:]), oci(i1),
         dep("pipelineTask", f"{reg}/tekton/tasks/publier-fermeture", "sha256", t2[7:]), oci(i2), dep("inputs/result", "git+" + git, "sha1", commit), *plus]
    return {"_type": "https://in-toto.io/Statement/v1", "predicateType": "https://slsa.dev/provenance/v1", "subject": [{"name": f"{reg}/{depot}", "digest": {"sha256": sujet[7:]}}],
            "predicate": {"buildDefinition": {"buildType": "https://tekton.dev/chains/v2/slsa-tekton", "externalParameters": {}, "resolvedDependencies": r},
                          "runDetails": {"builder": {"id": "https://supply-chain.example/builders/tekton-chains@v1"}, "metadata": {"invocationID": uid}}}}
def dsse(e):
    p = json.dumps(e).encode(); pae = b"DSSEv1 %d %s %d %s" % (len(T), T.encode(), len(p), p)
    s = subprocess.run(["openssl", "dgst", "-sha256", "-sign", w + "/a.key"], input=pae, capture_output=True, check=True).stdout
    return {"mediaType": "application/vnd.dsse.envelope.v1+json", "annotations": {"dev.cosignproject.cosign/signature": ""}, **blob(json.dumps({"payloadType": T, "payload": base64.b64encode(p).decode(), "signatures": [{"keyid": "", "sig": base64.b64encode(s).decode()}]}).encode())}
att = f"sha256-{sujet[7:]}.att"
cas = {"conforme": [enonce("u1"), enonce("u2")], "tache": [enonce("u1", t2), enonce("u2")], "manquant": [enonce("u1")], "plus": [enonce("u1", plus=[dep("", "oci://ailleurs/x", "sha256", "0" * 64)]), enonce("u2")]}
json.dump({n: [dsse(e) for e in v] for n, v in cas.items()}, open(w + "/cas.json", "w")); print(sujet)
P
  s=$(cat "$W/sujet"); attendu "sujet d'essai poussé" "$(digest "$ESSAI@$s")" "$s"
  poser() { jq -c --arg n "$1" '{schemaVersion: 2, mediaType: "application/vnd.oci.image.manifest.v1+json", config: $c, layers: .[$n]}' --argjson c "$(anonyme crane manifest "$ZOT/$ESSAI@$s" | jq -c .config)" "$W/cas.json" > "$W/att-m.json"
    curl -sf -o /dev/null --noproxy '*' --cacert "$CA" -u "poc-ecriture:$(cat "$W/mdp")" -X PUT -H 'Content-Type: application/vnd.oci.image.manifest.v1+json' --data-binary "@$W/att-m.json" "https://$ZOT/v2/$ESSAI/manifests/sha256-${s#sha256:}.att" || echo "KO   pose de $1"; }
  juge() { provenance "$ESSAI" "$s" "$1" "u1 u2" "$D3" "$D1" "$D2" "$I1" "$I2"; }
  poser conforme; attendu "attestation conforme" "$(juge "$W/a.pub")" conforme; attendu "autre clé" "$(juge "$W/b.pub")" "enveloppes refusées"
  poser tache; x=$(juge "$W/a.pub"); attendu "tâche changée" "$(grep -c 'dépendance absente' <<< "$x")" 1; echo "     ${x:0:200}"
  poser manquant; x=$(juge "$W/a.pub"); attendu "énoncé manquant" "$(grep -c '^énoncés' <<< "$x")" 1; echo "     ${x:0:200}"
  poser plus; x=$(juge "$W/a.pub"); attendu "septième dépendance" "$(grep -c '7 dépendances' <<< "$x")" 1
}

etat_confiance() { k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end'; }
pretes() { k get deploy -n "$1" "$2" -o json | jq -r '"\(.status.readyReplicas // 0)/\(.spec.replicas)"'; }
# signed=failed est terminal pour Chains 0.29.9 (annotations.go, reconciledFromAnnotations) : ces runs n'attendent pas de signature, ils sont montrés à part
arriere() { k get pipelineruns,taskruns -A -o json | jq -r --arg m "${1:-}" '.items[] | select((.status.completionTime // "") != "" and (.metadata.annotations["chains.tekton.dev/signed"] // "") == $m)
  | "\(.kind) \(.metadata.namespace)/\(.metadata.name) \(.metadata.creationTimestamp) \(.status.conditions[0].reason) signed=\(.metadata.annotations["chains.tekton.dev/signed"] // "-")"'; }
en_cours() { k get pipelineruns,taskruns -A -o json | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucun" else join(",") end'; }
liste() { k get cm -n porte porte -o json | jq -j '.data["taches.yml"]'; }
uid() { k get "$1" -n builds "$2" -o jsonpath='{.metadata.uid}'; }
etat_run() { # nom : conditions du run, puis de ses TaskRuns
  k get pipelinerun -n builds "$1" -o json | jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | sort | join(",")'
  k get taskrun -n builds -l "tekton.dev/pipelineRun=$1" -o json | jq -r '.items[] | "\(.metadata.labels["tekton.dev/pipelineTask"]):\([.status.conditions[] | "\(.type)=\(.status)"] | sort | join(","))"' | sort; }
BON="Succeeded=True,TrustedResourcesVerified=True"; ATTENDU_RUN="$BON prefetch:$BON publier:$BON"

etape_releve() {
  local l d s a f x; echo "mémoire disponible sur l'hôte : $(free -m | awk 'NR == 2 {print $7}') Mo"
  attendu "nœuds prêts" "$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "Cilium prêt" "$(k get ds -n kube-system cilium -o json | jq -r '"\(.status.numberReady)/\(.status.desiredNumberScheduled)"')" 3/3
  echo "     OpenBao $(etat_confiance) ; Chains $(pretes tekton-chains tekton-chains-controller) ; TSA $(pretes tsa timestamp-authority)"
  arriere > "$W/arriere.txt"; attendu "runs finis en attente d'une signature de Chains (arriéré)" "$(wc -l < "$W/arriere.txt")" 0; head -20 "$W/arriere.txt" | sed 's/^/     /'; echo "     abandonnés par Chains (failed, jamais repris) : $(arriere failed | awk '{print $2}' | paste -sd" " -)"
  echo "     runs en cours : $(en_cours) "
  k get cronjobs -A -o json | jq -r '.items[] | "     CronJob \(.metadata.namespace)/\(.metadata.name) : \(.spec.schedule), suspendu \(.spec.suspend // false), dernier \(.status.lastScheduleTime // "-"), dernier réussi \(.status.lastSuccessfulTime // "-")"'
  x=$(curl -s --noproxy '*' --cacert "$CA" https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/branches/main | jq -r '.commit.id // "-"')
  for s in $(k get triggertemplates -n declencheurs -o jsonpath='{.items[*].metadata.name}'); do attendu "run $s-${x:0:12} présent (sinon rattrapage le crée)" "$(k get pipelinerun -n builds "$s-$x" -o name 2> /dev/null | wc -l)" 1; done
  echo "== Zot"; fichiers
  photo | sed 's/^/     /'; while IFS='|' read -r l d; do attendu "tag en service $l" "$(digest "$l")" "$d"; done <<< "$SERVICE"
  while IFS='|' read -r d f s a; do attendu "$d:$TAG et ${a:7:12}" "$(digest "$d:$TAG") $(digest "$d@$a")" "absent absent"; attendu "   ${a:7:12} dans la liste revue" "$(liste | grep -c "${a#sha256:}")" 0; done <<< "$A_POUSSER"
  for x in "$I1" "$I2"; do attendu "image ${x%@*}" "$(digest "$x")" "${x#*@}"; done
  attendu "bundle de publier-fermeture, déjà publié" "$(digest "$P2@$D2")" "$D2"
  attendu "fermeture prévue, .sig, .att, horodatages (essai du 25/12)" "$(digest "$ESSAI@$FERMETURE") $(tags_de "$ESSAI" "$FERMETURE" sig) $(tags_de "$ESSAI" "$FERMETURE" att) $(horodatages "$FERMETURE")" "$FERMETURE 1 1 2"
  for x in 192.168.161.13 192.168.161.12; do s=$("${SSH[@]}" "poc@$x" 'df -B1 --output=avail / | tail -n 1' < /dev/null | tr -d ' '); attendu "place sur $x, 2 Go au moins ($((s / 1048576)) Mio)" "$([ "${s:-0}" -ge 2147483648 ] && echo oui || echo non)" oui; done
  echo "== règles"
  attendu "run $RUN" "$(k get pipelinerun -n builds "$RUN" -o name 2> /dev/null | wc -l)" 0
  attendu "tekton-references" "$(k get validatingpolicies.policies.kyverno.io tekton-references -o json | jq -r '.spec.validationActions | join(",")')" Deny
  attendu "VerificationPolicy taches-plateforme : mode" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o jsonpath='{.spec.mode}')" enforce
  attendu "   sa clé" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o json | jq -r '.spec.authorities[0].key.data' | openssl pkey -pubin -outform DER 2> /dev/null | sha256sum | cut -c1-16)" "$(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)"
  attendu "sans politique correspondante" "$(k get cm -n tekton-pipelines feature-flags -o json | jq -r '.data["trusted-resources-verification-no-match-policy"]')" fail
  attendu "commit dans la forge" "$(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --cacert "$CA" "https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/git/commits/$COMMIT")" 200
  echo "     liste revue : $(liste | sha256sum | cut -c1-16)"
  echo "== témoins s4b-sources-1 et -2 (mêmes contrôles que l'essai)"
  for x in s4b-sources-1 s4b-sources-2; do attendu "$x" "$(etat_run "$x" | paste -sd' ' -)" "$ATTENDU_RUN"; done
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"
  attendu "fermeture ${S_FERMETURE:7:12} : .sig, .att, horodatages" "$(tags_de "$S_DEPOT" "$S_FERMETURE" sig) $(tags_de "$S_DEPOT" "$S_FERMETURE" att) $(horodatages "$S_FERMETURE")" "1 1 4"
  attendu "provenance de s4b-sources-1" "$(provenance "$S_DEPOT" "$S_FERMETURE" "$W/chains.pub" "$(uid pipelinerun s4b-sources-1) $(uid taskrun s4b-sources-1-publier) $(uid pipelinerun s4b-sources-2) $(uid taskrun s4b-sources-2-publier)" "$E3" "$E1" "$E2" "$I0" "$I2")" conforme
  attendu "$RUN1" "$(etat_run "$RUN1" | paste -sd' ' -)" "$ATTENDU_RUN"
  attendu "provenance de $RUN1" "$(provenance "$ESSAI" "$FERMETURE" "$W/chains.pub" "$(uid pipelinerun "$RUN1") $(uid taskrun "$RUN1-publier")" "$A3" "$A1" "$D2" "$J1" "$I2")" conforme
}

etape_admission() {
  rendu; attendu "run admis à blanc" "$(k create --dry-run=server -f "$W/pr.json" -o name 2> "$W/dry.err" || head -c 300 "$W/dry.err")" "pipelinerun.tekton.dev/$RUN"
  k create --dry-run=server -f "$W/temoin.json" -o name > "$W/t.out" 2> "$W/t.err"; attendu "témoin par tag" "$(wc -l < "$W/t.out") $(grep -c 'tekton-references' "$W/t.err")" "0 1"; echo "     $(grep -o 'tekton-references.*' "$W/t.err" | cut -c1-200)"
  attendu "run $RUN après coup" "$(k get pipelinerun -n builds "$RUN" -o name 2> /dev/null | wc -l)" 0
}

etape_reprise() { # comme u24-reprise-openbao.sh (brique 16, 18/12/2026) ; journaux de la 08 hors du dépôt
  local t j; accord; arriere > "$W/arriere.txt"; [ ! -s "$W/arriere.txt" ] || [ "${ARRIERE:-}" = vu ] || arret "$(wc -l < "$W/arriere.txt") run(s) sans signature : Chains les signerait à son retour ; ARRIERE=vu après accord du propriétaire"
  [ "$(etat_confiance)" = scellé ] || arret "OpenBao $(etat_confiance) : déjà repris par quelqu'un, aucun pod n'est supprimé"
  export RESULTATS=$W/reprise DISTRO=rke2; mkdir -p "$RESULTATS"
  mise run confiance:openbao -- deverrouiller controle < /dev/null || arret "descellement ou contrôle"
  k delete pod -n tsa -l app=timestamp-authority --wait=false > /dev/null; kubectl rollout status -n tsa deployment/timestamp-authority --timeout=180s < /dev/null | tail -1
  kubectl delete pod -n tekton-chains -l app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller --wait=true --timeout=120s < /dev/null > /dev/null
  kubectl rollout status -n tekton-chains deployment/tekton-chains-controller --timeout=180s < /dev/null | tail -1
  mise run confiance:tsa -- temoin < /dev/null || arret "jeton témoin de la TSA"
  attendu "OpenBao, Chains, TSA" "$(etat_confiance) $(pretes tekton-chains tekton-chains-controller) $(pretes tsa timestamp-authority)" "descellé 1/1 1/1"
  t=$(date -u +%FT%TZ); for _ in $(seq 120); do   # premier passage réussi créé après la reprise : ce qu'il rattrape ne vient pas de l'essai
    j=$(k get jobs -n horodatage -o json | jq -r --arg t "$t" '[.items[] | select(.metadata.creationTimestamp > $t and (.status.succeeded // 0) > 0)] | sort_by(.metadata.creationTimestamp) | .[0].metadata.name // empty'); [ -z "$j" ] || break; sleep 5; done
  attendu "horodatage, un passage réussi après la reprise" "$([ -n "$j" ] && echo oui || echo non)" oui; [ -z "$j" ] || k logs -n horodatage "job/$j" -c horodater 2>&1 | grep '^FIN' | cut -c1-240 | sed 's/^/     /'
}

etape_pousser() {
  local c=0 h; accord; fichiers; h=$(liste | sha256sum); [ "$KO" = 0 ] || arret "écart avant la poussée"
  auth "$MDP"; echo "début $(date -u +%FT%TZ)"; pousser_tout > "$W/pousse.txt" || c=$?; rm -r -f -- "${W:?}/auth"; sed 's/^/     /' "$W/pousse.txt"
  attendu "poussées, code" "$c" 0; [ "$c" = 0 ] || arret "voir plus haut"; relus; attendu "liste revue inchangée" "$(liste | sha256sum)" "$h"
}

etape_essai() {
  local h st d x t0 u1 u2; accord; case ${OPTION:-} in A|B) ;; *) arret "OPTION=A ou B requise" ;; esac
  echo "option $OPTION ; Cilium prêt depuis : ${CILIUM_PRET:?heure UTC de « Cilium prêt »} ; mémoire disponible : $(free -m | awk 'NR == 2 {print $7}') Mo"
  [ $(($(date +%s) - $(date -d "$CILIUM_PRET" +%s))) -ge 600 ] || arret "moins de dix minutes depuis « Cilium prêt »"
  rendu; [ -n "$RENDU" ] || arret "run non épinglé"; attendu "OpenBao, Chains, TSA" "$(etat_confiance) $(pretes tekton-chains tekton-chains-controller) $(pretes tsa timestamp-authority)" "$([ "$OPTION" = A ] && echo "descellé 1/1 1/1" || echo "scellé 0/1 0/1")"
  attendu "bundles dans Zot" "$(digest "$P1@$D1") $(digest "$P2@$D2") $(digest "$P3@$D3")" "$D1 $D2 $D3"
  attendu "fermeture prévue, .sig, .att, horodatages avant" "$(tags_de "$ESSAI" "$FERMETURE" sig) $(tags_de "$ESSAI" "$FERMETURE" att) $(horodatages "$FERMETURE")" "1 1 2"
  attendu "run $RUN" "$(k get pipelinerun -n builds "$RUN" -o name 2> /dev/null | wc -l)" 0; [ "$KO" = 0 ] || arret "écart avant la création : rien n'est créé"
  h=$(liste | sha256sum); photo > "$W/avant.txt"; t0=$(date -u +%FT%TZ); k create -f "$W/pr.json" || arret "création refusée"; echo "créé vers $t0"
  for _ in $(seq 450); do st=$(k get pipelinerun -n builds "$RUN" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}'); case $st in True|False) break ;; esac; sleep 2; done
  k get pipelinerun -n builds "$RUN" -o json > "$W/run.json"; cp "$W/run.json" "$SORTIE/run.json"; jq -r '"     \(.status.startTime) -> \(.status.completionTime) ; \(.status.conditions[] | "\(.type) \(.reason) : \(.message // "" | .[0:200])")"' "$W/run.json"
  for x in prefetch publier; do echo "## $x"; k logs -n builds "$(k get taskrun -n builds "$RUN-$x" -o jsonpath='{.status.podName}')" --all-containers 2>&1 | grep -vE '^\s*$' | cut -c1-260 | sed 's/^/  | /'; done
  attendu "run et TaskRuns" "$(etat_run "$RUN" | paste -sd' ' -)" "$ATTENDU_RUN"
  attendu "résultats" "$(jq -r '[.status.results[]? | "\(.name)=\(.value)"] | sort | join(" ")' "$W/run.json")" "IMAGE_DIGEST=$FERMETURE IMAGE_URL=$REG/$ESSAI"
  d=$(jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value' "$W/run.json")   # contrôles sur le digest rendu, même s'il n'est pas le prévu
  if [ "$OPTION" = A ] && [ "$st" = True ] && [[ $d =~ ^sha256:[0-9a-f]{64}$ ]]; then
    for _ in $(seq 90); do [ "$(for x in "pipelinerun/$RUN" "taskrun/$RUN-prefetch" "taskrun/$RUN-publier"; do k get -n builds "$x" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}'; done)" = truetruetrue ] && break; sleep 2; done
    for _ in $(seq 60); do [ "$(horodatages "$d")" -ge 4 ] && break; sleep 5; done; k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"
    u1=$(uid pipelinerun "$RUN"); u2=$(uid taskrun "$RUN-publier")
    attendu ".sig, .att, horodatages" "$(tags_de "$ESSAI" "$d" sig) $(tags_de "$ESSAI" "$d" att) $(horodatages "$d")" "1 1 4"
    attendu "provenance, clé de Chains" "$(provenance "$ESSAI" "$d" "$W/chains.pub" "$u1 $u2 $(uid pipelinerun "$RUN1") $(uid taskrun "$RUN1-publier")" "$D3" "$D1" "$D2" "$I1" "$I2")" conforme
    attendu "annotation signed des trois objets" "$(k get pipelinerun,taskrun -n builds -o json | jq -r --arg r "$RUN" '[.items[] | select(.metadata.name == $r or .metadata.labels["tekton.dev/pipelineRun"] == $r) | .metadata.annotations["chains.tekton.dev/signed"] // "-"] | join(" ")')" "true true true"
    cp "$W/att.json" "$SORTIE/att.json"
  else echo "     NON COUVERT : signature de Chains, provenance, horodatage (option $OPTION, statut $st)"; fi
  photo > "$W/apres.txt"; attendu "bundles et tags inchangés" "$(cmp -s "$W/avant.txt" "$W/apres.txt" && echo oui || echo non)" oui; attendu "liste revue inchangée" "$(liste | sha256sum)" "$h"
  x=$(jq -r .metadata.creationTimestamp "$W/run.json"); attendu "runs créés dans le cluster depuis $x" "$(k get pipelinerun -A -o json | jq -r --arg t "$x" '[.items[] | select(.metadata.creationTimestamp >= $t) | .metadata.name] | join(" ")')" "$RUN"
  echo "     restent dans builds : $(k get pipelinerun,taskrun,pod,pvc -n builds -o json | jq -r --arg r "$RUN" '[.items[] | select(.metadata.name == $r or .metadata.labels["tekton.dev/pipelineRun"] == $r or any(.metadata.ownerReferences[]?; .name == $r)) | "\(.kind)/\(.metadata.name)"] | join(", ")')"
}

audit() { curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" \
  --data-urlencode "start=${DEPUIS:?epoch}" --data-urlencode limit=1000 | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT" and (.object | contains("/manifests/"))) | "\(.time) \(.subject) \(.object) \(.status)"' | sort; }
etape_loki() { # manifestes écrits dans Zot depuis DEPUIS (avant la poussée), par compte ; à lire avant l'extinction
  local m x c n; case ${OPTION:-} in A|B) ;; *) arret "OPTION=A ou B requise" ;; esac
  for c in "/v2/tekton/|poc-ecriture=$NB" "/v2/$ESSAI/|$([ "$OPTION" = A ] && echo "poc-build=3 ")poc-fermetures=1" "/v2/horodatage/bundles/manifests/${FERMETURE#sha256:}|$([ "$OPTION" = A ] && echo poc-horodatage=2)"; do
    m=${c%%|*}; for _ in $(seq 24); do x=$(audit "$m"); n=$(awk 'NF {print $2}' <<< "$x" | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -); [ "$n" = "${c#*|}" ] && break; sleep 5; done
    attendu "Loki, manifestes sous $m" "${n:-aucun}" "$([ -n "${c#*|}" ] && echo "${c#*|}" || echo aucun)"; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-230; done
}

[ $# -gt 0 ] || { sed -n 2,14p "$0"; exit 64; }
[ $# = 1 ] || [[ " $* " != *" hote "* ]] || { echo "hote se joue seul : il pointe Zot et kubectl vers des objets jetables"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
umask 077; mkdir -p "$SORTIE"; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/tekton-cluster.XXXXXX"); mkdir "$W/anonyme"; echo '{}' > "$W/anonyme/config.json"
fin() { [ -z "$pid" ] || { kill "$pid"; wait "$pid"; } 2> /dev/null; rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
