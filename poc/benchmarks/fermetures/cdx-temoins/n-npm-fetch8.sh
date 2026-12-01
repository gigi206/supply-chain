#!/usr/bin/env bash
# Bornes restantes, septième passe, npm (01/12/2026). Usage : n-npm-fetch8.sh sec|lancer
# Deux bornes de la sixième passe :
#   - le contrôle d'intégrité de npm seul, sur une archive altérée qui reste un gzip et un tar valides : NC1 avait échoué
#     sur debug, mais tar signalait d'abord une erreur de zlib (archive altérée octet par octet, cinquième passe) ;
#   - une entrée du verrou sans intégrité.
# Essais :
#   T8   : témoin avec réseau : debug-4.3.4.tgz tiré directement, puis à travers proxy-mitm.py en mode gzip (membre .js
#          altéré d'un bit, archive recompressée) ; comparaison par npm-gzip-controle.py. NV9 et NIC1 ne sont lancées que
#          si l'archive altérée se décompresse, se lit, et ne diffère que d'un octet, dans les données d'un membre .js ;
#   NS0  : FOD de npm-fetch-proxy.nix sous l'empreinte fausse, verrou du scénario, à travers proxy-journal.py ;
#   NS1  : la même, verrou sans l'intégrité de debug (seule différence du verrou) ;
#   IL0, IL1 : importNpmLock (npm.nix) évalué sur ces deux verrous, sans construction ;
#   NV9  : FOD de npm-fetch-proxy.nix sous l'empreinte réelle NH, nom neuf, à travers proxy-mitm.py en mode gzip ;
#   NC0  : consommateur (npm-consommateur.nix) sous NH, témoin positif ;
#   NIC1 : le même consommateur, npmDeps remplacé par la FOD de NV9 sous son « got: » (G9) ; lancé seulement si ce chemin
#          est valide (Nix garde valide sous le vrai hash la copie d'une FOD refusée : E5 et NV8, sixième passe).
# Le certificat de banc et sa clé sont faits à chaque lancement par openssl sous ~/.cache (dossier 700, clé 600), jamais
# écrits au journal ni dans git. Les comptes ne portent que sur les lignes du journal de Nix préfixées par le nom de la
# dérivation sans version (Nix répète la fin du journal dans son message d'erreur).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch8; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J6=$F/resultats/cdx-temoin-n-npm-fetch6-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
G5=$(grep -o '« got: » sha256-[^ ]*' "$J6" | head -1 | awk '{print $4}')
PP=18462; P=http://127.0.0.1:$PP; PJ=18465; Q=http://127.0.0.1:$PJ
A=/debug/-/debug-4.3.4.tgz; U=https://registry.npmjs.org$A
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
certificat() {
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/bon-cle.pem" -out "$C/bon.pem" -days 2 \
    -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:registry.yarnpkg.com,DNS:registry.npmjs.org" > "$O/openssl.out" 2>&1
  local r=$?; chmod 600 "$C/bon-cle.pem"
  echo "  certificat de banc : openssl code $r ; $(openssl x509 -in "$C/bon.pem" -noout -subject 2>&1) ; clé : droits $(stat -c %a "$C/bon-cle.pem") ; dossier : droits $(stat -c %a "$C")"
}
dv() { # source empreinte nom proxy
  nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$1\"; npmDepsHash = \"$2\"; nom = \"$3\"; proxy = \"$4\"; }).drvPath" 2>> "$O/eval.err"
}
dc() { # source nom [empreinte des dépendances, nom des dépendances]
  local x=""; [ -n "${3:-}" ] && x="depsHash = \"$3\"; depsNom = \"$4\"; proxy = \"$P\";"
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$1\"; npmDepsHash = \"$NH\"; nom = \"$2\"; $x }).drvPath" 2>> "$O/eval.err"
}

h "mode $mode ; NH (journal $(basename "$J3")) : $NH ; G5 (journal $(basename "$J6")) : $G5"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json; LN=$T/src-ns/package-lock.json
echo "  verrou identique à celui de la sixième passe : $(cmp -s "$L" "$W/n-npm-fetch7/src/package-lock.json" && echo oui || echo NON) ; lockfileVersion $(jq -r .lockfileVersion "$L") ; entrées hors racine $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$L") ; sans intégrité $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.integrity // "") == "")] | length' "$L")"
cp -a "$T/src" "$T/src-ns"; chmod -R u+w "$T/src-ns"
python3 -I - "$LN" << 'FIN'
import json, sys
p = sys.argv[1]
v = json.load(open(p))
del v["packages"]["node_modules/debug"]["integrity"]
open(p, "w").write(json.dumps(v, indent=2, ensure_ascii=False) + "\n")
FIN
echo "  verrou NS : entrées sans intégrité $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.integrity // "") == "")] | map(.key) | join(" ")' "$LN") ; égal au verrou d'origine une fois l'intégrité de debug retirée des deux : $([ "$(jq -S 'del(.packages["node_modules/debug"].integrity)' "$L")" = "$(jq -S . "$LN")" ] && echo oui || echo NON) ; autres fichiers de la source identiques : $(diff -rq --exclude=package-lock.json "$T/src" "$T/src-ns" > /dev/null && echo oui || echo NON)"
DS0=$(dv "$T/src" "$FAUX" ns0 "$Q"); DS1=$(dv "$T/src-ns" "$FAUX" ns1 "$Q"); D9=$(dv "$T/src" "$NH" ni1 "$P"); D5=$(dv "$T/src" "$NH" nv5 "$P")
echo "  NS0 : $(echo "$DS0" | court) ; NS1 : $(echo "$DS1" | court) ; NV9 : $(echo "$D9" | court)"
envj "$DS0" > "$O/ns0.json"; envj "$DS1" > "$O/ns1.json"; envj "$D9" > "$O/nv9.json"; envj "$D5" > "$O/nv5.json"
echo "  clés d'env qui diffèrent entre NS0 et NS1 : $(diffenv "$O/ns0.json" "$O/ns1.json") ; SSL_CERT_FILE de NS0 : $(jq -r '.env.SSL_CERT_FILE' "$O/ns0.json" | court)"
echo "  clés d'env qui diffèrent entre NV5 (recalculée) et NV9 : $(diffenv "$O/nv5.json" "$O/nv9.json") ; NV5 égale à celle du journal $(basename "$J6") : $(grep -qF "NV5 : $D5" "$J6" && echo oui || echo NON) ; SSL_CERT_FILE de NV9 : $(jq -r '.env.SSL_CERT_FILE' "$O/nv9.json")"
DC0=$(dc "$T/src" nc0)
echo "  NC0 : $(echo "$DC0" | court) ; égale à la NC0 de la sixième passe (préfixe du journal n-npm-fetch7-1) : $(grep -qF "NC0 : $(echo "$DC0" | court | cut -d- -f1)" "$F/resultats/cdx-temoin-n-npm-fetch7-1.log" && echo oui || echo NON) ; npmDeps $(nix derivation show "$DC0" | jq -r '.derivations | to_entries[0].value.env.npmDeps' | court)"
for d in "$DS0" "$DS1" "$D9" "$DC0"; do echo "  à sec, $(echo "$d" | court) : « $(nix build --dry-run "$d^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
echo "  ports à l'écoute : $PP $(ss -ltn | grep -c ":$PP ") ; $PJ $(ss -ltn | grep -c ":$PJ ")"
echo "  adresse à altérer dans le verrou : $(jq -r --arg u "$U" '[.packages | to_entries[] | select(.value.resolved == $u)] | length' "$L") entrée(s)"
certificat
h "témoin sans réseau du mode gzip de proxy-mitm.py"
python3 -I "$D/proxy-mitm-essai-gzip.py" "$D/proxy-mitm.py"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "T8 : témoin avec réseau, $A tirée directement puis à travers le proxy en mode gzip"
I=$(jq -r --arg u "$U" '[.packages | to_entries[] | select(.value.resolved == $u) | .value.integrity][0]' "$L")
c=$(curl -sS -o "$O/t8-ref.tgz" -w '%{http_code}' "$U" 2> "$O/t8-ref.err"); echo "  directe : curl code $? ; statut $c"
mitm_lancer "$O/mitm-t8.log" "$A"
c=$(curl -sS -o "$O/t8-alt.tgz" -w '%{http_code}' --cacert "$C/bon.pem" -x "$P" "$U" 2> "$O/t8-alt.err"); echo "  à travers le proxy : curl code $? ; statut $c"
arreter
grep -E ' (ALTÉRÉ|MEMBRE|NON-ALTÉRÉ) ' "$O/mitm-t8.log" | cut -d' ' -f2- | cut -c1-200 | sed 's/^/  | /'
python3 -I "$D/npm-gzip-controle.py" "$O/t8-ref.tgz" "$O/t8-alt.tgz" "$I" | tee "$O/t8-controle.txt"
echo "  corps reçu par curl égal au corps ALTÉRÉ du journal : $(grep -q " ALTÉRÉ .* sha512 $(openssl dgst -sha512 -r "$O/t8-alt.tgz" | cut -d' ' -f1)$" "$O/mitm-t8.log" && echo oui || echo NON)"
OK8=non
grep -q 'octets différents entre les tar décompressés : 1$' "$O/t8-controle.txt" && grep -q 'données de .*\.js, octet' "$O/t8-controle.txt" \
  && grep -q 'altérée : .* gzip décompresse en entier : oui .* tarfile lit : oui' "$O/t8-controle.txt" && OK8=oui
echo "  condition de NV9 et NIC1 (un seul octet, dans les données d'un .js, gzip et tar valides) : $OK8"

construire() { # cas dérivation nom-de-dérivation
  local debut r
  debut=$(date +%s)
  timeout 960 nix build -L --no-link --print-out-paths "$2^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; sortie $(court < "$O/$1.out" | tr '\n' ' '); « got: » $(empreinte_obtenue "$O/$1.log" || true) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/$1.log")"
  echo "  lignes préfixées : $(prefixees "$1" "$3" | wc -l)"
}
h "NS0 : verrou du scénario, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-ns0.log"
construire ns0 "$DS0" cdx-temoin-n-npm-ns0-npm-deps
arreter
echo "  tunnels ouverts : $(grep -c ' OUVERT ' "$O/journal-ns0.log") ; « got: » égal à NH : $([ "$(empreinte_obtenue "$O/ns0.log")" = "$NH" ] && echo oui || echo NON)"
h "NS1 : verrou sans l'intégrité de debug, empreinte fausse, à travers le proxy journal"
journal_lancer "$O/journal-ns1.log"
construire ns1 "$DS1" cdx-temoin-n-npm-ns1-npm-deps
arreter
echo "  tunnels ouverts : $(grep -c ' OUVERT ' "$O/journal-ns1.log")"
for m in 'non-git dependencies should have associated integrity' 'panicked' 'failed to parse data for' 'debug'; do printf '    « %s » (lignes préfixées) : %s\n' "$m" "$(prefixees ns1 cdx-temoin-n-npm-ns1-npm-deps | grep -c "$m")"; done
prefixees ns1 cdx-temoin-n-npm-ns1-npm-deps | grep -E 'panick|integrity|error|Error' | awk '!vu[$0]++' | head -6 | court | cut -c1-260 | sed 's/^/    | /'
q=$(fixe "$FAUX" ns1); echo "  chemin demandé $(echo "$q" | court) : $(etat "$q")"

h "IL0, IL1 : importNpmLock (npm.nix) évalué sur les deux verrous, sans construction"
for c in "il0:$T/src" "il1:$T/src-ns"; do
  n=${c%%:*}; s=${c#*:}
  nix eval --impure --raw --expr "(import $D/npm.nix { src = \"$s\"; }).deps.drvPath" > "$O/$n.out" 2> "$O/$n.err"; r=$?
  echo "  $n : code $r ; $(court < "$O/$n.out") ; « attribute 'integrity' missing » : $(grep -c "attribute 'integrity' missing" "$O/$n.err")"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$n.err" | grep -E "^error|attribute|integrity|at /nix/store/[a-z0-9]+-source/pkgs/build-support/node/import-npm-lock" | awk '!vu[$0]++' | head -6 | court | cut -c1-220 | sed 's/^/    | /'
done

if [ "$OK8" = oui ]; then
  h "NV9 : verrou du scénario, empreinte réelle NH, nom neuf, à travers le proxy en mode gzip"
  mitm_lancer "$O/mitm-nv9.log" "$A"
  construire nv9 "$D9" cdx-temoin-n-npm-ni1-npm-deps
  arreter
  G9=$(empreinte_obtenue "$O/nv9.log" || true)
  echo "  G9 : ${G9:-absente} ; égale à NH : $([ "$G9" = "$NH" ] && echo OUI || echo non) ; égale à G5 : $([ "$G9" = "$G5" ] && echo OUI || echo non)"
  grep -E ' (ALTÉRÉ|MEMBRE|NON-ALTÉRÉ) ' "$O/mitm-nv9.log" | cut -d' ' -f2- | cut -c1-200 | sed 's/^/  | /'
  echo "  « nv-proxy: » $(prefixees nv9 cdx-temoin-n-npm-ni1-npm-deps | grep -c '^nv-proxy: ')"
  if [ -n "$G9" ]; then
    g9=$(fixe "$G9" ni1)
    echo "  chemin de G9 $(echo "$g9" | court) : $(etat "$g9") ; dériveur $(nix-store -q --deriver "$g9" 2> /dev/null | court) ; égal à NV9 : $([ "$(nix-store -q --deriver "$g9" 2> /dev/null)" = "$D9" ] && echo oui || echo NON)"
    python3 -I "$D/npm-mitm-analyse.py" "$L" "$O/mitm-nv9.log" "$([ -d "$g9/_cacache/content-v2" ] && echo "$g9/_cacache/content-v2" || echo -)" | tail -8
  fi
else
  h "NV9 et NIC1 non lancées : condition de T8 non remplie"; G9=""
fi

construire_c() { # cas dérivation
  local n s; n=$(jq -r '.env.pname' "$O/$1.json")
  construire "$1" "$2" "$n"
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Fixing lockfile' 'Making cache writable' 'Installing dependencies' 'seems to be corrupted' 'zlib' 'TAR_' 'EINTEGRITY' 'ENOTCACHED' 'npm error' 'npm failed to install dependencies'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$n" | grep -c "$m")"
  done
  prefixees "$1" "$n" | grep -E 'seems to be corrupted|npm error|npm warn|EINTEGRITY|ENOTCACHED|zlib|TAR_' | awk '!vu[$0]++' | head -14 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$2")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")$([ -f "$s/node_modules/debug/package.json" ] && echo " ; debug $(jq -r .version "$s/node_modules/debug/package.json") ; entrées de node_modules $(ls -A "$s/node_modules" | wc -l)")"
}
h "NC0 : consommateur, dépendances sous NH, témoin positif"
envj "$DC0" > "$O/nc0.json"
construire_c nc0 "$DC0"
h "NIC1 : consommateur, npmDeps = la FOD de NV9 sous G9"
if [ -n "$G9" ] && nix path-info "$(fixe "$G9" ni1)" > /dev/null 2>&1; then
  DI=$(dc "$T/src" nic1 "$G9" ni1); envj "$DI" > "$O/nic1.json"
  echo "  NIC1 : $(echo "$DI" | court) ; clés d'env qui diffèrent de NC0 : $(diffenv "$O/nc0.json" "$O/nic1.json") ; npmDeps égal au chemin de G9 : $([ "$(jq -r '.env.npmDeps' "$O/nic1.json")" = "$(fixe "$G9" ni1)" ] && echo oui || echo NON) ; à sec : « $(nix build --dry-run "$DI^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"
  construire_c nic1 "$DI"
  echo "  chemin de G9 après NIC1 : $(etat "$(fixe "$G9" ni1)")"
else
  echo "  NIC1 non lancée : pas de chemin valide sous G9"
fi
h "fin"
