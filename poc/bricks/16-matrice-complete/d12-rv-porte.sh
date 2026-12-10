#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES, PORTE…, OUTILS… : politique.sh et commun.sh
# Brique 16, Debian 12, RV, envoi 6 : Job de la porte sur le deb bookworm ca044da7 après la poussée de sa VSA (rejeu-d12.sh
# pousser_vsa), puis relevé dans Grafana. Accord du propriétaire : « Lancer l'envoi 6 (Reco.) », question 2026-12-10T19:48:33Z,
# réponse 19:50:51Z. Prédictions : resultats/d12-rv-dessin.md, RV-39 à RV-41. Modèle : étapes porte et grafana de d12-s.sh (S-12,
# S-13), dont seules diffèrent l'attente (VSA ok) et les fenêtres (tirées des journaux, rejeu-d12.sh n'écrit pas de fenetres.tsv).
# Étapes :
#   porte    ACCORD (cluster) : rendu du Job comme juger (politique.sh), kubectl create --dry-run=server, puis juger : delete
#            --ignore-not-found du même nom et create. Job porte-16-rv-bookworm-HHMMSS gardé dans l'espace porte.
#   grafana  lectures par l'auditeur, comptes seulement (jamais de corps de réponse), au moins 5 min après la fin de porte :
#            audit de Zot (poc-replay sous builds/vsa/sample-app-deb12, fenêtre de d12-rv-pousser_vsa.log) et Job de la porte.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-rv-porte.sh <porte|grafana>
#   journal : resultats/d12-rv-porte-<étape>.log, refusé s'il existe ; jeton|token, $HOME, IPv4 et adresses électroniques masqués.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/rv-porte   # dossier de juger (politique.sh) : journaux des conteneurs du Job
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
DEB12=$(sed -n "s#^image publiée : $REG/\(builds/sample-app-deb12@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$R/d12-d2-build.log")
DEPOT_VSA=builds/vsa/sample-app-deb12   # dérivé par vsa.sh de la porte : builds/<nom> -> builds/vsa/<nom>
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')   # comme d12-s.sh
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

etape_porte() { # RV-39, RV-40 : Job porte-16-rv-bookworm-HHMMSS, gardé
  local v nom j
  accord
  attendu "deb bookworm lu dans d12-d2-build.log (image publiée)" "$(grep -c . <<< "$DEB12")|${DEB12:23:15}" "1|@sha256:ca044da"
  grep -q '^bilan : tout OK' "$R/d12-rv-pousser_vsa.log" 2> /dev/null || echec "VSA non poussée (resultats/d12-rv-pousser_vsa.log sans « bilan : tout OK »)"
  grep -q '^bilan : tout OK' "$R/d12-rv-lire_vsa.log" 2> /dev/null || echec "VSA non relue (resultats/d12-rv-lire_vsa.log sans « bilan : tout OK »)"
  mkdir -p "$T"
  nom=16-rv-bookworm-$(date -u +%H%M%S); j=porte-$nom
  echo "## dry-run côté serveur du Job $j"
  if ! rendu "$nom" "$REG/$DEB12" | kubectl create --dry-run=server -f - 2>&1 | sed 's/^/     /'; then echec "dry-run du Job refusé"; fi
  echo "## Job $j (juger de politique.sh)"
  juger "$nom" "$REG/$DEB12" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES" > "$T/$nom.out" 2>&1 || true
  cat "$T/$nom.out"
  echo "## conteneur vsa (lignes RETENU, ECARTE, VSA)"
  grep -E '^(RETENU|ECARTE|VSA)\|' "$T/$j.vsa" || echo "     aucune ligne"
  v=$(grep '^VERDICT|' "$T/$nom.out" | tail -1 || true)   # sans ligne : message ci-dessous, pas un arrêt muet par pipefail
  [ -n "$v" ] || echec "aucune ligne VERDICT"
  mesure "RV-39 ec : succès" "$(cut -d'|' -f3 <<< "$v")" true
  mesure "RV-39 ec : violations" "$(cut -d'|' -f4 <<< "$v")" ""
  mesure "RV-39 horodatage" "$(cut -d'|' -f7 <<< "$v")" ok
  mesure "RV-39 VSA" "$(cut -d'|' -f9 <<< "$v")" ok
  mesure "RV-39 VSA, détail" "$(cut -d'|' -f10 <<< "$v")" "1/1 VSA retenue(s) dans $REG/$DEPOT_VSA"
  mesure "RV-40 scan" "$(cut -d'|' -f11 <<< "$v")" ok
  mesure "RV-40 Job en succès" "$(kubectl get job -n porte "$j" -o jsonpath='{.status.succeeded}')" 1
  echo "gardé : Job $j dans l'espace porte"
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

graf() { # expression début fin (secondes) : nombre de lignes dans la fenêtre (jamais de corps de réponse) ; copie de d12-s.sh
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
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
  mesure "RV-41 $1, au moins une ligne (fenêtre de ${2##*/}, $(date -u -d "@$d" +%H:%M:%S) à $(date -u -d "@$f" +%H:%M:%S) UTC, ± 60 s)" \
    "$([ "${n:-0}" -gt 0 ] 2> /dev/null && echo oui || echo "non (${n:-0})")" oui
  echo "     $n ligne(s)"
}
etape_grafana() { # RV-41
  compte "écritures de poc-replay sous $DEPOT_VSA (audit de Zot)" "$R/d12-rv-pousser_vsa.log" \
    "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_VSA\" |= \"poc-replay\""
  compte "Job de la porte (sélecteur de Q, G-1)" "$R/d12-rv-porte-porte.log" '{job=~".+"} |= "porte-16-rv-bookworm-"'
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}

e=${1:-}
case $e in porte|grafana) ;; *) echo "usage : $0 <porte|grafana>" >&2; exit 2 ;; esac
j=$R/d12-rv-porte-$e.log
[ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
if [ "$e" = grafana ]; then   # garde des 5 min AVANT l'ouverture du journal (un lancement trop tôt n'en laisse aucun)
  read -r _ fp < <(fenetre "$R/d12-rv-porte-porte.log")
  [ -n "${fp:-}" ] && [ $(( $(date -u +%s) - fp )) -ge 300 ] \
    || { echo "KO   porte sans fin lisible, ou moins de 5 min depuis sa fin : aucun journal écrit" >&2; exit 1; }
fi
set +e   # la ligne « # fin » est écrite même si l'étape échoue
( set -e; echo "# d12-rv-porte.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"; "etape_$e" ) 2>&1 \
  | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#\b([0-9]{1,3}\.){3}[0-9]{1,3}\b#[adresse]#g' \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
rc=${PIPESTATUS[0]}
set -e
echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
exit "$rc"
