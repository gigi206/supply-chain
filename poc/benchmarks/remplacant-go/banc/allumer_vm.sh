#!/usr/bin/env bash
# Allumage des trois VM, puis Alloy ; OpenBao n'est pas descellé.
set -uo pipefail; export LC_ALL=C KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
V="virsh -c qemu:///system"; S=$HOME/.cache/supply-chain-poc/08; k() { kubectl --request-timeout=10s "$@"; }
sur() { ssh -i $S/ssh/id_ed25519 -o UserKnownHostsFile=$S/ssh/known_hosts -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=8 poc@192.168.161.$1 "$2" </dev/null; }
[ "$(free -m | awk '/^Mem/{print $NF}')" -ge 37172 ] || { echo "mémoire insuffisante"; exit 1; }
[ -z "$($V list --name | tr -d '\n')" ] || { echo "une VM est déjà allumée"; $V list --name; exit 1; }
t0=$(date -u +%FT%TZ); echo "allumage $t0"; for v in sc-stockage sc-confiance sc-build; do $V start $v; sleep 8; done
for _ in $(seq 100); do n=$(k get nodes -o json 2>/dev/null | jq --arg t "$t0" '[.items[]|select(any(.status.conditions[];.type=="Ready" and .status=="True" and .lastHeartbeatTime>$t))]|length'); [ "$n" = 3 ] && break; sleep 5; done
echo "nœuds prêts, battement postérieur à l'allumage : ${n:-0} à $(date -u +%FT%TZ)"; [ "$n" = 3 ] || exit 1
for _ in $(seq 60); do c=$(k get pods -n kube-system -l k8s-app=cilium -o json | jq --arg t "$t0" '[.items[]|select(any(.status.conditions[];.type=="Ready" and .status=="True" and .lastTransitionTime>=$t))]|length'); [ "$c" = 3 ] && break; sleep 5; done
echo "Cilium prêt : ${c:-0} agents à $(date -u +%FT%TZ)"; [ "$c" = 3 ] || exit 1
e=$(date +%s); sur 13 'sudo systemctl restart alloy && systemctl is-active alloy zot forgejo | paste -sd" "' || exit 1; echo "Alloy relancé à $(date -u -d @$e +%FT%TZ)"
for _ in $(seq 60); do l=$(sur 13 'curl -s http://127.0.0.1:12345/metrics' | awk '$1 ~ /^loki_process_custom_evenements_lignes_total/ {s += $NF} END {print int(s)}'); [ "${l:-0}" -gt 0 ] && break; sleep 5; done
echo "lignes d'événements transmises : ${l:-0} ; erreurs de l'observateur : $(sur 13 "sudo journalctl -u alloy --since @$e -o cat" | grep -c -E 'event watcher exited with error|failed to start informers')"
echo "sc-build, Mio libres : $(sur 12 "df -m / | awk 'NR==2{print \$4}'")"
echo "jobs de scan créés depuis l'allumage : $(k get jobs -n scan -o json | jq -c --arg t "$t0" '[.items[]|select(.metadata.creationTimestamp>=$t)|.metadata.name]')"
k get cronjob -n scan -o json | jq -r '.items[]|"\(.metadata.name) délai=\(.spec.startingDeadlineSeconds) dernier=\(.status.lastScheduleTime)"'
free -m | awk '/^Mem/{print $NF" Mo sur l’hôte"}'
