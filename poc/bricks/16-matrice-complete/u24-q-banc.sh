#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, Q : banc à sec de la liste revue (prédictions QA-1 à QR-1 : resultats/u24-q-predictions.md).
# Hôte seul : ni cluster, ni vrai Zot, ni VM, aucune signature, aucun téléchargement. Rien n'est modifié dans le dépôt : la
# variante de taches.yml et le fichier de test du banc sont écrits sous ~/.cache/supply-chain-poc/16/u24-q-banc, effacé à la fin.
# Valeurs lues dans les fichiers et les journaux (T2, R13-T2, D2, P, B, 07d, Debian 12), jamais recopiées.
# Dérivé de d12-q-banc.sh, sans modifier ce fichier : quatre références au lieu de trois, liste de départ de 4d10f2b7.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-q-banc.sh
#   journal : resultats/u24-q-banc.log, jamais réécrit (passage suivant : PASSAGE=N, journal u24-q-banc-passageN.log)
#   GARDER=1 : copie la variante dans ~/.cache/supply-chain-poc/16/u24-q-variante (refusé s'il existe), lue à l'application.
# Les commentaires ajoutés portent la marque @ACCORD_Q@, remplacée à l'application par l'accord du propriétaire.
# shellcheck disable=SC2034  # LISTE est lue par listee, chargée par eval depuis commun.sh
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
b=$RACINE/poc/bricks
here=$b/16-matrice-complete
R=$here/resultats
LOG=$R/u24-q-banc${PASSAGE:+-passage$PASSAGE}.log
B=$HOME/.cache/supply-chain-poc/16/u24-q-banc
GV=$HOME/.cache/supply-chain-poc/16/u24-q-variante
P08=$b/08-trust-plane/politique/porte
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
COMMUN=$b/08-trust-plane/commun.sh
T2L=$R/u24-t2-bundles-taches.log
R2L=$R/u24-r13-t2-bundles-taches.log
D2L=$R/u24-d2-bundle-tache.log
D2B=$R/u24-d2-build.log
PFL=$R/u24-p-fermeture.log
BBL=$R/u24-r13-b-build.log
D12B=$R/d12-d2-build.log
PROV=$b/07d-deb-go126/resultats/construction-go-4-provenance.log
O8=$HOME/.cache/supply-chain-poc/08
# 08/telechargements/conforma-policy manque sur l'hôte (passage 1) : dépôt nu 16/u24-q-cpol/depot, fait hors ligne depuis l'archive
# conforma-policy/c.tgz du cache de la branche argo-l3. Lu par son arbre, exigé égal à CPOL_ARBRE de politique.sh (l'arbre du commit).
CPOL=$HOME/.cache/supply-chain-poc/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
TPUB=$O8/pki/taches.pub
REG=$(sed -n 's/^REG=\([a-z0-9.-]*:[0-9]*\) .*/\1/p' "$COMMUN")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
[ "${GARDER:-0}" != 1 ] || [ ! -e "$GV" ] || { echo "dossier déjà présent : $GV" >&2; exit 2; }
exec > >(sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/16/u24-q-banc" -delete; }
trap nettoyer EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
echo "# u24-q-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "GARDER=${GARDER:-0}"
echo "ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}') ; bibliothèque $CPOL_COMMIT ; tkn $(tkn version --component client)"
[ -n "$REG" ] && [ -n "$CPOL_COMMIT" ] && [ -s "$TPUB" ] || { echo "KO   REG, CPOL_COMMIT ou taches.pub introuvable"; exit 1; }
[ -n "$CPOL_ARBRE" ] && [ "$(git -C "$CPOL" cat-file -t "$CPOL_ARBRE" 2> /dev/null)" = tree ] || { echo "KO   arbre de la bibliothèque introuvable"; exit 1; }
echo "bibliothèque : arbre $CPOL_ARBRE (CPOL_ARBRE de politique.sh), copie hors ligne"
mkdir -p "$B"

echo "## valeurs lues dans les fichiers"
bundle_de() { sed -n "s#^BUNDLE POUSSÉ $1 : $REG/tekton/[a-z]*/$1@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$2"; }
PD=$(bundle_de prefetch-deb "$T2L"); PB=$(bundle_de preparer-builder "$T2L"); CB=$(bundle_de construire-builder "$R2L"); CD=$(bundle_de construire-deb "$D2L")
CBX=$(bundle_de construire-builder "$T2L")   # version à racine noble (dumb-init), abandonnée : jamais listée
for v in PD PB CB CD CBX; do echo "  $v=${!v:-VIDE}"; done
F_PD=$here/ubuntu2404/taches/prefetch-deb.signee.yaml
F_PB=$here/ubuntu2404/taches/preparer-builder.signee.yaml
F_CB=$here/ubuntu2404/racine-debian13/taches/construire-builder.signee.yaml
F_CD=$here/ubuntu2404/racine-debian13/taches/construire-deb.signee.yaml

echo "## A  entrées"
r=0; for f in "$P08/taches.yml" "$P08/porte.rego" "$P08/porte_test.rego" "$FRERE"; do
  [ -z "$(git -C "$RACINE" status --porcelain -- "$f")" ] && r=$((r + 1)); done
egal "QA-1 fichiers égaux à HEAD" "$r" 4
egal "QA-2 une seule valeur pour chaque digest" "$(for v in "$PD" "$PB" "$CB" "$CD" "$CBX"; do grep -c . <<< "$v"; done | paste -sd' ' -)" "1 1 1 1 1"
egal "QA-2 préfixes" "${PD:7:8} ${PB:7:8} ${CB:7:8} ${CD:7:8} ${CBX:7:8}" "18d7f11a a4ec4cde 6802c974 cb712b35 3a3c57c4"
r=0; for f in "$F_PD" "$F_PB" "$F_CB" "$F_CD"; do
  if tkn task verify "$f" -K "$TPUB" > "$B/verif.out" 2>&1; then r=$((r + 1)); else echo "  refus : ${f##*/} : $(head -c 200 "$B/verif.out")"; fi
done
egal "QA-3 tkn task verify des 4 fichiers signés d'Ubuntu 24.04 (taches.pub)" "$r" 4
egal "QA-4 liste de HEAD : références ; empreinte ; présence des quatre et de la version abandonnée" \
  "$(grep -c 'ref: sha256:' "$P08/taches.yml") ; $(sha "$P08/taches.yml" | cut -c1-16) ; $(grep -c -e "${PD#sha256:}" -e "${PB#sha256:}" -e "${CB#sha256:}" -e "${CD#sha256:}" -e "${CBX#sha256:}" "$P08/taches.yml")" \
  "26 ; 1dbe9f5bb4c0e1c6 ; 0"

echo "## V  variante de la liste (ajouts seuls, après les références de chaque clé)"
mkdir -p "$B/v"
python3 -I - "$P08/taches.yml" "$B/v/taches.yml" "$REG" "$PD" "$PB" "$CB" "$CD" <<'PY'
import sys
s, d, reg, pd, pb, cb, cd = sys.argv[1:]
lignes = open(s, encoding='utf-8').read().split('\n')
ajouts = {
    'prefetch-deb': (pd, [
        "    # Brique 16, Ubuntu 24.04, T (signée sous l'accord « Tout lancer » du 25/12/2026, 12:19:15 UTC ; journal",
        "    # 16-matrice-complete/resultats/u24-t2-signer-taches.log) : 16-matrice-complete/ubuntu2404/taches/prefetch-deb.signee.yaml, pour",
        "    # noble et noble-security depuis snapshot.ubuntu.com en https (lot de certificats fixé par sha256, ConfigMap ca-snapshot-ubuntu) ;",
        "    # image amont/library/ubuntu@b7521181. Sortie limitée par prefetch-deb-noble-sortie. A produit la fermeture",
        "    # builds/fermetures/sample-app-ubuntu2404@b150110f (P). Ajoutée par Q",
        "    # (@ACCORD_Q@) ; 0af5fd86 et c97c73d4 restent listées",
    ]),
    'preparer-builder': (pb, [
        "    # Brique 16, Ubuntu 24.04, T (signée sous l'accord « Tout lancer » du 25/12/2026, 12:19:15 UTC ; journal",
        "    # 16-matrice-complete/resultats/u24-t2-signer-taches.log) : 16-matrice-complete/ubuntu2404/taches/preparer-builder.signee.yaml,",
        "    # version de la 07d qui tire aussi l'archive Node amont (deuxième entrée). A servi au constructeur",
        "    # builds/builders/sbuild-ubuntu2404@c04cb4ae (B). La provenance du constructeur est hors du jugement de la porte (porte.rego,",
        "    # lignes 87 et 88) : listée sans effet mesuré. Ajoutée par Q (@ACCORD_Q@)",
    ]),
    'construire-builder': (cb, [
        "    # Brique 16, Ubuntu 24.04, T (signée sous l'accord « Signer et publier » du 25/12/2026, 21:40:51 UTC ; journal",
        "    # 16-matrice-complete/resultats/u24-r13-t2-signer-taches.log) : 16-matrice-complete/ubuntu2404/racine-debian13/taches/",
        "    # construire-builder.signee.yaml : racine trixie, chroot de sbuild noble, Go et Node amont ; même nom, donc même NetworkPolicy",
        "    # builder-sans-sortie. A construit builds/builders/sbuild-ubuntu2404@c04cb4ae (B). La provenance du",
        "    # constructeur est hors du jugement de la porte (porte.rego, lignes 87 et 88) : listée sans effet mesuré. La version à racine",
        "    # noble (3a3c57c4), abandonnée, n'est pas listée. Ajoutée par Q (@ACCORD_Q@)",
    ]),
    'construire-deb': (cd, [
        "    # Brique 16, Ubuntu 24.04, D (signée sous l'accord « Tout lancer » du 28/12/2026, 20:03:58 UTC ; journal",
        "    # 16-matrice-complete/resultats/u24-d2-signer-tache.log) : 16-matrice-complete/ubuntu2404/racine-debian13/taches/",
        "    # construire-deb.signee.yaml, version de la 07d dont seuls l'image (builds/builders/sbuild-ubuntu2404@c04cb4ae) et le script",
        "    # changent ; même nom, donc même NetworkPolicy construction-deb-sans-sortie et même règle construction_kata. A construit",
        "    # builds/sample-app-ubuntu2404@9a39e898 (D, deux builds identiques). Ajoutée par Q",
        "    # (@ACCORD_Q@) ; fc29f221 et bde403c3 restent listées",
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
egal "QV-1 lignes ref ajoutées, lignes retirées ; références" \
  "$(diff "$P08/taches.yml" "$L" | grep -c '^> *- ref: ') $(diff "$P08/taches.yml" "$L" | grep -c '^<') ; $(grep -c 'ref: sha256:' "$L")" "4 0 ; 30"
derniere() { # clé : dernière référence sous la clé
  awk -v d="  oci://$REG/tekton/tasks/$1:" '$0 == d {b = 1; next} b && /^  [^ ]/ {b = 0} b && $1 == "-" && $2 == "ref:" {r = $3} END {print r}' "$L"
}
r=0; [ "$(derniere prefetch-deb)" = "$PD" ] && r=$((r + 1)); [ "$(derniere preparer-builder)" = "$PB" ] && r=$((r + 1)); [ "$(derniere construire-builder)" = "$CB" ] && r=$((r + 1))
[ "$(derniere construire-deb)" = "$CD" ] && r=$((r + 1))
egal "QV-2 nouvelle référence en dernier sous sa clé" "$r" 4
egal "QV-3 version abandonnée ${CBX:7:8} dans la variante" "$(grep -c "${CBX#sha256:}" "$L")" 0
echo "  marques @ACCORD_Q@ dans la variante : $(grep -c '@ACCORD_Q@' "$L")"
echo "  sha256 de la variante (avant remplacement de la marque) : $(sha "$L")"

echo "## T  ec opa test (bibliothèque du commit de la porte, sans ses tests)"
bib() { # dossier liste tests
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  cp "$P08/porte.rego" "$1/"; cp "$3" "$1/porte_test.rego"; cp "$2" "$1/taches.yml"
}
bib "$B/head" "$P08/taches.yml" "$P08/porte_test.rego"
bib "$B/var" "$L" "$P08/porte_test.rego"
egal "QT-1 ec opa check (règles et tests ; la variante est jugée par QT-3)" "$( (cd "$B/var" && ec opa check policy porte.rego porte_test.rego) > /dev/null 2>&1 && echo OK || echo KO)" OK
nt=$(grep -c '^test_' "$P08/porte_test.rego")
essai() { # dossier : PASS/total et tests en échec
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$1/test.out" 2>&1
  echo "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$1/test.out")/$nt $(grep -oE '^data\.porte_test\.test_[a-z0-9_]*: (FAIL|ERROR)' "$1/test.out" | sed 's/^data\.porte_test\.//; s/: .*//' | sort -u | paste -sd' ' -)"
}
egal "QT-2 liste et tests de HEAD" "$(essai "$B/head")" "39/39 "
egal "QT-3 liste variante, tests de HEAD" "$(essai "$B/var")" "39/39 "

echo "## M  fermeture deb faite par prefetch-deb noble (fichier du banc, paquet porte_test, hors du dépôt)"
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

_banc_noble := _banc_prov("{n}")

test_banc_m1_noble_admise if {{
	v := _banc_juge({{_ref_fd: [_banc_noble], _ref_fs: [_prov_fs]}})
	not "porte.fermeture_plateforme" in _codes(v)
	not "porte.construction_kata" in _codes(v)
}}

test_banc_m2_noble_refusee if {{
	v := _banc_juge({{_ref_fd: [_banc_noble], _ref_fs: [_prov_fs]}})
	"porte.fermeture_plateforme" in _codes(v)
}}
'''
open(d, 'w', encoding='utf-8').write(f)
PY
mtest() { # dossier : PASS ou FAIL de chaque test du banc
  cp "$B/banc_test.rego" "$1/"
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego banc_test.rego taches.yml --run 'test_banc') > "$1/banc.out" 2>&1
  for t in m1_noble_admise m2_noble_refusee; do
    echo "$t $(grep -oE "test_banc_$t: (PASS|FAIL|ERROR)" "$1/banc.out" | sed 's/.*: //' | sort -u | paste -sd, -)"
  done
}
mtest "$B/var" > "$B/m-var"; mtest "$B/head" > "$B/m-head"
sed 's/^/  liste variante : /' "$B/m-var"; sed 's/^/  liste de HEAD  : /' "$B/m-head"
egal "QM-1 variante : fermeture noble admise" "$(awk '$1 ~ /^m1/ {print $2}' "$B/m-var")" PASS
egal "QM-2 témoin, HEAD : fermeture noble refusée" "$(awk '$1 ~ /^m2/ {print $2}' "$B/m-head")" PASS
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
egal "QP-1 deb 9a39e898 (variante ; HEAD)" "$(deux apres "$D2B")" "3/3 ; 2/3"
egal "QP-2 fermeture b150110f (variante ; HEAD)" "$(deux apres "$PFL")" "2/2 ; 1/2"
egal "QP-3 constructeur c04cb4ae (variante ; HEAD)" "$(deux apres "$BBL")" "5/5 ; 2/5"
prov07d() { sed -n "s#^  pipelineTask [^ ]*/tekton/tasks/\([a-z-]*\) \(sha256:[0-9a-f]\{64\}\)\$#\1 $REG/tekton/tasks/\1@\2#p" "$PROV" | sort -u; }
egal "QP-4 deb en service 17cc214b (variante ; HEAD)" "$(deux prov07d)" "3/3 ; 3/3"
egal "QP-5 deb de Debian 12 ca044da7 (variante ; HEAD)" "$(deux apres "$D12B")" "3/3 ; 3/3"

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
egal "QR-1 tâches des tables F_* absentes (variante ; HEAD)" "$ra ; $rh" "0 ; 0"

if [ "${GARDER:-0}" = 1 ] && [ "$k" = 0 ]; then
  (umask 077 && mkdir -p "$GV")
  cp "$L" "$GV/taches.yml"
  (cd "$GV" && sha256sum taches.yml) | sed 's/^/  gardé : /'
fi
nettoyer; trap - EXIT
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
