#!/usr/bin/env bash
# Brique 16, Debian 12, RV (rejeu de ca044da7 dans sc-replay et VSA), envoi 7 : arrêt de sc-replay puis de son réseau.
# Accord du propriétaire : « Lancer l'envoi 7 (Reco.) », question 2026-12-10T20:09:53Z, réponse 20:10:09Z.
# Prédictions RV-43 à RV-47 : resultats/d12-rv-dessin.md (3f9e21a3, retouches 3cede5b1).
# Modèle : etape_arreter de poc/bricks/07d-deb-go126/rejeu-go-releve.sh (lignes 36 à 47) et etat() de d12-rv-domaine.sh,
# sans grep -q en bout de tube. Ni d12-rv-domaine.sh ni la 07d ne sont touchés.
# Corrigé après la relecture du conseiller (après d644731c) : --mode acpi explicite (sans lui, libvirt choisit la méthode).
#   virsh sur l'hôte seulement (-c qemu:///system) : net-info, domstate, dominfo, list --name, domid des VM sc-*, avant et
#   après ; shutdown --mode acpi de sc-replay si elle tourne, attente de 120 s au plus, AUCUN destroy de repli ; net-destroy du
#   réseau seulement si la VM est « shut off » et le réseau actif. Aucun ssh, rien dans la VM, le cluster ni Zot.
# Usage (racine du dépôt) : ACCORD="Lancer l'envoi 7 (Reco.)" bash poc/bricks/16-matrice-complete/d12-rv-arreter.sh
#   journal : resultats/d12-rv-arreter.log, refusé s'il existe.
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
VM=sc-replay NET=supply-chain-replay
ATTENTE=120
v() { virsh -c qemu:///system "$@"; }
# grep sans -q : il lit toute la sortie de virsh (pas de SIGPIPE pris pour « absent » sous pipefail)
tourne() { v list --name | grep -x "$VM" > /dev/null; }
vm_poc() { { v list --name | grep -E '^sc-' || true; } | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done; }
autres() { { v list --name | grep -E '^sc-' | grep -vx "$VM" || true; } | while read -r n; do printf '%s=%s ' "$n" "$(v domid "$n")"; done; }

etat() {
  echo "## $1 : réseau $NET $(v net-info "$NET" | awk '/^Active/ {print $2}') ; VM $VM $(v domstate "$VM") ; autostart $(v dominfo "$VM" | awk '/^Autostart/ {print $2}')"
  echo "## VM du PoC $1 : $(vm_poc)"
}

etape_arreter() {
  local avant apres debut d
  etat avant
  avant=$(autres)
  if tourne; then
    v shutdown "$VM" --mode acpi
    debut=$SECONDS
    while tourne; do
      if [ $((SECONDS - debut)) -ge $ATTENTE ]; then
        echo "KO   $VM tourne encore après $((SECONDS - debut)) s : réseau laissé actif, rien forcé"
        etat après
        return 1
      fi
      sleep 2
    done
    d=$((SECONDS - debut))
  else
    echo "ÉCART $VM déjà arrêtée au départ : pas de shutdown"
  fi
  # la boucle s'arrête aussi si virsh échoue : l'état est relu avant de toucher au réseau
  if [ "$(v domstate "$VM")" != "shut off" ]; then
    echo "KO   $VM n'est pas « shut off » ($(v domstate "$VM" 2>&1)) : réseau laissé actif, rien forcé"
    etat après
    return 1
  fi
  [ -z "${d:-}" ] || echo "OK   $VM arrêtée $d s après la demande, sans destroy"
  if v net-list --name | grep -x "$NET" > /dev/null; then v net-destroy "$NET"; else echo "ÉCART réseau $NET déjà inactif"; fi
  etat après
  apres=$(autres)
  if [ "$avant" = "$apres" ]; then
    echo "OK   autres VM inchangées : $apres"
  else
    echo "ÉCART autres VM : avant « $avant », après « $apres » ; rien tenté"
    return 1
  fi
}

[ "${ACCORD:-}" = "Lancer l'envoi 7 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire" >&2; exit 1; }
[ "$#" -eq 0 ] || { echo "usage : ACCORD=\"…\" $0" >&2; exit 2; }
L=$R/d12-rv-arreter.log
[ ! -e "$L" ] || { echo "REFUS : $L existe (renommer en -passageN avant de relancer)" >&2; exit 1; }
{
  echo "# d12-rv-arreter.sh, $(date -u '+%Y-%m-%dT%H:%M:%SZ'), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  # pas de « || » autour du sous-shell : set -e y resterait sans effet
  set +e
  ( set -e; etape_arreter ) 2>&1
  rc=$?
  set -e
  echo "# fin $(date -u '+%Y-%m-%dT%H:%M:%SZ'), code $rc"
  exit $rc
} | sed -u -e "s#$HOME#~#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g' | tee "$L"
exit "${PIPESTATUS[0]}"
