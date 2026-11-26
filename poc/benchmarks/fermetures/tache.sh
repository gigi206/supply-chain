#!/usr/bin/env bash
# Tâche prefetch-gomod à sec (tache/fermer-gomod.yaml, tache.py) : espaces de noms du poste seulement, aucun cluster, aucun registre, aucun script de brique.
#   tache.sh rendre | racine | passage <n> | passage_s4b <n> | cas | comparer <n> <n> | consommer [passage] [avec-bom] | cachemod [passage]
#            | assemblage [passage] [avec-bom] | chemin | essais | verif | comparer_rendus <rendu a> <rendu b>
set -euo pipefail
cd "$(dirname "$0")"
PY="/usr/bin/python3 -I tache.py"
case ${1:-} in
  rendre|racine) $PY "$@" ;;
  passage|passage_s4b|cas) /usr/bin/unshare -rmpf --kill-child $PY "$@" ;;                         # réseau du poste
  consommer|essais|cachemod|chemin|assemblage) /usr/bin/unshare -rnmpf --kill-child $PY "$@" ;;   # hors réseau
  verif|comparer_rendus) $PY "$@" ;;
  comparer) TACHE_ORAS=$(mise exec -- which oras) /usr/bin/unshare -rn $PY "$@" ;;
  *) sed -n '2,4p' "$0"; exit 2 ;;
esac
