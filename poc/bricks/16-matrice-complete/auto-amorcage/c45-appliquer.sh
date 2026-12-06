#!/usr/bin/env bash
# Auto-amorçage, C4 + C5 : application dans le dépôt des tests de la porte et du rejeu sans OpenPGP, et contrôle de la liste de la
# porte (accord « Appliquer (Reco.) » du propriétaire, 2026-12-06T21:25:45Z ; prédictions X-2 et X-3 de c45-predictions.md). Hôte
# seul : ni cluster, ni Zot, ni VM, ni pose. Lit les variantes gardées par le passage 3 du banc (c45-banc.sh, OPENPGP=0 GARDER=1),
# dans ~/.cache/supply-chain-poc/16/c45-variantes, contrôlées contre les sha256 du journal du passage 3.
# taches.yml n'est JAMAIS écrit par ce script (son en-tête : « jamais écrit par les scripts ») : ecrire prépare la liste commentée
# dans le dossier des variantes ; la session la recopie dans le dépôt, comme pour D2 ; controler la contrôle.
# Étapes (journal c45-appliquer-<étape>.log, jamais réécrit) :
#   ecrire     gardes (fichiers non vides, attendus non vides, GARDER=1 et OPENPGP=0 dans le journal du passage 3), fichiers préparés
#              sous ~/.cache/supply-chain-poc/16/c45-appliquer, X-2 et X-3 joués sur eux ; puis seulement rejeu-bloc.sh, rejeu.sh et
#              porte_test.rego copiés dans le dépôt, sha256 recomparés, shellcheck en place (comme A2 du banc frère et Z2 du
#              branchement) ; si un contrôle après la copie échoue, les trois fichiers sont rendus à HEAD (git checkout).
#   controler  après la recopie de taches.yml par la session : liste hors commentaires = variante, 9 lignes ajoutées, ec opa test sur
#              les quatre fichiers du dépôt ; les variantes gardées ne sont effacées que si tout est conforme.
# Usage (racine du dépôt) : ACCORD='Appliquer (Reco.), 2026-12-06T21:25:45Z' mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c45-appliquer.sh <étape>
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
b=$RACINE/poc/bricks
here=$b/16-matrice-complete/auto-amorcage
GV=$HOME/.cache/supply-chain-poc/16/c45-variantes
B=$HOME/.cache/supply-chain-poc/16/c45-appliquer
J3=$here/c45-banc-passage3.log
P08=$b/08-trust-plane/politique/porte
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
REJEU=$b/08-trust-plane/rejeu.sh
CPOL=$HOME/.cache/supply-chain-poc/08/telechargements/conforma-policy
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
case ${1:-} in ecrire|controler) ;; *) echo "usage : ACCORD='…' $0 ecrire|controler" >&2; exit 2 ;; esac
LOG=$here/c45-appliquer-$1.log
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
[[ "${ACCORD:-}" =~ ^(.+),\ ([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}:[0-9]{2}:[0-9]{2})Z$ ]] || { echo "ACCORD='<réponse>, <AAAA-MM-JJTHH:MM:SSZ>' exigé" >&2; exit 2; }
REPONSE=${BASH_REMATCH[1]}; JOUR="${BASH_REMATCH[4]}/${BASH_REMATCH[3]}/${BASH_REMATCH[2]}"; HEURE="${BASH_REMATCH[5]} UTC"
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ] && [ -n "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : ${3:-VIDE})"; k=$((k + 1)); fi; }
arret() { echo "KO   $* ; arrêt"; exit 1; }
sha() { if [ -s "$1" ]; then sha256sum < "$1" | cut -c1-64; else echo "absent ou vide : ${1##*/}"; fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/16/c45-appliquer" -delete; }
trap nettoyer EXIT
echo "# c45-appliquer.sh $1, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "accord du propriétaire, recopié : « $ACCORD » (jour $JOUR, heure $HEURE)"

echo "## gardes"
egal "journal du passage 3 : bilan" "$(sed -n 's/^# fin .* ; bilan : \(.*\)$/\1/p' "$J3")" "29 OK, 0 KO"
egal "journal du passage 3 : OPENPGP et GARDER" "$(sed -n 's/^OPENPGP=\([01]\) GARDER=\([01]\)$/\1 \2/p' "$J3")" "0 1"
for f in taches.yml porte_test.rego rejeu-bloc.sh rejeu.sh; do
  egal "variante gardée $f = sha256 du journal du passage 3" "$(sha "$GV/$f")" "$(sed -n "s/^  gardé : \([0-9a-f]\{64\}\)  $f\$/\1/p" "$J3")"
done
PD=$(sed -n 's#^  PD=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3"); CB=$(sed -n 's#^  CB=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3")
O_PD=$(sed -n 's#^  O_PD=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3"); O_CB=$(sed -n 's#^  O_CB=\(sha256:[0-9a-f]\{64\}\)$#\1#p' "$J3")
egal "digests lus dans le journal du passage 3 (préfixes)" "${PD:7:8} ${CB:7:8} ${O_PD:7:8} ${O_CB:7:8}" "0af5fd86 4a50d537 4dac0609 ee7e49ac"
[ "$k" = 0 ] || arret "gardes : rien n'est écrit"

opa() { # dossier liste tests : PASS/total et tests en échec
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  cp "$P08/porte.rego" "$1/"; cp "$2" "$1/taches.yml"; cp "$3" "$1/porte_test.rego"
  (cd "$1" && ec opa check policy porte.rego porte_test.rego > /dev/null 2>&1) || { echo "ec opa check en échec"; return; }
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$1/test.out" 2>&1
  echo "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$1/test.out")/$(grep -c '^test_' "$3") $(grep -oE '^data\.porte_test\.test_[a-z0-9_]*: (FAIL|ERROR)' "$1/test.out" | sed 's/^data\.porte_test\.//; s/: .*//' | sort -u | paste -sd' ' -)"
}

etape_ecrire() {
  local r
  r=0; for f in "$P08/taches.yml" "$P08/porte_test.rego" "$FRERE" "$REJEU"; do [ -z "$(git -C "$RACINE" status --porcelain -- "$f")" ] && r=$((r + 1)); done
  egal "fichiers du dépôt égaux à HEAD" "$r" 4
  [ ! -e "$GV/taches-commentee.yml" ] || arret "liste commentée déjà préparée"
  [ "$k" = 0 ] || arret "rien n'est écrit"
  echo "## préparation sous le dossier de l'étape (rien dans le dépôt)"
  mkdir -p "$B"
  python3 -I - "$GV/porte_test.rego" "$B/porte_test.rego" "$PD" "$O_PD" "$JOUR" "$HEURE" <<'PY' || arret "porte_test.rego"
import sys
s, d, pd, opd, jour, heure = sys.argv[1:]
t = open(s, encoding='utf-8').read()
a = '_prefetch_deb := "' + pd + '"\n'
assert t.count(a) == 1
t = t.replace(a, a[:-1] + f'   # C4 de la brique 16 (accord du {jour}, {heure}) : remplace {opd[:15]} (image d\'amorce)\n')
open(d, 'w', encoding='utf-8').write(t)
PY
  python3 -I - "$GV/taches.yml" "$GV/taches-commentee.yml" "$PD" "$CB" "$O_PD" "$O_CB" "$JOUR" "$REPONSE" "$HEURE" <<'PY' || arret "liste commentée"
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
  echo "## contrôles avant la copie (X-2, X-3)"
  egal "X-2 porte_test.rego sans le commentaire de fin de ligne = variante" "$(sed 's/   # C4 de la brique 16 .*$//' "$B/porte_test.rego" | sha256sum | cut -c1-64)" "$(sha "$GV/porte_test.rego")"
  egal "X-2 liste commentée : hors commentaires = variante ; lignes ajoutées, retirées" \
    "$(grep -v '^ *#' "$GV/taches-commentee.yml" | sha256sum | cut -c1-16) $(diff "$GV/taches.yml" "$GV/taches-commentee.yml" | grep -c '^>') $(diff "$GV/taches.yml" "$GV/taches-commentee.yml" | grep -c '^<')" \
    "$(grep -v '^ *#' "$GV/taches.yml" | sha256sum | cut -c1-16) 9 0"
  egal "X-2 bash -n des variantes (rejeu-bloc.sh, rejeu.sh)" "$(bash -n "$GV/rejeu-bloc.sh" && echo 0 || echo 1) $(bash -n "$GV/rejeu.sh" && echo 0 || echo 1)" "0 0"
  egal "X-3 ec opa test : liste commentée, tests préparés" "$(opa "$B/opa" "$GV/taches-commentee.yml" "$B/porte_test.rego")" "39/39 "
  [ "$k" = 0 ] || arret "contrôles avant la copie : rien n'est écrit dans le dépôt"
  echo "## copie dans le dépôt (rejeu-bloc.sh, rejeu.sh, porte_test.rego ; taches.yml : par la session)"
  cat "$GV/rejeu-bloc.sh" > "$FRERE"; cat "$GV/rejeu.sh" > "$REJEU"; cat "$B/porte_test.rego" > "$P08/porte_test.rego"
  egal "rejeu-bloc.sh du dépôt = variante" "$(sha "$FRERE")" "$(sha "$GV/rejeu-bloc.sh")"
  egal "rejeu.sh du dépôt = variante" "$(sha "$REJEU")" "$(sha "$GV/rejeu.sh")"
  egal "porte_test.rego du dépôt = fichier préparé" "$(sha "$P08/porte_test.rego")" "$(sha "$B/porte_test.rego")"
  # passage 1 : le mode du disque (775 pour rejeu.sh, antérieur) était comparé au mode de git, qui ne garde que le bit d'exécution
  egal "bit d'exécution inchangé (rejeu-bloc.sh, rejeu.sh ; git)" "$([ -x "$FRERE" ] && echo x || echo -) $([ -x "$REJEU" ] && echo x || echo -) ; $(git -C "$RACINE" ls-files -s -- "$FRERE" "$REJEU" | cut -c1-6 | paste -sd' ' -)" "x x ; 100755 100755"
  egal "shellcheck -x en place de rejeu-bloc.sh (code)" "$(cd "$(dirname "$FRERE")" && shellcheck -x "$FRERE" > /dev/null 2>&1; echo $?)" 0
  egal "shellcheck -S warning en place de rejeu.sh (lignes)" "$(shellcheck -S warning "$REJEU" 2>&1 | wc -l)" 0
  if [ "$k" != 0 ]; then
    # passage 1 : git checkout sous umask 077 avait mis les fichiers rendus en 700 et 600 ; contenu de HEAD réécrit en place (mode gardé)
    for f in "$FRERE" "$REJEU" "$P08/porte_test.rego"; do git -C "$RACINE" show "HEAD:${f#"$RACINE"/}" > "$f"; done
    arret "contrôle après la copie : les trois fichiers sont rendus à HEAD"
  fi
  git -C "$RACINE" diff --stat -- "$P08/porte_test.rego" "$FRERE" "$REJEU" | sed 's/^/  /'
  echo "liste commentée préparée (à recopier par la session) : sha256 $(sha "$GV/taches-commentee.yml")"
}

etape_controler() {
  egal "liste du dépôt = liste commentée préparée par ecrire" "$(sha "$P08/taches.yml")" "$(sha "$GV/taches-commentee.yml")"
  egal "X-2 liste du dépôt hors commentaires = variante" "$(grep -v '^ *#' "$P08/taches.yml" | sha256sum | cut -c1-16)" "$(grep -v '^ *#' "$GV/taches.yml" | sha256sum | cut -c1-16)"
  egal "X-2 rejeu-bloc.sh et rejeu.sh toujours ceux d'ecrire" \
    "$(sha "$FRERE" | cut -c1-16) $(sha "$REJEU" | cut -c1-16)" "$(sha "$GV/rejeu-bloc.sh" | cut -c1-16) $(sha "$GV/rejeu.sh" | cut -c1-16)"
  egal "X-3 ec opa test sur les fichiers du dépôt" "$(opa "$B/opa" "$P08/taches.yml" "$P08/porte_test.rego")" "39/39 "
  git -C "$RACINE" diff --stat -- "$P08/taches.yml" "$P08/porte_test.rego" "$FRERE" "$REJEU" | sed 's/^/  /'
  if [ "$k" = 0 ]; then find "$HOME/.cache/supply-chain-poc/16/c45-variantes" -delete; fi
  echo "variantes gardées effacées : $([ -e "$GV" ] && echo non || echo oui)"
}

"etape_$1"
nettoyer; trap - EXIT
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
