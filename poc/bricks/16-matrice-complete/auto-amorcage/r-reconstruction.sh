#!/usr/bin/env bash
# Chantier d'auto-amorçage, R : graine reconstruite une fois par la pipeline builder-sbuild signée en C3 (prédictions R-1 à R-21 :
# r-predictions.md, commitées avant la question ; accord « Lancer R (Reco.) », 2026-12-06T20:29:04Z).
#   sec             hôte seul : valeurs lues dans les fichiers, fichier signé (sha256 de C3-9, tkn pipeline verify), épingles par
#                   nom de tâche, témoin dans un Zot jetable local (127.0.0.1:5078), PipelineRun rendu par pr_json de
#                   07d/pipeline-go.sh (extrait tel quel, sans purger_pr) et comparé au rendu de la 07d. Aucun appel au cluster.
#   reconstruction  ACCORD='…' : lectures avant (Zot anonyme, cosign, Grafana), témoin de provenance (arrêt fermé), dry-run
#                   serveur, create du PipelineRun r-16-builder-1, attente, lectures get et logs (imageID compris), lectures
#                   après. Aucun delete, aucun Event lu, aucun téléchargement de couche.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/r-reconstruction.sh <étape>
#   (journal : r-reconstruction-<étape>.log)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # poussées de bundles (rejeu-bloc.sh, ligne 61), comme en C2, C3 et C6
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, signe
B=$h/../..
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
T=$HOME/.cache/supply-chain-poc/16/r
ZJ=127.0.0.1:5078
ZJPID=""
NS=builds
PR=r-16-builder-1
SIGNEE=$h/pipelines/builder-sbuild.signee.yaml
PG=$B/07d-deb-go126/pipeline-go.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
BL=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/builder.log
VB=$h/v-banc-banc.log
DEPOT=builds/builders/sbuild-debian13
DEPOT_GRAINE=plateforme/graines/sbuild-debian13
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PUB=$P/taches.pub
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
borne() { # libellé valeur min max (entiers)
  if [ -n "$2" ] && [ "$2" -ge "$3" ] 2> /dev/null && [ "$2" -le "$4" ]; then echo "OK   $1 : $2 (entre $3 et $4)"
  else echo "ÉCART $1 : ${2:-absent} (attendu entre $3 et $4)"; ECARTS=$((ECARTS + 1)); fi
}
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
une() { # libellé fichier motif-sed : valeur unique extraite, arrêt sinon
  local v; v=$(sed -n "$3" "$2")
  attendu "$1 : une seule valeur" "$(grep -c . <<< "$v")" 1 >&2   # sur stderr : la sortie standard est la valeur
  printf '%s' "$v"
}
bl() { une "$1 (builder.log du rejeu)" "$BL" "s|^OK   $1 : \\(.*\\)\$|\\1|p"; }   # valeur attendue d'une ligne OK du rejeu
bornes() { une "$1 (bornes, builder.log du rejeu)" "$BL" "s|^OK   $1 : [0-9]* (entre \\([0-9]*\\) et \\([0-9]*\\))\$|\\1 \\2|p"; }
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  echo "## valeurs lues dans les fichiers"
  PIPE_NEUVE=$(une "bundle de la pipeline (c3-pipelines-bundles.log)" "$h/c3-pipelines-bundles.log" 's/^BUNDLE POUSSÉ builder-sbuild : //p')
  PD_NEUVE=$(une "bundle de prefetch-deb (c2-taches-bundles.log)" "$h/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ prefetch-deb : //p')
  CB_NEUVE=$(une "bundle de construire-builder (c2-taches-bundles.log)" "$h/c2-taches-bundles.log" 's/^BUNDLE POUSSÉ construire-builder : //p')
  PIPE07D=$REG/tekton/pipelines/builder-sbuild@$(une "ancienne pipeline (PIPE_BUILDER de rejeu-bloc.sh)" "$RB" 's/^PIPE_BUILDER=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PF_ANCIEN=$REG/tekton/tasks/prefetch-deb@$(une "ancienne prefetch-deb (PF de pipeline-go.sh)" "$PG" 's/^PF=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  CB_ANCIEN=$REG/tekton/tasks/construire-builder@$(une "ancienne construire-builder (CB de pipeline-go.sh)" "$PG" 's/^CB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PB=$REG/tekton/tasks/preparer-builder@$(une "preparer-builder (PB de pipeline-go.sh)" "$PG" 's/^PB=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  PU=$REG/tekton/tasks/publier-image@$(une "publier-image (PU de pipeline-go.sh)" "$PG" 's/^PU=.*@\(sha256:[0-9a-f]\{64\}\)$/\1/p')
  GO_ARCHIVE=$(une "archive Go (GO_ARCHIVE de pipeline-go.sh)" "$PG" 's/^GO_ARCHIVE=\$REG\/\([^ ]*@sha256:[0-9a-f]\{64\}\) .*/\1/p')
  INREL=$(une "InRelease (pipeline-go.sh)" "$PG" 's/^INRELEASE=\([0-9a-f]\{64\}\)$/\1/p')
  GD=$(une "graine attendue (E6 de builder.log du rejeu)" "$BL" 's/^OK   E6 digest publié : \(sha256:[0-9a-f]\{64\}\)$/\1/p')
  SHA_C3=$(une "sha256 du fichier signé (C3-9, c3-pipelines-signer.log)" "$h/c3-pipelines-signer.log" 's/^C3-9 builder-sbuild : signée à .*, sha256 \([0-9a-f]\{64\}\)$/\1/p')
  GRAINE=$(une "graine (c2-taches-pods.log)" "$h/c2-taches-pods.log" 's/^  graine : //p')
  OUTILS_H=$(yq '.spec.steps[0].image' "$here/politique/taches/publier-image.signee.yaml")
  AMORCE=$(yq '.spec.steps[0].image' "$B/06-deb-sbuild/builder/prefetch-deb.signee.yaml")
  E2=$(bl 'E2 archive tirée par preparer'); E3R=$(bl 'E3 mmdebstrap racine'); E3C=$(bl 'E3 chroot sans Go amont')
  E4=$(bl 'E4 chroot avec Go amont'); E5=$(bl 'E5 couche du chroot, configuration'); E7=$(bl 'E7 image.tar')
  E8A=$(bornes 'E8 tmpfs /w, Go amont ajouté au chroot (Mo)'); E8B=$(bornes 'E8 tmpfs /w, couche du chroot écrite (Mo)'); E8C=$(bornes 'E8 memory.peak (octets)')
  APT_V=$(une "apt de V (v-banc-banc.log)" "$VB" 's/.*; \(apt [0-9.]* (amd64)\) ;.*/\1/p')
  MIROIR=$(une "miroir du rejeu (builder.log)" "$BL" 's/.*\(miroir : [0-9]* paquets, [0-9]* octets\).*/\1/p')
  for v in PIPE_NEUVE PD_NEUVE CB_NEUVE PIPE07D PF_ANCIEN CB_ANCIEN PB PU GO_ARCHIVE INREL GD SHA_C3 GRAINE OUTILS_H AMORCE E2 E3R E3C E4 E5 E7 E8A E8B E8C APT_V MIROIR; do echo "  $v=${!v}"; done
  attendu "graine (C2) = digest attendu" "${GRAINE#*@}" "$GD"
  attendu "graine servie sous $DEPOT_GRAINE (C2)" "${GRAINE%@*}" "$REG/$DEPOT_GRAINE"
  attendu "image de publier-image épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$OUTILS_H")" 1
  attendu "amorce épinglée par digest" "$(grep -c '@sha256:[0-9a-f]\{64\}$' <<< "$AMORCE")" 1
}
rendu_pr() { # PipelineRun rendu par pr_json de pipeline-go.sh (extrait tel quel, sans purger_pr) ; R-4
  local x
  python3 -I - "$PG" "$T/pr_json.sh" <<'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "pr_json extrait de pipeline-go.sh (lignes)" "$(grep -c . "$T/pr_json.sh")" 10
  attendu "pr_json extrait : ni purger_pr ni kubectl" "$(grep -c -e purger_pr -e kubectl "$T/pr_json.sh" || true)" 0
  for x in neuf:$PR:$PIPE_NEUVE ancien:s5-07d-builder-1:$PIPE07D; do
    ( n=${x%%:*}; r=${x#*:}; T=$T/$n; mkdir -p "$T"; . "$T/../pr_json.sh"; echo "${r#*:}" > "$T/pipeline.ref"; pr_json "${r%%:*}" )
  done
  cp "$T/neuf/pr-$PR.json" "$T/pr.json"
  attendu "R-4 chemins qui diffèrent entre le rendu de la 07d et celui de R" "$(python3 -I - "$T/ancien/pr-s5-07d-builder-1.json" "$T/pr.json" <<'PY'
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
  attendu "R-4 bundle et nom du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $PIPE_NEUVE"
  attendu "R-4 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  echo "PipelineRun rendu : sha256 $(sha "$T/pr.json")"
}
zj_ouvrir() { # Zot jetable local, fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/r/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/r/zot -delete; echo "Zot jetable arrêté et effacé"; }
nettoyer() { [ -z "$ZJPID" ] || zj_fermer > /dev/null; [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/r -delete; }

etape_sec() {
  local v
  valeurs
  echo "## R-1 et R-2 : fichier signé de C3"
  attendu "R-1 sha256 du fichier signé = C3-9" "$(sha "$SIGNEE")" "$SHA_C3"
  tkn pipeline verify "$SIGNEE" -K "$PUB" > "$T/verif.out" 2>&1 && v=acceptée || v=refusée
  attendu "R-1 signature vérifiée par la clé publique des tâches" "$v" acceptée
  attendu "R-2 épingle de la tâche prefetch" "$(bref "$SIGNEE" prefetch)" "$PD_NEUVE"
  attendu "R-2 épingle de la tâche construire" "$(bref "$SIGNEE" construire)" "$CB_NEUVE"
  attendu "R-2 épingle de la tâche preparer" "$(bref "$SIGNEE" preparer)" "$PB"
  attendu "R-2 épingle de la tâche publier" "$(bref "$SIGNEE" publier)" "$PU"
  attendu "R-2 occurrences des anciennes références et de l'amorce" \
    "$(grep -c -e "${CB_ANCIEN#*@sha256:}" -e "${PF_ANCIEN#*@sha256:}" -e "${AMORCE#*@sha256:}" -e "${PIPE07D#*@sha256:}" "$SIGNEE" || true)" 0
  echo "## R-2 : fichiers signés des quatre tâches (C2, 07d, 08)"
  for x in "$h/taches/prefetch-deb.signee.yaml" "$h/taches/construire-builder.signee.yaml" "$B/07d-deb-go126/builder/preparer-builder.signee.yaml" "$here/politique/taches/publier-image.signee.yaml"; do
    attendu "R-2 ${x##*/} : occurrences des anciennes références et de l'amorce" \
      "$(grep -c -e "${CB_ANCIEN#*@sha256:}" -e "${PF_ANCIEN#*@sha256:}" -e "${AMORCE#*@sha256:}" -e "${PIPE07D#*@sha256:}" "$x" || true)" 0
  done
  for x in prefetch-deb construire-builder; do
    attendu "R-2 $x (C2) : image de chaque étape = graine" "$(yq '[.spec.steps[].image] | unique | join(" ")' "$h/taches/$x.signee.yaml")" "$GRAINE"
  done
  echo "## R-3 : témoin dans un Zot jetable"
  zj_ouvrir
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/tekton/pipelines/builder-sbuild:temoin" -f "$SIGNEE" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; exit 1; }
  attendu "R-3 bundle du fichier signé (Zot jetable)" "$(DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/tekton/pipelines/builder-sbuild:temoin")" "${PIPE_NEUVE#*@}"
  zj_fermer
  echo "## R-4 : PipelineRun rendu"
  rendu_pr
  echo "sec : conforme ; aucun appel au cluster ni au vrai Zot"
}

# --- reconstruction (accord) ---
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
couches() { # dépôt étiquette(att|sig) : couches du manifeste sha256-<h>.<étiquette> de la graine, 0 si absent
  local m
  if m=$(anon crane manifest "$REG_HOTE/$1:sha256-${GD#sha256:}.$2" 2> "$T/crane.err"); then jq '.layers | length' <<< "$m"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo 0
  else echo "KO   $1 .$2 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé fichier : énoncés vérifiés sous builds/builders (un JSON par ligne) ; nombre en sortie
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$DEPOT@$GD" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$2"; grep -c . "$2"
  else : > "$2"; echo refusée; fi
}
invocations() { jq -r '.predicate.runDetails.metadata.invocationId' "$1" | sort; }
referrers() { # bundles d'horodatage de la graine (referrers, anonyme)
  curl -fsS --noproxy '*' --max-time 30 --cacert "$CA" "https://$REG_HOTE/v2/horodatage/bundles/referrers/$GD" 2> /dev/null \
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
controle_prov() { # mode(attendu|mesure) fichier pipeline prefetch-deb construire-builder image nom-attendu « absents… » : R-14 (sujet, tâches) et R-15
  local m=$1 f=$2 v
  "$m" "R-14 sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$REG/$DEPOT@$GD"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\(.metadata.labels["tekton.dev/task"] // ([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(",")))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches"
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "R-14 tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "$(printf '%s\n' construire-builder prefetch-deb preparer-builder publier-image | sort | paste -sd' ')"
  "$m" "R-14 publier-image : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-image|' "$T/taches" | cut -d'|' -f3)" "IMAGE_DIGEST=$GD,IMAGE_URL=$REG/$DEPOT"
  "$m" "R-14 prefetch-deb : bundle" "$(grep '^prefetch-deb|' "$T/taches" | cut -d'|' -f2)" "$4"
  "$m" "R-14 construire-builder : bundle" "$(grep '^construire-builder|' "$T/taches" | cut -d'|' -f2)" "$5"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  for v in "${3#*@sha256:}" "${4#*@sha256:}" "${5#*@sha256:}" "${PB#*@sha256:}" "${PU#*@sha256:}" "${GO_ARCHIVE#*@sha256:}" "${OUTILS_H#*@sha256:}" "$INREL" "${6#*@sha256:}"; do
    "$m" "R-15 dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  v=$(jq -r --arg d "${6#*@sha256:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$f")
  echo "     nom(s) sous lesquels l'image des étapes (digest ${6#*@sha256:}) est citée : $v"
  if [ "$m" = mesure ]; then mesure "R-15 nom(s) de la graine = prédiction (confiance moyenne)" "$v" "$7"
  else attendu "R-7 image des étapes citée sous $7" "$([[ " $v " == *" $7 "* ]] && echo oui || echo non)" oui; fi
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null; } > "$T/texte"
  for v in $8; do
    "$m" "R-15 occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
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
val() { sed -n "$2" "$T/log-$1" | head -n 1; }   # tâche expression-sed : première valeur extraite du journal (expressions de pipeline-go.sh)

etape_reconstruction() {
  local a s0 g0 gs0 old uid r t p tache img d n0 au0 au1 ra0 ra1 hb0 hb1 c v x pa pb
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs
  rendu_pr
  attendu "PipelineRun rendu identique à celui de sec" "$(sha "$T/pr.json")" "$(sed -n 's/^PipelineRun rendu : sha256 \([0-9a-f]\{64\}\)$/\1/p' "$h/r-reconstruction-sec.log")"
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  DEBUT_FENETRE=$(( $(date -u +%s) - 300 ))
  echo "## avant (lectures)"
  attendu "R-5 $PR absent" "$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name)" ""
  attendu "R-5 graine servie sous $DEPOT (anonyme)" "$(present "$DEPOT@$GD")" "$GD"
  attendu "R-5 graine servie sous $DEPOT_GRAINE (anonyme)" "$(present "$DEPOT_GRAINE@$GD")" "$GD"
  a=$(couches "$DEPOT" att); s0=$(couches "$DEPOT" sig); g0=$(couches "$DEPOT_GRAINE" att); gs0=$(couches "$DEPOT_GRAINE" sig)
  echo "couches avant : $DEPOT .att $a, .sig $s0 ; $DEPOT_GRAINE .att $g0, .sig $gs0"
  mesure "R-6 couches .att avant sous $DEPOT (prédit)" "$a" 2
  attendu "R-6 enveloppes vérifiées par la clé de Chains = couches .att" "$(enveloppes "$CLE_CHAINS" "$T/avant.json")" "$a"
  old=$(invocations "$T/avant.json")
  hb0=$(referrers); au0=$(audit); ra0=$(ratio)
  echo "horodatage avant : $hb0 referrer(s) ; audit de Zot ($DEPOT, fenêtre depuis $(date -u -d @"$DEBUT_FENETRE" +%TZ)) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hb0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  attendu "disque_utilise_ratio lu et positif" "$(python3 -I -c 'import sys; print("oui" if float(sys.argv[1]) > 0 else "non")' "$ra0")" oui
  jq -c --arg d "${CB_ANCIEN#*@sha256:}" 'select(any(.predicate.buildDefinition.resolvedDependencies[]?; .name == "pipeline"))
    | select(any(.predicate.buildDefinition.resolvedDependencies[]?; (.digest.sha256 // "") == $d))' "$T/avant.json" > "$T/anciennes.json"
  x=$(grep -c . "$T/anciennes.json" || true)
  attendu "R-7 au moins une provenance de PipelineRun actuelle cite construire-builder@${CB_ANCIEN#*@sha256:}" "$([ "$x" -ge 1 ] && echo oui || echo non)" oui
  mesure "R-7 provenances de PipelineRun actuelles qui la citent" "$x" 1
  head -1 "$T/anciennes.json" > "$T/ancienne.json"
  echo "## R-7 témoin : contrôles R-14 et R-15 joués sur la provenance actuelle, valeurs de la 07d (arrêt fermé)"
  controle_prov attendu "$T/ancienne.json" "$PIPE07D" "$PF_ANCIEN" "$CB_ANCIEN" "$AMORCE" "oci://${AMORCE%@*}" \
    "${PD_NEUVE#*@sha256:} ${CB_NEUVE#*@sha256:} ${PIPE_NEUVE#*@sha256:}"
  echo "## R-8 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "R-8 dry-run serveur" "$r" admis
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($PIPE_NEUVE)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "R-9 $PR réussi" "$r" "True|Succeeded"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "R-9 durée sous 900 s ($d s)" "$([ "$d" -lt 900 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "R-10 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 4
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    p=$(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.podName}')
    kc get pod -n "$NS" "$p" -o json > "$T/pod.json"
    tache=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod.json")
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | join(" ")' "$T/pod.json")
    echo "### TaskRun $t ($(kc get taskrun -n "$NS" "$t" -o jsonpath='{.status.conditions[0].reason}, {.status.startTime} → {.status.completionTime}')), pod $p sur $(jq -r '.spec.nodeName' "$T/pod.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod.json") », tekton.dev/task=$tache"
    echo "     image : $img"
    echo "     imageID (rapporté par le nœud) : $(jq -r '[.status.containerStatuses[]? | select(.name | startswith("step-")) | .imageID] | join(" ")' "$T/pod.json")"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$tache" || true
    grep -vE '^\s*$' "$T/log-$tache" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 18 | cut -c1-240 | sed 's/^/     /'
    case $tache in
      construire-builder) x=kata ;;
      *) x="" ;;
    esac
    mesure "R-10 $tache : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod.json")" "sc-build|$x"
    echo "$p" >> "$T/pods"
    case $tache in
      prefetch-deb|construire-builder) mesure "R-10 $tache : image de l'étape = graine" "$img" "$GRAINE" ;;
      preparer-builder|publier-image) echo "     (image de l'étape : non prédite, relevée ci-dessus)" ;;
      *) mesure "R-10 étiquette tekton.dev/task attendue" "$tache" "une des quatre tâches" ;;
    esac
  done
  mesure "R-10 pods de tâches lus" "$(grep -c . "$T/pods" || true)" 4
  pa=$(kc get taskrun -n "$NS" "$PR-prefetch" -o json | jq -r '[.status.startTime, .status.completionTime] | join(" ")')
  pb=$(kc get taskrun -n "$NS" "$PR-preparer" -o json | jq -r '[.status.startTime, .status.completionTime] | join(" ")')
  mesure "R-10 prefetch ($pa) et preparer ($pb) en parallèle" "$([[ ${pa% *} < ${pb#* } && ${pb% *} < ${pa#* } ]] && echo oui || echo non)" oui
  echo "## R-11 et R-12 : journaux, comparés au rejeu du 01/12 (builder.log) et à V (v-banc-banc.log)"
  mesure "R-11 uid et instantané" "$(grep -c 'uid=65532 .*instantané http://snapshot.debian.org/archive/debian/20261105T000000Z' "$T/log-prefetch-deb" || true)" 1
  mesure "R-11 apt (V)" "$(grep -o 'apt [0-9.]* (amd64)' "$T/log-prefetch-deb" | head -1)" "$APT_V"
  mesure "R-11 miroir (rejeu)" "$(grep -o 'miroir : [0-9]* paquets, [0-9]* octets' "$T/log-prefetch-deb" | head -1)" "$MIROIR"
  mesure "R-12 E2 archive tirée par preparer" "$(val preparer-builder 's/^archive Go tirée par digest : \([^,]*\), \([0-9]*\) octets, sha256 \([0-9a-f]*\) .*/\1 \2 \3/p')" "$E2"
  mesure "R-12 E3 mmdebstrap racine" "$(val construire-builder 's/.*mmdebstrap racine : rc 0 en [0-9]* s, \([0-9]*\) octets, sha256 \([0-9a-f]*\).*/\1 \2/p')" "$E3R"
  mesure "R-12 E3 chroot sans Go amont" "$(val construire-builder 's/^chroot sans Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\2 \1/p')" "$E3C"
  mesure "R-12 E4 chroot avec Go amont" "$(val construire-builder 's/^chroot avec Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets ; \(go version [^;]*\) ; \(.*\)$/\2 \1 \3 ; \4/p')" "$E4"
  mesure "R-12 E5 couche du chroot, configuration" "$(val construire-builder 's/.*couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets).*configuration sha256:\([0-9a-f]*\).*/\1 \2 \3/p')" "$E5"
  echo "     manifeste écrit au journal de construire : $(sed -n 's/.*; manifeste \(sha256:[0-9a-f]\{64\}\).*/\1/p' "$T/log-construire-builder" | head -1)"
  mesure "R-13 DIGEST_CONSTRUIT du TaskRun construire (critère, même si publier échoue)" \
    "$(kc get taskrun -n "$NS" "$PR-construire" -o json | jq -r '[.status.results[]? | select(.name == "DIGEST_CONSTRUIT") | .value] | join(" ")')" "$GD"
  mesure "R-12 E7 image.tar" "$(val construire-builder 's/^image.tar : \([0-9]*\) octets.*/\1/p')" "$E7"
  x=$E8A; borne "R-12 E8 tmpfs /w, Go amont ajouté au chroot (Mo)" "$(val construire-builder 's/^tmpfs \/w : \([0-9]*\) Mo (Go amont ajouté au chroot)/\1/p')" ${x% *} ${x#* }
  x=$E8B; borne "R-12 E8 tmpfs /w, couche du chroot écrite (Mo)" "$(val construire-builder 's/^tmpfs \/w : \([0-9]*\) Mo (couche du chroot écrite)/\1/p')" ${x% *} ${x#* }
  x=$E8C; borne "R-12 E8 memory.peak (octets)" "$(val construire-builder 's/.*memory.peak du cgroup : \([0-9]*\).*/\1/p')" ${x% *} ${x#* }
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
  echo "image publiée : $REG/$DEPOT@$d"
  mesure "R-13 CRITÈRE : IMAGE_DIGEST = graine" "$d" "$GD"
  mesure "R-13 publier-image : publiée et relue" "$(grep -c -F "publiée : $REG/$DEPOT@$GD (relue en lecture anonyme)" "$T/log-publier-image" || true)" 1
  mesure "R-13 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do echo "TaskRun $t signé par Chains : $(signe taskrun "$t")"; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod.json")
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), \(.spec.resources.requests.storage), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  for _ in $(seq 12); do [ "$(couches "$DEPOT" att)" -ge $((a + 2)) ] 2> /dev/null && break; sleep 5; done
  mesure "R-14 couches .att sous $DEPOT" "$(couches "$DEPOT" att)" "$((a + 2))"
  mesure "R-14 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$T/apres.json")" "$((a + 2))"
  echo "couches .sig sous $DEPOT : $s0 → $(couches "$DEPOT" sig) (non prédit)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "R-14 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "R-14 predicateType, buildType, builder.id = ceux de la provenance du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/ancienne.json")"
    controle_prov mesure "$T/neuve.json" "$PIPE_NEUVE" "$PD_NEUVE" "$CB_NEUVE" "$GRAINE" "oci://$REG/$DEPOT" \
      "${AMORCE#*@sha256:} ${CB_ANCIEN#*@sha256:} ${PF_ANCIEN#*@sha256:} ${PIPE07D#*@sha256:}"
  fi
  mesure "R-16 clé des tâches refusée" "$(enveloppes "$PUB" "$T/autre.json")" refusée
  mesure "R-17 invocationId de R-6 toujours présents" "$(comm -23 <(printf '%s\n' "$old") <(invocations "$T/apres.json") | grep -c . || true)" 0
  mesure "R-18 $DEPOT_GRAINE : couches .att et .sig inchangées" "$(couches "$DEPOT_GRAINE" att) $(couches "$DEPOT_GRAINE" sig)" "$g0 $gs0"
  echo "## R-20 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hb1=$(referrers); [ "$hb1" != illisible ] && [ "$hb1" -ge $((hb0 + 2)) ] && break; sleep 15; done
  echo "horodatage : $hb0 → $hb1 referrer(s) à $(date -u +%TZ)"
  mesure "R-20 bundles d'horodatage ajoutés" "$([ "$hb1" != illisible ] && echo $((hb1 - hb0)) || echo illisible)" 2
  echo "## R-19 Grafana"
  while read -r p; do
    n0=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $n0 ligne(s)"
    mesure "R-19 lignes du pod $p dans Loki" "$([ "$n0" != illisible ] && [ "$n0" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit); ra1=$(ratio)
  echo "audit de Zot ($DEPOT, même fenêtre) : $au0 → $au1 ; disque_utilise_ratio : $ra0 → $ra1"
  mesure "R-19 audit de Zot en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  mesure "R-19 hausse du disque sous 0,001" "$(python3 -I -c 'import sys; a, b = sys.argv[1:3]; print("oui" if float(b) - float(a) < 0.001 else "non")' "$ra0" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## R-21 objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  if [ "$ECARTS" -gt 0 ]; then
    mkdir -p ~/.cache/supply-chain-poc/16/r-pieces
    cp "$T"/log-* "$T"/neuve.json "$T"/prov.json "$T"/apres.json "$T"/avant.json ~/.cache/supply-chain-poc/16/r-pieces/ 2> /dev/null
    echo "pièces gardées pour lecture (écarts) : ~/.cache/supply-chain-poc/16/r-pieces ($(find ~/.cache/supply-chain-poc/16/r-pieces -type f | wc -l) fichiers)"
  fi
  echo "écarts : $ECARTS"
}

trap nettoyer EXIT
[ "$#" = 1 ] || { echo "usage : $0 sec|reconstruction" >&2; exit 2; }
case $1 in sec|reconstruction) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$h/r-reconstruction-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/r -delete
mkdir -p "$T"
{ trap nettoyer EXIT   # dans le sous-shell du tube : le Zot jetable y est lancé
  echo "# r-reconstruction.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$1"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" | tee "$j"
exit "${PIPESTATUS[0]}"
