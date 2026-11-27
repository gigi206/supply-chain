#!/usr/bin/env bash
# Brique 07d, étape 7 (2026-11-27) : fiches OSV des 5 entrées chi du VEX du deb 734e2abd, relues avant la validation du brouillon.
# Section 5 de poc/bricks/07c-reconstruction-go/vex-binaire.sh, isolée ici parce qu'elle sort du PoC : 5 requêtes GET vers
# https://api.osv.dev/v1/vulns/<id> (CA du système, aucune donnée du PoC envoyée hors de l'identifiant public). ACCORD DU
# PROPRIÉTAIRE OBLIGATOIRE (variable ACCORD : sa phrase, recopiée dans le journal). Rien n'est écrit hors du dossier jetable
# (~/.cache/supply-chain-poc/07d/vex-go-osv, effacé à la fin) et du journal ; les fiches ne sont pas gardées, leur sha256 l'est.
# Contrôles : une fiche par identifiant, identifiant et alias de la fiche, versions corrigées, imports et symboles ; aucun import
# hors de github.com/go-chi/chi/v5/middleware ; symboles cités par les énoncés du brouillon (RealIP, RedirectSlashes,
# ClientIPFromXFF, GetClientIP) cités par les fiches qui les visent (summary, details ou symboles d'imports).
# Usage (racine du dépôt) : ACCORD='…' bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
[ -n "${ACCORD:-}" ] || { echo "ACCORD (phrase du propriétaire) absent, rien n'est fait" >&2; exit 2; }
B=$HOME/.cache/supply-chain-poc/07d/vex-go-osv
test ! -e "$B" || { echo "existe déjà : $B"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
D=poc/bricks/07a-sbom-grype/vex/sample-app-deb-734e2abd.json
mkdir -p "$B"
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
{
echo "# fiches OSV du VEX chi du deb 734e2abd, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), brouillon sha256 $(sha256sum < "$D" | cut -c1-16)"
echo "accord du propriétaire, recopié : « $ACCORD »"
jq -r '.statements[].vulnerability.name' "$D" | sort -u > "$B/ids"
echo "identifiants du brouillon : $(paste -sd, "$B/ids")"
while read -r id; do
  curl -fsS --max-time 30 "https://api.osv.dev/v1/vulns/$id" -o "$B/$id.json" || echo "fiche illisible : $id"
done < "$B/ids"
attendu "fiches lues (une par identifiant)" "$(find "$B" -name '*.json' -size +0 | wc -l)" 5
while read -r id; do
  f=$B/$id.json; test -s "$f" || continue
  echo "  $id : sha256 $(sha256sum < "$f" | cut -c1-16) ; modifiée $(jq -r '.modified' "$f") ; alias $(jq -r '(.aliases // []) | join(",")' "$f")"
  jq -r '[.affected[]? | .package.name as $p | (.ranges[]?.events[]? | select(.fixed) | "corrigé \($p)@\(.fixed)"),
    (.ecosystem_specific.imports[]? | "imports \(.path) : \((.symbols // []) | join(" "))")] | unique | .[]' "$f" | sed 's/^/    /'
  attendu "$id : identifiant de la fiche" "$(jq -r '.id' "$f")" "$id"
done < "$B/ids"
attendu "imports des fiches : aucun hors chi/v5/middleware" "$(cat "$B"/*.json | jq -r '.affected[]?.ecosystem_specific.imports[]?.path' | sort -u | grep -vc '^github.com/go-chi/chi/v5/middleware$' || true)" 0
# Les fiches GHSA n'ont pas d'imports (07c, 24/11) : le symbole est cherché dans summary, details et symboles d'imports.
cite() { jq -r '[.summary // "", .details // "", (.affected[]?.ecosystem_specific.imports[]?.symbols[]?)] | join(" ")' "$B/$1.json" 2>/dev/null \
  | grep -qE "$2" && echo oui || echo non; }
echo "## symboles cités par les énoncés du brouillon"
attendu "GHSA-3fxj-6jh8-hvhx : RealIP cité par la fiche" "$(cite GHSA-3fxj-6jh8-hvhx RealIP)" oui
attendu "GHSA-j6qf-3m9c-vwj3 : ClientIPFromXFF ou GetClientIP cité par la fiche" "$(cite GHSA-j6qf-3m9c-vwj3 'ClientIPFromXFF|GetClientIP')" oui
attendu "GHSA-mqqf-5wvp-8fh8 : RedirectSlashes cité par la fiche" "$(cite GHSA-mqqf-5wvp-8fh8 RedirectSlashes)" oui
attendu "GO-2026-5775 : import middleware, symbole RealIP" "$(jq -r '[.affected[]?.ecosystem_specific.imports[]? | "\(.path):\((.symbols // []) | join(","))"] | join(" ")' "$B/GO-2026-5775.json" 2>/dev/null)" github.com/go-chi/chi/v5/middleware:RealIP
attendu "GO-2026-5777 : import middleware, symbole RealIP" "$(jq -r '[.affected[]?.ecosystem_specific.imports[]? | "\(.path):\((.symbols // []) | join(","))"] | join(" ")' "$B/GO-2026-5777.json" 2>/dev/null)" github.com/go-chi/chi/v5/middleware:RealIP
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
find "$B" -delete
cat "$J"
