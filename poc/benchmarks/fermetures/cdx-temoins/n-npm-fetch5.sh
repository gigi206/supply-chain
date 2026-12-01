#!/usr/bin/env bash
# Bornes restantes, quatrième passe, npm (01/12/2026) : certificats de prefetch-npm-deps et provenance au niveau de
# l'adresse, à travers un proxy de banc qui termine le TLS (proxy-mitm.py), sous un certificat auto-signé de banc.
# Usage : n-npm-fetch5.sh sec|lancer
#   NV3 : la FOD fetchNpmDeps de NV2 (npm-fetch-proxy.nix sans changement), avec l'empreinte réelle de NV0 (NH) et un nom
#         neuf : SSL_CERT_FILE n'existe pas, outputHash est posé, donc prefetch-npm-deps accepte les certificats invalides
#         (lecture L5). Le proxy voit les adresses et les corps.
#   NV4 : la même avec l'empreinte fausse : SSL_CERT_FILE est le paquet cacert, les certificats sont vérifiés. Garde de
#         960 s (la façon dont isahc classe un refus de certificat, transitoire ou définitif, n'est pas lue).
# Le certificat et sa clé sont faits à chaque lancement par openssl sous ~/.cache (dossier 700, clé 600), jamais écrits au
# journal ni dans git. Le mode sec vérifie la copie du scénario et les dérivations, fait le certificat, et joue trois témoins
# du proxy dans un espace réseau neuf, donc sans réseau : avec --cacert (poignée de main acceptée, amont injoignable, 502),
# sans --cacert (refus du client), GET en clair (405). Le mode lancer ajoute deux témoins avec réseau sur une archive du
# verrou, puis NV3 et NV4.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch5; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J2=$F/resultats/cdx-temoin-n-npm-fetch2-1.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log; J4=$F/resultats/cdx-temoin-n-npm-fetch4-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
PP=18462; P=http://127.0.0.1:$PP
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
diffenv() { jq -rn --slurpfile a "$1" --slurpfile b "$2" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")'; }
mitm_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-mitm.py" "$PP" "$1" "$C/cert.pem" "$C/cle.pem" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy à terminaison TLS : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
mitm_arreter() { sleep 0.5; kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy arrêté ; port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"; }
analyse() { python3 -I "$D/npm-mitm-analyse.py" "$L" "$@"; }

h "mode $mode ; « got: » de NV0 (journal $(basename "$J3")) : $NH"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch3 : $(cmp -s "$L" "$W/n-npm-fetch3/src/package-lock.json" && echo oui || echo NON)"
D0=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; }).deps.drvPath" 2>> "$O/eval.err")
echo "  NV0 recalculée égale à NF0 (journal $(basename "$J2")) : $([ "$D0" = "$(grep -o 'NF0 : /nix/store/[^ ]*' "$J2" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
dv() { nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$T/src\"; npmDepsHash = \"$1\"; nom = \"$2\"; proxy = \"$3\"; }).drvPath" 2>> "$O/eval.err"; }
D2=$(dv "$FAUX" nv2 http://127.0.0.1:18461); D3=$(dv "$NH" nv3 "$P"); D4=$(dv "$FAUX" nv4 "$P")
echo "  NV2 recalculée égale à celle du journal $(basename "$J4") : $([ "$D2" = "$(grep -o 'NV2 : /nix/store/[^ ]*drv' "$J4" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
echo "  NV3 : $D3"; echo "  NV4 : $D4"
envj "$D2" > "$O/nv2.json"; envj "$D3" > "$O/nv3.json"; envj "$D4" > "$O/nv4.json"
echo "  attributs structurés : NV3 $(jq 'has("structuredAttrs")' "$O/nv3.json"), NV4 $(jq 'has("structuredAttrs")' "$O/nv4.json")"
echo "  clés d'env qui diffèrent entre NV2 et NV3 : $(diffenv "$O/nv2.json" "$O/nv3.json")"
echo "  clés d'env qui diffèrent entre NV2 et NV4 : $(diffenv "$O/nv2.json" "$O/nv4.json")"
for n in nv3 nv4; do echo "  $n : SSL_CERT_FILE $(jq -r '.env.SSL_CERT_FILE' "$O/$n.json" | court) (présent sur le poste : $([ -e "$(jq -r '.env.SSL_CERT_FILE' "$O/$n.json")" ] && echo oui || echo non)) ; outputHash $(jq -r '.env.outputHash' "$O/$n.json") ; port du proxy dans preBuild : $(jq -r '.env.preBuild' "$O/$n.json" | grep -o 'HTTPS_PROXY=http://127.0.0.1:[0-9]*' | head -1)"; done
q3=$(fixe "$NH" nv3); q4=$(fixe "$FAUX" nv4)
echo "  sortie de NV3 sous NH $(echo "$q3" | court) : $([ -e "$q3" ] && echo PRÉSENTE || echo absente) ; égale à celle de la dérivation : $([ "$q3" = "$(nix-store -q --outputs "$D3")" ] && echo oui || echo NON) ; chemin demandé de NV4 $(echo "$q4" | court) : $([ -e "$q4" ] && echo PRÉSENT || echo absent)"
echo "  adresses resolved du verrou : $(jq '[.packages | to_entries[] | select(.key != "") | .value.resolved] | length' "$L"), distinctes $(jq '[.packages | to_entries[] | select(.key != "") | .value.resolved] | unique | length' "$L")"
echo "  port à l'écoute : $PP $(ss -ltn | grep -c ":$PP ")"
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/cle.pem" -out "$C/cert.pem" -days 2 \
  -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=DNS:registry.yarnpkg.com,DNS:registry.npmjs.org" > "$O/openssl.out" 2>&1
r=$?; chmod 600 "$C/cle.pem"
echo "  certificat de banc : openssl code $r ; $(openssl x509 -in "$C/cert.pem" -noout -subject 2>&1) ; SAN $(openssl x509 -in "$C/cert.pem" -noout -ext subjectAltName 2>&1 | tail -1 | tr -s ' ') ; basicConstraints $(openssl x509 -in "$C/cert.pem" -noout -ext basicConstraints 2>&1 | tail -1 | tr -s ' ') ; clé : droits $(stat -c %a "$C/cle.pem"), dossier $(stat -c %a "$C")"

h "témoins du proxy à terminaison TLS, sans réseau (espace réseau neuf, lo seule)"
unshare -rn bash -c '
ip link set lo up
: > "$3/mitm-temoin.log"; python3 -I "$1/proxy-mitm.py" "$2" "$3/mitm-temoin.log" "$4/cert.pem" "$4/cle.pem" & p=$!
for _ in $(seq 1 50); do grep -q "^écoute" "$3/mitm-temoin.log" && break; sleep 0.1; done
c=$(curl -sS -o /dev/null -w "%{http_code}" --cacert "$4/cert.pem" -x "http://127.0.0.1:$2" https://registry.npmjs.org/temoin-banc 2> "$3/t1.err"); echo "  T1, --cacert du certificat de banc : curl code $? ; statut $c ; $(head -1 "$3/t1.err" | cut -c1-120)"
c=$(curl -sS -o /dev/null -w "%{http_code}" -x "http://127.0.0.1:$2" https://registry.npmjs.org/temoin-banc 2> "$3/t2.err"); echo "  T2, magasin du poste seul : curl code $? ; statut $c ; $(head -1 "$3/t2.err" | cut -c1-120)"
c=$(curl -sS -o /dev/null -w "%{http_code}" -x "http://127.0.0.1:$2" http://registry.npmjs.org/temoin-banc 2> "$3/t3.err"); echo "  T3, GET en clair par le proxy : curl code $? ; statut $c"
sleep 0.5; kill $p; wait $p 2> /dev/null
exit 0
' _ "$D" "$PP" "$O" "$C"
echo "  code de unshare : $?"
sed 's/^/    | /' "$O/mitm-temoin.log" | cut -c1-200
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "témoins avec réseau : l'archive du verrou sur registry.npmjs.org, par le proxy à terminaison TLS"
U=$(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep '^https://registry.npmjs.org/' | head -1)
I=$(jq -r --arg u "$U" '[.packages | to_entries[] | select(.value.resolved == $u) | .value.integrity][0]' "$L")
mitm_lancer "$O/mitm-temoins.log"
c=$(curl -sS -o "$O/temoin.tgz" -w '%{http_code}' --cacert "$C/cert.pem" -x "$P" "$U" 2> "$O/t4.err"); r=$?
echo "  T4, --cacert : curl code $r ; statut $c ; adresse $(echo "$U" | sed -E 's/\?.*//') ; corps reçu par curl égal à l'intégrité du verrou ($(echo "$I" | cut -d- -f1)) : $([ "$(echo "$I" | cut -d- -f1)-$(openssl dgst -"$(echo "$I" | cut -d- -f1)" -binary "$O/temoin.tgz" | base64 -w0)" = "$I" ] && echo oui || echo NON)"
c=$(curl -sS -o /dev/null -w '%{http_code}' -x "$P" "$U" 2> "$O/t5.err"); echo "  T5, magasin du poste seul : curl code $? ; statut $c ; $(head -1 "$O/t5.err" | cut -c1-120)"
mitm_arreter
analyse "$O/mitm-temoins.log" -

h "NV3 : empreinte réelle (NH), nom neuf, par le proxy à terminaison TLS"
mitm_lancer "$O/mitm-nv3.log"
debut=$(date +%s)
p=$(nix build -L --no-link --print-out-paths "$D3^*" 2> "$O/nv3.log"); r=$?
mitm_arreter
G3=$(empreinte_obtenue "$O/nv3.log")
echo "  code $r ; $(echo "${p:-aucune sortie}" | court) ; « got: » ${G3:-absent} ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/nv3.log")"
sed 's/\x1b\[[0-9;]*m//g' "$O/nv3.log" | grep -o 'nv-proxy: .*' | sed 's/^/  /'
sed 's/\x1b\[[0-9;]*m//g' "$O/nv3.log" | grep -iE "couldn't|error|certificate|ssl" | awk '!vu[$0]++' | head -5 | court | cut -c1-300 | sed 's/^/    | /'
echo "  sortie sous NH $(echo "$q3" | court) : $([ -e "$q3" ] && echo présente || echo absente), $(nix path-info "$q3" > /dev/null 2>&1 && echo valide || echo invalide) ; dériveur $(nix-store -q --deriver "$q3" 2> /dev/null | court)"
analyse "$O/mitm-nv3.log" "$([ -d "$q3/_cacache/content-v2" ] && echo "$q3/_cacache/content-v2" || echo -)"

h "NV4 : empreinte fausse, nom neuf, par le proxy à terminaison TLS ; garde de 960 s"
mitm_lancer "$O/mitm-nv4.log"
debut=$(date +%s)
timeout 960 nix build -L --no-link "$D4^*" > /dev/null 2> "$O/nv4.log"; r=$?
mitm_arreter
G4=$(empreinte_obtenue "$O/nv4.log")
echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; « got: » ${G4:-absent} ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/nv4.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/nv4.log")"
sed 's/\x1b\[[0-9;]*m//g' "$O/nv4.log" | grep -o 'nv-proxy: .*' | sed 's/^/  /'
sed 's/\x1b\[[0-9;]*m//g' "$O/nv4.log" | grep -iE "couldn't|error|certificate|ssl|issuer" | awk '!vu[$0]++' | head -6 | court | sed -E 's/\?[^ "]*/?…/g' | cut -c1-300 | sed 's/^/    | /'
echo "  chemin demandé $(echo "$q4" | court) : $([ -e "$q4" ] && echo présent || echo absent), $(nix path-info "$q4" > /dev/null 2>&1 && echo valide || echo invalide)"
analyse "$O/mitm-nv4.log" -
h "fin"
