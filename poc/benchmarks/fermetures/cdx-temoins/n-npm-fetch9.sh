#!/usr/bin/env bash
# Bornes restantes, huitième passe, npm (01/12/2026). Usage : n-npm-fetch9.sh sec|lancer
# Trois restes de la septième passe, sans privilège :
#   - le code EINTEGRITY lui-même, absent du journal de Nix (NIC1) :
#       NE0 : NV9 rejouée telle quelle (même dérivation, empreinte réelle NH, proxy-mitm.py en mode gzip sur l'archive de
#             debug), pour refaire la copie au contenu altéré sous G9 ; condition de NE1 et NE2 : « got: » égal à G9 ;
#       NE1 : NIC1 avec le journal complet de npm (npm-consommateur.nix, journalComplet = true : npm_config_loglevel=silly
#             et fichiers _logs écrits au journal de Nix sur un échec) ;
#       NE2 : lecture de la copie sous G9 par le cacache livré dans npm (npm-integrite.js), à l'intégrité de debug dans le
#             verrou, comme la lecture que fait pacote, et à l'intégrité d'une autre entrée (témoin) ;
#   - une entrée du registre sans resolved (debug, intégrité gardée) :
#       NR0 : FOD sous l'empreinte fausse, à travers proxy-journal.py ;
#       NRC : consommateur, npmDeps = la copie de NR0 sous son « got: » ;
#       IR0 : importNpmLock (npm.nix) évalué sur ce verrou, sans construction ;
#   - une entrée sans intégrité dans un verrou qui a une entrée git : le verrou du scénario npm_smoketest_lockfile3 du
#     corpus (is-positive en git+ssh, récupéré par prefetch-npm-deps sur codeload pendant la lecture du verrou, parse/mod.rs
#     l. 140 à 142), intégrité de node_modules/debug retirée :
#       NG1 : FOD sous l'empreinte fausse, à travers proxy-journal.py.
# Le certificat de banc et sa clé sont faits par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au journal ni
# dans git, et effacés en fin de script (heure au journal). Les comptes ne portent que sur les lignes du journal de Nix
# préfixées par le nom de la dérivation sans version (Nix répète la fin du journal dans son message d'erreur).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch9; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J8=$F/resultats/cdx-temoin-n-npm-fetch8-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
G9A=$(grep -o 'G9 : sha256-[^ ]*' "$J8" | head -1 | awk '{print $3}')
PP=18462; P=http://127.0.0.1:$PP; PJ=18465; Q=http://127.0.0.1:$PJ
A=/debug/-/debug-4.3.4.tgz; U=https://registry.npmjs.org$A
NM=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/lib/node_modules/npm/node_modules
NODE=/nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3/bin/node
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s)"; else echo "absent, $v"; fi
}
mitm_lancer() { # journal [chemin à altérer]
  : > "$1"; python3 -I "$D/proxy-mitm.py" "$PP" "$1" "$C/bon.pem" "$C/bon-cle.pem" ${2:+"$2" gzip} & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy à terminaison TLS$([ -n "${2:-}" ] && echo ", mode gzip sur $2") : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
journal_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PJ" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PJ " && break; sleep 0.1; done
  echo "  proxy journal (tunnel, TLS de bout en bout) : port $PJ à l'écoute : $(ss -ltn | grep -c ":$PJ ")"
}
arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP "), $PJ $(ss -ltn | grep -c ":$PJ ")"; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
tunnels() { echo "$(grep -c ' OUVERT ' "$1") ; par cible : $(grep -o ' OUVERT [^ ]*' "$1" | awk '{print $2}' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"; }
chemin_cache() { python3 -I -c 'import base64, sys
a, b = sys.argv[1].split()[0].split("-", 1); h = base64.b64decode(b).hex(); print(f"{a}/{h[:2]}/{h[2:4]}/{h[4:]}")' "$1"; }
dv() { # source empreinte nom proxy
  nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$1\"; npmDepsHash = \"$2\"; nom = \"$3\"; proxy = \"$4\"; }).drvPath" 2>> "$O/eval.err"
}
dc() { # source nom empreinte-des-dépendances nom-des-dépendances [journalComplet]
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$P\"; ${5:+journalComplet = true;} }).drvPath" 2>> "$O/eval.err"
}

h "mode $mode ; NH (journal $(basename "$J3")) : $NH ; G9 de la septième passe (journal $(basename "$J8")) : $G9A"
h "sources"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de la septième passe : $(cmp -s "$L" "$W/n-npm-fetch8/src/package-lock.json" && echo oui || echo NON)"
cp -a "$T/src" "$T/src-nr"; chmod -R u+w "$T/src-nr"; LR=$T/src-nr/package-lock.json
jq --indent 2 'del(.packages["node_modules/debug"].resolved)' "$L" > "$LR.neuf" && mv "$LR.neuf" "$LR"
echo "  verrou NR : entrées hors racine $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$LR") ; sans resolved $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.resolved // "") == "")] | map(.key) | join(" ")' "$LR") ; intégrité de debug gardée : $(jq -r '.packages["node_modules/debug"].integrity | .[0:7]' "$LR") ; égal au verrou d'origine une fois resolved de debug retiré des deux : $([ "$(jq -S 'del(.packages["node_modules/debug"].resolved)' "$L")" = "$(jq -S . "$LR")" ] && echo oui || echo NON) ; autres fichiers identiques : $(diff -rq --exclude=package-lock.json "$T/src" "$T/src-nr" > /dev/null && echo oui || echo NON)"
assembler npm npm_smoketest_lockfile3 "$T/src-sg" | sed 's/^/  /'
LG=$T/src-sg/package-lock.json; cp "$LG" "$O/verrou-sg-origine.json"
jq --indent 2 'del(.packages["node_modules/debug"].integrity)' "$O/verrou-sg-origine.json" > "$LG"
echo "  verrou SG : entrées hors racine $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$LG") ; entrées git : $(jq -r '[.packages | to_entries[] | select((.value.resolved // "") | startswith("git"))] | map(.key) | join(" ")' "$LG") ; entrées du registre (https) sans intégrité : $(jq -r '[.packages | to_entries[] | select(((.value.resolved // "") | startswith("http")) and (.value.integrity // "") == "")] | map(.key) | join(" ")' "$LG") ; égal au verrou du corpus une fois l'intégrité de debug retirée des deux : $([ "$(jq -S 'del(.packages["node_modules/debug"].integrity)' "$O/verrou-sg-origine.json")" = "$(jq -S . "$LG")" ] && echo oui || echo NON)"
echo "  hôtes des adresses du verrou SG : $(jq -r '.packages | to_entries[] | .value.resolved // empty' "$LG" | grep -o '^[a-z+]*://[^/]*' | sed -E 's|^[a-z+]*://([^@]*@)?||' | sort | uniq -c | awk '{print $2 " " $1}' | tr '\n' ' ')"
ID=$(jq -r '.packages["node_modules/debug"].integrity' "$L")
# (corrigé le 01/12/2026 après le passage à sec n-npm-fetch9-sec-1 : aucune autre entrée de ce verrou n'a d'intégrité
#  sha512 ; le témoin est la première entrée, autre que debug, qui a une intégrité, quel qu'en soit l'algorithme)
TM=$(jq -r '[.packages | to_entries[] | select(.key != "" and .key != "node_modules/debug" and (.value.integrity // "") != "")][0] | "\(.key) \(.value.integrity)"' "$L")
echo "  intégrité de debug dans le verrou : ${ID:0:24}… ; chemin au cache : $(chemin_cache "$ID" | cut -c1-24)… ; entrée témoin pour NE2 : ${TM%% *}"

h "dérivations"
D9=$(dv "$T/src" "$NH" ni1 "$P"); DR0=$(dv "$T/src-nr" "$FAUX" nr0 "$Q"); DG1=$(dv "$T/src-sg" "$FAUX" ng1 "$Q")
echo "  NE0 : $(echo "$D9" | court) ; égale à la NV9 de la septième passe (préfixe du journal) : $(grep -qF "NV9 : $(echo "$D9" | court | cut -d- -f1)" "$J8" && echo oui || echo NON)"
echo "  NR0 : $(echo "$DR0" | court) ; NG1 : $(echo "$DG1" | court)"
DE1=$(dc "$T/src" ne1 "$G9A" ni1 oui); DN1=$(dc "$T/src" nic1 "$G9A" ni1)
envj "$DN1" > "$O/nic1.json"; envj "$DE1" > "$O/ne1.json"
echo "  NIC1 recalculée : $(echo "$DN1" | court) ; égale à celle du journal (préfixe) : $(grep -qF "NIC1 : $(echo "$DN1" | court | cut -d- -f1)" "$J8" && echo oui || echo NON)"
echo "  NE1 (sous G9 de la septième passe) : $(echo "$DE1" | court) ; clés d'env qui diffèrent de NIC1 : $(diffenv "$O/nic1.json" "$O/ne1.json") ; npm_config_loglevel « $(jq -r '.env.npm_config_loglevel // "absente"' "$O/ne1.json") »"
for d in "$D9" "$DR0" "$DG1"; do echo "  à sec, $(echo "$d" | court) : « $(nix build --dry-run "$d^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
echo "  copie de G9 de la septième passe $(echo "$(fixe "$G9A" ni1)" | court) : $(etat "$(fixe "$G9A" ni1)")"
echo "  stderr de nix eval (lignes distinctes) :"; sort -u "$O/eval.err" | court | cut -c1-200 | sed 's/^/    | /'
echo "  ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP ") ; $PJ $(ss -ltn | grep -c ":$PJ ")"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/bon-cle.pem" -out "$C/bon.pem" -days 2 \
  -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:registry.yarnpkg.com,DNS:registry.npmjs.org" > "$O/openssl.out" 2>&1
echo "  certificat de banc : openssl code $? ; clé : droits $(stat -c %a "$C/bon-cle.pem") ; dossier : droits $(stat -c %a "$C")"
h "témoin sans réseau du mode gzip de proxy-mitm.py (après l'ajout de MITM_REDIR)"
python3 -I "$D/proxy-mitm-essai-gzip.py" "$D/proxy-mitm.py"
[ "$mode" = lancer ] || { h "fin du mode sec"; rm -rf "$C"; exit 0; }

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
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Fixing lockfile' 'Making cache writable' 'Installing dependencies' 'seems to be corrupted' 'no local data for' 'EINTEGRITY' 'integrity checksum failed' 'Integrity verification failed' 'ENOTCACHED' 'npm error' 'npm failed to install dependencies' 'npm-journal-fichier:' 'npm-journal:'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$n" | grep -c -- "$m")"
  done
  prefixees "$1" "$n" | grep -E 'seems to be corrupted|no local data|npm error|npm warn|EINTEGRITY|ENOTCACHED|integrity|npm-journal-fichier|verbose stack|error code' | awk '!vu[$0]++' | head -16 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$2")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")$([ -f "$s/node_modules/debug/package.json" ] && echo " ; debug $(jq -r .version "$s/node_modules/debug/package.json")")"
}

h "NE0 : NV9 rejouée, empreinte réelle NH, à travers le proxy en mode gzip"
mitm_lancer "$O/mitm-ne0.log" "$A"
construire ne0 "$D9" cdx-temoin-n-npm-ni1-npm-deps
arreter
G9=$(empreinte_obtenue "$O/ne0.log" || true)
echo "  « got: » ${G9:-absent} ; égal au G9 de la septième passe : $([ "$G9" = "$G9A" ] && echo oui || echo NON) ; égal à NH : $([ "$G9" = "$NH" ] && echo OUI || echo non)"
grep -E ' (ALTÉRÉ|MEMBRE|NON-ALTÉRÉ) ' "$O/mitm-ne0.log" | cut -d' ' -f2- | cut -c1-200 | sed 's/^/  | /'
g9=$(fixe "$G9A" ni1); echo "  copie sous G9 $(echo "$g9" | court) : $(etat "$g9") ; dériveur égal à NE0 : $([ "$(nix-store -q --deriver "$g9" 2> /dev/null)" = "$D9" ] && echo oui || echo NON)"
OKE=$([ "$G9" = "$G9A" ] && nix path-info "$g9" > /dev/null 2>&1 && echo oui || echo non)
echo "  condition de NE1 et NE2 (« got: » égal au G9 de la septième passe, copie valide) : $OKE"

if [ "$OKE" = oui ]; then
  h "NE2 : lecture de la copie sous G9 par le cacache de npm"
  p=$g9/_cacache/content-v2/$(chemin_cache "$ID")
  echo "  fichier au chemin de l'intégrité de debug : $([ -f "$p" ] && echo "présent, $(stat -c %s "$p") octets, sha512 $(sha512sum "$p" | cut -c1-16)…" || echo absent)"
  (cd "$O" && "$NODE" "$D/npm-integrite.js" "$NM" "$g9/_cacache" "$ID" "${TM#* }" 2>&1) | court | cut -c1-400 | sed 's/^/  | /'
  echo "  copie sous G9 après NE2 : $(etat "$g9")"
  h "NE1 : NIC1 avec le journal complet de npm"
  construire_c ne1 "$DE1"
  echo "  lignes « npm-journal: » qui nomment debug : $(prefixees ne1 cdx-temoin-n-npm-ne1 | grep '^npm-journal: ' | grep -c 'debug')"
  prefixees ne1 cdx-temoin-n-npm-ne1 | grep '^npm-journal: ' | grep -E 'tarball|debug@|ENOTCACHED|EINTEGRITY|integrity|stack|code' | awk '!vu[$0]++' | head -14 | court | cut -c1-300 | sed 's/^/    | /'
  echo "  copie sous G9 après NE1 : $(etat "$g9")"
else
  h "NE1 et NE2 non lancées : condition de NE0 non remplie"
fi

h "NR0 : verrou sans resolved pour debug, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-nr0.log"
construire nr0 "$DR0" cdx-temoin-n-npm-nr0-npm-deps
arreter
GR0=$(empreinte_obtenue "$O/nr0.log" || true)
echo "  tunnels ouverts : $(tunnels "$O/journal-nr0.log") ; « got: » ${GR0:-absent} ; égal à NH : $([ "$GR0" = "$NH" ] && echo OUI || echo non)"
prefixees nr0 cdx-temoin-n-npm-nr0-npm-deps | grep -E '^warning|resolved|panick|error' | awk '!vu[$0]++' | head -8 | court | cut -c1-260 | sed 's/^/    | /'
if [ -n "$GR0" ]; then
  r0=$(fixe "$GR0" nr0)
  echo "  copie sous « got: » $(echo "$r0" | court) : $(etat "$r0") ; fichiers de contenu : $(find "$r0/_cacache/content-v2" -type f 2> /dev/null | wc -l) (copie sous G9 : $(find "$g9/_cacache/content-v2" -type f 2> /dev/null | wc -l)) ; contenu à l'intégrité de debug : $([ -f "$r0/_cacache/content-v2/$(chemin_cache "$ID")" ] && echo PRÉSENT || echo absent) ; verrou de la copie égal au verrou NR : $(cmp -s "$r0/package-lock.json" "$LR" && echo oui || echo NON)"
  h "NRC : consommateur, npmDeps = la copie de NR0"
  DRC=$(dc "$T/src-nr" nrc "$GR0" nr0); envj "$DRC" > "$O/nrc.json"
  echo "  NRC : $(echo "$DRC" | court) ; npmDeps égal à la copie de NR0 : $([ "$(jq -r '.env.npmDeps' "$O/nrc.json")" = "$r0" ] && echo oui || echo NON)"
  construire_c nrc "$DRC"
  prefixees nrc cdx-temoin-n-npm-nrc | grep -E 'registry.npmjs.org/debug|only-if-cached' | awk '!vu[$0]++' | head -4 | court | cut -c1-300 | sed 's/^/    | /'
fi

h "IR0 : importNpmLock (npm.nix) évalué sur le verrou NR, sans construction"
nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$T/src-nr\"; }).deps.drvPath" > "$O/ir0.out" 2> "$O/ir0.err"; r=$?
echo "  IR0 : code $r ; $(court < "$O/ir0.out") ; stderr : $(grep -c . "$O/ir0.err") ligne(s)"
sed 's/\x1b\[[0-9;]*m//g' "$O/ir0.err" | grep -E '^error|resolved|attribute' | awk '!vu[$0]++' | head -6 | court | cut -c1-220 | sed 's/^/    | /'

h "NG1 : verrou du corpus avec une entrée git, intégrité de debug retirée, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-ng1.log"
construire ng1 "$DG1" cdx-temoin-n-npm-ng1-npm-deps
arreter
echo "  tunnels ouverts : $(tunnels "$O/journal-ng1.log")"
for m in 'non-git dependencies should have associated integrity' 'panicked' 'hash mismatch' 'is-positive' 'codeload'; do printf '    « %s » (lignes préfixées) : %s\n' "$m" "$(prefixees ng1 cdx-temoin-n-npm-ng1-npm-deps | grep -c "$m")"; done
prefixees ng1 cdx-temoin-n-npm-ng1-npm-deps | grep -E 'panick|integrity|error|Error|warning' | awk '!vu[$0]++' | head -8 | court | cut -c1-260 | sed 's/^/    | /'
q=$(fixe "$FAUX" ng1); echo "  chemin demandé $(echo "$q" | court) : $(etat "$q")"

rm -rf "$C"; echo "  dossier du certificat de banc effacé à $(date -u +%FT%TZ) : $([ -e "$C" ] && echo NON || echo oui)"
h "fin"
