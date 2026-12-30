#!/usr/bin/env bash
# Allumage de sc-replay (VM du rejeu indépendant), avec Zot (sc-stockage) si « zot » est donné. SUR ACCORD. Rien n'est écrit dans les VM.
# Refus si une VM est déjà allumée. OpenBao et le cluster ne sont pas concernés.      Usage : bash <ce fichier> [zot]
set -uo pipefail; export LC_ALL=C; unset SSH_AUTH_SOCK; V="virsh -c qemu:///system" S=$HOME/.cache/supply-chain-poc
[ -z "$($V list --name | tr -d '\n')" ] || { echo "une VM est déjà allumée : $($V list --name | paste -sd' ')"; exit 1; }
l=(sc-replay); [ "${1:-}" != zot ] || l+=(sc-stockage)
b=2048; for v in "${l[@]}"; do m=$($V dominfo "$v" | awk '/^Max memory/ {print int($3 / 1024)}'); [ "${m:-0}" -gt 0 ] || { echo "mémoire de $v illisible"; exit 1; }; b=$((b + m)); done
d=$(free -m | awk '/^Mem/{print $NF}'); [ "$d" -ge "$b" ] || { echo "mémoire insuffisante : $d Mo disponibles, $b exigés"; exit 1; }; echo "mémoire : $d Mo disponibles, $b exigés"
$V net-list --name | grep -qx supply-chain-replay || $V net-start supply-chain-replay; echo "allumage $(date -u +%FT%TZ)"; for v in "${l[@]}"; do $V start "$v" || exit 1; done
r() { ssh -i "$S/10/ssh/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$S/10/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5 replay@192.168.162.14 "$1" < /dev/null; }
for _ in $(seq 60); do x=$(r '/usr/local/go/bin/go version; df -BM --output=avail / | tail -1; test -s ~/vsa/cosign.key && echo clé présente' 2> /dev/null) && break; sleep 3; done
[ -n "${x:-}" ] || { echo "sc-replay injoignable"; exit 1; }; echo "sc-replay : $(paste -sd' ' <<< "$x"), $(date -u +%FT%TZ)"
[ "${1:-}" = zot ] || exit 0
for _ in $(seq 80); do c=$(curl -s --noproxy '*' --max-time 5 --cacert "$S/08/pki/ca-poc.crt" -o /dev/null -w '%{http_code}' https://192.168.161.13:5000/v2/); f=$(curl -s --noproxy '*' --max-time 5 --cacert "$S/08/pki/ca-poc.crt" -o /dev/null -w '%{http_code}' https://192.168.161.13:3000/); [ "$c" = 200 ] && [ "$f" = 200 ] && break; sleep 5; done
echo "Zot $c, Forgejo $f, $(date -u +%FT%TZ)"; [ "$c" = 200 ] && [ "$f" = 200 ]
