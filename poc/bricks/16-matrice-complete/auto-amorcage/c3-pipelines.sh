#!/usr/bin/env bash
# Chantier d'auto-amorçage, C3 : pipelines builder-sbuild et prefetch-deb-sample-app rendues avec les tâches signées en C2
# (prédictions : c3-predictions.md, commitées avant ce script ; accord « Signer et pousser (Reco.) », 2026-12-06T16:34:05Z).
#   sec   hôte seul : valeurs lues dans les fichiers ; rendu = fichier signé actuel dont seules les épingles bundle des tâches
#         prefetch (et construire) changent, choisies par nom de tâche ; annotation de signature retirée ; C3-1 à C3-7 ;
#         témoins dans un Zot jetable (127.0.0.1:5078, processus local, effacé)
#   repetition  hôte seul, sans la clé : chemin de signer joué sur la paire actuelle
#   signer  ACCORD NOMMÉ : lecture anonyme du vrai Zot (C3-8), deux signatures par la clé des tâches (jamais refaites : reprise
#         du cache), contrôles C3-9 à C3-12 (norme des pipelines bloquante, comparaisons strictes mesurées), digests prédits
#         dans le Zot jetable, fichiers écrits sous pipelines/ (C3-13) ; à commiter avant bundles
#   bundles vrai Zot, ACCORD NOMMÉ : C3-14 à C3-21, quatre poussées par poc-ecriture (étiquette 16), relectures anonymes,
#         catalogue, audit dans Loki et disque par Grafana ; aucun appel au cluster, aucun ssh
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c3-pipelines.sh <étape>
#   (journal : c3-pipelines-<étape>.log ; refuse de tourner si le journal existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, O, S, P, listee, auth_zot, bundle
B=$repo/poc/bricks
T=$HOME/.cache/supply-chain-poc/16/c3
RB=$B/07d-deb-go126/rejeu-bloc.sh
J_C2=$h/c2-taches-bundles.log
PUB=$P/taches.pub
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
ZJ=127.0.0.1:5078
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
SIGNEES=$h/pipelines
J_SIGNER=$h/c3-pipelines-signer.log
ETIQ=16
PIPES="builder-sbuild prefetch-deb-sample-app"
TACHES="prefetch-deb construire-builder"
declare -A SRC=([builder-sbuild]=07d-deb-go126/builder/builder-sbuild.signee.yaml [prefetch-deb-sample-app]=07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml)
declare -A FTAB=([builder-sbuild]=F_PIPE_BUILDER [prefetch-deb-sample-app]=F_PIPE_FERMETURE)
# épingles changées (tâche de la pipeline:tâche signée) et tâches inchangées, par pipeline ; chemins prédits (C3-3)
declare -A CHANGE=([builder-sbuild]="prefetch:prefetch-deb construire:construire-builder" [prefetch-deb-sample-app]="prefetch:prefetch-deb")
declare -A INCHANGE=([builder-sbuild]="preparer publier" [prefetch-deb-sample-app]="publier")
declare -A CHEMINS=([builder-sbuild]="spec.tasks.0.taskRef.params.0.value spec.tasks.2.taskRef.params.0.value" [prefetch-deb-sample-app]="spec.tasks.0.taskRef.params.0.value")
ECARTS=0
mkdir -p "$T"

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
verifie() { tkn pipeline verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# norme stricte (C2, builder-go.sh de la 07d) et norme des pipelines (pipeline-go.sh de la 07d : plus les « description: "" »
# de spec.results que tkn pipeline sign ajoute)
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)'; }
normep() { norme "$1" | jq -S 'if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'; }
chemins() { # norme a b : chemins (scalaires) dont la valeur diffère, ou présents d'un seul côté, joints par une espace
  comm -3 <("$1" "$2" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) <("$1" "$3" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) \
    | sed 's/^\t//' | jq -r '.[0] | map(tostring) | join(".")' | sort -u | paste -sd' '
}
structure() { "$1" "$2" | jq -c '[paths] | map(map(tostring) | join(".")) | sort' | sha256sum | cut -c1-16; }
egal() { cmp -s <("$1" "$2") <("$1" "$3") && echo égal || echo différent; }
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }

valeurs() { # valeurs lues dans les fichiers, jamais recopiées
  local p t l
  echo "## valeurs lues dans les fichiers"
  echo "  $(yq --version) ; $(tkn version | head -1) ; crane $(crane version)"
  for t in $TACHES; do
    l=$(grep -o "|tekton/tasks/$t|[0-9a-f]\{64\}|sha256:[0-9a-f]\{64\}|07d" "$RB" || true)
    attendu "$t : une ligne dans la table F_TACHES du rejeu" "$(grep -c . <<< "$l")" 1
    ANCIEN[$t]=$(cut -d'|' -f4 <<< "$l")
    l=$(sed -n "s#^BUNDLE POUSSÉ $t : $REG/tekton/tasks/$t@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_C2")
    attendu "$t : une ligne BUNDLE POUSSÉ dans c2-taches-bundles.log" "$(grep -c . <<< "$l")" 1
    NOUVEAU[$t]=$l
    echo "  $t : ancien ${ANCIEN[$t]:7:12}…, nouveau ${NOUVEAU[$t]:7:12}…"
    attendu "C3-7 $t : ancien bundle dans la liste revue" "$(listee "$REG/tekton/tasks/$t@${ANCIEN[$t]}" && echo oui || echo non)" oui
    attendu "C3-7 $t : nouveau bundle hors de la liste revue (attendu avant C4)" "$(listee "$REG/tekton/tasks/$t@${NOUVEAU[$t]}" && echo oui || echo non)" non
  done
  for p in $PIPES; do
    l=$(grep -o "${SRC[$p]}|tekton/pipelines/$p|[0-9a-f]\{64\}|sha256:[0-9a-f]\{64\}|07d\"" "$RB" | sed 's/"$//' || true)
    attendu "$p : une ligne ${FTAB[$p]} dans le rejeu" "$(grep -c . <<< "$l")" 1
    attendu "$p : ligne de ${FTAB[$p]}" "$(grep -c "^${FTAB[$p]}=\"${SRC[$p]}|" "$RB")" 1
    IFS='|' read -r _ _ SHA_SRC[$p] BUNDLE[$p] _ <<< "$l"
    echo "  $p : source ${SRC[$p]}, sha256 ${SHA_SRC[$p]:0:12}…, bundle ${BUNDLE[$p]:7:12}…"
  done
}
declare -A ANCIEN NOUVEAU SHA_SRC BUNDLE PREDIT

rendre() { # C3-1 à C3-4 et C3-6 : rendus dans $T/<pipeline>.yaml
  local p s r c n t v
  for p in $PIPES; do
    s=$B/${SRC[$p]}; r=$T/$p.yaml
    echo "## $p"
    attendu "C3-1 sha256 de la source (${FTAB[$p]})" "$(sha "$s")" "${SHA_SRC[$p]}"
    attendu "C3-1 signature actuelle vérifiée par la clé publique" "$(verifie "$s")" acceptée
    yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$s" > "$r"
    for c in ${CHANGE[$p]}; do
      n=${c%%:*}; t=${c#*:}
      attendu "C3-2 tâche $n : épingle de la source = ancien bundle (F_TACHES)" "$(bref "$s" "$n")" "$REG/tekton/tasks/$t@${ANCIEN[$t]}"
      N=$n V=$REG/tekton/tasks/$t@${NOUVEAU[$t]} yq -i '(.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value) = strenv(V)' "$r"
      attendu "tâche $n : épingle du rendu" "$(bref "$r" "$n")" "$REG/tekton/tasks/$t@${NOUVEAU[$t]}"
      attendu "C3-4 occurrences de la nouvelle référence $t" "$(grep -cF "$REG/tekton/tasks/$t@${NOUVEAU[$t]}" "$r")" 1
    done
    for n in ${INCHANGE[$p]}; do attendu "C3-4 tâche $n : épingle inchangée" "$(bref "$r" "$n")" "$(bref "$s" "$n")"; done
    attendu "rendu : annotations restantes" "$(yq '.metadata.annotations // {} | length' "$r")" 0
    attendu "C3-3 chemins qui diffèrent entre source et rendu" "$(chemins norme "$s" "$r")" "${CHEMINS[$p]}"
    attendu "C3-3 structure (ensemble des chemins, sha256 de la liste triée) égale" "$(structure norme "$r")" "$(structure norme "$s")"
    echo "     $(norme "$s" | jq '[paths] | length') chemins de chaque côté"
    for v in "${ANCIEN[prefetch-deb]#sha256:}" "${ANCIEN[construire-builder]#sha256:}"; do attendu "C3-4 occurrences de ${v:0:8} dans le rendu" "$(grep -c "$v" "$r" || true)" 0; done
    echo "rendu $p : $(wc -l < "$r") lignes, sha256 $(sha "$r")"
  done
}

alterer() { # fichier de dans copie : copie qui ré-épingle une autre version de prefetch-deb (C3-6)
  attendu "C3-6 occurrences de ${2:0:8} à remplacer" "$([ "$(grep -c "$2" "$1" || true)" -ge 1 ] && echo "au moins une" || echo aucune)" "au moins une"
  sed "s/$2/$3/g" "$1" > "$4"
  attendu "C3-6 la copie altérée diffère" "$(cmp -s "$1" "$4" && echo non || echo oui)" oui
}

ZJPID=""
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c3/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/c3/auth -mindepth 1 -delete
}
zj_ouvrir() { # Zot jetable local (127.0.0.1:5078), fermé par zj_fermer ou nettoyer
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/c3/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/c3/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoins() { # C3-5 (pipelines actuelles) et C3-2 (tâches signées en C2), Zot jetable ouvert
  local p t
  for p in $PIPES; do attendu "C3-5 $p : bundle du fichier signé actuel" "$(zj_digest "$B/${SRC[$p]}" "tekton/pipelines/$p" temoin)" "${BUNDLE[$p]}"; done
  for t in $TACHES; do attendu "C3-2 $t : bundle de taches/$t.signee.yaml (C2) = BUNDLE POUSSÉ" "$(zj_digest "$h/taches/$t.signee.yaml" "tekton/tasks/$t" temoin)" "${NOUVEAU[$t]}"; done
}
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }

etape_sec() {
  local p
  valeurs; rendre
  trap nettoyer EXIT
  for p in $PIPES; do alterer "$T/$p.yaml" "${NOUVEAU[prefetch-deb]#sha256:}" "${ANCIEN[prefetch-deb]#sha256:}" "$T/alteree.yaml"; done
  zj_ouvrir; zj_temoins; zj_fermer
  echo "sec : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  fin sec
}

controles() { # libellé fichier-signé rendu source chemins-attendus-face-à-la-source de-version vers-version : C3-10 et C3-11
  attendu "C3-10 $1 : signature vérifiée par la clé publique" "$(verifie "$2")" acceptée
  alterer "$2" "$6" "$7" "$T/alteree.yaml"
  attendu "C3-10 $1 : copie qui ré-épingle prefetch-deb ${7:0:8}" "$(verifie "$T/alteree.yaml" | sed 's/ .*//')" refusée
  # bloquants : norme des pipelines
  attendu "C3-11 $1 : contenu signé = rendu (norme des pipelines)" "$(egal normep "$2" "$3")" égal
  attendu "C3-11 $1 : structure du signé = structure du rendu (norme des pipelines)" "$(structure normep "$2")" "$(structure normep "$3")"
  attendu "C3-11 $1 : contenu signé et source, chemins qui diffèrent (norme des pipelines)" "$(chemins normep "$2" "$4")" "$5"
  # mesures : norme stricte
  mesure "C3-11 $1 : contenu signé = rendu (comparaison stricte)" "$(egal norme "$2" "$3")" égal
  mesure "C3-11 $1 : structure du signé = structure du rendu (stricte)" "$(structure norme "$2")" "$(structure norme "$3")"
  mesure "C3-11 $1 : contenu signé et source, chemins qui diffèrent (stricte)" "$(chemins norme "$2" "$4")" "$5"
}

etape_repetition() { # hôte seul, sans la clé privée : chemin de signer joué sur la paire actuelle
  local p s
  valeurs; rendre
  trap nettoyer EXIT
  for p in $PIPES; do
    s=$B/${SRC[$p]}
    yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$s" > "$T/$p-actuel.yaml"
    controles "$p (paire actuelle)" "$s" "$T/$p-actuel.yaml" "$s" "" "${ANCIEN[prefetch-deb]#sha256:}" "${NOUVEAU[prefetch-deb]#sha256:}"
  done
  zj_ouvrir; zj_temoins
  for p in $PIPES; do
    attendu "C3-12 (rodage) $p : deux poussées, même digest" "$(zj_digest "$B/${SRC[$p]}" "tekton/pipelines/$p" a) $(zj_digest "$B/${SRC[$p]}" "tekton/pipelines/$p" b)" "${BUNDLE[$p]} ${BUNDLE[$p]}"
  done
  zj_fermer
  echo "repetition : conforme (écarts : $ECARTS) ; aucune signature, aucune requête vers Zot ou le cluster"
  [ "$ECARTS" = 0 ]
  fin repetition
}

present() { # dépôt:étiquette ou dépôt@digest : digest si présent (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}

etape_signer() {
  local p s a b t
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  for p in $PIPES; do [ ! -e "$SIGNEES/$p.signee.yaml" ] || { echo "KO   déjà écrit (jamais refait) : pipelines/$p.signee.yaml" >&2; exit 1; }; done
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; rendre
  trap nettoyer EXIT
  echo "## C3-8 tâches de C2 servies par le vrai Zot (lecture anonyme)"
  for t in $TACHES; do attendu "C3-8 tekton/tasks/$t@${NOUVEAU[$t]:7:12}…" "$(present "tekton/tasks/$t@${NOUVEAU[$t]}")" "${NOUVEAU[$t]}"; done
  for p in $PIPES; do
    s=$T/$p-signee.yaml
    echo "## $p"
    if [ -s "$s" ]; then
      echo "C3-9 $p : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    else
      timeout 120 tkn pipeline sign "$T/$p.yaml" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign $p" >&2; exit 1; }
      echo "C3-9 $p : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    fi
    controles "$p" "$s" "$T/$p.yaml" "$B/${SRC[$p]}" "${CHEMINS[$p]}" "${NOUVEAU[prefetch-deb]#sha256:}" "${ANCIEN[prefetch-deb]#sha256:}"
  done
  zj_ouvrir; zj_temoins
  for p in $PIPES; do
    a=$(zj_digest "$T/$p-signee.yaml" "tekton/pipelines/$p" a); b=$(zj_digest "$T/$p-signee.yaml" "tekton/pipelines/$p" b)
    attendu "C3-12 $p : deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
    echo "BUNDLE PRÉDIT $p : $REG/tekton/pipelines/$p@$a"
  done
  zj_fermer
  mkdir -p "$SIGNEES"
  for p in $PIPES; do
    cp "$T/$p-signee.yaml" "$SIGNEES/$p.signee.yaml"
    attendu "C3-13 $p : fichier signé écrit sous pipelines/" "$(cmp -s "$T/$p-signee.yaml" "$SIGNEES/$p.signee.yaml" && echo oui)" oui
    echo "pipelines/$p.signee.yaml : sha256 $(sha "$SIGNEES/$p.signee.yaml")"
  done
  echo "écarts mesurés : $ECARTS"
  fin signer
}

catalogue() { # dépôts triés, lecture anonyme ; arrêt si illisible
  curl -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg u "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $u}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $u == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
disque() { # « point=valeur » par système de fichiers de sc-stockage (forme de c1-graine.sh)
  local c; c=$(graf prometheus 'disque_utilise_ratio')
  [ "$c" = 200 ] || { echo "illisible"; return; }
  jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels.point)=\(.data.values[1][0])"] | if length == 0 then "aucune" else join(" ") end' "$T/r.json"
}
audit_depots() { # lignes d'audit qui citent les deux dépôts de pipelines, de DEBUT_FENETRE à maintenant (compte seulement)
  local n=$(( $(date -u +%s) - DEBUT_FENETRE )) c
  c=$(graf loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |~ \"tekton/pipelines/(builder-sbuild|prefetch-deb-sample-app)\" [${n}s]))")
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}

etape_bundles() {
  local p d1 d2 av ap dav dap n
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs; rendre
  trap nettoyer EXIT
  attendu "C3-14 journal de signer" "$(suivi_git "$J_SIGNER")" "suivi et égal à HEAD"
  for p in $PIPES; do
    attendu "C3-14 $p : fichier signé" "$(suivi_git "$SIGNEES/$p.signee.yaml")" "suivi et égal à HEAD"
    controles "$p" "$SIGNEES/$p.signee.yaml" "$T/$p.yaml" "$B/${SRC[$p]}" "${CHEMINS[$p]}" "${NOUVEAU[prefetch-deb]#sha256:}" "${ANCIEN[prefetch-deb]#sha256:}"
    PREDIT[$p]=$(sed -n "s#^BUNDLE PRÉDIT $p : .*@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$J_SIGNER")
    attendu "C3-14 $p : digest prédit lu dans le journal de signer" "$(grep -c . <<< "${PREDIT[$p]}")" 1
  done
  zj_ouvrir; zj_temoins
  for p in $PIPES; do attendu "C3-14 $p : digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIGNEES/$p.signee.yaml" "tekton/pipelines/$p" c)" "${PREDIT[$p]}"; done
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot, Grafana)"
  for p in $PIPES; do
    d1=$(present "tekton/pipelines/$p:$ETIQ")
    [ "$d1" = absent ] || [ "$d1" = "${PREDIT[$p]}" ] || { echo "KO   tekton/pipelines/$p:$ETIQ déjà sur $d1 (attendu : absent ou ${PREDIT[$p]}) ; jamais déplacé" >&2; exit 1; }
    echo "C3-15 tekton/pipelines/$p:$ETIQ avant : $d1"
    attendu "C3-15 (avant) tekton/pipelines/$p:07d" "$(present "tekton/pipelines/$p:07d")" "${BUNDLE[$p]}"
  done
  catalogue > "$T/catalogue-avant"; n=$(grep -c . "$T/catalogue-avant" || true); echo "dépôts au catalogue : $n"
  [ "$n" -gt 0 ] 2> /dev/null || { echo "KO   catalogue vide avant les poussées" >&2; exit 1; }
  for p in $PIPES; do attendu "C3-18 (avant) tekton/pipelines/$p au catalogue" "$(grep -cx "tekton/pipelines/$p" "$T/catalogue-avant" || true)" 1; done
  DEBUT_FENETRE=$(( $(date -u +%s) - 600 ))
  av=$(audit_depots); echo "C3-19 lignes d'audit qui citent les deux dépôts, avant : $av"
  [ "$av" != illisible ] || { echo "KO   Loki illisible avant les poussées" >&2; exit 1; }
  dav=$(disque); echo "C3-20 disque avant : $dav (après C2 : /=0.7336, relevé sans prédiction)"
  case $dav in illisible|aucune) echo "KO   disque illisible avant les poussées" >&2; exit 1 ;; esac
  [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) mesuré(s) avant les poussées : arrêt fermé, décision du propriétaire" >&2; exit 1; }
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  for p in $PIPES; do
    d1=$(bundle "$SIGNEES/$p.signee.yaml" "tekton/pipelines/$p" "$ETIQ")
    attendu "C3-16 $p : première poussée, digest égal au digest prédit (arrêt fermé sinon)" "$d1" "${PREDIT[$p]}"
    d2=$(bundle "$SIGNEES/$p.signee.yaml" "tekton/pipelines/$p" "$ETIQ")
    mesure "C3-16 $p : seconde poussée, même digest" "$d2" "$d1"
    echo "BUNDLE POUSSÉ $p : $REG/tekton/pipelines/$p@$d1"
  done
  find ~/.cache/supply-chain-poc/16/c3/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
  echo "## après"
  for p in $PIPES; do
    mesure "C3-17 tekton/pipelines/$p:$ETIQ (anonyme)" "$(present "tekton/pipelines/$p:$ETIQ")" "${PREDIT[$p]}"
    mesure "C3-17 tekton/pipelines/$p:07d inchangée" "$(present "tekton/pipelines/$p:07d")" "${BUNDLE[$p]}"
    mesure "C3-17 tekton/pipelines/$p@${BUNDLE[$p]:7:12}… servi" "$(present "tekton/pipelines/$p@${BUNDLE[$p]}")" "${BUNDLE[$p]}"
  done
  catalogue > "$T/catalogue-apres"
  mesure "C3-18 catalogue après non vide" "$([ -s "$T/catalogue-apres" ] && echo oui || echo non)" oui
  mesure "C3-18 dépôts nouveaux au catalogue" "$(comm -13 "$T/catalogue-avant" "$T/catalogue-apres" | grep -c . || true)" 0
  mesure "C3-18 dépôts disparus du catalogue" "$(comm -23 "$T/catalogue-avant" "$T/catalogue-apres" | grep -c . || true)" 0
  for _ in 1 2 3 4 5 6 7; do ap=$(audit_depots); [ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && break; sleep 15; done
  echo "C3-19 lignes d'audit qui citent les deux dépôts, après : $ap"
  mesure "C3-19 audit en hausse" "$([ "$ap" != illisible ] && [ "$ap" -gt "$av" ] 2> /dev/null && echo hausse || echo "pas de hausse")" hausse
  dap=$(disque); echo "C3-20 disque après : $dap"
  mesure "C3-20 écart du disque au plus 0,001 (par point)" "$(python3 -I -c '
import sys
a = dict(x.split("=") for x in sys.argv[1].split()); b = dict(x.split("=") for x in sys.argv[2].split())
print("oui" if a.keys() == b.keys() and all(abs(float(b[k]) - float(a[k])) <= 0.001 for k in a) else "non")' "$dav" "$dap" 2> /dev/null || echo illisible)" oui
  mesure "C3-21 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- poc/bricks/08-trust-plane/politique/porte/taches.yml poc/bricks/07d-deb-go126/rejeu-bloc.sh && echo inchangés || echo modifiés)" inchangés
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
  fin bundles
}

e=${1:?étape : sec, repetition, signer ou bundles}
j=$h/c3-pipelines-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
case $e in
  sec|repetition|signer|bundles) { echo "# c3-pipelines.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_$e"; } 2>&1 \
      | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j" ;;   # échec : pipefail et set -e
  *) echo "étape inconnue : $e" >&2; exit 2 ;;
esac
