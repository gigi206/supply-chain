#!/usr/bin/env bash
# Bornes restantes, neuvième passe (02/12/2026) : lectures avant le cadrage, sans réseau, sans construction ni évaluation.
#   L1 : buildGoModule, ordre entre le crochet preBuild et go build/install chez le consommateur ; peirates ;
#   L2 : go 1.27.4, repli vers direct (TryProxies) et requêtes des candidats d'un paquet (queryPrefixModules) ;
#   L3 : go get, contrôle des retraits et des dépréciations (requêtes de versions plus récentes) ;
#   L4 : données de GG (huitième passe) : requêtes d'issue autre que 200, consultations de la base de sommes ;
#   L5 : prefetch-npm-deps, packuments (version 2 du récupérateur) et réécriture du verrou (--fixup-lockfile) ;
#   L6 : prefetch-npm-deps, entrées git : archive, verrou de la dépendance, scripts d'installation ;
#   L7 : crochet de configuration npm (réécriture du verrou, hors ligne) ;
#   L8 : importNpmLock, entrées sans resolved, entrées git, réécriture du package.json ;
#   L9 : données des verrous NR et SG (huitième passe), hors de git.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
PN=$S/pkgs/build-support/node/prefetch-npm-deps/src
IL=$S/pkgs/build-support/node/import-npm-lock/default.nix
HK=$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }

h "L1 : buildGoModule, consommateur (module.nix) ; peirates"
num "$S/pkgs/build-support/go/module.nix" 286 312
num "$S/pkgs/build-support/go/module.nix" 352 366
num "$S/pkgs/by-name/pe/peirates/package.nix" 7 27

h "L2 : repli vers direct et candidats d'un paquet"
num "$G/modfetch/proxy.go" 138 185
num "$G/modload/query.go" 86 110
num "$G/modload/query.go" 868 935

h "L3 : go get, retraits et dépréciations"
num "$G/modget/get.go" 1726 1775
num "$G/modload/modfile.go" 175 200
num "$G/modload/modfile.go" 303 320
num "$G/modload/modfile.go" 828 850

h "L4 : GG (huitième passe), données"
O9=$W/n-gomod9/sorties
echo "  « # get » d'issue autre que 200 :"
grep '^# get .*: [0-9]' "$O9/gg.log" | grep -v ': 200 OK' | sed -E 's/ \([0-9.]+m?s\)$//' | sed 's/^/    | /'
echo "  consultations de la base de sommes (lookup), distinctes :"
# (corrigé le 02/12/2026 après le journal n-bornes10-lecture-1, où cette liste était vide : la base de sommes n'étant pas
#  servie par proxy.golang.org (« /sumdb/…/supported » en 404), go consulte https://sum.golang.org/lookup/… sans le
#  préfixe « sumdb/ » ; le motif prend maintenant les deux formes)
grep -E '^# get https://[^ ]*(sumdb/)?sum.golang.org/lookup/' "$O9/gg.log" | sed -E 's/ \([0-9.]+m?s\)$//; s/: [0-9]+ [A-Za-z ]+$//' | awk '!v[$0]++' | sed 's/^/    | /'
echo "  versions requises par go.mod pour les modules de ces consultations :"
for m in $(grep -oE '^# get https://[^ ]*sum.golang.org/lookup/[^ :]*' "$O9/gg.log" | sed -E 's|.*/lookup/||; s|@.*||' | sort -u); do
  echo "    $m : go.mod $(grep -E "^\s*$m v" /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source/go.mod | awk '{print $2}' | head -1) ; consulté $(grep -oE "lookup/$m@[^ :]*" "$O9/gg.log" | sed 's|.*@||' | sort -u | tr '\n' ' ')"
done
echo "  requêtes @latest ou @v/list, distinctes :"
grep -E '^# get .*(@latest|@v/list)' "$O9/gg.log" | sed -E 's/ \([0-9.]+m?s\)$//; s/: [0-9]+ [A-Za-z ]+$//' | awk '!v[$0]++' | head -20 | sed 's/^/    | /'
echo "  tunnels du proxy journal de GG par cible : $(grep -o ' OUVERT [^ ]*' "$O9/journal-gg.log" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"

h "L5 : prefetch-npm-deps, packuments et réécriture du verrou"
num "$PN/main.rs" 122 150
num "$PN/main.rs" 212 262
num "$PN/main.rs" 425 480

h "L6 : prefetch-npm-deps, entrées git"
num "$PN/parse/mod.rs" 40 100
num "$PN/parse/mod.rs" 130 220

h "L7 : crochet de configuration npm"
num "$HK" 90 128

h "L8 : importNpmLock"
num "$IL" 29 82
num "$IL" 128 170

h "L9 : verrous NR et SG (copies de travail de la huitième passe, hors de git)"
N9=$W/n-npm-fetch9
echo "  NR : entrées nommées debug : $(jq -r '.packages | to_entries[] | select(.key | test("(^|/)debug$")) | "\(.key) \(.value.version) \((.value.resolved // "sans resolved") | .[0:40])"' "$N9/src-nr/package-lock.json" | tr '\n' ';')"
echo "  NR : dependencies et devDependencies du package.json : $(jq -c '{d: (.dependencies // {} | keys), dv: (.devDependencies // {} | keys)}' "$N9/src-nr/package.json")"
echo "  NR : entrées hors racine marquées dev : $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.dev // false))] | length' "$N9/src-nr/package-lock.json")"
VO=$N9/sorties/verrou-sg-origine.json
echo "  SG (verrou du corpus, avant retrait de l'intégrité de debug) : entrées hors racine $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$VO")"
echo "  SG : entrées sans intégrité : $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.integrity // "") == "")] | map("\(.key) (\((.value.resolved // .value.link // "-") | sub("#.*"; "#…") | .[0:48]))") | join(" ; ")' "$VO")"
echo "  SG : entrées git : $(jq -r '[.packages | to_entries[] | select((.value.resolved // "") | startswith("git"))] | map("\(.key) \(.value.version) \(.value.resolved | sub("#.*"; "#…"))") | join(" ; ")' "$VO")"
echo "  SG : entrées locales ou liens : $(jq -r '[.packages | to_entries[] | select((.value.link // false) or ((.value.resolved // "") | startswith("file:")))] | map(.key) | join(" ")' "$VO")"
echo "  SG : package.json : $(jq -c '{d: (.dependencies // {} | keys), dv: (.devDependencies // {} | keys), ws: (.workspaces // null)}' "$N9/src-sg/package.json")"
echo "  SG : intégrité de l'entrée git : $(jq -r '.packages["node_modules/is-positive"].integrity // "absente" | .[0:10]' "$VO")"
echo "  NR : noms distincts parmi les entrées qui ont une version et un resolved : $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.version // "") != "" and (.value.resolved // "") != "") | .key | sub(".*node_modules/"; "")] | unique | length' "$N9/src-nr/package-lock.json")"

# (ajouté le 02/12/2026 après le journal n-bornes10-lecture-1, avant le cadrage : lectures complémentaires)
h "L10 : go, la requête des candidats d'un paquet sous TryProxies (QueryPattern)"
num "$G/modload/query.go" 775 830
h "L11 : go, choix de l'adresse de la base de sommes (initBase)"
num "$G/modfetch/sumdb.go" 176 215
h "L12 : prefetch-npm-deps, filtrage des packuments"
num "$PN/main.rs" 84 121
h "L13 : version du récupérateur chez le consommateur npm ; crochet de importNpmLock"
num "$HK" 25 50
num "$S/pkgs/build-support/node/build-npm-package/default.nix" 25 95
num "$S/pkgs/build-support/node/import-npm-lock/hooks/npm-config-hook.sh" 1 45
h "L14 : go, contrôle du dossier vendor ; buildGoModule, copie de goModules chez le consommateur"
num "$G/modload/vendor.go" 140 200
num "$S/pkgs/build-support/go/module.nix" 258 288
# (ajouté le 02/12/2026 après le journal n-bornes10-lecture-2, avant le cadrage : fin de queryPrefixModules, chargement
#  des retraits, et version du récupérateur dans fetchNpmDeps)
h "L15 : go, fin de queryPrefixModules ; CheckRetractions après la version la plus récente"
num "$G/modload/query.go" 935 985
num "$G/modload/modfile.go" 200 240
h "L16 : fetchNpmDeps, version du récupérateur (prefetch-npm-deps/default.nix)"
num "$S/pkgs/build-support/node/prefetch-npm-deps/default.nix" 240 335
# (ajouté le 02/12/2026 après le journal n-bornes10-lecture-3, sur relecture du conseiller avant le cadrage : rapprocher
#  les consultations de versions plus récentes des fichiers .mod demandés et du go.sum d'origine ; dépréciations ; client
#  HTTP de prefetch-npm-deps ; aide d'identification de git, sans aucune valeur)
h "L17 : GG, fichiers .mod demandés à une version autre que celle de go.mod, et lignes /go.mod du go.sum d'origine"
SRCN=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
# (corrigé le 02/12/2026 après le journal n-bornes10-lecture-4 : go écrit les chemins en casse codée « %21x » et non
#  « !x » ; ils n'étaient pas décodés, et 33 chemins à majuscules sortaient à tort sans ligne au go.sum. Seuls les
#  fichiers sans ligne « /go.mod » au go.sum d'origine sont maintenant écrits, les autres sont comptés)
n1=0
while read -r m v; do
  m2=$(echo "$m" | sed -E 's/%21/!/g; s/!([a-z])/\U\1/g'); r=$(grep -E "^\s*(require\s+)?$m2 v" "$SRCN/go.mod" | awk '{print ($1=="require") ? $3 : $2}' | head -1)
  [ "$v" = "$r" ] && continue
  if [ "$(grep -c "^$m2 $v/go.mod " "$SRCN/go.sum")" != 0 ]; then n1=$((n1 + 1)); continue; fi
  echo "    $m2 $v : version de go.mod ${r:-absente} ; pas de ligne « /go.mod » au go.sum d'origine ; « # get » de sa consultation dans la base de sommes : $(grep -c "^# get https://sum.golang.org/lookup/$m@$v" "$O9/gg.log")"
done < <(grep -oE '^# get https://proxy.golang.org/[^ ]*/@v/[^ ]*\.mod' "$O9/gg.log" | sed -E 's|^# get https://proxy.golang.org/||; s|/@v/| |; s|\.mod$||' | sort -u)
echo "  fichiers .mod à une autre version que celle de go.mod, avec leur ligne « /go.mod » au go.sum d'origine : $n1"
echo "  fichiers .mod demandés en tout (distincts) : $(grep -oE '^# get https://proxy.golang.org/[^ ]*\.mod' "$O9/gg.log" | sort -u | wc -l)"
num "$G/modload/modfile.go" 320 345
h "L18 : prefetch-npm-deps, client HTTP (util.rs)"
num "$PN/util.rs" 20 60
h "L19 : aide d'identification de git sur le poste (noms de clés seulement, aucune valeur)"
for f in "$HOME/.gitconfig" "$HOME/.config/git/config" /etc/gitconfig; do
  [ -f "$f" ] || { echo "  $f : absent"; continue; }
  echo "  $f : sections [credential] $(grep -ci '^\[credential' "$f") ; clés helper $(grep -ci 'helper' "$f") ; clés extraHeader $(grep -ci 'extraheader' "$f") ; sections [url] $(grep -ci '^\[url' "$f")"
done
echo "  ~/.git-credentials : $([ -e "$HOME/.git-credentials" ] && echo présent || echo absent)"
h "fin"
