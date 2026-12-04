#!/usr/bin/env bash
# Banc du mandataire de registres (HERMETO_*__PROXY_URL ; décisions du propriétaire « Les honorer », puis « Oui, le
# mandataire », 04/12/2026 ; cadrage-mandataire.md, prédictions X1 à X8). Conduit par konflux-build-cli avec la configuration de
# plateforme en fichier INI (PLATFORM_CONFIG_FILE, section artifact-registry, les sept URL), mandataire de banc à la disposition
# Nexus (mandataire_banc.py, TLS d'une autorité de banc). Projets : gomod (yq), npm (setup-node), pnpm (ni), yarn 4 (traefik
# webui, complément posé), bundler (propshaft : son Gemfile.lock a des sommes, celui de kamal n'en a pas).
#   base    : sans mandataire (paramètre false), réseau ;
#   remplir : avec mandataire, mandataire en mode amont (réseau) ;
#   mesure  : avec mandataire, sous unshare -rn, mandataire en mode copie (aucun autre hôte joignable, pas de CLOSURE_CACHE) ;
#   X1 base = mesure hors marque ; X2 requêtes servies ; X6 aucune URL du mandataire dans ce que lit la construction ;
#   X3 marques de Hermeto 0.64.0 sur le même mandataire (npm, pnpm, bundler, gomod), CycloneDX, et SPDX pour pnpm ;
#   X4 les sept URL sans celle de gomod : yq inchangé ; les sept URL, generic (generic_e2e de Hermeto) : inchangé ;
#   X8 plateforme sans autorisation, paramètre false : aucune variable ;
#   X5 témoins (façade seule) : archive altérée, redirection hors préfixe, identifiant, URL à identifiants, http, liste gomod,
#      pip et cargo avec leur mandataire, URL du mandataire écrite dans les sources (package-lock), et pas de repli : le
#      mandataire répond 404, réseau ouvert ; X7 mobster sur les SBOM marqués (CycloneDX et SPDX).
# Usage : bash konflux_mandataire.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
O=$HOME/.cache/supply-chain-poc/outils
KBC=$O/konflux-build-cli/bin/konflux-build-cli
HM=$O/hermeto/bin/hermeto
MOB=$O/mobster/venv/bin/python
SYFT=$HOME/.local/share/mise/installs/aqua-anchore-syft/1.38.0/syft
CP=$O/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
GO=$HOME/.local/share/mise/installs/go/1.24.7/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
PORT=18443; M=https://127.0.0.1:$PORT/repository
mkdir -p "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"
bash "$BANC/ac_banc.sh" "$W/tls"
# Hermeto ne passe à Go que PATH et HOME : une cale « go » pose l'autorité du banc (Go garde aussi ses dossiers système)
mkdir -p "$W/cale-go"; printf '#!/bin/sh\nSSL_CERT_FILE=%s exec %s "$@"\n' "$W/tls/ac.pem" "$GO/go" > "$W/cale-go/go"; chmod +x "$W/cale-go/go"
export W KBC CP NODE BANC PORT

plateforme() {  # $1 fichier, $2 « oui » pour allow-package-registry-proxy=true, $3 « sans-go » pour omettre gomod
  { echo "[artifact-registry]"; [ "$2" = oui ] && echo "allow-package-registry-proxy=true"
    echo "package-registry-proxy-bundler-url=$M/rubygems-proxy/"; echo "package-registry-proxy-cargo-url=$M/cargo-proxy/"
    [ "${3:-}" = sans-go ] || echo "package-registry-proxy-gomod-url=$M/go-proxy/"
    echo "package-registry-proxy-npm-url=$M/npm-proxy/"; echo "package-registry-proxy-pip-url=$M/pypi-proxy/simple/"
    echo "package-registry-proxy-pnpm-url=$M/npm-proxy/"; echo "package-registry-proxy-yarn-url=$M/npm-proxy/"; } > "$1"
}
plateforme "$W/plateforme.ini" oui; plateforme "$W/plateforme-sans-go.ini" oui sans-go; plateforme "$W/plateforme-interdite.ini" non

source_de() {  # $1 nom, $2 destination (un dépôt git : les purls de la racine en dépendent, chez Hermeto)
  case $1 in
    gomod) cp -r "$F/go-yq/depot" "$2" ;;
    npm) cp -r "$F/npm-setup-node/depot" "$2" ;;
    pnpm) cp -r "$F/pnpm-ni/depot" "$2" ;;
    yarn) cp -r "$F/yarn-traefik/depot" "$2"; cp "$F/yarn-traefik/complement.json" "$2/webui/closure-supplement.json" ;;
    bundler) cp -r "$F/ruby/propshaft/src" "$2"; (cd "$2" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z \
      GIT_COMMITTER_DATE=2026-12-01T00:00:00Z git -c user.name=banc -c user.email=banc@example.org commit -q -m propshaft \
      && git clone -q --bare . "$2.origin.git" && git remote add origin "file://$2.origin.git") ;;  # Hermeto exige un « origin »
  esac
}
entree_de() { case $1 in yarn) echo '{"type": "yarn", "path": "webui"}' ;; *) echo "{\"type\": \"$1\"}" ;; esac; }

# konflux-build-cli prefetch-dependencies : $1 dossier, $2 entrée, $3 format, $4 INI ou "", $5 paramètre, $6 « ac » : seule
# l'autorité du banc est crue
kbc() {
  local d=$1; mkdir -p "$d/maison"
  env -i HOME="$d/maison" PATH="$W/bin:$CP/bin:$NODE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 \
    ${6:+SSL_CERT_FILE=$W/tls/ac.pem} SOURCE_DATE_EPOCH=1764547200 ${4:+PLATFORM_CONFIG_FILE=$4} KBC_LOG_LEVEL=info \
    KBC_PD_INPUT="$2" KBC_PD_SOURCE_DIR="$d/source" KBC_PD_OUTPUT_DIR="$d/cachi2/output" KBC_PD_SBOM_FORMAT="$3" KBC_PD_MODE=strict \
    KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output KBC_PD_ENV_FILES="$d/cachi2/prefetch.env $d/cachi2/prefetch-env.json" \
    KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY="$5" "$KBC" prefetch-dependencies > "$d/kbc.log" 2>&1
}
export -f kbc
mandataire() {  # $1 mode, $2 journal, puis options ; en arrière-plan, numéro dans $W/mandataire.pid
  python3 -I "$BANC/mandataire_banc.py" "$PORT" "$W/copie" "$2" "$W/tls/srv.pem" "$W/tls/srv.key" "$1" "${@:3}" > /dev/null 2>&1 &
  echo $! > "$W/mandataire.pid"; sleep 1
}
arreter() { kill "$(cat "$W/mandataire.pid")" 2>/dev/null; wait "$(cat "$W/mandataire.pid")" 2>/dev/null; }
# sous unshare -rn : $1 journal, $2 options du mandataire (copie), $3 commande
isole() {
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $W/copie $1 $W/tls/srv.pem $W/tls/srv.key copie $2 > /dev/null 2>&1 &
    sleep 1; $3; r=\$?; kill %1; exit \$r"
}
proxy_ligne() { grep -o 'registry proxy for [^"]*' "$1" | head -1 | cut -c1-120; }

for n in gomod npm pnpm yarn bundler; do
  e=$(entree_de "$n")
  for cas in base remplir mesure; do mkdir -p "$W/$n-$cas"; source_de "$n" "$W/$n-$cas/source"; done
  kbc "$W/$n-base" "$e" cyclonedx "" false; rb=$?
  mandataire amont "$W/$n-remplir.journal"; kbc "$W/$n-remplir" "$e" cyclonedx "$W/plateforme.ini" true ac; rr=$?; arreter
  isole "$W/$n-mesure.journal" "" "kbc $W/$n-mesure '$e' cyclonedx $W/plateforme.ini true ac"; rm_=$?
  echo "$n : base code $rb ; remplir code $rr ; mesure (unshare -rn) code $rm_ ; $(proxy_ligne "$W/$n-mesure/kbc.log")"
  echo "  X2 requêtes du mandataire (mesure) : $(awk '{print $1}' "$W/$n-mesure.journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ')"
  echo -n "  X1 "; python3 -I "$BANC/mandataire_compare.py" sorties "$W/$n-base/cachi2" "$W/$n-mesure/cachi2"
  echo "  X6 URL du mandataire dans ce que lit la construction : $(grep -rlF "127.0.0.1:$PORT" "$W/$n-mesure/cachi2/prefetch.env" \
    "$W/$n-mesure/cachi2/prefetch-env.json" "$W/$n-mesure/cachi2/output/.build-config.json" "$W/$n-mesure/cachi2/output/closure.json" \
    "$W/$n-mesure/cachi2/output/deps" 2>/dev/null | wc -l) fichier(s)"
done

# X3 : Hermeto 0.64.0 sur le même mandataire (mode amont), mêmes sources
for n in npm pnpm bundler gomod; do
  T=$(echo "$n" | tr a-z A-Z); d=$W/$n-hermeto; mkdir -p "$d/maison"; source_de "$n" "$d/source"
  mandataire amont "$d.journal"
  env -i HOME="$d/maison" PATH="$W/cale-go:/usr/bin:/bin" SSL_CERT_FILE="$W/tls/ac.pem" REQUESTS_CA_BUNDLE="$W/tls/ac.pem" \
    "HERMETO_${T}__PROXY_URL=$M/$( [ $n = bundler ] && echo rubygems || { [ $n = gomod ] && echo go || echo npm; })-proxy/" \
    timeout 1800 "$HM" fetch-deps "$(entree_de $n)" --source "$d/source" --output "$d/output" > "$d.log" 2>&1
  r=$?; arreter
  echo -n "X3 $n : Hermeto code $r ; "
  if [ $r = 0 ]; then python3 -I "$BANC/mandataire_compare.py" marques "$d/output/bom.json" "$W/$n-mesure/cachi2/output/bom.json"
  else grep -m1 '^Error' "$d.log" | cut -c1-160; fi
done
# SPDX (sourceInfo), pnpm
d=$W/pnpm-spdx; mkdir -p "$d"; source_de pnpm "$d/source"
isole "$W/pnpm-spdx.journal" "" "kbc $d '$(entree_de pnpm)' spdx $W/plateforme.ini true ac"; echo -n "X3 pnpm SPDX : closure code $? ; "
dh=$W/pnpm-hermeto-spdx; mkdir -p "$dh/maison"; source_de pnpm "$dh/source"; mandataire amont "$dh.journal"
env -i HOME="$dh/maison" PATH=/usr/bin:/bin SSL_CERT_FILE="$W/tls/ac.pem" REQUESTS_CA_BUNDLE="$W/tls/ac.pem" HERMETO_PNPM__PROXY_URL="$M/npm-proxy/" \
  "$HM" fetch-deps '{"type": "pnpm"}' --source "$dh/source" --output "$dh/output" --sbom-output-type spdx > "$dh.log" 2>&1; echo -n "Hermeto code $? ; "; arreter
python3 -I "$BANC/mandataire_compare.py" marques "$dh/output/bom.json" "$d/cachi2/output/bom.json"

# X4 : les sept URL sauf gomod, yq ; X8 : plateforme sans autorisation, puis paramètre false (réseau direct)
for cas in sans-go:plateforme-sans-go.ini:true interdite:plateforme-interdite.ini:true parametre-false:plateforme.ini:false; do
  IFS=: read -r nom ini param <<< "$cas"; d=$W/gomod-$nom; mkdir -p "$d"; source_de gomod "$d/source"
  kbc "$d" '{"type": "gomod"}' cyclonedx "$W/$ini" "$param"; r=$?
  echo -n "X4/X8 gomod $nom : code $r ; variables passées : $(grep -c 'registry proxy for' "$d/kbc.log") ; "
  grep -o 'Not using package registry proxy because [a-z-]*' "$d/kbc.log" | head -1 | tr '\n' ' '
  python3 -I "$BANC/mandataire_compare.py" sorties "$W/gomod-base/cachi2" "$d/cachi2"
done

# X4 bis : generic, les sept URL posées
G=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios/generic_e2e/in
for cas in base:"":false mandataire:$W/plateforme.ini:true; do
  IFS=: read -r nom ini param <<< "$cas"; d=$W/generic-$nom; mkdir -p "$d"; cp -r "$G" "$d/source"; kbc "$d" '{"type": "generic"}' cyclonedx "$ini" "$param"
  echo "X4 generic $nom : code $? ; variables passées : $(grep -c 'registry proxy for' "$d/kbc.log")"
done
echo -n "X4 generic : "; python3 -I "$BANC/mandataire_compare.py" sorties "$W/generic-base/cachi2" "$W/generic-mandataire/cachi2"

# X5 : témoins par la façade seule, sous unshare -rn sauf les refus de réglage
temoin() {  # $1 nom, $2 options du mandataire, $3 variables, $4 entrée, $5 source
  local d=$W/temoin-$1; mkdir -p "$d/maison"; cp -r "$5" "$d/source"
  isole "$d.journal" "$2" "env -i HOME=$d/maison PATH=/usr/bin:/bin SSL_CERT_FILE=$W/tls/ac.pem $3 $W/bin/hermeto fetch-deps '$4' --source $d/source --output $d/output > $d.log 2>&1"
  local r=$?
  local raison; raison=$(grep -m1 -oE '(ERROR|Error:) .*' "$d.log" | cut -c1-150)
  if [ $r != 0 ] && [ ! -e "$d/output/bom.json" ]; then echo "X5 OK $1 : code $r ; $raison"; else echo "X5 KO $1 : code $r ; bom.json : $([ -e "$d/output/bom.json" ] && echo oui || echo non) ; $raison"; fi
}
PN=$W/pnpm-base/source
temoin altere "--altere /typescript/-/typescript-6.0.3.tgz" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin redirige "--redirige /typescript/-/typescript-6.0.3.tgz" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin identifiant "" "HERMETO_PNPM__PROXY_URL=$M/npm-proxy/ HERMETO_PNPM__PROXY_LOGIN=u" '{"type": "pnpm"}' "$PN"
temoin url-identifiants "" "HERMETO_PNPM__PROXY_URL=https://u:p@127.0.0.1:$PORT/repository/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin http "" "HERMETO_PNPM__PROXY_URL=http://127.0.0.1:$PORT/repository/npm-proxy/" '{"type": "pnpm"}' "$PN"
temoin liste-gomod "" "HERMETO_GOMOD__PROXY_URL=$M/go-proxy/,direct" '{"type": "gomod"}' "$W/gomod-base/source"
temoin pip "" "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" '{"type": "pip"}' "$F/pip-certbot/depot"
temoin cargo "" "HERMETO_CARGO__PROXY_URL=$M/cargo-proxy/" '{"type": "cargo"}' "$F/cargo-fd/depot"
# URL du mandataire écrite dans les sources : le premier « resolved » du registre de package-lock.json pointe sous le préfixe
mkdir -p "$W/npm-source-mandataire"; source_de npm "$W/npm-source-mandataire/s"  # source intacte (inject-files a réécrit celle de la base)
python3 -I - "$W/npm-source-mandataire/s/package-lock.json" "$M/npm-proxy/" <<'PY'
import sys
p, m = sys.argv[1], sys.argv[2]; t = open(p).read(); a = '"resolved": "https://registry.npmjs.org/'
assert a in t; open(p, "w").write(t.replace(a, '"resolved": "' + m, 1))
PY
temoin url-sources "" "HERMETO_NPM__PROXY_URL=$M/npm-proxy/" '{"type": "npm"}' "$W/npm-source-mandataire/s"
# pas de repli : le mandataire répond 404 pour une archive, réseau ouvert (hors unshare) ; refus attendu, aucune requête au registre
d=$W/temoin-sans-repli; mkdir -p "$d/maison"; cp -r "$PN" "$d/source"; mandataire copie "$d.journal" --absent /typescript/-/typescript-6.0.3.tgz
env -i HOME="$d/maison" PATH=/usr/bin:/bin SSL_CERT_FILE="$W/tls/ac.pem" HERMETO_PNPM__PROXY_URL="$M/npm-proxy/" \
  "$W/bin/hermeto" fetch-deps '{"type": "pnpm"}' --source "$d/source" --output "$d/output" > "$d.log" 2>&1; r=$?; arreter
raison=$(grep -m1 -oE '(ERROR|Error:) .*' "$d.log" | cut -c1-150)
if [ $r != 0 ] && [ ! -e "$d/output/bom.json" ] && ! grep -q 'registry.npmjs.org/typescript' "$d.log"; then echo "X5 OK sans-repli (réseau ouvert) : code $r ; 404 servis : $(grep -c '^404' "$d.journal") ; $raison"
else echo "X5 KO sans-repli : code $r ; $raison"; fi
echo "X5 requêtes servies par les témoins altere et redirige : $(cat "$W/temoin-altere.journal" "$W/temoin-redirige.journal" | awk '{print $1}' | sort | uniq -c | tr '\n' ' ' | tr -s ' ')"

# X7 : mobster sur les SBOM marqués (syft sur la source de pnpm)
"$SYFT" scan "dir:$W/pnpm-mesure/source" -o "cyclonedx-json=$W/syft.cdx.json" -o "spdx-json=$W/syft.spdx.json" -q 2> "$W/syft.log"
for x in cdx:pnpm-mesure spdx:pnpm-spdx; do
  IFS=: read -r f dd <<< "$x"
  "$MOB" -m mobster.main generate --output "$W/mobster-$f.json" oci-image --from-syft "$W/syft.$f.json" --from-hermeto "$W/$dd/cachi2/output/bom.json" \
    --image-pullspec example.org/ni:banc --image-digest "sha256:$(printf '%064d' 0)" --arch amd64 > "$W/mobster-$f.log" 2>&1
  echo "X7 mobster $f : code $? ; $(grep -ciE 'error|warning' "$W/mobster-$f.log") lignes error/warning ; marques gardées : $(python3 -I -c 'import sys; t = open(sys.argv[1]).read(); print(t.count("proxy URL") + t.count("\"sourceInfo\""))' "$W/mobster-$f.json")"
done
