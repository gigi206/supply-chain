#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I5 : construction de sample-app dans le cluster, UN SEUL PipelineRun neuf (go-1-26-12-sample-app-1), avec la pipeline et
# construire-image signées le 30/12/2026. Remplace construction.sh construire (cadrage, I5) : rien n'est supprimé ni réappliqué, aucun témoin en échec.
#   hote       HÔTE SEUL, VM éteintes : run rendu et comparé à celui du 01/12, règles Kyverno du dépôt, vérificateur de provenance et ses témoins
#   --- CLUSTER ALLUMÉ, puis « tekton_cluster.sh reprise » (accord : descellement d'OpenBao, pods de la TSA et de Chains recréés) ---
#   releve     lecture seule : cluster, gabarit en service, objets dans Zot, réseau de builds, règles, admission à blanc, témoin de provenance
#   construire ACCORD ; ÉCRIT DANS LE CLUSTER ET, DÉFINITIVEMENT, DANS ZOT (image, .sig, .att, horodatages). Relevé refait avant : un écart, rien n'est créé
#   controle   lecture seule, rejouable : le run créé, son image, ses signatures, ses horodatages, sa provenance
#   loki       lecture seule, lit controle.key : manifestes écrits dans Zot depuis DEPUIS (epoch), par compte
# Usage : [ACCORD='…'] [CILIUM_PRET=<heure UTC>] mise -C <principale> exec -- bash <chemin absolu> <étape>…   Arrêt à la première étape en écart.
set -uo pipefail
export LC_ALL=C; umask 077
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20 B=poc/bricks
O=$HOME/.cache/supply-chain-poc/08; PKI=$O/pki; CA=$PKI/ca-poc.crt; REG=sc-stockage.poc.test:5000 ZOT=192.168.161.13:5000
RUN=go-1-26-12-sample-app-1; COMMIT=6391fd437f26696847041be3226bbbf633f55a2f ARBRE=30e808ffa327288c656ddda7b6fafe4005234b77
GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git; J7=$O/travail/construction; IMG=builds/sample-app
VPL=2f0961fecca9324345bda393e3f46e39ebd931869a4116f722f7b0c8cd8cf64f VCI=4dcbc4b7468137d894bb40085b32b9cc816a37bfece3204ed06466ee4741eb6b
VB=8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7 VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
ref() { awk -F'\t' -v o="$1" '$1 == o {sub("sha256:", "", $3); print $3}' "$h/signees/refs.tsv"; }; pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }
NPL=$(ref sample-app) NCI=$(ref construire-image) NB=$(pred image_de_build) NI=$(pred image)
SORTIE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/construction   # run, journaux et attestations, hors de git
export KUBECONFIG=${KUBECONFIG_ESSAI:-$HOME/.kube/supply-chain-poc.yaml}
SSH=(ssh -i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); echo "## arrêt : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; exit 1; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
digest() { local d; d=$(anonyme crane digest "$ZOT/$1" 2> "$W/crane.err") && echo "$d" || { grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err" && echo absent || echo "non concluant"; }; }
tags_de() { anonyme crane ls "$ZOT/$IMG" 2> /dev/null | grep -cE "^sha256-$1\.$2$"; }
horodatages() { anonyme crane ls "$ZOT/horodatage/bundles" 2> /dev/null | grep -c "^$1-"; }
lire() { git -C "$PR" show "$C:$1"; }

rendre() { # nom, référence de la pipeline ; ressource du gabarit sur l'entrée standard. Recopie de pr_j7 (construction.sh), avec kata
  jq --arg n "$1" --arg b "$2" --arg c "$COMMIT" --arg u "$GIT" '.metadata.name = $n
    | .spec.pipelineRef.params |= map(if .name == "bundle" then .value = $b elif .name == "name" then .value = "sample-app" else . end)
    | .spec.params |= map(if .name == "commit" then .value = $c elif .name == "depot" then .value = $u else . end)
    | .spec.workspaces = [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}]
    | .spec.taskRunSpecs = [{pipelineTaskName: "construire", podTemplate: (.spec.taskRunTemplate.podTemplate + {runtimeClassName: "kata"})}]'; }
rendu() { # le run à créer, depuis le gabarit du dépôt
  lire $B/08-trust-plane/politique/gabarit-sample-app.yaml | sed "s#@PIPELINE@#$REG/tekton/pipelines/sample-app@sha256:$VPL#" \
    | /usr/bin/python3 -I -c 'import json, sys, yaml; json.dump(yaml.safe_load(sys.stdin)["spec"]["resourcetemplates"][0], sys.stdout)' > "$W/gabarit.json"
  rendre "$RUN" "$REG/tekton/pipelines/sample-app@sha256:$NPL" < "$W/gabarit.json" > "$W/pr.json"
  rendre "$RUN" "$REG/tekton/pipelines/sample-app:go1.26.12" < "$W/gabarit.json" > "$W/temoin.json"; }
valeurs() { # uid run fichier-signé [ancien neuf]… : paramètres de verifier_prov.py
  local s; s=$(sed -n 's/^ *tekton.dev\/signature: *//p' "$3" | tr -d '"'); jq -n --arg u "$1" --arg r "$2" --arg s "$s" '{uid: $u, run: $r, signature: $s,
    remplacer: ($ARGS.positional as $a | [range(0; $a | length; 2) | {($a[.]): $a[. + 1]}] | add // {})}' --args "${@:4}"; }
verifier() { /usr/bin/python3 -I "$h/verifier_prov.py" "$J7/prov.json" "$1" "$2" 2>&1 | tail -1; }
attestations() { # digest clé → $W/att.json
  anonyme cosign verify-attestation --key "$2" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" "$ZOT/$IMG@sha256:$1" > "$W/att.json" 2> "$W/cosign.err" && echo acceptées || echo refusées; }

etape_hote() {
  local n c d r; export KUBECONFIG=/dev/null; rendu
  echo "== C-1 run rendu"
  rendre j7-sample-app "$REG/tekton/pipelines/sample-app@sha256:$VPL" < "$W/gabarit.json" | jq -S . > "$W/j7.json"
  attendu "gabarit aux valeurs de Go 1.26.11 = run du 01/12" "$(jq -S . "$J7/pr-j7-sample-app.json" | cmp -s - "$W/j7.json" && echo égal || echo différent)" égal
  diff "$W/j7.json" <(jq -S . "$W/pr.json") | grep '^[<>]' > "$W/d"; sed 's/^/     /' "$W/d"; attendu "lignes changées" "$(grep -c '^<' "$W/d") $(grep -c '^>' "$W/d")" "2 2"
  lire $B/08-trust-plane/politique/admission.yaml > "$W/r1.yaml"; lire $B/08c-durcissement/politiques/kyverno/durcissement.yaml > "$W/r2.yaml"
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  for n in pr temoin; do c=0; kyverno apply "$W/r1.yaml" "$W/r2.yaml" --resource "$W/$n.json" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/$n.txt" 2>&1 || c=$?
    attendu "règles Kyverno du dépôt, $n" "$([ $c = 0 ] && echo admis || echo refusé)" "$([ $n = pr ] && echo admis || echo refusé)"; done
  attendu "témoin par étiquette : règle qui refuse" "$(grep -c tekton-references "$W/temoin.txt" | sed 's/^[1-9][0-9]*$/citée/')" citée
  echo "== C-2 vérificateur de provenance"
  d=$(jq -r .predicate.runDetails.metadata.invocationId "$J7/prov.json"); jq -c . "$J7/prov.json" > "$W/ref.json"
  valeurs "$d" j7-sample-app "$J7/sample-app-signee.yaml" > "$W/v.json"; attendu "référence, valeurs de Go 1.26.11" "$(verifier "$W/ref.json" "$W/v.json")" conforme
  # provenance attendue pour Go 1.26.12, fabriquée depuis la référence (uid et nom de run neufs, y compris dans les contenus signés)
  /usr/bin/python3 -I - "$W" "$d" "$RUN" "$h/signees/sample-app.signee.yaml" "$VPL" "$NPL" "$VCI" "$NCI" "$VB" "$NB" "$VI" "$NI" <<'P'
import base64, copy, json, re, sys
w, uid, run, sig, *r = sys.argv[1:]; s = open(w + "/ref.json").read()
def ch(x):
    for a, b in list(zip(r[::2], r[1::2])) + [(uid, "u-neuf"), ("j7-sample-app", run)]: x = x.replace(a, b)
    return x
e = json.loads(ch(s)); D = e["predicate"]["buildDefinition"]["resolvedDependencies"]
for d in D:
    if d.get("content"): d["content"] = base64.b64encode(ch(base64.b64decode(d["content"]).decode()).encode()).decode()
e["predicate"]["buildDefinition"]["internalParameters"]["annotations"]["tekton.dev/signature"] = re.search(r"tekton.dev/signature: *(\S+)", open(sig).read())[1]
def ecrire(n, f):
    x = copy.deepcopy(e); f(x, x["predicate"]["buildDefinition"]["resolvedDependencies"]); open(f"{w}/m-{n}", "w").write(json.dumps(x) + "\n")
def dep(l, u): return next(d for d in l if u in (d.get("uri") or ""))
def contenu(l, u, f):
    d = dep(l, u); t = json.loads(base64.b64decode(d["content"])); f(t); d["content"] = base64.b64encode(json.dumps(t).encode()).decode()
z = "0" * 64
ecrire("saine", lambda x, l: None)
ecrire("sujet", lambda x, l: x["subject"][0]["digest"].update(sha256=z))
ecrire("tâche", lambda x, l: dep(l, "tasks/construire-image")["digest"].update(sha256=r[2]))
ecrire("image-de-build", lambda x, l: dep(l, "builder-go-voie-d")["digest"].update(sha256=r[4]))
ecrire("commit", lambda x, l: dep(l, "git+")["digest"].update(sha1="0" * 40))
ecrire("en-trop", lambda x, l: l.append({"uri": "oci://ailleurs/x", "digest": {"sha256": z}}))
ecrire("absente", lambda x, l: l.remove(dep(l, "web-dist")))
ecrire("sans-kata", lambda x, l: contenu(l, "tasks/construire-image", lambda t: t["spec"]["podTemplate"].pop("runtimeClassName")))
ecrire("non-vérifiée", lambda x, l: contenu(l, "tasks/publier-image", lambda t: [c.update(status="False") for c in t["status"]["conditions"] if c["type"].startswith("Trusted")]))
ecrire("signature", lambda x, l: x["predicate"]["buildDefinition"]["internalParameters"]["annotations"].update({"tekton.dev/signature": "autre"}))
ecrire("parametres", lambda x, l: x["predicate"]["buildDefinition"]["externalParameters"]["runSpec"]["params"].append({"name": "x", "value": "y"}))
ecrire("uid", lambda x, l: x["predicate"]["runDetails"]["metadata"].update(invocationId="autre"))
P
  valeurs u-neuf "$RUN" "$h/signees/sample-app.signee.yaml" "$VPL" "$NPL" "$VCI" "$NCI" "$VB" "$NB" "$VI" "$NI" > "$W/v.json"
  attendu "provenance attendue en Go 1.26.12" "$(verifier "$W/m-saine" "$W/v.json")" conforme
  for c in "sujet|^sujet" "tâche|dépendance absente.*construire-image" "image-de-build|dépendance absente.*builder-go" "commit|dépendance absente.*git" "en-trop|11 dépendances" "absente|9 dépendances" \
    "sans-kata|^TaskRun construire" "non-vérifiée|^TaskRun publier" "signature|^signature de la pipeline" "parametres|^paramètres externes" "uid|^énoncés du run : 0"; do
    r=$(verifier "$W/m-${c%%|*}" "$W/v.json"); attendu "témoin ${c%%|*} : refusé pour son motif" "$(grep -cE "${c#*|}" <<< "$r") $(grep -c '^conforme' <<< "$r")" "1 0"; done
  attendu "référence de Go 1.26.11 jugée aux valeurs neuves : refusée" "$(verifier "$W/ref.json" "$W/v.json")" "énoncés du run : 0"
}

etat_confiance() { k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end'; }
pretes() { k get deploy -n "$1" "$2" -o json | jq -r '"\(.status.readyReplicas // 0)/\(.spec.replicas)"'; }
place() { "${SSH[@]}" "poc@192.168.161.$1" 'df -BM --output=avail,size / | tail -n 1' < /dev/null 2> /dev/null | tr -d M | awk '{print $1, $2}' | grep . || echo "0 0"; }
present() { k get pipelinerun -n builds "$1" -o name 2> "$W/e" | grep -q . && echo oui || { grep -q NotFound "$W/e" && echo non || echo "non concluant"; }; }
reseau_builds() { # invariant de construction.sh politique_sans_sortie, lu sans rien appliquer
  k get netpol -n builds -o json > "$W/np.json"; k get ciliumnetworkpolicy -n builds -o json > "$W/cnp.json"; lire $B/08-trust-plane/selecteurs.jq > "$W/selecteurs.jq"
  attendu "NetworkPolicy qui coupent construire-image, entrée et sortie" "$(jq '[.items[] | select(.spec.podSelector.matchLabels["tekton.dev/task"] == "construire-image" and (.spec.policyTypes | sort) == ["Egress", "Ingress"])] | length' "$W/np.json")" 1
  attendu "NetworkPolicy de builds qui autorisent du trafic" "$(jq '[.items[] | select(((.spec.egress // []) | length) > 0 or ((.spec.ingress // []) | length) > 0)] | length' "$W/np.json")" 0
  attendu "CiliumNetworkPolicy qui ouvrent construire-image" "$(jq -r -L "$W" 'include "selecteurs"; [.items[] | .kind = "CiliumNetworkPolicy" | select(selectionne({"tekton.dev/task": "construire-image"}) and autorise) | nom] | if length == 0 then "aucune" else join(", ") end' "$W/cnp.json")" aucune; }

etape_releve() {
  local x s u; rendu; echo "mémoire disponible sur l'hôte : $(free -m | awk 'NR == 2 {print $7}') Mo"
  attendu "nœuds prêts" "$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "Cilium prêt" "$(k get ds -n kube-system cilium -o json | jq -r '"\(.status.numberReady)/\(.status.desiredNumberScheduled)"')" 3/3
  attendu "OpenBao, Chains, TSA" "$(etat_confiance) $(pretes tekton-chains tekton-chains-controller) $(pretes tsa timestamp-authority)" "descellé 1/1 1/1"
  k get pipelineruns,taskruns -A -o json > "$W/runs.json"
  attendu "runs finis sans signature de Chains" "$(jq -r '[.items[] | select((.status.completionTime // "") != "" and (.metadata.annotations["chains.tekton.dev/signed"] // "") == "") | .metadata.name] | if length == 0 then "aucun" else join(",") end' "$W/runs.json")" aucun
  attendu "runs en cours" "$(jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucun" else join(",") end' "$W/runs.json")" aucun
  k get cronjobs -A -o json | jq -r '.items[] | "     CronJob \(.metadata.namespace)/\(.metadata.name) : \(.spec.schedule), suspendu \(.spec.suspend // false), dernier \(.status.lastScheduleTime // "-")"'
  echo "== gabarit et run"
  k get triggertemplate -n declencheurs sample-app -o json | jq '.spec.resourcetemplates[0]' > "$W/service.json"
  attendu "pipeline du gabarit en service" "$(jq -r '.spec.pipelineRef.params[] | select(.name == "bundle") | .value | sub(".*@sha256:"; "") | .[0:8]' "$W/service.json")" "${VPL:0:8}"
  attendu "run rendu depuis le gabarit en service = depuis le dépôt" "$(rendre "$RUN" "$REG/tekton/pipelines/sample-app@sha256:$NPL" < "$W/service.json" | jq -S . | cmp -s - <(jq -S . "$W/pr.json") && echo égal || echo différent)" égal
  attendu "run $RUN déjà présent" "$(present "$RUN")" non
  x=$(curl -s --noproxy '*' --cacert "$CA" https://192.168.161.13:3000/api/v1/repos/workspace/sample-app/branches/main | jq -r '.commit.id // "-"')
  attendu "tête de main dans la forge" "$x" "$COMMIT"; attendu "run sample-app de cette tête présent (sinon le rattrapage le crée)" "$(present "sample-app-$x")" oui
  echo "== Zot"
  for x in "tekton/pipelines/sample-app|$NPL" "tekton/tasks/construire-image|$NCI" "plateforme/builder-go-voie-d|$NB" "$IMG|$VI"; do attendu "${x%|*}@${x: -64:8}" "$(digest "${x%|*}@sha256:${x#*|}")" "sha256:${x#*|}"; done
  while read -r u s; do attendu "entrée ${u%:} de la provenance de référence" "$(digest "$u@sha256:$s")" "sha256:$s"; done < <(jq -r --arg r "$REG/" --arg a "$VPL $VCI $VB" '.predicate.buildDefinition.resolvedDependencies[] | select(.digest.sha256 != null)
    | select(.digest.sha256 as $d | $a | contains($d) | not) | "\(.uri | sub("^oci://"; "") | sub($r; "")) \(.digest.sha256)"' "$J7/prov.json")
  attendu "image ${NI:0:8} avant : manifeste, .sig, .att, horodatages" "$(digest "$IMG@sha256:$NI") $(tags_de "$NI" sig) $(tags_de "$NI" att) $(horodatages "$NI")" "absent 0 0 0"
  # sc-build : le kubelet purge les images sous 15 % libres ; besoin compté 600 Mio, comme la construction de caddy (même image de build)
  for x in "13|2048|0" "12|600|15"; do IFS='|' read -r u s c <<< "$x"; x=$(place "$u"); attendu "place sur .$u : $x Mio (libres, total) ; après $s Mio, au-dessus de $c %" "$(awk -v b="$s" -v p="$c" '{print ($2 > 0 && ($1 - b) * 100 > p * $2) ? "oui" : "non"}' <<< "$x")" oui; done
  echo "== réseau et règles"; reseau_builds
  attendu "VerificationPolicy taches-plateforme" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o jsonpath='{.spec.mode}')" enforce
  attendu "sans politique correspondante" "$(k get cm -n tekton-pipelines feature-flags -o json | jq -r '.data["trusted-resources-verification-no-match-policy"]')" fail
  attendu "run admis à blanc" "$(k create --dry-run=server -f "$W/pr.json" -o name 2>&1 | head -c 300)" "pipelinerun.tekton.dev/$RUN"
  k create --dry-run=server -f "$W/temoin.json" -o name > "$W/t.out" 2> "$W/t.err"; attendu "témoin par étiquette : refusé par tekton-references" "$(wc -l < "$W/t.out") $(grep -c tekton-references "$W/t.err")" "0 1"
  echo "== témoin : provenance de l'image en service"
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"; echo "     liste revue posée : $(k get cm -n porte porte -o json | jq -j '.data["taches.yml"]' | sha256sum | cut -c1-8)"
  attendu "enveloppes de ${VI:0:8}, clé de Chains" "$(attestations "$VI" "$W/chains.pub")" acceptées
  valeurs "$(jq -r .predicate.runDetails.metadata.invocationId "$J7/prov.json")" j7-sample-app "$J7/sample-app-signee.yaml" > "$W/v.json"; attendu "provenance relue dans Zot = référence" "$(verifier "$W/att.json" "$W/v.json")" conforme
}

etape_construire() {
  local p q st=""; [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : cette étape écrit"; exit 2; }
  echo "accord du propriétaire (verbatim) : « $ACCORD »"; date -d "${CILIUM_PRET:?heure UTC de « Cilium prêt »}" > /dev/null || exit 2
  [ $(($(date +%s) - $(date -d "$CILIUM_PRET" +%s))) -ge 600 ] || arret "moins de dix minutes depuis « Cilium prêt »"
  etape_releve; [ "$KO" = 0 ] || arret "écart avant la création : rien n'est créé"
  echo "== création, $(date -u +%FT%TZ), DEPUIS=$(date +%s)"; k create -f "$W/pr.json" || arret "création refusée"
  for _ in $(seq 150); do p=$(k get pods -n builds -l "tekton.dev/pipelineRun=$RUN,tekton.dev/pipelineTask=construire" -o json 2> /dev/null | jq -r '.items[0] | select(.status.phase == "Running") | .metadata.name'); [ -z "$p" ] || break
    st=$(k get pipelinerun -n builds "$RUN" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}'); [ "$st" != False ] || break; sleep 2; done
  if [ -n "$p" ]; then q=$("${SSH[@]}" poc@192.168.161.12 "sudo env CRI_CONFIG_FILE=/var/lib/rancher/rke2/agent/etc/crictl.yaml /var/lib/rancher/rke2/bin/crictl pods --namespace builds --name $p -q" < /dev/null | sed -n 1p)
    [ -z "$q" ] || "${SSH[@]}" poc@192.168.161.12 "pgrep -af 'qemu-system.*sandbox-$q'" < /dev/null > "$SORTIE/qemu.txt"; fi
  for _ in $(seq 450); do st=$(k get pipelinerun -n builds "$RUN" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}'); case $st in True|False) break ;; esac; sleep 2; done
  echo "fin observée à $(date -u +%FT%TZ), statut ${st:-inconnu}"; etape_controle
}

etape_controle() {
  local x p c d u; k get pipelinerun -n builds "$RUN" -o json > "$SORTIE/run.json" || arret "run illisible"; k get taskrun -n builds -l "tekton.dev/pipelineRun=$RUN" -o json > "$SORTIE/taches.json"
  echo "== C-4"; jq -r '"     \(.status.startTime) -> \(.status.completionTime) ; \(.status.conditions[] | "\(.type) \(.reason) : \(.message // "" | .[0:200])")"' "$SORTIE/run.json"
  for x in preparer construire publier; do p=$(jq -r --arg x "$x" '.items[] | select(.metadata.labels["tekton.dev/pipelineTask"] == $x) | .status.podName // empty' "$SORTIE/taches.json"); [ -n "$p" ] || { echo "     $x : pas de pod"; continue; }
    for c in $(k get pod -n builds "$p" -o jsonpath='{.spec.containers[*].name}'); do k logs -n builds "$p" -c "$c" > "$SORTIE/$x-$c.log" 2>&1; echo "     $x $c : $(grep -v '^\s*$' "$SORTIE/$x-$c.log" | tail -1 | cut -c1-240)"; done; done
  attendu "run" "$(jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | sort | join(",")' "$SORTIE/run.json")" "Succeeded=True,TrustedResourcesVerified=True"
  attendu "TaskRuns" "$(jq -r '[.items[] | "\(.metadata.labels["tekton.dev/pipelineTask"]):\([.status.conditions[] | "\(.type)=\(.status)"] | sort | join(","))"] | sort | join(" ")' "$SORTIE/taches.json")" "$(for x in construire preparer publier; do echo "$x:Succeeded=True,TrustedResourcesVerified=True"; done | paste -sd' ')"
  attendu "arbre du commit" "$(sed -n 's/.*arbre \([0-9a-f]\{40\}\).*/\1/p' "$SORTIE/preparer-step-sources.log" 2> /dev/null)" "$ARBRE"
  if [ -s "$SORTIE/qemu.txt" ]; then attendu "Kata : QEMU" "$(for x in -smp -m; do printf '%s %s ' "$x" "$(tr ' ' '\n' < "$SORTIE/qemu.txt" | grep -A1 -x -m1 -- "$x" | tail -1 | cut -d, -f1)"; done | sed 's/ $//')" "-smp 3 -m 6176M"; else echo "NON COUVERT : processus QEMU non lu pendant la construction (la provenance signée dit le runtimeClassName)"; fi
  d=$(jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value | sub("sha256:"; "")' "$SORTIE/run.json"); attendu "image construite = image prédite" "${d:-aucune}" "$NI"
  [ "$d" = "$NI" ] || arret "ARRÊT NET : l'image n'est pas ${NI:0:8}. Ni scan, ni bascule, ni publier-essai"
  attendu "manifeste dans Zot" "$(digest "$IMG@sha256:$NI")" "sha256:$NI"
  echo "== C-5 et C-6"
  for _ in $(seq 90); do x=$(k get pipelinerun,taskrun -n builds -o json | jq -r --arg r "$RUN" '[.items[] | select(.metadata.name == $r or .metadata.labels["tekton.dev/pipelineRun"] == $r) | .metadata.annotations["chains.tekton.dev/signed"] // "-"] | join(" ")'); [ "$x" != "true true true true" ] || break; sleep 2; done
  attendu "signés par Chains : run et trois TaskRuns" "$x" "true true true true"
  for _ in $(seq 60); do [ "$(horodatages "$NI")" -ge 2 ] && break; sleep 5; done; attendu ".sig, .att, horodatages" "$(tags_de "$NI" sig) $(tags_de "$NI" att) $(horodatages "$NI")" "1 1 2"
  k get cm -n porte porte -o json | jq -j '.data["chains.pub"]' > "$W/chains.pub"; attendu "enveloppes de ${NI:0:8}, clé de Chains" "$(attestations "$NI" "$W/chains.pub")" acceptées; cp "$W/att.json" "$SORTIE/att.json"
  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 2> /dev/null | openssl pkey -pubout -out "$W/autre.pub"; u=$(jq -r .metadata.uid "$SORTIE/run.json")
  valeurs "$u" "$RUN" "$h/signees/sample-app.signee.yaml" "$VPL" "$NPL" "$VCI" "$NCI" "$VB" "$NB" "$VI" "$NI" > "$W/v.json"; attendu "provenance" "$(verifier "$SORTIE/att.json" "$W/v.json")" conforme
  attendu "enveloppes, autre clé" "$(attestations "$NI" "$W/autre.pub")" refusées
  attendu "image en service inchangée" "$(digest "$IMG@sha256:$VI")" "sha256:$VI"
  echo "     place sur sc-build après, Mio (libres, total) : $(place 12)"
  echo "     restent dans builds : $(k get pipelinerun,taskrun,pod,pvc -n builds -o json | jq -r --arg r "$RUN" '[.items[] | select(.metadata.name == $r or .metadata.labels["tekton.dev/pipelineRun"] == $r or any(.metadata.ownerReferences[]?; .name == $r)) | "\(.kind)/\(.metadata.name)"] | join(", ")')"
}

etape_loki() {
  local c m x n; for c in "/v2/$IMG/|poc-build=3 poc-images=1" "/v2/horodatage/bundles/manifests/$NI|poc-horodatage=2"; do m=${c%%|*}
    for _ in $(seq 24); do x=$(curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"audit-zot\"} |= \"$m\"" \
        --data-urlencode "start=${DEPUIS:?epoch de la création}" --data-urlencode limit=1000 | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT" and (.object | contains("/manifests/"))) | "\(.time[0:19])Z \(.subject) \(.object) \(.status)"' | sort)
      n=$(awk 'NF {print $2}' <<< "$x" | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' -); [ "$n" != "${c#*|}" ] || break; sleep 5; done
    attendu "Loki, manifestes sous $m" "${n:-aucun}" "${c#*|}"; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-230; done
}

[ $# -gt 0 ] || { sed -n 2,11p "$0"; exit 64; }
[ $# = 1 ] || [[ " $* " != *" hote "* ]] || { echo "hote se joue seul"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
for x in "$NPL" "$NCI" "$NB" "$NI"; do [[ $x =~ ^[0-9a-f]{64}$ ]] || { echo "digest illisible"; exit 1; }; done
C=$(git -C "$PR" rev-parse --verify "$REF^{commit}") || exit 1; mkdir -p "$SORTIE"
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/construire.XXXXXX"); mkdir "$W/anonyme"; echo '{}' > "$W/anonyme/config.json"; trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD), principale ${C:0:8}"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
