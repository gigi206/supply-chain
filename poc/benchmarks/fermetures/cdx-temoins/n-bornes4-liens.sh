#!/usr/bin/env bash
# Bornes restantes, troisième passe (01/12/2026) : relevé fait après l'effacement, sans prédiction, sans privilège, en
# lecture seule. L'effacement de GN, GV et NV2 a libéré 1003.2 KiB selon Nix, bien moins qu'une sortie de GN (375 Mo de NAR).
# On relève combien de liens durs ont les fichiers de l'ancienne sortie proxyVendor (gardée), et l'état de la sortie de GS1
# (même contenu que l'ancienne, gardée), pour voir si leurs inodes sont partagés.
source "$(dirname "$0")/commun.sh"
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
GS1=$(nix-store --print-fixed-path --recursive sha256 "$VH" cdx-temoin-n-gosum-gs1-go-modules)
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "liens durs"
echo "  réglage auto-optimise-store : $(nix config show auto-optimise-store 2> /dev/null)"
echo "  ancienne sortie : fichiers par nombre de liens (nombre de liens : fichiers, octets) :"
find "$ANCIEN" -type f -printf '%n %s\n' | awk '{ n[$1]++; s[$1] += $2 } END { for (k in n) printf "    %s : %d fichiers, %d octets\n", k, n[k], s[k] }' | sort -n
echo "  sortie de GS1 $(echo "$GS1" | court) : $([ -e "$GS1" ] && echo présente || echo absente), $(nix path-info "$GS1" > /dev/null 2>&1 && echo valide || echo invalide)"
z=cloud.google.com/go/auth/@v/v0.24.1-0.20261001053825-dbc26066f70a.zip
echo "  un zip, même inode dans l'ancienne sortie et dans GS1 : $([ "$(stat -c %i "$ANCIEN/$z")" = "$(stat -c %i "$GS1/$z" 2> /dev/null)" ] && echo oui || echo non) ; liens $(stat -c %h "$ANCIEN/$z")"
h "fin"
