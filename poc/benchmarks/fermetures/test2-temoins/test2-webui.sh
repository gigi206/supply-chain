#!/usr/bin/env bash
# Lecture seule : chemin de l'interface web construite par le flake de test2, et son preBuild.
set -uo pipefail
cd /home/gigi/test2/nix-build || exit 1
nix eval --raw --no-write-lock-file '.#packages.x86_64-linux.webui'
echo
nix eval --raw --no-write-lock-file '.#packages.x86_64-linux.traefik.preBuild' | head -5
