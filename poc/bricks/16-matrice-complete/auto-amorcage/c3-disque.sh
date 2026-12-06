#!/usr/bin/env bash
# Chantier d'auto-amorçage, après C3 : courbe de disque_utilise_ratio de sc-stockage, lue par Grafana (compte auditeur,
# Prometheus), du 05/12 à 23:09:00Z (fin de C2) à maintenant, pas de 15 min. Lecture seule, sous l'accord de C3
# (« Signer et pousser (Reco.) », 2026-12-06T16:34:05Z : Prometheus par Grafana) ; ni ssh ni autre source.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/c3-disque.sh   (journal : c3-disque.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # S, P
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
T=$HOME/.cache/supply-chain-poc/16/c3-disque
j=$h/c3-disque.log
[ ! -e "$j" ] || { echo "journal présent : $j" >&2; exit 1; }
mkdir -p "$T"
releve() {
  local de a c
  de=$(date -u -d 2026-12-05T23:09:00Z +%s)000; a=$(date -u +%s)000
  jq -nc --arg f "$de" --arg t "$a" '{from: $f, to: $t, queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: "disque_utilise_ratio", range: true, instant: false, intervalMs: 900000, maxDataPoints: 200}]}' > "$T/q.json"
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true)
  echo "# c3-disque.sh, $(date -u +%FT%TZ) ; réponse HTTP $c"
  [ "$c" = 200 ] || exit 1
  jq -r '.results.A.frames[] | .schema.fields[1].labels.point as $p | [.data.values[0], .data.values[1]] | transpose[]
    | "\($p) \((.[0] / 1000 | strftime("%Y-%m-%dT%H:%MZ"))) \(.[1])"' "$T/r.json" > "$T/serie"
  echo "points : $(grep -c . "$T/serie")"
  echo "## une valeur par heure (première de chaque heure), puis la dernière"
  awk '{k = $1 substr($2, 1, 13); if (!(k in vu)) {vu[k] = 1; print}} END {print "dernière : " $0}' "$T/serie"
  echo "## plus fortes hausses entre deux points consécutifs (par point de montage)"
  awk '$1 == p {d = $3 - v; printf "%s %s → %s %+.4f\n", $1, t, $2, d} {p = $1; t = $2; v = $3}' "$T/serie" | sort -k5 -g -r | head -5
  find ~/.cache/supply-chain-poc/16/c3-disque -delete
  echo "# fin : $(date -u +%FT%TZ)"
}
releve 2>&1 | sed "s#$HOME#~#g" | tee "$j"
