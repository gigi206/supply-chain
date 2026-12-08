#!/usr/bin/env bash
# Brique 16, Debian 12, Q : banc à sec de la liste revue (prédictions A-1 à R-1 : resultats/d12-q-predictions.md, fcc7066e).
# Hôte seul : ni cluster, ni vrai Zot, ni VM, aucune signature, aucun téléchargement. Rien n'est modifié dans le dépôt : la
# variante de taches.yml et le fichier de test du banc sont écrits sous ~/.cache/supply-chain-poc/16/q-banc, effacé à la fin.
# Valeurs lues dans les fichiers et les journaux (T2, D2, P, B, 07d), jamais recopiées.
# Modèle : auto-amorcage/c45-banc.sh (bib, essai, cas M, listee).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/d12-q-banc.sh
#   journal : resultats/d12-q-banc.log, jamais réécrit (passage suivant : PASSAGE=N, journal d12-q-banc-passageN.log)
#   GARDER=1 : copie la variante dans ~/.cache/supply-chain-poc/16/q-variante (refusé s'il existe), lue à l'application.
# Les commentaires ajoutés portent la marque @ACCORD_Q@, remplacée à l'application par l'accord du propriétaire.
# shellcheck disable=SC2034  # LISTE est lue par listee, chargée par eval depuis commun.sh
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
b=$RACINE/poc/bricks
here=$b/16-matrice-complete
R=$here/resultats
LOG=$R/d12-q-banc${PASSAGE:+-passage$PASSAGE}.log
B=$HOME/.cache/supply-chain-poc/16/q-banc
GV=$HOME/.cache/supply-chain-poc/16/q-variante
P08=$b/08-trust-plane/politique/porte
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
COMMUN=$b/08-trust-plane/commun.sh
T2L=$R/d12-t2-bundles-taches.log
D2L=$R/d12-d2-bundle-tache.log
D2B=$R/d12-d2-build.log
PFL=$R/d12-p-fermeture.log
BBL=$R/d12-b-build.log
PROV=$b/07d-deb-go126/resultats/construction-go-4-provenance.log
O8=$HOME/.cache/supply-chain-poc/08
CPOL=$O8/telechargements/conforma-policy
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
TPUB=$O8/pki/taches.pub
REG=$(sed -n 's/^REG=\([a-z0-9.-]*:[0-9]*\) .*/\1/p' "$COMMUN")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
[ "${GARDER:-0}" != 1 ] || [ ! -e "$GV" ] || { echo "dossier déjà présent : $GV" >&2; exit 2; }
exec > >(sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/16/q-banc" -delete; }
trap nettoyer EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
echo "# d12-q-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "GARDER=${GARDER:-0}"
echo "ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}') ; bibliothèque $CPOL_COMMIT ; tkn $(tkn version --component client)"
[ -n "$REG" ] && [ -n "$CPOL_COMMIT" ] && [ -s "$TPUB" ] || { echo "KO   REG, CPOL_COMMIT ou taches.pub introuvable"; exit 1; }
mkdir -p "$B"

echo "## valeurs lues dans les fichiers"
bundle_de() { sed -n "s#^BUNDLE POUSSÉ $1 : $REG/tekton/[a-z]*/$1@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$2"; }
PD=$(bundle_de prefetch-deb "$T2L"); CB=$(bundle_de construire-builder "$T2L"); CD=$(bundle_de construire-deb "$D2L")
for v in PD CB CD; do echo "  $v=${!v:-VIDE}"; done
F_PD=$here/debian12/taches/prefetch-deb.signee.yaml
F_CB=$here/debian12/taches/construire-builder.signee.yaml
F_CD=$here/debian12/taches/construire-deb.signee.yaml

echo "## A  entrées"
r=0; for f in "$P08/taches.yml" "$P08/porte.rego" "$P08/porte_test.rego" "$FRERE"; do
  [ -z "$(git -C "$RACINE" status --porcelain -- "$f")" ] && r=$((r + 1)); done
egal "A-1 fichiers égaux à HEAD" "$r" 4
egal "A-2 une seule valeur pour chaque digest" "$(for v in "$PD" "$CB" "$CD"; do grep -c . <<< "$v"; done | paste -sd' ' -)" "1 1 1"
egal "A-2 préfixes" "${PD:7:8} ${CB:7:8} ${CD:7:8}" "c97c73d4 fda4f065 bde403c3"
r=0; for f in "$F_PD" "$F_CB" "$F_CD"; do
  if tkn task verify "$f" -K "$TPUB" > "$B/verif.out" 2>&1; then r=$((r + 1)); else echo "  refus : ${f##*/} : $(head -c 200 "$B/verif.out")"; fi
done
egal "A-3 tkn task verify des 3 fichiers signés de debian12/taches (taches.pub)" "$r" 3
egal "A-4 liste de HEAD : références ; empreinte ; présence des trois" \
  "$(grep -c 'ref: sha256:' "$P08/taches.yml") ; $(sha "$P08/taches.yml" | cut -c1-16) ; $(grep -c -e "${PD#sha256:}" -e "${CB#sha256:}" -e "${CD#sha256:}" "$P08/taches.yml")" \
  "21 ; 8951cb81a52b01aa ; 0"

echo "## V  variante de la liste (ajouts seuls, après les références de chaque clé)"
mkdir -p "$B/v"
python3 -I - "$P08/taches.yml" "$B/v/taches.yml" "$REG" "$PD" "$CB" "$CD" <<'PY'
import sys
s, d, reg, pd, cb, cd = sys.argv[1:]
lignes = open(s, encoding='utf-8').read().split('\n')
ajouts = {
    'prefetch-deb': (pd, [
        "    # Brique 16, Debian 12, T (signée sous l'accord « Tout lancer (Reco.) » du 07/12/2026, 17:43:07 UTC ; journal",
        "    # 16-matrice-complete/resultats/d12-t2-signer-taches.log) : 16-matrice-complete/debian12/taches/prefetch-deb.signee.yaml,",
        "    # copie de la version de C2 (0af5fd86) pour bookworm et bookworm-security (un seul arbre miroir/) ; même image (graine),",
        "    # même nom, donc même sortie prefetch-deb-sortie. A produit la fermeture builds/fermetures/sample-app-deb12@2ba7f426 (P).",
        "    # Ajoutée par Q (@ACCORD_Q@) ; 0af5fd86 (trixie) reste listée",
    ]),
    'construire-builder': (cb, [
        "    # Brique 16, Debian 12, T (même accord, même journal) : 16-matrice-complete/debian12/taches/construire-builder.signee.yaml,",
        "    # copie de la version de C2 (4a50d537) : racine trixie, chroot de sbuild bookworm (second miroir) ; même nom, donc même",
        "    # NetworkPolicy builder-sans-sortie. A construit builds/builders/sbuild-debian12@5b257f00 (B). La provenance du",
        "    # constructeur est hors du jugement de la porte (porte.rego, lignes 87 et 88) : listée sans effet mesuré.",
        "    # Ajoutée par Q (@ACCORD_Q@) ; 4a50d537 (trixie) reste listée",
    ]),
    'construire-deb': (cd, [
        "    # Brique 16, Debian 12, D (signée sous l'accord « Tout lancer (Reco.) » du 08/12/2026, 09:06:09 UTC ; journal",
        "    # 16-matrice-complete/resultats/d12-d2-signer-tache.log) : 16-matrice-complete/debian12/taches/construire-deb.signee.yaml,",
        "    # gabarit de la 07d avec l'image builds/builders/sbuild-debian12@5b257f00, chroot et suite bookworm (lignes 12 et 68) ;",
        "    # même nom, donc même NetworkPolicy construction-deb-sans-sortie et même règle construction_kata. A construit",
        "    # builds/sample-app-deb12@ca044da7 (D, deux builds identiques). Ajoutée par Q (@ACCORD_Q@) ; fc29f221 (trixie) reste listée",
    ]),
}
for nom, (ref, com) in ajouts.items():
    cle = '  oci://%s/tekton/tasks/%s:' % (reg, nom)
    assert lignes.count(cle) == 1, cle
    i = lignes.index(cle) + 1
    der = None
    while i < len(lignes) and (lignes[i].startswith('    ') or lignes[i] == ''):
        if lignes[i].startswith('    - ref: '):
            der = i
        i += 1
    assert der is not None, nom
    lignes[der + 1:der + 1] = com + ['    - ref: ' + ref]
open(d, 'w', encoding='utf-8').write('\n'.join(lignes))
PY
L=$B/v/taches.yml
egal "V-1 lignes ref ajoutées, lignes retirées ; références" \
  "$(diff "$P08/taches.yml" "$L" | grep -c '^> *- ref: ') $(diff "$P08/taches.yml" "$L" | grep -c '^<') ; $(grep -c 'ref: sha256:' "$L")" "3 0 ; 24"
derniere() { # clé : dernière référence sous la clé
  awk -v d="  oci://$REG/tekton/tasks/$1:" '$0 == d {b = 1; next} b && /^  [^ ]/ {b = 0} b && $1 == "-" && $2 == "ref:" {r = $3} END {print r}' "$L"
}
r=0; [ "$(derniere prefetch-deb)" = "$PD" ] && r=$((r + 1)); [ "$(derniere construire-builder)" = "$CB" ] && r=$((r + 1))
[ "$(derniere construire-deb)" = "$CD" ] && r=$((r + 1))
egal "V-2 nouvelle référence en dernier sous sa clé" "$r" 3
echo "  marques @ACCORD_Q@ dans la variante : $(grep -c '@ACCORD_Q@' "$L")"
echo "  sha256 de la variante (avant remplacement de la marque) : $(sha "$L")"

echo "## T  ec opa test (bibliothèque du commit de la porte, sans ses tests)"
bib() { # dossier liste tests
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  cp "$P08/porte.rego" "$1/"; cp "$3" "$1/porte_test.rego"; cp "$2" "$1/taches.yml"
}
bib "$B/head" "$P08/taches.yml" "$P08/porte_test.rego"
bib "$B/var" "$L" "$P08/porte_test.rego"
egal "T-1 ec opa check (règles et tests ; la variante est jugée par T-3)" "$( (cd "$B/var" && ec opa check policy porte.rego porte_test.rego) > /dev/null 2>&1 && echo OK || echo KO)" OK
nt=$(grep -c '^test_' "$P08/porte_test.rego")
essai() { # dossier : PASS/total et tests en échec
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$1/test.out" 2>&1
  echo "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$1/test.out")/$nt $(grep -oE '^data\.porte_test\.test_[a-z0-9_]*: (FAIL|ERROR)' "$1/test.out" | sed 's/^data\.porte_test\.//; s/: .*//' | sort -u | paste -sd' ' -)"
}
egal "T-2 liste et tests de HEAD" "$(essai "$B/head")" "39/39 "
egal "T-3 liste variante, tests de HEAD" "$(essai "$B/var")" "39/39 "

echo "## M  fermeture deb faite par prefetch-deb bookworm (fichier du banc, paquet porte_test, hors du dépôt)"
python3 -I - "$P08/porte_test.rego" "$B/banc_test.rego" "$PD" <<'PY'
import sys
s, d, n = sys.argv[1:]
t = open(s, encoding='utf-8').read()
i = t.index('\n_prov_fd := ') + 1
j = t.index('\n])\n', i) + 3
prov = t[i:j].replace('_prov_fd := ', '_banc_prov(ref) := ', 1)
assert prov.count('_prefetch_deb') == 1
prov = prov.replace('_prefetch_deb', 'ref')
f = f'''package porte_test

import rego.v1

import data.porte

{prov}
_banc_verif(ref, opts) := _ok(data.banc.fermetures[ref]) if {{
	opts.public_key != ""
	opts.ignore_rekor == true
	data.banc.fermetures[ref]
}} else := {{"success": false, "errors": ["no matching attestations"], "attestations": []}}

_banc_juge(fermetures) := {{d |
	some d in porte.deny with input.attestations as [_deb_bon]
		with data.rule_data__configuration__ as _regles
		with data.config.default_sigstore_opts as _opts
		with data.banc.fermetures as fermetures
		with ec.sigstore.verify_attestation as _banc_verif
}}

_banc_bookworm := _banc_prov("{n}")

test_banc_m1_bookworm_admise if {{
	v := _banc_juge({{_ref_fd: [_banc_bookworm], _ref_fs: [_prov_fs]}})
	not "porte.fermeture_plateforme" in _codes(v)
	not "porte.construction_kata" in _codes(v)
}}

test_banc_m2_bookworm_refusee if {{
	v := _banc_juge({{_ref_fd: [_banc_bookworm], _ref_fs: [_prov_fs]}})
	"porte.fermeture_plateforme" in _codes(v)
}}
'''
open(d, 'w', encoding='utf-8').write(f)
PY
mtest() { # dossier : PASS ou FAIL de chaque test du banc
  cp "$B/banc_test.rego" "$1/"
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego banc_test.rego taches.yml --run 'test_banc') > "$1/banc.out" 2>&1
  for t in m1_bookworm_admise m2_bookworm_refusee; do
    echo "$t $(grep -oE "test_banc_$t: (PASS|FAIL|ERROR)" "$1/banc.out" | sed 's/.*: //' | sort -u | paste -sd, -)"
  done
}
mtest "$B/var" > "$B/m-var"; mtest "$B/head" > "$B/m-head"
sed 's/^/  liste variante : /' "$B/m-var"; sed 's/^/  liste de HEAD  : /' "$B/m-head"
egal "M-1 variante : fermeture bookworm admise" "$(awk '$1 ~ /^m1/ {print $2}' "$B/m-var")" PASS
egal "M-2 témoin, HEAD : fermeture bookworm refusée" "$(awk '$1 ~ /^m2/ {print $2}' "$B/m-head")" PASS
echo "  relevé (non compté) : m1 sous HEAD $(awk '$1 ~ /^m1/ {print $2}' "$B/m-head") ; m2 sous la variante $(awk '$1 ~ /^m2/ {print $2}' "$B/m-var") (FAIL attendus)"

echo "## P  tâches des provenances archivées dans les deux listes"
eval "$(awk '/^listee\(\) \{/,/^}/' "$COMMUN" | sed "s#\"\$here/politique/porte/taches.yml\"#\"\$LISTE\"#")"
declare -F listee > /dev/null || { echo "KO   listee introuvable"; exit 1; }
compte() { # lignes « nom référence-complète » : listées/total
  local t=0 l=0 ref
  while read -r _ ref; do [ -n "$ref" ] || continue; t=$((t + 1)); listee "$ref" && l=$((l + 1)); done
  echo "$l/$t"
}
apres() { sed -n '/^## après/,$p' "$1" | sed -n 's#^     tâche : \([a-z-]*\)|\([^|]*\)|.*#\1 \2#p' | sort -u; }
deux() { # source : listées dans la variante ; listées dans HEAD
  local v h
  LISTE=$L; v=$("$@" | compte); LISTE=$P08/taches.yml; h=$("$@" | compte); echo "$v ; $h"
}
egal "P-1 deb ca044da7 (variante ; HEAD)" "$(deux apres "$D2B")" "3/3 ; 2/3"
egal "P-2 fermeture 2ba7f426 (variante ; HEAD)" "$(deux apres "$PFL")" "2/2 ; 1/2"
egal "P-3 constructeur 5b257f00 (variante ; HEAD)" "$(deux apres "$BBL")" "5/5 ; 3/5"
prov07d() { sed -n "s#^  pipelineTask [^ ]*/tekton/tasks/\([a-z-]*\) \(sha256:[0-9a-f]\{64\}\)\$#\1 $REG/tekton/tasks/\1@\2#p" "$PROV" | sort -u; }
egal "P-4 deb en service 17cc214b (variante ; HEAD)" "$(deux prov07d)" "3/3 ; 3/3"

echo "## R  tables F_* du script frère (tâches) dans les deux listes"
absentes() { # nombre de tâches des tables F_* absentes de $LISTE
  local a=0 depot dig
  while IFS='|' read -r _ depot _ dig _; do
    case $depot in tekton/tasks/*) listee "$REG/$depot@$dig" || a=$((a + 1)) ;; esac
  done < <(sed -n 's/^F_[A-Z_]*="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p; /^[0-9a-z-]*\/[^|]*\.signee\.yaml|/p' "$FRERE" | grep '|tekton/' | sort -u)
  echo "$a"
}
echo "  lignes de tâches lues dans les tables F_* : $(sed -n 's/^F_[A-Z_]*="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p; /^[0-9a-z-]*\/[^|]*\.signee\.yaml|/p' "$FRERE" | grep '|tekton/tasks/' | sort -u | grep -c .)"
LISTE=$L; ra=$(absentes); LISTE=$P08/taches.yml; rh=$(absentes)
egal "R-1 tâches des tables F_* absentes (variante ; HEAD)" "$ra ; $rh" "0 ; 0"

if [ "${GARDER:-0}" = 1 ] && [ "$k" = 0 ]; then
  (umask 077 && mkdir -p "$GV")
  cp "$L" "$GV/taches.yml"
  (cd "$GV" && sha256sum taches.yml) | sed 's/^/  gardé : /'
fi
nettoyer; trap - EXIT
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
