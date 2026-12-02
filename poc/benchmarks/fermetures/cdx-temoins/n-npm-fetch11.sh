#!/usr/bin/env bash
# Bornes restantes, dixième passe, npm (02/12/2026). Usage : n-npm-fetch11.sh sec|lancer
# Restes de la neuvième passe, sans privilège :
#   - une archive GitHub à adresse https (npm-without-deps du verrou SA), traitée par prefetch-npm-deps comme une archive
#     du registre (parse/mod.rs, l. 172 à 178 : hors git hébergé, intégrité du verrou), altérée en transit puis installée.
#     L'archive fait 518 octets chez codeload (journal de NA0, neuvième passe) et n'a sans doute aucun membre en .js : le
#     proxy altère le premier membre en .json (MITM_SUFFIXE, ajouté à proxy-mitm.py pour cette passe) ;
#   - l'archive de l'entrée git is-positive sous une autre forme : un bit inversé dans le flux compressé (mode sans gzip de
#     proxy-mitm.py), et en version 2 du récupérateur ;
#   - un témoin apparié de NV2 et NVC : la version 2 sur le verrou d'origine du scénario NR (debug 4.3.4 avec resolved).
# Cas, verrou SA du scénario npm_smoketest_lockfile3 du corpus inchangé, sous l'empreinte réelle HS relevée le 30/11 :
#   NAT   : FOD sous HS, à travers proxy-journal.py : témoin ;
#   NH0   : FOD sous HS, à travers proxy-mitm.py en mode gzip, MITM_SUFFIXE=.json, sur l'archive de npm-without-deps chez
#           codeload ; MITM_REDIR=1 relève la redirection de github.com ;
#   NAB   : FOD sous HS, à travers proxy-mitm.py sans mode gzip (bit inversé au milieu du corps) sur l'archive de
#           is-positive chez codeload ;
#   NATC  : consommateur de la sortie de NAT : témoin ;
#   NH1   : consommateur de la copie de NH0 sous son « got: » ;
# version 2 du récupérateur (versionRecup = 2, NIX_NPM_FETCHER_VERSION = 2 chez les consommateurs) :
#   NVT   : FOD sur le verrou d'origine du scénario npm_yarn_registry_lockfile3, empreinte fausse, proxy journal ;
#   NVTC  : consommateur de la copie de NVT, journal complet de npm ;
#   NA2T  : FOD sur le verrou SA, empreinte fausse, proxy journal ;
#   NA2TC : consommateur de la copie de NA2T : témoin ;
#   NA20  : FOD sur le verrou SA sous le « got: » de NA2T, à travers proxy-mitm.py en mode gzip sur l'archive de
#           is-positive (premier membre en .js) ;
#   NA21  : consommateur de la copie de NA20 sous son « got: ».
# En version 2, prefetch-npm-deps demande à registry.npmjs.org le packument de chaque nom qui a une version parmi les
# paquets mis au cache (main.rs, l. 435 à 447) : pour le verrou SA, les noms du registre, is-positive et npm-without-deps,
# tous publics. Un packument en échec est écrit au journal et n'arrête rien (l. 188 à 191).
# Le certificat de banc et sa clé sont faits par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au journal ni
# dans git, et effacés en fin de script (heure au journal). Les commits des entrées git sont masqués au journal.
# (note du 02/12/2026, après la relecture indépendante, sans changement de code :
#  - « tous publics » est faux pour npm-without-deps : le registre public répond 404 à son nom (journal du proxy de NA20,
#    n-bornes11-lecture2-1, P1). La version 2 demande au registre public le nom de toute entrée qui a une version, git et
#    archive https comprises ;
#  - un packument en échec est écrit par info! (main.rs, l. 190), invisible sans RUST_LOG, absent de la FOD ;
#  - les commits ne sont pas masqués dans les noms de membres des lignes MEMBRE (deux lignes du journal n-npm-fetch11-1,
#    P15) ; ils sont publics, comme à la neuvième passe)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch11; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J30=$F/resultats/cdx-temoin-npm-fetch-2.log
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
PP=18475; P=http://127.0.0.1:$PP; PJ=18476; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(is-positive\.git#)[0-9a-f]{7,40}|\1<commit>|g; s|(archive/)[0-9a-f]{40}|\1<commit>|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s)"; else echo "absent, $v"; fi
}
mitm_lancer() { # journal chemin à altérer [gzip]
  : > "$1"; MITM_REDIR=1 python3 -I "$D/proxy-mitm.py" "$PP" "$1" "$C/bon.pem" "$C/bon-cle.pem" "$2" ${3:-} & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy à terminaison TLS, mode ${3:-bit}${MITM_SUFFIXE:+, suffixe du membre $MITM_SUFFIXE} : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
journal_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PJ" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
}
arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP "), $PJ $(ss -ltn | grep -c ":$PJ ")"; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
tunnels() { echo "$(grep -c ' OUVERT ' "$1") ; par cible : $(grep -o ' OUVERT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"; }
octets() { grep ' FERMÉ ' "$1" | awk '{for(i=1;i<=NF;i++){if($i=="FERMÉ")c=$(i+1); if($i=="descendant")d=$(i+1)}; s[c]+=d} END {for (k in s) print k " " s[k]}' | sort | tr '\n' ' '; }
dv() { # source empreinte nom proxy [version]
  nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$1\"; npmDepsHash = \"$2\"; nom = \"$3\"; proxy = \"$4\"; ${5:+versionRecup = $5;} }).drvPath" 2>> "$O/eval.err"
}
dc() { # source nom empreinte-des-dépendances nom-des-dépendances proxy [journalComplet] [version]
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$5\"; ${6:+journalComplet = true;} ${7:+versionRecup = $7;} }).drvPath" 2>> "$O/eval.err"
}
lire() { python3 -I "$D/npm-cache-lire.py" "$@" 2>&1 | court | sed 's/^/    | /'; }
ecart_caches() { # copie témoin : fichiers du cache qui diffèrent
  diff -rq "$2/_cacache" "$1/_cacache" 2>&1 | sed -E "s|$2|TÉMOIN|g; s|$1|COPIE|g" | sed -E 's|(content-v2/sha[0-9]+/)[0-9a-f/]+|\1…|g; s|(index-v5/)[0-9a-f/]+|\1…|g' | sed 's/^/    | /'
}

h "mode $mode ; HS (journal $(basename "$J30")) : ${HS:-ABSENTE} ; NH (journal $(basename "$J3")) : $NH"
[ -n "$HS" ] || { echo "  ARRÊT : HS absente"; exit 1; }
h "sources"
assembler npm npm_smoketest_lockfile3 "$T/src-sa" | sed 's/^/  /'
LA=$T/src-sa/package-lock.json
echo "  verrou SA égal à celui de la neuvième passe : $(cmp -s "$LA" "$W/n-npm-fetch10/src-sa/package-lock.json" && echo oui || echo NON)"
RG=$(jq -r '.packages["node_modules/is-positive"].resolved' "$LA")
CM=${RG##*#}; CHEMIN=/kevva/is-positive/tar.gz/$CM
RW=$(jq -r '.packages["node_modules/npm-without-deps"].resolved' "$LA")
CW=$(basename "$RW" .tar.gz); CHEMINW=/hermetoproject/integration-tests/tar.gz/$CW
echo "  entrée git : $(echo "$RG" | court) ; chemin chez codeload : $(echo "$CHEMIN" | court) ; commit de 40 caractères : $([ ${#CM} = 40 ] && echo oui || echo NON)"
echo "  npm-without-deps : $(echo "$RW" | court) ; intégrité au verrou : $(jq -r '.packages["node_modules/npm-without-deps"].integrity // "absente" | .[0:13]' "$LA") ; chemin attendu chez codeload après la redirection : $(echo "$CHEMINW" | court) ; égal au chemin du journal de NA0 (neuvième passe) : $(grep -qF "codeload.github.com $CHEMINW " "$W/n-npm-fetch10/sorties/mitm-na0.log" && echo oui || echo NON)"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
echo "  verrou d'origine du scénario NR égal à celui de la neuvième passe : $(cmp -s "$T/src/package-lock.json" "$W/n-npm-fetch10/src/package-lock.json" && echo oui || echo NON) ; debug au verrou : $(jq -c '.packages["node_modules/debug"] | {version, resolved: ((.resolved // "absent") | sub("^https://(?<h>[^/]+)/.*"; "\(.h)/…"))}' "$T/src/package-lock.json")"

h "dérivations"
DNT=$(dv "$T/src-sa" "$HS" nat "$Q"); DNH=$(dv "$T/src-sa" "$HS" nh0 "$P"); DNB=$(dv "$T/src-sa" "$HS" nab "$P")
DVT=$(dv "$T/src" "$FAUX" nvt "$Q" 2); DA2T=$(dv "$T/src-sa" "$FAUX" na2t "$Q" 2)
envj "$DNT" > "$O/nat.json"; envj "$DNH" > "$O/nh0.json"; envj "$DNB" > "$O/nab.json"; envj "$DVT" > "$O/nvt.json"; envj "$DA2T" > "$O/na2t.json"
echo "  NAT $(echo "$DNT" | court) ; NH0 $(echo "$DNH" | court) ; NAB $(echo "$DNB" | court) ; NVT $(echo "$DVT" | court) ; NA2T $(echo "$DA2T" | court)"
echo "  NH0 ne diffère de NAT que par : $(diffenv "$O/nat.json" "$O/nh0.json") ; NAB : $(diffenv "$O/nat.json" "$O/nab.json")"
echo "  NA2T ne diffère de NAT que par : $(diffenv "$O/nat.json" "$O/na2t.json") ; NPM_FETCHER_VERSION « $(jq -r '.env.NPM_FETCHER_VERSION' "$O/na2t.json") » ; SSL_CERT_FILE : NAT « $(jq -r '.env.SSL_CERT_FILE' "$O/nat.json") », NA2T « $(jq -r '.env.SSL_CERT_FILE' "$O/na2t.json" | court) »"
echo "  NVT : NPM_FETCHER_VERSION « $(jq -r '.env.NPM_FETCHER_VERSION' "$O/nvt.json") » ; src : verrou d'origine du scénario NR"
for c in nat nh0 nab; do echo "  sortie attendue de $c sous HS : $(etat "$(fixe "$HS" "$c")")"; done
DTC=$(dc "$T/src-sa" natc "$HS" nat "$Q"); envj "$DTC" > "$O/natc.json"
echo "  NATC $(echo "$DTC" | court) ; npmDeps égal à la sortie de NAT : $([ "$(jq -r .env.npmDeps "$O/natc.json")" = "$(fixe "$HS" nat)" ] && echo oui || echo NON) ; NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/natc.json") »"
DTV=$(dc "$T/src" nvtc "$FAUX" nvt "$Q" oui 2); envj "$DTV" > "$O/nvtc.json"
echo "  NVTC (sous l'empreinte fausse, pour la forme) : NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nvtc.json") » ; npm_config_loglevel « $(jq -r '.env.npm_config_loglevel // "absente"' "$O/nvtc.json") »"
DT2=$(dc "$T/src-sa" na2tc "$FAUX" na2t "$Q" "" 2); envj "$DT2" > "$O/na2tc.json"
echo "  NA2TC (sous l'empreinte fausse, pour la forme) : NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/na2tc.json") » ; npm_config_loglevel « $(jq -r '.env.npm_config_loglevel // "absente"' "$O/na2tc.json") »"
for d in "$DNT" "$DNH" "$DNB" "$DVT" "$DA2T"; do echo "  à sec, $(echo "$d" | court) : « $(nix build --dry-run "$d^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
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
  prefixees "$1" "$n" | grep -E 'npm error|npm warn|ENOTCACHED|ETARGET|EINTEGRITY|corrupted|No matching|npm-journal-fichier|out of date|fetcher version' | awk '!vu[$0]++' | head -14 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$2")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")"
}
fod_releve() { # cas préfixe
  prefixees "$1" "$2" | grep -E '^warning|failed|error|Error|packument|panick|tar|gzip|Caused|- debug' | awk '!vu[$0]++' | head -10 | court | cut -c1-260 | sed 's/^/    | /'
}
mitm_releve() { # journal
  echo "  proxy : CONNECT par cible : $(grep -o ' CONNECT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ') ; « ÉCHEC » $(grep -c ' ÉCHEC ' "$1") ; « REFUS » $(grep -c ' REFUS ' "$1") ; « TLS-CLIENT-ÉCHEC » $(grep -c ' TLS-CLIENT-ÉCHEC ' "$1")"
  grep -E ' (ALTÉRÉ|MEMBRE|NON-ALTÉRÉ|REDIR) ' "$1" | cut -d' ' -f2- | sed 's/ sha1 .*//' | court | cut -c1-220 | sed 's/^/  | /'
  grep -E ' RÉP (github.com|codeload.github.com) ' "$1" | cut -d' ' -f2- | sed 's/ sha1 .*//' | court | cut -c1-220 | sed 's/^/  | /'
}

h "NAT : FOD sous HS, verrou SA, à travers le proxy journal"
journal_lancer "$O/journal-nat.log"
construire nat "$DNT" cdx-temoin-n-npm-nat-npm-deps
arreter
echo "  tunnels ouverts : $(tunnels "$O/journal-nat.log")"
ST=$(fixe "$HS" nat); echo "  sortie sous HS $(echo "$ST" | court) : $(etat "$ST")"
# Repli prévu avant tout lancement, comme à la neuvième passe : si le verrou ne donne plus HS, NH0, NAB et les
# consommateurs prennent le « got: » de NAT, empreinte réelle elle aussi.
GT=$(empreinte_obtenue "$O/nat.log" || true)
if [ -n "$GT" ] && [ "$GT" != "$HS" ]; then
  echo "  HS NON REPRODUITE : « got: » de NAT $GT ; NH0, NAB et NATC sont réévaluées sous cette empreinte"
  HS=$GT; DNH=$(dv "$T/src-sa" "$HS" nh0 "$P"); DNB=$(dv "$T/src-sa" "$HS" nab "$P"); DTC=$(dc "$T/src-sa" natc "$HS" nat "$Q")
  ST=$(fixe "$HS" nat); echo "  copie de NAT sous « got: » $(echo "$ST" | court) : $(etat "$ST")"
fi

h "NH0 : FOD sous HS, archive de npm-without-deps altérée en transit (mode gzip, membre en .json)"
MITM_SUFFIXE=.json mitm_lancer "$O/mitm-nh0.log" "$CHEMINW" gzip
construire nh0 "$DNH" cdx-temoin-n-npm-nh0-npm-deps
arreter
GH=$(empreinte_obtenue "$O/nh0.log" || true)
echo "  « got: » ${GH:-absent} ; égal à HS : $([ "$GH" = "$HS" ] && echo OUI || echo non)"
mitm_releve "$O/mitm-nh0.log"
q=$(fixe "$HS" nh0); echo "  chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"
if [ -n "$GH" ]; then
  SH=$(fixe "$GH" nh0); echo "  copie sous « got: » $(echo "$SH" | court) : $(etat "$SH")"
  echo "  verrou de la copie égal à celui de la sortie de NAT : $(cmp -s "$SH/package-lock.json" "$ST/package-lock.json" && echo oui || echo NON) ; fichiers du cache qui diffèrent de la sortie de NAT :"
  ecart_caches "$SH" "$ST"
fi

h "NAB : FOD sous HS, archive de is-positive, un bit inversé dans le flux compressé"
mitm_lancer "$O/mitm-nab.log" "$CHEMIN"
construire nab "$DNB" cdx-temoin-n-npm-nab-npm-deps
arreter
GB=$(empreinte_obtenue "$O/nab.log" || true)
echo "  « got: » ${GB:-absent} ; « failed to extract tarball » : $(prefixees nab cdx-temoin-n-npm-nab-npm-deps | grep -c 'failed to extract tarball')"
fod_releve nab cdx-temoin-n-npm-nab-npm-deps
mitm_releve "$O/mitm-nab.log"
q=$(fixe "$HS" nab); echo "  chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"

h "NATC : consommateur de la sortie de NAT"
envj "$DTC" > "$O/natc.json"; construire_c natc "$DTC"
if [ -n "$GH" ]; then
  h "NH1 : consommateur de la copie de NH0"
  DH1=$(dc "$T/src-sa" nh1 "$GH" nh0 "$P"); envj "$DH1" > "$O/nh1.json"
  echo "  NH1 : $(echo "$DH1" | court) ; npmDeps égal à la copie de NH0 : $([ "$(jq -r .env.npmDeps "$O/nh1.json")" = "$SH" ] && echo oui || echo NON) ; ne diffère de NATC que par : $(diffenv "$O/natc.json" "$O/nh1.json")"
  construire_c nh1 "$DH1"
  s0=$(nix-store -q --outputs "$DTC")
  echo "  npm-without-deps chez NATC : $([ -d "$s0/node_modules/npm-without-deps" ] && echo "présent, $(find "$s0/node_modules/npm-without-deps" -type f | wc -l) fichier(s)" || echo absent)"
fi

h "NVT : version 2, verrou d'origine du scénario NR, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-nvt.log"
construire nvt "$DVT" cdx-temoin-n-npm-nvt-npm-deps
arreter
GV=$(empreinte_obtenue "$O/nvt.log" || true)
echo "  tunnels ouverts : $(tunnels "$O/journal-nvt.log") ; « got: » ${GV:-absent}"
echo "  octets descendants par cible : $(octets "$O/journal-nvt.log")"
fod_releve nvt cdx-temoin-n-npm-nvt-npm-deps
if [ -n "$GV" ]; then
  CV=$(fixe "$GV" nvt); echo "  copie sous « got: » $(echo "$CV" | court) : $(etat "$CV") ; .fetcher-version : « $(cat "$CV/.fetcher-version" 2> /dev/null || echo absent) »"
  lire "$CV/_cacache" packument debug
  h "NVTC : consommateur de la copie de NVT, version 2, journal complet de npm"
  DTV=$(dc "$T/src" nvtc "$GV" nvt "$Q" oui 2); envj "$DTV" > "$O/nvtc.json"
  echo "  NVTC : $(echo "$DTV" | court) ; npmDeps égal à la copie : $([ "$(jq -r .env.npmDeps "$O/nvtc.json")" = "$CV" ] && echo oui || echo NON) ; NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nvtc.json") »"
  construire_c nvtc "$DTV"
  s=$(nix-store -q --outputs "$DTV")
  echo "  debug installé : $(jq -r .version "$s/node_modules/debug/package.json" 2> /dev/null || echo absent) ; sous express : $(jq -r .version "$s/node_modules/express/node_modules/debug/package.json" 2> /dev/null || echo absent)"
fi

h "NA2T : version 2, verrou SA, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-na2t.log"
construire na2t "$DA2T" cdx-temoin-n-npm-na2t-npm-deps
arreter
G2=$(empreinte_obtenue "$O/na2t.log" || true)
echo "  tunnels ouverts : $(tunnels "$O/journal-na2t.log") ; « got: » ${G2:-absent}"
echo "  octets descendants par cible : $(octets "$O/journal-na2t.log")"
fod_releve na2t cdx-temoin-n-npm-na2t-npm-deps
if [ -n "$G2" ]; then
  C2=$(fixe "$G2" na2t); echo "  copie sous « got: » $(echo "$C2" | court) : $(etat "$C2") ; .fetcher-version : « $(cat "$C2/.fetcher-version" 2> /dev/null || echo absent) »"
  lire "$C2/_cacache" membre codeload.github.com index.js
  for p in is-positive npm-without-deps; do echo "  packument $p :"; lire "$C2/_cacache" packument "$p"; done
  h "NA2TC : consommateur de la copie de NA2T, version 2"
  DT2=$(dc "$T/src-sa" na2tc "$G2" na2t "$Q" "" 2); envj "$DT2" > "$O/na2tc.json"
  echo "  NA2TC : $(echo "$DT2" | court) ; npmDeps égal à la copie : $([ "$(jq -r .env.npmDeps "$O/na2tc.json")" = "$C2" ] && echo oui || echo NON)"
  construire_c na2tc "$DT2"

  h "NA20 : version 2, verrou SA sous le « got: » de NA2T, archive de is-positive altérée en transit (mode gzip)"
  DA20=$(dv "$T/src-sa" "$G2" na20 "$P" 2); envj "$DA20" > "$O/na20.json"
  echo "  NA20 : $(echo "$DA20" | court) ; ne diffère de NA2T que par : $(diffenv "$O/na2t.json" "$O/na20.json") ; SSL_CERT_FILE « $(jq -r '.env.SSL_CERT_FILE' "$O/na20.json") »"
  mitm_lancer "$O/mitm-na20.log" "$CHEMIN" gzip
  construire na20 "$DA20" cdx-temoin-n-npm-na20-npm-deps
  arreter
  G20=$(empreinte_obtenue "$O/na20.log" || true)
  echo "  « got: » ${G20:-absent} ; égal à celui de NA2T : $([ "$G20" = "$G2" ] && echo OUI || echo non)"
  mitm_releve "$O/mitm-na20.log"
  q=$(fixe "$G2" na20); echo "  chemin demandé sous le « got: » de NA2T $(echo "$q" | court) : $(etat "$q")"
  if [ -n "$G20" ]; then
    S20=$(fixe "$G20" na20); echo "  copie sous « got: » $(echo "$S20" | court) : $(etat "$S20") ; .fetcher-version « $(cat "$S20/.fetcher-version" 2> /dev/null || echo absent) »"
    lire "$S20/_cacache" membre codeload.github.com index.js
    echo "  fichiers du cache qui diffèrent de la copie de NA2T :"; ecart_caches "$S20" "$C2"
    h "NA21 : consommateur de la copie de NA20, version 2"
    DA21=$(dc "$T/src-sa" na21 "$G20" na20 "$P" "" 2); envj "$DA21" > "$O/na21.json"
    echo "  NA21 : $(echo "$DA21" | court) ; npmDeps égal à la copie de NA20 : $([ "$(jq -r .env.npmDeps "$O/na21.json")" = "$S20" ] && echo oui || echo NON) ; ne diffère de NA2TC que par : $(diffenv "$O/na2tc.json" "$O/na21.json")"
    construire_c na21 "$DA21"
    s1=$(nix-store -q --outputs "$DA21"); s0=$(nix-store -q --outputs "$DT2"); sv=$(nix-store -q --outputs "$DTC")
    f1=$s1/node_modules/is-positive/index.js; f0=$s0/node_modules/is-positive/index.js
    echo "  is-positive/index.js : NA21 $([ -f "$f1" ] && echo "présent, $(stat -c %s "$f1") octets" || echo absent) ; NA2TC $([ -f "$f0" ] && echo "présent, $(stat -c %s "$f0") octets" || echo absent) ; octets qui diffèrent : $(cmp -l "$f0" "$f1" 2> /dev/null | wc -l) ; NA2TC égal à NATC : $(cmp -s "$f0" "$sv/node_modules/is-positive/index.js" && echo oui || echo NON)"
    cmp -l "$f0" "$f1" 2> /dev/null | head -3 | sed 's/^/    | octet, NA2TC, NA21 (octal) : /'
    echo "  autres fichiers de node_modules/is-positive égaux : $(diff -rq --exclude=index.js "$s0/node_modules/is-positive" "$s1/node_modules/is-positive" > /dev/null 2>&1 && echo oui || echo NON)"
  fi
fi

rm -rf "$C"; echo "  dossier du certificat de banc effacé à $(date -u +%FT%TZ) : $([ -e "$C" ] && echo NON || echo oui)"
h "fin"
