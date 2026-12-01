#!/usr/bin/env bash
# Restes, sixième passe (01/12/2026) : pose et retrait de réglages du démon Nix, pour builtin:fetchurl avec un netrc du démon
# qui nomme l'hôte propre d'un miroir (127.0.0.2), distinct de celui de l'URL principale (127.0.0.1). Frère de
# restes5-root.sh, qui n'est pas touché. À lancer par le propriétaire :
#   sudo bash restes6-root.sh poser      puis, après « restes6-mesurer.sh pendant » :      sudo bash restes6-root.sh retirer
#   bash restes6-root.sh controler       (sans privilège : contrôle de forme de la préparation, lancé par la phase avant)
# poser, seulement si aucun fichier de ce témoin ni de ceux des passes précédentes (restes3, restes5) n'existe. Aucun fichier
# existant n'est modifié : trois fichiers sont ajoutés.
#   - /etc/nix/cdx-temoin-r6.env (root, 0600) : copie du fichier préparé par « restes6-mesurer.sh avant », une seule ligne,
#     sans secret : NIX_CONFIG=hashed-mirrors = http://127.0.0.2:18446/ http://127.0.0.1:18449/ (la même que la cinquième
#     passe ; aucune variable d'identifiant, à la différence de cdx-temoin-r5.env) ;
#   - /etc/systemd/system/nix-daemon.service.d/cdx-temoin-r6.conf (0644, sans secret) : EnvironmentFile= vers ce fichier ;
#   - systemctl daemon-reload et redémarrage de nix-daemon.service (KillMode=process : les processus fils déjà ouverts
#     survivent, avec l'ancien environnement) ;
#   - puis, APRÈS le redémarrage, /etc/nix/netrc (root, 0600) : copie du netrc préparé, une seule ligne « machine 127.0.0.2 »
#     (la cinquième passe nommait 127.0.0.1).
#   - en fin de pose : présence dans l'environnement du processus du démon de la ligne NIX_CONFIG, et absence des variables
#     CDX_TEMOIN_U et CDX_TEMOIN_P, en nombre de lignes seulement, jamais en valeur.
# retirer : enlève chacun de ces fichiers s'il a la forme de celui du témoin (marque pour le fichier de service ; root, 0600 et
# lignes des motifs de la préparation pour les deux autres), recharge systemd et redémarre le démon si le fichier de service a
# été enlevé. Il marche seul, quel que soit l'état laissé par poser, même sans la préparation. Un fichier d'une autre forme
# (dont un netrc de la cinquième passe, « machine 127.0.0.1 ») est laissé, avec un message.
# Aucune valeur d'identifiant n'est affichée ni passée en ligne de commande.
set -euo pipefail
ENVF=/etc/nix/cdx-temoin-r6.env
DD=/etc/systemd/system/nix-daemon.service.d
DROP=$DD/cdx-temoin-r6.conf
NETRC=/etc/nix/netrc
AUTRES=(/etc/nix/cdx-temoin.env "$DD/cdx-temoin.conf" /etc/nix/cdx-temoin-r5.env "$DD/cdx-temoin-r5.conf")
MARQUE="# cdx-temoin-r6 (restes, sixième passe) : à retirer par restes6-root.sh retirer"
LIGNE_NC='NIX_CONFIG=hashed-mirrors = http://127.0.0.2:18446/ http://127.0.0.1:18449/'
MOTIF_ENV='NIX_CONFIG=hashed-mirrors = http://127\.0\.0\.2:18446/ http://127\.0\.0\.1:18449/'
MOTIF_NETRC='machine 127\.0\.0\.2 login [A-Za-z0-9._-]+ password [A-Za-z0-9._-]+'
D=$(cd "$(dirname "$0")" && pwd)
if [ "$(id -u)" = 0 ]; then U=${SUDO_USER:?lancer par sudo depuis le compte du propriétaire}; else U=$(id -un); fi
H=$(getent passwd "$U" | cut -d: -f6)
P=$H/.cache/supply-chain-argo-l3/cdx-temoins/restes6/prep

etat() {
  echo "  $(systemctl show nix-daemon -p DropInPaths -p EnvironmentFiles -p MainPID | tr '\n' ' ')"
  for f in "$ENVF" "$DROP" "$NETRC" "${AUTRES[@]}"; do
    if [ -e "$f" ]; then echo "  $f : $(stat -c '%U:%G %a' "$f")"; else echo "  $f : absent"; fi
  done
  echo "  processus fils du démon (connexions ouvertes) : $( (pgrep -P "$(systemctl show -p MainPID --value nix-daemon)" || true) | wc -l)"
}
environ_demon() { # root seulement : nombre de lignes, jamais de valeur
  local pid; pid=$(systemctl show -p MainPID --value nix-daemon)
  echo "  environnement du démon (pid $pid) : NIX_CONFIG avec la ligne du témoin $(tr '\0' '\n' < "/proc/$pid/environ" | grep -c -x -F "$LIGNE_NC") ; variables CDX_TEMOIN_U et CDX_TEMOIN_P $(tr '\0' '\n' < "/proc/$pid/environ" | grep -c -E '^CDX_TEMOIN_[UP]=')"
}
controler() { # fichier motif lignes : propriétaire, droits 600, nombre de lignes, chaque ligne conforme au motif
  [ -f "$1" ] || { echo "préparation absente : $1 (lancer d'abord restes6-mesurer.sh avant)" >&2; exit 1; }
  [ "$(stat -c '%U %a' "$1")" = "$U 600" ] || { echo "propriétaire ou droits inattendus sur $1" >&2; exit 1; }
  [ "$(wc -l < "$1")" = "$3" ] || { echo "nombre de lignes inattendu dans $1" >&2; exit 1; }
  if grep -v -E -x -q "$2" "$1"; then echo "contenu inattendu dans $1 (aucune valeur affichée)" >&2; exit 1; fi
}
controler_prep() {
  [ "$(stat -c '%U %a' "$P")" = "$U 700" ] || { echo "propriétaire ou droits inattendus sur $P" >&2; exit 1; }
  controler "$P/cdx-temoin-r6.env" "$MOTIF_ENV" 1
  [ "$(grep -c -x -F "$LIGNE_NC" "$P/cdx-temoin-r6.env")" = 1 ] || { echo "ligne NIX_CONFIG attendue absente de cdx-temoin-r6.env" >&2; exit 1; }
  controler "$P/netrc" "$MOTIF_NETRC" 1
}
absents() {
  for f in "$ENVF" "$DROP" "$NETRC" "${AUTRES[@]}"; do
    [ ! -e "$f" ] || { echo "$f existe déjà : rien n'est posé" >&2; exit 1; }
  done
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
  controler)
    [ "$(id -u)" != 0 ] || { echo "controler se lance sans sudo" >&2; exit 1; }
    absents
    controler_prep
    echo "préparation conforme : $P (0700) ; cdx-temoin-r6.env 1 ligne, netrc 1 ligne (machine 127.0.0.2), 0600, motifs tenus ; /etc sans fichier de témoin"
    echo "poser ajouterait : $ENVF (root 0600), $DROP (0644, EnvironmentFile=), puis $NETRC (root 0600) après le redémarrage" ;;
  poser)
    [ "$(id -u)" = 0 ] || { echo "à lancer par sudo" >&2; exit 1; }
    absents
    controler_prep
    trap 'echo "ÉCHEC pendant la pose : lancer maintenant  sudo bash $D/restes6-root.sh retirer" >&2' ERR
    echo "avant la pose :"; etat
    install -m 0600 -o root -g root "$P/cdx-temoin-r6.env" "$ENVF"
    mkdir -p "$DD"
    printf '%s\n[Service]\nEnvironmentFile=%s\n' "$MARQUE" "$ENVF" > "$DROP"
    chmod 0644 "$DROP"
    redemarrer
    install -m 0600 -o root -g root "$P/netrc" "$NETRC"
    echo "après la pose :"; etat; environ_demon
    date -u +"  posé à %Y-%m-%dT%H:%M:%SZ"
    echo "ÉTAPE SUIVANTE (sans sudo) : bash $D/restes6-mesurer.sh pendant" ;;
  retirer)
    [ "$(id -u)" = 0 ] || { echo "à lancer par sudo" >&2; exit 1; }
    echo "avant le retrait :"; etat
    r=0
    if [ -e "$DROP" ]; then
      if grep -q -x -F "$MARQUE" "$DROP"; then rm -f "$DROP"; r=1
      else echo "$DROP n'est pas celui du témoin : laissé" >&2; fi
    fi
    rmdir "$DD" 2> /dev/null || true
    if [ -e "$ENVF" ]; then
      if forme "$ENVF" "$MOTIF_ENV" 1; then rm -f "$ENVF"; else echo "$ENVF n'a pas la forme de celui du témoin : laissé" >&2; fi
    fi
    if [ -e "$NETRC" ]; then
      if forme "$NETRC" "$MOTIF_NETRC" 1; then rm -f "$NETRC"; else echo "$NETRC n'a pas la forme de celui du témoin : laissé" >&2; fi
    fi
    if [ "$r" = 1 ]; then redemarrer; fi
    echo "après le retrait :"; etat; environ_demon
    date -u +"  retiré à %Y-%m-%dT%H:%M:%SZ"
    echo "ÉTAPE SUIVANTE (sans sudo, preuve du retrait) : bash $D/restes6-mesurer.sh apres" ;;
  *) echo "usage : sudo bash $0 poser|retirer  ou  bash $0 controler" >&2; exit 2 ;;
esac
