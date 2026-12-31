#!/usr/bin/env bash
# Brique 22, étape B : la déclaration d'une recette reçue (correctifs/applications.patch), jouée sur une copie. Hôte seul, sans réseau.
#   1. tests d'aujourd'hui puis tests neufs sur l'outil corrigé ; 2. mutations de l'outil ; 3. outil corrigé sur la déclaration en vigueur ;
#   4. valeurs produites passées à la vraie option --extra-rule-data : relevé de ce qu'ec en lit déjà fait par ec-donnee.sh, non rejoué ici
# Usage (racine du dépôt) : bash poc/bricks/22-deuxieme-application/declaration.sh ; PASSAGE=N pour un passage suivant
set -uo pipefail
export LC_ALL=C.UTF-8
[ -n "${ISOLE:-}" ] || exec unshare -rn env ISOLE=1 bash "$0" "$@"
here=$PWD/poc/bricks/22-deuxieme-application
A=poc/bricks/21-applications
B=$HOME/.cache/supply-chain-poc/22/declaration
LOG=$here/resultats/b-declaration${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/22/declaration" -delete
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# declaration.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), correctif $(sha256sum < "$here/correctifs/applications.patch" | cut -c1-16), $(python3 -I --version)"
git archive HEAD "$A" poc/bricks/08-trust-plane/politique/porte poc/bricks/22-deuxieme-application/essais | (mkdir -p "$B/c" && tar -xf - -C "$B/c")
cp "$B/c/$A/applications_test.py" "$B/anciens_test.py"
patch -s -p1 -d "$B/c" < "$here/correctifs/applications.patch"; egal "correctif appliqué à la copie" "$?" 0
passer() { (cd "$B/c" && python3 -I "$1" 2>&1) | tail -1; }
nb() { grep -c '^    def test_' "$1"; }
echo "## 1. tests"
cp "$B/anciens_test.py" "$B/c/$A/anciens_test.py"
egal "tests d'aujourd'hui ($(nb "$B/anciens_test.py")), outil corrigé" "$(passer "$A/anciens_test.py")" OK
egal "tests neufs ($(nb "$B/c/$A/applications_test.py")), outil corrigé" "$(passer "$A/applications_test.py")" OK
echo "## 2. mutations de l'outil corrigé : les tests doivent échouer"
cp "$B/c/$A/applications.py" "$B/outil.py"
while IFS= read -r l; do
  r=$(python3 -I - "$B/outil.py" "$B/c/$A/applications.py" "$l" <<'PY'
import sys
t = open(sys.argv[1], encoding="utf-8").read()
x, y = sys.argv[3].split(" ⟹ ")
if t.count(x) == 1:
    open(sys.argv[2], "w", encoding="utf-8").write(t.replace(x, y))
print(t.count(x))
PY
)
  if [ "$r" = 1 ]; then
    (cd "$B/c" && python3 -I "$A/applications_test.py") > "$B/m.out" 2>&1
    r=$(tail -1 "$B/m.out" | sed 's/ (.*//'); f=$(sed -n 's/^\(FAIL\|ERROR\): \(test_[a-z_]*\).*/\2/p' "$B/m.out" | sort -u | paste -sd' ' -)
  else r="texte vu $r fois"; f=; fi
  egal "$l" "$r" FAILED; echo "       $f"
done <<'FIN'
vide=sans ⟹ vide=True
vide=sans ⟹ vide=False
and "file" in s["recipe"] for s in sorties ⟹ for s in sorties
["file", "sha256", "builder"] if recue else [] ⟹ [c for c in ["file", "sha256", "builder"] if c in recette]
/recettes/{re.escape(nom)}/Dockerfile ⟹ /recettes/[a-z]+/Dockerfile
texte(somme, EMPREINTE, f"{ou}.recipe.sha256") ⟹ pass
texte(image_de_build, EMPREINTE, f"{ou}.recipe.builder") ⟹ pass
if vraie != somme: ⟹ if False:
hashlib.sha256(lire(fichier).encode("utf-8")) ⟹ hashlib.sha256(open(fichier, "rb").read())
print(f"attendu_tache={r['digest']}") ⟹ pass
if "file" in r: ⟹ if False:
if spec['closures'] else 'aucune' ⟹ if spec['closures'] else 'gomod'
FIN
cp "$B/outil.py" "$B/c/$A/applications.py"
echo "## 3. déclaration en vigueur, lue dans ce dépôt par l'outil d'aujourd'hui puis par l'outil corrigé"
a=$(python3 -I "$A/applications.py" verifier); egal "même réponse à « verifier »" "$(python3 -I "$B/outil.py" verifier)" "$a"
egal "même réponse à « source caddy »" "$(python3 -I "$B/outil.py" source caddy)" "$(python3 -I "$A/applications.py" source caddy)"
egal "valeurs de caddy" "$(python3 -I "$B/outil.py" valeurs caddy image | paste -sd' ' -)" "attendu_tache=$(python3 -I "$A/applications.py" recette caddy image) attendu_fermeture=gomod"
egal "fichiers en vigueur inchangés" "$(git status --porcelain -- "$A" poc/bricks/08-trust-plane | wc -l)" 0
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
