#!/usr/bin/env bash
# Bornes restantes, onzième passe (02/12/2026) : lectures avant le cadrage, sans réseau ni construction. Seules des
# évaluations Nix, des lectures de fichiers et les deux bancs hors réseau du proxy à terminaison TLS.
#   L1 : buildGoModule : FOD des modules (crochet, env, variables impures, dossier vendor/ refusé, installation),
#        GOFLAGS, consommateur en proxyVendor et en mode vendor ;
#   L2 : go 1.27.4 : mode vendor par défaut quand un dossier vendor/ existe ; drapeau -x de go mod download ; lignes
#        « # get » ;
#   L3 : base de sommes : sonde /sumdb/<nom>/supported sur chaque proxy, puis accès direct ; vérification d'un module
#        absent de go.sum ;
#   L4 : peirates : recette, FOD des modules (nom, empreinte, env, variables impures), présence locale ;
#   L5 : prefetch-npm-deps : entrée git hébergée, extraction puis archive refaite ;
#   L6 : bancs hors réseau de proxy-mitm.py : formes MITM_FORME et MITM_OCTET, mode gzip sans elles ;
#   L7 : fetchzip : empreinte récursive, dossier racine unique ;
#   L8 : état des entrées gardées, ports et place libre.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
SRCN=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
WEBUI=/nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
M=$S/pkgs/build-support/go/module.nix
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présent || echo absent), valide"; else echo "$([ -e "$1" ] && echo présent || echo absent), invalide"; fi; }

h "L1 : buildGoModule (module.nix)"
num "$M" 100 126
num "$M" 136 166
num "$M" 172 186
num "$M" 202 205
num "$M" 240 250
num "$M" 258 284

h "L2 : go, mode vendor par défaut, -x"
num "$G/modload/init.go" 1598 1656
echo "  directive go du go.mod de la source d'origine ($(echo "$SRCN" | court)) : $(grep -m1 '^go ' "$SRCN/go.mod")"
num "$G/modcmd/download.go" 85 92
num "$G/web/http.go" 108 113
num "$G/web/http.go" 252 256

h "L3 : base de sommes"
num "$G/modfetch/sumdb.go" 55 70
num "$G/modfetch/sumdb.go" 176 226
num "$G/modfetch/fetch.go" 863 898

h "L4 : peirates"
num "$S/pkgs/by-name/pe/peirates/package.nix" 7 28
GM=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.goModules.drvPath" 2> /dev/null)
echo "  FOD des modules : $(echo "$GM" | court)"
nix derivation show "$GM" 2> /dev/null | jq -r '.derivations | to_entries[0].value as $v | $v.structuredAttrs as $a |
  "  nom \($v.name) ; empreinte \($v.outputs.out.hash // $a.outputHash) (mode \($a.outputHashMode)) ; attributs structurés \($a != null)\n  clés de env : \(($a.env // {}) | keys | join(" "))\n  env.GOFLAGS « \($a.env.GOFLAGS // "absente") » ; GOSUMDB « \($a.env.GOSUMDB // $a.GOSUMDB // "absente") » ; GOPROXY « \($a.env.GOPROXY // $a.GOPROXY // "absente") » ; HTTPS_PROXY « \($a.env.HTTPS_PROXY // "absente") »\n  impureEnvVars : \(($a.impureEnvVars // []) | join(" "))\n  preBuild « \(($a.preBuild // "") | gsub("\n"; " | ")) »"'
for a in src goModules; do
  p=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.$a.outPath" 2> /dev/null)
  echo "  $a $(echo "$p" | court) : $(etat "$p")"
done

h "L5 : prefetch-npm-deps, entrée git hébergée"
num "$PN/parse/mod.rs" 136 170
num "$PN/parse/mod.rs" 189 216

h "L6 : bancs hors réseau de proxy-mitm.py"
B=$W/n-bornes12-lecture; chmod -R u+w "$B" 2> /dev/null; rm -rf "$B"; mkdir -p "$B"
echo "  tar du poste : $(tar --version | head -1) ; gzip du poste : $(gzip --version | head -1) ; $(python3 --version)"
echo "  formes (proxy-mitm-essai-formes.py) :"
python3 -I "$D/proxy-mitm-essai-formes.py" "$D/proxy-mitm.py" "$B" 2>&1 | sed 's/^/  /'
echo "  mode gzip sans MITM_FORME (proxy-mitm-essai-gzip.py, corrigé) :"
python3 -I "$D/proxy-mitm-essai-gzip.py" "$D/proxy-mitm.py" 2>&1 | sed 's/^/  /'
rm -rf "$B"; echo "  dossier de travail effacé : $([ -e "$B" ] && echo NON || echo oui)"

h "L7 : fetchzip"
num "$S/pkgs/build-support/fetchzip/default.nix" 60 120

h "L8 : état"
for p in "$ANCIEN" "$SRCN" "$WEBUI"; do echo "  $(echo "$p" | court) : $(etat "$p")"; done
for p in 18477 18478 18479 18480; do echo "  port $p à l'écoute : $(ss -ltn | grep -c ":$p ")"; done
df -h /nix/store "$HOME/.cache" | sed 's/^/  /'
h "fin"
