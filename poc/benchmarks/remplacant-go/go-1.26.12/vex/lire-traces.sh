#!/usr/bin/env bash
# Traces de la signature du VEX de 96f729be, dans Loki, avant l'extinction. Lecture seule ; lit controle.key, jamais affichée. Aucun corps de ligne d'OpenBao
# n'est montré. Attendus écrits avant la lecture : OpenBao journalise requête et réponse, soit 2 lignes par appel (vu le 29/12, une session par document).
# Usage : DEPUIS=<epoch d'avant la signature> bash <ce fichier>
set -uo pipefail; export LC_ALL=C; O=$HOME/.cache/supply-chain-poc/08; D=${DEPUIS:?epoch}; N=0 KO=0
lignes() { curl -sS --noproxy '*' --max-time 30 --cacert "$O/pki/ca-poc.crt" --cert "$O/pki/controle.crt" --key "$O/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range \
  --data-urlencode "query=$1" --data-urlencode "start=$D" --data-urlencode limit=1000 | jq -r 'if .status == "success" then ([.data.result[]?.values[]?] | length) else "illisible" end' 2> /dev/null || echo illisible; }
att() { local n; N=$((N + 1)); for _ in $(seq 12); do n=$(lignes "$2"); [ "$n" = "$3" ] && break; sleep 5; done; if [ "$n" = "$3" ]; then echo "OK   $1 : $n"; else echo "KO   $1 : ${n:-illisible} (attendu $3)"; KO=$((KO + 1)); fi; }
echo "# lire-traces.sh, $(date -u +%FT%TZ), depuis $(date -u -d "@$D" +%FT%TZ)"
B='{espace="openbao", pod="openbao-0"}' Z='{noeud="sc-stockage", source="audit-zot"}'
echo "témoins, lignes lues (1000 au plus) : OpenBao $(lignes "$B"), audit de Zot $(lignes "$Z")"
att "OpenBao, connexion de proprietaire" "$B |= \"auth/userpass/login/proprietaire\" |= \"\\\"type\\\":\"" 2
att "OpenBao, signature par la clé vex" "$B |= \"transit/sign/vex\"" 2
att "OpenBao, session de proprietaire révoquée (journal du serveur)" "$B |= \"revoked lease\" |= \"auth/userpass/login/proprietaire\"" 1
att "Zot, manifeste écrit par poc-vex dans builds/vex/sample-app" "$Z |= \"poc-vex\" |= \"PUT\" |= \"/v2/builds/vex/sample-app/manifests/\"" 1
att "Zot, autres écritures de poc-vex" "$Z |= \"poc-vex\" |= \"PUT\" != \"/v2/builds/vex/sample-app/\"" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; [ "$KO" = 0 ]
