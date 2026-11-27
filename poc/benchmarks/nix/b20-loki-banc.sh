#!/usr/bin/env bash
# Jalon B20 (27/11/2026), écart Loki (« Relever la limite Loki ») : banc sur un Loki 3.7.9 JETABLE (archive de la 19b en cache,
# sha256 figé dans journalisation.sh), sur la boucle locale, sans TLS. limits_config repris de la 19b (config/loki.yaml), puis
# avec max_line_size: 1MB. Dans chaque cas, un seul envoi : 5 lignes courtes et une ligne JSON de 300 000 octets dans le même
# flux (comme le lot rejeté le 27/11 à 15:58:48Z), puis relecture ; avec 1MB, en plus, une ligne de 1 100 000 octets.
# Usage (racine du dépôt) : poc/benchmarks/nix/b20-loki-banc.sh > poc/benchmarks/nix/resultats/b20-loki-banc.log 2>&1
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
Z=$HOME/.cache/supply-chain-poc/19b/amont/loki-linux-amd64.zip
SHA=17a5fae28ce733b3560c27c76620920b169bd2aea9473947b733b511f92e81dd
CFG19B=../../bricks/19b-journalisation/config/loki.yaml
W=$HOME/.cache/supply-chain-poc/nix-b20-loki
echo "début : $(date -u +%FT%TZ) ; b20-loki-banc.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)…"
[ "$(sha256sum < "$Z" | cut -c1-64)" = "$SHA" ] && echo "archive de Loki : sha256 conforme" || { echo "KO sha256 de l'archive"; exit 1; }
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-loki"; mkdir -p "$W"
python3 -I -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extract("loki-linux-amd64", sys.argv[2])' "$Z" "$W"; chmod +x "$W/loki-linux-amd64"
echo "$("$W/loki-linux-amd64" -version | head -1)"
LIMITES=$(sed -n '/^limits_config:/,/^$/p' "$CFG19B")
echo "limits_config de la 19b :"; sed 's/^/     /' <<<"$LIMITES"
config() { # config <dossier> <ligne en plus dans limits_config, ou vide>
  cat <<EOF
auth_enabled: false
server:
  http_listen_address: 127.0.0.1
  http_listen_port: 31990
  grpc_listen_address: 127.0.0.1
  grpc_listen_port: 31991
  log_level: warn
common:
  instance_addr: 127.0.0.1
  path_prefix: $1
  storage:
    filesystem:
      chunks_directory: $1/chunks
      rules_directory: $1/rules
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
${2:+  $2}
pattern_ingester:
  enabled: false
analytics:
  reporting_enabled: false
EOF
}
pousser() { # pousser <fichier JSON> : code HTTP et message
  local c; c=$(curl -s -o "$W/rep.txt" -w '%{http_code}' -H 'Content-Type: application/json' --data-binary @"$1" http://127.0.0.1:31990/loki/api/v1/push)
  echo "HTTP $c ; $(head -c 300 "$W/rep.txt" | tr '\n' ' ')"
}
compter() { # compter <LogQL> : nombre de lignes rendues sur les 10 dernières minutes
  curl -s -G http://127.0.0.1:31990/loki/api/v1/query_range --data-urlencode "query=$1" --data-urlencode "start=$(( $(date +%s) - 600 ))000000000" \
    --data-urlencode "end=$(( $(date +%s) + 60 ))000000000" --data-urlencode limit=1000 | jq '[.data.result[].values[]] | length'
}
lot() { # lot <cas> <taille de la longue ligne> : 5 lignes courtes et une ligne JSON longue, même flux, un seul envoi
  python3 -I - "$1" "$2" > "$W/lot-$1.json" <<'PY'
import json, sys, time
cas, n = sys.argv[1], int(sys.argv[2])
t = time.time_ns()
longue = json.dumps({"type": "request", "request": {"path": "nix-transit/sign/attestation", "data": {"input": ""}}, "cas": cas})
longue = longue.replace('"input": ""', '"input": "' + "A" * (n - len(longue)) + '"')
vals = [[str(t + i), "courte %d %s" % (i, cas)] for i in range(5)] + [[str(t + 5), longue]]
print(json.dumps({"streams": [{"stream": {"banc": "b20", "cas": cas}, "values": vals}]}))
PY
  echo "     $1 : envoi de 5 courtes et d'une longue de $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))["streams"][0]["values"][5][1]))' "$W/lot-$1.json") octets : $(pousser "$W/lot-$1.json")"
}
demarrer() { # demarrer <nom> <ligne en plus>
  rm -rf -- "$W/$1"; mkdir -p "$W/$1"; config "$W/$1" "${2:-}" > "$W/$1.yaml"
  "$W/loki-linux-amd64" -config.file="$W/$1.yaml" -verify-config > "$W/$1.verif" 2>&1 && echo "== $1 : -verify-config conforme" || { echo "KO $1 : $(tail -1 "$W/$1.verif")"; return 1; }
  "$W/loki-linux-amd64" -config.file="$W/$1.yaml" > "$W/$1.log" 2>&1 & LP=$!
  for _ in $(seq 60); do [ "$(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:31990/ready)" = 200 ] && break; sleep 1; done
  echo "     prêt ; limite effective : $(curl -s http://127.0.0.1:31990/config | grep -E '^  max_line_size(_truncate)?:' | tr -s ' ' | paste -sd';' -)"
}
arreter() { kill "$LP" 2>/dev/null; wait "$LP" 2>/dev/null; }
trap arreter EXIT

demarrer actuel ""
lot l256 300000
sleep 3
echo "     relu : courtes $(compter '{banc="b20", cas="l256"} |= "courte"') sur 5 ; longue $(compter '{banc="b20", cas="l256"} |= "nix-transit/sign/attestation"') sur 1"
echo "     rejet compté par Loki : $(curl -s http://127.0.0.1:31990/metrics | grep -E '^loki_discarded_samples_total\{.*line_too_long' | awk '{print $NF}' | head -1)"
arreter

demarrer releve "max_line_size: 1MB"
lot l1mb 300000
lot l1mb-trop 1100000
sleep 3
echo "     relu (300 000) : courtes $(compter '{banc="b20", cas="l1mb"} |= "courte"') sur 5 ; longue $(compter '{banc="b20", cas="l1mb"} |= "nix-transit/sign/attestation"') sur 1 ; champs JSON lus : $(compter '{banc="b20", cas="l1mb"} | json | request_path="nix-transit/sign/attestation"')"
echo "     relu (1 100 000) : courtes $(compter '{banc="b20", cas="l1mb-trop"} |= "courte"') sur 5 ; longue $(compter '{banc="b20", cas="l1mb-trop"} |= "nix-transit/sign/attestation"') sur 1"
arreter
trap - EXIT
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b20-loki"
echo "fin : $(date -u +%FT%TZ) ; banc effacé"
