#!/usr/bin/env bash
# Auto-amorçage, C4 + C5 : banc à sec (prédictions A-1 à O-5 : c45-predictions.md, ada04576). Hôte seul : ni cluster, ni vrai Zot,
# ni VM, aucune signature, aucun téléchargement. Rien n'est modifié dans le dépôt : les variantes (liste de la porte, tests,
# script frère du rejeu, rejeu.sh, variante d'OpenPGP) sont écrites sous ~/.cache/supply-chain-poc/16/c45-banc, effacé à la fin.
# Un Zot jetable local (127.0.0.1:5079, sans authentification) reçoit la graine pour essayer l'étape graine, puis est effacé.
# Valeurs lues dans les fichiers et les journaux (C2, C3, rejeu du 01/12, G1), jamais recopiées.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c45-banc.sh
#   journal : c45-banc.log, jamais réécrit (un passage suivant : PASSAGE=N, journal c45-banc-passageN.log)
# Passage 3 (après l'accord « Appliquer (Reco.) », 2026-12-06T21:25:45Z) : OPENPGP=0 retire de la variante du script frère les
# remplacements de variante_openpgp (découplés, après repetition) : O-3 et O-4 sans objet, O-5 « 4 4 ». GARDER=1 copie les quatre
# variantes (liste, tests, rejeu-bloc.sh, rejeu.sh) dans ~/.cache/supply-chain-poc/16/c45-variantes (refusé s'il existe), lues
# par c45-appliquer.sh ; ce dossier est effacé par c45-appliquer.sh après l'écriture.
# shellcheck disable=SC2034,SC2329  # variables et fonctions lues par les fonctions chargées de la variante (eval, source)
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
b=$RACINE/poc/bricks
here=$b/16-matrice-complete/auto-amorcage
LOG=$here/c45-banc${PASSAGE:+-passage$PASSAGE}.log
B=$HOME/.cache/supply-chain-poc/16/c45-banc
P08=$b/08-trust-plane/politique/porte
FRERE=$b/07d-deb-go126/rejeu-bloc.sh
REJEU=$b/08-trust-plane/rejeu.sh
OPGP=$b/07d-deb-go126/openpgp-go-4.sh
C1S=$here/c1-graine.sh
C2L=$here/c2-taches-bundles.log
C3L=$here/c3-pipelines-bundles.log
C6L=$here/c6-fermeture-fermeture.log
RL=$here/r-reconstruction-reconstruction.log
JREJEU=$b/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log
PROV=$b/07d-deb-go126/resultats/construction-go-4-provenance.log
COMMUN=$b/08-trust-plane/commun.sh
O8=$HOME/.cache/supply-chain-poc/08
CPOL=$O8/telechargements/conforma-policy
CPOL_COMMIT=$(sed -n 's/^CPOL_COMMIT=\([0-9a-f]\{40\}\).*/\1/p' "$b/08-trust-plane/politique.sh")
G=$O8/telechargements/oci/graines/builds/builders/sbuild-debian13
AMORCE_OCI=$O8/telechargements/oci/amont/library/debian
TPUB=$O8/pki/taches.pub
ZJ=127.0.0.1:5079
OPENPGP=${OPENPGP:-1}
GV=$HOME/.cache/supply-chain-poc/16/c45-variantes
ZJPID=""
REG=$(sed -n 's/^REG=\([a-z0-9.-]*:[0-9]*\) .*/\1/p' "$COMMUN")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
[ "${GARDER:-0}" != 1 ] || [ ! -e "$GV" ] || { echo "dossier déjà présent : $GV" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
zj_fermer() { [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null; wait "$ZJPID" 2> /dev/null; ZJPID=""; }; }
nettoyer() { zj_fermer; [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/16/c45-banc" -delete; }
trap nettoyer EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
echo "# c45-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git -C "$RACINE" rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16)"
echo "OPENPGP=$OPENPGP GARDER=${GARDER:-0}"
echo "ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}') ; bibliothèque $CPOL_COMMIT ; tkn $(tkn version --component client) ; oras $(oras version | awk '$1 == "Version:" {print $2}')"
mkdir -p "$B"

echo "## valeurs lues dans les fichiers"
bundle_de() { sed -n "s#^BUNDLE POUSSÉ $1 : $REG/tekton/[a-z]*/$1@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$2"; }
ancien() { # nom-du-fichier-signé : champs dépôt|sha|digest|étiquette de sa ligne dans les tables F_* de HEAD
  python3 -I - "$FRERE" "$1" <<'PY'
import re, sys
t = open(sys.argv[1], encoding='utf-8').read()
l = [x for x in re.findall(r'^(?:F_[A-Z_]+=")?([^"\n|]+\|[^"\n]+)"?$', t, re.M) if x.split('|')[0].endswith('/' + sys.argv[2])]
print(l[0] if len(l) == 1 else 'INTROUVABLE')
PY
}
PD=$(bundle_de prefetch-deb "$C2L"); CB=$(bundle_de construire-builder "$C2L")
PIB=$(bundle_de builder-sbuild "$C3L"); PIF=$(bundle_de prefetch-deb-sample-app "$C3L")
GRAINE=$(sed -n 's/^OK   E6 digest publié : \(sha256:[0-9a-f]\{64\}\)$/\1/p' "$JREJEU")
RACINE_G=$(sed -n 's/^OK   E3 mmdebstrap racine : [0-9]* \([0-9a-f]\{64\}\)$/\1/p' "$JREJEU")
A_PD=$(ancien prefetch-deb.signee.yaml); A_CB=$(ancien construire-builder.signee.yaml)
A_PIB=$(ancien builder-sbuild.signee.yaml); A_PIF=$(ancien prefetch-deb-sample-app.signee.yaml)
O_PD=$(cut -d'|' -f4 <<< "$A_PD"); O_CB=$(cut -d'|' -f4 <<< "$A_CB"); O_PIB=$(cut -d'|' -f4 <<< "$A_PIB"); O_PIF=$(cut -d'|' -f4 <<< "$A_PIF")
DEB_M=$(sed -n 's/^DEB_M=\([0-9a-f]\{64\}\)$/\1/p' "$OPGP")
for v in PD CB PIB PIF GRAINE RACINE_G O_PD O_CB O_PIB O_PIF DEB_M; do echo "  $v=${!v:-VIDE}"; done
for v in A_PD A_CB A_PIB A_PIF; do echo "  $v=${!v}"; done
F16_PD=16-matrice-complete/auto-amorcage/taches/prefetch-deb.signee.yaml
F16_CB=16-matrice-complete/auto-amorcage/taches/construire-builder.signee.yaml
F16_PIB=16-matrice-complete/auto-amorcage/pipelines/builder-sbuild.signee.yaml
F16_PIF=16-matrice-complete/auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml

echo "## A  entrées"
r=0; for f in "$P08/taches.yml" "$P08/porte.rego" "$P08/porte_test.rego" "$FRERE" "$REJEU" "$OPGP"; do
  [ -z "$(git -C "$RACINE" status --porcelain -- "$f")" ] && r=$((r + 1)); done
egal "A-1 fichiers égaux à HEAD" "$r" 6
egal "A-2 une seule valeur pour chaque digest de C2 et C3" "$(for v in "$PD" "$CB" "$PIB" "$PIF"; do grep -c . <<< "$v"; done | paste -sd' ' -)" "1 1 1 1"
egal "A-2 préfixes" "${PD:7:8} ${CB:7:8} ${PIB:7:8} ${PIF:7:8}" "0af5fd86 4a50d537 4e91e6d9 5cdee245"
r=0; for f in "$F16_PD" "$F16_CB" "$F16_PIB" "$F16_PIF"; do
  case $f in */taches/*) c=task ;; *) c=pipeline ;; esac
  if tkn "$c" verify "$b/$f" -K "$TPUB" > "$B/verif.out" 2>&1; then r=$((r + 1)); else echo "  refus : ${f##*/} : $(head -c 200 "$B/verif.out")"; fi
done
egal "A-3 tkn verify des 4 fichiers de C2 et C3 (taches.pub)" "$r" 4

echo "## V  variante de la liste"
mkdir -p "$B/v"
python3 -I - "$P08/taches.yml" "$B/v/taches.yml" "$O_PD" "$PD" "$O_CB" "$CB" <<'PY'
import sys
s, d, a1, n1, a2, n2 = sys.argv[1:]
t = open(s, encoding='utf-8').read()
for a, n in ((a1, n1), (a2, n2)):
    assert t.count('    - ref: ' + a + '\n') == 1, a
    t = t.replace('    - ref: ' + a + '\n', '    - ref: ' + n + '\n')
open(d, 'w', encoding='utf-8').write(t)
PY
L=$B/v/taches.yml
egal "V-1 lignes retirées, ajoutées ; références ; anciens digests" \
  "$(diff "$P08/taches.yml" "$L" | grep -c '^<') $(diff "$P08/taches.yml" "$L" | grep -c '^>') ; $(grep -c 'ref: sha256:' "$L") ; $(grep -c -e "${O_PD#sha256:}" -e "${O_CB#sha256:}" "$L")" "2 2 ; 21 ; 0"
echo "  sha256 de la variante de la liste : $(sha "$L")"

echo "## T  ec opa test (bibliothèque du commit de la porte, sans ses tests)"
python3 -I - "$P08/porte_test.rego" "$B/v/porte_test.rego" "$O_PD" "$PD" <<'PY'
import sys
s, d, a, n = sys.argv[1:]
t = open(s, encoding='utf-8').read()
x = '_prefetch_deb := "' + a + '"'
assert t.count(x) == 1, x
open(d, 'w', encoding='utf-8').write(t.replace(x, '_prefetch_deb := "' + n + '"'))
PY
echo "  porte_test.rego : lignes changées $(diff "$P08/porte_test.rego" "$B/v/porte_test.rego" | grep -c '^<') ; sha256 de la variante $(sha "$B/v/porte_test.rego")"
bib() { # dossier liste tests
  mkdir -p "$1"
  git -C "$CPOL" archive "$CPOL_COMMIT" policy/lib policy/release/lib < /dev/null | tar -xf - -C "$1"
  find "$1/policy" -name '*_test.rego' -delete
  cp "$P08/porte.rego" "$1/"; cp "$3" "$1/porte_test.rego"; cp "$2" "$1/taches.yml"
}
bib "$B/head" "$P08/taches.yml" "$P08/porte_test.rego"
bib "$B/var" "$L" "$P08/porte_test.rego"
bib "$B/var2" "$L" "$B/v/porte_test.rego"
egal "T-1 ec opa check (variante, tests retouchés)" "$( (cd "$B/var2" && ec opa check policy porte.rego porte_test.rego) > /dev/null 2>&1 && echo OK || echo KO)" OK
nt=$(grep -c '^test_' "$P08/porte_test.rego")
essai() { # dossier : PASS/total et tests en échec
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$1/test.out" 2>&1
  echo "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$1/test.out")/$nt $(grep -oE '^data\.porte_test\.test_[a-z0-9_]*: (FAIL|ERROR)' "$1/test.out" | sed 's/^data\.porte_test\.//; s/: .*//' | sort -u | paste -sd' ' -)"   # sort -u : ec écrit deux fois un test en échec (passage 1)
}
egal "T-2 liste et tests de HEAD" "$(essai "$B/head")" "39/39 "
egal "T-3 liste variante, tests de HEAD" "$(essai "$B/var")" "38/39 test_deb_accepte"
egal "T-4 liste variante, tests retouchés" "$(essai "$B/var2")" "39/39 "

echo "## M  cas mixte (fichier du banc, paquet porte_test, hors du dépôt)"
python3 -I - "$P08/porte_test.rego" "$B/banc_test.rego" "$O_PD" "$PD" <<'PY'
import sys
s, d, a, n = sys.argv[1:]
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

_banc_ancienne := _banc_prov("{a}")

_banc_nouvelle := _banc_prov("{n}")

test_banc_m1_deux_anciennes_et_la_nouvelle if {{
	v := _banc_juge({{_ref_fd: [_banc_ancienne, _banc_ancienne, _banc_nouvelle], _ref_fs: [_prov_fs]}})
	not "porte.fermeture_plateforme" in _codes(v)
	not "porte.construction_kata" in _codes(v)
}}

test_banc_m2_nouvelle_en_premier if {{
	v := _banc_juge({{_ref_fd: [_banc_nouvelle, _banc_ancienne, _banc_ancienne], _ref_fs: [_prov_fs]}})
	not "porte.fermeture_plateforme" in _codes(v)
	not "porte.construction_kata" in _codes(v)
}}

test_banc_m3_anciennes_seules_refusees if {{
	v := _banc_juge({{_ref_fd: [_banc_ancienne, _banc_ancienne], _ref_fs: [_prov_fs]}})
	"porte.fermeture_plateforme" in _codes(v)
}}

test_banc_m4_anciennes_seules_admises if {{
	v := _banc_juge({{_ref_fd: [_banc_ancienne, _banc_ancienne], _ref_fs: [_prov_fs]}})
	not "porte.fermeture_plateforme" in _codes(v)
	not "porte.construction_kata" in _codes(v)
}}
'''
open(d, 'w', encoding='utf-8').write(f)
PY
mtest() { # dossier : PASS ou FAIL de chaque test du banc
  cp "$B/banc_test.rego" "$1/"
  (cd "$1" && ec opa test -v policy porte.rego porte_test.rego banc_test.rego taches.yml --run 'test_banc') > "$1/banc.out" 2>&1
  for t in m1_deux_anciennes_et_la_nouvelle m2_nouvelle_en_premier m3_anciennes_seules_refusees m4_anciennes_seules_admises; do
    echo "$t $(grep -oE "test_banc_$t: (PASS|FAIL|ERROR)" "$1/banc.out" | sed 's/.*: //')"
  done
}
mtest "$B/var2" > "$B/m-var"; mtest "$B/head" > "$B/m-head"
sed 's/^/  liste variante : /' "$B/m-var"; sed 's/^/  liste de HEAD  : /' "$B/m-head"
egal "M-1 variante : deux anciennes et la nouvelle" "$(awk '$1 ~ /^m1/ {print $2}' "$B/m-var")" PASS
egal "M-2 variante : nouvelle en premier" "$(awk '$1 ~ /^m2/ {print $2}' "$B/m-var")" PASS
egal "M-3 témoin, variante : anciennes seules refusées" "$(awk '$1 ~ /^m3/ {print $2}' "$B/m-var")" PASS
egal "M-4 témoin, HEAD : anciennes seules admises" "$(awk '$1 ~ /^m4/ {print $2}' "$B/m-head")" PASS

echo "## P  tâches des provenances archivées dans la variante de la liste"
eval "$(awk '/^listee\(\) \{/,/^}/' "$COMMUN" | sed "s#\"\$here/politique/porte/taches.yml\"#\"\$LISTE\"#")"
declare -F listee > /dev/null || { echo "KO   listee introuvable"; exit 1; }
LISTE=$L
compte() { # lignes « nom référence-complète » : listées/total
  local t=0 l=0 nom ref
  while read -r nom ref; do [ -n "$ref" ] || continue; t=$((t + 1)); listee "$ref" && l=$((l + 1)); echo "  $nom ${ref##*@}" | cut -c1-40 >&2; done
  echo "$l/$t"
}
egal "P-1 deb 17cc214b" "$(sed -n "s#^  pipelineTask [^ ]*/tekton/tasks/\([a-z-]*\) \(sha256:[0-9a-f]\{64\}\)\$#\1 $REG/tekton/tasks/\1@\2#p" "$PROV" | sort -u | compte)" 3/3
egal "P-2 provenance de C6 (après)" "$(sed -n '/^## après/,$p' "$C6L" | sed -n 's#^     tâche : \([a-z-]*\)|\([^|]*\)|.*#\1 \2#p' | sort -u | compte)" 2/2
egal "P-3 provenance de R (après)" "$(sed -n '/^## après/,$p' "$RL" | sed -n 's#^     tâche : \([a-z-]*\)|\([^|]*\)|.*#\1 \2#p' | sort -u | compte)" 4/4

echo "## R  variante du script frère et de rejeu.sh"
mkdir -p "$B/rb" "$B/rb-head" "$B/r"
git -C "$RACINE" show HEAD:poc/bricks/07d-deb-go126/rejeu-bloc.sh > "$B/rb-head/rejeu-bloc.sh"
python3 -I - "$FRERE" "$B/rb/rejeu-bloc.sh" "$REJEU" "$B/r/rejeu.sh" "$OPENPGP" <<PY
import sys
s, d, rs, rd, og = sys.argv[1:]
t = open(s, encoding='utf-8').read()
ops = 0
def rep(a, n, k=1):
    global t, ops
    assert t.count(a) == k, (t.count(a), a[:80])
    t = t.replace(a, n); ops += 1
REG = "$REG"
rep("$A_PD", "$F16_PD|tekton/tasks/prefetch-deb|$(sha "$b/$F16_PD")|$PD|16")
rep("$A_CB", "$F16_CB|tekton/tasks/construire-builder|$(sha "$b/$F16_CB")|$CB|16")
rep('F_PIPE_FERMETURE="$A_PIF"', 'F_PIPE_FERMETURE="$F16_PIF|tekton/pipelines/prefetch-deb-sample-app|$(sha "$b/$F16_PIF")|$PIF|16"')
rep('F_PIPE_BUILDER="$A_PIB"', 'F_PIPE_BUILDER="$F16_PIB|tekton/pipelines/builder-sbuild|$(sha "$b/$F16_PIB")|$PIB|16"')
rep('PIPE_BUILDER=\$REG/tekton/pipelines/builder-sbuild@$O_PIB\n', 'PIPE_BUILDER=\$REG/tekton/pipelines/builder-sbuild@$PIB   # C5 de la 16 (C3)\n')
rep('PIPE_FERMETURE=\$REG/tekton/pipelines/prefetch-deb-sample-app@$O_PIF\n', 'PIPE_FERMETURE=\$REG/tekton/pipelines/prefetch-deb-sample-app@$PIF   # C5 de la 16 (C3)\n')
rep('PLATEFORME_AVANT="amont/library/debian@sha256:${DEB_M:0:8}   06 (S1, amorce), B1\n',
    'PLATEFORME_AVANT="plateforme/graines/sbuild-debian13@${GRAINE:0:15}   B1 (graine, C5 de la 16)\n')
i = t.index('\nFERMETURE_ATTENDUE=') + 1
j = t.index('\n', i) + 1
t = t[:j] + '''# Auto-amorçage de la 16, C5 : graine sbuild-debian13 (disposition gardée par G1, hors de \$W que le démontage efface), copiée par
# l'étape graine (B1) sous plateforme/graines à la place de l'amorce ; RACINE_GRAINE : première couche, contrôlée par entree et graine
GRAINE_OCI=\$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
GRAINE=$GRAINE   # E6 du rejeu du 01/12 (rejeu-go-amont-1-reprise-2.log), G1, C1
DEPOT_GRAINE=plateforme/graines/sbuild-debian13   # C1 (question 3 du cadrage de C, « Dépôt à part »)
RACINE_GRAINE=sha256:$RACINE_G   # E3 du rejeu du 01/12 : couche racine, première couche de la graine
''' + t[j:]; ops += 1
rep('\netape_sources() {', r'''
graine_disposition() { # hôte seul : manifeste, configuration et couches de la graine, puis .sig et .att, contrôlés par sha256
  python3 -I - "\$GRAINE_OCI" "\${GRAINE#sha256:}" <<'PYG'
import hashlib, json, sys
o, d = sys.argv[1], sys.argv[2]
b = lambda x: f"{o}/blobs/sha256/{x}"
h = lambda x: hashlib.sha256(open(b(x), "rb").read()).hexdigest()
def manifeste(x):
    assert h(x) == x, x
    m = json.load(open(b(x)))
    for y in [m["config"]] + m["layers"]:
        assert h(y["digest"][7:]) == y["digest"][7:], y["digest"]
    return m
m = manifeste(d)
idx = {(e.get("annotations") or {}).get("org.opencontainers.image.ref.name"): e["digest"][7:] for e in json.load(open(f"{o}/index.json"))["manifests"]}
s, a = idx[f"sha256-{d}.sig"], idx[f"sha256-{d}.att"]
manifeste(s); manifeste(a)
print(len(m["layers"]), m["layers"][0]["digest"], s, a)
PYG
}
etape_graine() { # B1 (C5 de la 16, à la place de « 06 (S1, amorce) ») : commandes d'oras de C1 (c1-graine.sh, copie), compte poc-ecriture
  local c r s a e
  read -r c r s a < <(graine_disposition) || echec "disposition de la graine (\${GRAINE_OCI/#\$HOME/\\~})"
  attendu "graine : couches ; couche racine (disposition de G1)" "\$c \$r" "2 \$RACINE_GRAINE"
  auth_ouvrir
  oras cp --from-oci-layout "\$GRAINE_OCI@\$GRAINE" "\$REG_HOTE/\$DEPOT_GRAINE@\$GRAINE" --to-ca-file "\$P/ca-poc.crt" --to-registry-config "\$TD/auth/docker/config.json" \\
    > "\$TD/oras-graine.out" 2>&1 < /dev/null || echec "oras cp de la graine : \$(tail -n 2 "\$TD/oras-graine.out" | tr '\\n' ' ')"
  for e in sig att; do
    oras cp --from-oci-layout "\$GRAINE_OCI:sha256-\${GRAINE#sha256:}.\$e" "\$REG_HOTE/\$DEPOT_GRAINE:sha256-\${GRAINE#sha256:}.\$e" --to-ca-file "\$P/ca-poc.crt" --to-registry-config "\$TD/auth/docker/config.json" \\
      > "\$TD/oras-graine-\$e.out" 2>&1 < /dev/null || echec "oras cp de .\$e : \$(tail -n 2 "\$TD/oras-graine-\$e.out" | tr '\\n' ' ')"
  done
  attendu "graine relue (anonyme)" "\$(present "\$DEPOT_GRAINE@\$GRAINE")" "\$GRAINE"
  attendu ".sig relue (anonyme)" "\$(present "\$DEPOT_GRAINE:sha256-\${GRAINE#sha256:}.sig")" "sha256:\$s"
  attendu ".att relue (anonyme)" "\$(present "\$DEPOT_GRAINE:sha256-\${GRAINE#sha256:}.att")" "sha256:\$a"
}

etape_sources() {''')
rep('  attendu "archive Go amont (sha256)" "\$(sha256sum < "\$GO_ARCHIVE_FICHIER" | cut -c1-64)" "\$GO_SHA"\n',
    r'''  attendu "archive Go amont (sha256)" "\$(sha256sum < "\$GO_ARCHIVE_FICHIER" | cut -c1-64)" "\$GO_SHA"
  read -r s c f depot < <(graine_disposition) || echec "disposition de la graine (\${GRAINE_OCI/#\$HOME/\\~})"
  attendu "graine \${GRAINE:0:15} (disposition de G1, sha256 contrôlés) : couches ; couche racine" "\$s \$c" "2 \$RACINE_GRAINE"
''')
rep('E="entree sources reseau', 'E="entree graine sources reseau')
if og == '1': rep('''  if bash -n "\$v"; then echo "OK   variante d'openpgp-go-4.sh : syntaxe"''',
    r'''  # C5 de la 16 (décision O, « Graine (Reco.) ») : second passage dans la couche racine de la graine, à la place de l'amorce
  remplacer_texte "\$v" 'OCI=\$HOME/.cache/supply-chain-poc/08/telechargements/oci/amont' "OCI=\${GRAINE_OCI%/*}" 1
  remplacer_texte "\$v" 'DEB_M=$DEB_M' "DEB_M=\${GRAINE#sha256:}" 1
  remplacer_texte "\$v" '\$OCI/library/debian' '\$OCI/sbuild-debian13' 3
  remplacer_texte "\$v" 'assert len(j["layers"]) == 1, "une seule couche attendue"' "assert len(j[\\"layers\\"]) == 2 and j[\\"layers\\"][0][\\"digest\\"] == \\"\$RACINE_GRAINE\\", \\"couche racine de la graine attendue\\"" 1
  if bash -n "\$v"; then echo "OK   variante d'openpgp-go-4.sh : syntaxe"''')
rep('#   sources          B3 :', '''#   graine           B1 (C5 de la 16, à la place de « 06 (S1, amorce) ») : graine ${GRAINE:7:8} copiée sous plateforme/graines depuis
#                    la disposition de G1 (commandes d'oras de C1), relue anonymement avec .sig et .att.
#   sources          B3 :''')
rep('(${O_PIF:7:8}), qui cite prefetch-deb@${O_PD:7:8}', '(${PIF:7:8} depuis C5 de la 16), qui cite prefetch-deb@${PD:7:8}')
rep('builder-sbuild (${O_PIB:7:8})', 'builder-sbuild (${PIB:7:8} depuis C5 de la 16)')
rep('# La pipeline de fermeture cite prefetch-deb@${O_PD:7:8}', '# La pipeline de fermeture cite prefetch-deb@${PD:7:8}')
open(d, 'w', encoding='utf-8').write(t)
r = open(rs, encoding='utf-8').read()
a = '  etape "06 (S1, amorce)" mise exec -- "\$b06/s1.sh" amorce\n'
assert r.count(a) == 1
r = r.replace(a, ''); ops += 1
a = '  # Exclues : S1 sauf amorce, S2, S3 ('
assert r.count(a) == 1
r = r.replace(a, "  # Exclues : S1 (son étape amorce est remplacée depuis le 06/12/2026 par l'étape graine du script frère, C5 de la 16), S2, S3 ("); ops += 1
i = r.index('\n  bloc07d() {') + 1
j = r.index('\n', i) + 1
assert r[j:].startswith('  etape "06 (S4b, sources)"')
r = r[:j] + '  # Additif du 2026-12-06 (auto-amorçage de la 16, C5 ; accord du propriétaire « Appliquer (Reco.) », 21:25:45Z) : la graine remplace l\'amorce\n' + '  etape "07d (graine)" bloc07d graine   # B1 : graine sous plateforme/graines (C5 de la 16), à la place de « 06 (S1, amorce) »\n' + r[j:]; ops += 1
open(rd, 'w', encoding='utf-8').write(r)
print(f"opérations au compte : {ops}")
PY
rc=$?
egal "R-1 variantes de rejeu-bloc.sh et rejeu.sh : remplacements comptés (code)" "$rc" 0
echo "  sha256 : rejeu-bloc.sh $(sha "$B/rb/rejeu-bloc.sh" | cut -c1-16) ; rejeu.sh $(sha "$B/r/rejeu.sh" | cut -c1-16) ; diff rejeu-bloc.sh $(diff "$FRERE" "$B/rb/rejeu-bloc.sh" | grep -c '^<') $(diff "$FRERE" "$B/rb/rejeu-bloc.sh" | grep -c '^>') ; rejeu.sh $(diff "$REJEU" "$B/r/rejeu.sh" | grep -c '^<') $(diff "$REJEU" "$B/r/rejeu.sh" | grep -c '^>')"
sc() { (cd "$(dirname "$1")" && shellcheck -x -f gcc "$1" 2> /dev/null | grep -c ': \(warning\|error\|note\|info\|style\)'); }
egal "R-2 bash -n (rejeu-bloc.sh, rejeu.sh) ; avis de shellcheck HEAD, variante" \
  "$(bash -n "$B/rb/rejeu-bloc.sh" && echo 0 || echo 1) $(bash -n "$B/r/rejeu.sh" && echo 0 || echo 1) ; $(sc "$B/rb-head/rejeu-bloc.sh") $(sc "$B/rb/rejeu-bloc.sh")" \
  "0 0 ; $(sc "$B/rb-head/rejeu-bloc.sh") $(sc "$B/rb-head/rejeu-bloc.sh")"
python3 -I - "$B/rb/rejeu-bloc.sh" "$B/frere.sh" <<'PY'
import re, sys
n = open(sys.argv[1], encoding='utf-8').read()
out = ''
for f in ('echec', 'attendu', 'remplacer_texte', 'refs_signees', 'ordre_references', 'graine_disposition', 'etape_graine', 'variante_openpgp'):
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3
    out += n[i:j]
for c in ('F_TACHES', 'F_PIPE_FERMETURE', 'F_PIPE_BUILDER', 'F_TACHE_DEB', 'F_PIPE_DEB', 'PLATEFORME_AVANT', 'GO_ARCHIVE', 'FERMETURE_ATTENDUE',
          'PACKAGING_ATTENDU', 'GRAINE_OCI', 'GRAINE', 'DEPOT_GRAINE', 'RACINE_GRAINE'):
    m = re.search(r'^' + c + r'=("[^"]*"|[^\n]*)', n, re.M)
    out += m.group(0) + '\n'
open(sys.argv[2], 'w', encoding='utf-8').write(out)
PY
echo "fonctions et constantes de la variante chargées : $(grep -c '^[a-z_]*() ' "$B/frere.sh") fonctions"
export REG b
# shellcheck disable=SC1091
. "$B/frere.sh"
anciens=$(for x in "$DEB_M" "$O_PD" "$O_CB" "$O_PIB" "$O_PIF"; do echo "${x#sha256:}"; done)
egal "R-3 références des 8 fichiers des tables F_* : anciens digests cités" \
  "$(printf '%s\n%s\n%s\n%s\n%s\n' "$F_TACHES" "$F_PIPE_FERMETURE" "$F_PIPE_BUILDER" "$F_TACHE_DEB" "$F_PIPE_DEB" | cut -d'|' -f1 | while read -r f; do refs_signees "$b/$f"; done | grep -c -F "$anciens")" 0
egal "R-4 tâches de F_TACHES dans la variante de la liste" "$(cut -d'|' -f2,4 <<< "$F_TACHES" | while IFS='|' read -r d a; do listee "$REG/$d@$a" && echo o; done | grep -c o)/4" 4/4
( ordre_references ) > "$B/o.out" 2>&1; rc=$?; sed 's/^/  /' "$B/o.out"
egal "R-5 ordre_references de la variante (code)" "$rc" 0
( PLATEFORME_AVANT=$(grep -v '^plateforme/graines/' <<< "$PLATEFORME_AVANT"); ordre_references ) > "$B/o2.out" 2>&1; rc=$?; sed 's/^/  /' "$B/o2.out"
egal "R-6 témoin sans la graine : code ; références citées avant d'être produites" "$rc $(sed -n "s/^KO   références citées avant d'être produites : \([0-9]*\) .*/\1/p" "$B/o2.out")" "1 2"
opts() { grep -oE -- '--[a-z-]+' | sort -u | paste -sd' ' -; }
c1cp() { awk '/oras cp --from-oci-layout "\$G[@:]/ && !/--to-oci-layout/ {p = 1; c++} p {print} p && !/\\$/ {p = 0} END {print "commandes", c + 0}' "$C1S"; }
egal "R-7 options d'oras cp : C1 (copie) ; étape graine" "$(c1cp | opts) ; $(declare -f etape_graine | opts)" "$(c1cp | opts) ; $(c1cp | opts)"
echo "  options de C1 : $(c1cp | opts) ; commandes d'oras : C1 $(c1cp | sed -n 's/^commandes //p') ; étape graine $(declare -f etape_graine | grep -c 'oras cp')"

echo "## G  graine : disposition, puis étape graine vers un Zot jetable local"
read -r gc gr gs ga < <(GRAINE_OCI=$G graine_disposition); rc=$?
egal "G-1 disposition : code ; couches ; couche racine" "$rc $gc $gr" "0 2 sha256:$RACINE_G"
mkdir -p "$B/zot/data" "$B/td/auth/docker" "$B/anonyme"
echo '{}' > "$B/anonyme/config.json"
! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris"; exit 1; }
jq --arg d "$B/zot/data" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' "$b/03-deps-closure/zot-config.json" > "$B/zot/config.json"
zot serve "$B/zot/config.json" > "$B/zot/zot.log" 2>&1 &
ZJPID=$!
for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
( REG_HOTE=$ZJ; TD=$B/td; P=/nonexistent; GRAINE_OCI=$G
  auth_ouvrir() { echo '{}' > "$TD/auth/docker/config.json"; }
  present() { DOCKER_CONFIG=$B/anonyme crane digest --insecure "$REG_HOTE/$1" < /dev/null 2> /dev/null || echo absent; }
  eval "$(declare -f etape_graine | sed 's#--to-ca-file "\$P/ca-poc.crt"#--to-plain-http#g')"
  etape_graine ) > "$B/g.out" 2>&1; rc=$?
sed 's/^/  /' "$B/g.out"
egal "G-2 étape graine vers le Zot jetable : code ; lignes OK" "$rc $(grep -c '^OK' "$B/g.out")" "0 4"
egal "G-3 relecture indépendante : graine ; .sig ; .att" \
  "$(for r in "@$GRAINE" ":sha256-${GRAINE#sha256:}.sig" ":sha256-${GRAINE#sha256:}.att"; do DOCKER_CONFIG=$B/anonyme crane digest --insecure "$ZJ/plateforme/graines/sbuild-debian13$r" 2> /dev/null || echo absent; done | paste -sd' ' -)" \
  "$GRAINE sha256:$gs sha256:$ga"
zj_fermer; echo "Zot jetable arrêté"

echo "## O  variante d'OpenPGP (statique)"
# set -e, comme rejeu-bloc.sh (commentaire placé en fin de ligne au passage 1 : redirection et rc=$? perdues)
( set -e; h=$b/07d-deb-go126; TD=$B/td; RB=$B/rb-o; GRAINE_OCI=$G; variante_openpgp ) > "$B/o-var.out" 2>&1; rc=$?
sed 's/^/  /' "$B/o-var.out"
V=$B/td/variantes/openpgp-go-4.sh
egal "O-1 remplacements de variante_openpgp : code ; lignes KO" "$rc $(grep -c '^KO' "$B/o-var.out")" "0 0"
egal "O-2 bash -n de la variante" "$(bash -n "$V" && echo 0 || echo 1)" 0
couche_de() { # fichier : fonction couche() extraite, jouée sur OCI MANIFESTE
  local f=$1; shift
  ( eval "$(awk '/^couche\(\) \{/,/^}/' "$f")"; couche "$@" ) 2> /dev/null
}
if [ "$OPENPGP" = 1 ]; then
egal "O-3 couche() de la variante sur la graine" "$(couche_de "$V" "$G" "${GRAINE#sha256:}")" "$RACINE_G"
egal "O-4 témoins : couche() d'origine sur la graine ; de la variante sur l'amorce ; d'origine sur l'amorce (contrôle positif)" \
  "$(couche_de "$OPGP" "$G" "${GRAINE#sha256:}" > /dev/null && echo admis || echo refus) $(couche_de "$V" "$AMORCE_OCI" "$DEB_M" > /dev/null && echo admis || echo refus) $(couche_de "$OPGP" "$AMORCE_OCI" "$DEB_M" > /dev/null && echo admis || echo refus)" "refus refus admis"
egal "O-5 lignes retirées, ajoutées (openpgp-go-4.sh, variante)" "$(diff "$OPGP" "$V" | grep -c '^<') $(diff "$OPGP" "$V" | grep -c '^>')" "10 10"
else
echo "  O-3 et O-4 sans objet (OPENPGP=0 : variante_openpgp inchangée)"
egal "O-5 lignes retirées, ajoutées (openpgp-go-4.sh, variante inchangée)" "$(diff "$OPGP" "$V" | grep -c '^<') $(diff "$OPGP" "$V" | grep -c '^>')" "4 4"
fi

if [ "${GARDER:-0}" = 1 ]; then
  (umask 077 && mkdir -p "$GV")
  cp "$L" "$GV/taches.yml"; cp "$B/v/porte_test.rego" "$GV/porte_test.rego"; cp "$B/rb/rejeu-bloc.sh" "$GV/rejeu-bloc.sh"; cp "$B/r/rejeu.sh" "$GV/rejeu.sh"
  (cd "$GV" && sha256sum taches.yml porte_test.rego rejeu-bloc.sh rejeu.sh) | sed 's/^/  gardé : /'
fi
nettoyer; trap - EXIT
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
