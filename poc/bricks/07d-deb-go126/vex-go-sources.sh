#!/usr/bin/env bash
# Brique 07d, étape 7 (2026-11-27), sur avis du conseiller : où chi v5.2.3 définit-il les symboles cités par le VEX du deb ?
# Le relevé OSV (vex-go-osv.sh) ne montre que le nom du symbole dans la fiche ; pour GHSA-j6qf-3m9c-vwj3 et GHSA-mqqf-5wvp-8fh8,
# le seul paquet affecté listé est la racine chi/v5, celle que le binaire lie. Ici, lecture LOCALE, sans réseau, du paquet
# racine de chi v5.2.3 tel qu'il est vendu dans ~/.cache/supply-chain-poc/08/s4d-controles/src/vendor (dossier de la 08,
# non versionné ; seul paquet de chi présent, middleware n'y est pas puisque sample-app ne l'importe pas).
# Mesures : version et paquets de chi dans modules.txt ; fichiers .go du paquet racine ; aucune définition ni occurrence de
# RealIP, RedirectSlashes, ClientIPFromXFF, GetClientIP dans ces .go ; le README du module range RealIP et RedirectSlashes
# sous chi/middleware. Limite : sans les sources de middleware (téléchargement), l'existence de ClientIPFromXFF et
# GetClientIP en v5.2.3 n'est pas vérifiée ; leur absence du paquet racine l'est.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
V=$HOME/.cache/supply-chain-poc/08/s4d-controles/src/vendor
C=$V/github.com/go-chi/chi/v5
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
{
echo "# sources de chi v5.2.3 (paquet racine vendu), $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "modules.txt : sha256 $(sha256sum < "$V/modules.txt" | cut -c1-16)"
attendu "version de chi dans modules.txt" "$(grep -c '^# github.com/go-chi/chi/v5 v5.2.3$' "$V/modules.txt")" 1
attendu "paquets de chi vendus" "$(grep '^github.com/go-chi/' "$V/modules.txt" | paste -sd,)" github.com/go-chi/chi/v5
attendu "dossier middleware absent du vendor" "$(test -e "$C/middleware" && echo présent || echo absent)" absent
attendu "fichiers .go du paquet racine" "$(find "$C" -maxdepth 1 -name '*.go' -printf '%f\n' | sort | paste -sd,)" \
  chain.go,chi.go,context.go,mux.go,path_value.go,path_value_fallback.go,pattern.go,pattern_fallback.go,tree.go
find "$C" -maxdepth 1 -name '*.go' -printf '%f\n' | sort | while read -r f; do echo "  $f : sha256 $(sha256sum < "$C/$f" | cut -c1-16)"; done
for m in RealIP RedirectSlashes ClientIPFromXFF GetClientIP; do
  attendu "$m dans les .go du paquet racine" "$(cat "$C"/*.go | grep -c "$m" || true)" 0
done
attendu "README : RealIP renvoie à chi/middleware" "$(grep -c '^\[RealIP\]: https://pkg.go.dev/github.com/go-chi/chi/middleware#RealIP$' "$C/README.md")" 1
attendu "README : RedirectSlashes renvoie à chi/middleware" "$(grep -c '^\[RedirectSlashes\]: https://pkg.go.dev/github.com/go-chi/chi/middleware#RedirectSlashes$' "$C/README.md")" 1
attendu "ClientIPFromXFF ou GetClientIP dans tout le module vendu" "$(grep -rlE 'ClientIPFromXFF|GetClientIP' "$V/github.com/go-chi" | wc -l)" 0
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
