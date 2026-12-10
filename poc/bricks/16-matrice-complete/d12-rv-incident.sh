#!/usr/bin/env bash
# Brique 16, Debian 12, RV : incident du 09/12 (sc-stockage sans bail DHCP, nœud Ready=Unknown depuis 2026-12-09T19:45:36Z),
# envoi B. Accord du propriétaire : « Redémarrer (Reco.) », question 2026-12-10T17:44:50Z, réponse 18:26:32Z.
# Modèle : le précédent du 03/12 (poc/bricks/17-hermeticity-trace/resultats/sc-stockage-diagnostic.log). Prédictions B-1 à B-6 :
# resultats/d12-rv-dessin.md (517656d9).
#   1. virsh reboot sc-stockage (ACPI), SANS destroy ni reset de repli ; attente du bail DHCP puis du ssh, 300 s au plus en tout ;
#      sinon arrêt (code 1) et question au propriétaire.
#   2. contrôles par ssh, compte poc, SANS sudo (clé et known_hosts de la 08) : démarrage, services, unités en échec, df, noyau.
#   3. depuis l'hôte : nœud Ready (300 s au plus), Zot /v2/ et Grafana /api/health, manifeste de ca044da7 (lecture anonyme).
#   4. cause, par ssh, sans sudo : journal du démarrage précédent du 09/12 19:15Z au 09/12 20:15Z (réseau, DHCP, mises à jour,
#      kubelet) et historique d'apt depuis le 03/12 ; sorties masquées (adresses, MAC).
# Aucune IP littérale : adresse de sc-stockage = hôte de REG_HOTE (commun.sh de la 08, non sourcé). Aucun correctif durable.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-rv-incident.sh redemarrer
#   journal : resultats/d12-rv-incident-redemarrer.log, refusé s'il existe.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
O=$HOME/.cache/supply-chain-poc/08
REG_HOTE=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\).*/\1/p' "$h/../08-trust-plane/commun.sh")
[[ $REG_HOTE =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$ ]] || { echo "REFUS : REG_HOTE illisible" >&2; exit 1; }
IP_ST=${REG_HOTE%:*}
CA=$O/pki/ca-poc.crt
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5)
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
VM=sc-stockage NET=supply-chain-poc
DEB=builds/sample-app-deb12@$(sed -n 's/^ *publiée : [^ ]*builds\/sample-app-deb12@\(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$R/d12-d2-build.log")
[[ $DEB =~ @sha256:[0-9a-f]{64}$ ]] || { echo "REFUS : digest du deb illisible" >&2; exit 1; }
v() { virsh -c qemu:///system "$@"; }
sur() { ssh "${SSH_OPTS[@]}" "poc@$IP_ST" "$@"; }
bail() { v net-dhcp-leases "$NET" | grep -cw "$VM" || true; }
code_http() { curl -sS -o /dev/null -w '%{http_code}' --max-time 10 --cacert "$CA" "$@" 2> /dev/null || echo 000; }

etape_redemarrer() {
  local ko=0 debut t r
  echo "## avant : VM $(v domstate --reason "$VM") ; baux de $VM : $(bail) ; nœud : $(kubectl get node "$VM" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>&1)"
  echo "## 1. redémarrage ACPI (virsh reboot), sans repli"
  v reboot "$VM"
  debut=$SECONDS
  until [ "$(bail)" -ge 1 ]; do [ $((SECONDS - debut)) -lt 300 ] || break; sleep 3; done
  if [ "$(bail)" -ge 1 ]; then echo "OK   B-2 bail DHCP de $VM revenu, $((SECONDS - debut)) s après le reboot"; else echo "KO   bail DHCP absent après 300 s : arrêt, rien forcé"; exit 1; fi
  until sur true 2> /dev/null; do [ $((SECONDS - debut)) -lt 300 ] || break; sleep 3; done
  if sur true 2> /dev/null; then echo "OK   B-1 ssh de $VM revenu, $((SECONDS - debut)) s après le reboot (attendu : < 180 s)"; else echo "KO   ssh injoignable après 300 s : arrêt, rien forcé"; exit 1; fi
  echo "## 2. contrôles par ssh (sans sudo)"
  sur bash -s <<'EOS'
echo "démarré : $(uptime -s) ; noyau : $(uname -r)"
for u in rke2-agent zot forgejo grafana-server loki alloy prometheus; do echo "$u : $(systemctl is-active "$u" 2>&1)"; done
echo "unités en échec : $(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ')"
df -h --output=target,pcent / | tail -1
EOS
  echo "## 3. depuis l'hôte"
  t=$SECONDS
  until [ "$(kubectl get node "$VM" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2> /dev/null)" = True ]; do
    [ $((SECONDS - t)) -lt 300 ] || break; sleep 5
  done
  r=$(kubectl get node "$VM" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status} depuis {.status.conditions[?(@.type=="Ready")].lastTransitionTime}' 2>&1)
  if [[ $r == True* ]]; then echo "OK   B-2 nœud $VM Ready=$r"; else echo "KO   nœud $VM : $r"; ko=1; fi
  r=$(code_http "https://$REG_HOTE/v2/"); if [ "$r" = 200 ]; then echo "OK   B-4 Zot /v2/ : $r"; else echo "KO   B-4 Zot /v2/ : $r"; ko=1; fi
  r=$(code_http "https://$IP_ST:3001/api/health"); if [ "$r" = 200 ]; then echo "OK   B-4 Grafana /api/health : $r"; else echo "KO   B-4 Grafana /api/health : $r"; ko=1; fi
  r=$(code_http -I -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/${DEB%@*}/manifests/${DEB#*@}")
  if [ "$r" = 200 ]; then echo "OK   B-5 manifeste ${DEB:0:40}… servi : $r"; else echo "KO   B-5 manifeste du deb : $r"; ko=1; fi
  echo "## 4. cause (lecture, sans sudo) : journal du démarrage précédent, 09/12 19:15Z-20:15Z"
  sur bash -s <<'EOS'
echo "démarrages connus : $(journalctl --list-boots --no-pager 2>/dev/null | grep -c . || true)"
journalctl -b -1 --since '2026-12-09 19:15:00 UTC' --until '2026-12-09 20:15:00 UTC' -o short-iso --no-pager 2>&1 \
  | grep -i -E 'dhcp|networkd|network|carrier|lease|link|apt|unattended|upgrade|reexec|kubelet|rke2|No journal|not seeing|permission' | head -150
echo "### historique d'apt depuis le 03/12"
for f in /var/log/apt/history.log /var/log/apt/history.log.1; do [ -r "$f" ] && cat "$f"; done 2>/dev/null \
  | awk '/^Start-Date: / {keep = ($2 >= "2026-12-03")} keep && /^(Start-Date|Commandline|Upgrade|Install): /' | cut -c1-400
EOS
  echo "## après : VM $(v domstate --reason "$VM") ; baux de $VM : $(bail)"
  if [ $ko = 0 ]; then echo "bilan : service rétabli"; else echo "bilan : au moins un KO"; exit 1; fi
}

[ "${1:-}" = redemarrer ] || { echo "usage : $0 redemarrer" >&2; exit 2; }
L=$R/d12-rv-incident-redemarrer.log
[ ! -e "$L" ] || { echo "REFUS : $L existe" >&2; exit 1; }
IP_RE='\b([0-9]{1,3}\.){3}[0-9]{1,3}\b'
{
  echo "# d12-rv-incident.sh redemarrer, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  set +e
  ( set -e; etape_redemarrer ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -E -e "s#$IP_RE#[adresse]#g" -e 's#([0-9a-f]{2}:){5}[0-9a-f]{2}#[mac]#g' -e "s#$HOME#~#g" \
    -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
