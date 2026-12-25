#!/usr/bin/env bash
# La fermeture de closure chez ses consommateurs, dans le cluster (cadrage-consommateurs.md, CC-1 à CC-4). Méthode de la 06 (s5.sh, N7) :
# TaskRuns isolés des tâches DÉJÀ EN SERVICE ; seule la fermeture applicative change. Ni signature, ni bundle, ni liste revue, ni écriture dans Zot.
#   hote       hôte seul : objets rendus, comparés aux pipelines signées en service, jugés par les règles Kyverno du dépôt
#   --- CLUSTER ALLUMÉ, OpenBao laissé scellé ---
#   releve     lecture seule : cluster, runs en cours, Zot, liste revue, politiques réseau
#   admission  kubectl create --dry-run=server : rien n'est créé
#   essai      ACCORD : deux volumes de 2 Gio, quatre TaskRuns l'un après l'autre (deb puis rpm) ; en cas d'écart, le même jeu avec la fermeture de Hermeto (témoin) ; journaux gardés sur l'hôte
#   loki       lecture seule : aucun manifeste écrit dans Zot depuis DEPUIS (epoch)
#   traces     lecture seule : traces de l'essai Tekton du 25/12, non relues avant l'extinction (constat)
#   retirer    ACCORD : les objets de l'essai, et eux seuls (étiquette poc.test/jalon=closure-conso)
# Usage (racine du worktree) : [ACCORD='…'] mise exec -- bash consommateurs_cluster.sh <étape>…   Arrêt à la première étape en écart, sauf entre deb et rpm.
set -uo pipefail
export LC_ALL=C; ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1
O=$HOME/.cache/supply-chain-poc/08; PKI=$O/pki; CA=$PKI/ca-poc.crt; REG=sc-stockage.poc.test:5000; ZOT=192.168.161.13:5000
J=closure-conso; SORTIE=${SORTIE_ESSAI:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/consommateurs-reel}; PRINCIPALE=claude/focused-fermi-ul5y20
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
CLOSURE=$REG/builds/fermetures/essai@sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
HERMETO=$REG/builds/fermetures/sample-app-sources@sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
PIPE_DEB=poc/bricks/07d-deb-go126/deb/sample-app-deb-4.signee.yaml; PIPE_RPM=poc/bricks/05-rpm-mock/construction/sample-app-rpm.m1b.signee.yaml
A_DEB=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # deb en service (1.0.0-4)
A_RPM=sha256:07b7bd6feb489bff10aa92b7fd632a50a7958e84092ae1802f12b7c259e1d119   # rpm publié par les mêmes tâches (M1b)
RENDU=ef4ccf503f0cc4ab34eee19993e3ff7e4f0d712de6b24a4b22cd9f2dca48d2df   # sha256 des douze objets rendus, témoins compris, objet de l'accord
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH=(ssh -i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : cette étape écrit"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
digest() { anonyme crane digest "$ZOT/${1#"$REG/"}" 2> /dev/null || echo absent; }
liste() { k get cm -n porte porte -o json | jq -j '.data["taches.yml"]'; }

rendre() { # objets dans $W/o : pvc et TaskRuns, tirés des pipelines signées en service ; seule fermeture-sources est remplacée
  mkdir -p "$W/o"; local g; for g in deb rpm; do git show "$PRINCIPALE:$([ $g = deb ] && echo "$PIPE_DEB" || echo "$PIPE_RPM")" > "$W/pipe-$g.yaml" || arret "pipeline $g illisible"; done
  /usr/bin/python3 -I - "$W" "$J" "$COMMIT" "$DEPOT_GIT" "$CLOSURE" "$HERMETO" "$REG" <<'P' || arret "rendu"
import copy, json, sys, yaml
w, j, commit, git, closure, hermeto, reg = sys.argv[1:]
z = {"nodeSelector": {"zone": "build"}, "tolerations": [{"key": "zone", "operator": "Equal", "value": "build", "effect": "NoSchedule"}],
     "securityContext": {"runAsNonRoot": True, "runAsUser": 65532, "seccompProfile": {"type": "RuntimeDefault"}}}
def ecrit(n, o): json.dump(o, open(f"{w}/o/{n}.json", "w"), indent=1, sort_keys=True)
for g, suf in (("deb", ""), ("rpm", ""), ("deb", "-temoin"), ("rpm", "-temoin")):   # témoin : fermeture de Hermeto, joué seulement en cas d'écart
    p = yaml.safe_load(open(f"{w}/pipe-{g}.yaml", encoding="utf-8")); v = f"{j}-{g}{suf}"
    ecrit(f"0-pvc-{g}{suf}", {"apiVersion": "v1", "kind": "PersistentVolumeClaim", "metadata": {"name": v, "namespace": "builds", "labels": {"poc.test/jalon": j}},
                         "spec": {"accessModes": ["ReadWriteOnce"], "resources": {"requests": {"storage": "2Gi"}}}})
    for i, nom in enumerate(("preparer", "construire"), 1):
        t, = [t for t in p["spec"]["tasks"] if t["name"] == nom]
        q = [{"name": x["name"], "value": x["value"].replace("$(params.commit)", commit).replace("$(params.depot)", git)} for x in t.get("params", [])]
        if nom == "preparer":
            s, = [x for x in q if x["name"] == "fermeture-sources"]; assert s["value"] == hermeto, s; s["value"] = hermeto if suf else closure
        assert "$(" not in json.dumps(q), q
        ws = [{"name": x["name"], "persistentVolumeClaim": {"claimName": v}, **({"subPath": x["subPath"]} if "subPath" in x else {})} for x in t["workspaces"]]
        ecrit(f"{i}-{nom}-{g}{suf}", {"apiVersion": "tekton.dev/v1", "kind": "TaskRun", "metadata": {"name": f"{v}-{nom}", "namespace": "builds", "labels": {"poc.test/jalon": j}},
              "spec": {"taskRef": copy.deepcopy(t["taskRef"]), "params": q, "serviceAccountName": "build", "workspaces": ws,
                       "podTemplate": {**z, **({"runtimeClassName": "kata"} if nom == "construire" else {})}}})
P
  local h; h=$(cat "$W"/o/*.json | sha256sum | cut -c1-64); if [ -n "$RENDU" ]; then attendu "objets rendus, objet de l'accord" "$h" "$RENDU"; else echo "     objets rendus, à épingler : $h"; fi
}
au_repos() { # OpenBao scellé, Chains arrêtée, aucun run en cours : rien ne sera signé et personne d'autre ne travaille
  attendu "OpenBao, Chains, runs en cours" "$(k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end') $(k get deploy -n tekton-chains tekton-chains-controller -o json | jq -r '.status.readyReplicas // 0') $(k get pipelineruns,taskruns -A -o json | jq '[.items[] | select((.status.completionTime // "") == "")] | length')" "scellé 0 0"; }
couche() { local l; l=$(anonyme crane manifest "$ZOT/$1" | jq -r '.layers[0].digest'); anonyme crane blob "$ZOT/${1%@*}@$l" | tar -xzO --wildcards "*$2"; }   # dépôt@digest objet
cmp_yaml() { /usr/bin/python3 -I -c 'import sys, yaml; print("égal" if yaml.safe_load(sys.stdin) == yaml.safe_load(open(sys.argv[1])) else "différent")' "$1"; }
place() { local x; x=$("${SSH[@]}" poc@192.168.161.12 'df -BM --output=avail / | tail -n 1' < /dev/null | tr -dc 0-9); echo "${x:-0}"; }   # Mio libres sur sc-build
bundles() { jq -r 'select(.kind == "TaskRun") | .spec.taskRef.params[] | select(.name == "bundle") | .value' "$W"/o/*.json | sort -u; }

etape_hote() {
  local b f c n; rendre; attendu "objets" "$(jq -r .kind "$W"/o/*.json | sort | uniq -c | xargs)" "4 PersistentVolumeClaim 8 TaskRun"
  git show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte/taches.yml" > "$W/taches.yml"
  for b in $(bundles); do attendu "${b##*tasks/}, dans la liste revue en service" "$(grep -c "ref: ${b#*@}$" "$W/taches.yml")" 1; done
  for f in deb rpm; do attendu "$f, essai et témoin : seules différences" "$(for n in 0-pvc 1-preparer 2-construire; do diff <(jq -S . "$W/o/$n-$f.json") <(sed "s/$J-$f-temoin/$J-$f/" "$W/o/$n-$f-temoin.json" | jq -S .) | grep '^[<>]' | sed 's/^\(.\).*"value": "\(.*\)"$/\1 \2/'; done | paste -sd' ')" "< $CLOSURE > $HERMETO"; done
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  jq '.spec.taskRef.params |= map(if .name == "bundle" then .value |= sub("@sha256.*"; ":s4d") else . end)' "$W/o/1-preparer-deb.json" > "$W/par-tag.json"
  for f in "$W"/o/[12]-*.json "$W/par-tag.json"; do n=$(basename "$f" .json); c=0
    KUBECONFIG=/dev/null kyverno apply "$B/08-trust-plane/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml" --resource "$f" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/$n.txt" 2>&1 || c=$?
    attendu "règles Kyverno du dépôt, $n" "$([ "$c" = 0 ] && echo admis || echo refusé)" "$([ "$n" = par-tag ] && echo refusé || echo admis)"; done
  attendu "témoin par tag : règle qui refuse" "$(grep -c 'tekton-references' "$W/par-tag.txt" | sed 's/^[1-9][0-9]*$/citée/')" citée
}

etape_releve() {
  local x f; rendre; echo "mémoire disponible sur l'hôte : $(free -m | awk 'NR == 2 {print $7}') Mo"
  attendu "nœuds prêts" "$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "Cilium prêt" "$(k get ds -n kube-system cilium -o json | jq -r '"\(.status.numberReady)/\(.status.desiredNumberScheduled)"')" 3/3
  au_repos
  attendu "objets de l'essai" "$(k get taskrun,pod,pvc -n builds -l "poc.test/jalon=$J" -o name | wc -l)" 0
  for x in $(bundles) "$CLOSURE" $(jq -r 'select(.kind == "TaskRun") | .spec.params[]? | .value | select(startswith("sc-stockage.poc.test:5000/"))' "$W"/o/*.json | sort -u); do attendu "Zot, ${x#"$REG/"}" "$(digest "$x")" "${x#*@}"; done
  attendu "liste revue en service = celle de la branche principale" "$(liste | sha256sum)" "$(git show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte/taches.yml" | sha256sum)"
  for f in construire-deb construire-rpm; do attendu "sortie réseau fermée pour $f" "$(k get networkpolicy -n builds -o json | jq --arg t "$f" '[.items[] | select(.spec.podSelector.matchLabels["tekton.dev/task"] == $t and (.spec.policyTypes | index("Egress")) and ((.spec.egress // []) | length == 0))] | length')" 1; done
  k get triggertemplates -n declencheurs -o json | jq -r '.items[] | "\(.metadata.name) \([.. | objects | select(.name? == "bundle") | .value] | join(" "))"' | sed 's/^/     déclencheur : /'
  for f in deb rpm; do x=$(k get triggertemplates -n declencheurs -o json | jq -r --arg p "tekton/pipelines/sample-app-$f@" '[.. | objects | select(.name? == "bundle") | .value | select(contains($p))] | unique | join(" ")')
    if [ -n "$x" ]; then attendu "pipeline $f du déclencheur = fichier dont l'essai est tiré" "$(couche "${x#"$REG/"}" "sample-app-$f" | cmp_yaml "$W/pipe-$f.yaml")" égal; else echo "     pas de déclencheur pour $f : pipeline lue dans la branche principale seulement"; fi; done
  x=$(place)   # seuil ramené de 10 à 6 Gio après le premier relevé (6477 Mio) : images déjà sur le nœud, 1,5 Go écrits au plus ; purge d'images à 4,5 Go libres, éviction à 1,6 Go
  attendu "place sur sc-build, 6 Gio au moins ($x Mio)" "$([ "$x" -ge 6144 ] && echo oui || echo non)" oui
  attendu "classe kata" "$(k get runtimeclass kata -o name)" runtimeclass.node.k8s.io/kata
}

etape_admission() { local f; rendre
  for f in "$W"/o/*.json; do attendu "admis à blanc, $(basename "$f" .json)" "$(k create --dry-run=server -f "$f" -o name 2> "$W/dry.err" | wc -l)" 1; [ ! -s "$W/dry.err" ] || head -c 300 "$W/dry.err"; done
  attendu "objets après coup" "$(k get taskrun,pod,pvc -n builds -l "poc.test/jalon=$J" -o name | wc -l)" 0; }

lancer() { # fichier : créé, attendu 40 minutes au plus, journal et objet gardés ; 0 si réussi
  local n st p; n=$(jq -r .metadata.name "$1"); k create -f "$1" > /dev/null || { attendu "$n créé" non oui; return 1; }; echo "== $n, créé à $(date -u +%FT%TZ)"
  for _ in $(seq 800); do st=$(k get taskrun -n builds "$n" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}'); case $st in True|False) break ;; esac; sleep 3; done
  k get taskrun -n builds "$n" -o json > "$SORTIE/$n.json"; p=$(jq -r '.status.podName // empty' "$SORTIE/$n.json")
  [ -z "$p" ] || { kubectl logs -n builds "$p" --all-containers < /dev/null > "$SORTIE/$n.log" 2>&1; k get pod -n builds "$p" -o json > "$SORTIE/$n.pod.json"; }
  grep -E 'entrées prêtes|reconstitué|integrity|fermeture (deb|rpm|applicative|revérifiée)|invité|témoin (DNS|TCP)|KO|refus' "$SORTIE/$n.log" 2> /dev/null | cut -c1-230 | sed 's/^/     | /'
  attendu "$n" "$(jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | sort | join(",")' "$SORTIE/$n.json")" "Succeeded=True,TrustedResourcesVerified=True"
  [ "$st" = True ] || { jq -r '.status.conditions[].message' "$SORTIE/$n.json" | cut -c1-300; tail -5 "$SORTIE/$n.log" 2> /dev/null | cut -c1-250 | sed 's/^/     | /'; return 1; }
}
etape_essai() {
  local g n; accord; [ -n "$RENDU" ] || arret "objets non épinglés"; rendre
  [ $(($(date +%s) - $(date -d "${CILIUM_PRET:?heure UTC de « Cilium prêt »}" +%s))) -ge 600 ] || arret "moins de dix minutes depuis « Cilium prêt »"
  [ "$(free -m | awk 'NR == 2 {print $7}')" -ge 8000 ] || arret "moins de 8 Go disponibles sur l'hôte"
  attendu "objets de l'essai" "$(k get taskrun,pod,pvc -n builds -l "poc.test/jalon=$J" -o name | wc -l)" 0; [ "$KO" = 0 ] || arret "écart avant la création"
  [ ! -e "$SORTIE" ] || arret "$SORTIE existe : journaux d'un essai précédent"; mkdir -p "$SORTIE"
  au_repos; [ "$KO" = 0 ] || arret "cluster occupé : rien n'est créé"
  for g in deb rpm; do n=$KO; jouer "$g" "$CLOSURE"
    [ "$KO" = "$n" ] || { echo "== écart en $g : témoin avec la fermeture de Hermeto, seule différence"; jouer "$g-temoin" "$HERMETO"; }; done
  attendu "TaskRuns de l'essai sans marque de Chains" "$(k get taskrun -n builds -l "poc.test/jalon=$J" -o json | jq '[.items[] | select(.metadata.annotations["chains.tekton.dev/signed"] != null)] | length')" 0
}
jouer() { # genre fermeture-attendue
  local n=$SORTIE/$J-$1 x; x=$(place); echo "     sc-build : $x Mio libres avant $1"; [ "$x" -ge 3072 ] || { attendu "place avant $1, 3 Gio au moins" "$x Mio" suffisante; return; }
  k create -f "$W/o/0-pvc-$1.json" > /dev/null || { attendu "volume $1" "non créé" créé; return; }
  lancer "$W/o/1-preparer-$1.json" && lancer "$W/o/2-construire-$1.json" || return
  attendu "$1, fermeture déclarée à Chains" "$(jq -r '.status.results[] | select(.name == "FERMETURE_SOURCES_ARTIFACT_INPUTS") | .value | "\(.uri)@\(.digest)"' "$n-preparer.json")" "oci://$2"
  attendu "$1, pod de construction sous Kata" "$(jq -r .spec.runtimeClassName "$n-construire.pod.json")" kata
  attendu "$1, DIGEST_CONSTRUIT = artefact publié par ces tâches" "$(jq -r '.status.results[] | select(.name == "DIGEST_CONSTRUIT") | .value' "$n-construire.json")" "$([ "${1%-temoin}" = deb ] && echo "$A_DEB" || echo "$A_RPM")"
}

loki() { # requête début fin (epoch) : lignes brutes
  curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query=$1" \
    --data-urlencode "start=$2" --data-urlencode "end=$3" --data-urlencode limit=5000 > "$W/loki.json" || { echo "ERREUR-LOKI"; return 1; }
  [ "$(jq -r .status "$W/loki.json" 2> /dev/null)" = success ] || { echo "ERREUR-LOKI"; return 1; }; jq -r '.data.result[]?.values[]? | .[1]' "$W/loki.json"; }
ecritures() { loki '{source="audit-zot"}' "$1" "$2" | jq -rR '(fromjson? // {object: "/manifests/", action: .}) | select((.object // "") | contains("/manifests/")) | "\(.action) \(.subject) \(.object)"'; }
etape_loki() { local x   # audit de Zot : écritures seulement, d'où un témoin pris dans l'essai Tekton du 25/12
  attendu "Loki, témoin : fermeture publiée le 25/12 à 12:54Z" "$(ecritures "$(date -d 2026-12-25T12:54:00Z +%s)" "$(date -d 2026-12-25T12:54:30Z +%s)" | grep -c 'poc-fermetures .*7959d4bb')" 1
  x=$(ecritures "${DEPUIS:?epoch}" "$(date +%s)"); attendu "Loki, manifestes écrits dans Zot depuis l'essai" "$(grep -c . <<< "$x")" 0; sed '/^$/d; s/^/     /' <<< "$x" | cut -c1-220; }
etape_traces() { local a b x   # constat : traces de l'essai Tekton du 25/12, non relues avant l'extinction. Témoin d'abord : sans lui, « rien » ne voudrait pas dire « perdu »
  a=$(date -d 2026-12-25T12:44:00Z +%s); b=$(date -d 2026-12-25T12:57:00Z +%s)
  x=$(loki '{source="audit-k8s"} |= `"create"` | json | objectRef_resource="taskruns" | objectRef_name="closure-prefetch-1-publier"' "$a" "$b"); echo "     audit-k8s, création de closure-prefetch-1-publier : $(grep -c '^{' <<< "$x") ligne(s)$(grep ERREUR <<< "$x")"
  x=$(loki '{source="audit-k8s"}' "$((b - 120))" "$b"); attendu "témoin : lignes d'audit-k8s lisibles entre 12:55Z et 12:57Z (0 : traces perdues ou requête fausse, à trancher)" "$([ "$(jq -rR 'fromjson? | select(.verb) | .verb' <<< "$x" | wc -l)" -gt 0 ] && echo oui || echo non)" oui
  x=$(loki '{source="audit-k8s"} |= `openbao-0`' "$a" "$b"); echo "     audit-k8s, « openbao-0 » : $(jq -rR 'fromjson? | "\(.verb) \(.objectRef.resource)/\(.objectRef.subresource // "-")"' <<< "$x" | sort | uniq -c | xargs)$(grep ERREUR <<< "$x")"; }

etape_retirer() { accord; local n
  for n in $(k get taskrun -n builds -l "poc.test/jalon=$J" -o jsonpath='{.items[*].metadata.name}'); do [ -s "$SORTIE/$n.json" ] || arret "$n sans journal dans $SORTIE : rien n'est retiré"; done
  k get taskrun,pod,pvc -n builds -l "poc.test/jalon=$J" -o name | sed 's/^/     à retirer : /'
  kubectl delete taskrun -n builds -l "poc.test/jalon=$J" --wait=true --timeout=100s < /dev/null; kubectl delete pvc -n builds -l "poc.test/jalon=$J" --wait=true --timeout=100s < /dev/null
  attendu "objets de l'essai restants" "$(k get taskrun,pod,pvc -n builds -l "poc.test/jalon=$J" -o name | wc -l)" 0; }

[ $# -gt 0 ] || { sed -n 2,13p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
umask 077; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/conso-cluster.XXXXXX"); mkdir "$W/anonyme"; echo '{}' > "$W/anonyme/config.json"
trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
