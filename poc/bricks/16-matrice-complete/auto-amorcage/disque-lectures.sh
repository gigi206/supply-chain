#!/usr/bin/env bash
# Chantier d'auto-amorçage : hausse du disque de sc-stockage, lectures L0 à L4 par Grafana (prédictions : disque-predictions.md,
# commitées avant ce script ; réponse « Grafana d'abord », 2026-12-06T17:20:52Z). Source Prometheus seule, compte auditeur,
# /api/ds/query ; seuls des noms de métriques et des nombres entrent au journal. Ni ssh, ni cluster, ni Loki, ni écriture.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/disque-lectures.sh   (journal : disque-lectures.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # S, P
CA=$P/ca-poc.crt
GRAF=https://192.168.161.13:3001
T=$HOME/.cache/supply-chain-poc/16/disque
j=$h/disque-lectures.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
mkdir -p "$T"
DE=$(date -u -d 2026-11-21T00:00:00Z +%s)000
REPERE=$(date -u -d 2026-12-05T23:00:00Z +%s)

requete() { # expression instantanée(0|1) : réponse dans $T/r.json ; arrêt si le code HTTP n'est pas 200
  local a c
  a=$(date -u +%s)000
  if [ "$2" = 1 ]; then
    jq -nc --arg e "$1" --arg t "$a" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: $e, instant: true, range: false}]}' > "$T/q.json"
  else
    jq -nc --arg e "$1" --arg f "$DE" --arg t "$a" '{from: $f, to: $t, queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: $e, range: true, instant: false, intervalMs: 3600000, maxDataPoints: 500}]}' > "$T/q.json"
  fi
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 60 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo "KO   réponse HTTP $c" >&2; exit 1; }
}
resume() { # libellé expression unité(ratio|octets|debit) : premier point, repère du 05/12 23:00Z, dernier point, hausses (ou somme pour un débit)
  local n
  echo "## $1 : $2"
  requete "$2" 0
  jq -r '.results.A.frames[]? | [.data.values[0], .data.values[1]] | transpose[] | "\(.[0] / 1000 | floor) \(.[1])"' "$T/r.json" | grep -v ' null$' > "$T/serie" || true
  n=$(grep -c . "$T/serie" || true)
  echo "points : $n"
  [ "$n" -gt 0 ] || return 0
  python3 -I - "$T/serie" "$REPERE" "$3" <<'FIN'
import sys, datetime
f, rep, u = sys.argv[1], int(sys.argv[2]), sys.argv[3]
pts = sorted((int(a), float(b)) for a, b in (l.split() for l in open(f)))
d = lambda t: datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%MZ')
v = (lambda x: f'{x:.4f}') if u == 'ratio' else (lambda x: f'{x / 1e9:.3f} Go')
if u == 'debit':
    w = [x for t, x in pts if t >= rep]
    d = lambda t: datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%MZ')
    print(f'premier point : {d(pts[0][0])} ; dernier point : {d(pts[-1][0])}')
    print(f'somme depuis le repère (05/12 23:00Z) : {v(sum(w))} sur {len(w)} heures ; moyenne : {sum(w) / max(len(w), 1) / 1e6:.1f} Mo par heure')
    print(f'moyenne sur toute la plage : {sum(x for t, x in pts) / len(pts) / 1e6:.1f} Mo par heure')
    sys.exit(0)
p0, pn = pts[0], pts[-1]
pr = next((p for p in pts if p[0] >= rep), None)
print(f'premier point : {d(p0[0])} {v(p0[1])}')
if pr: print(f'repère (premier point au 05/12 23:00Z ou après) : {d(pr[0])} {v(pr[1])}')
print(f'dernier point : {d(pn[0])} {v(pn[1])}')
if pr: print(f'écart depuis le repère : {v(pn[1] - pr[1])} en {(pn[0] - pr[0]) / 3600:.2f} h')
jours = (pn[0] - p0[0]) / 86400
if jours > 0: print(f'hausse moyenne depuis le premier point : {v((pn[1] - p0[1]) / jours)} par jour sur {jours:.2f} j')
# un point par jour (premier de chaque jour) et plus forte variation d'une heure
vus = {}
for t, x in pts: vus.setdefault(d(t)[:10], (t, x))
print('par jour : ' + ' ; '.join(f'{k[5:]} {v(x)}' for k, (t, x) in vus.items()))
if len(pts) > 1:
    m = max(zip(pts, pts[1:]), key=lambda q: abs(q[1][1] - q[0][1]))
    print(f'plus forte variation entre deux points : {d(m[0][0])} → {d(m[1][0])} {v(m[1][1] - m[0][1])}')
FIN
}

releve() {
  echo "# disque-lectures.sh, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"
  echo "## L0 inventaire"
  requete 'count by (__name__, job) ({job=~"zot|alloy|prometheus", __name__=~".*(bytes|size).*"})' 1
  jq -r '[.results.A.frames[]? | .schema.fields[1].labels | if .__name__ == null then "illisible (nom non rendu)" else "\(.__name__) (job \(.job))" end] | sort | if length == 0 then "aucune" else .[] end' "$T/r.json" | tee "$T/inventaire"
  resume L1 'disque_utilise_ratio{point="/"}' ratio
  resume L2 'sum(prometheus_tsdb_storage_blocks_bytes + prometheus_tsdb_wal_storage_size_bytes)' octets
  resume L3 'sum(zot_repo_storage_bytes)' octets
  resume L4 'sum(increase(loki_write_sent_bytes_total[1h]))' debit
  echo "## L5 dépôts de Zot qui ont le plus grossi depuis le repère"
  requete "topk(5, zot_repo_storage_bytes - zot_repo_storage_bytes offset $(( $(date -u +%s) - REPERE ))s)" 1
  jq -r '[.results.A.frames[]? | (.schema.fields[1].labels | del(.__name__) | to_entries | map("\(.key)=\(.value)") | join(",")) + " " + ((.data.values[1][0] // 0) / 1e9 * 1000 | round / 1000 | tostring) + " Go"] | if length == 0 then "aucun (métrique absente)" else .[] end' "$T/r.json"
  find ~/.cache/supply-chain-poc/16/disque -delete
  echo "# fin : $(date -u +%FT%TZ)"
}
releve 2>&1 | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j"
