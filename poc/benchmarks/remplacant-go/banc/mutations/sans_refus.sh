#!/usr/bin/env bash
# Après jouer.sh : ce que closure fait quand un refus visé est neutralisé (accepte, plante, ou refuse pour une autre raison).
# Rejoue les essais refusals*_test.go avec ce refus coupé et garde leur première plainte. Enfermé comme jouer.sh.
# Usage : sans_refus.sh <journal de jouer.sh> <liste des refus sensibles>
set -euo pipefail
T=$HOME/.cache/supply-chain-argo-l3/remplacant-go/mutations-go
J=$(realpath "$1") L=$(realpath "$2")
mkdir -p "$T/tmp"
un() {
  local s=$1 v n q o
  read -r v n _ < <(grep -E "^[TLRAN] [0-9]+ $s " "$J")
  q=$(dirname "$s")
  [ "$v" = T ] || { echo "$v | $s | -"; return; }
  # l'essai ajouté seulement : la liste de ses fonctions, lue dans le fichier
  o=$(sed -n 's/^func \(Test[A-Za-z0-9]*\)(.*/\1/p' "$T/copie/$q"/refusals*_test.go | paste -sd'|')
  o=$(systemd-run --user --scope --quiet -p MemoryMax=6G -p MemorySwapMax=0 bwrap --ro-bind / / --dev /dev --proc /proc --tmpfs /tmp --bind "$T" "$T" \
    --unshare-net --unshare-pid --die-with-parent --chdir "$T/copie/$q" env MUT_OFF="$n" TMPDIR="$T/tmp" \
    timeout 100 "$T/bin/$(echo "$q" | tr / _).test" -test.count=1 -test.run "^($o)\$" 2>&1 || true)
  echo "$v | $s | $(grep -E '^ +refusals[a-z_]*_test\.go|^panic: |^PASS' <<<"$o" | head -1 | sed 's/^ *//' | cut -c1-420)"
}
sed -n '/## sensibles/,$p' "$L" | grep -oE '(internal|cmd)/[^ ]+:[0-9]+' | while read -r s; do un "$s" </dev/null; done
