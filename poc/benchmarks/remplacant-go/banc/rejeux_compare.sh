#!/usr/bin/env bash
# Compare les journaux de deux rejeux complets : dates, dossiers, durées et empreinte du binaire neutralisés, ordre des lignes ignoré.
# Usage : bash rejeux_compare.sh <ancien.log> <nouveau.log>   ; « < » : seulement dans l'ancien ; « > » : seulement dans le nouveau
set -euo pipefail
export LC_ALL=C
norme() {
  local b; b=$(sed -n 's/^binaire : //p' "$1" | head -1)
  sed -E "s#$HOME#~#g; s#rejeu-[0-9]{8}T[0-9]{6}Z#rejeu-<date>#g; s#${b:-aucun}#<binaire>#g; s#${b:0:16}#<binaire>#g; s#${b:0:12}#<binaire>#g
    s#[0-9]{4}-[0-9]{2}-[0-9]{2}[T ][0-9:]{8}([.,][0-9]+)?Z?#<date>#g; s#[0-9]+([.,][0-9]+)? ?(s|ms)\b#<durée>#g; s#/tmp/[A-Za-z0-9._-]+#/tmp/<tmp>#g; s#\bcommit [0-9a-f]{8}\b#commit <c>#g" "$1" | sort
}
diff <(norme "$1") <(norme "$2") || true
