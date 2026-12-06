#!/usr/bin/env bash
# Auto-amorçage, C4 + C5 : application dans le dépôt de la liste de la porte, des tests et du rejeu sans OpenPGP (accord
# « Appliquer (Reco.) » du propriétaire, 2026-12-06T21:25:45Z ; prédictions X-2 et X-3 de c45-predictions.md). Hôte seul : ni
# cluster, ni Zot, ni VM, ni pose. Lit les variantes gardées par le passage 3 du banc (c45-banc.sh, OPENPGP=0 GARDER=1), dans
# ~/.cache/supply-chain-poc/16/c45-variantes, contrôlées contre les sha256 du journal du passage 3, puis effacées.
#   rejeu-bloc.sh et rejeu.sh : copiés tels quels ; taches.yml : variante plus deux commentaires datés ; porte_test.rego :
#   variante plus un commentaire en fin de ligne 261. Puis contrôles (hors commentaires, fichiers = variantes) et ec opa test sur
#   les fichiers du dépôt. Le commit est fait à part, après les contrôles du dépôt (reuse, secrets).
# Usage (racine du dépôt) : ACCORD='Appliquer (Reco.), 2026-12-06T21:25:45Z' mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c45-appliquer.sh
#   journal : c45-appliquer.log, jamais réécrit
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
b=$RACINE/poc/bricks
here=$b/16-matrice-complete/auto-amorcage
LOG=$here/c45-appliquer.log
GV=$HOME/.cache/supply-chain-poc/16/c45-variantes
B=$HOME/.cache/supply-chain-poc/16/c45-appliquer
J3=$here/c45-banc-passage3.log
P08=$b/08-trust-plane/politique/porte
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
REJEU=$b/08-trust-plane/rejeu.sh
CPOL=$HOME/.cache/supply-chain-poc/08/telechargements/conforma-policy
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
[[ "${ACCORD:-}" =~ ^(.+),\ ([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}:[0-9]{2}:[0-9]{2})Z$ ]] || { echo "ACCORD='<réponse>, <AAAA-MM-JJTHH:MM:SSZ>' exigé" >&2; exit 2; }
REPONSE=${BASH_REMATCH[1]}; JOUR="${BASH_REMATCH[4]}/${BASH_REMATCH[3]}/${BASH_REMATCH[2]}"; HEURE="${BASH_REMATCH[5]} UTC"
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
arret() { echo "KO   $* ; arrêt, rien n'est écrit"; exit 1; }
sha() { sha256sum < "$1" | cut -c1-64; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/16/c45-appliquer" -delete; }
trap nettoyer EXIT
echo "# c45-appliquer.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "accord du propriétaire, recopié : « $ACCORD » (jour $JOUR, heure $HEURE)"

echo "## avant l'écriture"
egal "journal du passage 3 : bilan" "$(sed -n 's/^# fin .* ; bilan : \(.*\)$/\1/p' "$J3")" "29 OK, 0 KO"
egal "journal du passage 3 : OPENPGP" "$(sed -n 's/^OPENPGP=\([01]\) .*/\1/p' "$J3")" 0
for f in taches.yml porte_test.rego rejeu-bloc.sh rejeu.sh; do
  egal "variante gardée $f = sha256 du journal du passage 3" "$(sha "$GV/$f")" "$(sed -n "s/^  gardé : \([0-9a-f]\{64\}\)  $f\$/\1/p" "$J3")"
done
r=0; for f in "$P08/taches.yml" "$P08/porte_test.rego" "$FRERE" "$REJEU"; do
  [ -z "$(git -C "$RACINE" status --porcelain -- "$f")" ] && r=$((r + 1)); done
egal "fichiers du dépôt égaux à HEAD" "$r" 4
[ "$k" = 0 ] || arret "contrôles avant l'écriture"
PD=$(sed -n 's#^  PD=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3"); CB=$(sed -n 's#^  CB=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3")
O_PD=$(sed -n 's#^  O_PD=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3"); O_CB=$(sed -n 's#^  O_CB=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3")
echo "  PD=$PD CB=$CB O_PD=$O_PD O_CB=$O_CB"
[ -n "$PD" ] && [ -n "$CB" ] && [ -n "$O_PD" ] && [ -n "$O_CB" ] || arret "digests du journal du passage 3"

echo "## écriture"
cat "$GV/rejeu-bloc.sh" > "$FRERE"; cat "$GV/rejeu.sh" > "$REJEU"
python3 -I - "$GV/taches.yml" "$P08/taches.yml" "$PD" "$CB" "$O_PD" "$O_CB" "$JOUR" "$REPONSE" "$HEURE" <<'PY' || arret "taches.yml"
import sys
s, d, pd, cb, opd, ocb, jour, rep, heure = sys.argv[1:]
t = open(s, encoding='utf-8').read()
c_pd = f'''    # Auto-amorçage de la brique 16, C2 (signée le 05/12/2026 à 23:08:56 UTC, c2-taches-signer.log ; accord du propriétaire
    # « Signer et pousser (Reco.) ») : 16-matrice-complete/auto-amorcage/taches/prefetch-deb.signee.yaml, fichier signé de la 06
    # dont seule l'image change : graine plateforme/graines/sbuild-debian13@627a3614 au lieu de l'amorce. Jouée dans un pod
    # d'essai avant signature (C2). Remplace {opd[7:15]} (image d'amorce), retirée le {jour} (accord « {rep} », {heure}) après
    # C6 (fermeture e47f8719 reproduite) et R (graine 627a3614 reproduite) ; banc : 16-matrice-complete/auto-amorcage/c45-predictions.md
'''
c_cb = f'''    # Auto-amorçage de la brique 16, C2 (même signature, même accord) : 16-matrice-complete/auto-amorcage/taches/
    # construire-builder.signee.yaml, fichier signé de la 07d dont seule l'image change (graine au lieu de l'amorce). Jouée dans
    # un pod d'essai avant signature (C2), puis par R (graine reconstruite au bit près). Remplace {ocb[7:15]} (image d'amorce),
    # retirée le {jour} (même accord) ; le commentaire de la 07d ci-dessus la décrit pour mémoire
'''
for ref, c in ((pd, c_pd), (cb, c_cb)):
    a = '    - ref: ' + ref + '\n'
    assert t.count(a) == 1, ref
    t = t.replace(a, c + a)
open(d, 'w', encoding='utf-8').write(t)
PY
python3 -I - "$GV/porte_test.rego" "$P08/porte_test.rego" "$PD" "$O_PD" "$JOUR" "$HEURE" <<'PY' || arret "porte_test.rego"
import sys
s, d, pd, opd, jour, heure = sys.argv[1:]
t = open(s, encoding='utf-8').read()
a = '_prefetch_deb := "' + pd + '"\n'
assert t.count(a) == 1
t = t.replace(a, a[:-1] + f'   # C4 de la brique 16 (accord du {jour}, {heure}) : remplace {opd[:15]} (image d\'amorce)\n')
open(d, 'w', encoding='utf-8').write(t)
PY
echo "## contrôles (X-2)"
egal "X-2 rejeu-bloc.sh = variante" "$(sha "$FRERE")" "$(sha "$GV/rejeu-bloc.sh")"
egal "X-2 rejeu.sh = variante" "$(sha "$REJEU")" "$(sha "$GV/rejeu.sh")"
egal "X-2 taches.yml hors commentaires = variante hors commentaires" "$(grep -v '^ *#' "$P08/taches.yml" | sha256sum | cut -c1-16)" "$(grep -v '^ *#' "$GV/taches.yml" | sha256sum | cut -c1-16)"
egal "X-2 taches.yml : lignes ajoutées, retirées par rapport à la variante" "$(diff "$GV/taches.yml" "$P08/taches.yml" | grep -c '^>') $(diff "$GV/taches.yml" "$P08/taches.yml" | grep -c '^<')" "9 0"
egal "X-2 porte_test.rego sans le commentaire de fin de ligne = variante" "$(sed 's/   # C4 de la brique 16 .*$//' "$P08/porte_test.rego" | sha256sum | cut -c1-16)" "$(sha256sum < "$GV/porte_test.rego" | cut -c1-16)"
egal "X-2 bash -n (rejeu-bloc.sh, rejeu.sh)" "$(bash -n "$FRERE" && echo 0 || echo 1) $(bash -n "$REJEU" && echo 0 || echo 1)" "0 0"
echo "## ec opa test sur les fichiers du dépôt (X-3)"
mkdir -p "$B"
git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$B"
find "$B/policy" -name '*_test.rego' -delete
cp "$P08/porte.rego" "$P08/porte_test.rego" "$P08/taches.yml" "$B/"
egal "X-3 ec opa check" "$( (cd "$B" && ec opa check policy porte.rego porte_test.rego) > /dev/null 2>&1 && echo OK || echo KO)" OK
nt=$(grep -c '^test_' "$P08/porte_test.rego")
(cd "$B" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$B/test.out" 2>&1
egal "X-3 ec opa test (PASS/total ; en échec)" "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$B/test.out")/$nt $(grep -oE '^data\.porte_test\.test_[a-z0-9_]*: (FAIL|ERROR)' "$B/test.out" | sed 's/^data\.porte_test\.//; s/: .*//' | sort -u | paste -sd' ' -)" "39/39 "
echo "## dépôt"
git -C "$RACINE" diff --stat -- "$P08/taches.yml" "$P08/porte_test.rego" "$FRERE" "$REJEU" | sed 's/^/  /'
nettoyer; trap - EXIT
find "$HOME/.cache/supply-chain-poc/16/c45-variantes" -delete
echo "variantes gardées effacées : $([ -e "$GV" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
