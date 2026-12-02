#!/usr/bin/env bash
# Bornes restantes, dixième passe (02/12/2026) : lectures avant le cadrage, sans réseau ni construction. Seules des
# évaluations Nix (dérivations de peirates, déjà en cache local) et des lectures de fichiers.
#   L1 : buildGoModule : FOD des modules (héritage du crochet preBuild et de env, attributs structurés), GOFLAGS,
#        consommateur, vendorHash = null ;
#   L2 : peirates : recette, environnement de sa FOD des modules, présence locale de sa source et de ses modules ;
#   L3 : go 1.27.4 : go mod download et un -mod posé dans GOFLAGS ;
#   L4 : go get : portée des contrôles de retraits et de dépréciations, cache commun de la dernière version ; statut
#        direct ou indirect, au go.mod d'origine, des quatre modules consultés par GG ;
#   L5 : base de sommes : useSumDB, proxys interrogés pour /sumdb/…/supported, GONOPROXY et GONOSUMDB, vérification ;
#   L6 : prefetch-npm-deps : archive à adresse https (hors git hébergé), mise au cache sous l'intégrité du verrou,
#        packuments en échec ;
#   L7 : verrou SA du corpus : entrée npm-without-deps, et ce qu'en a vu la neuvième passe (journal de NA0, hors de git) ;
#   L8 : proxy-mitm.py, choix du membre altéré en mode gzip.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
SRCN=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
M=$S/pkgs/build-support/go/module.nix
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "L1 : buildGoModule (module.nix)"
num "$M" 76 82
num "$M" 102 126
num "$M" 136 175
num "$M" 240 250
num "$M" 258 288

h "L2 : peirates"
num "$S/pkgs/by-name/pe/peirates/package.nix" 7 28
PD=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.drvPath" 2> /dev/null)
GM=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.goModules.drvPath" 2> /dev/null)
echo "  dérivation $(echo "$PD" | court) ; FOD des modules $(echo "$GM" | court)"
nix derivation show "$GM" 2> /dev/null | jq -r '.derivations | to_entries[0].value as $v | ($v.structuredAttrs // $v.env) as $a |
  "  FOD : empreinte \($v.outputs.out.hash // $a.outputHash) ; attributs structurés \($v.structuredAttrs != null) ; GOFLAGS « \($a.env.GOFLAGS // $a.GOFLAGS // "absente") » ; GOSUMDB « \($a.env.GOSUMDB // $a.GOSUMDB // "absente") » ; GONOSUMDB « \($a.env.GONOSUMDB // $a.GONOSUMDB // "absente") » ; GOPRIVATE « \($a.env.GOPRIVATE // $a.GOPRIVATE // "absente") » ; impureEnvVars : \(($a.impureEnvVars // []) | map(select(test("GO"))) | join(" "))\n  FOD : preBuild « \(($a.preBuild // "") | gsub("\n"; " | ")) »"'
for a in src goModules; do
  p=$(nix eval --raw "$NP#legacyPackages.x86_64-linux.peirates.$a.outPath" 2> /dev/null)
  echo "  $a $(echo "$p" | court) : $([ -e "$p" ] && echo présente || echo absente) localement"
done

h "L3 : go mod download et -mod dans GOFLAGS"
num "$G/modcmd/download.go" 85 92
num "$G/base/flag.go" 69 79
num "$G/base/goflags.go" 100 122

h "L4 : go get, retraits et dépréciations"
num "$G/modget/get.go" 1726 1770
num "$G/modload/modfile.go" 828 832
num "$G/modload/modfile.go" 855 856
echo "  statut au go.mod d'origine ($(echo "$SRCN" | court)) :"
for m in cloud.google.com/go/auth github.com/googleapis/enterprise-certificate-proxy google.golang.org/api google.golang.org/genproto/googleapis/rpc cloud.google.com/go/auth/oauth2adapt; do
  l=$(grep -E "^\s*$m v" "$SRCN/go.mod" | head -1 | sed 's/^\s*//')
  echo "    $m : ${l:-ABSENT du go.mod} ; $(echo "$l" | grep -q '// indirect' && echo indirect || { [ -n "$l" ] && echo direct || echo -; })"
done

h "L5 : base de sommes"
num "$G/modfetch/sumdb.go" 35 66
num "$G/modfetch/sumdb.go" 176 226
num "$G/cfg/cfg.go" 480 484
num "$G/../alldocs.go" 3338 3346
num "$G/modfetch/fetch.go" 884 895
num "$G/modfetch/fetch.go" 968 982

h "L6 : prefetch-npm-deps, archive à adresse https"
num "$PN/parse/mod.rs" 127 187
num "$PN/parse/mod.rs" 220 223
num "$PN/cacache.rs" 62 101
num "$PN/main.rs" 450 468
num "$PN/main.rs" 186 192

h "L7 : verrou SA, entrée npm-without-deps"
LA=$W/n-npm-fetch10/src-sa/package-lock.json
echo "  verrou SA de la neuvième passe présent : $([ -f "$LA" ] && echo oui || echo NON)"
jq -c '.packages["node_modules/npm-without-deps"] | {version, resolved, integrite: ((.integrity // "absente") | .[0:13]), cles: keys}' "$LA"
echo "  hôtes des resolved du verrou (schéma et hôte, sinon la valeur), et nombre :"
jq -r '.packages | to_entries[] | select(.key != "") | (.value.resolved // "SANS")' "$LA" | sed -E 's|^([a-z+]+://[^/]+).*|\1|' | sort | uniq -c | sed 's/^/    /'
J9=$W/n-npm-fetch10/sorties/mitm-na0.log
echo "  journal du proxy de NA0 (neuvième passe), lignes de l'archive de npm-without-deps, empreintes retirées :"
grep -E 'integration-tests' "$J9" | cut -d' ' -f2- | sed 's/ sha1 .*//' | sed 's/^/    | /'

# (note du 02/12/2026, après la relecture indépendante : la plage 186 à 196 a été lue à 10:08, avant l'ajout de
#  MITM_SUFFIXE ; depuis, alterer_gzip est aux l. 190 à 200, lues par n-bornes11-lecture2-1, P13. La plage est laissée
#  telle quelle, le journal n-bornes11-lecture-1 en dépend)
h "L8 : proxy-mitm.py, membre altéré en mode gzip"
num "$D/proxy-mitm.py" 186 196
h "fin"
