#!/usr/bin/env bash
# Restes qui demandent sudo (01/12/2026) : pose et retrait de deux réglages du démon Nix, à lancer par le propriétaire.
#   sudo bash restes3-root.sh poser      puis, après « restes3-mesurer.sh pendant » :      sudo bash restes3-root.sh retirer
# poser, seulement si aucun des trois fichiers n'existe :
#   - /etc/nix/cdx-temoin.env (root, 0600) : copie du fichier préparé par « restes3-mesurer.sh avant », deux lignes
#     CDX_TEMOIN_U=… et CDX_TEMOIN_P=…, les identifiants d'essai du scénario generic_e2e_basic_auth du corpus de Hermeto ;
#   - /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf (0644, sans secret) : EnvironmentFile= vers ce fichier, jamais
#     Environment= (les propriétés des unités sont lisibles par tous) ;
#   - systemctl daemon-reload et redémarrage de nix-daemon.service. L'unité a KillMode=process : les processus fils déjà
#     ouverts (constructions en cours d'autres sessions) survivent, avec l'ancien environnement ;
#   - puis, APRÈS le redémarrage, /etc/nix/netrc (root, 0600) : copie du netrc préparé, une seule ligne « machine 127.0.0.1 »
#     (la mesure P3 dit ainsi si le démon le lit sans redémarrer).
# retirer : enlève chacun de ces fichiers s'il a la forme de celui du témoin (marque pour le fichier de service ; root, 0600 et
# lignes du motif de la préparation pour les deux autres), recharge systemd et redémarre le démon si le fichier de service a
# été enlevé. Il marche seul, quel que soit l'état laissé par poser, même sans la préparation. Un fichier d'une autre forme est
# laissé, avec un message. (Ordre du netrc et reconnaissance par la forme : corrigés après relecture du conseiller, avant tout
# lancement.)
# Aucune valeur d'identifiant n'est affichée ni passée en ligne de commande.
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "à lancer par sudo" >&2; exit 1; }
U=${SUDO_USER:?lancer par sudo depuis le compte du propriétaire}
H=$(getent passwd "$U" | cut -d: -f6)
P=$H/.cache/supply-chain-argo-l3/cdx-temoins/restes3/prep
ENVF=/etc/nix/cdx-temoin.env
DD=/etc/systemd/system/nix-daemon.service.d
DROP=$DD/cdx-temoin.conf
NETRC=/etc/nix/netrc
MARQUE="# cdx-temoin (restes qui demandent sudo) : à retirer par restes3-root.sh retirer"
MOTIF_ENV='CDX_TEMOIN_[UP]=[A-Za-z0-9._-]+'
MOTIF_NETRC='machine 127\.0\.0\.1 login [A-Za-z0-9._-]+ password [A-Za-z0-9._-]+'
D=$(cd "$(dirname "$0")" && pwd)

etat() {
  echo "  $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
  for f in "$ENVF" "$DROP" "$NETRC"; do
    if [ -e "$f" ]; then echo "  $f : $(stat -c '%U:%G %a' "$f")"; else echo "  $f : absent"; fi
  done
  echo "  processus fils du démon (connexions ouvertes) : $( (pgrep -P "$(systemctl show -p MainPID --value nix-daemon)" || true) | wc -l)"
}
controler() { # fichier motif lignes : propriétaire, droits 600, nombre de lignes, chaque ligne conforme au motif
  [ -f "$1" ] || { echo "préparation absente : $1 (lancer d'abord restes3-mesurer.sh avant)" >&2; exit 1; }
  [ "$(stat -c '%U %a' "$1")" = "$U 600" ] || { echo "propriétaire ou droits inattendus sur $1" >&2; exit 1; }
  [ "$(wc -l < "$1")" = "$3" ] || { echo "nombre de lignes inattendu dans $1" >&2; exit 1; }
  if grep -v -E -x -q "$2" "$1"; then echo "contenu inattendu dans $1 (aucune valeur affichée)" >&2; exit 1; fi
}
forme() { # fichier motif lignes : 0 si root, 0600, ce nombre de lignes, toutes du motif
  [ "$(stat -c '%U %a' "$1")" = "root 600" ] && [ "$(wc -l < "$1")" = "$3" ] && ! grep -v -E -x -q "$2" "$1"
}
redemarrer() {
  systemctl daemon-reload
  systemctl restart nix-daemon.service
  echo "  nix-daemon redémarré : $(systemctl is-active nix-daemon.service)"
}

case "${1:-}" in
  poser)
    for f in "$ENVF" "$DROP" "$NETRC"; do
      [ ! -e "$f" ] || { echo "$f existe déjà : rien n'est posé" >&2; exit 1; }
    done
    controler "$P/cdx-temoin.env" "$MOTIF_ENV" 2
    controler "$P/netrc" "$MOTIF_NETRC" 1
    trap 'echo "ÉCHEC pendant la pose : lancer maintenant  sudo bash $D/restes3-root.sh retirer" >&2' ERR
    echo "avant la pose :"; etat
    install -m 0600 -o root -g root "$P/cdx-temoin.env" "$ENVF"
    mkdir -p "$DD"
    printf '%s\n[Service]\nEnvironmentFile=%s\n' "$MARQUE" "$ENVF" > "$DROP"
    chmod 0644 "$DROP"
    redemarrer
    install -m 0600 -o root -g root "$P/netrc" "$NETRC"
    echo "après la pose :"; etat
    date -u +"  posé à %Y-%m-%dT%H:%M:%SZ"
    echo "ÉTAPE SUIVANTE (sans sudo) : bash $D/restes3-mesurer.sh pendant" ;;
  retirer)
    echo "avant le retrait :"; etat
    r=0
    if [ -e "$DROP" ]; then
      if grep -q -x -F "$MARQUE" "$DROP"; then rm -f "$DROP"; r=1
      else echo "$DROP n'est pas celui du témoin : laissé" >&2; fi
    fi
    rmdir "$DD" 2> /dev/null || true
    if [ -e "$ENVF" ]; then
      if forme "$ENVF" "$MOTIF_ENV" 2; then rm -f "$ENVF"; else echo "$ENVF n'a pas la forme de celui du témoin : laissé" >&2; fi
    fi
    if [ -e "$NETRC" ]; then
      if forme "$NETRC" "$MOTIF_NETRC" 1; then rm -f "$NETRC"; else echo "$NETRC n'a pas la forme de celui du témoin : laissé" >&2; fi
    fi
    if [ "$r" = 1 ]; then redemarrer; fi
    echo "après le retrait :"; etat
    date -u +"  retiré à %Y-%m-%dT%H:%M:%SZ"
    echo "ÉTAPE SUIVANTE (sans sudo, preuve du retrait) : bash $D/restes3-mesurer.sh apres" ;;
  *) echo "usage : sudo bash $0 poser|retirer" >&2; exit 2 ;;
esac
