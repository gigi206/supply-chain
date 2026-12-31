#!/usr/bin/env bash
# Brique 22, étape B : règles de la porte du choix 2 (b), jouées sur une copie corrigée par correctifs/porte.patch.
# Prédictions : resultats/b-predictions.md (R-1 à R-10). Hôte seul, sans interface réseau : ni cluster, ni Zot, ni VM, ni signature.
#   1. tests : ceux de la porte (39) et ceux de la brique ; 2. mutations : listes de la 03 et de la 06, puis mutations-porte.txt ;
#   3. provenances réelles de caddy, de sample-app et d'un deb, telles quelles ou modifiées, avec les règles d'aujourd'hui et les neuves
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/22-deuxieme-application/regles.sh ; PASSAGE=N pour un passage suivant
set -uo pipefail
export LC_ALL=C.UTF-8
umask 077
[ -n "${ISOLE:-}" ] || exec unshare -rn env ISOLE=1 bash "$0" "$@"
here=$PWD/poc/bricks/22-deuxieme-application
P08=$PWD/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
B=$C/22/regles
LOG=$here/resultats/b-regles${PASSAGE:+-passage$PASSAGE}.log
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/22/regles" -delete
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# regles.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}'), bibliothèque arbre $CPOL_ARBRE"
sha256sum "$here"/{regles.sh,regles.py,regles-banc.rego,porte_declaree_test.rego,mutations-porte.txt,correctifs/porte.patch} "$P08/politique/porte/"{porte.rego,porte_test.rego,taches.yml} | sed "s#$PWD/##; s/^/  /"
mkdir -p "$B/t/m" "$B/l" "$B/e" "$B/avant" "$B/apres"
git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$B/l"
find "$B/l" -name '*_test.rego' -delete
cp "$P08/politique/porte/porte.rego" "$B/avant/"; cp "$P08/politique/porte/porte.rego" "$B/apres/"
patch -s -p1 -d "$B/apres" < "$here/correctifs/porte.patch"; egal "correctif appliqué à la copie" "$?" 0
mkdir -p "$B/t/policy/release"; cp -r "$B/l/policy/lib" "$B/t/policy/"; cp -r "$B/l/policy/release/lib" "$B/t/policy/release/"
cp "$B/apres/porte.rego" "$P08/politique/porte/porte_test.rego" "$here/porte_declaree_test.rego" "$P08/politique/porte/taches.yml" "$B/t/"
cd "$B/t" || exit 2

echo "## 1. tests"
ec opa check policy porte.rego porte_test.rego porte_declaree_test.rego; egal "ec opa check" "$?" 0
ec opa test policy "$B/avant/porte.rego" porte_test.rego taches.yml > ../avant.out 2>&1
egal "témoin : règles d'aujourd'hui, tests d'aujourd'hui" "$(tail -1 ../avant.out)" "PASS: 39/39"
ec opa test policy porte.rego porte_test.rego taches.yml > ../anciens.out 2>&1
egal "R-1 règles neuves, tests d'aujourd'hui" "$(tail -1 ../anciens.out)" "PASS: 39/39"
t=$(grep -c '^test_' porte_declaree_test.rego)
ec opa test policy porte.rego porte_test.rego porte_declaree_test.rego taches.yml > ../tous.out 2>&1
egal "règles neuves, tous les tests" "$(tail -1 ../tous.out)" "PASS: $((39 + t))/$((39 + t))"

echo "## 2. mutations : chaque condition retirée ou changée tour à tour (« survit » de la 22 : sans tâche attendue, la comparaison des tâches refuse aussi ; reste pour son message)"
python3 -I - "$P08/../03-deps-closure/bascule.sh" "$P08/../06-deb-sbuild/deb/mutations-porte.txt" "$here/mutations-porte.txt" "$B/mutations.json" <<'PY'
import json, re, sys
b, d, m, sortie = sys.argv[1:]
r = []
corps = re.search(r"done <<'FIN'\n(.*?)\nFIN\n", open(b, encoding="utf-8").read(), re.S)[1]
for l in corps.split("\n"):  # bascule.sh : la ligne qui contient le texte est retirée
    a, c = l.split("|", 1); r.append(["03", a, c, None])
for nom, f in (("06", d), ("22", m)):
    for l in open(f, encoding="utf-8").read().split("\n"):
        if l:
            a, x, y = l.split(" ⟹ ") if l.count(" ⟹ ") == 2 else (l + " ").split(" ⟹ ")
            if nom == "22":
                x, y = (z.replace("\\n", "\n").replace("\\t", "\t") for z in (x, y))
            r.append([nom, a, x, y])
json.dump(r, open(sortie, "w"))
print(len(r))
PY
for i in $(seq 0 $(($(jq length ../mutations.json) - 1))); do
  a=$(python3 -I - ../mutations.json "$i" porte.rego m/porte.rego <<'PY'
import json, sys
nom, a, x, y = json.load(open(sys.argv[1]))[int(sys.argv[2])]
t = open(sys.argv[3], encoding="utf-8").read()
if y is None:
    l = [z for z in t.split("\n") if x not in z]; ok = len(l) == t.count("\n"); t = "\n".join(l)
else:
    ok = t.count(x) == 1; t = t.replace(x, y)
open(sys.argv[4], "w", encoding="utf-8").write(t)
print((a if ok else "ambigu") + "|" + nom + " " + " ".join(x.split())[:110] + " ⟹ " + (" ".join((y or "").split())[:60] or "(retirée)"))
PY
)
  r=$(ec opa test policy m/porte.rego porte_test.rego porte_declaree_test.rego taches.yml 2>&1)
  f=$(sed -n 's/^data\.porte_test\.\(test_[a-z0-9_]*\): \(FAIL\|ERROR\).*/\1/p' <<< "$r" | sort -u | paste -sd' ' -)
  case ${a%%|*} in
    ambigu) v="texte absent ou ambigu" ;;
    *) if [ -n "$f" ]; then v=echec; elif grep -q '^PASS: ' <<< "$r"; then v=survit; else v="erreur : $(head -1 <<< "$r" | cut -c1-120)"; fi ;;
  esac
  egal "${a#*|}" "$v" "${a%%|*}"; [ -z "$f" ] || echo "       $(wc -w <<< "$f") : $(cut -c1-150 <<< "$f")"
done

echo "## 3. provenances réelles, règles d'aujourd'hui puis neuves"
python3 -I "$here/regles.py" "$C" "$P08/politique/porte/taches.yml" "$B/e" || { echo "KO   entrées du banc"; exit 1; }
codes() { # cas, avant|apres
  ec opa eval -f json -d "$B/l/policy" -d "$B/$2/porte.rego" -d "$here/regles-banc.rego" -d "$B/e/$1.yml" -i "$B/e/$1.json" '{"r": data.banc22.refus, "p": count(data.banc22.presents)}' 2> "$B/err" \
    | jq -r '.result[0].expressions[0].value | if .p != 9 then "PAQUETS \(.p)" elif (.r | length) == 0 then "aucun" else [.r[].code] | unique | join(" ") end' || head -c 300 "$B/err"
}
R=porte.recette_declaree; F=porte.fermeture_plateforme
juger() { egal "$1 $2, aujourd'hui" "$(codes "$2" avant)" "$3"; egal "$1 $2, règles neuves" "$(codes "$2" apres)" "$4"; }
juger R-2 sample-app aucun aucun
juger R-1b deb aucun aucun
juger R-1b deb-prefetch-retire $F $F
juger R-1b deb-fermeture-manquante $F $F
juger R-3 caddy aucun aucun
juger R-4 caddy-sans-valeur aucun $R
juger R-5 caddy-autre-tache aucun $R
juger R-6 commune aucun aucun
juger R-6 commune-non-inscrite trusted_task.trusted trusted_task.trusted
juger R-7 commune-sans-recette aucun $R
juger R-7 commune-autre-recette aucun $R
juger R-7 commune-autre-builder aucun $R
juger R-7 tache-approuvee-bons-parametres aucun $R
juger R-7 commune-deux-dont-une-mauvaise aucun $R
juger R-7 commune-valeur-mal-formee aucun $R
juger R-12 sample-app-autre-tache aucun aucun
juger R-11 sample-app-commune aucun $R
juger R-11 sample-app-commune-declaree aucun aucun
juger R-8 aucune $F aucun
juger R-8 aucune-mais-fermeture aucun $F
juger R-8 gomod-sans-fermeture $F $F
egal "R-8 sample-app-aucune : fermeture refusée" "$(codes sample-app-aucune apres | grep -c $F)" 1
egal "R-8 deb-aucune : fermeture refusée" "$(codes deb-aucune apres | grep -c $F)" 1
echo "  sample-app-aucune : $(codes sample-app-aucune apres) ; deb-aucune : $(codes deb-aucune apres)"
egal "R-9 taskruns-seuls : aucune tâche vue" "$(codes taskruns-seuls apres | grep -c porte.taches_vues)" 1
echo "  aujourd'hui : $(codes taskruns-seuls avant)"
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
