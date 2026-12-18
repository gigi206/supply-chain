#!/usr/bin/env bash
# Brique 08c : sortie Internet des pods de builds (constat P3 de la brique 06, S1, 10/11/2026). Option (a), préparée à sec,
# NON APPLIQUÉE : CiliumNetworkPolicy builds-sans-internet (politiques/cilium-sortie/), refus pur des adresses publiques pour
# tout pod de builds sauf prefetch-gomod. Prédictions : resultats/sortie-predictions.md, écrites et commitées avant exécution.
#   prealables  lecture seule : version des agents Cilium, enable-ipv6, policy-cidr-match-mode ; politiques de builds ; invariants
#               d'union (évaluateur commun ../08-trust-plane/selecteurs.jq) avant la règle
#   avant       témoins dans l'état actuel : trois pods runc de builds (sans label, label prefetch-gomod, label construire-image),
#               image d'outils du prefetch par digest, contexte de restricted, limites ; destinations : snapshot.debian.org (80),
#               proxy.golang.org (443), API de RKE2, Zot, Forgejo, résolution DNS
#   appliquer   règle posée ; invariants : pods de prefetch-gomod sélectionnés par prefetch-sortie seule ; aucune politique qui
#               autorise du trafic aux pods de construire-image hors construction-sans-sortie ; toute politique de builds qui
#               autorise une sortie par CIDR sélectionne des labels exclus du refus
#   apres       mêmes témoins, règle en place
#   bout_en_bout  vrai PipelineRun de la tête de main par le chemin du webhook (../08-trust-plane/preuves.sh construction_durcie) ;
#               journal de la 08 sauvé puis remis, celui de ce passage archivé ici (resultats/sortie-construction_durcie-preuves.log)
#   test6       test 6 de la 08 rejoué sous la règle (option (ii) : POLICY_DENY admis vers EXTERNE, contre-épreuve sans sortie vers
#               EXTERNE, témoin de capture par un pod brut au label prefetch-gomod) ; journal archivé ici (sortie-test6-preuves.log)
#   retirer     règle supprimée ; témoin : le pod sans label rejoint snapshot.debian.org
# Sortie dédiée de la brique 06 (ajoutée à sec le 10/11/2026 à 14:20 UTC, NON APPLIQUÉE ; prédictions : resultats/sortie-deb-predictions.md) :
#   deb_sec       hôte seul, aucune lecture du cluster : politiques de builds lues dans le dépôt (construction-sans-sortie, prefetch-sortie,
#                 builds-sans-internet avec prefetch-deb dans son NotIn, prefetch-deb-sortie), invariants ; contre-épreuve : avec le NotIn
#                 d'origine, l'invariant de sortie CIDR doit signaler prefetch-deb-sortie
#   deb_appliquer (accord) état de départ contrôlé (NotIn [prefetch-gomod], prefetch-deb-sortie absente) ; prefetch-deb-sortie puis
#                 builds-sans-internet posées ; invariants dans le cluster
#   deb_temoins   les trois témoins, plus un quatrième au label prefetch-deb : DNS et snapshot.debian.org en 80 seulement
#   deb_retirer   (accord) NotIn d'origine d'abord (un pod prefetch-deb sans politique aurait tout Internet), puis prefetch-deb-sortie
#                 supprimée ; invariants
# Rejeu de zéro (S5b de la 06, ajouté à sec le 11/11/2026, NON LANCÉ) :
#   rejeu         état d'arrivée de appliquer puis deb_appliquer, sans exiger leurs états de départ (absents d'un cluster neuf) :
#                 prefetch-deb-sortie d'abord (un pod prefetch-deb exclu du refus sans politique dédiée aurait tout Internet),
#                 puis builds-sans-internet ; invariants dans le cluster ; relançable (kubectl apply)
# Sortie dédiée de la brique 05 (ajoutée à sec le 12/11/2026 à 14:26 UTC par ../05-rpm-mock/s1-sortie-rpm.patch, NON APPLIQUÉE ;
# prédictions : ../05-rpm-mock/resultats/s1-sortie-predictions.md) ; politique ../05-rpm-mock/politiques/prefetch-rpm-sortie.yaml :
#   rpm_sec       hôte seul : politiques du dépôt (les cinq), invariants avec prefetch-rpm ; contre-épreuves : sans prefetch-rpm dans le
#                 NotIn, l'invariant de sortie CIDR doit signaler prefetch-rpm-sortie ; sans prefetch-rpm-sortie, l'invariant des labels
#                 exclus doit signaler prefetch-rpm
#   rpm_appliquer (accord) état de départ contrôlé (NotIn [prefetch-gomod, prefetch-deb], prefetch-rpm-sortie absente) ;
#                 prefetch-rpm-sortie puis builds-sans-internet posées ; invariants dans le cluster
#   rpm_temoins   les témoins du deb, plus un cinquième au label prefetch-rpm : DNS, public en 443 et Zot seulement
#   rpm_retirer   (accord) NotIn sans prefetch-rpm d'abord, puis prefetch-rpm-sortie supprimée ; invariants du deb
#   rejeu         pose aussi prefetch-rpm-sortie, avant builds-sans-internet, et attend les trois labels dans le NotIn
# deb_appliquer et deb_retirer sont historiques : ils supposent un NotIn sans prefetch-rpm et ne sont plus à lancer après rpm_appliquer.
# Correctif appliqué au dépôt le 16/11/2026 à 22:24:20 UTC (« Oui, applique-le ») : rien posé dans le cluster, aucune étape rpm_* lancée.
# Politiques des tâches neuves du jalon M1b de la brique 05 (ajoutées à sec le 19/11/2026, NON POSÉES ; prédictions :
# ../05-rpm-mock/resultats/m1b-predictions.md) ; ../05-rpm-mock/politiques/prefetch-racine-rpm-sortie.yaml et
# construction-racine-rpm-sans-sortie.yaml ; builds-sans-internet du dépôt porte désormais prefetch-racine-rpm dans son NotIn :
#   m1b_sec         hôte seul : politiques du dépôt (les huit), invariants rpm et M1b ; contre-épreuves : NotIn sans
#                   prefetch-racine-rpm, sans prefetch-racine-rpm-sortie, sans construction-racine-rpm-sans-sortie, et celle-ci
#                   avec une règle de sortie
#   m1b_sortie      (accord) état de départ contrôlé (NotIn à trois labels, prefetch-racine-rpm-sortie absente) ; dry-run serveur ;
#                   prefetch-racine-rpm-sortie puis builds-sans-internet posées ; invariants dans le cluster
#   m1b_sans_sortie (accord, à part) construction-racine-rpm-sans-sortie absente, dry-run serveur, posée ; invariants M1b complets
#   m1b_temoins     les témoins de rpm_temoins, plus deux pods runc aux labels prefetch-racine-rpm (DNS, public en 443 et Zot
#                   seulement) et construire-racine-rpm (rien)
#   m1b_retirer     (accord) NotIn à trois labels d'abord, puis les deux politiques de M1b supprimées ; invariants rpm
#   rejeu           pose aussi les deux politiques de M1b, prefetch-racine-rpm-sortie avant builds-sans-internet, et attend quatre labels
# rpm_appliquer est désormais historique : il attend un NotIn à trois labels, alors que builds-sans-internet du dépôt en porte quatre.
# Sortie 443 du prefetch-deb de noble (brique 16, Ubuntu 24.04, jalon T ; « Sélecteur noble (Reco.) », réponse du propriétaire le
# 2026-12-18 à 14:39:01Z ; ajoutée à sec le 18/12/2026, POSÉE le 18/12/2026 à 15:06:12Z ; prédictions : ../16-matrice-complete/resultats/u24-t-predictions.md,
# section « Pose de la sortie 443 ») ; politique ../16-matrice-complete/ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml et
# ConfigMap ca-snapshot-ubuntu (lot de certificats de noble, bâti par u24-t.sh lot) :
#   noble_sec       hôte seul : politiques du dépôt (les neuf), invariants rpm, M1b et noble ; lot du cache conforme ; contre-épreuves :
#                   politique noble sans le label tekton.dev/task (un pod au seul pipelineTask serait retenu et sous le refus) ;
#                   politique noble absente (le pod de noble n'aurait que prefetch-deb-sortie)
#   noble_etat      (accord, lecture seule, lancée seule d'abord) agents Cilium, filtre d'identité (clé labels de cilium-config),
#                   NotIn de builds-sans-internet, politique noble et ConfigMap absents
#   noble_appliquer (accord) état de départ contrôlé (NotIn à quatre labels, politique noble et ConfigMap absents) ; dry-run serveur ;
#                   ConfigMap posé et relu (sha256 de la clé égal au lot), politique posée et valide ; invariants dans le cluster
#   noble_temoins   (accord) trois pods runc (outils-prefetch) aux labels prefetch-deb + pipelineTask prefetch-noble, prefetch-deb seul,
#                   aucun ; lot monté depuis le ConfigMap ; snapshot.ubuntu.com en 443 (TLS vérifié par le lot) et en 80, sans suivre
#                   de redirection ; DNS attendu 6 fois au plus ; un échec DNS s'écrit « non résolu », jamais « refusé »
#   noble_retirer   (accord) politique noble puis ConfigMap supprimés ; invariants rpm et M1b
#   rejeu           pose aussi la politique noble (pas le ConfigMap : le lot vient d'un cache perdu par un rejeu, écart au prix annoncé)
#
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- poc/bricks/08c-durcissement/sortie-builds.sh <étape>…   (journal : resultats/sortie-<étape>.log)
set -euo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
b08=$here/../08-trust-plane
. "$b08/commun.sh"
REGLE=$here/politiques/cilium-sortie/builds-sans-internet.yaml
REGLE_DEB=$here/politiques/cilium-sortie/prefetch-deb-sortie.yaml
REGLE_RPM=$here/../05-rpm-mock/politiques/prefetch-rpm-sortie.yaml
POL_M3=$here/../05-rpm-mock/politiques/construction-rpm-sans-sortie.yaml   # posée par s1.sh m3_reseau (17/11/2026)
REGLE_M1B_P=$here/../05-rpm-mock/politiques/prefetch-racine-rpm-sortie.yaml
POL_M1B_C=$here/../05-rpm-mock/politiques/construction-racine-rpm-sans-sortie.yaml
REGLE_NOBLE=$here/../16-matrice-complete/ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml   # ajoutée le 18/12/2026 (16, noble)
LOT_NOBLE=$HOME/.cache/supply-chain-poc/16/u24-ca/lot/ca-certificates.crt   # bâti par 16/u24-t.sh lot (cache, hors de git)
LOT_NOBLE_LOG=$here/../16-matrice-complete/resultats/u24-t-lot.log
CM_NOBLE=ca-snapshot-ubuntu
IMAGE=$REG/plateforme/outils-prefetch@sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc   # prefetch.sh (03)
LIMITES='{"cpu": "500m", "memory": "256Mi"}'
T=$W/sortie-builds
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
politiques() { { kubectl get networkpolicy -n builds -o json </dev/null; kubectl get ciliumnetworkpolicy -n builds -o json </dev/null; } \
  | jq -s '{items: ([.[].items[]])}' > "$T/politiques.json"; }
sel() { jq -r -L "$b08" "include \"selecteurs\"; $1" "$T/politiques.json"; }   # filtre jq sur les politiques de builds
DEPOT_POL=("$b08/politique/construction-sans-sortie.yaml" "$b08/politique/prefetch-sortie.yaml" "$REGLE" "$REGLE_DEB" "$REGLE_RPM"
  "$POL_M3" "$REGLE_M1B_P" "$POL_M1B_C" "$REGLE_NOBLE")   # trois ajoutées le 19/11/2026 (M1b de la 05), la dernière le 18/12/2026 (16)
politiques_depot() { # mêmes politiques, lues dans le dépôt : YAML vers JSON par le moteur de gabarits de Helm (helm template, hors ligne,
  # comme audit_json de durcissement.sh), sans lecture du cluster. Inventaire du cluster relevé à 13:55 UTC (sortie-appliquer.log) :
  # construction-sans-sortie, prefetch-sortie, builds-sans-internet
  local f i=0
  rm -rf -- "${T:?}/c"; mkdir -p "$T/c/templates"
  printf 'apiVersion: v2\nname: c\nversion: 0.0.1\n' > "$T/c/Chart.yaml"
  for f in "${DEPOT_POL[@]}"; do i=$((i + 1)); cp "$f" "$T/c/p$i.yaml"; done
  # shellcheck disable=SC2016
  printf '%s\n' '{{ range $p, $_ := .Files.Glob "p*.yaml" }}{{ ($.Files.Get $p | fromYaml) | toJson }}' '{{ end }}' > "$T/c/templates/p.yaml"
  helm template c "$T/c" | sed -n '/^{/p' | jq -s '{items: .}' > "$T/politiques.json"
  attendu "politiques lues dans le dépôt (kind et namespace builds)" "$(jq '[.items[] | select(.kind and .metadata.namespace == "builds")] | length' "$T/politiques.json")" "${#DEPOT_POL[@]}"
}

invariants() { # [source : politiques (cluster, par défaut) | politiques_depot]
  "${1:-politiques}"
  echo "politiques de builds : $(sel '[.items[] | nom] | join(", ")')"
  attendu "politiques qui sélectionnent un pod de prefetch-gomod" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "prefetch-gomod"})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy prefetch-sortie"
  attendu "politiques qui autorisent du trafic à un pod de construire-image" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "construire-image"}) and autorise) | nom] | join(", ")')" ""
  # toute politique qui autorise une sortie par CIDR : ses matchLabels (seul sélecteur employé par ces règles) ne doivent pas être
  # retenus par une politique de refus de builds ; sinon le refus l'emporte sans bruit (deny.rst)
  attendu "politiques à sortie CIDR dont les pods seraient aussi sous un refus" "$(sel "$SOUS_REFUS")" ""
  attendu "labels exclus d'un refus sans politique de sortie dédiée" "$(sel "$EXCLUS_SANS_SORTIE")" ""
}
# Ajouté le 10/11/2026 à 14:27 UTC (relecture du conseiller ; heure corrigée à 14:28 UTC, avant tout push : la ligne portait 14:28) : un label exclu d'un refus (NotIn) que ne sélectionne aucune politique à
# règles egress et refus par défaut en sortie aurait tout Internet sans bruit (cas : builds-sans-internet du dépôt posé seul, sans
# prefetch-deb-sortie). enableDefaultDeny.egress absent vaut vrai dans Cilium dès qu'une règle egress existe ; seul false l'écarte.
EXCLUS_SANS_SORTIE='. as $tout | [.items[] | select((.spec.egressDeny // []) | length > 0) | (selecteur.matchExpressions // [])[]
  | select(.operator == "NotIn") | .key as $k | .values[] | {($k): .}] | unique | [.[] | . as $l
  | select(any($tout.items[]; ((.spec.egress // []) | length > 0) and .spec.enableDefaultDeny.egress != false and selectionne($l)) | not)
  | to_entries[0] | "\(.key)=\(.value)"] | join(", ")'
SOUS_REFUS='. as $tout | [.items[] | select(sortie_cidr) | (selecteur.matchLabels // {}) as $l | nom as $n
  | select(any($tout.items[]; ((.spec.egressDeny // []) | length > 0) and selectionne($l))) | $n] | join(", ")'
invariants_deb() { # source : politiques | politiques_depot
  invariants "$1"
  attendu "politiques qui sélectionnent un pod de prefetch-deb" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "prefetch-deb"})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy prefetch-deb-sortie"
  attendu "politiques qui sélectionnent un pod de builds sans label" \
    "$(sel '[.items[] | select(selectionne({})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy builds-sans-internet"
}
invariants_rpm() { # source : politiques | politiques_depot
  invariants_deb "$1"
  attendu "politiques qui sélectionnent un pod de prefetch-rpm" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "prefetch-rpm"})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy prefetch-rpm-sortie"
}
invariants_m1b_p() { # sur les politiques déjà relues : le prefetch de M1b n'a que sa sortie dédiée
  attendu "politiques qui sélectionnent un pod de prefetch-racine-rpm" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "prefetch-racine-rpm"})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy prefetch-racine-rpm-sortie"
}
invariants_m1b_c() { # sur les politiques déjà relues : la construction de M1b n'a ni entrée ni sortie
  attendu "politiques qui sélectionnent un pod de construire-racine-rpm" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "construire-racine-rpm"})) | nom] | sort | join(", ")')" \
    "CiliumNetworkPolicy builds-sans-internet, NetworkPolicy construction-racine-rpm-sans-sortie"
  attendu "politiques qui autorisent du trafic à un pod de construire-racine-rpm" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "construire-racine-rpm"}) and autorise) | nom] | join(", ")')" ""
  attendu "types des NetworkPolicy qui sélectionnent un pod de construire-racine-rpm" \
    "$(sel '[.items[] | select(.kind == "NetworkPolicy" and selectionne({"tekton.dev/task": "construire-racine-rpm"})) | (.spec.policyTypes | sort | join("+"))] | join(", ")')" "Egress+Ingress"
}
NOBLE='{"tekton.dev/task": "prefetch-deb", "tekton.dev/pipelineTask": "prefetch-noble"}'
invariants_noble() { # sur les politiques déjà relues : le prefetch de noble a la sortie du deb plus la sienne ; nul autre n'a la sienne
  attendu "politiques qui sélectionnent un pod de prefetch-deb de noble" \
    "$(sel "[.items[] | select(selectionne($NOBLE)) | nom] | sort | join(\", \")")" \
    "CiliumNetworkPolicy prefetch-deb-noble-sortie, CiliumNetworkPolicy prefetch-deb-sortie"
  attendu "politiques qui sélectionnent un pod de prefetch-deb de bookworm (pipelineTask prefetch)" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "prefetch-deb", "tekton.dev/pipelineTask": "prefetch"})) | nom] | sort | join(", ")')" \
    "CiliumNetworkPolicy prefetch-deb-sortie"
  attendu "politiques qui sélectionnent un pod au seul pipelineTask prefetch-noble" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/pipelineTask": "prefetch-noble"})) | nom] | sort | join(", ")')" \
    "CiliumNetworkPolicy builds-sans-internet"
}
valide() { # nom de CiliumNetworkPolicy de builds : condition Valid à True, attendue jusqu'à 60 s
  for _ in $(seq 30); do [ "$(kubectl get cnp -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Valid")].status}' </dev/null 2>/dev/null)" = True ] && break; sleep 2; done
  attendu "$1 valide pour Cilium" "$(kubectl get cnp -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Valid")].status}' </dev/null)" True
}
notin() { kubectl get cnp -n builds builds-sans-internet -o json </dev/null | jq -c '.spec.endpointSelector.matchExpressions[0].values'; }

DESTINATIONS='import socket, ssl, subprocess, urllib.request
ctx = ssl.create_default_context()
poc = ssl.create_default_context(cafile="/etc/ca-poc/ca.crt")
for nom in ["snapshot.debian.org", "dl.rockylinux.org", "sc-stockage.poc.test"]:
    try: print(f"DNS {nom} : résolu ({socket.getaddrinfo(nom, None)[0][4][0]})")
    except Exception as e: print(f"DNS {nom} : échec ({type(e).__name__})")
for nom, url, c in [("snapshot.debian.org en 80", "http://snapshot.debian.org/archive/debian/20261105T000000Z/dists/trixie/InRelease", None),
                    ("proxy.golang.org en 443", "https://proxy.golang.org/github.com/go-chi/chi/v5/@v/list", ctx),
                    ("dl.rockylinux.org en 443", "https://dl.rockylinux.org/vault/rocky/9.7/BaseOS/x86_64/os/repodata/repomd.xml", ctx),
                    ("dl.rockylinux.org en 80", "http://dl.rockylinux.org/vault/rocky/9.7/BaseOS/x86_64/os/repodata/repomd.xml", None),
                    ("API de RKE2", "https://192.168.161.11:6443/version", ssl._create_unverified_context()),
                    ("Zot", "https://sc-stockage.poc.test:5000/v2/", poc)]:
    try:
        r = urllib.request.urlopen(url, timeout=8, context=c) if c else urllib.request.urlopen(url, timeout=8)
        print(f"{nom} : joint (HTTP {r.status})")
    except urllib.error.HTTPError as e:
        print(f"{nom} : joint (HTTP {e.code})")
    except Exception as e:
        print(f"{nom} : refusé ({type(e).__name__})")
# Corrigé le 10/11/2026 à 14:35 UTC : TimeoutExpired n'\''était pas rattrapé (témoin prefetch-deb de deb_temoins, 14:29 UTC : code 1,
# pod laissé en place) ; un délai dépassé est un refus, comme pour les autres destinations
try:
    g = subprocess.run(["git", "-c", "http.sslCAInfo=/etc/ca-poc/ca.crt", "ls-remote", "https://sc-stockage.poc.test:3000/workspace/sample-app.git", "HEAD"],
                       capture_output=True, text=True, timeout=30)
    print("Forgejo : " + ("joint" if g.returncode == 0 else "refusé"))
except subprocess.TimeoutExpired:
    print("Forgejo : refusé (TimeoutExpired)")'

TEMOINS=("sans-label -" "prefetch prefetch-gomod" "construire construire-image")
temoins() { # libellé : un pod par entrée de TEMOINS (nom label), une ligne par destination
  local n l p
  for p in "${TEMOINS[@]}"; do
    n=sortie-${p%% *}; l=${p#* }
    jq -n --arg n "$n" --arg l "$l" --arg i "$IMAGE" --argjson r "$LIMITES" '{apiVersion: "v1", kind: "Pod",
      metadata: ({name: $n, namespace: "builds"} + (if $l == "-" then {} else {labels: {"tekton.dev/task": $l}} end)),
      spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
        tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532, seccompProfile: {type: "RuntimeDefault"}},
        volumes: [{name: "ca", configMap: {name: "ca-poc"}}],
        containers: [{name: "sonde", image: $i, command: ["sleep", "600"], resources: {requests: $r, limits: $r},
          securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}},
          volumeMounts: [{name: "ca", mountPath: "/etc/ca-poc", readOnly: true}]}]}}' > "$T/$n.json"
    kubectl delete pod -n builds "$n" --ignore-not-found --wait=true </dev/null >/dev/null
    kubectl create -f "$T/$n.json" </dev/null >/dev/null
    kubectl wait -n builds "pod/$n" --for=condition=Ready --timeout=180s </dev/null >/dev/null
    echo "### $n (label tekton.dev/task : $l)"
    kubectl exec -i -n builds "$n" -- python3 - <<<"$DESTINATIONS" 2>&1 | sed 's/^/     /' | tee "$T/$1-$n.txt"
    kubectl delete pod -n builds "$n" --wait=false </dev/null >/dev/null
  done
}

etape_prealables() {
  kubectl -n kube-system get ds cilium -o jsonpath='{.spec.template.spec.containers[0].image}' </dev/null | sed 's/^/agents Cilium : /'; echo
  kubectl -n kube-system get cm cilium-config -o json </dev/null \
    | jq -r '.data | "enable-ipv6 : \(.["enable-ipv6"] // "absent") ; policy-cidr-match-mode : \(.["policy-cidr-match-mode"] // "absent") ; enable-policy : \(.["enable-policy"] // "absent")"'
  echo "## invariants avant la règle (l'invariant à sortie CIDR est vide tant qu'aucun refus n'existe)"
  invariants
  kubectl get ciliumnetworkpolicy -n builds builds-sans-internet </dev/null >/dev/null 2>&1 && { echo "KO   règle déjà posée" >&2; exit 1; } || echo "OK   règle builds-sans-internet absente"
}
etape_avant() { temoins avant; }
etape_appliquer() {
  kubectl apply -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  for _ in $(seq 30); do [ "$(kubectl get cnp -n builds builds-sans-internet -o jsonpath='{.status.conditions[?(@.type=="Valid")].status}' </dev/null 2>/dev/null)" = True ] && break; sleep 2; done
  attendu "règle valide pour Cilium" "$(kubectl get cnp -n builds builds-sans-internet -o jsonpath='{.status.conditions[?(@.type=="Valid")].status}' </dev/null)" True
  invariants
}
etape_apres() { temoins apres; }
preuves() { # étape de ../08-trust-plane/preuves.sh ; JOURNAL de preuves.sh (lancer "${JOURNAL:-preuves}") : journal écrit sous un
  # nom neuf dans la 08, puis archivé ici, sans toucher aux journaux de la 08. Corrigé le 10/11/2026 : le premier passage de test6
  # sauvait et remettait le journal de la 08, et n'avait pas T6_FERMES (voir sortie-predictions.md)
  local j=$b08/resultats/sortie-tmp-$1.log rc=0
  rm -f "$j"
  JOURNAL=sortie-tmp "$b08/preuves.sh" "$1" > /dev/null 2>&1 || rc=$?
  grep -i -v -E 'jeton|token' "$j" > "$R/sortie-$1-preuves.log"; rm -f "$j"
  grep -E '^(OK|KO)|durée du PipelineRun|builds-sans-internet|témoin de capture' "$R/sortie-$1-preuves.log"
  attendu "preuves.sh $1, code de sortie" "$rc" 0
}
etape_bout_en_bout() { preuves construction_durcie; }
# T6_FERMES : obligatoire sous le pare-feu d'hôte de H4 (Supervisor et Etcd fermés à tout pod), comme en H5
# (mesures-reelles-predictions.md, invocation du 07/11/2026 ; H6 retirée depuis)
etape_test6() { T6_FERMES="Supervisor Etcd" preuves test6; }
etape_retirer() {
  kubectl delete -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  temoins retrait
}

etape_deb_sec() {
  echo "## invariants sur les politiques du dépôt (aucune lecture du cluster)"
  invariants_deb politiques_depot
  echo "## contre-épreuve : NotIn sans prefetch-deb, l'invariant de sortie CIDR doit signaler prefetch-deb-sortie"
  jq '(.items[] | select(.metadata.name == "builds-sans-internet") | .spec.endpointSelector.matchExpressions[0].values) -= ["prefetch-deb"]' \
    "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques à sortie CIDR sous un refus, NotIn sans prefetch-deb" "$(sel "$SOUS_REFUS")" "CiliumNetworkPolicy prefetch-deb-sortie"
  echo "## contre-épreuve : builds-sans-internet du dépôt sans prefetch-deb-sortie, l'invariant des labels exclus doit signaler prefetch-deb"
  politiques_depot
  jq '.items |= map(select(.metadata.name != "prefetch-deb-sortie"))' "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "labels exclus d'un refus sans politique de sortie dédiée, sans prefetch-deb-sortie" "$(sel "$EXCLUS_SANS_SORTIE")" "tekton.dev/task=prefetch-deb"
}
etape_deb_appliquer() {
  attendu "NotIn de builds-sans-internet avant" "$(notin)" '["prefetch-gomod"]'
  kubectl get cnp -n builds prefetch-deb-sortie </dev/null >/dev/null 2>&1 && { echo "KO   prefetch-deb-sortie déjà posée" >&2; exit 1; } || echo "OK   prefetch-deb-sortie absente"
  kubectl apply -f "$REGLE_DEB" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-deb-sortie
  kubectl apply -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  valide builds-sans-internet
  attendu "NotIn de builds-sans-internet après" "$(notin)" '["prefetch-gomod","prefetch-deb"]'
  invariants_deb politiques
}
etape_deb_temoins() { TEMOINS+=("deb prefetch-deb"); temoins deb; }
etape_deb_retirer() {
  kubectl patch cnp -n builds builds-sans-internet --type=json </dev/null -p '[{"op": "test", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod", "prefetch-deb"]}, {"op": "replace", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod"]}]' | sed 's/^/kubectl : /'
  attendu "NotIn de builds-sans-internet" "$(notin)" '["prefetch-gomod"]'
  kubectl delete -f "$REGLE_DEB" </dev/null | sed 's/^/kubectl : /'
  invariants
}

etape_rpm_sec() {
  echo "## invariants sur les politiques du dépôt (aucune lecture du cluster)"
  invariants_rpm politiques_depot
  echo "## contre-épreuve : NotIn sans prefetch-rpm, l'invariant de sortie CIDR doit signaler prefetch-rpm-sortie"
  jq '(.items[] | select(.metadata.name == "builds-sans-internet") | .spec.endpointSelector.matchExpressions[0].values) -= ["prefetch-rpm"]' \
    "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques à sortie CIDR sous un refus, NotIn sans prefetch-rpm" "$(sel "$SOUS_REFUS")" "CiliumNetworkPolicy prefetch-rpm-sortie"
  echo "## contre-épreuve : builds-sans-internet du dépôt sans prefetch-rpm-sortie, l'invariant des labels exclus doit signaler prefetch-rpm"
  politiques_depot
  jq '.items |= map(select(.metadata.name != "prefetch-rpm-sortie"))' "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "labels exclus d'un refus sans politique de sortie dédiée, sans prefetch-rpm-sortie" "$(sel "$EXCLUS_SANS_SORTIE")" "tekton.dev/task=prefetch-rpm"
}
etape_rpm_appliquer() {
  attendu "NotIn de builds-sans-internet avant" "$(notin)" '["prefetch-gomod","prefetch-deb"]'
  kubectl get cnp -n builds prefetch-rpm-sortie </dev/null >/dev/null 2>&1 && { echo "KO   prefetch-rpm-sortie déjà posée" >&2; exit 1; } || echo "OK   prefetch-rpm-sortie absente"
  kubectl apply -f "$REGLE_RPM" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-rpm-sortie
  kubectl apply -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  valide builds-sans-internet
  attendu "NotIn de builds-sans-internet après" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm"]'
  invariants_rpm politiques
}
etape_rpm_temoins() { TEMOINS+=("deb prefetch-deb" "rpm prefetch-rpm"); temoins rpm; }
etape_rpm_retirer() {
  kubectl patch cnp -n builds builds-sans-internet --type=json </dev/null -p '[{"op": "test", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod", "prefetch-deb", "prefetch-rpm"]}, {"op": "replace", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod", "prefetch-deb"]}]' | sed 's/^/kubectl : /'
  attendu "NotIn de builds-sans-internet" "$(notin)" '["prefetch-gomod","prefetch-deb"]'
  kubectl delete -f "$REGLE_RPM" </dev/null | sed 's/^/kubectl : /'
  invariants_deb politiques
}

etape_m1b_sec() {
  echo "## invariants sur les politiques du dépôt (aucune lecture du cluster)"
  invariants_rpm politiques_depot
  invariants_m1b_p
  invariants_m1b_c
  echo "## contre-épreuve : NotIn sans prefetch-racine-rpm, l'invariant de sortie CIDR doit signaler prefetch-racine-rpm-sortie"
  jq '(.items[] | select(.metadata.name == "builds-sans-internet") | .spec.endpointSelector.matchExpressions[0].values) -= ["prefetch-racine-rpm"]' \
    "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques à sortie CIDR sous un refus, NotIn sans prefetch-racine-rpm" "$(sel "$SOUS_REFUS")" "CiliumNetworkPolicy prefetch-racine-rpm-sortie"
  echo "## contre-épreuve : sans prefetch-racine-rpm-sortie, l'invariant des labels exclus doit signaler prefetch-racine-rpm"
  politiques_depot
  jq '.items |= map(select(.metadata.name != "prefetch-racine-rpm-sortie"))' "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "labels exclus d'un refus sans politique de sortie dédiée, sans prefetch-racine-rpm-sortie" "$(sel "$EXCLUS_SANS_SORTIE")" "tekton.dev/task=prefetch-racine-rpm"
  echo "## contre-épreuve : sans construction-racine-rpm-sans-sortie, seul le refus des adresses publiques sélectionne la construction"
  politiques_depot
  jq '.items |= map(select(.metadata.name != "construction-racine-rpm-sans-sortie"))' "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques qui sélectionnent un pod de construire-racine-rpm, sans sa politique" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "construire-racine-rpm"})) | nom] | sort | join(", ")')" "CiliumNetworkPolicy builds-sans-internet"
  echo "## contre-épreuve : construction-racine-rpm-sans-sortie avec une règle de sortie, l'invariant d'autorisation doit la signaler"
  politiques_depot
  jq '(.items[] | select(.metadata.name == "construction-racine-rpm-sans-sortie") | .spec.egress) = [{}]' \
    "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques qui autorisent du trafic à un pod de construire-racine-rpm, règle ajoutée" \
    "$(sel '[.items[] | select(selectionne({"tekton.dev/task": "construire-racine-rpm"}) and autorise) | nom] | join(", ")')" "NetworkPolicy construction-racine-rpm-sans-sortie"
}
etape_m1b_sortie() {
  attendu "NotIn de builds-sans-internet avant" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm"]'
  kubectl get cnp -n builds prefetch-racine-rpm-sortie </dev/null >/dev/null 2>&1 && { echo "KO   prefetch-racine-rpm-sortie déjà posée" >&2; exit 1; } || echo "OK   prefetch-racine-rpm-sortie absente"
  kubectl apply --dry-run=server -f "$REGLE_M1B_P" </dev/null >/dev/null || { echo "KO   prefetch-racine-rpm-sortie refusée en dry-run serveur" >&2; exit 1; }
  kubectl apply --dry-run=server -f "$REGLE" </dev/null >/dev/null || { echo "KO   builds-sans-internet refusée en dry-run serveur" >&2; exit 1; }
  echo "OK   les deux politiques admises en dry-run serveur"
  kubectl apply -f "$REGLE_M1B_P" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-racine-rpm-sortie
  kubectl apply -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  valide builds-sans-internet
  attendu "NotIn de builds-sans-internet après" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm","prefetch-racine-rpm"]'
  invariants_rpm politiques
  invariants_m1b_p
}
etape_m1b_sans_sortie() {
  kubectl get netpol -n builds construction-racine-rpm-sans-sortie </dev/null >/dev/null 2>&1 && { echo "KO   construction-racine-rpm-sans-sortie déjà posée" >&2; exit 1; } || echo "OK   construction-racine-rpm-sans-sortie absente"
  kubectl apply --dry-run=server -f "$POL_M1B_C" </dev/null >/dev/null || { echo "KO   construction-racine-rpm-sans-sortie refusée en dry-run serveur" >&2; exit 1; }
  echo "OK   construction-racine-rpm-sans-sortie admise en dry-run serveur"
  kubectl apply -f "$POL_M1B_C" </dev/null | sed 's/^/kubectl : /'
  invariants_rpm politiques
  invariants_m1b_c
}
etape_m1b_temoins() { TEMOINS+=("deb prefetch-deb" "rpm prefetch-rpm" "racine-p prefetch-racine-rpm" "racine-c construire-racine-rpm"); temoins m1b; }
etape_m1b_retirer() {
  kubectl patch cnp -n builds builds-sans-internet --type=json </dev/null -p '[{"op": "test", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod", "prefetch-deb", "prefetch-rpm", "prefetch-racine-rpm"]}, {"op": "replace", "path": "/spec/endpointSelector/matchExpressions/0/values", "value": ["prefetch-gomod", "prefetch-deb", "prefetch-rpm"]}]' | sed 's/^/kubectl : /'
  attendu "NotIn de builds-sans-internet" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm"]'
  kubectl delete -f "$REGLE_M1B_P" </dev/null | sed 's/^/kubectl : /'
  kubectl delete --ignore-not-found -f "$POL_M1B_C" </dev/null | sed 's/^/kubectl : /'
  invariants_rpm politiques
}

etape_noble_sec() {
  echo "## lot du cache (bâti par 16/u24-t.sh lot)"
  attendu "sha256 du lot égal au journal de lot" "$(sha256sum < "$LOT_NOBLE" | cut -c1-64)" \
    "$(sed -nE 's/^OK   LOT-3 sha256 du fichier écrit : ([0-9a-f]{64})$/\1/p' "$LOT_NOBLE_LOG")"
  attendu "taille du lot sous la limite d'un ConfigMap (1 Mio)" "$([ "$(stat -c %s "$LOT_NOBLE")" -lt 1048576 ] && echo oui || echo non)" oui
  echo "## invariants sur les politiques du dépôt (aucune lecture du cluster)"
  invariants_rpm politiques_depot
  invariants_m1b_p
  invariants_m1b_c
  invariants_noble
  echo "## contre-épreuve : politique noble sans tekton.dev/task, un pod au seul pipelineTask serait retenu, et sous le refus"
  politiques_depot
  jq '(.items[] | select(.metadata.name == "prefetch-deb-noble-sortie") | .spec.endpointSelector.matchLabels) |= del(.["tekton.dev/task"])' \
    "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques à sortie CIDR sous un refus, politique noble sans tekton.dev/task" "$(sel "$SOUS_REFUS")" "CiliumNetworkPolicy prefetch-deb-noble-sortie"
  echo "## contre-épreuve : politique noble absente, le pod de noble n'a que la sortie du deb"
  politiques_depot
  jq '.items |= map(select(.metadata.name != "prefetch-deb-noble-sortie"))' "$T/politiques.json" > "$T/politiques.tmp" && mv "$T/politiques.tmp" "$T/politiques.json"
  attendu "politiques qui sélectionnent un pod de prefetch-deb de noble, sans sa politique" \
    "$(sel "[.items[] | select(selectionne($NOBLE)) | nom] | sort | join(\", \")")" "CiliumNetworkPolicy prefetch-deb-sortie"
}
etape_noble_etat() { # lecture seule : rien n'est posé
  kubectl -n kube-system get ds cilium -o jsonpath='{.spec.template.spec.containers[0].image}' </dev/null | sed 's/^/agents Cilium : /'; echo
  attendu "filtre d'identité de Cilium (clé labels de cilium-config)" \
    "$(kubectl -n kube-system get cm cilium-config -o json </dev/null | jq -r '.data.labels // "absent"')" absent
  attendu "NotIn de builds-sans-internet" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm","prefetch-racine-rpm"]'
  attendu "prefetch-deb-noble-sortie" "$(kubectl get cnp -n builds prefetch-deb-noble-sortie -o name </dev/null 2>/dev/null || echo absente)" absente
  attendu "$CM_NOBLE" "$(kubectl get configmap -n builds "$CM_NOBLE" -o name </dev/null 2>/dev/null || echo absent)" absent
  attendu "pods sortie-noble-* en place" "$(kubectl get pod -n builds -o name </dev/null | grep -c '^pod/sortie-noble-' || true)" 0
}
etape_noble_appliquer() {
  local h
  h=$(sed -nE 's/^OK   LOT-3 sha256 du fichier écrit : ([0-9a-f]{64})$/\1/p' "$LOT_NOBLE_LOG")
  attendu "sha256 du lot égal au journal de lot" "$(sha256sum < "$LOT_NOBLE" | cut -c1-64)" "$h"
  attendu "NotIn de builds-sans-internet avant" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm","prefetch-racine-rpm"]'
  kubectl get cnp -n builds prefetch-deb-noble-sortie </dev/null >/dev/null 2>&1 && { echo "KO   prefetch-deb-noble-sortie déjà posée" >&2; exit 1; } || echo "OK   prefetch-deb-noble-sortie absente"
  kubectl get configmap -n builds "$CM_NOBLE" </dev/null >/dev/null 2>&1 && { echo "KO   $CM_NOBLE déjà posé" >&2; exit 1; } || echo "OK   $CM_NOBLE absent"
  kubectl create configmap "$CM_NOBLE" -n builds --from-file=ca-certificates.crt="$LOT_NOBLE" --dry-run=client -o yaml > "$T/cm-noble.yaml"
  kubectl apply --server-side --dry-run=server -f "$T/cm-noble.yaml" </dev/null >/dev/null || { echo "KO   $CM_NOBLE refusé en dry-run serveur" >&2; exit 1; }
  kubectl apply --dry-run=server -f "$REGLE_NOBLE" </dev/null >/dev/null || { echo "KO   prefetch-deb-noble-sortie refusée en dry-run serveur" >&2; exit 1; }
  echo "OK   ConfigMap et politique admis en dry-run serveur"
  kubectl apply --server-side -f "$T/cm-noble.yaml" </dev/null | sed 's/^/kubectl : /'
  attendu "sha256 de la clé ca-certificates.crt relue" \
    "$(kubectl get configmap -n builds "$CM_NOBLE" -o json </dev/null | jq -j '.data["ca-certificates.crt"]' | sha256sum | cut -c1-64)" "$h"
  kubectl apply -f "$REGLE_NOBLE" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-deb-noble-sortie
  attendu "NotIn de builds-sans-internet après" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm","prefetch-racine-rpm"]'
  invariants_rpm politiques
  invariants_m1b_p
  invariants_m1b_c
  invariants_noble
}
DESTINATIONS_NOBLE='import hashlib, http.client, socket, ssl, time
print("lot monté : " + hashlib.sha256(open("/etc/ca-ubuntu/ca-certificates.crt", "rb").read()).hexdigest())
n = "snapshot.ubuntu.com"
for essai in range(1, 7):  # attente bornée du DNS (kube-dns seul) : 6 essais à 5 s d écart au plus
    try:
        a = socket.getaddrinfo(n, None)[0][4][0]; print(f"DNS {n} : résolu ({a}, essai {essai})"); break
    except socket.gaierror as e:
        if essai == 6: print(f"DNS {n} : échec ({type(e).__name__}, essai {essai})")
        else: time.sleep(5)
c = ssl.create_default_context(cafile="/etc/ca-ubuntu/ca-certificates.crt")
chemin = "/ubuntu/20261210T000000Z/dists/noble/InRelease"
for port, k in [(443, lambda: http.client.HTTPSConnection(n, 443, timeout=8, context=c)),
                (80, lambda: http.client.HTTPConnection(n, 80, timeout=8))]:
    try:
        h = k(); h.request("HEAD", chemin, headers={"User-Agent": "releve-sante-poc"}); r = h.getresponse()
        print(f"{port} : joint (HTTP {r.status})")
    except socket.gaierror as e:
        print(f"{port} : non résolu ({type(e).__name__})")
    except Exception as e:
        print(f"{port} : refusé ({type(e).__name__})")'
temoins_noble() { # trois pods : n° label-task label-pipelineTask (- : absent) ; lot monté depuis le ConfigMap ; aucune redirection suivie
  local p n lt lp f
  for p in "noble prefetch-deb prefetch-noble" "deb prefetch-deb -" "sans-label - -"; do
    read -r n lt lp <<< "$p"; n=sortie-noble-$n; f=$T/noble-$n.txt
    jq -n --arg n "$n" --arg lt "$lt" --arg lp "$lp" --arg i "$IMAGE" --arg cm "$CM_NOBLE" --argjson r "$LIMITES" '{apiVersion: "v1", kind: "Pod",
      metadata: {name: $n, namespace: "builds", labels: ((if $lt == "-" then {} else {"tekton.dev/task": $lt} end)
        + (if $lp == "-" then {} else {"tekton.dev/pipelineTask": $lp} end))},
      spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
        tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, runAsGroup: 65532, seccompProfile: {type: "RuntimeDefault"}},
        volumes: [{name: "ca", configMap: {name: $cm}}],
        containers: [{name: "sonde", image: $i, command: ["sleep", "600"], resources: {requests: $r, limits: $r},
          securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}},
          volumeMounts: [{name: "ca", mountPath: "/etc/ca-ubuntu", readOnly: true}]}]}}' > "$T/$n.json"
    kubectl delete pod -n builds "$n" --ignore-not-found --wait=true </dev/null >/dev/null
    kubectl create -f "$T/$n.json" </dev/null >/dev/null
    kubectl wait -n builds "pod/$n" --for=condition=Ready --timeout=180s </dev/null >/dev/null \
      || { kubectl delete pod -n builds "$n" --ignore-not-found --wait=false </dev/null >/dev/null; echo "KO   $n pas prêt sous 180 s, supprimé" >&2; exit 1; }
    echo "### $n (tekton.dev/task : $lt ; tekton.dev/pipelineTask : $lp)"
    kubectl exec -i -n builds "$n" -- python3 - <<<"$DESTINATIONS_NOBLE" 2>&1 | sed 's/^/     /' | tee "$f"
    kubectl delete pod -n builds "$n" --wait=false </dev/null >/dev/null
  done
}
etape_noble_temoins() {
  local h
  h=$(sed -nE 's/^OK   LOT-3 sha256 du fichier écrit : ([0-9a-f]{64})$/\1/p' "$LOT_NOBLE_LOG")
  temoins_noble
  r() { sed -nE "s/^     $2 : (joint|refusé).*/\1/p" "$T/noble-sortie-noble-$1.txt" | head -1; }
  attendu "noble : DNS résolu" "$(sed -nE 's/^     DNS snapshot.ubuntu.com : (résolu|échec).*/\1/p' "$T/noble-sortie-noble-noble.txt")" résolu
  attendu "noble : lot monté" "$(sed -nE 's/^     lot monté : ([0-9a-f]{64})$/\1/p' "$T/noble-sortie-noble-noble.txt")" "$h"
  attendu "noble : 443 (HTTP 200 attendu)" "$(sed -nE 's/^     443 : (.*)$/\1/p' "$T/noble-sortie-noble-noble.txt")" "joint (HTTP 200)"
  attendu "noble : 80 (HTTP 301 attendu)" "$(sed -nE 's/^     80 : (.*)$/\1/p' "$T/noble-sortie-noble-noble.txt")" "joint (HTTP 301)"
  attendu "prefetch-deb seul : DNS résolu (sinon le refus en 443 ne prouve rien)" "$(sed -nE 's/^     DNS snapshot.ubuntu.com : (résolu|échec).*/\1/p' "$T/noble-sortie-noble-deb.txt")" résolu
  attendu "prefetch-deb seul : 443" "$(r deb 443)" refusé
  attendu "prefetch-deb seul : 80 (HTTP 301 attendu)" "$(sed -nE 's/^     80 : (.*)$/\1/p' "$T/noble-sortie-noble-deb.txt")" "joint (HTTP 301)"
  attendu "sans label : DNS résolu (sinon les refus ne prouvent rien)" "$(sed -nE 's/^     DNS snapshot.ubuntu.com : (résolu|échec).*/\1/p' "$T/noble-sortie-noble-sans-label.txt")" résolu
  attendu "sans label : 443" "$(r sans-label 443)" refusé
  attendu "sans label : 80" "$(r sans-label 80)" refusé
}
etape_noble_retirer() {
  kubectl delete --ignore-not-found -f "$REGLE_NOBLE" </dev/null | sed 's/^/kubectl : /'
  kubectl delete configmap -n builds "$CM_NOBLE" --ignore-not-found </dev/null | sed 's/^/kubectl : /'
  invariants_rpm politiques
  invariants_m1b_p
  invariants_m1b_c
}

etape_rejeu() {
  kubectl apply -f "$REGLE_DEB" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-deb-sortie
  kubectl apply -f "$REGLE_RPM" </dev/null | sed 's/^/kubectl : /'
  valide prefetch-rpm-sortie
  kubectl apply -f "$REGLE_M1B_P" </dev/null | sed 's/^/kubectl : /'   # ajouté le 19/11/2026 (M1b de la 05)
  valide prefetch-racine-rpm-sortie
  kubectl apply -f "$REGLE" </dev/null | sed 's/^/kubectl : /'
  valide builds-sans-internet
  kubectl apply -f "$POL_M1B_C" </dev/null | sed 's/^/kubectl : /'   # ajouté le 19/11/2026 (M1b de la 05)
  kubectl apply -f "$REGLE_NOBLE" </dev/null | sed 's/^/kubectl : /'   # ajouté le 18/12/2026 (16, noble ; le ConfigMap n'y est pas)
  valide prefetch-deb-noble-sortie
  attendu "NotIn de builds-sans-internet" "$(notin)" '["prefetch-gomod","prefetch-deb","prefetch-rpm","prefetch-racine-rpm"]'
  invariants_rpm politiques
  invariants_m1b_p
  invariants_m1b_c
  invariants_noble
}
lancer sortie "08c sortie de builds" "$@"
