#!/usr/bin/env bash
# Publier un deb et un rpm avec la fermeture de closure, puis les juger (cadrage-publication.md, PB-1 à PB-6). Fonctions reprises de tekton_cluster.sh et
# de consommateurs_cluster.sh. La clé des tâches n'est jamais lue ici ; la liste revue en service n'est jamais modifiée.
#   hote       hôte seul : runs rendus et jugés par les règles Kyverno du dépôt ; liste corrigée ; porte pointée sur un Zot absent (doit échouer, pas admettre)
#   --- CLUSTER ALLUMÉ ---
#   releve     lecture seule   admission  kubectl create --dry-run=server : rien n'est créé
#   temoins    lecture seule, À JOUER AVANT reprise : ec validate image du deb et du rpm EN SERVICE, avec les deux listes ; en cas d'écart, rien n'est encore écrit
#   reprise    ACCORD : OpenBao descellé, pods de la TSA et de Chains recréés, jeton témoin
#   pousser    ACCORD, ÉCRIT DANS ZOT DÉFINITIVEMENT : deux bundles au tag neuf « closure »
#   essai      ACCORD, ÉCRIT DANS ZOT DÉFINITIVEMENT : un run deb puis un run rpm (GENRES pour n'en jouer qu'un), arrêt après un écart ; signatures, énoncés, horodatages ;
#              journaux gardés sur l'hôte. Les runs et leurs volumes restent dans builds, comme closure-prefetch-1
#   porte      lecture seule : ec validate image des quatre artefacts, avec les deux listes
#   loki       lecture seule : manifestes écrits dans Zot depuis DEPUIS (epoch), par compte ; fenêtre du 25/12, 19:49Z à 20:00Z (réserve CC-4)
#   evenements lecture seule : événements de builds encore dans l'API (gardés sur l'hôte, nom daté), et ceux du 25/12, 21:00Z à 21:31Z, dans Loki
#   alloy      ACCORD : Alloy de sc-stockage redémarré une fois l'API prête, pour relancer la collecte des événements ; à jouer avant retirer
#   retirer    ACCORD, DÉFINITIF, OpenBao descellé (reprise) : les deux runs archivés (même uid, signés par Chains), leurs pods et volumes ; rien dans Zot. Place de sc-build avant et après
# Usage (racine du worktree) : [ACCORD='…'] mise exec -- bash publication_cluster.sh <étape>…   Arrêt à la première étape en écart.
# BANC=<fichier> : lu avant les étapes, remplace cluster et Zot par des objets jetables (publication_epreuve.sh).
set -uo pipefail
export LC_ALL=C TZ=Europe/Paris; unset SOURCE_DATE_EPOCH
ici=$(cd "$(dirname "$0")/.." && pwd); B=$ici/../../bricks; cd "$ici/../../.." || exit 1; S=$ici/suite; PRINCIPALE=claude/focused-fermi-ul5y20
O=$HOME/.cache/supply-chain-poc/08; PKI=$O/pki; PUB=$PKI/taches.pub; CA=$PKI/ca-poc.crt; REG=sc-stockage.poc.test:5000; ZOT=192.168.161.13:5000; IP_ZOT=${ZOT%:*}; TAG=closure
SORTIE=$HOME/.cache/supply-chain-argo-l3/remplacant-go/publication-reel; LISTE=poc/bricks/08-trust-plane/politique/porte/taches.yml
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
FERMETURE=sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372; HERMETO=sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
CPOL_COMMIT=ebd3fbd270297c15f590f4023360465ffb41d4fe; CPOL_ARBRE=0fd26021bb08582553f392565ca0faf316c51229; EC_BIN=895c6f7e63cfefe6257a2e54c052c3d90803e8127adf5a7eb13f245262859abf
declare -A SHA=([deb]=76038d58bad3bfdda3b2464b6542ff9cee84a976e8eb0e6039469bea2d534e4c [rpm]=88c4df229a13c544c13adb88771b9968c9d6ecdc247ad3f706c00d89df6c3b99)
declare -A BUNDLE=([deb]=sha256:8b9e25ea24c20c126f30eefee7b7a7f0387b69f154a1040943adfbb6ca5fe714 [rpm]=sha256:2643134b8052315c8941f2bae51856b3f103826d8c547286c8f6786348f21f32)
declare -A SERVICE=([deb]=sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af [rpm]=sha256:7d361cb1d5ea9b7994727f839bc4365a29e4ebdc7948fceff4176b4a371abd6a)
declare -A ART=([deb]=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6 [rpm]=sha256:07b7bd6feb489bff10aa92b7fd632a50a7958e84092ae1802f12b7c259e1d119)
RENDU=8b2361a06034da623380c256bc95f09980b682a54ead70cb34e7466fc051b546   # sha256 des deux runs rendus, épinglé après l'étape hote
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH=(ssh -i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=10)
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : cette étape écrit"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
k() { kubectl --request-timeout=20s "$@" < /dev/null; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
digest() { anonyme crane digest "$ZOT/$1" 2> "$W/crane.err" || { grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err" && echo absent || echo "non concluant"; }; }
photo() { local g t; for g in deb rpm; do for t in $(anonyme crane ls "$ZOT/tekton/pipelines/sample-app-$g" 2> /dev/null | sort); do echo "sample-app-$g:$t|$(digest "tekton/pipelines/sample-app-$g:$t")"; done; done; }
tags_de() { anonyme crane ls "$ZOT/$1" 2> /dev/null | grep -cE "^sha256-${2#sha256:}\.$3$"; }
horodatages() { anonyme crane ls "$ZOT/horodatage/bundles" 2> /dev/null | grep -c "^${1#sha256:}-"; }
enveloppes() { anonyme crane manifest "$ZOT/$1:sha256-${2#sha256:}.att" 2> /dev/null | jq '.layers | length'; }
confiance() { k exec -n openbao openbao-0 -- bao status -format=json 2> /dev/null | jq -r 'if .sealed then "scellé" else "descellé" end'; }
pretes() { k get deploy -n "$1" "$2" -o json | jq -r '"\(.status.readyReplicas // 0)/\(.spec.replicas)"'; }
arriere() { k get pipelineruns,taskruns -A -o json | jq -r '.items[] | select((.status.completionTime // "") != "" and (.metadata.annotations["chains.tekton.dev/signed"] // "") == "") | "\(.kind) \(.metadata.namespace)/\(.metadata.name) \(.metadata.creationTimestamp)"'; }
en_cours() { k get pipelineruns,taskruns -A -o json | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucun" else join(",") end'; }
cm() { k get cm -n porte porte -o json | jq -j --arg c "$1" '.data[$c]'; }
place() { local x; x=$("${SSH[@]}" "poc@$1" 'df -BM --output=avail / | tail -n 1' < /dev/null | tr -dc 0-9); echo "${x:-0}"; }   # Mio
declencheurs() { k get triggertemplates -n declencheurs -o json | jq -r '.items[] | "\(.metadata.name) \([.. | objects | select(.name? == "bundle") | .value] | join(" "))"' | sort; }

rendre() { # $W/pr-<genre>.json : gabarit de la 06 (celui du TriggerTemplate en service, contrôlé par releve), bundle et nom changés ; rpm : 2 Gio
  git show "$PRINCIPALE:poc/bricks/06-deb-sbuild/deb/declencheur.yaml" > "$W/decl.yaml" || arret "gabarit illisible"
  /usr/bin/python3 -I - "$W" "$COMMIT" "$DEPOT_GIT" "$REG" "${BUNDLE[deb]}" "${BUNDLE[rpm]}" "${SERVICE[deb]}" <<'P' || arret "rendu"
import json, sys, yaml
w, c, u, reg, bd, br, bs = sys.argv[1:]; t = open(w + "/decl.yaml", encoding="utf-8").read().replace("@PIPELINE@", f"{reg}/tekton/pipelines/sample-app-deb@{bs}")
tt = next(d for d in yaml.safe_load_all(t.replace("@RATTRAPAGE@", "x")) if d["kind"] == "TriggerTemplate"); json.dump(tt["spec"], open(w + "/tt.json", "w"), sort_keys=True)
def run(g, b, tag=None):
    p = json.loads(json.dumps(tt["spec"]["resourcetemplates"][0]).replace("$(tt.params.commit)", c).replace("$(tt.params.depot)", u)); p["metadata"]["name"] = f"closure-publie-{g}"
    for x in p["spec"]["pipelineRef"]["params"]:
        if x["name"] == "bundle": x["value"] = f"{reg}/tekton/pipelines/sample-app-{g}" + (f":{tag}" if tag else f"@{b}")
        if x["name"] == "name": x["value"] = f"sample-app-{g}"
    if g == "rpm": p["spec"]["workspaces"][0]["volumeClaimTemplate"]["spec"]["resources"]["requests"]["storage"] = "2Gi"
    assert "$(" not in json.dumps(p); return p
for n, p in (("deb", run("deb", bd)), ("rpm", run("rpm", br)), ("tag", run("deb", "", "closure")), ("service", run("deb", bs))):
    if n == "service": p["metadata"]["name"] = f"sample-app-deb-{c}"   # nom que lui donne le déclencheur
    json.dump(p, open(f"{w}/pr-{n}.json", "w"), indent=1, sort_keys=True)
P
  local h; h=$(cat "$W/pr-deb.json" "$W/pr-rpm.json" | sha256sum | cut -c1-64); if [ -n "$RENDU" ]; then attendu "runs rendus, épinglés" "$h" "$RENDU"; else echo "     runs rendus, à épingler : $h"; fi; }
fichiers() { local g; for g in deb rpm; do attendu "sample-app-$g.closure.signee.yaml" "$(sha256sum < "$S/sample-app-$g.closure.signee.yaml" | cut -c1-64) $(tkn pipeline verify "$S/sample-app-$g.closure.signee.yaml" -K "$PUB" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée)" "${SHA[$g]} acceptée"; done; }

politique() { # source (git|cluster) : $W/p/{service,corrigee}/…, celles du Job de la porte aux chemins près
  local x l; [ ! -d "$W/p" ] || return 0; mkdir -p "$W/p/biblio" "$W/cpol" "$W/a/$(dirname $LISTE)"; attendu "ec, empreinte du verrou" "$(sha256sum < "$(command -v ec)" | cut -c1-64)" "$EC_BIN"
  git -C "$W/cpol" init -q; git -C "$W/cpol" fetch -q --depth 1 https://github.com/conforma/policy.git "$CPOL_COMMIT"; attendu "bibliothèque conforma/policy, arbre" "$(git -C "$W/cpol" rev-parse 'FETCH_HEAD^{tree}')" "$CPOL_ARBRE"
  git -C "$W/cpol" archive FETCH_HEAD policy/release policy/lib | tar -x -C "$W/p/biblio"; find "$W/p/biblio" -name '*_test.rego' -delete
  for x in policy.yaml porte.rego taches.yml; do git show "$PRINCIPALE:poc/bricks/08-trust-plane/politique/porte/$x" > "$W/$x"
    if [ "$1" = cluster ]; then cm "$x" > "$W/cm-$x"; attendu "porte en service = branche principale, $x" "$(cmp -s "$W/cm-$x" "$W/$x" && echo oui || echo non)" oui; cp "$W/cm-$x" "$W/$x"; fi; done
  if [ "$1" = cluster ]; then cm chains.pub > "$W/chains.pub"; else git show "$PRINCIPALE:poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem" > "$W/chains.pub"; fi; attendu "clé publique de Chains lue" "$(openssl pkey -pubin -in "$W/chains.pub" -noout 2> /dev/null && echo oui || echo non)" oui
  cp "$W/taches.yml" "$W/a/$LISTE"; (cd "$W/a" && git init -q . && git apply "$S/taches-closure.patch") || arret "correctif de la liste"
  for l in service corrigee; do mkdir -p "$W/p/$l/regles" "$W/p/$l/donnees"; cp "$W/porte.rego" "$W/p/$l/regles/"; cp "$([ $l = service ] && echo "$W/taches.yml" || echo "$W/a/$LISTE")" "$W/p/$l/donnees/taches.yml"
    sed "s#/politique/policy/#$W/p/biblio/policy/#; s#/etc/porte/#$W/p/$l/#" "$W/policy.yaml" > "$W/p/$l/policy.yaml"; done
  attendu "références ajoutées dans la liste corrigée" "$(diff "$W/p/service/donnees/taches.yml" "$W/p/corrigee/donnees/taches.yml" | grep -cE '^> +- ref:')" 2; printf '%s sc-stockage.poc.test\n127.0.0.1 localhost\n' "$IP_ZOT" > "$W/hosts"; }
juger() { # dépôt@digest liste [commit attendu] ; source attendue passée par --images, comme politique.sh porte (brique 08, test 7) : refus (codes et résultat visé), ou « aucun refus » si ec a tout évalué sans refus ; avertissements montrés à part
  local s=$W/ec-$(tr '/@:' '---' <<< "$1" | cut -c1-60)-$2.json; rm -f -- "$s"
  timeout 280 unshare -rm sh -c 'mount --bind "$1" /etc/hosts && shift && exec "$@"' sh "$W/hosts" env HOME="$W/home" DOCKER_CONFIG="$W/anonyme" SSL_CERT_FILE="$CA" SIGSTORE_REKOR_PUBLIC_KEY="$W/chains.pub" \
    ec validate image --images "$(jq -nc --arg i "$REG/$1" --arg u "$DEPOT_GIT" --arg r "${3:-$COMMIT}" '{components: [{name: "closure", containerImage: $i, source: {git: {url: $u, revision: $r}}}]}')" --public-key "$W/chains.pub" --policy "$W/p/$2/policy.yaml" --ignore-rekor --info --show-successes --output "json=$s" --strict=false < /dev/null > "$W/ec.out" 2> "$W/ec.err"
  [ -s "$s" ] || { echo "ec sans verdict : $(tail -1 "$W/ec.err" | cut -c1-200)"; return; }; [ -n "${SANS_ARCHIVE:-}" ] || [ ! -d "$SORTIE" ] || cp "$s" "$SORTIE/"
  jq -r '.components | if length != 1 then "composants : \(length)" else .[0] | if (.violations // []) != [] then [.violations[] | "\(.metadata.code)\(.msg | capture("\\((?<r>[A-Z_]*ARTIFACT_INPUTS)\\)")? // {} | if .r then "(" + .r + ")" else "" end)"] | unique | join(" ")
    elif .success and ((.successes // []) | map(.metadata.code) | (index("trusted_task.trusted") and index("porte.fermeture_plateforme") and index("porte.image_signature"))) then "aucun refus" else "évaluation incomplète : \([.successes[]?.metadata.code] | length) succès" end end' "$s"; }
porte() { # genre dépôt attendu-service attendu-corrigée
  local l r e; for l in service corrigee; do [ $l = service ] && e=$3 || e=$4; r=$(juger "$2@${ART[$1]}" $l); attendu "ec validate image, $2, liste $l" "$r" "$e"; done
  jq -r '.components[0] | "     succès \(.successes | length), avertissements \([.warnings[]?.metadata.code] | unique | join(" "))"' "$W/ec-$(tr '/@:' '---' <<< "$2@${ART[$1]}" | cut -c1-60)-corrigee.json" 2> /dev/null; }

etape_hote() {
  export KUBECONFIG=/dev/null; local n c g b; rendre; fichiers
  attendu "deb : différences avec le run du gabarit en service" "$(diff "$W/pr-service.json" "$W/pr-deb.json" | grep '^>' | sed 's/^> *//; s/sha256:\(.\{8\}\)[0-9a-f]*/\1/' | paste -sd' ')" "\"name\": \"closure-publie-deb\", \"value\": \"$REG/tekton/pipelines/sample-app-deb@${BUNDLE[deb]:7:8}\""
  attendu "rpm : lignes différentes du deb" "$(diff "$W/pr-deb.json" "$W/pr-rpm.json" | grep -c '^>')" 4
  git show "$PRINCIPALE:$LISTE" > "$W/l.yml"; for g in deb rpm; do for b in $(yq '.spec.tasks[].taskRef.params[] | select(.name == "bundle") | .value' "$S/sample-app-$g.closure.signee.yaml"); do attendu "$g, ${b##*tasks/}, liste revue" "$(grep -c "ref: ${b#*@}$" "$W/l.yml")" 1; done; done
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  for n in deb rpm tag; do c=0; kyverno apply "$B/08-trust-plane/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml" --resource "$W/pr-$n.json" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/$n.txt" 2>&1 || c=$?
    attendu "règles Kyverno du dépôt, $n" "$([ $c = 0 ] && echo admis || echo refusé)" "$([ $n = tag ] && echo refusé || echo admis)"; done
  IP_ZOT=127.0.0.1; politique git; attendu "porte, Zot injoignable : jamais « aucun refus »" "$(x=$(SANS_ARCHIVE=1; juger "builds/sample-app-deb@${ART[deb]}" corrigee); echo "     $x" >&2; [ "$x" = "aucun refus" ] && echo admis || echo "pas admis")" "pas admis"
}

etape_releve() {
  local g x s; rendre; fichiers; echo "     mémoire disponible sur l'hôte : $(free -m | awk 'NR == 2 {print $7}') Mo"
  attendu "nœuds prêts" "$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3
  attendu "Cilium prêt" "$(k get ds -n kube-system cilium -o json | jq -r '"\(.status.numberReady)/\(.status.desiredNumberScheduled)"')" 3/3
  echo "     OpenBao $(confiance) ; Chains $(pretes tekton-chains tekton-chains-controller) ; TSA $(pretes tsa timestamp-authority)"
  arriere > "$W/arriere.txt"; attendu "runs finis en attente d'une signature de Chains" "$(wc -l < "$W/arriere.txt")" 0; head "$W/arriere.txt" | sed 's/^/     /'; attendu "runs en cours" "$(en_cours)" aucun
  attendu "gabarit en service = celui dont le run deb est tiré" "$(k get triggertemplate -n declencheurs sample-app-deb -o json | jq -S .spec | cmp -s - <(jq -S . "$W/tt.json") && echo oui || echo non)" oui
  declencheurs | sed 's/^/     déclencheur : /'
  for x in sample-app sample-app-deb; do attendu "run $x-${COMMIT:0:12} présent (sinon rattrapage le crée)" "$(k get pipelinerun -n builds "$x-$COMMIT" -o name 2> /dev/null | wc -l)" 1; done
  photo | sed 's/^/     /'
  for g in deb rpm; do attendu "$g : bundle en service, tag $TAG, bundle prévu, dépôt d'essai" "$(digest "tekton/pipelines/sample-app-$g@${SERVICE[$g]}") $(digest "tekton/pipelines/sample-app-$g:$TAG") $(digest "tekton/pipelines/sample-app-$g@${BUNDLE[$g]}") $(anonyme crane ls "$ZOT/builds/essai-closure-$g" 2> /dev/null | wc -l)" "${SERVICE[$g]} absent absent 0"
    for x in $(grep -ohE "$REG/[^ \"]*@sha256:[0-9a-f]{64}" "$S/sample-app-$g.closure.signee.yaml" | sort -u); do attendu "Zot, ${x#"$REG/"}" "$(digest "${x#"$REG/"}")" "${x#*@}"; done
    attendu "artefact $g en service" "$(digest "builds/sample-app-$g@${ART[$g]}")" "${ART[$g]}"; echo "     $g en service : $(enveloppes "builds/sample-app-$g" "${ART[$g]}") enveloppe(s), $(horodatages "${ART[$g]}") horodatage(s)"; done
  attendu "fermeture de closure : .sig, .att, horodatages" "$(tags_de builds/fermetures/essai "$FERMETURE" sig) $(tags_de builds/fermetures/essai "$FERMETURE" att) $(horodatages "$FERMETURE")" "1 1 2"
  x=$(place 192.168.161.12); attendu "place sur sc-build, 6 Gio au moins ($x Mio)" "$([ "$x" -ge 6144 ] && echo oui || echo non)" oui; x=$(place 192.168.161.13); attendu "place sur sc-stockage, 2 Gio au moins ($x Mio)" "$([ "$x" -ge 2048 ] && echo oui || echo non)" oui
  attendu "VerificationPolicy taches-plateforme" "$(k get verificationpolicies.tekton.dev -n builds taches-plateforme -o jsonpath='{.spec.mode}')" enforce; attendu "runs de l'essai" "$(k get pipelinerun -n builds closure-publie-deb closure-publie-rpm -o name 2> /dev/null | wc -l)" 0
}
etape_admission() { local n; rendre; for n in deb rpm; do attendu "run $n admis à blanc" "$(k create --dry-run=server -f "$W/pr-$n.json" -o name 2> "$W/dry.err" || head -c 300 "$W/dry.err")" "pipelinerun.tekton.dev/closure-publie-$n"; done
  k create --dry-run=server -f "$W/pr-tag.json" -o name > "$W/t.out" 2> "$W/t.err"; attendu "témoin par tag" "$(wc -l < "$W/t.out") $(grep -c 'tekton-references' "$W/t.err")" "0 1"; attendu "runs après coup" "$(k get pipelinerun -n builds closure-publie-deb closure-publie-rpm -o name 2> /dev/null | wc -l)" 0; }
etape_temoins() { politique cluster; attendu "tête de main dans la forge = commit attendu" "$(curl -s --noproxy '*' --cacert "$CA" "https://$IP_ZOT:3000/api/v1/repos/workspace/sample-app/branches/main" | jq -r '.commit.id // "-"')" "$COMMIT"
  attendu "témoin, faux commit attendu, deb en service" "$(juger "builds/sample-app-deb@${ART[deb]}" service "$(printf '1%.0s' {1..40})" | tr ' ' '\n' | grep -c '^slsa_source_correlated')" 1; porte deb builds/sample-app-deb "aucun refus" "aucun refus"; porte rpm builds/sample-app-rpm "aucun refus" "aucun refus"; }

etape_reprise() { # reprise de tekton_cluster.sh
  local t j; accord; arriere > "$W/arriere.txt"; [ ! -s "$W/arriere.txt" ] || arret "$(wc -l < "$W/arriere.txt") run(s) sans signature : Chains les signerait à son retour"
  [ "$(confiance)" = scellé ] || arret "OpenBao $(confiance) : déjà repris par quelqu'un, aucun pod n'est supprimé"
  export RESULTATS=$W/reprise DISTRO=rke2; mkdir -p "$RESULTATS"; mise run confiance:openbao -- deverrouiller controle < /dev/null || arret "descellement ou contrôle"
  k delete pod -n tsa -l app=timestamp-authority --wait=false > /dev/null; kubectl rollout status -n tsa deployment/timestamp-authority --timeout=180s < /dev/null | tail -1
  kubectl delete pod -n tekton-chains -l app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller --wait=true --timeout=120s < /dev/null > /dev/null; kubectl rollout status -n tekton-chains deployment/tekton-chains-controller --timeout=180s < /dev/null | tail -1
  mise run confiance:tsa -- temoin < /dev/null || arret "jeton témoin de la TSA"
  attendu "OpenBao, Chains, TSA" "$(confiance) $(pretes tekton-chains tekton-chains-controller) $(pretes tsa timestamp-authority)" "descellé 1/1 1/1"
  t=$(date -u +%FT%TZ); for _ in $(seq 120); do j=$(k get jobs -n horodatage -o json | jq -r --arg t "$t" '[.items[] | select(.metadata.creationTimestamp > $t and (.status.succeeded // 0) > 0)] | sort_by(.metadata.creationTimestamp) | .[0].metadata.name // empty'); [ -z "$j" ] || break; sleep 5; done
  attendu "horodatage, un passage réussi après la reprise" "$([ -n "$j" ] && echo oui || echo non)" oui; [ -z "$j" ] || k logs -n horodatage "job/$j" -c horodater 2>&1 | grep '^FIN' | cut -c1-240 | sed 's/^/     /'; }

etape_pousser() {
  local g f h; accord; fichiers; h=$(cm taches.yml | sha256sum); photo > "$W/avant.txt"
  for g in deb rpm; do attendu "$g, tag et digest absents" "$(digest "tekton/pipelines/sample-app-$g:$TAG") $(digest "tekton/pipelines/sample-app-$g@${BUNDLE[$g]}")" "absent absent"; done; [ "$KO" = 0 ] || arret "écart : rien n'est poussé"
  mkdir "$W/auth"; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$ZOT" "$(printf 'poc-ecriture:%s' "$(cat "$O/secrets/zot-poc-ecriture.password")" | base64 -w0)" > "$W/auth/config.json"; echo "début $(date -u +%FT%TZ)"
  for g in deb rpm; do f=$S/sample-app-$g.closure.signee.yaml; DOCKER_CONFIG=$W/auth SSL_CERT_FILE=$CA tkn bundle push "$ZOT/tekton/pipelines/sample-app-$g:$TAG" -f "$f" < /dev/null > "$W/tkn.out" 2>&1 || tail -1 "$W/tkn.out" | cut -c1-200
    attendu "poussé, sample-app-$g:$TAG" "$(digest "tekton/pipelines/sample-app-$g:$TAG")" "${BUNDLE[$g]}"; [ "$KO" = 0 ] || break; done; rm -r -f -- "${W:?}/auth"
  photo > "$W/apres.txt"; attendu "tags changés, hors les deux neufs ; neufs" "$(diff "$W/avant.txt" "$W/apres.txt" | grep '^[<>]' | grep -cvE "^> [^|]*:$TAG\|") $(diff "$W/avant.txt" "$W/apres.txt" | grep -c '^>')" "0 2"; attendu "liste revue inchangée" "$(cm taches.yml | sha256sum)" "$h"; }

enonces() { # genre uid-run uid-publier : « conforme » ou les écarts ; signatures vérifiées par la clé de Chains
  anonyme cosign verify-attestation --key "$W/chains.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" "$ZOT/builds/essai-closure-$1@${ART[$1]}" > "$W/att.json" 2> "$W/cosign.err" || { echo "enveloppes refusées"; return; }
  cp "$W/att.json" "$SORTIE/att-$1.json"; /usr/bin/python3 -I - "$W/att.json" "$REG/builds/essai-closure-$1" "${ART[$1]:7}" "$2" "$3" "${BUNDLE[$1]:7}" "${FERMETURE:7}" "${HERMETO:7}" "$COMMIT" <<'P'
import base64, json, sys
f, nom, d, run, pub, pl, fe, he, commit = sys.argv[1:]; e = [json.loads(base64.b64decode(json.loads(l)["payload"])) for l in open(f) if l.strip()]; ko = []
inv = lambda x: x["predicate"]["runDetails"]["metadata"].get("invocationID") or x["predicate"]["runDetails"]["metadata"].get("invocationId")
if sorted(map(inv, e)) != sorted([run, pub]): ko.append(f"énoncés {sorted(map(inv, e))}, attendus {sorted([run, pub])}")
for x in e:
    if [(s["name"], s["digest"]["sha256"]) for s in x["subject"]] != [(nom, d)]: ko.append(f"sujet {x['subject']}")
    if x["predicate"]["runDetails"]["builder"]["id"] != "https://supply-chain.example/builders/tekton-chains@v1": ko.append("constructeur")
for x in [x for x in e if inv(x) == run]:
    v = [y for r in x["predicate"]["buildDefinition"]["resolvedDependencies"] for y in r["digest"].values()]
    ko += [f"absent des dépendances : {n}" for n, y in (("pipeline", pl), ("fermeture closure", fe), ("commit", commit)) if y not in v]
    if he in v: ko.append("fermeture de Hermeto citée")
print(" ; ".join(ko) or "conforme")
P
}
etape_essai() {
  local g n st x h d0 h0 e0; declare -A e0; accord; [ -n "$RENDU" ] || arret "runs non épinglés"; rendre; GENRES=${GENRES:-deb rpm}
  [ $(($(date +%s) - $(date -d "${CILIUM_PRET:?heure UTC de « Cilium prêt »}" +%s))) -ge 600 ] || arret "moins de dix minutes depuis « Cilium prêt »"
  attendu "OpenBao, Chains, TSA, runs en cours" "$(confiance) $(pretes tekton-chains tekton-chains-controller) $(pretes tsa timestamp-authority) $(en_cours)" "descellé 1/1 1/1 aucun"
  for g in $GENRES; do [ ! -e "$SORTIE/closure-publie-$g.json" ] || arret "$g : journaux d'un essai précédent"; attendu "$g : bundle, dépôt d'essai vide, run absent" "$(digest "tekton/pipelines/sample-app-$g:$TAG") $(anonyme crane ls "$ZOT/builds/essai-closure-$g" 2> /dev/null | wc -l) $(k get pipelinerun -n builds "closure-publie-$g" -o name 2> /dev/null | wc -l)" "${BUNDLE[$g]} 0 0"; e0[$g]=$(enveloppes "builds/sample-app-$g" "${ART[$g]}"); done
  [ "$KO" = 0 ] || arret "écart avant la création : rien n'est créé"; h=$(cm taches.yml | sha256sum); d0=$(declencheurs); cm chains.pub > "$W/chains.pub"; mkdir -p "$SORTIE"
  for g in $GENRES; do [ "$KO" = 0 ] || arret "écart : $g n'est pas lancé"; n=closure-publie-$g; x=$(place 192.168.161.12); [ "$(free -m | awk 'NR == 2 {print $7}')" -ge 4000 ] && [ "$x" -ge 3072 ] || arret "$g : place $x Mio sur sc-build ou mémoire de l'hôte insuffisante"; h0=$(horodatages "${ART[$g]}")
    k create -f "$W/pr-$g.json" > /dev/null || arret "création de $n refusée"; echo "== $n, créé à $(date -u +%FT%TZ), sc-build $x Mio libres"
    for _ in $(seq 800); do st=$(k get pipelinerun -n builds "$n" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}'); case $st in True|False) break ;; esac; sleep 3; done; echo "     fini à $(date -u +%FT%TZ)"
    k get pipelinerun -n builds "$n" -o json > "$SORTIE/$n.json"; k get taskrun -n builds -l "tekton.dev/pipelineRun=$n" -o json > "$SORTIE/$n-taches.json"
    for x in $(jq -r '.items[].status.podName // empty' "$SORTIE/$n-taches.json"); do kubectl logs -n builds "$x" --all-containers < /dev/null > "$SORTIE/$x.log" 2>&1; done
    attendu "$n, run" "$(jq -r '[.status.conditions[] | "\(.type)=\(.status)"] | sort | join(",")' "$SORTIE/$n.json")" "Succeeded=True,TrustedResourcesVerified=True"
    attendu "$n, tâches" "$(jq -r '[.items[] | "\(.metadata.labels["tekton.dev/pipelineTask"]):\([.status.conditions[] | "\(.type)=\(.status)"] | sort | join(","))"] | sort | join(" ")' "$SORTIE/$n-taches.json")" "construire:Succeeded=True,TrustedResourcesVerified=True preparer:Succeeded=True,TrustedResourcesVerified=True publier:Succeeded=True,TrustedResourcesVerified=True"
    attendu "$n, résultats" "$(jq -r '[.status.results[]? | "\(.name)=\(.value)"] | sort | join(" ")' "$SORTIE/$n.json")" "IMAGE_DIGEST=${ART[$g]} IMAGE_URL=$REG/builds/essai-closure-$g"
    [ "$st" = True ] || { jq -r '.status.conditions[].message' "$SORTIE/$n.json" | cut -c1-300; echo "     NON COUVERT en $g : signature, énoncés, horodatage"; continue; }
    attendu "$n, construction sous Kata" "$(jq -r '.items[] | select(.metadata.labels["tekton.dev/pipelineTask"] == "construire") | .spec.podTemplate.runtimeClassName' "$SORTIE/$n-taches.json")" kata
    for _ in $(seq 90); do [ "$(for x in "pipelinerun/$n" "taskrun/$n-publier"; do k get -n builds "$x" -o jsonpath='{.metadata.annotations.chains\.tekton\.dev/signed}'; done)" = truetrue ] && break; sleep 2; done
    for _ in $(seq 60); do [ $(($(horodatages "${ART[$g]}") - h0)) -ge 2 ] && break; sleep 5; done
    attendu "$n : .sig, .att, enveloppes, horodatages neufs" "$(tags_de "builds/essai-closure-$g" "${ART[$g]}" sig) $(tags_de "builds/essai-closure-$g" "${ART[$g]}" att) $(enveloppes "builds/essai-closure-$g" "${ART[$g]}") $(($(horodatages "${ART[$g]}") - h0))" "1 1 2 2"
    attendu "$n : énoncés, clé de Chains" "$(enonces "$g" "$(jq -r .metadata.uid "$SORTIE/$n.json")" "$(jq -r '.items[] | select(.metadata.labels["tekton.dev/pipelineTask"] == "publier") | .metadata.uid' "$SORTIE/$n-taches.json")")" conforme
  done
  for g in $GENRES; do attendu "$g en service, enveloppes" "$(enveloppes "builds/sample-app-$g" "${ART[$g]}")" "${e0[$g]}"; done; attendu "liste revue inchangée" "$(cm taches.yml | sha256sum)" "$h"; attendu "déclencheurs inchangés" "$([ "$(declencheurs)" = "$d0" ] && echo oui || echo non)" oui
}
etape_porte() { politique cluster; local f="porte.fermeture_plateforme(FERMETURE_SOURCES_ARTIFACT_INPUTS)"
  porte deb builds/sample-app-deb "aucun refus" "aucun refus"; porte rpm builds/sample-app-rpm "aucun refus" "aucun refus"; porte deb builds/essai-closure-deb "$f" "aucun refus"; porte rpm builds/essai-closure-rpm "aucun refus" "aucun refus"; }

audit() { curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" --data-urlencode "start=$2" --data-urlencode "end=$3" --data-urlencode limit=2000 > "$W/loki.json"
  [ "$(jq -r .status "$W/loki.json" 2> /dev/null)" = success ] || { echo "- ERREUR-LOKI -"; return; }; jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT" and (.object | contains("/manifests/"))) | "\(.time) \(.subject) \(.object) \(.status)"' "$W/loki.json" | sort; }
compte() { awk 'NF {print $2}' | sort | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ' - | grep . || echo aucun; }
etape_loki() { local c m x n; x=$(audit /manifests/ "$(date -d 2026-12-25T12:54:00Z +%s)" "$(date -d 2026-12-25T12:54:30Z +%s)"); attendu "témoin : fermeture publiée le 25/12 à 12:54Z" "$(grep -c 'poc-fermetures .*7959d4bb' <<< "$x")" 1
  x=$(audit /manifests/ "$(date -d 2026-12-25T19:49:00Z +%s)" "$(date -d 2026-12-25T20:01:00Z +%s)"); attendu "réserve CC-4 : manifestes écrits le 25/12, 19:49Z à 20:01Z" "$(compte <<< "$x")" aucun; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-200
  for c in "/v2/tekton/|poc-ecriture=2" "/v2/builds/essai-closure-deb/|poc-build=3 poc-images=1" "/v2/builds/essai-closure-rpm/|poc-build=3 poc-images=1" "/v2/builds/sample-app|aucun" "/v2/horodatage/bundles/|poc-horodatage=4"; do m=${c%%|*}
    for _ in $(seq 24); do x=$(audit "$m" "${DEPUIS:?epoch}" "$(date +%s)"); n=$(compte <<< "$x"); [ "$n" = "${c#*|}" ] && break; [ "${c#*|}" = aucun ] && break; sleep 5; done; attendu "manifestes sous $m depuis l'essai" "$n" "${c#*|}"; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-200; done; }

lignes() { # requête début fin : nombre de lignes dans Loki, ou « erreur »
  curl -sS --noproxy '*' --cacert "$CA" --cert "$PKI/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query=$1" --data-urlencode "start=$2" --data-urlencode "end=$3" --data-urlencode limit=5000 > "$W/ev.json"
  jq -r 'if .status == "success" then ([.data.result[]?.values[]?] | length) else "erreur" end' "$W/ev.json" 2> /dev/null | grep . || echo erreur; }
EV_K='{source="evenements-k8s"}'; EV_RUNS='{source="evenements-k8s", namespace="builds"} |= "closure-publie-"'; EV_A=$(date -d 2026-12-25T21:00:00Z +%s); EV_B=$(date -d 2026-12-25T21:31:00Z +%s)
etape_evenements() { local n f; f=$SORTIE/evenements-builds-$(date -u +%Y%m%dT%H%M%SZ).json; k get events -n builds -o json > "$W/api.json"; n=$(jq '[.items[] | select(.involvedObject.name | startswith("closure-publie-"))] | length' "$W/api.json" 2> /dev/null)
  if [ "${n:-0}" -gt 0 ]; then ( set -C; cat "$W/api.json" > "$f" ) && echo "     gardés : ${f##*/}"; fi; echo "     encore dans l'API, événements des deux runs : ${n:-illisible}"
  attendu "témoin, audit-zot présent dans Loki" "$(n=$(lignes '{source="audit-zot"}' "$EV_A" "$EV_B"); [[ $n =~ ^[1-9] ]] && echo oui || echo "$n")" oui
  echo "     Loki, 21:00Z à 21:31Z : $(lignes "$EV_K" "$EV_A" "$EV_B") événement(s), dont $(lignes "$EV_RUNS" "$EV_A" "$EV_B") des deux runs"; }
etape_alloy() { accord; local t n x; attendu "API prête, trois nœuds" "$(k get nodes -o json | jq '[.items[] | select(any(.status.conditions[]; .type == "Ready" and .status == "True"))] | length')" 3; [ "$KO" = 0 ] || arret "Alloy n'est pas redémarré"
  t=$(date +%s); "${SSH[@]}" poc@192.168.161.13 'sudo systemctl restart alloy && systemctl is-active alloy' < /dev/null || arret "redémarrage d'Alloy"; echo "     Alloy redémarré à $(date -u -d "@$t" +%FT%TZ)"
  for _ in {1..36}; do n=$(lignes "$EV_K" "$t" "$(($(date +%s) + 1))"); [[ $n =~ ^[1-9] ]] && break; sleep 5; done; attendu "événement postérieur au redémarrage dans Loki" "$([[ $n =~ ^[1-9] ]] && echo oui || echo "$n")" oui
  x=$("${SSH[@]}" poc@192.168.161.13 "sudo journalctl -u alloy --since @$t -o cat --no-pager" < /dev/null | grep -c 'event watcher exited with error'); attendu "observateur arrêté sur erreur depuis" "$x" 0; sleep 20
  echo "     Loki, 21:00Z à 21:31Z : $(lignes "$EV_K" "$EV_A" "$EV_B") événement(s), dont $(lignes "$EV_RUNS" "$EV_A" "$EV_B") des deux runs (141 dans l'API à 21:47Z)"; }
restes() { k get pipelinerun,taskrun,pod,pvc -n builds -o json | jq -r '[.items[] | select((.metadata.name | startswith("closure-publie-")) or ((.metadata.labels["tekton.dev/pipelineRun"] // "") | startswith("closure-publie-")) or any(.metadata.ownerReferences[]?; .name | startswith("closure-publie-"))) | "\(.kind)/\(.metadata.name)"] | sort | join(" ") | if . == "" then "aucun" else . end'; }
autres() { k get pipelinerun,taskrun,pvc -n builds -o json | jq -r '[.items[] | select(((.metadata.name | startswith("closure-publie-")) or ((.metadata.labels["tekton.dev/pipelineRun"] // "") | startswith("closure-publie-")) or any(.metadata.ownerReferences[]?; .name | startswith("closure-publie-"))) | not) | "\(.kind)/\(.metadata.name)"] | sort | join(" ")'; }
etape_retirer() { accord; local g n a r x0 x
  # les huit objets portent un finaliseur de Chains : sans elle (OpenBao scellé), la suppression resterait en attente ; pods et volumes : kubelet de sc-build
  attendu "OpenBao, Chains, nœud sc-build" "$(confiance) $(pretes tekton-chains tekton-chains-controller) $(k get node sc-build -o json | jq -r '.status.conditions[] | select(.type == "Ready") | .status')" "descellé 1/1 True"; [ "$KO" = 0 ] || arret "rien n'est retiré"
  for g in deb rpm; do n=closure-publie-$g; for x in "$n.json" "$n-taches.json" "att-$g.json" "$n-preparer-pod.log" "$n-construire-pod.log" "$n-publier-pod.log"; do [ -s "$SORTIE/$x" ] || arret "$x : archive absente"; done; k get pipelinerun -n builds "$n" -o json > "$W/$n-final.json"
    attendu "$n, même objet que l'archive, signé" "$(jq -r '"\(.metadata.uid) \(.metadata.annotations["chains.tekton.dev/signed"] // "-")"' "$W/$n-final.json")" "$(jq -r .metadata.uid "$SORTIE/$n.json") true"; done; [ "$KO" = 0 ] || arret "rien n'est retiré"
  a=$(autres); r=$(restes); [ -n "$a" ] && [ -n "$r" ] || arret "état de builds illisible : rien n'est retiré"; echo "     à retirer : $r"; x0=$(place 192.168.161.12)
  for g in deb rpm; do cp "$W/closure-publie-$g-final.json" "$SORTIE/"; kubectl delete pipelinerun -n builds "closure-publie-$g" --wait=true --timeout=110s < /dev/null; done
  for _ in {1..40}; do r=$(restes); [ "$r" = aucun ] && break; sleep 3; done; attendu "objets restants" "${r:-illisible}" aucun; attendu "autres runs et volumes de builds inchangés" "$([ "$(autres)" = "$a" ] && echo oui || echo non)" oui
  sleep 20; x=$(place 192.168.161.12); echo "     sc-build : $x0 puis $x Mio libres"; [ "$x" -ge 6144 ] && echo "     seuil de 6 Gio : atteint" || echo "     seuil de 6 Gio : PAS atteint"; }

[ $# -gt 0 ] || { sed -n 2,19p "$0"; exit 64; }
[ $# = 1 ] || [[ " $* " != *" hote "* ]] || { echo "hote se joue seul"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
umask 077; W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/publication.XXXXXX"); mkdir "$W/anonyme" "$W/home"; echo '{}' > "$W/anonyme/config.json"
trap 'chmod -R u+w -- "$W" 2> /dev/null; rm -r -f --one-file-system -- "${W:?}"' EXIT
[ -z "${BANC:-}" ] || { . "$BANC"; echo "ÉPREUVE : cluster et Zot jetables ($BANC)"; }
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
