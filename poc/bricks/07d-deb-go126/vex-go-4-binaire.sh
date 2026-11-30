#!/usr/bin/env bash
# Copie (2026-11-30, révision 1.0.0-4, R9) de poc/bricks/07d-deb-go126/vex-go-binaire.sh (non modifié), par remplacements
# explicites : artefact 17cc214b (deb 1.0.0-4) ; fichier sample-app_1.0.0-4_amd64.deb et son sha256 b87f58bd…
# (construction-go-4-pipeline.log) ; binaire attendu inchangé ce1a6502… (A5 de deb-go-4-analyse.log) ; dossier 07d/vex-go-4-binaire ;
# ORIG = vex-go-binaire.sh (le diff en tête du journal montre exactement ces changements). Les commentaires qui suivent sont ceux
# de l'original, adaptés à la cible.
# Brique 07d, étape 7 (2026-11-27) : faits pour le brouillon du VEX chi du deb reconstruit en Go 1.26.11
# (builds/sample-app-deb@sha256:17cc214b…), mesurés sur l'ARTEFACT, pas sur les sources. Copie de
# poc/bricks/07c-reconstruction-go/vex-binaire.sh (VEX chi de f5e6bcb0) ; le diff avec l'original est écrit en tête du journal.
# Changements :
#   - artefact deb : extraction de deb-preuves.sh de la 07a (crane export, dpkg-deb -x, /usr/bin/sample-app) ; empreintes exigées
#     du fichier deb (construction-go-4-pipeline.log) et du binaire (A5 de deb-go-4-analyse.log) ;
#   - gabarit comparé au VEX chi de f5e6bcb0 (noms, alias, sous-composants ; produit mis à part) : le VEX de l'ancien deb n'est
#     pas repris ; le scan en vigueur est le plus récent vérifié (son horodatage est au journal, pas figé ici) ;
#   - forme des chemins de fichiers sources : les critères n'exigent plus la forme « chi/v5@v5.2.3/x.go » de l'image ; la forme
#     de ce binaire est relevée, un témoin positif de cette forme est exigé (mux.go), et chaque « 0 » porte sur les deux formes ;
#   - paquets liés : les lignes qui finissent par .go sont exclues (chemins de fichiers, avec ou sans « @version ») ;
#   - fiches OSV : RETIRÉES de ce script (requête externe vers api.osv.dev : étape à part, sur accord).
# LECTURE SEULE : lecture anonyme de Zot (crane vérifie le digest demandé) ; rien n'est écrit dans Zot ni dans le cluster, rien
# n'est signé, aucune requête hors du PoC. Le binaire n'est jamais exécuté : il est lu (go version -m, strings).
# Dossier jetable sous ~/.cache/supply-chain-poc/07d/vex-go-4-binaire, effacé à la fin.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1; R7=poc/bricks/07a-sbom-grype
ORIG=poc/bricks/07d-deb-go126/vex-go-binaire.sh
B=$HOME/.cache/supply-chain-poc/07d/vex-go-4-binaire
test ! -e "$B" || { echo "existe déjà : $B"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
export CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt CLE_SCANNER=$R7/resultats/scanner-cle-publique.pem
IMG=192.168.161.13:5000/builds/sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
DEBF=sample-app_1.0.0-4_amd64.deb
DEB_SHA=b87f58bde5308977bc4ef4f3aebd05c9ab14cfa4626fe2b3ecd669a6acd347cf
BIN_SHA=ce1a65029261632b1c816b467159e3a11a9f313f0373ef82133cb0f3f271ed24
MODELE=$R7/vex/sample-app-f5e6bcb0.json
GO=$(mise which go)
mkdir -p "$B/oci" "$B/racine"
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
compte() { grep -c -- "$1" "$B/noms" || true; }
cr() { SSL_CERT_FILE=$CA crane "$@"; }
{
echo "# binaire du deb 1.0.0-4 (Go 1.26.11), $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), crane $(crane version)"
echo "## 0. copie : diff avec $ORIG"
diff -u "$ORIG" "$0" | sed 's/^/  /'
echo "## 1. entrées du scan signé en vigueur (vex-gabarit.sh)"
o=$(timeout 180 bash "$R7/vex-gabarit.sh" "$IMG" - 2>&1); echo "$o" | cut -c1-230
grep '^| [0-9]' <<< "$o" | awk -F'|' '{gsub(/ /, "", $3); print $3}' | sort -u > "$B/ids"
attendu "identifiants du scan = les 5 de S2 (deb-go-scan.log)" "$(paste -sd, "$B/ids")" GHSA-3fxj-6jh8-hvhx,GHSA-j6qf-3m9c-vwj3,GHSA-mqqf-5wvp-8fh8,GO-2026-5775,GO-2026-5777
attendu "entrées hors chi" "$(grep '^| [0-9]' <<< "$o" | grep -vc 'go-chi/chi' || true)" 0
# shellcheck disable=SC2046
timeout 180 bash "$R7/vex-gabarit.sh" "$IMG" "$B/gabarit.json" $(cat "$B/ids") > "$B/gabarit.out" 2>&1; echo "gabarit : code $?"
forme() { jq -cS '[.statements[] | {v: .vulnerability, s: [.products[].subcomponents[]."@id"]}] | sort_by(.v.name)' "$1"; }
echo "gabarit (noms, alias, sous-composants) : $(forme "$B/gabarit.json" | cut -c1-600)"
attendu "gabarit : noms, alias et sous-composants = ceux du VEX chi de f5e6bcb0" "$(forme "$B/gabarit.json" | sha256sum | cut -c1-16)" "$(forme "$MODELE" | sha256sum | cut -c1-16)"
attendu "gabarit : produit" "$(jq -r '[.statements[].products[]."@id"] | unique | join(",")' "$B/gabarit.json")" "pkg:oci/sample-app-deb@sha256:${IMG##*@sha256:}"
cp "$B/gabarit.json" "${J%.log}-gabarit.json"
echo "gabarit gardé : ${J%.log}-gabarit.json (sha256 $(sha256sum < "$B/gabarit.json" | cut -c1-16))"
echo "## 2. artefact (lecture anonyme)"
attendu "digest du manifeste relu" "$(cr digest "$IMG" 2>&1)" "sha256:${IMG##*@sha256:}"
cr export "$IMG" - | tar -x -C "$B/oci" 2>"$B/tar.err"; echo "tar : code $? ; $(wc -l < "$B/tar.err") ligne(s) d'erreur"
attendu "fichier deb extrait" "$(find "$B/oci" -maxdepth 1 -type f -name '*.deb' -printf '%f\n' | paste -sd,)" "$DEBF"
attendu "fichier deb : sha256 (construction-go-4-pipeline.log)" "$(sha256sum < "$B/oci/$DEBF" | cut -c1-64)" "$DEB_SHA"
dpkg-deb -x "$B/oci/$DEBF" "$B/racine"; X=$B/racine/usr/bin/sample-app
echo "binaire : /usr/bin/sample-app ; $(stat -c %s "$X") octets"
attendu "binaire : sha256 (A5 de deb-go-4-analyse.log)" "$(sha256sum < "$X" | cut -c1-64)" "$BIN_SHA"
file -b "$X" | cut -c1-160
echo "## 3. modules liés (go version -m)"
"$GO" version -m "$X" | sed 's/^/  /'
attendu "Go du binaire" "$("$GO" version "$X" | awk '{print $2}')" go1.26.11
attendu "GOOS du binaire" "$("$GO" version -m "$X" | awk '$1 == "build" && $2 ~ /^GOOS=/ {sub("GOOS=", "", $2); print $2}')" linux
attendu "module chi lié" "$("$GO" version -m "$X" | awk '$1 == "dep" {print $2 "@" $3}' | grep -c '^github.com/go-chi/chi/v5@v5.2.3$')" 1
attendu "modules dep liés (chi seul)" "$("$GO" version -m "$X" | awk '$1 == "dep" {print $2}' | paste -sd,)" github.com/go-chi/chi/v5
echo "## 4. noms de fonctions (pclntab, par strings)"
strings -n 6 "$X" | grep -E '^(github\.com/go-chi/|net/http\.|main\.)' | sort -u > "$B/noms"
echo "noms retenus : $(wc -l < "$B/noms") ; dont chi : $(compte '^github.com/go-chi/')"
echo "### témoins (doivent être présents : le code de main.go)"
attendu "chi : (*Mux).ServeHTTP" "$(compte '^github.com/go-chi/chi/v5\.(\*Mux)\.ServeHTTP$')" 1
attendu "chi : (*Mux).routeHTTP" "$(compte '^github.com/go-chi/chi/v5\.(\*Mux)\.routeHTTP$')" 1
attendu "net/http : (*Server).Serve" "$(compte '^net/http\.(\*Server)\.Serve$')" 1
echo "### paquets de chi liés"
grep -v '\.go$' "$B/noms" | sed -n 's#^\(github.com/go-chi/chi/v5[^.(]*\)[.(].*#\1#p' | sort | uniq -c | sed 's/^/  /'
attendu "paquets de chi liés = le seul paquet racine (chemins de fichiers .go exclus)" "$(grep -v '\.go$' "$B/noms" | sed -n 's#^\(github.com/go-chi/[^.(]*\)[.(].*#\1#p' | sort -u | paste -sd,)" github.com/go-chi/chi/v5
attendu "aucune fonction du paquet chi/v5/middleware liée" "$(compte '^github.com/go-chi/chi/v5/middleware')" 0
echo "### fichiers sources de chi cités par le binaire (forme relevée, avec ou sans « @version »)"
strings -n 6 "$X" | grep -oE 'github\.com/go-chi/chi/v5(@v[^/ ]*)?/[^ ]*\.go' | sort -u > "$B/fichiers"; sed 's/^/  /' "$B/fichiers"
echo "formes : $(sed -E 's#^github\.com/go-chi/chi/v5(@v[^/]*)?/.*#v5\1/#' "$B/fichiers" | sort | uniq -c | paste -sd' ')"
attendu "témoin positif de cette forme : mux.go cité" "$(grep -c '/mux\.go$' "$B/fichiers")" 1
attendu "fichiers sources de chi : les 7 du binaire de f5e6bcb0" "$(sed 's#.*/##' "$B/fichiers" | sort | paste -sd,)" chain.go,chi.go,context.go,mux.go,path_value.go,pattern.go,tree.go
attendu "chemins de fichiers sources sous middleware/ (les deux formes)" "$(grep -cE 'chi/v5(@v[^/ ]*)?/middleware/' "$B/fichiers" || true)" 0
strings -n 4 "$X" > "$B/chaines"
attendu "chemins sous chi/v5…/middleware/ (toutes les chaînes, les deux formes)" "$(grep -cE 'chi/v5(@v[^/ ]*)?/middleware' "$B/chaines" || true)" 0
attendu "nom qualifié « middleware. » (toutes les chaînes)" "$(grep -c 'middleware\.' "$B/chaines" || true)" 0
attendu "« middleware » hors de « [Mm]iddlewares » (toutes les chaînes)" "$(sed 's/[Mm]iddlewares//g' "$B/chaines" | grep -ci 'middleware' || true)" 0
grep -i 'middleware' "$B/chaines" | cut -c1-200 | sed 's/^/  chaîne : /'
for m in RealIP ClientIPFromXFF GetClientIP RedirectSlashes; do
  attendu "$m (toutes les chaînes)" "$(grep -c "$m" "$B/chaines" || true)" 0
done
attendu "« realip » ou « strip.go » dans toutes les chaînes" "$(grep -ciE 'realip|/strip\.go' "$B/chaines" || true)" 0
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
find "$B" -delete
cat "$J"
