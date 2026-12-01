#!/usr/bin/env bash
# Bornes restantes, sixième passe, npm (01/12/2026) : le « got: » de NV5 recopié comme empreinte, puis le consommateur.
# NV5 (cinquième passe) a rendu, sous l'empreinte réelle NH et à travers le proxy de banc qui altère debug-4.3.4.tgz, un
# « hash mismatch » dont le « got: » (G5) est l'empreinte du contenu altéré. Le crochet de buildNpmPackage dit lui-même,
# dans ce cas, de recopier la valeur « got: » dans npmDepsHash (npm-config-hook.sh, lecture L1 de n-bornes7-lecture-1).
# Usage : n-npm-fetch7.sh sec|lancer
#   NV8 : NV5 telle quelle (npm-fetch-proxy.nix sans changement, même nom), sous G5. La copie valide de NV5 sous G5 a été
#         effacée sur accord (932d4781) : NV8 récupère donc de nouveau, à travers le même proxy, qui altère la même archive.
#         Sous une empreinte qui n'est pas fausse, SSL_CERT_FILE vaut /no-cert-file.crt (fetchNpmDeps, lecture P1 de
#         n-bornes6-lecture3-1) et prefetch-npm-deps accepte le certificat de banc (lecture L5 de n-bornes5-lecture-1) ;
#   NC0 : le consommateur (npm-consommateur.nix) sur la FOD de npm-fetch.nix sous NH : témoin positif ;
#   NC1 : le même consommateur, npmDeps remplacé par la FOD de NV8 ; lancé seulement si le chemin de NV8 est valide.
# Le certificat de banc et sa clé sont faits à chaque lancement par openssl sous ~/.cache (dossier 700, clé 600), jamais
# écrits au journal ni dans git. Le mode sec vérifie la copie du scénario et les dérivations, fait le certificat et joue un
# témoin sans réseau (espace réseau neuf). Le mode lancer ajoute un témoin avec réseau sur l'archive à altérer, puis NV8,
# NC0 et NC1, chacun sous une garde de 960 s. Ne sont comptées que les lignes du journal de Nix préfixées par le nom de la
# dérivation (Nix répète la fin du journal dans son message d'erreur).
# (réécrit après le premier passage à sec, n-npm-fetch7-sec-1 : la NV7 de ce passage, sous l'empreinte fausse, avait le
#  paquet cacert pour SSL_CERT_FILE et aurait refait NV4, refus de certificat déjà mesuré ; elle est retirée. Le témoin sans
#  réseau de ce passage avait ses arguments décalés ; il est corrigé)
# (corrigé le 01/12/2026, après le journal n-npm-fetch7-1 : construire_c cherchait le préfixe « <name>> », avec la version « -0 », alors
#  que Nix préfixe les lignes par le nom sans version ; le journal n'a donc aucune ligne préfixée pour NC0 et NC1. Les
#  comptes sont faits sur les journaux bruts gardés par n-npm-fetch7-relecture.sh. construire_c prend maintenant pname)
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch7; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J6=$F/resultats/cdx-temoin-n-npm-fetch6-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
G5=$(grep -o '« got: » sha256-[^ ]*' "$J6" | head -1 | awk '{print $4}')
PP=18462; P=http://127.0.0.1:$PP
A=/debug/-/debug-4.3.4.tgz
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
etat() {
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(find "$p" -type f | wc -l) fichier(s), $(find "$p" -type d | wc -l) dossier(s)"; else echo "absent, $v"; fi
}
mitm_lancer() { # journal certificat [chemin à altérer]
  : > "$1"; python3 -I "$D/proxy-mitm.py" "$PP" "$1" "$C/$2.pem" "$C/$2-cle.pem" ${3:+"$3"} & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy à terminaison TLS, certificat « $2 »$([ -n "${3:-}" ] && echo ", altère $3") : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
mitm_arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"; }
analyse() { python3 -I "$D/npm-mitm-analyse.py" "$L" "$@"; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^$2> " | sed "s/^$2> //"; }
certificat() { # nom SAN
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/$1-cle.pem" -out "$C/$1.pem" -days 2 \
    -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=$2" > "$O/openssl-$1.out" 2>&1
  local r=$?; chmod 600 "$C/$1-cle.pem"
  echo "  certificat « $1 » : openssl code $r ; $(openssl x509 -in "$C/$1.pem" -noout -subject 2>&1) ; SAN $(openssl x509 -in "$C/$1.pem" -noout -ext subjectAltName 2>&1 | tail -1 | tr -s ' ') ; clé : droits $(stat -c %a "$C/$1-cle.pem")"
}
dv() { nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$T/src\"; npmDepsHash = \"$1\"; nom = \"$2\"; proxy = \"$3\"; }).drvPath" 2>> "$O/eval.err"; }
dc() { # nom [empreinte des dépendances, nom des dépendances]
  local x=""; [ -n "${2:-}" ] && x="depsHash = \"$2\"; depsNom = \"$3\"; proxy = \"$P\";"
  nix eval --impure --raw --expr "(import $D/npm-consommateur.nix { src = \"$T/src\"; npmDepsHash = \"$NH\"; nom = \"$1\"; $x }).drvPath" 2>> "$O/eval.err"
}

h "mode $mode ; NH (journal $(basename "$J3")) : $NH ; « got: » de NV5 (journal $(basename "$J6")), G5 : $G5"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch3 : $(cmp -s "$L" "$W/n-npm-fetch3/src/package-lock.json" && echo oui || echo NON) ; entrées hors racine : $(jq -r '[.packages | to_entries[] | select(.key != "")] | length' "$L") ; sans intégrité : $(jq -r '[.packages | to_entries[] | select(.key != "" and (.value.integrity // "") == "")] | length' "$L")"
D5=$(dv "$NH" nv5 "$P"); D8=$(dv "$G5" nv5 "$P")
echo "  NV5 recalculée égale à celle du journal $(basename "$J6") : $(grep -qF "NV5 : $D5" "$J6" && echo oui || echo NON)"
echo "  NV8 : $D8"
envj "$D5" > "$O/nv5.json"; envj "$D8" > "$O/nv8.json"
echo "  clés d'env qui diffèrent entre NV5 et NV8 : $(diffenv "$O/nv5.json" "$O/nv8.json") ; SSL_CERT_FILE de NV8 : $(jq -r '.env.SSL_CERT_FILE' "$O/nv8.json") (présent sur le poste : $([ -e "$(jq -r '.env.SSL_CERT_FILE' "$O/nv8.json")" ] && echo OUI || echo non)) ; outputHash $(jq -r '.env.outputHash' "$O/nv8.json")"
g5=$(fixe "$G5" nv5)
echo "  chemin de NV8 $(echo "$g5" | court) : $(etat "$g5") ; égal à la sortie de NV8 : $([ "$g5" = "$(nix-store -q --outputs "$D8")" ] && echo oui || echo NON) ; égal à la copie de NV5 effacée (p3i4di59…, journal n-bornes6-nettoyage-1) : $(grep -qF "$(echo "$g5" | court | cut -d- -f1)" "$F/resultats/cdx-temoin-n-bornes6-nettoyage-1.log" && echo oui || echo NON)"
DC0=$(dc nc0); DC1=$(dc nc1 "$G5" nv5)
echo "  NC0 : $(echo "$DC0" | court) ; NC1 : $(echo "$DC1" | court)"
envj "$DC0" > "$O/nc0.json"; envj "$DC1" > "$O/nc1.json"
echo "  clés d'env qui diffèrent entre NC0 et NC1 : $(diffenv "$O/nc0.json" "$O/nc1.json")"
echo "  npmDeps de NC1 égal au chemin de NV8 : $([ "$(jq -r '.env.npmDeps' "$O/nc1.json")" = "$g5" ] && echo oui || echo NON) ; npmDeps de NC0 : $(jq -r '.env.npmDeps' "$O/nc0.json" | court), $(etat "$(jq -r '.env.npmDeps' "$O/nc0.json")") ; égal au chemin fixe de NH sous le nom de npm-fetch.nix : $([ "$(jq -r '.env.npmDeps' "$O/nc0.json")" = "$(nix-store --print-fixed-path --recursive sha256 "$NH" cdx-temoin-npm-fetch-0-npm-deps)" ] && echo oui || echo NON)"
for n in nc0 nc1; do echo "  $n : name $(jq -r '.env.name' "$O/$n.json") ; makeCacheWritable $(jq -r '.env.makeCacheWritable // "absent"' "$O/$n.json") ; NIX_NPM_FETCHER_VERSION $(jq -r '.env.NIX_NPM_FETCHER_VERSION // "absent"' "$O/$n.json") ; npmFlags $(jq -r '.env.npmFlags // "absent"' "$O/$n.json") ; nodejs $(jq -r '.env | to_entries[] | .value' "$O/$n.json" | grep -o '/nix/store/[a-z0-9]*-nodejs-[0-9][0-9.]*' | sort -u | court | tr '\n' ' ')"; done
for d in "$DC0" "$DC1"; do echo "  à sec, $(echo "$d" | court) : « $(nix build --dry-run "$d^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"; done
echo "  sorties attendues des consommateurs : NC0 $(nix-store -q --outputs "$DC0" | court) ($(etat "$(nix-store -q --outputs "$DC0")")) ; NC1 $(nix-store -q --outputs "$DC1" | court) ($(etat "$(nix-store -q --outputs "$DC1")"))"
echo "  archive à altérer : $A ; adresses du verrou sur registry.npmjs.org : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c '^https://registry.npmjs.org/') ; dont celle-ci : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c "^https://registry.npmjs.org$A$")"
echo "  port à l'écoute : $PP $(ss -ltn | grep -c ":$PP ")"
certificat bon "DNS:registry.yarnpkg.com,DNS:registry.npmjs.org"
echo "  dossier des certificats : droits $(stat -c %a "$C")"

h "témoin du proxy à terminaison TLS, sans réseau (espace réseau neuf, lo seule)"
unshare -rn bash -c '
ip link set lo up
j="$2/mitm-temoin-t1.log"
: > "$j"; python3 -I "$4/proxy-mitm.py" "$1" "$j" "$3/bon.pem" "$3/bon-cle.pem" "$5" & p=$!
for _ in $(seq 1 50); do grep -q "^écoute" "$j" && break; sleep 0.1; done
c=$(curl -sS -o /dev/null -w "%{http_code}" --cacert "$3/bon.pem" -x "http://127.0.0.1:$1" "https://registry.npmjs.org$5" 2> "$2/t1.err"); r=$?
sleep 0.5; kill $p; wait $p 2> /dev/null
echo "  t1 : curl code $r ; statut $c ; $(head -1 "$2/t1.err" | cut -c1-140)"
sed "s/^/    | /" "$j" | cut -c1-160
exit 0
' _ "$PP" "$O" "$C" "$D" "$A"
echo "  code de unshare : $?"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "témoin avec réseau : l'archive à altérer, sur registry.npmjs.org"
U=https://registry.npmjs.org$A
I=$(jq -r --arg u "$U" '[.packages | to_entries[] | select(.value.resolved == $u) | .value.integrity][0]' "$L")
conforme() { [ "sha512-$(openssl dgst -sha512 -binary "$1" | base64 -w0)" = "$I" ] && echo oui || echo NON; }
mitm_lancer "$O/mitm-t7.log" bon "$A"
c=$(curl -sS -o "$O/t7.tgz" -w '%{http_code}' --cacert "$C/bon.pem" -x "$P" "$U" 2> "$O/t7.err"); r=$?
echo "  T7, archive altérée, --cacert : curl code $r ; statut $c ; $(stat -c %s "$O/t7.tgz" 2> /dev/null) octets ; corps reçu conforme au sha512 du verrou : $(conforme "$O/t7.tgz") ; égal au corps ALTÉRÉ du journal : $(grep -q " ALTÉRÉ .* sha512 $(openssl dgst -sha512 -r "$O/t7.tgz" | cut -d' ' -f1)$" "$O/mitm-t7.log" && echo oui || echo NON)"
mitm_arreter
analyse "$O/mitm-t7.log" -

construire() { # cas dérivation nom-de-dérivation
  local debut r
  debut=$(date +%s)
  timeout 960 nix build -L --no-link --print-out-paths "$2^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; sortie $(court < "$O/$1.out" | tr '\n' ' '); « got: » $(empreinte_obtenue "$O/$1.log" || true) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/$1.log")"
  echo "  lignes préfixées : $(prefixees "$1" "$3" | wc -l)"
}
h "NV8 : NV5 sous son « got: » recopié (G5), même nom, à travers le proxy qui altère la même archive"
mitm_lancer "$O/mitm-nv8.log" bon "$A"
construire nv8 "$D8" cdx-temoin-n-npm-nv5-npm-deps
echo "  « nv-proxy: » $(prefixees nv8 cdx-temoin-n-npm-nv5-npm-deps | grep -c '^nv-proxy: ') ; « couldn't fetch » $(prefixees nv8 cdx-temoin-n-npm-nv5-npm-deps | grep -c "couldn't fetch")"
sed 's/\x1b\[[0-9;]*m//g' "$O/nv8.log" | grep -E '^error|specified:|got:' | awk '!vu[$0]++' | head -4 | court | cut -c1-300 | sed 's/^/    ! /'
mitm_arreter
echo "  chemin $(echo "$g5" | court) : $(etat "$g5") ; dériveur $(nix-store -q --deriver "$g5" 2> /dev/null | court) ; égal à NV8 : $([ "$(nix-store -q --deriver "$g5" 2> /dev/null)" = "$D8" ] && echo oui || echo NON) ; empreinte NAR enregistrée $(nix path-info --json "$g5" 2> /dev/null | jq -r '[.. | objects | .narHash? // empty][0]' 2> /dev/null)"
analyse "$O/mitm-nv8.log" "$([ -d "$g5/_cacache/content-v2" ] && echo "$g5/_cacache/content-v2" || echo -)"

construire_c() { # cas dérivation
  local n s; n=$(jq -r '.env.pname' "$O/$1.json")
  construire "$1" "$2" "$n"
  for m in 'Validating consistency' 'npmDepsHash is out of date' 'Fixing lockfile' 'Making cache writable' 'Installing dependencies' 'seems to be corrupted' 'npm error' 'npm failed to install dependencies'; do
    printf '    « %s » : %s\n' "$m" "$(prefixees "$1" "$n" | grep -c "$m")"
  done
  prefixees "$1" "$n" | grep -E 'seems to be corrupted|npm error|npm warn|EINTEGRITY|ENOTCACHED|ENOENT|EACCES' | awk '!vu[$0]++' | head -14 | court | cut -c1-300 | sed 's/^/    | /'
  s=$(nix-store -q --outputs "$2")
  echo "  sortie $(echo "$s" | court) : $(etat "$s")$([ -f "$s/node_modules/debug/package.json" ] && echo " ; debug $(jq -r .version "$s/node_modules/debug/package.json") ; entrées de node_modules $(ls -A "$s/node_modules" | wc -l)")"
}
h "NC0 : consommateur, dépendances sous l'empreinte réelle (NH), témoin positif"
construire_c nc0 "$DC0"
h "NC1 : consommateur, npmDeps = NV8 (contenu altéré, « got: » recopié)"
if nix path-info "$g5" > /dev/null 2>&1; then
  echo "  npmDeps de NC1 égal au chemin de NV8 : $([ "$(jq -r '.env.npmDeps' "$O/nc1.json")" = "$g5" ] && echo oui || echo NON) ; à sec : « $(nix build --dry-run "$DC1^*" 2>&1 | grep -A3 -E 'will be (built|fetched)' | court | tr '\n' ' ') »"
  construire_c nc1 "$DC1"
  echo "  chemin de NV8 après NC1 : $(etat "$g5")"
else
  echo "  NC1 non lancée : le chemin de NV8 n'est pas valide"
fi
h "fin"
