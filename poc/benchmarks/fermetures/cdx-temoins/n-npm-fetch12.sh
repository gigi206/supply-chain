#!/usr/bin/env bash
# Bornes restantes, onzième passe, npm (02/12/2026). Usage : n-npm-fetch12.sh sec|lancer
# Reste de la dixième passe, sans privilège : l'archive de l'entrée git is-positive (verrou SA du scénario
# npm_smoketest_lockfile3 du corpus inchangé) altérée en transit sous d'autres formes, version 1 du récupérateur, sous
# l'empreinte réelle HS relevée le 30/11. prefetch-npm-deps extrait l'archive d'une entrée git hébergée
# (« tar --extract --gzip --strip-components=1 », parse/mod.rs, l. 150 à 156), puis en refait une archive déterministe
# (l. 192 à 207) ; le banc hors réseau proxy-mitm-essai-formes.py (lecture n-bornes12-lecture-1, L6) rejoue ces deux pas
# avec le tar et le gzip du poste. Cas :
#   NAT  : FOD sous HS, à travers proxy-journal.py : témoin ;
#   NF1  : FOD sous HS, proxy-mitm.py en mode gzip, MITM_FORME=ajout (un membre cdx-temoin-ajout.js ajouté) ;
#   NF1C : consommateur de la copie de NF1 sous son « got: » ;
#   NF2  : FOD sous HS, MITM_FORME=racine (dossier racine de l'archive renommé) ;
#   NF3  : FOD sous HS, MITM_FORME=renomme (index.js renommé en index-cdx-temoin.js) ;
#   NF4  : FOD sous HS, mode sans gzip, MITM_OCTET=4 (premier octet de la date de l'en-tête gzip) ;
#   NF5  : FOD sous HS, mode sans gzip, MITM_OCTET=-1 (dernier octet de la fin gzip, longueur).
# Le certificat de banc et sa clé sont faits par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au journal ni
# dans git, et effacés en fin de script (heure au journal). Les commits des entrées git sont masqués par court() ; ils sont
# publics (dixième passe, P15).
# (note du 02/12/2026, après la relecture indépendante, sans changement de code : compare_nat appelle nix-store -q --hash
#  sur le chemin demandé même s'il est invalide ; pour NF3, l'appel a échoué et la ligne « NAR égal : non » est sans
#  valeur. Le « tunnel » d'un cas passé par proxy-mitm.py est un CONNECT au proxy à terminaison TLS)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch12; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J30=$F/resultats/cdx-temoin-npm-fetch-2.log
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$J30" | head -1 | awk '{print $NF}')
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
PP=18478; P=http://127.0.0.1:$PP; PJ=18479; Q=http://127.0.0.1:$PJ
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(is-positive\.git#)[0-9a-f]{7,40}|\1<commit>|g; s|(archive/)[0-9a-f]{40}|\1<commit>|g; s|(is-positive-)[0-9a-f]{7,40}|\1<commit>|g'; }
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
  echo "  proxy à terminaison TLS, mode ${3:-bit}${MITM_FORME:+, forme $MITM_FORME}${MITM_OCTET:+, octet $MITM_OCTET} : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
journal_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PJ" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
}
arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP "), $PJ $(ss -ltn | grep -c ":$PJ ")"; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
tunnels() { echo "$(grep -c ' OUVERT ' "$1") ; par cible : $(grep -o ' OUVERT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"; }
dv() { # source empreinte nom proxy
  nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$1\"; npmDepsHash = \"$2\"; nom = \"$3\"; proxy = \"$4\"; }).drvPath" 2>> "$O/eval.err"
}
dc() { # source nom empreinte-des-dépendances nom-des-dépendances proxy
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$5\"; }).drvPath" 2>> "$O/eval.err"
}
ecart_caches() { # copie témoin : fichiers du cache qui diffèrent
  diff -rq "$2/_cacache" "$1/_cacache" 2>&1 | sed -E "s|$2|TÉMOIN|g; s|$1|COPIE|g" | sed -E 's|(content-v2/sha[0-9]+/)[0-9a-f/]+|\1…|g; s|(index-v5/)[0-9a-f/]+|\1…|g' | sed 's/^/    | /'
}

h "mode $mode ; HS (journal $(basename "$J30")) : ${HS:-ABSENTE} ; NH (journal $(basename "$J3")) : $NH"
[ -n "$HS" ] || { echo "  ARRÊT : HS absente"; exit 1; }
h "source"
assembler npm npm_smoketest_lockfile3 "$T/src-sa" | sed 's/^/  /'
LA=$T/src-sa/package-lock.json
echo "  verrou SA égal à celui de la dixième passe : $(cmp -s "$LA" "$W/n-npm-fetch11/src-sa/package-lock.json" && echo oui || echo NON)"
RG=$(jq -r '.packages["node_modules/is-positive"].resolved' "$LA")
CM=${RG##*#}; CHEMIN=/kevva/is-positive/tar.gz/$CM
echo "  entrée git : $(echo "$RG" | court) ; chemin chez codeload : $(echo "$CHEMIN" | court) ; commit de 40 caractères : $([ ${#CM} = 40 ] && echo oui || echo NON) ; intégrité au verrou : $(jq -r '.packages["node_modules/is-positive"].integrity // "absente"' "$LA")"

h "dérivations"
declare -A DV
DV[nat]=$(dv "$T/src-sa" "$HS" nat "$Q")
for c in nf1 nf2 nf3 nf4 nf5; do DV[$c]=$(dv "$T/src-sa" "$HS" "$c" "$P"); done
for c in nat nf1 nf2 nf3 nf4 nf5; do [ -n "${DV[$c]}" ] || { echo "  $c : ÉVALUATION EN ÉCHEC"; exit 1; }; envj "${DV[$c]}" > "$O/$c.json"; done
echo "  NAT $(echo "${DV[nat]}" | court) ; NPM_FETCHER_VERSION « $(jq -r '.env.NPM_FETCHER_VERSION // "absente"' "$O/nat.json") »"
for c in nf1 nf2 nf3 nf4 nf5; do echo "  $(echo "$c" | tr a-z A-Z) $(echo "${DV[$c]}" | court) ; ne diffère de NAT que par : $(diffenv "$O/nat.json" "$O/$c.json")"; done
for c in nat nf1 nf2 nf3 nf4 nf5; do echo "  sortie attendue de $c sous HS : $(etat "$(fixe "$HS" "$c")")"; done
DTC=$(dc "$T/src-sa" nf1c "$FAUX" nf1 "$P"); envj "$DTC" > "$O/nf1c.json"
echo "  NF1C (sous l'empreinte fausse, pour la forme) : $(echo "$DTC" | court) ; NIX_NPM_FETCHER_VERSION « $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absente"' "$O/nf1c.json") »"
for c in nat nf1; do echo "  à sec, $c : « $(nix build --dry-run "${DV[$c]}^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-200 | sed 's/^/    | /'
echo "  ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP ") ; $PJ $(ss -ltn | grep -c ":$PJ ")"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/bon-cle.pem" -out "$C/bon.pem" -days 2 \
  -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:codeload.github.com,DNS:github.com,DNS:registry.yarnpkg.com,DNS:registry.npmjs.org" > "$O/openssl.out" 2>&1
echo "  certificat de banc : openssl code $? ; clé : droits $(stat -c %a "$C/bon-cle.pem") ; dossier : droits $(stat -c %a "$C")"
echo "  proxy-mitm.py, forme ajout, sans réseau : démarrage et arrêt"
MITM_FORME=ajout mitm_lancer "$O/mitm-essai.log" "$CHEMIN" gzip
arreter; echo "  journal de l'essai : $(head -1 "$O/mitm-essai.log" | court)"
[ "$mode" = lancer ] || { h "fin du mode sec"; rm -rf "$C"; echo "  dossier du certificat de banc effacé : $([ -e "$C" ] && echo NON || echo oui)"; exit 0; }

construire() { # cas dérivation préfixe
  local debut r
  debut=$(date +%s)
  timeout 960 nix build -L --no-link --print-out-paths "$2^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; sortie $(court < "$O/$1.out" | tr '\n' ' '); « got: » $(empreinte_obtenue "$O/$1.log" || true) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/$1.log")"
  echo "  lignes préfixées : $(prefixees "$1" "$3" | wc -l) ; « failed to extract tarball » : $(prefixees "$1" "$3" | grep -c 'failed to extract tarball')"
  prefixees "$1" "$3" | grep -E '^warning|failed|error|Error|panick|tar|gzip|Caused' | awk '!vu[$0]++' | head -8 | court | cut -c1-260 | sed 's/^/    | /'
}
mitm_releve() { # journal
  echo "  proxy : CONNECT par cible : $(grep -o ' CONNECT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ') ; « ÉCHEC » $(grep -c ' ÉCHEC ' "$1") ; « REFUS » $(grep -c ' REFUS ' "$1") ; « TLS-CLIENT-ÉCHEC » $(grep -c ' TLS-CLIENT-ÉCHEC ' "$1") ; « NON-ALTÉRÉ » $(grep -c ' NON-ALTÉRÉ ' "$1")"
  grep -E ' (ALTÉRÉ|MEMBRE|FORME|OCTET|NON-ALTÉRÉ|REDIR) ' "$1" | cut -d' ' -f2- | sed 's/ sha1 .*//' | court | cut -c1-240 | sed 's/^/  | /'
  grep -E ' RÉP codeload.github.com ' "$1" | cut -d' ' -f2- | sed 's/ sha1 .*//' | court | cut -c1-220 | sed 's/^/  | /'
}
compare_nat() { # sortie
  if [ -e "$1" ] && [ -e "$ST" ]; then echo "  contenu égal à la sortie de NAT : $(diff -rq "$ST" "$1" > /dev/null 2>&1 && echo OUI || echo non) ; NAR égal : $([ "$(nix-store -q --hash "$1")" = "$(nix-store -q --hash "$ST")" ] && echo oui || echo non)"; fi
}

h "NAT : FOD sous HS, verrou SA, à travers le proxy journal"
journal_lancer "$O/journal-nat.log"
construire nat "${DV[nat]}" cdx-temoin-n-npm-nat-npm-deps
arreter
echo "  tunnels ouverts : $(tunnels "$O/journal-nat.log")"
ST=$(fixe "$HS" nat); echo "  sortie sous HS $(echo "$ST" | court) : $(etat "$ST")"
GT=$(empreinte_obtenue "$O/nat.log" || true)
if [ -n "$GT" ] && [ "$GT" != "$HS" ]; then
  echo "  HS NON REPRODUITE : « got: » de NAT $GT ; les cas NF sont réévalués sous cette empreinte"
  HS=$GT; for c in nf1 nf2 nf3 nf4 nf5; do DV[$c]=$(dv "$T/src-sa" "$HS" "$c" "$P"); done
  ST=$(fixe "$HS" nat); echo "  copie de NAT sous « got: » $(echo "$ST" | court) : $(etat "$ST")"
fi

h "NF1 : FOD sous HS, archive de is-positive, membre ajouté (mode gzip, MITM_FORME=ajout)"
MITM_FORME=ajout mitm_lancer "$O/mitm-nf1.log" "$CHEMIN" gzip
construire nf1 "${DV[nf1]}" cdx-temoin-n-npm-nf1-npm-deps
arreter; mitm_releve "$O/mitm-nf1.log"
G1=$(empreinte_obtenue "$O/nf1.log" || true)
echo "  « got: » ${G1:-absent} ; égal à HS : $([ "$G1" = "$HS" ] && echo OUI || echo non)"
q=$(fixe "$HS" nf1); echo "  chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"
if [ -n "$G1" ]; then
  S1=$(fixe "$G1" nf1); echo "  copie sous « got: » $(echo "$S1" | court) : $(etat "$S1")"
  echo "  fichiers du cache qui diffèrent de la sortie de NAT :"; ecart_caches "$S1" "$ST"
  h "NF1C : consommateur de la copie de NF1"
  DTC=$(dc "$T/src-sa" nf1c "$G1" nf1 "$P"); envj "$DTC" > "$O/nf1c.json"
  echo "  NF1C : $(echo "$DTC" | court) ; npmDeps égal à la copie de NF1 : $([ "$(jq -r .env.npmDeps "$O/nf1c.json")" = "$S1" ] && echo oui || echo NON)"
  construire nf1c "$DTC" "$(jq -r '.env.pname' "$O/nf1c.json")"
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Installing dependencies' 'seems to be corrupted' 'ENOTCACHED' 'EINTEGRITY' 'npm error'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees nf1c "$(jq -r '.env.pname' "$O/nf1c.json")" | grep -c -- "$m")"
  done
  s=$(nix-store -q --outputs "$DTC"); echo "  sortie $(echo "$s" | court) : $(etat "$s")"
  d=$s/node_modules/is-positive
  echo "  node_modules/is-positive : $([ -d "$d" ] && echo "présent, fichiers $(cd "$d" 2> /dev/null && ls -A | tr '\n' ' ')" || echo absent)"
  [ -f "$d/cdx-temoin-ajout.js" ] && echo "  cdx-temoin-ajout.js : $(stat -c %s "$d/cdx-temoin-ajout.js") octets ; contenu « $(cat "$d/cdx-temoin-ajout.js") »"
fi

for c in nf2 nf3; do
  f=$([ "$c" = nf2 ] && echo racine || echo renomme)
  h "$(echo "$c" | tr a-z A-Z) : FOD sous HS, archive de is-positive, MITM_FORME=$f (mode gzip)"
  MITM_FORME=$f mitm_lancer "$O/mitm-$c.log" "$CHEMIN" gzip
  construire "$c" "${DV[$c]}" "cdx-temoin-n-npm-$c-npm-deps"
  arreter; mitm_releve "$O/mitm-$c.log"
  g=$(empreinte_obtenue "$O/$c.log" || true)
  q=$(fixe "$HS" "$c"); echo "  « got: » ${g:-absent} ; chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"
  compare_nat "$q"
  if [ -n "$g" ]; then s=$(fixe "$g" "$c"); echo "  copie sous « got: » $(echo "$s" | court) : $(etat "$s")"; echo "  fichiers du cache qui diffèrent de la sortie de NAT :"; ecart_caches "$s" "$ST"; fi
done
for c in nf4 nf5; do
  o=$([ "$c" = nf4 ] && echo 4 || echo -1)
  h "$(echo "$c" | tr a-z A-Z) : FOD sous HS, archive de is-positive, MITM_OCTET=$o (mode sans gzip)"
  MITM_OCTET=$o mitm_lancer "$O/mitm-$c.log" "$CHEMIN"
  construire "$c" "${DV[$c]}" "cdx-temoin-n-npm-$c-npm-deps"
  arreter; mitm_releve "$O/mitm-$c.log"
  g=$(empreinte_obtenue "$O/$c.log" || true)
  q=$(fixe "$HS" "$c"); echo "  « got: » ${g:-absent} ; chemin demandé sous HS $(echo "$q" | court) : $(etat "$q")"
  compare_nat "$q"
done

rm -rf "$C"; echo "  dossier du certificat de banc effacé à $(date -u +%FT%TZ) : $([ -e "$C" ] && echo NON || echo oui)"
h "fin"
