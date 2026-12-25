#!/usr/bin/env bash
# Lance mutations.py enfermé : neutraliser un refus de chemin ou de taille peut faire écrire hors du dossier ou manger la mémoire.
# bwrap : tout en lecture seule sauf le dossier de travail, /tmp jetable, aucun réseau. systemd-run : 6 Go au plus en tout, sans échange ; mutations.py borne chaque processus à 4 Go d’adresses.
# Usage : jouer.sh [journal]
set -euo pipefail
ici=$(cd "$(dirname "$0")" && pwd)
source "$ici/../go_closure.sh"
T=$HOME/.cache/supply-chain-argo-l3/remplacant-go/mutations-go
mkdir -p "$T/gocache"
rc=0
systemd-run --user --scope --quiet -p MemoryMax=6G -p MemorySwapMax=0 -p OOMPolicy=continue \
  bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --bind "$T" "$T" --unshare-net --unshare-pid --die-with-parent --chdir "$T" \
  env GO="$GO_CLOSURE" GOCACHE="$T/gocache" PYTHONDONTWRITEBYTECODE=1 python3 -I "$ici/mutations.py" "$ici/../../fermeture" "$T" "$T/journal.txt" || rc=$?
[ -s "$T/journal.txt" ] && cp "$T/journal.txt" "${1:-$ici/../../resultats/mutations-go.txt}"
exit $rc
