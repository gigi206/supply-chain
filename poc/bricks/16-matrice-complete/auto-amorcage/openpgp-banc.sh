#!/usr/bin/env bash
# shellcheck disable=SC1090,SC1091,SC2016,SC2034   # définitions extraites puis sourcées ; TD, RB lus par variante_openpgp
# Auto-amorçage, OpenPGP : banc sur l'hôte seul (ni cluster, ni Zot, ni VM, ni clé, ni signature, rien d'extrait), sur des COPIES.
# Précédent D2 : joué avant la question, une fois commité et relu par le conseiller. Prédictions : openpgp-predictions.md (B-0 à B-8).
# Journal : openpgp-banc.log (jamais réécrit). Dossier de travail sous ~/.cache/supply-chain-poc/16/openpgp-banc, effacé à la fin.
#   B-0  rejeu-bloc.sh, openpgp-go-4.sh, openpgp-inserer.py et ce banc égaux à HEAD
#   B-1  openpgp-inserer.py sur une copie de rejeu-bloc.sh : 0 ligne retirée, 7 ajoutées, bash -n ; seconde insertion refusée
#   B-2  variante_openpgp (copie, set -e comme rejeu-bloc.sh) : code 0, aucune ligne KO, syntaxe de la variante OK
#   B-3  diff openpgp-go-4.sh / variante : « 10 10 » ; occurrences library/debian, sbuild-debian13, sed des ./ : « 0 3 1 » ;
#        lignes OCI= et DEB_M= de la variante : la disposition des graines et le manifeste de la graine
#   B-4  couche() de la variante sur la graine : la couche racine ; sur l'artefact du deb (disposition gardée par la 07d, ligne 186
#        des préalables) : sa couche unique, qui ne contient que le deb, égale à celle de couche() d'origine
#   B-5  témoins de couche() : d'origine sur la graine (refus), de la variante et d'origine sur l'amorce (admis tous deux : ce qui
#        écarte l'amorce, ce sont OCI et DEB_M, B-3)
#   B-6  lignes 193 à 202 des préalables de la variante, jouées sur la graine (tar -t en flux, sans extraction)
#   B-7  témoin : les mêmes lignes sans le retrait des ./ (tout « absent », 0 fichier passwd) ; contrôle positif : lignes
#        d'origine sur l'amorce, égales au journal du rejeu go-amont-3
#   B-8  pipefail : la ligne t= de la variante sur une couche absente écrit la ligne KO
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$h" rev-parse --show-toplevel)
b=$repo/poc/bricks
B=$HOME/.cache/supply-chain-poc/16/openpgp-banc
J=$h/openpgp-banc.log
OPGP=$b/07d-deb-go126/openpgp-go-4.sh
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
AMORCE_OCI=$HOME/.cache/supply-chain-poc/08/telechargements/oci/amont/library/debian
ARTEFACT_OCI=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4-entree/layout   # disposition tirée de Zot par les préalables de la 07d
[ ! -e "$J" ] || { echo "KO   journal existant openpgp-banc.log : le renommer en -passageN d'abord" >&2; exit 1; }
[ ! -e "$B" ] || { echo "KO   dossier de banc existant" >&2; exit 1; }
mkdir -p "$B"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
compte() { grep -c "$@" || true; }
extraire_defs() { # FICHIER NOM… : fonctions (une ligne ou jusqu'à la ligne « } ») et constantes NOM=, dans l'ordre demandé
  python3 -I - "$@" <<'PY'
import re, sys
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
couche_de() { # FICHIER OCI MANIFESTE : fonction couche() du fichier, jouée seule
  local f=$1; shift
  ( eval "$(extraire_defs "$f" couche)"; couche "$@" ) 2> /dev/null
}
preal() { # FICHIER SORTIE [sans-retrait] : constantes et couche() du fichier, puis ses lignes « l=$(couche » à « utilisateur _apt »
  python3 -I - "$1" "${3:-}" > "$2" <<'PY'
import sys
f, mode = sys.argv[1], sys.argv[2]
lignes = open(f, encoding="utf-8").read().splitlines()
i = [n for n, l in enumerate(lignes) if l.startswith('  l=$(couche "$OCI/')]
j = [n for n, l in enumerate(lignes) if l.startswith('  echo "utilisateur _apt')]
assert len(i) == 1 and len(j) == 1 and i[0] < j[0], f"bornes des préalables : {i} {j}"
corps = "\n".join(lignes[i[0]:j[0] + 1])
if mode == "sans-retrait":
    assert corps.count(' | sed "s#^[.]/##"') == 1, "retrait des ./ absent"
    corps = corps.replace(' | sed "s#^[.]/##"', "")
print("set -euo pipefail")
print("export LC_ALL=C")
PY
  extraire_defs "$1" BASE RD OCI DEB_M couche >> "$2"
  python3 -I - "$1" "${3:-}" >> "$2" <<'PY'
import sys
f, mode = sys.argv[1], sys.argv[2]
lignes = open(f, encoding="utf-8").read().splitlines()
i = [n for n, l in enumerate(lignes) if l.startswith('  l=$(couche "$OCI/')][0]
j = [n for n, l in enumerate(lignes) if l.startswith('  echo "utilisateur _apt')][0]
corps = "\n".join(lignes[i:j + 1])
if mode == "sans-retrait":
    corps = corps.replace(' | sed "s#^[.]/##"', "")
print(corps)
PY
}
presences() { sed -n -E 's/^  ([^ ]+ : (présent|absent))$/\1/p' "$1" | paste -sd';' -; }

{
  echo "# openpgp-banc.sh, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD)"
  egal "B-0 rejeu-bloc.sh, openpgp-go-4.sh, openpgp-inserer.py, openpgp-banc.sh égaux à HEAD (lignes de git status)" \
    "$(git -C "$repo" status --porcelain -- "$FRERE" "$OPGP" "$h/openpgp-inserer.py" "$h/openpgp-banc.sh" | wc -l)" 0

  cp "$FRERE" "$B/rejeu-bloc.sh"; cp "$FRERE" "$B/rejeu-bloc-2.sh"
  python3 -I "$h/openpgp-inserer.py" "$B/rejeu-bloc.sh" "$OPGP"
  egal "B-1 copie de rejeu-bloc.sh : lignes retirées, ajoutées ; bash -n" \
    "$(diff "$FRERE" "$B/rejeu-bloc.sh" | compte '^<') $(diff "$FRERE" "$B/rejeu-bloc.sh" | compte '^>') $(bash -n "$B/rejeu-bloc.sh" && echo 0 || echo 1)" "0 7 0"
  python3 -I "$h/openpgp-inserer.py" "$B/rejeu-bloc-2.sh" "$OPGP" > /dev/null
  egal "B-1 seconde insertion sur la même copie" \
    "$(python3 -I "$h/openpgp-inserer.py" "$B/rejeu-bloc-2.sh" "$OPGP" > /dev/null 2>&1 && echo admise || echo refusée)" refusée

  extraire_defs "$B/rejeu-bloc.sh" echec remplacer_texte variante_openpgp GRAINE_OCI GRAINE RACINE_GRAINE > "$B/defs.sh"
  set +e
  ( set -e; . "$B/defs.sh"; h=$b/07d-deb-go126; TD=$B/td; RB=$B/rb; variante_openpgp ) > "$B/var.out" 2>&1; rc=$?
  set -e
  sed 's/^/  /' "$B/var.out"
  V=$B/td/variantes/openpgp-go-4.sh
  egal "B-2 variante_openpgp : code ; lignes KO ; ligne OK de syntaxe" \
    "$rc $(compte '^KO' "$B/var.out") $(compte "^OK   variante d'openpgp-go-4.sh : syntaxe" "$B/var.out")" "0 0 1"
  egal "B-3 lignes retirées, ajoutées (openpgp-go-4.sh, variante)" \
    "$(diff "$OPGP" "$V" | compte '^<') $(diff "$OPGP" "$V" | compte '^>')" "10 10"
  egal "B-3 occurrences dans la variante : library/debian ; sbuild-debian13 ; retrait des ./" \
    "$(compte 'library/debian' "$V") $(compte 'sbuild-debian13' "$V") $(compte -F ' | sed "s#^[.]/##")' "$V")" "0 3 1"

  . <(extraire_defs "$B/rejeu-bloc.sh" GRAINE_OCI GRAINE RACINE_GRAINE)
  egal "B-3 lignes OCI= et DEB_M= de la variante" "$(grep -E '^(OCI|DEB_M)=' "$V" | paste -sd' ' -)" "OCI=${GRAINE_OCI%/*} DEB_M=${GRAINE#sha256:}"
  DEB_M=$(sed -n -E 's/^DEB_M=([0-9a-f]{64})$/\1/p' "$OPGP")
  egal "B-4 couche() de la variante sur la graine" "$(couche_de "$V" "$GRAINE_OCI" "${GRAINE#sha256:}")" "${RACINE_GRAINE#sha256:}"
  ART_M=$(sed -n -E 's/^ARTEFACT=.*@sha256:([0-9a-f]{64})$/\1/p' "$OPGP")
  c=$(couche_de "$V" "$ARTEFACT_OCI" "$ART_M" || true)
  egal "B-4 couche() de la variante sur l'artefact du deb (ligne 186) : égale à l'origine ; contenu de la couche" \
    "$([ -n "$c" ] && [ "$c" = "$(couche_de "$OPGP" "$ARTEFACT_OCI" "$ART_M")" ] && echo égale || echo "différente ou refusée (${c:-vide})") $(tar -tf "$ARTEFACT_OCI/blobs/sha256/${c:-absente}" 2> /dev/null || echo illisible)" \
    "égale $(sed -n -E 's/^DEB=([^ ]+)$/\1/p' "$OPGP")"
  egal "B-5 témoins : couche() d'origine sur la graine ; de la variante sur l'amorce ; d'origine sur l'amorce" \
    "$(couche_de "$OPGP" "$GRAINE_OCI" "${GRAINE#sha256:}" > /dev/null && echo admis || echo refus) $(couche_de "$V" "$AMORCE_OCI" "$DEB_M" > /dev/null && echo admis || echo refus) $(couche_de "$OPGP" "$AMORCE_OCI" "$DEB_M" > /dev/null && echo admis || echo refus)" \
    "refus admis admis"

  preal "$V" "$B/pre.sh"
  set +e; bash "$B/pre.sh" > "$B/pre.out" 2>&1; rc=$?; set -e
  sed 's/^/  | /' "$B/pre.out"
  egal "B-6 préalables de la variante sur la graine : code ; lignes KO" "$rc $(compte '^KO' "$B/pre.out")" "0 0"
  egal "B-6 manifeste et couche racine contrôlés ; nombre d'entrées" \
    "$(compte "^OK   manifeste ${GRAINE:7:12} et couche ${RACINE_GRAINE:7:12} " "$B/pre.out") $(sed -n -E 's/^  ([0-9]+) entrées$/\1/p' "$B/pre.out")" "1 12053"
  egal "B-6 présents, absents" "$(presences "$B/pre.out")" \
    "usr/bin/sqv : présent;usr/bin/gpgv : absent;usr/bin/gpg : présent;usr/share/apt/default-sequoia.config : présent;etc/apt/apt.conf.d/docker-clean : absent"
  egal "B-6 _apt et passwd" "$(grep '^utilisateur _apt' "$B/pre.out")" \
    "utilisateur _apt dans la racine Debian : 1 ligne(s) ; dans la couche de l'amorce : 1 fichier passwd"

  preal "$V" "$B/pre-temoin.sh" sans-retrait
  set +e; bash "$B/pre-temoin.sh" > "$B/pre-temoin.out" 2>&1; rc=$?; set -e
  egal "B-7 témoin sans retrait des ./ : code ; entrées ; présents, absents ; passwd" \
    "$rc $(sed -n -E 's/^  ([0-9]+) entrées$/\1/p' "$B/pre-temoin.out") $(presences "$B/pre-temoin.out") $(grep -o '[0-9]* fichier passwd' "$B/pre-temoin.out")" \
    "0 12053 usr/bin/sqv : absent;usr/bin/gpgv : absent;usr/bin/gpg : absent;usr/share/apt/default-sequoia.config : absent;etc/apt/apt.conf.d/docker-clean : absent 0 fichier passwd"
  preal "$OPGP" "$B/pre-origine.sh"
  set +e; bash "$B/pre-origine.sh" > "$B/pre-origine.out" 2>&1; rc=$?; set -e
  egal "B-7 contrôle positif, lignes d'origine sur l'amorce : code ; entrées ; présents, absents ; passwd" \
    "$rc $(sed -n -E 's/^  ([0-9]+) entrées$/\1/p' "$B/pre-origine.out") $(presences "$B/pre-origine.out") $(grep -o '[0-9]* fichier passwd' "$B/pre-origine.out")" \
    "0 3271 usr/bin/sqv : présent;usr/bin/gpgv : absent;usr/bin/gpg : absent;usr/share/apt/default-sequoia.config : présent;etc/apt/apt.conf.d/docker-clean : présent 1 fichier passwd"

  { echo "set -euo pipefail"; extraire_defs "$V" OCI; echo "l=couche-absente"; grep -F '  t=$(tar -tf "$OCI/' "$V"; } > "$B/pipefail.sh"
  egal "B-8 ligne t= de la variante sur une couche absente (pipefail)" \
    "$(bash "$B/pipefail.sh" 2> /dev/null | grep '^KO' || true)" "KO   tar -t de la couche : code 2"

  find "$HOME/.cache/supply-chain-poc/16/openpgp-banc" -delete
  echo "dossier de banc effacé : $([ -e "$B" ] && echo non || echo oui)"
  echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
  [ "$k" = 0 ]
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
