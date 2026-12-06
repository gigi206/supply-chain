#!/usr/bin/env bash
# Chantier d'auto-amorçage, C6 : fermeture deb de sample-app rejouée une fois par la pipeline signée en C3 (prédictions C6-1 à
# C6-21 : c6-predictions.md, commitées avant la question ; accord « Lancer C6 (Reco.) », 2026-12-06T19:46:07Z).
#   sec        hôte seul : valeurs lues dans les fichiers, fichier signé (sha256 de C3-9, tkn pipeline verify), épingles par nom de
#              tâche, témoin dans un Zot jetable local (127.0.0.1:5078), PipelineRun rendu par pr_json de 07d/fermeture-go.sh
#              (extrait tel quel) et comparé au rendu de la 07d. Aucun appel au cluster ni au vrai Zot.
#   fermeture  ACCORD='…' : lectures avant (Zot anonyme, cosign, Grafana), dry-run serveur, create du PipelineRun
#              c6-16-fermeture-1, attente, lectures get et logs, lectures après. Aucun delete, aucun Event lu.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c6-fermeture.sh <étape>
#   (journal : c6-fermeture-<étape>.log)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # poussées de bundles (rejeu-bloc.sh, ligne 61), comme en C2 et C3
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, signe
B=$h/../..
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
T=$HOME/.cache/supply-chain-poc/16/c6
ZJ=127.0.0.1:5078
ZJPID=""
NS=builds
PR=c6-16-fermeture-1
SIGNEE=$h/pipelines/prefetch-deb-sample-app.signee.yaml
FG=$B/07d-deb-go126/fermeture-go.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
DEPOT=builds/fermetures/sample-app-deb
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PUB=$P/taches.pub
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
une() { # libellé fichier motif-sed : valeur unique extraite, arrêt sinon
  local v; v=$(sed -n "$3" "$2")
  attendu "$1 : une seule valeur" "$(grep -c . <<< "$v")" 1 >&2   # sur stderr : la sortie standard est la valeur
  printf '%s' "$v"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  echo "## valeurs lues dans les fichiers"
  PIPE_NEUVE=$(une "bundle de la pipeline (c3-pipelines-bundles.log)" "$h/c3-pipelines-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb-sample-app : //p')
  PD_NEUVE=$(une "bundle de prefetch-deb (c2-taches-bundles.log)" "$h/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  FERM=$(une "fermeture attendue (FERMETURE_ATTENDUE de rejeu-bloc.sh)" "$RB" 's/^FERMETURE_ATTENDUE=\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PIPE07D=$REG/tekton/pipelines/prefetch-deb-sample-app@$(une "ancienne pipeline (PIPE_FERMETURE de rejeu-bloc.sh)" "$RB" 's/^PIPE_FERMETURE=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PD_ANCIEN=$(une "ancienne prefetch-deb (PD de fermeture-go.sh)" "$FG" 's/^PD=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PF=$(une "publier-fermeture (PF de fermeture-go.sh)" "$FG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  INREL=$(une "InRelease (fermeture-go.sh)" "$FG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  SHA_C3=$(une "sha256 du fichier signé (C3-9, c3-pipelines-signer.log)" "$h/c3-pipelines-signer.log" 's/^C3-9 prefetch-deb-sample-app : signée à .*, sha256 \([0-9a-f]\{64\}\)$/\1/p')
  GRAINE=$(une "graine (c2-taches-pods.log)" "$h/c2-taches-pods.log" 's/^  graine : //p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-fermeture.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  for v in PIPE_NEUVE PD_NEUVE FERM PIPE07D PD_ANCIEN PF INREL SHA_C3 GRAINE OUTILS_H AMORCE; do echo "  $v=${!v}"; done
  attendu "image de publier-fermeture épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$OUTILS_H")" 1
  attendu "amorce épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$AMORCE")" 1
}
rendu_pr() { # PipelineRun rendu par pr_json de fermeture-go.sh (extrait tel quel) ; C6-4
  local x
  python3 -I - "$FG" "$T/pr_json.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "pr_json extrait de fermeture-go.sh (lignes)" "$(grep -c . "$T/pr_json.sh")" 9
  for x in neuf:$PR:$PIPE_NEUVE ancien:s6-07d-fermeture-1:$PIPE07D; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "C6-4 chemins qui diffèrent entre le rendu de la 07d et celui de C6" "$(python3 -I - "$T/ancien/pr-s6-07d-fermeture-1.json" "$T/pr.json" <<'PY'
import json, sys
def plat(o, p=()):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, p + (k,))
    elif isinstance(o, list):
        for k, v in enumerate(o): yield from plat(v, p + (str(k),))
    else: yield '.'.join(p), o
a, b = (dict(plat(json.load(open(f)))) for f in sys.argv[1:3])
print(' '.join(sorted(k for k in a.keys() | b.keys() if a.get(k, None) != b.get(k, None))))
PY
)" "metadata.name spec.pipelineRef.params.0.value"
  attendu "C6-4 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $PIPE_NEUVE"
  echo "PipelineRun rendu : sha256 $(sha "$T/pr.json")"
}
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c6/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/c6/zot -delete; echo "Zot jetable arrêté et effacé"; }
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/c6 -delete; }

etape_sec() {
  valeurs
  echo "## C6-1 et C6-2 : fichier signé de C3"
  attendu "C6-1 sha256 du fichier signé = C3-9" "$(sha "$SIGNEE")" "$SHA_C3"
  tkn pipeline verify "$SIGNEE" -K "$PUB" > "$T/verif.out" 2>&1 && v=acceptée || v=refusée
  attendu "C6-1 signature vérifiée par la clé publique des tâches" "$v" acceptée
  attendu "C6-2 épingle de la tâche prefetch" "$(bref "$SIGNEE" prefetch)" "$PD_NEUVE"
  attendu "C6-2 épingle de la tâche publier (digest)" "$(bref "$SIGNEE" publier | sed 's/.*@//')" "$PF"
  attendu "C6-2 occurrences de l'ancienne prefetch-deb et de l'amorce" "$(grep -c -e "${PD_ANCIEN#sha256:}" -e "${AMORCE#*@sha256:}" "$SIGNEE" || true)" 0
  echo "## C6-3 : témoin dans un Zot jetable"
  zj_ouvrir
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/tekton/pipelines/prefetch-deb-sample-app:temoin" -f "$SIGNEE" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; exit 1; }
  attendu "C6-3 bundle du fichier signé (Zot jetable)" "$(DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/tekton/pipelines/prefetch-deb-sample-app:temoin")" "${PIPE_NEUVE#*@}"
  zj_fermer
  echo "## C6-4 : PipelineRun rendu"
  rendu_pr
  echo "sec : conforme ; aucun appel au cluster ni au vrai Zot"
}

# --- fermeture (accord) ---
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
couches() { # étiquette (att|sig) : couches du manifeste sha256-<h>.<étiquette>, 0 si absent
  local m
  if m=$(anon crane manifest "$REG_HOTE/$DEPOT:sha256-${FERM#sha256:}.$1" 2> "$T/crane.err"); then jq '.layers | length' <<< "$m"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo 0
  else echo "KO   .$1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé fichier : énoncés vérifiés (un JSON par ligne) ; nombre en sortie
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$DEPOT@$FERM" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$2"; grep -c . "$2"
  else : > "$2"; echo refusée; fi
}
anciennes() { # fichier d'énoncés : invocationId des provenances de PipelineRun qui citent l'ancienne prefetch-deb, triés
  jq -r --arg d "${PD_ANCIEN#sha256:}" 'select(any(.predicate.buildDefinition.resolvedDependencies[]?; .name == "pipeline"))
    | select(any(.predicate.buildDefinition.resolvedDependencies[]?; (.digest.sha256 // "") == $d)) | .predicate.runDetails.metadata.invocationId' "$1" | sort
}
referrers() { # bundles d'horodatage de la fermeture (referrers, anonyme)
  curl -fsS --noproxy '*' --max-time 30 --cacert "$CA" "https://$REG_HOTE/v2/horodatage/bundles/referrers/$FERM" 2> /dev/null \
    | jq -e '.manifests | if type == "array" then length else error("sans tableau") end' 2> /dev/null || echo illisible
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT\" [$(( $(date -u +%s) - DEBUT_FENETRE ))s]))"; }
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
controle_prov() { # mode(attendu|mesure) fichier-énoncé pipeline prefetch-deb image-de-prefetch « absents… » : C6-15 (sujet, tâches) et C6-16
  local m=$1 f=$2 v
  "$m" "C6-15 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$REG/$DEPOT@$FERM"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\(.metadata.labels["tekton.dev/task"] // ([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(",")))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches"
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "C6-15 tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "prefetch-deb publier-fermeture"
  "$m" "C6-15 publier-fermeture : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-fermeture|' "$T/taches" | cut -d'|' -f3)" "IMAGE_DIGEST=$FERM,IMAGE_URL=$REG/$DEPOT"
  "$m" "C6-15 prefetch-deb : bundle" "$(grep '^prefetch-deb|' "$T/taches" | cut -d'|' -f2)" "$4"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri) \(.digest | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  for v in "${3#*@sha256:}" "${4#*@sha256:}" "${5#*@sha256:}" "${PF#sha256:}" "${OUTILS_H#*@sha256:}" "$INREL"; do
    "$m" "C6-16 dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  "$m" "C6-16 image de prefetch citée sous son nom" "$(jq --arg u "oci://${5%@*}" '[.predicate.buildDefinition.resolvedDependencies[]? | select(.uri == $u)] | length > 0' "$f")" true
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in $6; do
    "$m" "C6-16 occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
  done
}
fin_pr() { # attend la fin (3600 s au plus) ; « statut|raison »
  local st=""
  for _ in $(seq 1800); do
    st=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)"'
}

etape_fermeture() {
  local a s0 old uid r t p tache img d n0 n1 prov au0 au1 ra0 ra1 hb0 hb1 c v
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs
  rendu_pr
  attendu "PipelineRun rendu identique à celui de sec" "$(sha "$T/pr.json")" "$(sed -n 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p' "$h/c6-fermeture-sec.log")"
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## avant (lectures)"
  attendu "C6-5 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  attendu "C6-5 fermeture servie (anonyme)" "$(present "$DEPOT@$FERM")" "$FERM"
  a=$(couches att); s0=$(couches sig)
  echo "couches avant : .att $a, .sig $s0"
  mesure "C6-6 couches .att avant (prédit)" "$a" 4
  attendu "C6-6 enveloppes vérifiées par la clé de Chains = couches .att" "$(enveloppes "$CLE_CHAINS" "$T/avant.json")" "$a"
  old=$(anciennes "$T/avant.json")
  mesure "C6-7 provenances de PipelineRun qui citent prefetch-deb@${PD_ANCIEN:7:8}" "$(grep -c . <<< "$old" || true)" 2
  hb0=$(referrers); au0=$(audit); ra0=$(ratio)
  echo "horodatage avant : $hb0 referrer(s) ; audit de Zot ($DEPOT, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hb0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu et positif" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) > 0 else "non")' "$ra0")" oui
  jq -nc --arg d "${PD_ANCIEN#sha256:}" 'first(inputs | select(any(.predicate.buildDefinition.resolvedDependencies[]?; .name == "pipeline"))
    | select(any(.predicate.buildDefinition.resolvedDependencies[]?; (.digest.sha256 // "") == $d)))' "$T/avant.json" > "$T/ancienne.json"
  echo "## témoin : contrôles C6-15 et C6-16 joués sur une provenance de C6-7, valeurs de la 07d (arrêt fermé)"
  controle_prov attendu "$T/ancienne.json" "$PIPE07D" "$REG/tekton/tasks/prefetch-deb@$PD_ANCIEN" "$AMORCE" "${GRAINE#*@sha256:} ${PD_NEUVE#*@sha256:} ${PIPE_NEUVE#*@sha256:}"
  echo "## C6-8 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "C6-8 dry-run serveur" "$r" admis
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($PIPE_NEUVE)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "C6-9 $PR réussi" "$r" "True|Succeeded"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "C6-9 durée sous 300 s ($d s)" "$([ "$d" -lt 300 ] && echo oui || echo non)" oui
  mesure "C6-10 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 2
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}')
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    tache=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json")
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.conditions[0].reason}')), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") », tekton.dev/task=$tache"
    echo "     image : $img"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$tache" || true
    grep -vE '^\s*$' "$T/log-$tache" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 8 | cut -c1-220 | sed 's/^/     /'
    mesure "C6-10 $tache : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|"
    echo "$p" >> "$T/pods"
    case $tache in
      prefetch-deb) mesure "C6-10 prefetch-deb : image de l'étape = graine" "$img" "$GRAINE"
        mesure "C6-11 uid et instantané" "$(grep -c 'uid=65532 .*instantané http://snapshot.debian.org/archive/debian/20261105T000000Z' "$T/log-$tache" || true)" 1
        mesure "C6-11 apt" "$(grep -o 'apt [0-9.]* (amd64)' "$T/log-$tache" | head -1)" "apt 3.0.3 (amd64)"
        mesure "C6-11 miroir" "$(grep -o 'miroir : [0-9]* paquets, [0-9]* octets' "$T/log-$tache" | head -1)" "miroir : 158 paquets, 144073816 octets" ;;
      publier-fermeture) mesure "C6-10 publier-fermeture : image de l'étape" "$img" "$OUTILS_H" ;;
      *) mesure "C6-10 étiquette tekton.dev/task attendue" "$tache" "prefetch-deb ou publier-fermeture" ;;
    esac
  done
  mesure "C6-10 pods de tâches lus (prefetch-deb et publier-fermeture)" "$(grep -c . "$T/pods" 2> /dev/null || true)" 2
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  mesure "C6-12 IMAGE_DIGEST = fermeture en service" "$d" "$FERM"
  mesure "C6-13 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do echo "TaskRun $t signé par Chains : $(signe taskrun "$t")"; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  for _ in $(seq 12); do [ "$(couches att)" -ge $((a + 2)) ] 2> /dev/null && break; sleep 5; done
  mesure "C6-14 couches .att" "$(couches att)" "$((a + 2))"
  n1=$(enveloppes "$CLE_CHAINS" "$T/apres.json")
  mesure "C6-14 enveloppes vérifiées par la clé de Chains" "$n1" "$((a + 2))"
  echo "couches .sig : $s0 → $(couches sig) (non prédit)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "C6-14 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "C6-15 predicateType, buildType, builder.id = ceux d'une provenance de C6-7" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/ancienne.json")"
    controle_prov mesure "$T/neuve.json" "$PIPE_NEUVE" "$PD_NEUVE" "$GRAINE" "${AMORCE#*@sha256:} ${PD_ANCIEN#sha256:} ${PIPE07D#*@sha256:}"
  fi
  mesure "C6-17 clé des tâches refusée" "$(enveloppes "$PUB" "$T/autre.json")" refusée
  mesure "C6-18 provenances de C6-7 toujours présentes" "$(sha256sum <<< "$(anciennes "$T/apres.json")" | cut -c1-16)" "$(sha256sum <<< "$old" | cut -c1-16)"
  echo "## C6-20 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hb1=$(referrers); [ "$hb1" != illisible ] && [ "$hb1" -ge $((hb0 + 2)) ] && break; sleep 15; done
  echo "horodatage : $hb0 → $hb1 referrer(s) à $(date -u +%TZ)"
  mesure "C6-20 bundles d'horodatage ajoutés" "$([ "$hb1" != illisible ] && echo $((hb1 - hb0)) || echo illisible)" 2
  echo "## C6-19 Grafana"
  while read -r p; do
    n0=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $n0 ligne(s)"
    mesure "C6-19 lignes du pod $p dans Loki" "$([ "$n0" != illisible ] && [ "$n0" -gt 0 ] && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "C6-19 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] && echo oui || echo non)" oui
  mesure "C6-19 hausse du disque sous 0,001" "$(python3 -I -c 'import sys; a, b = sys.argv[1:3]; print("oui" if float(b) - float(a) < 0.001 else "non")' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## C6-21 objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  echo "écarts : $ECARTS"
}

trap nettoyer EXIT
[ "$#" = 1 ] || { echo "usage : $0 sec|fermeture" >&2; exit 2; }
case $1 in sec|fermeture) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$h/c6-fermeture-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/c6 -delete
mkdir -p "$T"
{ trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# c6-fermeture.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$1"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
exit "${PIPESTATUS[0]}"
