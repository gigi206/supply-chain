#!/usr/bin/env bash
# Brique 16, Debian 12, RV : rejeu du deb bookworm ca044da7 dans sc-replay et VSA. GÉNÉRÉ par d12-rv-copie.py : en-tête
# (rejeu-d12-entete.sh) + fonctions v() à etape_lire_vsa de poc/bricks/07d-deb-go126/rejeu-go-4.sh (remplacements listés dans
# resultats/d12-rv-copie.diff) + pied (rejeu-d12-pied.sh). Ne pas éditer à la main : modifier l'en-tête, le pied ou le générateur.
# Dessin et prédictions : resultats/d12-rv-dessin.md. Étapes, chacune sur accord nommé du propriétaire (envois de RV) :
#   transporter, verifier, repetition, vsa_essai   envoi 3 (lectures anonymes de Zot et de Forgejo ; sudo dans la VM ; rien signé)
#   rebuild                                        envoi 4 (virsh domif-setlink : lien coupé)
#   vsa, pousser_vsa, lire_vsa                     envoi 6, après la poussée git (envoi 5) qui fige la politique
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/rejeu-d12.sh <étape>   (journal : resultats/d12-rv-<étape>.log,
#   refusé s'il existe ; adresses de Zot et de la VM masquées)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/rv
# sujet et invocation lus dans le journal de D2, jamais recopiés
DEB_DIGEST=$(sed -n 's/^ *publiée : [^ ]*builds\/sample-app-deb12@\(sha256:[0-9a-f]\{64\}\) .*/\1/p' "$R/d12-d2-build.log")
INVOCATION=$(sed -n 's/^ *uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p' "$R/d12-d2-build.log")
[[ $DEB_DIGEST =~ ^sha256:[0-9a-f]{64}$ && $INVOCATION =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] \
  || { echo "REFUS : sujet ou invocation illisibles dans d12-d2-build.log" >&2; exit 1; }
DEB_SUJET=builds/sample-app-deb12@$DEB_DIGEST
ZOT=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\).*/\1/p' "$h/../08-trust-plane/commun.sh")   # Zot depuis l'hôte, lecture anonyme
VM_IP=$(sed -n 's/^VM_IP=//p' "$h/../10-independent-replay/replay.sh")
[[ $ZOT =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+:[0-9]+$ && $VM_IP =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]] \
  || { echo "REFUS : REG_HOTE (commun.sh de la 08) ou VM_IP (replay.sh de la 10) illisibles" >&2; exit 1; }
CA=$HOME/.cache/supply-chain-poc/10/ca-poc.crt                                  # copie publique de la CA du PoC (brique 10)
URL_TSA=http://timestamp-authority.tsa.svc.cluster.local:3000/api/v1/timestamp   # identifiant de la TSA (replay.sh de la 10)
R08=$h/../08-trust-plane/resultats                    # clé publique de Chains et chaîne de la TSA
VM=sc-replay
REG_NOM=sc-stockage.poc.test:5000                    # nom du registre dans la provenance (sujet), repris dans la VSA
TYPE_VSA=https://slsa.dev/verification_summary/v1
ATTENTE_HORS_LIGNE=${ATTENTE_HORS_LIGNE:-1200}       # secondes lien coupé ; le rebuild doit finir avant le rétablissement
SSH_DIR=$HOME/.cache/supply-chain-poc/10/ssh
SSH_OPTS=(-i "$SSH_DIR/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$SSH_DIR/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur() { ssh "${SSH_OPTS[@]}" "replay@$VM_IP" "$@"; }
vider() { # chemin littéral sous ~/.cache/supply-chain-poc/16/rv seulement (jamais une variable vide ni un autre dossier)
  case $1 in "$HOME"/.cache/supply-chain-poc/16/rv/?*) find "$1" -delete 2> /dev/null || true ;; *) echo "REFUS : vider $1" >&2; exit 1 ;; esac
}
