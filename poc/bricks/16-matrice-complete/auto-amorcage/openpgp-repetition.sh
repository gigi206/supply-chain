#!/usr/bin/env bash
# shellcheck disable=SC1090,SC1091,SC2016,SC2030,SC2031,SC2034,SC2329   # définitions extraites puis sourcées ; TD, RB et h (sous-shell)
# lus par variante_openpgp ; étapes appelées par "etape_$e"
# Auto-amorçage, OpenPGP : repetition de la variante d'openpgp-go-4.sh dans la couche racine de la graine (accord « Lancer (Reco.) »
# du propriétaire, question 2026-12-06T22:55:22Z, réponse 22:55:40Z). Prédictions : openpgp-predictions.md (fe2edb7a), R-1 à R-10.
# Écrit après l'accord. Ni Zot, ni cluster, ni VM, ni clé du PoC : la clé est JETABLE, créée dans la racine Debian de la 09.
# Étapes (journal openpgp-repetition-<étape>.log dans ce dossier ; un journal existant n'est jamais réécrit) :
#   mesure   contrôles ; variante construite comme au banc (copie de rejeu-bloc.sh, openpgp-inserer.py, variante_openpgp) sous
#            ~/.cache/supply-chain-poc/16/openpgp ; deb d'entrée copié du cache de la 07d (sha256 contrôlé) ; repetition de la
#            variante ; journal de la variante recopié en openpgp-repetition.log ($HOME → ~) ; R-1 à R-8 ; si 0 KO, effacement de
#            tout le dossier de travail dans l'espace de noms (R-9) ; R-10. Un piège de sortie efface la clé privée jetable
#            (repetition-secrets) dans tous les cas ; en cas d'échec, le reste du dossier est gardé pour le diagnostic.
#   effacer  effacement seul du dossier de travail, dans l'espace de noms, puis contrôle d'absence (rejouable).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/openpgp-repetition.sh <étape>
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$h" rev-parse --show-toplevel)
b=$repo/poc/bricks
W=$HOME/.cache/supply-chain-poc/16/openpgp
OPGP=$b/07d-deb-go126/openpgp-go-4.sh
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
REF=$b/07d-deb-go126/resultats/openpgp-go-4-repetition.log
DEB_ORIGINE=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb
COPIE=$h/openpgp-repetition.log
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
compte() { grep -c "$@" || true; }
ko() { echo "KO   $*"; exit 1; }
extraire_defs() { # FICHIER NOM… : fonctions (une ligne ou jusqu'à la ligne « } ») et constantes NOM= (copie d'openpgp-banc.sh)
  python3 -I - "$@" <<'PY'
import sys
lignes = open(sys.argv[1], encoding="utf-8").read().splitlines()
for nom in sys.argv[2:]:
    trouve = [i for i, l in enumerate(lignes) if l.startswith(nom + "() {") or l.startswith(nom + "=")]
    assert len(trouve) == 1, f"{nom} : {len(trouve)} définition(s)"
    i = trouve[0]
    if lignes[i].startswith(nom + "=") or lignes[i].rstrip().endswith("}"):
        print(lignes[i]); continue
    j = i
    while lignes[j] != "}":
        j += 1
    print("\n".join(lignes[i:j + 1]))
PY
}
normaliser() { # JOURNAL : lignes OK normalisées (règle de R-6, openpgp-predictions.md)
  python3 -I - "$1" <<'PY'
import re, sys
for l in open(sys.argv[1], encoding="utf-8"):
    if not l.startswith("OK"):
        continue
    l = l.rstrip("\n")
    l = re.sub(r"(?<![0-9A-Za-z])[0-9A-Fa-f]{12,}(?![0-9A-Za-z])", "H", l)
    l = re.sub(r"\[[0-9]+ k?B\]", "[N]", l)
    l = re.sub(r"[/~][^ ]*", "P", l)
    print(l)
PY
}
effacer_cle() { # piège de sortie : la clé privée jetable n'est jamais laissée sur le disque
  if [ -e "$HOME/.cache/supply-chain-poc/16/openpgp/td/openpgp-go-4/repetition-secrets" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/openpgp/td/openpgp-go-4/repetition-secrets" -delete \
      || echo "KO   effacement de repetition-secrets : code $?"
    echo "piège : repetition-secrets $([ -e "$HOME/.cache/supply-chain-poc/16/openpgp/td/openpgp-go-4/repetition-secrets" ] && echo PRÉSENT || echo effacé)"
  fi
}
etape_effacer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/openpgp" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/openpgp" -delete || echo "  find : code $?"
  fi
  egal "R-9 dossier de travail absent" "$([ -e "$W" ] && echo présent || echo absent)" absent
  [ "$k" = 0 ]
}
etape_mesure() {
  local s rc V deb_sha
  egal "contrôle : rejeu-bloc.sh, openpgp-go-4.sh, openpgp-inserer.py, ce script égaux à HEAD (lignes de git status)" \
    "$(git -C "$repo" status --porcelain -- "$FRERE" "$OPGP" "$h/openpgp-inserer.py" "$h/openpgp-repetition.sh" | wc -l)" 0
  egal "contrôle : bilan du banc" "$(tail -1 "$h/openpgp-banc.log" | sed -E 's/.*bilan : //')" "17 OK, 0 KO"
  s=$(sed -n -E '1s/.*, ([0-9a-f]{8})$/\1/p' "$h/openpgp-banc.log")
  egal "contrôle : rejeu-bloc.sh, openpgp-go-4.sh, openpgp-inserer.py inchangés depuis le commit du banc (${s:-?})" \
    "$(git -C "$repo" diff --quiet "${s:-HEAD}" HEAD -- "$FRERE" "$OPGP" "$h/openpgp-inserer.py" && echo inchangés || echo modifiés)" inchangés
  [ "$k" = 0 ] || ko "contrôles en écart : rien n'est lancé"
  [ ! -e "$W" ] || ko "dossier de travail existant : étape effacer d'abord"
  [ ! -e "$COPIE" ] || ko "openpgp-repetition.log existe déjà : le renommer en -passageN d'abord"
  trap effacer_cle EXIT
  trap 'exit 143' TERM INT
  mkdir -p "$W/td" "$W/rb"   # RB d'avance : la variante ne crée pas R

  cp "$FRERE" "$W/rejeu-bloc.sh"
  python3 -I "$h/openpgp-inserer.py" "$W/rejeu-bloc.sh" "$OPGP"
  echo "copie de rejeu-bloc.sh après insertion : sha256 $(sha256sum < "$W/rejeu-bloc.sh" | cut -c1-64) (contrôle du second commit)"
  extraire_defs "$W/rejeu-bloc.sh" echec remplacer_texte variante_openpgp GRAINE_OCI GRAINE RACINE_GRAINE > "$W/defs.sh"
  set +e
  ( set -e; . "$W/defs.sh"; h=$b/07d-deb-go126; TD=$W/td; RB=$W/rb; variante_openpgp ) 2>&1 | sed 's/^/  /'; rc=${PIPESTATUS[0]}
  set -e
  [ "$rc" = 0 ] || ko "variante_openpgp : code $rc"
  . <(extraire_defs "$W/rejeu-bloc.sh" GRAINE GRAINE_OCI RACINE_GRAINE)
  V=$W/td/variantes/openpgp-go-4.sh
  echo "variante : sha256 $(sha256sum < "$V" | cut -c1-64) (h = 07d-deb-go126, TD = ~/.cache/supply-chain-poc/16/openpgp/td, RB = …/rb) ;" \
    "l'en-tête du journal de la variante porte le sha256 d'openpgp-go-4.sh d'origine (here=\$h), pas celui de la variante"

  deb_sha=$(sed -n -E 's/^DEB_SHA=([0-9a-f]{64})$/\1/p' "$OPGP")
  mkdir -p "$W/td/openpgp-go-4-entree/deb"
  cp -- "$DEB_ORIGINE" "$W/td/openpgp-go-4-entree/deb/"
  egal "deb d'entrée copié du cache de la 07d (sha256)" "$(sha256sum < "$W/td/openpgp-go-4-entree/deb/sample-app_1.0.0-4_amd64.deb" | cut -c1-64)" "$deb_sha"
  [ "$k" = 0 ] || ko "deb d'entrée en écart : rien n'est lancé"

  echo "### repetition de la variante : $(date -u +%FT%TZ)"
  set +e
  timeout 300 bash "$V" repetition > "$W/repetition.out" 2>&1; rc=$?
  set -e
  echo "### fin de repetition : $(date -u +%FT%TZ), code $rc"
  [ -f "$W/rb/openpgp-go-4-repetition.log" ] || ko "journal de la variante absent (sortie : $(wc -l < "$W/repetition.out") lignes, gardée dans le dossier de travail)"
  sed "s#$HOME#~#g" "$W/rb/openpgp-go-4-repetition.log" > "$COPIE"
  echo "journal de la variante recopié : ${COPIE#"$repo"/} ($(wc -l < "$COPIE") lignes)"

  egal "R-1 code ; lignes OK, KO, ÉCART" "$rc $(compte '^OK' "$COPIE") $(compte '^KO' "$COPIE") $(compte '^ÉCART' "$COPIE")" "0 66 0 0"
  egal "R-2 extraction de la couche racine" \
    "$(compte -x -F "OK   couche ${RACINE_GRAINE:7:12} de ${GRAINE:7:12} extraite dans ~/.cache/supply-chain-poc/16/openpgp/td/openpgp-go-4/repetition-vierge" "$COPIE")" 1
  egal "R-3 lignes « tar : code »" "$(compte '^  tar : code' "$COPIE")" 0
  s=$(grep -A2 '^outils (amorce) : ' "$COPIE" || true)
  egal "R-4 outils (amorce) : apt 3.0.3 ; sqv 1.3.0-3+b2 ; gnupg 2.4.7-21+deb13u1 ; gpgv non trouvé ; sqv présent ; gpgv absent" \
    "$(compte -F 'apt 3.0.3' <<<"$s") $(compte -F 'sqv 1.3.0-3+b2' <<<"$s") $(compte -F 'gnupg 2.4.7-21+deb13u1' <<<"$s") $(compte -F 'no packages found matching gpgv' <<<"$s") $(compte -x '     /usr/bin/sqv présent' <<<"$s") $(compte -x '     /usr/bin/gpgv absent' <<<"$s")" \
    "1 1 1 1 1 1"
  egal "R-5 P5 dans la graine" "$(compte -E '^OK   P5 \(amorce\) : vérificateur nommé par le refus : +2 Sub-process /usr/bin/sqv$' "$COPIE")" 1
  normaliser "$REF" > "$W/ref.norm"; normaliser "$COPIE" > "$W/copie.norm"
  egal "R-6 lignes OK normalisées : nombres (07d, graine) ; suites" \
    "$(wc -l < "$W/ref.norm") $(wc -l < "$W/copie.norm") $(cmp -s "$W/ref.norm" "$W/copie.norm" && echo égales || echo différentes)" "66 66 égales"
  cmp -s "$W/ref.norm" "$W/copie.norm" || { diff "$W/ref.norm" "$W/copie.norm" | head -20 | sed 's/^/  | /'; } || true
  egal "R-7 deb téléchargés égaux ; deb du dépôt inchangé ; aucun en-tête de clé privée" \
    "$(compte '^OK   deb téléchargé par apt' "$COPIE") $(compte '^OK   deb du dépôt signé inchangé' "$COPIE") $(compte "^OK   aucun fichier .* ne porte d'en-tête de clé privée" "$COPIE")" "4 1 1"
  egal "R-8 journal recopié : \$HOME ; adresses ; blocs OpenPGP armurés" \
    "$(compte -F "$HOME" "$COPIE") $(compte -E '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}' "$COPIE") $(compte -e '-----BEGIN PGP' "$COPIE")" "0 0 0"

  if [ "$k" = 0 ]; then
    etape_effacer || true   # R-9 compté par egal ; le bilan final le reprend
  else
    echo "écart : dossier de travail gardé pour le diagnostic (la clé jetable est effacée par le piège) ; décision avec le propriétaire"
  fi
  egal "R-10 dépôt : fichiers nouveaux hors journaux de ce script (01-forgejo-sync/README.md exclu)" \
    "$(git -C "$repo" status --porcelain --untracked-files=all | grep -v -e 'poc/bricks/01-forgejo-sync/README.md' -e 'auto-amorcage/openpgp-repetition-mesure.log' | paste -sd' ' -)" \
    "?? poc/bricks/16-matrice-complete/auto-amorcage/openpgp-repetition.log"
  echo "bilan : $n OK, $k KO"
  [ "$k" = 0 ]
}

e=${1:-}
case "$e" in
  mesure|effacer)
    j=$h/openpgp-repetition-$e.log
    [ ! -e "$j" ] || { echo "journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
    set +e
    { set -e; echo "# openpgp-repetition.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_$e"; } 2>&1 \
      | sed -u -E '/[Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]/c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | tee "$j"
    rc=${PIPESTATUS[0]}
    echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
    exit "$rc" ;;
  *) echo "usage : $0 mesure | effacer" >&2; exit 64 ;;
esac
