#!/usr/bin/env bash
# Tâche prefetch-gomod à sec (tache/fermer-gomod.yaml, tache.py) : espaces de noms du poste seulement, aucun cluster, aucun registre, aucun script de brique.
#   tache.sh rendre | racine | passage <n> | passage_s4b <n> | cas | comparer <n> <n> | consommer [passage] [avec-bom] | cachemod [passage]
#            | assemblage [passage] [avec-bom] | chemin | essais | verif | comparer_rendus <rendu a> <rendu b>
#            | passage_forgejo <n> | pod | repetition_pod <n>   (pod d'essai : prédiction sur le miroir de Forgejo, rendu ; pod.sh le lance)
#            | pod_publier   (second pod, publier-fermeture : rendu ; répétition par sbom.sh pod2, lancement par pod.sh)
#            | a_signer <dossier> | cm_egale | egale_signee | ecarts_taches | scripts   (aides de signature.sh, signature locale)
set -euo pipefail
cd "$(dirname "$0")"
PY="/usr/bin/python3 -I tache.py"
case ${1:-} in
  rendre|racine) $PY "$@" ;;
  passage|passage_s4b|passage_forgejo|repetition_pod|cas) /usr/bin/unshare -rmpf --kill-child $PY "$@" ;;                         # réseau du poste
  consommer|essais|cachemod|chemin|assemblage) /usr/bin/unshare -rnmpf --kill-child $PY "$@" ;;   # hors réseau
  verif|comparer_rendus|pod|pod_publier|a_signer|cm_egale|egale_signee|ecarts_taches|scripts) $PY "$@" ;;
  comparer) TACHE_ORAS=$(mise exec -- which oras) /usr/bin/unshare -rn $PY "$@" ;;
  *) sed -n '2,7p' "$0"; exit 2 ;;
esac
