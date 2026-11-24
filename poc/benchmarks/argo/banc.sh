#!/usr/bin/env bash
# Banc Argo en kind, premier jalon : captures d'un Workflow intègre (accord du propriétaire du 24/11/2026 : « Oui, kind »).
# Cluster jetable argo-l3, un nœud plafonné à 4 Go sans swap. Isolation : kubeconfig dédié, jamais fusionné ; cache dédié ; API sur
# 127.0.0.1 ; registre Zot dans le nœud, donc effacé avec lui. Le cluster en service n'est que lu (etape sante).
#   banc.sh sante <nom>   relevé en lecture seule de RKE2 et de l'hôte, dans resultats/kind-sante-<nom>.log
#   banc.sh prealables    heure, mémoire (8 Go), absence du cluster et du kubeconfig
#   banc.sh surveiller    boucle : mémoire toutes les 5 s, suppression du cluster sous 4 Go disponibles (à lancer en fond)
#   banc.sh cluster | images | argo <namespace-install.yaml> | modele [nom] | workflow <passe> [modèle] | capture <passe> [modèle]
#   banc.sh secret-repli | regles | etat | modeles | openbao | attesteur | reseau (deuxième jalon, attaques : attaques.sh)
#   banc.sh demonter      suppression du cluster, contrôles
# Chaque étape s'arrête au premier écart.
set -euo pipefail
cd "$(dirname "$0")"
CL=argo-l3
NODE=kindest/node:v1.35.8@sha256:07b2536e30b803ed61d1677a79df6115f798ce64c80f9e22f6ed45afd09323c0
CTRL=quay.io/argoproj/workflow-controller@sha256:a012a639ead374a4a9306093d6b29dfdc7e6c4c1a85c684582cb961a6cc8bcf3
EXEC=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
BAO=ghcr.io/openbao/openbao@sha256:5046911075e137e154ce49ab051502f4ec7cf367d484ae4a4dce665d9b90561f
MODELES="banc-v1 banc-sonde-v1 banc-long-v1"
MANIFESTE_SHA=acf23714e633a9c9808e9e72550e1ce13e8cb4ea20398a4d9b540022c6469164
REG=zot.registre.svc:5055
C=$HOME/.cache/supply-chain-argo-l3
export KUBECONFIG=$HOME/.kube/supply-chain-argo-l3.yaml
N=$CL-control-plane
DECL=system:serviceaccount:declencheurs:declencheur
heure() { date -u +%Y-%m-%dT%H:%M:%SZ; }
dispo() { awk '/MemAvailable/ {print int($2 / 1024)}' /proc/meminfo; }
ko() { echo "KO   $*" >&2; exit 1; }
existe() { kind get clusters 2>/dev/null | grep -qx "$CL"; }

case ${1:-} in
sante)
  {
    heure
    echo "mémoire disponible : $(dispo) Mo"
    K() { kubectl --kubeconfig "$HOME/.kube/supply-chain-poc.yaml" --request-timeout=15s "$@"; }
    K get nodes -o custom-columns=NOM:.metadata.name,PRET:'.status.conditions[?(@.type=="Ready")].status' --no-headers
    # Pods : indication seulement, non attribuable au banc (CronJobs à la minute, autre session).
    K get pods -A -o json | jq -r '[.items[] | select(.metadata.ownerReferences[0].kind != "Job") | {p: .status.phase, r: ([.status.containerStatuses[]?.restartCount] | add // 0)}]
      | "pods hors Jobs \(length) ; phases \(group_by(.p) | map("\(.[0].p)=\(length)") | join(" ")) ; redémarrages cumulés \(map(.r) | add) (non attribuable)"'
    K get leases -n kube-system -o json | jq -r '.items[] | select(.metadata.name == "kube-controller-manager" or .metadata.name == "kube-scheduler")
      | "bail \(.metadata.name) : transitions \(.spec.leaseTransitions // 0)"'
    virsh -c qemu:///system list --state-running --name | sort | tr '\n' ' '; echo
  } 2>&1 | tee "resultats/kind-sante-$2.log" ;;
prealables)
  heure
  h=$(date -u +%-H); j=$(date -u +%Y%m%d%H)
  [ "$h" -ne 9 ] || ko "créneau du scan quotidien (09:30 UTC)"
  [ "$j" -lt 2026112513 ] || ko "R4 de la 07c possible depuis 13:27:42Z : accord à redemander"
  m=$(dispo); [ "$m" -ge 8192 ] || ko "mémoire disponible $m Mo, moins de 8192"
  r=$(pgrep -af '(rejeu|replay|rebuild)\.sh' | grep -v "^$$ " | cut -c1-120 || true)
  [ -z "$r" ] || ko "rejeu ou reconstruction en cours : $r"
  existe && ko "cluster $CL déjà présent"
  [ ! -s "$KUBECONFIG" ] || ! kubectl config get-contexts -o name 2>/dev/null | grep -q . || ko "kubeconfig déjà occupé"
  echo "OK   mémoire disponible $m Mo ; aucun cluster $CL ; heure admise"
  echo "conteneurs en marche : $(docker ps -q | wc -l) ; clusters kind : $(kind get clusters 2>/dev/null | wc -l)" ;;
surveiller)
  mkdir -p "$C"; rm -f "$C/arret"; min=999999
  echo "$(heure) surveillance, seuil 4096 Mo, mémoire $(dispo) Mo"
  while [ ! -e "$C/arret" ]; do
    m=$(dispo); [ "$m" -lt "$min" ] && min=$m && echo "$(heure) minimum $min Mo"
    if [ "$m" -lt 4096 ]; then
      echo "$(heure) ALERTE $m Mo : suppression du cluster"; kind delete cluster --name "$CL" --kubeconfig "$KUBECONFIG"; break
    fi
    sleep 5
  done
  echo "$(heure) fin, minimum $min Mo" ;;
cluster)
  existe && ko "cluster $CL déjà présent"
  heure; t0=$(date +%s)
  kind create cluster --config deploiement/kind.yaml --kubeconfig "$KUBECONFIG" --wait 180s 2>&1 | grep -v '^ *$' | tail -3
  docker update --memory=4g --memory-swap=4g "$N" > /dev/null
  echo "créé en $(($(date +%s) - t0)) s ; plafond $(docker inspect -f '{{.HostConfig.Memory}}' "$N") octets ; ports $(docker port "$N" | tr '\n' ' ')"
  [ "$(docker inspect -f '{{.Config.Image}}' "$N")" = "$NODE" ] || ko "autre image de nœud"
  kubectl version -o json | jq -r '"client \(.clientVersion.gitVersion) ; serveur \(.serverVersion.gitVersion)"'
  echo "contexte par défaut de l'hôte : $(kubectl config current-context --kubeconfig "$HOME/.kube/config" 2>&1 | tail -1)"
  heure ;;
images)
  heure
  bash construire-images.sh
  d=$(cat "$C/etape/digest")
  grep -q "outils/etape@$d" modeles/banc-v1.yaml || ko "digest construit $d, autre que celui du modèle"
  a=$(cat "$C/attesteur/digest")
  echo "OK   image des étapes $d, celle du modèle"
  existe || { echo "(cluster absent : image contrôlée, non poussée)"; exit 0; }
  docker cp -q "$(mise which zot)" "$N:/usr/local/bin/zot"
  docker exec "$N" grep -q 'config_path = .*certs.d' /etc/containerd/config.toml || ko "config_path absent de la configuration de containerd : hosts.toml serait ignoré"
  docker exec -i "$N" sh -c 'mkdir -p /var/lib/zot /etc/containerd/certs.d/'"$REG"' && cat > /etc/zot.json' <<'FIN'
{"distSpecVersion":"1.1.1","storage":{"rootDirectory":"/var/lib/zot","gc":false},"http":{"address":"0.0.0.0","port":"5055"},"log":{"level":"error"}}
FIN
  docker exec "$N" sh -c "printf 'server = \"http://127.0.0.1:5055\"\n[host.\"http://127.0.0.1:5055\"]\n  capabilities = [\"pull\", \"resolve\"]\n' > /etc/containerd/certs.d/$REG/hosts.toml"
  docker exec "$N" sh -c 'pgrep -x zot > /dev/null' || docker exec -d "$N" zot serve /etc/zot.json
  for _ in $(seq 50); do docker exec "$N" curl -sf -o /dev/null http://127.0.0.1:5055/v2/ && break; sleep 0.2; done
  docker exec "$N" curl -sf -o /dev/null http://127.0.0.1:5055/v2/ || ko "Zot du nœud injoignable"
  ip=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$N")
  oras cp --no-tty --from-oci-layout "$C/etape/layout@$d" --to-plain-http "$ip:5055/outils/etape@$d" > /dev/null
  oras cp --no-tty --from-oci-layout "$C/attesteur/layout@$a" --to-plain-http "$ip:5055/outils/attesteur@$a" > /dev/null
  for i in "$REG/outils/etape@$d" "$REG/outils/attesteur@$a" "$BAO"; do docker exec "$N" crictl pull "$i" | sed 's/^/     /'; done
  for i in "$CTRL" "$EXEC"; do docker exec "$N" crictl pull "$i" | sed 's/^/     /'; done
  kubectl apply -f - > /dev/null <<FIN
apiVersion: v1
kind: Namespace
metadata: {name: registre}
---
apiVersion: v1
kind: Service
metadata: {name: zot, namespace: registre}
spec:
  ports: [{port: 5055, targetPort: 5055}]
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata: {name: zot, namespace: registre, labels: {kubernetes.io/service-name: zot}}
addressType: IPv4
ports: [{port: 5055, protocol: TCP}]
endpoints: [{addresses: ["$ip"]}]
FIN
  echo "OK   registre du nœud, $ip:5055, servi sous $REG"; heure ;;
argo)
  heure
  [ "$(sha256sum < "$2" | cut -c1-64)" = "$MANIFESTE_SHA" ] || ko "empreinte de $2"
  yq 'select(.kind == "CustomResourceDefinition")' "$2" | kubectl apply --server-side -f - | sed 's/^/     /'
  kubectl apply -f deploiement/argo.yaml | sed 's/^/     /'
  kubectl -n argo rollout status deploy/workflow-controller --timeout=120s
  sleep 5
  kubectl -n argo logs deploy/workflow-controller > "$C/controleur.log"
  echo "contrôleur : $(wc -l < "$C/controleur.log") lignes, erreurs ou interdictions : $(grep -ciE 'level=error|forbidden|cannot (list|get|watch)' "$C/controleur.log" || true)"
  grep -iE 'level=error|forbidden|cannot (list|get|watch)' "$C/controleur.log" | cut -c1-220 | sort -u | head -10 || true
  heure ;;
modele)
  heure; kubectl create -f "modeles/${2:-banc-v1}.yaml"; heure ;;
modeles) # les trois modèles du deuxième jalon, dérivés de banc-v1 : l'étape construire y est hostile (sonde) ou longue (attendre)
  heure
  kubectl create -f modeles/banc-v1.yaml
  sed 's/^  name: banc-v1$/  name: banc-sonde-v1/; s/args: \[construire\]/args: [sonde]/' modeles/banc-v1.yaml | kubectl create -f -
  sed 's/^  name: banc-v1$/  name: banc-long-v1/; s/args: \[construire\]/args: [attendre]/' modeles/banc-v1.yaml | kubectl create -f -
  heure ;;
openbao)
  heure; umask 077
  openssl rand -hex 24 | tr -d '\n' > "$C/bao-racine"
  kubectl create namespace openbao > /dev/null 2>&1 || true
  kubectl -n openbao create secret generic racine --from-file=jeton="$C/bao-racine" > /dev/null
  kubectl apply -f deploiement/openbao.yaml | sed 's/^/     /'
  kubectl -n openbao rollout status deploy/openbao --timeout=120s
  docker exec "$N" cat /etc/kubernetes/pki/sa.pub > "$C/sa.pub"
  { cat "$C/bao-racine"; echo; cat <<FIN
set -eu
bao secrets enable transit > /dev/null
bao write -f transit/keys/argo-provenance type=ecdsa-p256 exportable=false allow_plaintext_backup=false > /dev/null
bao write -f transit/keys/autre type=ecdsa-p256 > /dev/null
printf 'path "transit/sign/argo-provenance" {\n  capabilities = ["update"]\n}\n' | bao policy write argo-attesteur - > /dev/null
bao auth enable jwt > /dev/null
bao write auth/jwt/config bound_issuer=https://kubernetes.default.svc.cluster.local jwt_validation_pubkeys="$(cat "$C/sa.pub")" > /dev/null
bao write auth/jwt/role/argo-attesteur role_type=jwt user_claim=sub bound_audiences=openbao bound_subject=system:serviceaccount:attesteur:attesteur token_policies=argo-attesteur token_no_default_policy=true token_type=batch token_ttl=5m token_max_ttl=5m > /dev/null
bao read -format=json auth/jwt/role/argo-attesteur
bao read -format=json transit/keys/argo-provenance
FIN
  } | kubectl -n openbao exec -i deploy/openbao -- sh -c 'read -r BAO_TOKEN; export BAO_TOKEN; sh' > "$C/bao.json"
  jq -rs '.[0].data | {bound_audiences, bound_subject, token_policies, token_no_default_policy, token_type, token_ttl} | tojson' "$C/bao.json"
  jq -rs '.[1].data | {name, type, exportable, allow_plaintext_backup, latest_version} | tojson' "$C/bao.json"
  jq -rs '.[1].data.keys["1"].public_key' "$C/bao.json" | sed '/^$/d' > "$C/cle.pub"
  openssl pkey -pubin -in "$C/cle.pub" -noout -text | head -1; heure ;;
attesteur)
  heure
  for m in $MODELES; do
    kubectl -n builds get workflowtemplate "$m" -o json > "$C/m-$m.json"
    printf '%s %s\n' "$m" "$("$C/attesteur/attesteur" digest -modele "$C/m-$m.json")"
  done > "$C/modeles.txt"
  cat "$C/modeles.txt"
  jq -nR --arg x "$EXEC" '{constructeur: "https://supply-chain.example/builders/argo-attesteur@v1", typeConstruction: "https://supply-chain.example/buildtypes/argo-workflow/v1",
    cluster: "argo-l3", espace: "builds", versionArgo: "v4.1.6", compteBuild: "build", imageExecuteur: $x,
    modeles: ([inputs | split(" ") | {key: .[0], value: {specSha256: .[1], depotImage: "zot.registre.svc:5055/builds/banc", publication: "publier", source: {depot: "depot", commit: "commit"},
      parametres: {depot: "https://forgejo\\.poc\\.test/workspace/[a-z0-9-]+\\.git", commit: "[0-9a-f]{40}"}, etapes: {preparer: {}, construire: {}, publier: {}}}}] | from_entries)}' < "$C/modeles.txt" > "$C/config.json"
  for m in $MODELES; do "$C/attesteur/attesteur" relire -config "$C/config.json" -modele "$C/m-$m.json"; done
  kubectl create namespace attesteur > /dev/null 2>&1 || true
  kubectl -n attesteur create configmap attesteur --from-file=config.json="$C/config.json" --from-file=cle.pub="$C/cle.pub" > /dev/null
  sed "s|@IMAGE@|$REG/outils/attesteur@$(cat "$C/attesteur/digest")|; s|@BAO@|http://openbao.openbao.svc:8200|" deploiement/attesteur.yaml | kubectl apply -f - | sed 's/^/     /'
  kubectl -n attesteur rollout status deploy/attesteur --timeout=90s; sleep 5
  echo "journal de l'attesteur : $(kubectl -n attesteur logs deploy/attesteur | wc -l) ligne(s)"; kubectl -n attesteur logs deploy/attesteur | tail -3; heure ;;
reseau)
  heure
  ip=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$N")
  sed "s|@IP@|$ip|" deploiement/reseau.yaml | kubectl apply -f - | sed 's/^/     /'; sleep 5; heure ;;
secret-repli) # repli de PR9 : Secret permanent qu'attend Argo, sans podSpecPatch (modeles/banc-v1s.yaml)
  heure
  kubectl create -f - <<'FIN'
apiVersion: v1
kind: Secret
metadata:
  name: build.service-account-token
  namespace: builds
  annotations: {kubernetes.io/service-account.name: build}
type: kubernetes.io/service-account-token
FIN
  heure ;;
regles)
  heure
  sed "s|@EXECUTEUR@|$EXEC|; s|@DEPLOYEUR@|kubernetes-admin|" admission/regles.yaml | kubectl apply -f - | sed 's/^/     /'
  sleep 10
  kubectl get validatingadmissionpolicies -o json | jq -r '.items[] | "\(.metadata.name) : \(.status.typeChecking.expressionWarnings // [] | length) avertissement(s) de type \([.status.typeChecking.expressionWarnings[]?.warning] | join(" | ") | .[0:300])"'
  heure ;;
workflow)
  p=$2 md=${3:-banc-v1}; heure
  kubectl create --as="$DECL" -f - <<FIN
apiVersion: argoproj.io/v1alpha1
kind: Workflow
metadata: {name: banc-$p, namespace: builds}
spec:
  workflowTemplateRef: {name: $md}
  arguments:
    parameters:
    - {name: depot, value: "https://forgejo.poc.test/workspace/sample-app.git"}
    - {name: commit, value: "6391fd43aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}
FIN
  for _ in $(seq 90); do
    f=$(kubectl -n builds get wf "banc-$p" -o jsonpath='{.status.phase}')
    case $f in Succeeded|Failed|Error) break ;; esac; sleep 2
  done
  echo "phase : ${f:-aucune} ; $(kubectl -n builds get wf "banc-$p" -o jsonpath='{.status.message}')"
  kubectl -n builds get pods -l "workflows.argoproj.io/workflow=banc-$p" -o wide --no-headers | awk '{print "    ", $1, $3, $4}'
  heure; [ "$f" = Succeeded ] ;;
capture)
  p=$2 md=${3:-banc-v1}; o=resultats/captures-$p; mkdir -p "$o"; heure
  kubectl -n builds get wf "banc-$p" -o json > "$o/workflow.json"
  kubectl -n builds get workflowtemplate "$md" -o json > "$o/modele.json"
  kubectl -n builds get pods -o json > "$o/pods.json"
  kubectl -n builds get workflowtaskresults -o json > "$o/resultats.json"
  kubectl -n builds get secrets,pvc -o json | jq '[.items[] | {kind, nom: .metadata.name, type}]' > "$o/secrets-pvc.json"
  kubectl -n builds get events --sort-by=.lastTimestamp -o json | jq '[.items[] | {reason, message, objet: .involvedObject.name}]' > "$o/evenements.json"
  echo "pods $(jq '.items | length' "$o/pods.json") ; résultats $(jq '.items | length' "$o/resultats.json") ; secrets $(jq '[.[] | select(.kind == "Secret")] | length' "$o/secrets-pvc.json")"
  kubectl -n argo logs deploy/workflow-controller > "$o/controleur.log"
  echo "contrôleur : $(wc -l < "$o/controleur.log") lignes ; erreurs ou interdictions, par motif :"
  grep -iE 'level=error|forbidden|denied|cannot (list|get|watch)' "$o/controleur.log" | sed -E 's/^time=[^ ]* //; s/[0-9a-f]{8}-[0-9a-f-]{27}/UID/g' | cut -c1-260 | sort | uniq -c | sort -rn | head -12 || true
  wc -c "$o"/*.json | tail -1; heure ;;
etat)
  heure
  echo "nœud : $(docker stats --no-stream --format '{{.MemUsage}}' "$N") ; pic $(docker exec "$N" cat /sys/fs/cgroup/memory.peak 2>/dev/null | awk '{printf "%d Mo", $1 / 1048576}') ; hôte $(dispo) Mo"
  docker exec "$N" sh -c 'cat /sys/fs/cgroup/memory.events' | tr '\n' ' '; echo
  for c in $(docker top "$N" -eo pid,comm | awk 'NR > 1 {print $1 ":" $2}'); do
    echo "$(cat "/proc/${c%%:*}/oom_score" 2>/dev/null) $(cat "/proc/${c%%:*}/oom_score_adj" 2>/dev/null) ${c#*:}"
  done | sort -rn | awk '{print "     score", $1, "adj", $2, $3}' | head -12
  for p in $(pgrep -f 'qemu-system'); do
    g=$(tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -o 'guest=sc-[a-z]*' | head -1) && echo "     $g score $(cat "/proc/$p/oom_score") adj $(cat "/proc/$p/oom_score_adj")"
  done; true ;;
demonter)
  heure; touch "$C/arret"
  kind delete cluster --name "$CL" --kubeconfig "$KUBECONFIG" 2>&1 | tail -1
  echo "clusters kind : $(kind get clusters 2>/dev/null | wc -l) ; conteneurs $CL : $(docker ps -aq --filter "name=$CL" | wc -l) ; contextes : $(kubectl config get-contexts -o name 2>/dev/null | wc -l)"
  echo "mémoire disponible : $(dispo) Mo"; heure ;;
*) sed -n '2,13p' "$0"; exit 2 ;;
esac
