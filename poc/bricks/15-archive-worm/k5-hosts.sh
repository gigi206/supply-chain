#!/usr/bin/env bash
# Brique 15, correction de K5 : nom de Zot sur sc-stockage. Accord du propriétaire : « Corrige et reprends », 04/12/2026 (20:25:28Z),
# sur la question « Je corrige /etc/hosts de sc-stockage (sudo) et je reprends K5 ? ». Prédictions B1 à B5 : resultats/k5c-predictions.md.
#   avant      sha256 de /etc/hosts, ligne 8, getent des deux noms, hostname -f, sockets en écoute sur 127.0.1.1 (arrêt s'il y en a),
#              copie d'origine dans le cache de l'hôte (~/.cache/supply-chain-poc/15/k5/hosts-origine)
#   corriger   sudo sur la VM : copie /etc/hosts.avant-k5, puis la seule ligne 8 remplacée si elle vaut l'attendu (arrêt sinon)
#   apres      mêmes lectures ; connexion TCP par le nom au port 5000 depuis le nœud, sans sudo
#   reprise    journal k5-pose.log copié, pod de l'opérateur supprimé (son Deployment en recrée un), puis k5-pose.sh pose lecture
#   restaurer  NON LANCÉ ici (J7 ou sur demande) : /etc/hosts.avant-k5 reposé, prouvé par l'empreinte d'origine
# /etc/hosts est géré par cloud-init (manage_etc_hosts) : la correction est défaite au prochain démarrage de la VM.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/15-archive-worm/k5-hosts.sh avant corriger apres reprise
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/15/k5
O=$HOME/.cache/supply-chain-poc/08
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
sur_stockage() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 "$@" </dev/null; }
LIGNE_AVANT='127.0.1.1 sc-stockage.poc.test sc-stockage'
LIGNE_APRES='192.168.161.13 sc-stockage.poc.test sc-stockage'
mkdir -p "$R" "$T"
ko=0
arret() { echo "ARRÊT : $*"; ko=1; }

lectures() {
  sur_stockage 'echo "  sha256 de /etc/hosts : $(sha256sum < /etc/hosts | cut -c1-64)"
    echo "  ligne 8 : $(sed -n 8p /etc/hosts)"
    echo "  getent sc-stockage.poc.test : $(getent hosts sc-stockage.poc.test)"
    echo "  getent sc-stockage : $(getent hosts sc-stockage)"
    echo "  hostname -f : $(hostname -f)"
    echo "  sockets en écoute sur 127.0.1.1 : $(ss -ltnuH | awk "{print \$5}" | grep -c "^127\.0\.1\.1:")"'
}

etape_avant() {
  lectures | tee "$T/hosts-avant.txt"
  sur_stockage 'cat /etc/hosts' > "$T/hosts-origine"
  echo "  copie d'origine dans le cache de l'hôte : sha256 $(sha256sum < "$T/hosts-origine" | cut -c1-64)"
  grep -q 'sockets en écoute sur 127.0.1.1 : 0$' "$T/hosts-avant.txt" || { arret "un service écoute sur 127.0.1.1 (B1)"; return 1; }
  grep -qx "  ligne 8 : $LIGNE_AVANT" "$T/hosts-avant.txt" || { arret "ligne 8 inattendue"; return 1; }
  echo "OK   B1 : rien n'écoute sur 127.0.1.1 ; ligne 8 attendue"
}

etape_corriger() {
  sur_stockage "set -e
    [ \"\$(sed -n 8p /etc/hosts)\" = '$LIGNE_AVANT' ]
    [ -e /etc/hosts.avant-k5 ] || sudo cp -p /etc/hosts /etc/hosts.avant-k5
    sudo sed -i '8s/^.*\$/$LIGNE_APRES/' /etc/hosts
    echo \"  ligne 8 après : \$(sed -n 8p /etc/hosts) ; copie d'origine : \$(sha256sum < /etc/hosts.avant-k5 | cut -c1-64)\"" \
    || { arret "correction refusée (ligne 8 changée entre-temps, ou sudo)"; return 1; }
}

etape_apres() {
  lectures | tee "$T/hosts-apres.txt"
  echo "  lignes changées face à l'origine : $(sur_stockage 'cat /etc/hosts' | diff "$T/hosts-origine" - | grep -c '^[<>]')"
  echo "  connexion TCP à sc-stockage.poc.test:5000 depuis le nœud : $(sur_stockage 'timeout 5 bash -c "exec 3<>/dev/tcp/sc-stockage.poc.test/5000" 2>/dev/null && echo aboutie || echo refusée')"
  grep -q 'getent sc-stockage.poc.test : 192.168.161.13' "$T/hosts-apres.txt" || { arret "B2 : le nom de Zot ne résout pas en 192.168.161.13"; return 1; }
}

etape_reprise() {
  local p
  cp --update=none "$R/k5-pose.log" "$R/k5-pose-passage1.log"
  for p in $(kubectl -n rook-ceph get pods -l app=rook-ceph-operator -o name </dev/null); do
    kubectl -n rook-ceph delete "$p" --wait=true --timeout=120s </dev/null   # attendu supprimé : sinon son état ErrImagePull arrêterait la reprise | sed 's/^/  /'
  done
  echo "  reprise de K5 : étapes pose et lecture de k5-pose.sh (journaux k5-pose.log et k5-lecture.log)"
  "$here/k5-pose.sh" pose lecture > "$T/reprise.out" 2>&1
  grep -E '^(OK|ARRÊT|# fin)' "$T/reprise.out" | sed 's/^/  /'
}

etape_restaurer() { # NON LANCÉ ici
  sur_stockage "set -e
    sudo cp -p /etc/hosts.avant-k5 /etc/hosts
    echo \"  sha256 de /etc/hosts : \$(sha256sum < /etc/hosts | cut -c1-64)\""
  echo "  attendu (copie d'origine du cache) : $(sha256sum < "$T/hosts-origine" | cut -c1-64)"
}

for e in "$@"; do
  echo "# k5-hosts.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/k5c-$e.log"
  ko=0
  "etape_$e" > "$T/sortie-hosts.txt" 2>&1
  sed "s#$HOME#~#g" "$T/sortie-hosts.txt" | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee -a "$R/k5c-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), arrêts : $ko" | tee -a "$R/k5c-$e.log"
  [ "$ko" = 0 ] || break
done
