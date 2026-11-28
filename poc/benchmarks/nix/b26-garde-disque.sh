#!/usr/bin/env bash
# Jalon B26 (28/11/2026) : garde de disque pendant les constructions longues. Toutes les 60 s, relève l'espace libre de
# /home ; sous le plancher (Go, 15 par défaut), arrête le service nommé et s'arrête. Sort seule quand le service est fini.
# Usage : b26-garde-disque.sh <service systemd utilisateur> [plancher en Go]
set -uo pipefail
U=${1:?service}; P=${2:-15}
while systemctl --user is-active --quiet "$U"; do
  libre=$(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9)
  if [ "$libre" -lt "$P" ]; then
    echo "$(date -u +%FT%TZ) : $libre G libres < plancher $P G : arrêt de $U"
    systemctl --user stop "$U"; exit 1
  fi
  sleep 60
done
echo "$(date -u +%FT%TZ) : $U terminé ; libre : $(df --output=avail -BG "$HOME" | tail -1 | tr -dc 0-9) G"
