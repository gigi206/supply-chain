#!/usr/bin/env bash
# Tâche fermer-gomod à sec (tache.py) : espaces de noms du poste seulement, aucun cluster, aucun registre, aucun script de brique.
#   tache.sh rendre | racine | passage <n> | cas | comparer <n> <n> | consommer | essais
set -euo pipefail
cd "$(dirname "$0")"
PY="/usr/bin/python3 -I tache.py"
case ${1:-} in
  rendre|racine) $PY "$@" ;;
  passage|cas) /usr/bin/unshare -rmpf --kill-child $PY "$@" ;;          # réseau du poste (proxy.golang.org)
  consommer|essais|cachemod|chemin)/usr/bin/unshare -rnmpf --kill-child $PY "$@" ;;    # hors réseau
  verif) $PY "$@" ;;
  comparer) TACHE_ORAS=$(mise exec -- which oras) /usr/bin/unshare -rn $PY "$@" ;;
  *) sed -n '2,3p' "$0"; exit 2 ;;
esac
