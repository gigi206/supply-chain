#!/usr/bin/env bash
# Jalon 2 de l'ADR 0008 : essai Kata sans Argo dans l'espace essai-kata-argo du cluster en service (prédictions du README, 04/12/2026).
#   prealables  lecture seule : identité, sc-build, RuntimeClass kata face au dépôt, règles Kyverno, espace absent, image, pods en cours
#   cli         hors ligne : les onze pods (jalon2-pods.py) jugés par les règles Kyverno du service à e91e91eb, comme en B1
#   poser       espace, compte essai, CiliumNetworkPolicy qui refuse tout (Valid attendu), puis un seul essai à blanc serveur (j2-01).
#               Correctif du 04/12/2026 après poser-1 : « ingress: [] » et « egress: [] » seuls sont refusés par Cilium (« rule must
#               have at least one of Ingress, IngressDeny, Egress, EgressDeny ») ; une règle vide dans chaque sens (« - {} ») n'autorise rien
#   temoin      série témoin (additif du 04/12/2026, série 2) : j2t-01 à j2t-10, sondes instrumentées, init et wait à 32Mi ; relevé
#   essai       dix pods neufs j2-01 à j2-10, l'un après l'autre : phase, codes de sortie, message de fin de main, contrôles de
#               wait et de main ; depuis la série 2, init et wait aux limites de l'exécuteur de B1, arrêt au premier StartError
#   t1c         onzième pod : main privilégié cherche le jeton par le partage virtio-fs de l'invité ; mesuré
#   diag        pod j2-diag (additif du 04/12/2026, après la relecture des résultats) : limites distinctes (96, 160, 320Mi), MemTotal
#               relevé par chaque sonde, T1c avec témoin positif (fichiers de l'emptyDir cherchés dans le partage virtio-fs) ; relevé
#   retrait     espace supprimé, absence vérifiée
# Usage : KUBECONFIG=<fichier> jalon2-kata.sh <étape>… ; journal resultats/jalon2-<étape>-<n>.log, jamais réécrit ; adresses masquées.
# Rien n'est écrit dans Zot. Le jeton n'est jamais imprimé : les sondes ne rendent que des booléens, des tailles et des noms.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
NS=essai-kata-argo
BASE=e91e91eb
DIGEST=sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f
MESSAGE="main outil=ok empreinte=egal jeton=absent"
T=$HOME/.cache/supply-chain-argo-l3/j2/travail
mkdir -p "$T"
ko=0
RUN=-

cluster() { : "${KUBECONFIG:?KUBECONFIG à poser explicitement}"; echo "KUBECONFIG=$KUBECONFIG ; contexte $(kubectl config current-context)"; }
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=1; fi; }
pods() { rm -rf -- "${T:?}/pods"; python3 -I "$here/jalon2-pods.py" "$T/pods"; }

etape_prealables() {
  cluster
  echo "identité : $(kubectl auth whoami -o jsonpath='{.status.userInfo.username}')"
  attendu "sc-build prêt" "$(kubectl get node sc-build -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}')" True
  echo "sc-build : $(kubectl get node sc-build -o jsonpath='{.status.nodeInfo.containerRuntimeVersion} ; noyau {.status.nodeInfo.kernelVersion} ; {.status.nodeInfo.osImage}')"
  git -C "$here" show "$BASE:poc/bricks/08-trust-plane/kata/runtimeclass.yaml" | yq -o json -I0 '{"handler": .handler, "overhead": .overhead, "scheduling": .scheduling}' > "$T/rc-depot.json"
  attendu "RuntimeClass kata égale au dépôt ($BASE)" "$(kubectl get runtimeclass kata -o json | jq -S -c "{handler, overhead, scheduling}")" "$(jq -S -c . "$T/rc-depot.json")"
  echo "règles Kyverno : $(kubectl get validatingpolicies.policies.kyverno.io -o json | jq -r '[.items[] | "\(.metadata.name)=\(.spec.validationActions | join(","))"] | join(" ")')"
  attendu "espace $NS" "$(kubectl get namespace "$NS" --ignore-not-found -o name)" ""
  attendu "espaces d'Argo" "$(for n in argo attesteur declencheurs-argo builds-argo; do kubectl get namespace "$n" --ignore-not-found -o name; done | paste -sd, -)" ""
  echo "image busybox parmi celles de sc-build (status.images, 50 au plus) : $(kubectl get node sc-build -o json | jq --arg d "$DIGEST" '[.status.images[].names[] | select(endswith($d))] | length')"
  echo "pods en cours sur sc-build hors DaemonSet : $(kubectl get pods -A --field-selector spec.nodeName=sc-build,status.phase=Running -o json \
    | jq -r '[.items[] | select(([.metadata.ownerReferences[]?.kind] | index("DaemonSet")) == null) | "\(.metadata.namespace)/\(.metadata.name)"] | if length == 0 then "aucun" else join(" ") end')"
  [ "$ko" = 0 ] || { echo "KO   prealables" >&2; exit 1; }
  echo "RÉSULTAT : conforme"
}

etape_cli() {
  local KY f v n=0
  KY=$(mise which kyverno)
  "$KY" version | head -1
  git -C "$here" diff --quiet "$BASE" claude/focused-fermi-ul5y20 -- ../../bricks/08-trust-plane/politique/admission.yaml ../../bricks/08c-durcissement/politiques/kyverno/durcissement.yaml \
    && echo "OK   règles inchangées de $BASE à la tête de la branche de service" || { echo "KO   règles modifiées depuis $BASE"; ko=1; }
  { git -C "$here" show "$BASE:poc/bricks/08-trust-plane/politique/admission.yaml"; echo "---"
    git -C "$here" show "$BASE:poc/bricks/08c-durcissement/politiques/kyverno/durcissement.yaml" | sed 's/^  validationActions: \[Audit\]$/  validationActions: [Deny]/'; } > "$T/service.yaml"
  echo "règles jugées : $(yq -N '.metadata.name' "$T/service.yaml" | sort | paste -sd' ' -)"
  pods
  for f in "$T"/pods/*.json; do
    n=$((n + 1))
    yq -P -o yaml "$f" > "$T/pod.yaml"
    "$KY" apply "$T/service.yaml" --resource "$T/pod.yaml" --policy-report --output-format json > "$T/cli.json" 2> "$T/cli.err" || true
    v=$(jq -c '[.results[]? // .[]?.results[]? | "\(.policy):\(.result)"] | sort | unique' "$T/cli.json" 2>/dev/null || echo erreur)
    echo "$(basename "$f" .json) $v"
    if [ "$v" = erreur ] || grep -q -E ':(fail|error)"' <<< "$v"; then echo "KO   $(basename "$f")"; ko=1; fi
  done
  attendu "pods jugés" "$n" 22
  [ "$ko" = 0 ] || { echo "KO   cli" >&2; exit 1; }
  echo "RÉSULTAT : conforme"
}

etape_poser() {
  cluster
  [ -z "$(kubectl get namespace "$NS" --ignore-not-found -o name)" ] || { echo "KO   $NS existe déjà" >&2; exit 1; }
  pods
  kubectl create namespace "$NS"
  kubectl create serviceaccount essai -n "$NS"
  kubectl apply -f - <<EOF
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: essai
  namespace: $NS
spec:
  description: "Jalon 2 de l'ADR 0008 : aucune entrée, aucune sortie"
  endpointSelector: {}
  enableDefaultDeny:
    ingress: true
    egress: true
  ingress:
  - {}
  egress:
  - {}
EOF
  local v=""
  for _ in $(seq 30); do v=$(kubectl get cnp -n "$NS" essai -o jsonpath='{.status.conditions[?(@.type=="Valid")].status}' 2>/dev/null); [ "$v" = True ] && break; sleep 2; done
  attendu "politique essai valide pour Cilium" "$v" True
  [ "$ko" = 0 ] || { echo "KO   poser : politique ; essai à blanc non joué" >&2; exit 1; }
  attendu "essai à blanc serveur de j2-01" "$(kubectl create --dry-run=server -f "$T/pods/j2-01.json" -o name 2>&1 | tr '\n' ' ' | sed 's/ $//')" "pod/j2-01"
  [ "$ko" = 0 ] || { echo "KO   poser" >&2; exit 1; }
  echo "RÉSULTAT : conforme"
}

passage() { # nom : crée le pod, attend sa fin, imprime son bilan, le supprime ; code 0 si tout tient, 2 sur un StartError
  local p=$1 ph="" r=$T/res/$RUN/$1 bon=1 se=0 c   # c local : la boucle des journaux écrasait le c de l'appelant (essai-2)
  mkdir -p "$r"
  kubectl create -f "$T/pods/$p.json" > /dev/null
  for _ in $(seq 150); do ph=$(kubectl get pod -n "$NS" "$p" -o jsonpath='{.status.phase}'); case $ph in Succeeded|Failed) break ;; esac; sleep 2; done
  kubectl get pod -n "$NS" "$p" -o json > "$r/pod.json"
  for c in init wait main; do kubectl logs -n "$NS" "$p" -c "$c" > "$r/$c.log" 2>&1 || true; done
  echo "### $p : phase $ph ; codes $(jq -r '[(.status.initContainerStatuses + .status.containerStatuses)[] | "\(.name)=\(.state.terminated.exitCode // "-")"] | join(" ")' "$r/pod.json")"
  jq -r '(.status.initContainerStatuses + .status.containerStatuses)[] | select(((.state.terminated.exitCode // 0) != 0) or (.state.waiting != null))
    | "  échec \(.name) : \(.state.terminated.reason // .state.waiting.reason) ; \((.state.terminated.message // .state.waiting.message // "")
      | gsub("(\\\\n)+ *[0-9]+: <unknown>"; "") | gsub("\\s+"; " ") | .[0:240])"' "$r/pod.json"
  grep -q '"reason": "StartError"' "$r/pod.json" && se=1
  sed 's/^/  init : /' "$r/init.log"; sed 's/^/  wait : /' "$r/wait.log"; sed 's/^/  main : /' "$r/main.log"
  local m; m=$(jq -r '.status.containerStatuses[] | select(.name == "main") | .state.terminated.message // "(aucun)"' "$r/pod.json")
  echo "  message de fin de main : $m"
  [ "$ph" = Succeeded ] || bon=0
  [ "$m" = "$MESSAGE" ] || bon=0
  [ "$(grep -c -E '^(DEBUT|APRES) jeton=present empreinte=egal ca=present namespace=egal outil=egal ' "$r/wait.log")" = 2 ] || bon=0
  kubectl delete pod -n "$NS" "$p" --wait=true > /dev/null
  [ "$bon" = 1 ] && echo "OK   $p" || echo "KO   $p"
  [ "$se" = 0 ] || return 2
  [ "$bon" = 1 ]
}

bilan_serie() { # préfixe : instrumentation agrégée de la série
  echo "## noyaux de l'invité relevés par main : $(cat "$T/res/$RUN"/$1-*/main.log 2>/dev/null | sed -n 's/.* noyau=\([^ ]*\).*/\1/p' | sort | uniq -c | paste -sd' ' -)"
  echo "## lignes OOM de l'invité vues par main, par pod : $(for d in "$T/res/$RUN"/$1-*; do echo "${d##*/}=$(sed -n 's/.* oom-invite=\([^ ]*\).*/\1/p' "$d/main.log")"; done | paste -sd' ' -)"
  echo "## pics de mémoire (memory.peak) d'init et de wait : $(cat "$T/res/$RUN"/$1-*/init.log "$T/res/$RUN"/$1-*/wait.log 2>/dev/null | sed -n 's/^\(init\|wait\) cgroup max=\([^ ]*\) pic=\([^ ]*\) oom_kill=\([^ ]*\).*/\1:\3:\4/p' | sort | uniq -c | paste -sd' ' -)"
  echo "## événements de l'espace, par motif : $(kubectl get events -n "$NS" -o json | jq -r '[.items[].reason] | group_by(.) | map("\(.[0])=\(length)") | join(" ")')"
}

etape_temoin() {
  cluster
  local i n=0 c
  pods
  for i in 01 02 03 04 05 06 07 08 09 10; do c=0; passage "j2t-$i" || c=$?; [ "$c" = 0 ] && n=$((n + 1)); done
  bilan_serie j2t
  echo "## témoin : $n pods sur 10 réussis à 32Mi (relevé, hors seuil)"
  echo "RÉSULTAT : relevé"
}

etape_essai() {
  cluster
  local i n=0 c
  pods
  for i in 01 02 03 04 05 06 07 08 09 10; do
    c=0; passage "j2-$i" || c=$?
    [ "$c" = 0 ] && n=$((n + 1))
    [ "$c" = 2 ] && { echo "ARRÊT : StartError sur j2-$i, série arrêtée (règle de la série 2), question au propriétaire"; break; }
  done
  bilan_serie j2
  attendu "seuil : pods réussis, jeton et emptyDir tenus aux deux instants, message de fin rendu" "$n" 10
  [ "$ko" = 0 ] || { echo "KO   essai" >&2; exit 1; }
  echo "RÉSULTAT : conforme"
}

etape_t1c() {
  cluster
  pods
  passage j2-t1c || true
  echo "## T1c (mesuré, sans effet sur le verdict si T1b tient) : $(grep '^t1c montage' "$T/res/$RUN/j2-t1c/main.log" || echo 'aucune ligne')"
  echo "RÉSULTAT : relevé"
}

etape_diag() {
  cluster
  pods
  passage j2-diag || true
  echo "## diagnostic : $(grep -h -E '^t1c2 ' "$T/res/$RUN/j2-diag/main.log" || echo 'aucune ligne t1c2')"
  echo "## mémoire de l'invité vue par chaque sonde : $(grep -h -o -E '^(init|wait|main) cgroup .*memtotal=[0-9]+kB' "$T/res/$RUN/j2-diag/"*.log | sed -E 's/ cgroup .*memtotal=/=/' | paste -sd' ' -)"
  echo "RÉSULTAT : relevé"
}

etape_retrait() {
  cluster
  kubectl delete namespace "$NS" --ignore-not-found --wait=true --timeout=180s
  attendu "espace $NS" "$(kubectl get namespace "$NS" --ignore-not-found -o name)" ""
  [ "$ko" = 0 ] || { echo "KO   retrait" >&2; exit 1; }
  echo "RÉSULTAT : conforme"
}

for e in "$@"; do
  declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e" >&2; exit 2; }
  n=1; while [ -e "$here/resultats/jalon2-$e-$n.log" ]; do n=$((n + 1)); done
  RUN=$e-$n
  { echo "# jalon2-kata.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; "etape_$e"; } 2>&1 \
    | sed -u -E 's/[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}/<IP>/g' | tee "$here/resultats/jalon2-$e-$n.log"
done
