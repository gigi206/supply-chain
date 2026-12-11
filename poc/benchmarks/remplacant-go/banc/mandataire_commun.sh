# Partie commune des bancs du mandataire de registres (sourcée par nexus_capture.sh et konflux_mandataire.sh).
# Attend : H (dossier de l'exécutable hermeto), W (dossier de travail neuf), BANC.
O=$HOME/.cache/supply-chain-poc/outils
KBC=$O/konflux-build-cli/bin/konflux-build-cli
HM=$O/hermeto/bin/hermeto
MOB=$O/mobster/venv/bin/python
SYFT=$HOME/.local/share/mise/installs/aqua-anchore-syft/1.38.0/syft
CP=$O/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
GO=$HOME/.local/share/mise/installs/go/1.24.7/bin
GO_FERMETURE=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin  # go de la façade (gomod)
CARGO_FERMETURE=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin  # vrai cargo de la façade (cadrage-cargo-binaire.md)
PNPM_FERMETURE=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0  # vrai pnpm de la façade (cadrage-pnpm-binaire.md)
CARGO=$HOME/.cargo/bin/cargo
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures  # captures du vrai Nexus (hors git, manifeste commité)
# bundler par le vrai gem (cadrage-bundler-binaire.md) : gem lit l'index complet, les specs quick/ et gems/, absents de CAP ;
# captures du vrai Nexus avec index (nexus_gem.sh, manifeste nexus-captures-gem.sha256)
CAPG=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-gem
PORT=18443; M=https://127.0.0.1:$PORT/repository
PROJETS="gomod npm pnpm yarn bundler pip cargo"
mkdir -p "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"
bash "$BANC/ac_banc.sh" "$W/tls"
# Hermeto ne passe à cargo que CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow (mesuré, cadrage-cargo-binaire.md CB-E ; go : N) : des cales posent l'autorité du banc
mkdir -p "$W/cales"
printf '#!/bin/sh\nSSL_CERT_FILE=%s exec %s "$@"\n' "$W/tls/ac.pem" "$GO/go" > "$W/cales/go"
printf '#!/bin/sh\nSSL_CERT_FILE=%s CARGO_HTTP_CAINFO=%s exec %s "$@"\n' "$W/tls/ac.pem" "$W/tls/ac.pem" "$CARGO" > "$W/cales/cargo"
chmod +x "$W/cales/go" "$W/cales/cargo"
export W KBC CP NODE BANC PORT GO_FERMETURE CARGO_FERMETURE PNPM_FERMETURE

plateforme() {  # $1 fichier, $2 « oui » pour allow-package-registry-proxy=true, $3 « sans-go » pour omettre gomod
  { echo "[artifact-registry]"; [ "$2" = oui ] && echo "allow-package-registry-proxy=true"
    echo "package-registry-proxy-bundler-url=$M/rubygems-proxy/"; echo "package-registry-proxy-cargo-url=$M/cargo-proxy/"
    [ "${3:-}" = sans-go ] || echo "package-registry-proxy-gomod-url=$M/go-proxy/"
    echo "package-registry-proxy-npm-url=$M/npm-proxy/"; echo "package-registry-proxy-pip-url=$M/pypi-proxy/simple/"
    echo "package-registry-proxy-pnpm-url=$M/npm-proxy/"; echo "package-registry-proxy-yarn-url=$M/npm-proxy/"; } > "$1"
}
plateforme "$W/plateforme.ini" oui; plateforme "$W/plateforme-sans-go.ini" oui sans-go; plateforme "$W/plateforme-interdite.ini" non

source_de() {  # $1 nom, $2 destination (un dépôt git avec « origin » : les purls de la racine en dépendent, chez Hermeto)
  case $1 in
    gomod) cp -r "$F/go-yq/depot" "$2" ;;
    npm) cp -r "$F/npm-setup-node/depot" "$2" ;;
    pnpm) cp -r "$F/pnpm-ni/depot" "$2" ;;
    yarn) cp -r "$F/yarn-traefik/depot" "$2"; cp "$F/yarn-traefik/complement.json" "$2/webui/closure-supplement.json" ;;
    bundler) cp -r "$F/ruby/propshaft/src" "$2"; (cd "$2" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z \
      GIT_COMMITTER_DATE=2026-12-01T00:00:00Z git -c user.name=banc -c user.email=banc@example.org commit -q -m propshaft \
      && git clone -q --bare . "$2.origin.git" && git remote add origin "file://$2.origin.git") ;;
    pip) cp -r "$F/pip-sigstore/depot" "$2" ;;
    pip-porteur)  # porteur des témoins du client de closure (cadrage-bundler-binaire.md, PP-1) : deux sdists purs, mdurl et pyjwt
      mkdir -p "$2/install"
      awk '/^(mdurl==0\.1\.2|pyjwt==2\.15\.1) /{f=1} f && /^    # via/{f=0; next} f' "$F/pip-sigstore/depot/install/requirements.txt" \
        > "$2/install/requirements.txt"
      (cd "$2" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
        git -c user.name=banc -c user.email=banc@example.org commit -q -m porteur && git remote add origin https://example.org/porteur.git) ;;
    pip-porteur-15)  # porteur du témoin MT-403 du client (cadrage-bundler-binaire.md, rejeu 38) : les 15 sdists purs des captures,
      # plus que les 8 téléchargements lancés à la fois, pour que la garde « denied » ait des demandes à retenir
      mkdir -p "$2/install"
      awk '/^(annotated-types==0\.8\.0|email-validator==2\.4\.0|id==1\.6\.1|idna==3\.20|markdown-it-py==4\.3\.0|mdurl==0\.1\.2|platformdirs==4\.14\.8|pygments==2\.21\.0|pyjwt==2\.15\.1|rich==15\.0\.0|securesystemslib==1\.6\.0|sigstore-models==0\.0\.6|typing-extensions==4\.16\.0|typing-inspection==0\.4\.5|urllib3==2\.8\.0) /{f=1} f && /^    # via/{f=0; next} f' \
        "$F/pip-sigstore/depot/install/requirements.txt" > "$2/install/requirements.txt"
      (cd "$2" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
        git -c user.name=banc -c user.email=banc@example.org commit -q -m porteur && git remote add origin https://example.org/porteur.git) ;;
    cargo) cp -r "$F/cargo-fd/depot" "$2" ;;
  esac
}
entree_de() {
  case $1 in yarn) echo '{"type": "yarn", "path": "webui"}' ;; pip) echo '{"type": "pip", "path": "install"}' ;; *) echo "{\"type\": \"$1\"}" ;; esac
}
depot_de() {  # dépôt Nexus du mandataire d'un type
  case $1 in bundler) echo rubygems-proxy ;; gomod) echo go-proxy ;; pip) echo pypi-proxy/simple ;; cargo) echo cargo-proxy ;; *) echo npm-proxy ;; esac
}

# konflux-build-cli prefetch-dependencies : $1 dossier, $2 entrée, $3 format, $4 INI ou "", $5 paramètre, $6 « ac » : seule
# l'autorité du banc est crue, $7 variables en plus (séparées par des espaces)
kbc() {
  local d=$1; mkdir -p "$d/maison"
  env -i HOME="$d/maison" PATH="$W/bin:$CP/bin:$NODE:$GO_FERMETURE:$CARGO_FERMETURE:$PNPM_FERMETURE:/usr/bin:/bin" COREPACK_HOME="$CP" COREPACK_ENABLE_NETWORK=0 \
    ${6:+SSL_CERT_FILE=$W/tls/ac.pem} SOURCE_DATE_EPOCH=1764547200 ${4:+PLATFORM_CONFIG_FILE=$4} KBC_LOG_LEVEL=info \
    KBC_PD_INPUT="$2" KBC_PD_SOURCE_DIR="$d/source" KBC_PD_OUTPUT_DIR="$d/cachi2/output" KBC_PD_SBOM_FORMAT="$3" KBC_PD_MODE=strict \
    KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output KBC_PD_ENV_FILES="$d/cachi2/prefetch.env $d/cachi2/prefetch-env.json" \
    KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY="$5" ${7:-} "$KBC" prefetch-dependencies > "$d/kbc.log" 2>&1
}
export -f kbc
# mandataire de banc en arrière-plan : $1 dossier de copie, $2 mode, $3 journal, puis options ; numéro dans $W/mandataire.pid
mandataire() {
  python3 -I "$BANC/mandataire_banc.py" "$PORT" "$1" "$3" "$W/tls/srv.pem" "$W/tls/srv.key" "$2" "${@:4}" > /dev/null 2>&1 &
  echo $! > "$W/mandataire.pid"; sleep 1
}
arreter() { kill "$(cat "$W/mandataire.pid")" 2>/dev/null; wait "$(cat "$W/mandataire.pid")" 2>/dev/null; }
proxy_ligne() { grep -o 'registry proxy for [^"]*' "$1" | head -1 | cut -c1-120; }
