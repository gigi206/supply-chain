#!/usr/bin/env bash
# Brique 21, fin de l'étape C : la vraie provenance de caddy face aux règles de la porte.
# Prédictions : resultats/c3-porte-predictions.md. Hôte seul, sans interface réseau (unshare -rn) : ni cluster, ni Zot, ni VM, ni
# signature. N'écrit que resultats/caddy-porte.log et ~/.cache/supply-chain-poc/21/caddy-porte (effacé à la fin).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-porte.sh ; PASSAGE=N pour un passage suivant.
set -uo pipefail
export LC_ALL=C
umask 077
RACINE=$PWD
here=$RACINE/poc/bricks/21-applications
P08=$RACINE/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
B=$C/21/caddy-porte
LOG=$here/resultats/caddy-porte${PASSAGE:+-passage$PASSAGE}.log
PROV=$C/10/provenance.json
FERM=$C/03/f2/prov.json
CADDY=$C/21/c1/construire-1/prov.jsonl      # deux enveloppes vérifiées par la clé de Chains (caddy-plateforme-construire.log)
CADDY_F=$C/21/c1/prefetch-1/prov.jsonl      # idem (caddy-plateforme-prefetch.log)
CPOL=$C/16/u24-q-cpol/depot
CPOL_ARBRE=$(sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p' "$P08/politique.sh")
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ ! -e "$B" ] || { echo "dossier déjà présent : $B" >&2; exit 2; }
for f in "$PROV" "$FERM" "$CADDY" "$CADDY_F" "$here/caddy-porte.py" "$here/caddy-porte.rego"; do [ -s "$f" ] || { echo "entrée absente : $f" >&2; exit 2; }; done
[ "$(git -C "$CPOL" cat-file -t "$CPOL_ARBRE" 2> /dev/null)" = tree ] || { echo "arbre de la bibliothèque introuvable" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
nettoyer() { [ ! -e "$B" ] || find "$HOME/.cache/supply-chain-poc/21/caddy-porte" -delete; }
trap nettoyer EXIT
echo "# caddy-porte.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}'), bibliothèque arbre $CPOL_ARBRE"
sha256sum "$PROV" "$FERM" "$CADDY" "$CADDY_F" "$P08/politique/porte/porte.rego" "$P08/politique/porte/taches.yml" "$here"/caddy-porte.{sh,py,rego} | sed "s#$RACINE/##; s/^/  /"
mkdir -p "$B/lib" "$B/e"
git -C "$CPOL" archive "$CPOL_ARBRE" policy/lib policy/release | tar -xf - -C "$B/lib"
find "$B/lib" -name '*_test.rego' -delete

echo "## entrées"
python3 -I "$here/caddy-porte.py" "$PROV" "$FERM" "$CADDY" "$CADDY_F" "$P08/politique/porte/taches.yml" "$B/e" | sed 's/^/  /' || { echo "KO   entrées du banc"; exit 1; }

evaluer() { # cas, requête : valeur en JSON
  (cd "$B" && unshare -rn "$(command -v ec)" opa eval -f json -d lib/policy -d "$P08/politique/porte/porte.rego" -d "$here/caddy-porte.rego" \
    -d "e/$1.yml" -i "e/$1.json" "$2") > "$B/$1.out" 2> "$B/$1.err" || { echo "erreur"; head -c 400 "$B/$1.err" >&2; return; }
  jq -c '.result[0].expressions[0].value' "$B/$1.out"
}
codes() { evaluer "$1" 'data.banc21.refus' | jq -r 'if type != "array" then "ILLISIBLE" elif length == 0 then "aucun" else map(.code) | unique | join(" ") end'; }

refusees() { evaluer "$1" '[t | some r in data.banc21.refus; some t in ["preparer-entrees", "construire-image", "publier-image"]; contains(r.msg, t)]' | jq -r 'unique | join(" ")'; }
SRC=slsa_source_correlated.expected_source_code_reference

echo "## témoins"
egal "P-0 paquets de règles chargés" "$(evaluer P0 'count(data.banc21.presents)')" 9
egal "P-0 sample-app, liste du dépôt" "$(codes P0)" aucun
egal "P-7 sample-app, liste étendue" "$(codes P7)" aucun
echo "## caddy"
egal "P-1 liste du dépôt" "$(codes P1)" trusted_task.trusted
egal "P-1 tâches refusées" "$(refusees P1)" "construire-image preparer-entrees"
egal "P-2 liste étendue des deux tâches" "$(codes P2)" aucun
egal "P-3 construire-image seule inscrite" "$(codes P3)" trusted_task.trusted
egal "P-3 tâches refusées" "$(refusees P3)" preparer-entrees
egal "P-4 source attendue sample-app" "$(codes P4)" "$SRC"
egal "P-5 autre commit attendu" "$(codes P5)" "$SRC"
egal "P-6 construction sans Kata" "$(codes P6)" porte.construction_kata
nettoyer; trap - EXIT
echo "dossier du banc effacé : $([ -e "$B" ] && echo non || echo oui)"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
