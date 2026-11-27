#!/usr/bin/env bash
# Jalon B20 (27/11/2026), simulation d'une perte pour LignesPerdues (« Simuler une perte ») : banc sur un Loki 3.7.9 et un
# Alloy 1.21.3 JETABLES (archives de la 19b en cache, sha256 figés dans journalisation.sh), boucle locale, sans TLS.
# Loki : limits_config de la 19b (960KB). Alloy : les deux étages du trajet dans un seul processus, fichier CRI → stage.cri →
# loki.write "relais" → loki.source.api "relais" → loki.write "sortie" → Loki, réglages de lot par défaut (1 Mio).
# Cas : 5 lignes courtes, une ligne JSON longue découpée en fragments CRI de 16 384 octets, 5 lignes courtes.
#   p0 : 900 000 octets (sous la limite) ; p1 : 1 000 712 octets (au-dessus de 983 040, sous le lot de 1 048 576).
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-perte-banc.sh > poc/benchmarks/nix/resultats/b20-perte-banc.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
A=$HOME/.cache/supply-chain-poc/19b/amont
LOKI_SHA=17a5fae28ce733b3560c27c76620920b169bd2aea9473947b733b511f92e81dd
ALLOY_SHA=50d23af2d0f98c00beac6ce9a365693e60f87fb76b6cad6fe1d161e80588af6d
CFG19B=../../bricks/19b-journalisation/config/loki.yaml
W=$HOME/.cache/supply-chain-poc/nix-b20-perte-banc
echo "début : $(date -u +%FT%TZ) ; b20-perte-banc.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ "$(sha256sum < "$A/loki-linux-amd64.zip" | cut -c1-64)" = "$LOKI_SHA" ] && echo "archive de Loki : sha256 conforme" || { echo "KO sha256 Loki"; exit 1; }
[ "$(sha256sum < "$A/alloy-linux-amd64.zip" | cut -c1-64)" = "$ALLOY_SHA" ] && echo "archive d'Alloy : sha256 conforme" || { echo "KO sha256 Alloy"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-perte-banc"; mkdir -p "$W/loki" "$W/alloy" "$W/pods"
python3 -I -c 'import sys, zipfile; [zipfile.ZipFile(sys.argv[1] + "/" + n + "-linux-amd64.zip").extract(n + "-linux-amd64", sys.argv[2]) for n in ("loki", "alloy")]' "$A" "$W"
chmod +x "$W/loki-linux-amd64" "$W/alloy-linux-amd64"
echo "$("$W/loki-linux-amd64" -version | head -1)"
echo "$("$W/alloy-linux-amd64" --version | head -1)"
LIMITES=$(sed -n '/^limits_config:/,/^$/p' "$CFG19B")
echo "limite de la 19b : $(grep -E '^  max_line_size' <<<"$LIMITES")"

cat > "$W/loki.yaml" <<EOF
auth_enabled: false
server:
  http_listen_address: 127.0.0.1
  http_listen_port: 31990
  grpc_listen_address: 127.0.0.1
  grpc_listen_port: 31991
  log_level: warn
common:
  instance_addr: 127.0.0.1
  path_prefix: $W/loki
  storage:
    filesystem:
      chunks_directory: $W/loki/chunks
      rules_directory: $W/loki/rules
  replication_factor: 1
  ring:
    kvstore:
      store: inmemory
schema_config:
  configs:
    - from: 2026-11-01
      store: tsdb
      object_store: filesystem
      schema: v13
      index:
        prefix: index_
        period: 24h
$LIMITES
pattern_ingester:
  enabled: false
analytics:
  reporting_enabled: false
EOF

cat > "$W/banc.alloy" <<EOF
local.file_match "pods" {
  path_targets = [{"__path__" = "$W/pods/*.log", banc = "b20p"}]
}
loki.source.file "pods" {
  targets    = local.file_match.pods.targets
  forward_to = [loki.process.pods.receiver]
}
loki.process "pods" {
  stage.cri { }
  stage.label_drop {
    values = ["filename"]
  }
  forward_to = [loki.write.relais.receiver]
}
loki.write "relais" {
  endpoint {
    url = "http://127.0.0.1:31993/loki/api/v1/push"
  }
}
loki.source.api "relais" {
  http {
    listen_address = "127.0.0.1"
    listen_port    = 31993
  }
  grpc {
    listen_address = "127.0.0.1"
    listen_port    = 31994
  }
  use_incoming_timestamp = true
  forward_to             = [loki.write.sortie.receiver]
}
loki.write "sortie" {
  endpoint {
    url = "http://127.0.0.1:31990/loki/api/v1/push"
  }
}
EOF

"$W/loki-linux-amd64" -config.file="$W/loki.yaml" -verify-config > "$W/loki.verif" 2>&1 && echo "Loki : -verify-config conforme" || { echo "KO Loki : $(tail -1 "$W/loki.verif")"; exit 1; }
"$W/loki-linux-amd64" -config.file="$W/loki.yaml" > "$W/loki.log" 2>&1 & LP=$!
"$W/alloy-linux-amd64" run --server.http.listen-addr=127.0.0.1:31992 --storage.path="$W/alloy" --disable-reporting "$W/banc.alloy" > "$W/alloy.log" 2>&1 & AP=$!
arreter() { kill "$AP" "$LP" 2>/dev/null; wait "$AP" "$LP" 2>/dev/null; }
trap arreter EXIT
for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:31990/ready)" = 200 ] && break; sleep 1; done
for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:31992/-/ready)" = 200 ] && break; sleep 1; done
echo "prêts ; limite effective de Loki : $(curl -s http://127.0.0.1:31990/config | grep -E '^  max_line_size(_truncate)?:' | tr -s ' ' | paste -sd';' -) ; Alloy /-/ready : $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:31992/-/ready)"

compter() { # compter <LogQL filtre> : lignes sur 10 min (requête de métrique, sans rapatrier les lignes)
  curl -s -G http://127.0.0.1:31990/loki/api/v1/query --data-urlencode "query=sum(count_over_time($1 [10m]))" | jq -r '.data.result[0].value[1] // "0"'
}
metriques() { # compteurs d'Alloy (par composant) et de Loki
  curl -s http://127.0.0.1:31992/metrics | grep -E '^loki_write_(dropped_entries_total|request_duration_seconds_count)\{' \
    | grep -vE ' 0$' | sed -E 's/^/     alloy : /'
  curl -s http://127.0.0.1:31990/metrics | grep -E '^loki_discarded_samples_total\{' | sed -E 's/^/     loki : /'
}
cas() { # cas <nom> <taille de la ligne longue> : écrit le fichier CRI du cas
  python3 -I - "$1" "$2" "$W/pods/$1.log" <<'PY'
import json, sys, datetime
cas, n, chemin = sys.argv[1], int(sys.argv[2]), sys.argv[3]
m = "B20PERTE" + cas.upper()
longue = json.dumps({"type": "request", "request": {"path": "nix-transit/sign/attestation", "data": {"input": ""}}})
longue = longue.replace('"input": ""', '"input": "' + m + "T" * (n - len(longue) - len(m)) + '"')
assert len(longue) == n
t = lambda: datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%fZ")
lignes = ["%s stdout F courte %d %s" % (t(), i, m) for i in range(5)]
frag = [longue[i:i + 16384] for i in range(0, len(longue), 16384)]
lignes += ["%s stdout %s %s" % (t(), "F" if k == len(frag) - 1 else "P", f) for k, f in enumerate(frag)]
lignes += ["%s stdout F courte %d %s" % (t(), i, m) for i in range(5, 10)]
open(chemin, "w").write("\n".join(lignes) + "\n")
print("     %s : ligne longue de %d octets en %d fragments CRI, 10 courtes" % (cas, n, len(frag)))
PY
}
lire() { # lire <nom> : relecture dans Loki
  local m; m=B20PERTE$(tr a-z A-Z <<<"$1")
  echo "     $1 relu : courtes $(compter "{banc=\"b20p\"} |= \"courte\" |= \"$m\"") sur 10 ; longue $(compter "{banc=\"b20p\"} |= \"${m}TTTT\"") sur 1 ; | json $(compter "{banc=\"b20p\"} |= \"${m}TTTT\" | json | request_path=\"nix-transit/sign/attestation\"")"
}

echo "## avant"
metriques
echo "## p0 (sous la limite)"
cas p0 900000
sleep 15
lire p0
metriques
echo "## p1 (entre la limite et le lot)"
cas p1 1000712
sleep 15
lire p1
metriques
echo "## refus dans le journal de Loki"
grep -o "max entry size '[0-9]*' bytes exceeded[^']*'[^']*' while adding an entry with length '[0-9]*' bytes" "$W/loki.log" | sed 's/^/     /' || echo "     (aucun)"
echo "## journal d'Alloy (avertissements et erreurs, 300 caractères)"
grep -E 'level=(warn|error)' "$W/alloy.log" | cut -c1-300 | sed 's/^/     /' || echo "     (aucun)"
arreter
trap - EXIT
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-perte-banc"
echo "fin : $(date -u +%FT%TZ) ; banc effacé"
