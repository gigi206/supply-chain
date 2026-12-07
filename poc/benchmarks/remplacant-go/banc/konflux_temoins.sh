#!/usr/bin/env bash
# Témoins de la CLI hermeto de closure, conduite par konflux-build-cli : chaque cas doit faire échouer prefetch-dependencies
# (code non nul) sans laisser de bom.json ni de .build-config.json utilisables.
#   proxy-identifiant : HERMETO_GOMOD__PROXY_URL et __PROXY_LOGIN posés (le mandataire est honoré depuis le 04/12/2026 ; depuis
#              le chapitre npm, 07/12/2026, un login sans mot de passe est refusé comme chez Hermeto, « Proxy password must
#              be set », et les identifiants d'un type demandé autre que npm restent refusés) ;
#   x-uv     : type x-uv (closure n'écrit aucun réglage uv) ;
#   cle      : clé inconnue dans l'entrée ;
#   rpm-alt  : un rpm du cache altéré (le cache n'est pas cru : refus au contrôle du verrou) ;
#   npm-injecte : package-lock.json de setup-node aux resolved réécrits en file:///cachi2/output/deps/npm/… (comme après
#              inject-files ; décision du propriétaire « Oui, corrige-le », 04/12/2026) : chemin hors des sources, refus
#              (avant : code 0, 475 composants, 0 fichier vérifié).
# Usage : bash konflux_temoins.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
O=$HOME/.cache/supply-chain-poc/outils
KBC=$O/konflux-build-cli/bin/konflux-build-cli
RC=$HOME/.cache/supply-chain-argo-l3/remplacant-go/rpm
mkdir -p "$W/bin"; ln -s "$H/hermeto" "$W/bin/hermeto"
python3 -I - "$RC/cache" "$W/cache-alt" <<'EOF'
import pathlib, shutil, sys
c = pathlib.Path(sys.argv[2]); shutil.copytree(sys.argv[1], c, symlinks=True)
p = next(p for p in sorted(c.rglob("*")) if p.name == "make-4.3-8.el9.x86_64.rpm")
b = bytearray(p.read_bytes()); b[len(b) // 2] ^= 1; p.unlink(); p.write_bytes(bytes(b))
EOF
lancer() {  # $1 nom, $2 entrée, $3 source, $4 variables en plus
  local d=$W/$1; mkdir -p "$d/maison"; cp -r "$3" "$d/source"
  env -i HOME="$d/maison" PATH="$W/bin:/usr/bin:/bin" $4 KBC_LOG_LEVEL=info KBC_PD_INPUT="$2" KBC_PD_SOURCE_DIR="$d/source" \
    KBC_PD_OUTPUT_DIR="$d/cachi2/output" KBC_PD_SBOM_FORMAT=spdx KBC_PD_MODE=strict KBC_PD_OUTPUT_DIR_MOUNT_POINT=/cachi2/output \
    KBC_PD_ENV_FILES="$d/cachi2/prefetch.env" KBC_PD_ENABLE_PACKAGE_REGISTRY_PROXY=false "$KBC" prefetch-dependencies > "$d/kbc.log" 2>&1
  local r=$?
  local laisse=""; [ -e "$d/cachi2/output/bom.json" ] && laisse="$laisse bom.json"; [ -e "$d/cachi2/output/.build-config.json" ] && laisse="$laisse .build-config.json"
  local raison; raison=$(grep -o 'Error: [^"]*' "$d/kbc.log" | head -1 | cut -c1-150)
  if [ $r != 0 ] && [ -z "$laisse" ]; then echo "OK $1 : code $r ; $raison"; else echo "KO $1 : code $r ; laissé :$laisse ; $raison"; fi
}
SA=$(git rev-parse --show-toplevel)/poc/sample-app
lancer proxy-identifiant '[{"type": "gomod"}]' "$SA" "HERMETO_GOMOD__PROXY_URL=https://proxy.example.org/ HERMETO_GOMOD__PROXY_LOGIN=u"
lancer x-uv '[{"type": "x-uv"}]' "$SA" ""
lancer cle '[{"type": "gomod", "allow_binary": true}]' "$SA" ""
printf 'closure:\n  hosts:\n  - dl.rockylinux.org\n' > "$W/config.yaml"
lancer rpm-alt '[{"type": "rpm"}]' "$RC/src" "CLOSURE_CACHE=$W/cache-alt KBC_PD_CONFIG_FILE=$W/config.yaml"
cp -r "$HOME/.cache/supply-chain-argo-l3/fermetures/reel/npm-setup-node/depot" "$W/src-npm-injecte"
python3 -I - "$W/src-npm-injecte/package-lock.json" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p).read()
t, n = re.subn(r'"resolved": "https://registry\.npmjs\.org/(?:[^"]*/)?-/([^"/]+)"', r'"resolved": "file:///cachi2/output/deps/npm/\1"', t)
assert n > 400, n
open(p, "w").write(t)
PY
lancer npm-injecte '[{"type": "npm"}]' "$W/src-npm-injecte" ""
