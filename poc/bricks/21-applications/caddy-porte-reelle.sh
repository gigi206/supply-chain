#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, DEPOT_BUNDLES, PORTE…, OUTILS… : politique.sh et commun.sh
# Brique 21, étape D : porte réelle sur l'image de caddy, après la poussée de sa VSA. GÉNÉRÉ par rejeu-caddy-copie.py depuis
# u24-rv-porte.sh de la brique 16. Ne pas éditer à la main : modifier le générateur. La source attendue et la recette viennent de la
# déclaration approuvée, applications/caddy.json. Étapes, chacune sur ACCORD nommé (Jobs gardés dans l'espace porte) :
#   porte    image de caddy jugée avec sa source déclarée : admise attendue
#   refus    même image, autre dépôt puis autre commit attendus : refus attendu, pour ce seul motif (seuil, point 2)
#   grafana  comptes lus par l'auditeur, au moins 5 min après la fin de porte
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-porte-reelle.sh <étape>
#   journal : resultats/caddy-rv-porte-<étape>.log, refusé s'il existe
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/21/caddy-rv/porte   # dossier de juger (politique.sh) : journaux des conteneurs du Job
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
IMG=$(sed -n "s#^IMAGE : $REG/\(builds/caddy@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$R/caddy-plateforme-construire.log")
DEPOT_VSA=builds/vsa/caddy   # dérivé par vsa.sh de la porte : builds/<nom> -> builds/vsa/<nom>
cd "$repo"
SRC=$(python3 -I "$h/applications.py" source caddy)   # déclaration approuvée, applications/caddy.json : refus si absente ou non commitée
RECETTE=$(python3 -I "$h/applications.py" recette caddy image)
PROV=$HOME/.cache/supply-chain-poc/21/c1/construire-1/prov.json   # provenance vérifiée à l'étape C
ECARTS=0

echec() { echo "KO   $*" >&2; exit 1; }
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || echec "$1 : $2 (attendu : $3)"; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
accord() { [ -n "${ACCORD:-}" ] || echec "accord nommé absent (ACCORD='…')"; echo "accord du propriétaire, recopié : « $ACCORD »"; }

rendu() { # nom image : gabarit du Job rendu EXACTEMENT comme juger (politique.sh, lignes 1342 à 1346 : source, porte, policy.yaml,
  # ConfigMap porte, outils, bundles de $REG/$DEPOT_BUNDLES), pour le --dry-run=server
  local s=(-e 's#^\( *- \)--image$#\1--images#' -e "s#\"@IMAGE@\"#'$(jq -nc --arg c "$1" --arg i "$2" --argjson s "$SRC" \
    '{components: [{name: $c, containerImage: $i, source: $s}]}')'#")
  sed "${s[@]}" -e "s#@NOM@#porte-$1#" -e "s#@IMAGE@#$2#" -e "s#@PORTE@#$REG/$PORTE@$PORTE_DIGEST#" -e "s#@POLITIQUE@#policy.yaml#" \
    -e "s#@CM@#porte#" -e "s#@OUTILS@#$REG/$OUTILS@$OUTILS_DIGEST#" -e "s#@BUNDLES@#$REG/$DEPOT_BUNDLES#" "$here/politique/porte-job.yaml"
}

etape_porte() { # Job porte-21-caddy-HHMMSS, gardé
  local v nom j
  accord
  attendu "image lue dans caddy-plateforme-construire.log" "$(grep -c . <<< "$IMG")|${IMG:12:16}" "1|@sha256:df740531"
  attendu "tâche de construction : celle de la provenance est la déclarée" \
    "$(jq -r '[.predicate.buildDefinition.resolvedDependencies[] | select((.uri // "") | endswith("/construire-image")) | .digest.sha256] | unique | join(",")' "$PROV")" "${RECETTE#sha256:}"
  grep -q '^bilan : tout OK' "$R/caddy-rv-pousser_vsa.log" 2> /dev/null || echec "VSA non poussée (resultats/caddy-rv-pousser_vsa.log sans « bilan : tout OK »)"
  grep -q '^bilan : tout OK' "$R/caddy-rv-lire_vsa.log" 2> /dev/null || echec "VSA non relue (resultats/caddy-rv-lire_vsa.log sans « bilan : tout OK »)"
  mkdir -p "$T"
  nom=21-caddy-$(date -u +%H%M%S); j=porte-$nom
  echo "## dry-run côté serveur du Job $j"
  if ! rendu "$nom" "$REG/$IMG" | kubectl create --dry-run=server -f - 2>&1 | sed 's/^/     /'; then echec "dry-run du Job refusé"; fi
  echo "## Job $j (juger de politique.sh)"
  juger "$nom" "$REG/$IMG" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES" > "$T/$nom.out" 2>&1 || true
  cat "$T/$nom.out"
  echo "## conteneur vsa (lignes RETENU, ECARTE, VSA)"
  grep -E '^(RETENU|ECARTE|VSA)\|' "$T/$j.vsa" || echo "     aucune ligne"
  v=$(grep '^VERDICT|' "$T/$nom.out" | tail -1 || true)   # sans ligne : message ci-dessous, pas un arrêt muet par pipefail
  [ -n "$v" ] || echec "aucune ligne VERDICT"
  mesure "ec : succès" "$(cut -d'|' -f3 <<< "$v")" true
  mesure "ec : violations" "$(cut -d'|' -f4 <<< "$v")" ""
  mesure "horodatage" "$(cut -d'|' -f7 <<< "$v")" ok
  mesure "VSA" "$(cut -d'|' -f9 <<< "$v")" ok
  mesure "VSA, détail" "$(cut -d'|' -f10 <<< "$v")" "1/1 VSA retenue(s) dans $REG/$DEPOT_VSA"
  mesure "scan" "$(cut -d'|' -f11 <<< "$v")" ok
  mesure "Job en succès" "$(kubectl get job -n porte "$j" -o jsonpath='{.status.succeeded}')" 1
  echo "gardé : Job $j dans l'espace porte"
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

etape_refus() { # seuil, point 2 : la même image, jugée pour une autre source que la déclarée, est refusée, et pour ce seul motif
  local cas nom v s
  accord
  grep -q '^bilan : tout OK' "$R/caddy-rv-porte-porte.log" 2> /dev/null || echec "image pas encore admise avec sa source déclarée (étape porte d'abord)"
  mkdir -p "$T"
  for cas in depot commit; do
    case $cas in
      depot) s=$(jq -c '.git.url |= sub("/caddy.git$"; "/sample-app.git")' <<< "$SRC") ;;
      commit) s=$(jq -c '.git.revision = "0000000000000000000000000000000000000000"' <<< "$SRC") ;;
    esac
    [ "$s" != "$SRC" ] || echec "$cas : source non modifiée"
    nom=21-caddy-$cas-$(date -u +%H%M%S)
    juger "$nom" "$REG/$IMG" policy.yaml porte "$s" "$REG/$DEPOT_BUNDLES" > "$T/$nom.out" 2>&1 || true
    cat "$T/$nom.out"
    v=$(grep '^VERDICT|' "$T/$nom.out" | tail -1 || true)
    [ -n "$v" ] || echec "aucune ligne VERDICT"
    mesure "$cas : ec, succès" "$(cut -d'|' -f3 <<< "$v")" false
    mesure "$cas : ec, violations" "$(cut -d'|' -f4 <<< "$v")" slsa_source_correlated.expected_source_code_reference
    mesure "$cas : horodatage, VSA et scan toujours bons" "$(cut -d'|' -f7,9,11 <<< "$v")" "ok|ok|ok"
    mesure "$cas : Job terminé en succès malgré le refus (ec en --strict=false : son refus est dans VERDICT, pas dans l'état du Job)" "$(kubectl get job -n porte "porte-$nom" -o jsonpath='{.status.succeeded}')" 1
  done
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

graf() { # expression début fin (secondes) : nombre de lignes dans la fenêtre (jamais de corps de réponse) ; copie du script de Debian 12
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "sum(count_over_time($1 [$(( $3 - $2 + 60 ))s]))" --arg f "$(( ($2 - 60) * 1000 ))" --arg t "$(( ($3 + 60) * 1000 ))" \
        '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:$f,to:$t}')" \
    | jq -r '[.results.A.frames[]? | (.data.values[1] // [])[-1]] | add // 0'
}
fenetre() { # journal : « début fin » en secondes, lus dans la première ligne « # … AAAA-MM-JJTHH:MM:SSZ… » et la ligne « # fin … »
  local d f
  d=$(sed -n '1s/^# .*, \([0-9-]\{10\}T[0-9:]\{8\}Z\),.*/\1/p' "$1")
  f=$(sed -n 's/^# fin \([0-9-]\{10\}T[0-9:]\{8\}Z\).*/\1/p' "$1" | tail -1)
  [ -n "$d" ] && [ -n "$f" ] || echec "fenêtre illisible dans ${1##*/}"
  echo "$(date -u -d "$d" +%s) $(date -u -d "$f" +%s)"
}
compte() { # libellé journal expression
  local d f n
  read -r d f < <(fenetre "$2")
  n=$(graf "$3" "$d" "$f")
  mesure "$1, au moins une ligne (fenêtre de ${2##*/}, $(date -u -d "@$d" +%H:%M:%S) à $(date -u -d "@$f" +%H:%M:%S) UTC, ± 60 s)" \
    "$([ "${n:-0}" -gt 0 ] 2> /dev/null && echo oui || echo "non (${n:-0})")" oui
  echo "     $n ligne(s)"
}
etape_grafana() {
  compte "écritures de poc-replay sous $DEPOT_VSA (audit de Zot)" "$R/caddy-rv-pousser_vsa.log" \
    "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_VSA\" |= \"poc-replay\""
  compte "Job de la porte (sélecteur de Q, G-1)" "$R/caddy-rv-porte-porte.log" '{job=~".+"} |= "porte-21-caddy-"'
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

e=${1:-}
case $e in porte|refus|grafana) ;; *) echo "usage : $0 <porte|refus|grafana>" >&2; exit 2 ;; esac
j=$R/caddy-rv-porte-$e.log
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
if [ "$e" = grafana ]; then   # garde des 5 min AVANT l'ouverture du journal (un lancement trop tôt n'en laisse aucun)
  read -r _ fp < <(fenetre "$R/caddy-rv-porte-porte.log")
  [ -n "${fp:-}" ] && [ $(( $(date -u +%s) - fp )) -ge 300 ] \
    || { echo "KO   porte sans fin lisible, ou moins de 5 min depuis sa fin : aucun journal écrit" >&2; exit 1; }
fi
set +e   # la ligne « # fin » est écrite même si l'étape échoue
( set -e; echo "# caddy-porte-reelle.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$e" ) 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#\b([0-9]{1,3}\.){3}[0-9]{1,3}\b#[adresse]#g' \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}
set -e
echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
exit "$rc"
