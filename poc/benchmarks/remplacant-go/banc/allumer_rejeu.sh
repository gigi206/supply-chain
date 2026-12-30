#!/usr/bin/env bash
# sc-replay (VM du rejeu indépendant), avec Zot et Forgejo (sc-stockage) si « zot » est donné. SUR ACCORD. Rien n'est écrit dans les VM ; OpenBao et le cluster ne
# sont pas concernés. Seules les VM allumées ici sont éteintes ici (arrêt ACPI, jamais forcé) ; le réseau supply-chain-replay est rendu à son état d'avant.
# Usage : bash <ce fichier> allumer [zot] | eteindre sc-stockage | eteindre tout
set -uo pipefail; export LC_ALL=C; unset SSH_AUTH_SOCK; S=$HOME/.cache/supply-chain-poc RES=supply-chain-replay
M=${MARQUEUR_ESSAI:-$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/rejeu-vm}; v() { virsh -c qemu:///system "$@" < /dev/null; }
r() { ssh -i "$S/10/ssh/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$S/10/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes -o ConnectTimeout=5 replay@192.168.162.14 "$1" < /dev/null; }
code() { curl -s --noproxy '*' --max-time 5 --cacert "$S/08/pki/ca-poc.crt" -o /dev/null -w '%{http_code}' "https://192.168.161.13:$1"; }
allumer() {
  local a l b=2048 d x m c f; a=$(v list --name) || { echo "virsh illisible"; exit 1; }; [ -z "$(tr -d '\n' <<< "$a")" ] || { echo "une VM est déjà allumée : $(paste -sd' ' <<< "$a")"; exit 1; }
  [ ! -e "$M" ] || { echo "marqueur présent : $M ; état à relire"; exit 1; }; l=(sc-replay); [ "${1:-}" != zot ] || l+=(sc-stockage)
  for x in "${l[@]}"; do m=$(v dominfo "$x" | awk '/^Max memory/ {print int($3 / 1024)}'); [ "${m:-0}" -gt 0 ] || { echo "mémoire de $x illisible"; exit 1; }; b=$((b + m)); done
  d=$(free -m | awk '/^Mem/{print $NF}'); echo "mémoire : $d Mo disponibles, $b exigés"; [ "$d" -ge "$b" ] || exit 1
  : > "$M"; v net-list --name | grep -x "$RES" > /dev/null || { v net-start "$RES" || exit 1; echo "reseau" >> "$M"; }
  echo "allumage $(date -u +%FT%TZ)"; for x in "${l[@]}"; do v start "$x" || exit 1; echo "$x" >> "$M"; done
  for _ in $(seq 60); do x=$(r '/usr/local/go/bin/go version; df -BM --output=avail / | tail -1; test -s ~/vsa/cosign.key && echo clé présente' 2> /dev/null) && break; sleep 3; done
  [ -n "${x:-}" ] || { echo "sc-replay injoignable"; exit 1; }; echo "sc-replay : $(paste -sd' ' <<< "$x"), $(date -u +%FT%TZ)"; [ "${1:-}" = zot ] || return 0
  for _ in $(seq 80); do c=$(code 5000/v2/) f=$(code 3000/api/healthz); [ "$c $f" = "200 200" ] && break; sleep 5; done; echo "Zot $c, Forgejo $f, $(date -u +%FT%TZ)"; [ "$c $f" = "200 200" ]; }
eteindre() {
  local x l; [ -s "$M" ] || { echo "aucune VM allumée par ce script"; exit 1; }; case ${1:-} in tout) l=$(grep -vx reseau "$M") ;; sc-stockage) l=$(grep -x sc-stockage "$M") ;; *) echo "eteindre sc-stockage|tout"; exit 2 ;; esac
  for x in $l; do v list --name | grep -x "$x" > /dev/null && v shutdown "$x"; done
  for x in $l; do for _ in $(seq 75); do v list --name | grep -x "$x" > /dev/null || break; sleep 4; done; v list --name | grep -x "$x" > /dev/null && { echo "$x encore allumée, rien forcé"; exit 1; }; sed -i "/^$x$/d" "$M"; done
  if [ "$1" = tout ]; then ! grep -qx reseau "$M" || v net-destroy "$RES"; rm -- "$M"; fi; echo "VM encore allumées : [$(v list --name | paste -sd' ' | xargs)] à $(date -u +%FT%TZ)"; }
case ${1:-} in allumer|eteindre) "$@" ;; *) sed -n 2,4p "$0"; exit 64 ;; esac
