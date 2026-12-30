#!/usr/bin/env bash
# Brique 21, étape D : inscription des deux tâches de caddy dans la liste revue du DÉPÔT, sous l'accord « Oui » (2026-12-30T12:34:56Z).
# Hôte seul, sans réseau : ni cluster, ni Zot, ni VM, ni signature. Prédictions : resultats/d4-liste-predictions.md (L-11 à L-14).
#   appliquer : variante de caddy-liste-banc.sh (21/caddy-liste/taches.yml), marques remplacées par l'accord, copiée puis contrôlée ;
#   apres     : une fois la liste enregistrée, ce que lit applications.py (HEAD seul). La déclaration de caddy reste en projet.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-liste-inscrire.sh appliquer|apres
set -uo pipefail
export LC_ALL=C PYTHONDONTWRITEBYTECODE=1
umask 077
E=${1:-}
case $E in appliquer | apres) ;; *) echo "usage : $0 appliquer|apres" >&2; exit 2 ;; esac
RACINE=$PWD
here=$RACINE/poc/bricks/21-applications
P08=$RACINE/poc/bricks/08-trust-plane
Q=$P08/politique/porte
L=$Q/taches.yml
C=$HOME/.cache/supply-chain-poc
V=$C/21/caddy-liste/taches.yml
B=$C/21/caddy-liste-inscrire
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
LOG=$here/resultats/caddy-liste-inscrire-$E.log
ACCORD="l'accord « Oui » du 30/12/2026, 12:34:56 UTC"
VARIANTE=ab2bba3121cf43e24c5ce7087b2b7d97278115e2a22c9674c68d617bcc346014
AVANT=2a44a9dd6e01fb6a5fe0c8f8cb840b91c0f61ea90206e845def37f6d20ba20e4
APRES=b7080d83e586dd78ed02e9552e6124fbb368ea8b404b6259e65e2c4555e4b249
[ ! -e "$LOG" ] && [ ! -e "$B" ] || { echo "journal ou dossier déjà présent : $LOG, $B" >&2; exit 2; }
[ "$(git -C "$CPOL" cat-file -t "$CPOL_ARBRE" 2> /dev/null)" = tree ] || { echo "bibliothèque de la porte introuvable" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
sha() { sha256sum < "$1" | cut -c1-64; }
refs() { sed -n 's/^    - ref: sha256:\([0-9a-f]\{64\}\)$/\1/p' "$1" | sort; }
trap '[ ! -e ~/.cache/supply-chain-poc/21/caddy-liste-inscrire ] || find ~/.cache/supply-chain-poc/21/caddy-liste-inscrire -delete' EXIT
echo "# caddy-liste-inscrire.sh $E, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"

if [ "$E" = appliquer ]; then
  mkdir -p "$B/lib" "$B/t"
  egal "L-11 variante du banc" "$(sha "$V")" "$VARIANTE"
  egal "L-11 liste du dépôt avant ; égale à HEAD" "$(sha "$L") ; $(git status --porcelain -- "$L" | wc -l)" "$AVANT ; 0"
  python3 -I - "$V" "$B/finale.yml" "$ACCORD" <<'PY'
import sys
s, d, accord = sys.argv[1:]
t = open(s, encoding="utf-8").read()
assert t.count("@ACCORD_Q@") == 2
open(d, "w", encoding="utf-8").write(t.replace("@ACCORD_Q@", accord))
PY
  egal "L-11 liste définitive ; marques restantes" "$(sha "$B/finale.yml") ; $(grep -c '@ACCORD_Q@' "$B/finale.yml")" "$APRES ; 0"
  [ "$k" = 0 ] || { echo "# arrêt avant toute modification : $n OK, $k KO"; exit 1; }
  cat "$B/finale.yml" > "$L"
  git show "HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml" > "$B/avant.yml"
  egal "L-12 références avant ; après ; retirées" "$(refs "$B/avant.yml" | wc -l) ; $(refs "$L" | wc -l) ; $(comm -23 <(refs "$B/avant.yml") <(refs "$L") | wc -l)" "30 ; 32 ; 0"
  egal "L-12 références ajoutées" "$(comm -13 <(refs "$B/avant.yml") <(refs "$L") | cut -c1-8 | tr '\n' ' ')" "37f0d395 3883ee29 "
  egal "L-12 lignes ajoutées ; retirées" "$(git diff --numstat -- "$L" | cut -f1,2 | tr '\t' ' ')" "13 0"
  git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$B/lib"
  find "$B/lib" -name '*_test.rego' -delete
  cp "$L" "$Q/porte.rego" "$Q/porte_test.rego" "$B/t/"
  (cd "$B" && unshare -rn "$(command -v ec)" opa test -v lib/policy/lib lib/policy/release/lib t/porte.rego t/porte_test.rego t/taches.yml) > "$B/test.out" 2>&1
  egal "L-13 tests de la porte avec la liste du dépôt" "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$B/test.out")/$(grep -c '^test_' "$Q/porte_test.rego")" "39/39"
else
  egal "L-14 liste enregistrée : empreinte dans HEAD ; copie de travail égale" "$(git show HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml | sha256sum | cut -c1-64) ; $(git status --porcelain -- "$L" | wc -l)" "$APRES ; 0"
  egal "L-14 déclarations en vigueur" "$(python3 -I "$here/applications.py" verifier 2>&1 | tail -1)" "0 déclaration(s) conforme(s)"
  egal "L-14 dossier des déclarations absent" "$([ -e "$here/applications" ] && echo présent || echo absent)" absent
fi
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
