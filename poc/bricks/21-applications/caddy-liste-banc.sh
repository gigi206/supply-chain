#!/usr/bin/env bash
# Brique 21, étape D : inscription des deux tâches de caddy dans la liste revue, À SEC. Prédictions : resultats/d4-liste-predictions.md.
# Hôte seul, sans réseau : ni cluster, ni Zot, ni VM, ni signature. Rien n'est modifié dans le dépôt : la variante de taches.yml est
# écrite dans ~/.cache/supply-chain-poc/21/caddy-liste (gardée, lue à l'application), le banc dans 21/caddy-liste-banc (effacé).
# Les commentaires ajoutés portent la marque @ACCORD_Q@, remplacée à l'application par l'accord du propriétaire.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-liste-banc.sh ; PASSAGE=N pour un passage suivant.
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
here=$RACINE/poc/bricks/21-applications
P08=$RACINE/poc/bricks/08-trust-plane
Q=$P08/politique/porte
C=$HOME/.cache/supply-chain-poc
B=$C/21/caddy-liste-banc
V=$C/21/caddy-liste
LOG=$here/resultats/caddy-liste-banc${PASSAGE:+-passage$PASSAGE}.log
PUB=$here/resultats/caddy-plateforme-publier-caddy.log
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
REG=$(sed -n 's/^REG=\([a-z0-9.-]*:[0-9]*\) .*/\1/p' "$P08/commun.sh")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] && [ ! -e "$V" ] || { echo "dossier déjà présent : $B ou $V" >&2; exit 2; }
[ -n "$REG" ] && [ "$(git -C "$CPOL" cat-file -t "$CPOL_ARBRE" 2> /dev/null)" = tree ] || { echo "REG ou bibliothèque introuvable" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/21/caddy-liste-banc" -delete; }
trap nettoyer EXIT
sha() { sha256sum < "$1" | cut -c1-64; }
echo "# caddy-liste-banc.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha "$0" | cut -c1-16), ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}')"
mkdir -p "$B/e" "$B/lib" "$V"

echo "## entrées"
empreinte() { sed -n "s#^BUNDLE POUSSÉ $1 : $REG/tekton/tasks/$1@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$PUB"; }
CI=$(empreinte construire-image) PE=$(empreinte preparer-entrees)
egal "L-1 empreintes lues dans le journal de publication" "${CI:7:8} ${PE:7:8} $(grep -c . <<< "$CI$PE")" "37f0d395 3883ee29 1"
r=0; for f in "$Q/taches.yml" "$Q/porte.rego" "$Q/porte_test.rego" "$here/taches/construire-image.signee.yaml" "$here/taches/preparer-entrees.signee.yaml"; do
  [ -z "$(git status --porcelain -- "$f")" ] && r=$((r + 1)); done
egal "L-1 fichiers égaux à HEAD" "$r" 5
r=0; for t in construire-image preparer-entrees; do tkn task verify "$here/taches/$t.signee.yaml" -K "$C/08/pki/taches.pub" > /dev/null 2>&1 && r=$((r + 1)); done
egal "L-1 signatures des deux tâches (taches.pub)" "$r" 2
egal "L-2 liste de HEAD : empreinte ; références ; déjà présentes" "$(sha "$Q/taches.yml" | cut -c1-16) ; $(grep -c 'ref: sha256:' "$Q/taches.yml") ; $(grep -c -e "$CI" -e "$PE" "$Q/taches.yml")" "2a44a9dd6e01fb6a ; 30 ; 0"

echo "## variante"
python3 -I - "$Q/taches.yml" "$V/taches.yml" "$REG" "$CI" "$PE" <<'PY'
import sys
s, d, reg, ci, pe = sys.argv[1:]
lignes = open(s, encoding="utf-8").read().split("\n")
ajouts = {
    "construire-image": (ci, [
        "    # Brique 21, caddy (signée le 29/12/2026 sous l'accord « Oui », 22:29:32 UTC ; journal",
        "    # 21-applications/resultats/caddy-plateforme-signer-caddy.log) : 21-applications/taches/construire-image.signee.yaml, copie de",
        "    # la version de J7 avec la recette de caddy (une tâche signée par application, choix 2 a), le paramètre version et un tmpfs de",
        "    # BuildKit remonté à 4096 Mo. Pod Kata privilégié, sans réseau ; même nom, donc même NetworkPolicy construction-sans-sortie et même",
        "    # règle construction_kata. Jouée dans un pod d'essai avant signature. A construit builds/caddy@df740531. La porte ne lie pas une",
        "    # recette à une application : c'est la déclaration (applications/caddy.json) qui le fait. Ajoutée sous @ACCORD_Q@ ;",
        "    # 66a9f298 et 4dcbc4b7 restent listées",
    ]),
    "preparer-entrees": (pe, [
        "    # Brique 21, caddy (même signature, même accord, même journal) : 21-applications/taches/preparer-entrees.signee.yaml, copie de la",
        "    # version de J7 sans web/dist, avec le paramètre version : le tag de ce nom doit désigner le commit construit. Ne nomme pas",
        "    # caddy ; sert à toute application Go sans npm. Pod runc restreint. Jouée dans un pod d'essai avant signature. Ajoutée sous",
        "    # @ACCORD_Q@ ; 2070d601 reste listée",
    ]),
}
for nom, (ref, com) in ajouts.items():
    cle = f"  oci://{reg}/tekton/tasks/{nom}:"
    assert lignes.count(cle) == 1, cle
    i, der = lignes.index(cle) + 1, None
    while lignes[i].startswith("    "):
        der = i if lignes[i].startswith("    - ref: ") else der
        i += 1
    lignes[der + 1:der + 1] = com + ["    - ref: " + ref]
open(d, "w", encoding="utf-8").write("\n".join(lignes))
PY
L=$V/taches.yml
egal "L-3 références ajoutées ; lignes retirées ; total ; marques" \
  "$(diff "$Q/taches.yml" "$L" | grep -c '^> *- ref: ') ; $(diff "$Q/taches.yml" "$L" | grep -c '^<') ; $(grep -c 'ref: sha256:' "$L") ; $(grep -c '@ACCORD_Q@' "$L")" "2 ; 0 ; 32 ; 2"
sous() { awk -v d="  oci://$REG/tekton/tasks/$1:" '$0 == d {b = 1; next} b && /^  [^ ]/ {b = 0} b && $1 == "-" && $2 == "ref:" {printf "%s ", substr($3, 8, 8)}' "$L"; }
egal "L-3 construire-image, dans l'ordre" "$(sous construire-image)" "66a9f298 4dcbc4b7 37f0d395 "
egal "L-3 preparer-entrees, dans l'ordre" "$(sous preparer-entrees)" "2070d601 3883ee29 "
echo "  sha256 de la variante, avant remplacement de la marque : $(sha "$L")"

echo "## tests de la porte (hors de tout réseau)"
git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$B/lib"
find "$B/lib" -name '*_test.rego' -delete
nt=$(grep -c '^test_' "$Q/porte_test.rego")
essai() { # liste
  mkdir -p "$B/t"; cp "$1" "$B/t/taches.yml"; cp "$Q/porte.rego" "$Q/porte_test.rego" "$B/t/"
  (cd "$B" && unshare -rn "$(command -v ec)" opa test -v lib/policy/lib lib/policy/release/lib t/porte.rego t/porte_test.rego t/taches.yml) > "$B/test.out" 2>&1
  echo "$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$B/test.out")/$nt"
}
egal "L-4 tests, liste de HEAD" "$(essai "$Q/taches.yml")" "39/39"
egal "L-4 tests, variante" "$(essai "$L")" "39/39"

echo "## provenances réelles jugées avec la variante"
python3 -I "$here/caddy-porte.py" "$C/10/provenance.json" "$C/03/f2/prov.json" "$C/21/c1/construire-1/prov.jsonl" "$C/21/c1/prefetch-1/prov.jsonl" "$Q/taches.yml" "$B/e" > /dev/null \
  || { echo "KO   entrées du banc"; exit 1; }
codes() { # entrée, liste
  (cd "$B" && unshare -rn "$(command -v ec)" opa eval -f json -d lib/policy -d "$Q/porte.rego" -d "$here/caddy-porte.rego" -d "$2" -i "e/$1.json" data.banc21.refus) > "$B/o.json" 2> "$B/o.err" \
    || { echo erreur; head -c 300 "$B/o.err" >&2; return; }
  jq -r '.result[0].expressions[0].value | if type != "array" then "ILLISIBLE" elif length == 0 then "aucun" else map(.code) | unique | join(" ") end' "$B/o.json"
}
SRC=slsa_source_correlated.expected_source_code_reference
egal "L-5 caddy, liste de HEAD" "$(codes P1 "$Q/taches.yml")" trusted_task.trusted
egal "L-5 caddy, variante" "$(codes P1 "$L")" aucun
egal "L-5 sample-app en service, variante" "$(codes P0 "$L")" aucun
egal "L-6 caddy jugé pour un autre dépôt, variante" "$(codes P4 "$L")" "$SRC"
egal "L-6 caddy jugé pour un autre commit, variante" "$(codes P5 "$L")" "$SRC"
egal "L-6 caddy sans Kata, variante" "$(codes P6 "$L")" porte.construction_kata

echo "## déclaration de caddy (exemples/caddy.json, contrôle d'applications.py)"
declaration() { # liste
  python3 -I - "$here/applications.py" "$here/exemples/caddy.json" "$1" <<'PY'
import importlib.util, sys
sys.dont_write_bytecode = True
s = importlib.util.spec_from_file_location("applications", sys.argv[1])
m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
try:
    m.controler(open(sys.argv[2], encoding="utf-8").read(), "caddy", open(sys.argv[3], encoding="utf-8").read())
    print("admise")
except m.Refus as e:
    print("refusée :", "absente de la liste revue" if "absente de la liste revue" in str(e) else e)
PY
}
egal "L-7 déclaration, liste de HEAD" "$(declaration "$Q/taches.yml")" "refusée : absente de la liste revue"
egal "L-7 déclaration, variante" "$(declaration "$L")" admise
nettoyer; trap - EXIT
egal "dossier du banc effacé ; liste du dépôt inchangée" "$([ -e "$B" ] && echo non || echo oui) ; $(sha "$Q/taches.yml" | cut -c1-16)" "oui ; 2a44a9dd6e01fb6a"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
