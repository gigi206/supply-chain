#!/usr/bin/env bash
# Brique 16, Debian 12, RV : incident du 09/12 (sc-stockage sans bail DHCP, nœud Ready=Unknown depuis 2026-12-09T19:45:36Z),
# envoi B. Accord du propriétaire : « Redémarrer (Reco.) », question 2026-12-10T17:44:50Z, réponse 18:26:32Z.
# Modèle : le précédent du 03/12 (poc/bricks/17-hermeticity-trace/resultats/sc-stockage-diagnostic.log). Prédictions B-1 à B-6 :
# resultats/d12-rv-dessin.md (517656d9). Corrigé après la relecture du conseiller (après 1f3d937d) : trois étapes à journal
# séparé, garde avant le reboot, --mode acpi, contrôles après Ready avec reprise bornée, masquage jeton|token et IPv6.
#   redemarrer  GARDE : refus (code 1, rien fait) si le bail de sc-stockage est revenu ou si le nœud est Ready=True. Sinon
#               virsh reboot --mode acpi, SANS destroy ni reset de repli ; attente du bail puis du ssh (300 s au plus en tout),
#               puis du nœud Ready (300 s au plus) ; sinon arrêt (code 1), rien forcé.
#   controler   lecture seule : nœud Ready ; Zot /v2/, Grafana /api/health et manifeste de ca044da7 (lecture anonyme ; 120 s de
#               reprise au plus) ; par ssh, compte poc, SANS sudo : démarrage, noyau, services, unités en échec, df.
#   cause       lecture seule, par ssh, sans sudo : journal du démarrage précédent du 09/12 19:15Z au 09/12 20:15Z (réseau, DHCP,
#               mises à jour, kubelet) et historique d'apt depuis le 03/12. Journal système illisible sans sudo : écrit tel
#               quel, sudo jamais ajouté.
# Aucune IP littérale : adresse de sc-stockage = hôte de REG_HOTE (commun.sh de la 08, non sourcé). Aucun correctif durable.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-rv-incident.sh <redemarrer|controler|cause>
#   journal : resultats/d12-rv-incident-<étape>.log, refusé s'il existe ; adresses, MAC, IPv6 et lignes jeton|token masquées.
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
bail() { local n; n=$(v net-dhcp-leases "$NET" | grep -cw "$VM" || true); echo "${n:-0}"; }
pret() { kubectl get node "$VM" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2> /dev/null || true; }
code_http() { curl -sS -o /dev/null -w '%{http_code}' --max-time 10 --cacert "$CA" "$@" 2> /dev/null || echo 000; }
http_200() { # libellé url [options curl…] : 200 attendu, reprise toutes les 5 s pendant 120 s au plus
  local l=$1 t=$SECONDS r; shift
  until r=$(code_http "$@"); [ "$r" = 200 ]; do [ $((SECONDS - t)) -lt 120 ] || break; sleep 5; done
  if [ "$r" = 200 ]; then echo "OK   $l : $r ($((SECONDS - t)) s)"; else echo "KO   $l : $r après 120 s"; return 1; fi
}

etape_redemarrer() {
  local debut b p
  b=$(bail); p=$(pret)
  echo "## avant : VM $(v domstate --reason "$VM") ; baux de $VM : $b ; nœud Ready=$p"
  if [ "$b" -ge 1 ] || [ "$p" = True ]; then echo "REFUS : $VM semble déjà rétablie (bail $b, Ready=$p) : aucun reboot, question au propriétaire"; exit 1; fi
  echo "## redémarrage ACPI (virsh reboot --mode acpi), sans repli"
  v reboot "$VM" --mode acpi
  debut=$SECONDS
  until [ "$(bail)" -ge 1 ]; do [ $((SECONDS - debut)) -lt 300 ] || break; sleep 3; done
  if [ "$(bail)" -ge 1 ]; then echo "OK   B-2 bail DHCP de $VM revenu, $((SECONDS - debut)) s après le reboot"; else echo "KO   bail DHCP absent après 300 s : arrêt, rien forcé"; exit 1; fi
  until sur true 2> /dev/null; do [ $((SECONDS - debut)) -lt 300 ] || break; sleep 3; done
  if sur true 2> /dev/null; then echo "OK   B-1 ssh de $VM revenu, $((SECONDS - debut)) s après le reboot (attendu : < 180 s)"; else echo "KO   ssh injoignable après 300 s : arrêt, rien forcé"; exit 1; fi
  debut=$SECONDS
  until [ "$(pret)" = True ]; do [ $((SECONDS - debut)) -lt 300 ] || break; sleep 5; done
  if [ "$(pret)" = True ]; then echo "OK   B-2 nœud $VM Ready=True, $((SECONDS - debut)) s après le retour du ssh"; else echo "KO   nœud $VM Ready=$(pret) après 300 s"; exit 1; fi
  echo "## après : VM $(v domstate --reason "$VM") ; baux de $VM : $(bail)"
}

etape_controler() {
  local ko=0
  echo "nœud $VM : Ready=$(kubectl get node "$VM" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status} depuis {.status.conditions[?(@.type=="Ready")].lastTransitionTime}' 2>&1)"
  [ "$(pret)" = True ] || ko=1
  http_200 "B-4 Zot /v2/" "https://$REG_HOTE/v2/" || ko=1
  http_200 "B-4 Grafana /api/health" "https://$IP_ST:3001/api/health" || ko=1
  http_200 "B-5 manifeste ${DEB:0:40}…" -I -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/${DEB%@*}/manifests/${DEB#*@}" || ko=1
  echo "## par ssh (sans sudo)"
  sur bash -s <<'EOS'
echo "démarré : $(uptime -s) ; noyau : $(uname -r)"
for u in rke2-agent zot forgejo grafana-server loki alloy prometheus; do echo "$u : $(systemctl is-active "$u" 2>&1)"; done
echo "unités en échec : $(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ')"
df -h --output=target,pcent / | tail -1
EOS
  if [ $ko = 0 ]; then echo "bilan : service rétabli"; else echo "bilan : au moins un KO"; exit 1; fi
}

etape_cause() {
  sur bash -s <<'EOS'
echo "démarrages connus : $(journalctl --list-boots --no-pager 2>/dev/null | grep -c . || true)"
j=$(journalctl -b -1 --since '2026-12-09 19:15:00 UTC' --until '2026-12-09 20:15:00 UTC' -o short-iso --no-pager 2>&1)
if grep -q -i 'not seeing messages from other users and the system' <<< "$j"; then
  echo "journal système illisible sans sudo (sudo non ajouté) ; lignes visibles : $(grep -c . <<< "$j" || true)"
fi
echo "### journal -b -1, 09/12 19:15Z-20:15Z, filtré (réseau, DHCP, mises à jour, kubelet)"
grep -i -E 'dhcp|networkd|network|carrier|lease|link|apt|unattended|upgrade|reexec|kubelet|rke2' <<< "$j" | head -150
echo "### historique d'apt depuis le 03/12"
for f in /var/log/apt/history.log /var/log/apt/history.log.1; do [ -r "$f" ] && cat "$f"; done 2>/dev/null \
  | awk '/^Start-Date: / {keep = ($2 >= "2026-12-03")} keep && /^(Start-Date|Commandline|Upgrade|Install): /' | cut -c1-400
EOS
}

masquer() { # lignes jeton|token entières, IPv4, MAC, IPv6 (« :: »), $HOME, adresses électroniques
  sed -u -E -e '/jeton|token/I c\[ligne masquée : motif jeton|token]' \
    -e 's#\b([0-9]{1,3}\.){3}[0-9]{1,3}\b#[adresse]#g' -e 's#([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}#[mac]#g' \
    -e 's#[0-9a-fA-F:]*::[0-9a-fA-F:]*#[adresse6]#g' -e "s#$HOME#~#g" \
    -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'
}

e=${1:-}
case $e in redemarrer|controler|cause) ;; *) echo "usage : $0 <redemarrer|controler|cause>" >&2; exit 2 ;; esac
L=$R/d12-rv-incident-$e.log
[ ! -e "$L" ] || { echo "REFUS : $L existe" >&2; exit 1; }
{
  echo "# d12-rv-incident.sh $e, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  set +e
  ( set -e; "etape_$e" ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | masquer | tee "$L"
exit "${PIPESTATUS[0]}"
