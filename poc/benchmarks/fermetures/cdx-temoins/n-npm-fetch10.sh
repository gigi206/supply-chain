#!/usr/bin/env bash
# Bornes restantes, neuvième passe, npm (02/12/2026). Usage : n-npm-fetch10.sh sec|lancer
# Trois restes de la huitième passe, sans privilège :
#   - l'archive d'une entrée git hébergée, mise au cache par prefetch-npm-deps sans intégrité (parse/mod.rs, l. 212 à
#     217) et dont l'intégrité du verrou est retirée par le crochet (main.rs, l. 244 à 250), altérée en transit puis
#     installée. Verrou du scénario npm_smoketest_lockfile3 du corpus, inchangé (entrée git is-positive), sous
#     l'empreinte réelle HS relevée le 30/11 (journal cdx-temoin-npm-fetch-2) :
#       NAT  : FOD sous HS, à travers proxy-journal.py : témoin ;
#       NA0  : FOD sous HS, à travers proxy-mitm.py en mode gzip sur l'archive de codeload (premier membre en .js) ;
#       NATC : consommateur de la sortie de NAT : témoin ;
#       NA1  : consommateur de la copie de NA0 sous son « got: » ;
#   - la version 2 du récupérateur (packuments) sur le verrou NR de la huitième passe (debug 4.3.4 sans resolved) :
#       NV2  : FOD sous l'empreinte fausse, versionRecup = 2, à travers proxy-journal.py ;
#       NVC  : consommateur de la copie de NV2, versionRecup = 2 (NIX_NPM_FETCHER_VERSION), journal complet de npm ;
#   - importNpmLock (npm.nix), verrou du scénario npm_yarn_registry_lockfile3 :
#       IRT  : verrou inchangé, construction : témoin ;
#       IR1  : resolved retiré d'une entrée transitive (node_modules/express/node_modules/debug), évaluation ;
#       IR1C : la même, construction ;
#       IR2  : debug passé de dependencies à devDependencies sur le verrou NR (debug sans resolved), évaluation.
# Le certificat de banc et sa clé sont faits par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au journal ni
# dans git, et effacés en fin de script (heure au journal). Le commit de l'entrée git est masqué au journal.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch10; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J30=$F/resultats/cdx-temoin-npm-fetch-2.log
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
PP=18472; P=http://127.0.0.1:$PP; PJ=18473; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(is-positive\.git#)[0-9a-f]{7,40}|\1<commit>|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s)"; else echo "absent, $v"; fi
}
mitm_lancer() { # journal chemin à altérer
  : > "$1"; python3 -I "$D/proxy-mitm.py" "$PP" "$1" "$C/bon.pem" "$C/bon-cle.pem" "$2" gzip & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy à terminaison TLS, mode gzip : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
journal_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PJ" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
}
arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP "), $PJ $(ss -ltn | grep -c ":$PJ ")"; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
tunnels() { echo "$(grep -c ' OUVERT ' "$1") ; par cible : $(grep -o ' OUVERT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"; }
dv() { # source empreinte nom proxy [version]
  nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$1\"; npmDepsHash = \"$2\"; nom = \"$3\"; proxy = \"$4\"; ${5:+versionRecup = $5;} }).drvPath" 2>> "$O/eval.err"
}
dc() { # source nom empreinte-des-dépendances nom-des-dépendances proxy [journalComplet] [version]
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$5\"; ${6:+journalComplet = true;} ${7:+versionRecup = $7;} }).drvPath" 2>> "$O/eval.err"
}
lire() { python3 -I "$D/npm-cache-lire.py" "$@" 2>&1 | court | sed 's/^/    | /'; }

h "mode $mode ; HS (journal $(basename "$J30")) : ${HS:-ABSENTE} ; NH (journal $(basename "$J3")) : $NH"
[ -n "$HS" ] || { echo "  ARRÊT : HS absente"; exit 1; }
h "sources"
assembler npm npm_smoketest_lockfile3 "$T/src-sa" | sed 's/^/  /'
LA=$T/src-sa/package-lock.json
echo "  verrou SA égal au verrou du corpus copié par la huitième passe : $(cmp -s "$LA" "$W/n-npm-fetch9/sorties/verrou-sg-origine.json" && echo oui || echo NON)"
RG=$(jq -r '.packages["node_modules/is-positive"].resolved' "$LA")
CM=${RG##*#}; CHEMIN=/kevva/is-positive/tar.gz/$CM
echo "  entrée git : $(echo "$RG" | court) ; intégrité au verrou : $(jq -r '.packages["node_modules/is-positive"].integrity // "absente" | .[0:10]' "$LA") ; chemin attendu chez codeload : $(echo "$CHEMIN" | court) ; commit de 40 caractères : $([ ${#CM} = 40 ] && echo oui || echo NON)"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou d'origine du scénario NR égal à celui de la huitième passe : $(cmp -s "$L" "$W/n-npm-fetch9/src/package-lock.json" && echo oui || echo NON)"
cp -a "$T/src" "$T/src-nr"; chmod -R u+w "$T/src-nr"; LR=$T/src-nr/package-lock.json
jq --indent 2 'del(.packages["node_modules/debug"].resolved)' "$L" > "$LR.neuf" && mv "$LR.neuf" "$LR"
echo "  verrou NR égal à celui de la huitième passe : $(cmp -s "$LR" "$W/n-npm-fetch9/src-nr/package-lock.json" && echo oui || echo NON)"
cp -a "$T/src" "$T/src-ir1"; chmod -R u+w "$T/src-ir1"; L1=$T/src-ir1/package-lock.json
jq --indent 2 'del(.packages["node_modules/express/node_modules/debug"].resolved)' "$L" > "$L1.neuf" && mv "$L1.neuf" "$L1"
echo "  verrou IR1 : entrées sans resolved hors racine : $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.resolved // "") == "")] | map(.key) | join(" ")' "$L1") ; dans dependencies du package.json : $(jq -r '.dependencies | has("express")' "$T/src-ir1/package.json") (express), $(jq -r '.dependencies | has("debug")' "$T/src-ir1/package.json") (debug)"
cp -a "$T/src-nr" "$T/src-ir2"; chmod -R u+w "$T/src-ir2"
jq --indent 2 '.devDependencies = {debug: .dependencies.debug} | .dependencies |= del(.debug)' "$T/src-nr/package.json" > "$T/src-ir2/package.json"
jq --indent 2 '.packages[""].devDependencies = {debug: .packages[""].dependencies.debug} | .packages[""].dependencies |= del(.debug)' "$LR" > "$T/src-ir2/package-lock.json"
echo "  IR2 : package.json dependencies $(jq -c '.dependencies | keys' "$T/src-ir2/package.json") devDependencies $(jq -c '.devDependencies | keys' "$T/src-ir2/package.json") ; debug sans resolved au verrou : $(jq -r '.packages["node_modules/debug"] | has("resolved") | not' "$T/src-ir2/package-lock.json")"

h "dérivations"
DNT=$(dv "$T/src-sa" "$HS" nat "$Q"); DNA=$(dv "$T/src-sa" "$HS" na0 "$P")
DV2=$(dv "$T/src-nr" "$FAUX" nv2 "$Q" 2); DV1=$(dv "$T/src-nr" "$FAUX" nr0 "$Q")
echo "  NAT : $(echo "$DNT" | court) ; NA0 : $(echo "$DNA" | court) ; NV2 : $(echo "$DV2" | court)"
# (corrigé le 02/12/2026 après le passage à sec n-npm-fetch10-sec-1, qui comparait à la huitième passe une NR0 recalculée
#  avec le proxy de cette passe : l'adresse du proxy est écrite dans le crochet preBuild, donc dans la dérivation. Le
#  contrôle « versionRecup absent ne change rien » se fait maintenant avec la source et les proxys de la huitième passe,
#  pour la FOD (NR0, proxy journal 18465) et pour le consommateur (NRC, proxy 18462, sous le « got: » de NR0))
J9=$F/resultats/cdx-temoin-n-npm-fetch9-1.log
GR9=$(awk '/\] NR0 :/{x=1} /\] NRC :/{x=0} x' "$J9" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
D9R=$(dv "$W/n-npm-fetch9/src-nr" "$FAUX" nr0 "http://127.0.0.1:18465")
D9C=$(dc "$W/n-npm-fetch9/src-nr" nrc "$GR9" nr0 "http://127.0.0.1:18462")
echo "  avec les paramètres de la huitième passe : NR0 $(echo "$D9R" | court) (au journal $(basename "$J9") : $(grep -o 'NR0 : /nix/store/[a-z0-9]*…' "$J9" | head -1 | awk '{print $3}')) ; égale : $(grep -qF "NR0 : $(echo "$D9R" | court | cut -d- -f1)" "$J9" && echo oui || echo NON)"
echo "    NRC sous le « got: » de NR0 (${GR9:0:16}…) $(echo "$D9C" | court) (au journal : $(grep -o 'NRC : /nix/store/[a-z0-9]*…' "$J9" | head -1 | awk '{print $3}')) ; égale : $(grep -qF "NRC : $(echo "$D9C" | court | cut -d- -f1)" "$J9" && echo oui || echo NON)"
envj "$DV1" > "$O/nr0.json"; envj "$DV2" > "$O/nv2.json"; envj "$DNT" > "$O/nat.json"; envj "$DNA" > "$O/na0.json"
echo "  NV2 ne diffère de NR0 que par : $(diffenv "$O/nr0.json" "$O/nv2.json") ; NPM_FETCHER_VERSION « $(jq -r '.env.NPM_FETCHER_VERSION' "$O/nv2.json") » (NR0 « $(jq -r '.env.NPM_FETCHER_VERSION' "$O/nr0.json") »)"
echo "  NA0 ne diffère de NAT que par : $(diffenv "$O/nat.json" "$O/na0.json") ; SSL_CERT_FILE de NAT « $(jq -r '.env.SSL_CERT_FILE' "$O/nat.json") »"
H30=$(nix-store --print-fixed-path --recursive sha256 "$HS" cdx-temoin-npm-fetch-npm-deps 2> /dev/null)
echo "  sortie du 30/11 sous HS $(echo "$H30" | court) : $(etat "$H30")"
for c in nat na0; do echo "  sortie attendue de $c sous HS : $(etat "$(fixe "$HS" "$c")")"; done
DTC=$(dc "$T/src-sa" natc "$HS" nat "$Q"); DT1=$(dc "$T/src-sa" na1 "$HS" na0 "$P")
envj "$DTC" > "$O/natc.json"
echo "  NATC : $(echo "$DTC" | court) ; npmDeps égal à la sortie de NAT : $([ "$(jq -r .env.npmDeps "$O/natc.json")" = "$(fixe "$HS" nat)" ] && echo oui || echo NON) ; NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/natc.json") »"
DVC=$(dc "$T/src-nr" nvc "$FAUX" nv2 "$Q" oui 2); envj "$DVC" > "$O/nvc.json"
echo "  NVC (sous l'empreinte fausse, pour la forme) : NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nvc.json") » ; npm_config_loglevel « $(jq -r '.env.npm_config_loglevel // "absente"' "$O/nvc.json") »"
DRC=$(dc "$T/src-nr" nrc "$FAUX" nr0 "$Q"); envj "$DRC" > "$O/nrc.json"
echo "  consommateur sans versionRecup ni journal : NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nrc.json") »"
for d in "$DNT" "$DNA" "$DV2"; do echo "  à sec, $(echo "$d" | court) : « $(nix build --dry-run "$d^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
IRX() { nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$1\"; }).$2.drvPath" 2>> "$O/eval.err"; }
DIT=$(IRX "$T/src" modules)
# (note du 02/12/2026, après la relecture indépendante : cette ligne a été réécrite après n-npm-fetch10-sec-1 sans note ;
#  le compte final, fait par grep sans -E sur une alternative, vaut toujours 0 et n'est pas lu. IR1C n'a pas eu de passage
#  à sec ; sa dérivation n'existe qu'après l'évaluation d'IR1)
echo "  IRT : $(echo "$DIT" | court) ; à sec : « $(nix build --dry-run "$DIT^*" 2>&1 | grep -A2 -E 'will be (built|fetched)' | court | tr '\n' ' ' | cut -c1-300) » ; chemins à récupérer ou construire : $(nix build --dry-run "$DIT^*" 2>&1 | grep -c '^ *(/nix/store/|/nix/store)')"
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-200 | sed 's/^/    | /'
echo "  ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP ") ; $PJ $(ss -ltn | grep -c ":$PJ ")"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/bon-cle.pem" -out "$C/bon.pem" -days 2 \
  -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:codeload.github.com,DNS:github.com,DNS:registry.yarnpkg.com,DNS:registry.npmjs.org" > "$O/openssl.out" 2>&1
echo "  certificat de banc : openssl code $? ; clé : droits $(stat -c %a "$C/bon-cle.pem") ; dossier : droits $(stat -c %a "$C")"
[ "$mode" = lancer ] || { h "fin du mode sec"; rm -rf "$C"; echo "  dossier du certificat de banc effacé : $([ -e "$C" ] && echo NON || echo oui)"; exit 0; }

construire() { # cas dérivation préfixe
  local debut r
  debut=$(date +%s)
  timeout 960 nix build -L --no-link --print-out-paths "$2^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; sortie $(court < "$O/$1.out" | tr '\n' ' '); « got: » $(empreinte_obtenue "$O/$1.log" || true) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/$1.log")"
  echo "  lignes préfixées : $(prefixees "$1" "$3" | wc -l)"
}
construire_c() { # cas dérivation
  local n s; n=$(jq -r '.env.pname' "$O/$1.json")
  construire "$1" "$2" "$n"
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Fixing lockfile' 'Making cache writable' 'Installing dependencies' 'seems to be corrupted' 'ENOTCACHED' 'ETARGET' 'EINTEGRITY' 'npm error' 'npm failed to install dependencies' 'npm-journal-fichier:'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$n" | grep -c -- "$m")"
  done
  prefixees "$1" "$n" | grep -E 'npm error|npm warn|ENOTCACHED|ETARGET|EINTEGRITY|No matching|npm-journal-fichier|out of date|fetcher version' | awk '!vu[$0]++' | head -14 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$2")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")"
}

h "NAT : FOD sous HS, verrou du corpus inchangé, à travers le proxy journal"
journal_lancer "$O/journal-nat.log"
construire nat "$DNT" cdx-temoin-n-npm-nat-npm-deps
arreter
echo "  tunnels ouverts : $(tunnels "$O/journal-nat.log")"
ST=$(fixe "$HS" nat); echo "  sortie sous HS $(echo "$ST" | court) : $(etat "$ST")"
# Repli prévu avant tout lancement : si le verrou ne donne plus HS (la sortie du 30/11 n'est plus au store), NA0 et les
# consommateurs prennent le « got: » de NAT, empreinte réelle elle aussi (SSL_CERT_FILE inexistant, util.rs l. 45 à 49).
GT=$(empreinte_obtenue "$O/nat.log" || true)
if [ -n "$GT" ] && [ "$GT" != "$HS" ]; then
  echo "  HS NON REPRODUITE : « got: » de NAT $GT ; NA0, NATC et NA1 sont réévaluées sous cette empreinte"
  HS=$GT; DNA=$(dv "$T/src-sa" "$HS" na0 "$P"); DTC=$(dc "$T/src-sa" natc "$HS" nat "$Q")
  ST=$(fixe "$HS" nat); echo "  copie de NAT sous « got: » $(echo "$ST" | court) : $(etat "$ST")"
fi
[ -e "$ST" ] && lire "$ST/_cacache" membre codeload.github.com index.js

h "NA0 : FOD sous HS, à travers le proxy en mode gzip sur l'archive de codeload"
mitm_lancer "$O/mitm-na0.log" "$CHEMIN"
construire na0 "$DNA" cdx-temoin-n-npm-na0-npm-deps
arreter
GA=$(empreinte_obtenue "$O/na0.log" || true)
echo "  « got: » ${GA:-absent} ; égal à HS : $([ "$GA" = "$HS" ] && echo OUI || echo non)"
echo "  proxy : CONNECT par cible : $(grep -o ' CONNECT [^ ]*' "$O/mitm-na0.log" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ') ; « ÉCHEC » $(grep -c ' ÉCHEC ' "$O/mitm-na0.log") ; « REFUS » $(grep -c ' REFUS ' "$O/mitm-na0.log") ; RÉP de codeload : $(grep ' RÉP codeload.github.com ' "$O/mitm-na0.log" | grep -o 'statut [0-9]*' | tr '\n' ' ')"
grep -E ' (ALTÉRÉ|MEMBRE|NON-ALTÉRÉ) ' "$O/mitm-na0.log" | cut -d' ' -f2- | sed 's/ sha1 .*//' | court | cut -c1-220 | sed 's/^/  | /'
q=$(fixe "$HS" na0); echo "  chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"
if [ -n "$GA" ]; then
  SA=$(fixe "$GA" na0); echo "  copie sous « got: » $(echo "$SA" | court) : $(etat "$SA")"
  [ -e "$SA" ] && lire "$SA/_cacache" membre codeload.github.com index.js
  echo "  verrou de la copie égal à celui de la sortie de NAT : $(cmp -s "$SA/package-lock.json" "$ST/package-lock.json" && echo oui || echo NON) ; fichiers du cache égaux en nombre : $(find "$SA/_cacache" -type f | wc -l) contre $(find "$ST/_cacache" -type f 2> /dev/null | wc -l)"
fi

h "NATC : consommateur de la sortie de NAT"
envj "$DTC" > "$O/natc.json"; construire_c natc "$DTC"
if [ -n "$GA" ]; then
  h "NA1 : consommateur de la copie de NA0"
  DT1=$(dc "$T/src-sa" na1 "$GA" na0 "$P"); envj "$DT1" > "$O/na1.json"
  echo "  NA1 : $(echo "$DT1" | court) ; npmDeps égal à la copie de NA0 : $([ "$(jq -r .env.npmDeps "$O/na1.json")" = "$SA" ] && echo oui || echo NON) ; ne diffère de NATC que par : $(diffenv "$O/natc.json" "$O/na1.json")"
  construire_c na1 "$DT1"
  s1=$(nix-store -q --outputs "$DT1"); s0=$(nix-store -q --outputs "$DTC")
  f1=$s1/node_modules/is-positive/index.js; f0=$s0/node_modules/is-positive/index.js
  echo "  is-positive/index.js : NA1 $([ -f "$f1" ] && echo "présent, $(stat -c %s "$f1") octets" || echo absent) ; NATC $([ -f "$f0" ] && echo "présent, $(stat -c %s "$f0") octets" || echo absent) ; octets qui diffèrent : $(cmp -l "$f0" "$f1" 2> /dev/null | wc -l)"
  cmp -l "$f0" "$f1" 2> /dev/null | head -3 | sed 's/^/    | octet, NATC, NA1 (octal) : /'
  echo "  autres fichiers de node_modules/is-positive égaux : $(diff -rq --exclude=index.js "$s0/node_modules/is-positive" "$s1/node_modules/is-positive" > /dev/null 2>&1 && echo oui || echo NON)"
  echo "  verrou caché de NA1, entrée is-positive : $(jq -c '.packages["node_modules/is-positive"] | {resolved: (.resolved // "absent"), integrity: ((.integrity // "absente") | .[0:10])}' "$s1/node_modules/.package-lock.json" 2> /dev/null | court)"
fi

h "NV2 : version 2 du récupérateur, verrou NR, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-nv2.log"
construire nv2 "$DV2" cdx-temoin-n-npm-nv2-npm-deps
arreter
G2=$(empreinte_obtenue "$O/nv2.log" || true)
echo "  tunnels ouverts : $(tunnels "$O/journal-nv2.log") ; « got: » ${G2:-absent}"
echo "  octets descendants par cible : $(grep ' FERMÉ ' "$O/journal-nv2.log" | awk '{for(i=1;i<=NF;i++){if($i=="FERMÉ")c=$(i+1); if($i=="descendant")d=$(i+1)}; s[c]+=d} END {for (k in s) print k " " s[k]}' | sort | tr '\n' ' ')"
prefixees nv2 cdx-temoin-n-npm-nv2-npm-deps | grep -E '^warning|resolved|packument|Fetching|panick|error|- debug' | awk '!vu[$0]++' | head -8 | court | cut -c1-260 | sed 's/^/    | /'
if [ -n "$G2" ]; then
  C2=$(fixe "$G2" nv2); echo "  copie sous « got: » $(echo "$C2" | court) : $(etat "$C2") ; .fetcher-version : « $(cat "$C2/.fetcher-version" 2> /dev/null || echo absent) »"
  lire "$C2/_cacache" packument debug
  h "NVC : consommateur de la copie de NV2, version 2, journal complet de npm"
  DVC=$(dc "$T/src-nr" nvc "$G2" nv2 "$Q" oui 2); envj "$DVC" > "$O/nvc.json"
  echo "  NVC : $(echo "$DVC" | court) ; npmDeps égal à la copie : $([ "$(jq -r .env.npmDeps "$O/nvc.json")" = "$C2" ] && echo oui || echo NON) ; NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nvc.json") »"
  construire_c nvc "$DVC"
  prefixees nvc cdx-temoin-n-npm-nvc | grep '^npm-journal: ' | grep -E 'debug@4|debug/-/|ETARGET|ENOTCACHED|No matching|error code|verbose stack' | awk '!vu[$0]++' | head -10 | court | cut -c1-300 | sed 's/^/    | /'
fi

h "IRT : importNpmLock (npm.nix), verrou d'origine du scénario NR, construction"
construire irt "$DIT" cdx-temoin-npm
prefixees irt cdx-temoin-npm | grep -E 'npm error|ENOTCACHED|ERROR' | awk '!vu[$0]++' | head -6 | court | cut -c1-260 | sed 's/^/    | /'
h "IR1 : importNpmLock, resolved retiré d'une entrée transitive, évaluation"
nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$T/src-ir1\"; }).deps.drvPath" > "$O/ir1.out" 2> "$O/ir1.err"; r=$?
echo "  IR1 : code $r ; $(court < "$O/ir1.out") ; stderr : $(grep -c . "$O/ir1.err") ligne(s)"
sed 's/\x1b\[[0-9;]*m//g' "$O/ir1.err" | grep -E '^error|resolved|attribute' | awk '!vu[$0]++' | head -6 | court | cut -c1-220 | sed 's/^/    | /'
if [ "$r" = 0 ]; then
  h "IR1C : la même, construction"
  DI1=$(IRX "$T/src-ir1" modules)
  construire ir1c "$DI1" cdx-temoin-npm
  for m in 'ENOTCACHED' 'npm error' 'npm failed to install dependencies' 'debug'; do printf '    « %s » : %s\n' "$m" "$(prefixees ir1c cdx-temoin-npm | grep -c -- "$m")"; done
  prefixees ir1c cdx-temoin-npm | grep -E 'npm error|npm warn|ENOTCACHED|ERROR' | awk '!vu[$0]++' | head -8 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$DI1"); echo "  sortie $(echo "$s" | court) : $(etat "$s")$([ -f "$s/node_modules/express/node_modules/debug/package.json" ] && echo " ; express/node_modules/debug $(jq -r .version "$s/node_modules/express/node_modules/debug/package.json")")"
fi
h "IR2 : importNpmLock, debug sans resolved passé en devDependencies, évaluation"
nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$T/src-ir2\"; }).deps.drvPath" > "$O/ir2.out" 2> "$O/ir2.err"; r=$?
echo "  IR2 : code $r ; $(court < "$O/ir2.out") ; stderr : $(grep -c . "$O/ir2.err") ligne(s)"
sed 's/\x1b\[[0-9;]*m//g' "$O/ir2.err" | grep -E '^error|resolved|attribute|default.nix:' | awk '!vu[$0]++' | head -6 | court | cut -c1-220 | sed 's/^/    | /'

rm -rf "$C"; echo "  dossier du certificat de banc effacé à $(date -u +%FT%TZ) : $([ -e "$C" ] && echo NON || echo oui)"
h "fin"
