#!/usr/bin/env bash
# Écart de « entrees-scan.sh verif » sur le deb (30/12/2026) : lignes du scan du deb du 29/12 dans Loki, sur 24 h puis 72 h. Lecture seule ; lit controle.key, jamais affichée.
# Attendu écrit avant la lecture, si la fenêtre de 24 h est la cause : 0 et 0 sur 24 h ; au moins 11 et 2 sur 72 h, première ligne du 29/12 après 17:31Z. Usage : bash <ce fichier>
set -uo pipefail; export LC_ALL=C; O=$HOME/.cache/supply-chain-poc/08 S=1798565516; date -u +%FT%TZ
q() { curl -sS --noproxy '*' --max-time 30 --cacert "$O/pki/ca-poc.crt" --cert "$O/pki/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode "query={source=\"journal\", unite=\"entrees-scan.service\"} | json | depot=\"builds/scan/sample-app-deb\" | scanne=\"$S\" | vexDocument$1\"\"" --data-urlencode "start=$(date -u -d "-$2 hours" +%s)" --data-urlencode limit=1000 --data-urlencode direction=forward \
  | jq -r 'if .status == "success" then ([.data.result[]?.values[]?[0] | tonumber / 1e9 | floor] | sort | "\(length) ligne(s), de \(first // 0 | todate) à \(last // 0 | todate)") else "illisible" end'; }
for f in 24 72; do echo "$f h : entrées $(q = $f) ; documents VEX $(q != $f)"; done
