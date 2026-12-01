#!/usr/bin/env bash
# Témoin négatif de gomod (GP1, GP2, GN1, GN2), oublié par le côte à côte des huit types (case « non lancé (N) »).
# Montage de X3' (test2-temoins/test2-temoin2-sbom.sh) : copie neuve de la source de Nix, .git du clone de ~/test2 copié
# (lecture seule), -mod=mod, GOSUMDB=off, GOTOOLCHAIN=local, caches neufs, HOME privé, GOENV=off, réseau coupé (unshare -rn).
# Seule change la source des modules : GP = sortie proxyVendor de Nix ; GN1 = dossier vide ; GN2 = GOPROXY par défaut de Go.
# Aucune installation : outils déjà dans le store. Les caches extraits sont effacés à la fin, après comptage.
source "$(dirname "$0")/commun.sh"
T2=/home/gigi/test2
B=$W/gomod-negatif; O=$B/sorties
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
CDX=/nix/store/q5kc9j252n3h01rcdz66s8z9sk6fkqpk-cyclonedx-gomod-1.12.0/bin/cyclonedx-gomod
GOB=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin
M=$(cat "$HOME/.cache/supply-chain-argo-l3/test2-temoin/sorties/pv-goModules.txt")
REF=$T2/sbom-pipeline/out/app.cdx.json
VIDE=$B/proxy-vide

effacer() { [ -e "$1" ] && chmod -R u+w "$1" 2> /dev/null; rm -rf "$1"; }

h "début ; outils et entrées"
for p in "$SRC" "$CDX" "$GOB/go" "$M" "$REF" "$T2/traefik/.git"; do
  [ -e "$p" ] && echo "  présent : $p" || { echo "  ABSENT : $p"; exit 1; }
done
echo "  cyclonedx-gomod sha256 : $(sha256sum "$CDX" | cut -c1-16)… ; $("$GOB/go" version)"
echo "  référence (SBOM app du propriétaire) sha256 : $(sha256sum "$REF" | cut -c1-16)…"
unshare -rn true 2> /dev/null || { echo "  unshare -rn indisponible : arrêt"; exit 1; }
echo "  réseau coupé par unshare -rn : disponible"
mkdir -p "$O"; effacer "$VIDE"; mkdir -p "$VIDE"

lancer() { # nom proxy(file://… | defaut) -> une ligne de go env, puis app ; tout sous unshare -rn
  local n=$1 px=$2 C=$B/$1
  effacer "$C"; mkdir -p "$C/home" "$C/gomodcache" "$C/gopath" "$C/gocache"
  cp -r --preserve=mode "$SRC" "$C/src"; chmod -R u+w "$C/src"; cp -a "$T2/traefik/.git" "$C/src/.git"
  local pxa=(GOPROXY="$px"); [ "$px" = defaut ] && pxa=()
  e() {
    env -u GOROOT -u GOFLAGS -u GOPROXY -u GONOPROXY -u GOPRIVATE HOME="$C/home" GOENV=off PATH="$GOB:/usr/bin:/bin" \
      GOFLAGS=-mod=mod "${pxa[@]}" GOSUMDB=off GOTOOLCHAIN=local GOWORK=off GOTELEMETRY=off \
      GOMODCACHE="$C/gomodcache" GOPATH="$C/gopath" GOCACHE="$C/gocache" CGO_ENABLED=0 GOOS=linux GOARCH=amd64 \
      unshare -rn "$@"
  }
  echo "  HEAD de la copie : $(git -C "$C/src" rev-parse HEAD) ; suivis modifiés : $(git -C "$C/src" status --porcelain --untracked-files=no | wc -l)"
  echo "  cache de modules avant : $(find "$C/gomodcache" -type f | wc -l) fichier(s) ; GOPROXY effectif : $(e "$GOB/go" env GOPROXY)"
  rm -f "$O/$n.cdx.json"
  e "$CDX" app -json -output "$O/$n.cdx.json" -output-version 1.6 -main cmd/traefik \
    -packages -std -licenses -assert-licenses "$C/src" > "$O/$n.log" 2>&1
  local code=$?
  echo "  code app : $code ; SBOM écrit : $([ -s "$O/$n.cdx.json" ] && echo oui || echo non)"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$n.log" | grep -v -i -E 'git repository|no licenses detected' | tail -4 | cut -c1-300 | sed 's/^/    | /'
  echo "  lignes du journal : $(wc -l < "$O/$n.log") ; « no licenses detected » : $(grep -c 'no licenses detected' "$O/$n.log")"
  [ -s "$O/$n.cdx.json" ] && echo "  $(stats "$O/$n.cdx.json")"
  echo "  cache de modules après : $(find "$C/gomodcache" -name '*.zip' | wc -l) .zip, $(find "$C/gomodcache" -name '*.mod' | wc -l) .mod, $(du -sh "$C/gomodcache" | cut -f1)"
  echo "  go.mod et go.sum de la copie inchangés : $(cmp -s "$C/src/go.mod" "$SRC/go.mod" && echo go.mod-oui || echo go.mod-NON) $(cmp -s "$C/src/go.sum" "$SRC/go.sum" && echo go.sum-oui || echo go.sum-NON)"
  effacer "$C"
  echo "  dossier de travail effacé : $([ -e "$C" ] && echo NON || echo oui)"
}

cle() { jq -r '.components[] | "\(.name)@\(.version)\t\((.hashes // []) | map(.content) | join(","))\t\((.licenses // []) | map(.license.id // .license.name // .expression) | join(","))"' "$1" | sort; }
aretes() { jq -r '.dependencies[] | .ref as $r | (.dependsOn // [])[] | "\($r) \(.)"' "$1" | sed -E 's/\?[^ ]*//g' | sort; }

h "GP : contrôle positif, GOPROXY=file:// sur la sortie proxyVendor de Nix"
lancer gp "file://$M"
if [ -s "$O/gp.cdx.json" ]; then
  cle "$REF" > "$O/cle-ref.tsv"; cle "$O/gp.cdx.json" > "$O/cle-gp.tsv"
  echo "  référence : $(stats "$REF")"
  echo "  lignes nom@version+empreinte+licence identiques : $(comm -12 "$O/cle-ref.tsv" "$O/cle-gp.tsv" | wc -l) sur $(wc -l < "$O/cle-ref.tsv") (référence) et $(wc -l < "$O/cle-gp.tsv") (GP)"
  aretes "$REF" > "$O/aretes-ref.txt"; aretes "$O/gp.cdx.json" > "$O/aretes-gp.txt"
  echo "  arêtes identiques : $(comm -12 "$O/aretes-ref.txt" "$O/aretes-gp.txt" | wc -l) ; référence seule : $(comm -23 "$O/aretes-ref.txt" "$O/aretes-gp.txt" | wc -l) ; GP seul : $(comm -13 "$O/aretes-ref.txt" "$O/aretes-gp.txt" | wc -l)"
fi

h "GN1 : négatif, GOPROXY=file:// sur un dossier vide ($(find "$VIDE" -type f | wc -l) fichier)"
lancer gn1 "file://$VIDE"

h "GN2 : négatif, GOPROXY par défaut de Go, réseau coupé"
lancer gn2 defaut

effacer "$VIDE"
h "fin ; restent dans $O : $(ls "$O" | wc -l) fichiers"
