#!/usr/bin/env bash
# Installation accordée par le propriétaire (« Oui, installer ») : cyclonedx-gomod dans le store Nix,
# depuis le nixpkgs du flake de test2 (9de57ddb). Aucun profil modifié, aucun lien posé (--no-link).
set -uo pipefail
echo "## début : $(date -u +%FT%TZ)"
R=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888
nix build --no-link --print-out-paths "$R#cyclonedx-gomod" 2>&1 | tail -15
echo "code ${PIPESTATUS[0]}"
P=$(nix build --no-link --print-out-paths "$R#cyclonedx-gomod" 2> /dev/null)
echo "chemin : $P"
ls -la "$P/bin" 2> /dev/null
"$P/bin/cyclonedx-gomod" version 2>&1 | head -5
nix path-info --json "$P" 2> /dev/null | jq -c '.[] // . | {narHash, narSize, deriver}' 2> /dev/null | head -2
echo "## fin : $(date -u +%FT%TZ)"
