#!/usr/bin/env bash
# Restes qui demandent sudo (01/12/2026) : pose et retrait de deux réglages du démon Nix, à lancer par le propriétaire.
#   sudo bash restes3-root.sh poser      puis, après « restes3-mesurer.sh pendant » :      sudo bash restes3-root.sh retirer
# poser, seulement si aucun des trois fichiers n'existe :
#   - /etc/nix/cdx-temoin.env (root, 0600) : copie du fichier préparé par « restes3-mesurer.sh avant », deux lignes
#     CDX_TEMOIN_U=… et CDX_TEMOIN_P=…, les identifiants d'essai du scénario generic_e2e_basic_auth du corpus de Hermeto ;
#   - /etc/systemd/system/nix-daemon.service.d/cdx-temoin.conf (0644, sans secret) : EnvironmentFile= vers ce fichier, jamais
#     Environment= (les propriétés des unités sont lisibles par tous) ;
#   - /etc/nix/netrc (root, 0600) : copie du netrc préparé, une seule ligne « machine 127.0.0.1 » ;
#   - puis systemctl daemon-reload et redémarrage de nix-daemon.service. L'unité a KillMode=process : les processus fils déjà
#     ouverts (constructions en cours d'autres sessions) survivent, avec l'ancien environnement.
# retirer : enlève chacun de ces fichiers s'il est celui du témoin (marque pour le fichier de service, contenu égal à la
# préparation pour les deux autres), recharge systemd et redémarre le démon si le fichier de service a été enlevé. Il marche
# seul, quel que soit l'état laissé par poser. Un fichier qui n'est pas celui du témoin est laissé, avec un message.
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
    controler "$P/cdx-temoin.env" 'CDX_TEMOIN_[UP]=[A-Za-z0-9._-]+' 2
    controler "$P/netrc" 'machine 127\.0\.0\.1 login [A-Za-z0-9._-]+ password [A-Za-z0-9._-]+' 1
    echo "avant la pose :"; etat
    install -m 0600 -o root -g root "$P/cdx-temoin.env" "$ENVF"
    install -m 0600 -o root -g root "$P/netrc" "$NETRC"
    mkdir -p "$DD"
    printf '%s\n[Service]\nEnvironmentFile=%s\n' "$MARQUE" "$ENVF" > "$DROP"
    chmod 0644 "$DROP"
    redemarrer
    echo "après la pose :"; etat
    date -u +"  posé à %Y-%m-%dT%H:%M:%SZ" ;;
  retirer)
    echo "avant le retrait :"; etat
    r=0
    if [ -e "$DROP" ]; then
      if grep -q -x -F "$MARQUE" "$DROP"; then rm -f "$DROP"; r=1
      else echo "$DROP n'est pas celui du témoin : laissé" >&2; fi
    fi
    rmdir "$DD" 2> /dev/null || true
    for paire in "$ENVF|$P/cdx-temoin.env" "$NETRC|$P/netrc"; do
      c=${paire%%|*}; s=${paire#*|}
      if [ -e "$c" ]; then
        if [ -f "$s" ] && cmp -s "$c" "$s"; then rm -f "$c"
        else echo "$c ne correspond pas à la préparation du témoin : laissé (à retirer à la main s'il vient du témoin)" >&2; fi
      fi
    done
    if [ "$r" = 1 ]; then redemarrer; fi
    echo "après le retrait :"; etat
    date -u +"  retiré à %Y-%m-%dT%H:%M:%SZ" ;;
  *) echo "usage : sudo bash $0 poser|retirer" >&2; exit 2 ;;
esac
