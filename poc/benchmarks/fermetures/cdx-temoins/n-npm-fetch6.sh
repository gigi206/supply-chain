#!/usr/bin/env bash
# Bornes restantes, cinquième passe, npm (01/12/2026) : avec l'empreinte réelle de NV0 (NH), à travers le proxy de banc à
# terminaison TLS (proxy-mitm.py), une archive altérée par le proxy (NV5) puis un certificat de banc au mauvais nom (NV6).
# Usage : n-npm-fetch6.sh sec|lancer
#   NV5 : la FOD de NV3 (npm-fetch-proxy.nix sans changement), NH, nom neuf. Certificat de banc aux noms des deux registres
#         (comme NV3). Le proxy inverse le bit de poids faible de l'octet du milieu de debug-4.3.4.tgz, seule archive du
#         verrou servie par registry.npmjs.org, sans changer aucune longueur (5e argument de proxy-mitm.py).
#   NV6 : la même, NH, nom neuf, sans altération. Certificat de banc fait de la même façon, même sujet, dont le seul nom
#         (SAN) est banc.invalid.
# Les deux certificats et leurs clés sont faits à chaque lancement par openssl sous ~/.cache (dossier 700, clés 600), jamais
# écrits au journal ni dans git. Le mode sec vérifie la copie du scénario et les dérivations, fait les certificats, et joue
# trois témoins sans réseau (espace réseau neuf) : bon nom et --cacert, mauvais nom et --cacert, mauvais nom et -k. Le mode
# lancer ajoute trois témoins avec réseau sur l'archive à altérer, puis NV5 et NV6, chacune sous une garde de 960 s.
# Ne sont comptées que les lignes du journal de Nix préfixées par le nom de la dérivation (Nix répète la fin du journal dans
# son message d'erreur).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch6; O=$T/sorties; C=$T/certificat
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$C"; chmod 700 "$C"
J2=$F/resultats/cdx-temoin-n-npm-fetch2-1.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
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
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep "^cdx-temoin-n-npm-$1-npm-deps> " | sed "s/^cdx-temoin-n-npm-$1-npm-deps> //"; }
certificat() { # nom SAN
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -keyout "$C/$1-cle.pem" -out "$C/$1.pem" -days 2 \
    -subj "/CN=banc-mitm-fermetures" -addext "subjectAltName=$2" > "$O/openssl-$1.out" 2>&1
  local r=$?; chmod 600 "$C/$1-cle.pem"
  echo "  certificat « $1 » : openssl code $r ; $(openssl x509 -in "$C/$1.pem" -noout -subject 2>&1) ; SAN $(openssl x509 -in "$C/$1.pem" -noout -ext subjectAltName 2>&1 | tail -1 | tr -s ' ') ; basicConstraints $(openssl x509 -in "$C/$1.pem" -noout -ext basicConstraints 2>&1 | tail -1 | tr -s ' ') ; clé : droits $(stat -c %a "$C/$1-cle.pem")"
}

h "mode $mode ; « got: » de NV0 (journal $(basename "$J3")) : $NH"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch3 : $(cmp -s "$L" "$W/n-npm-fetch3/src/package-lock.json" && echo oui || echo NON)"
D0=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; }).deps.drvPath" 2>> "$O/eval.err")
echo "  NV0 recalculée égale à NF0 (journal $(basename "$J2")) : $([ "$D0" = "$(grep -o 'NF0 : /nix/store/[^ ]*' "$J2" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
dv() { nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$T/src\"; npmDepsHash = \"$1\"; nom = \"$2\"; proxy = \"$3\"; }).drvPath" 2>> "$O/eval.err"; }
D3=$(dv "$NH" nv3 "$P"); D5=$(dv "$NH" nv5 "$P"); D6=$(dv "$NH" nv6 "$P")
echo "  NV3 recalculée égale à celle du journal n-npm-fetch5-1 : $([ "$D3" = "$(grep -o 'NV3 : /nix/store/[^ ]*drv' "$F/resultats/cdx-temoin-n-npm-fetch5-1.log" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
echo "  NV5 : $D5"; echo "  NV6 : $D6"
envj "$D3" > "$O/nv3.json"; envj "$D5" > "$O/nv5.json"; envj "$D6" > "$O/nv6.json"
echo "  clés d'env qui diffèrent entre NV3 et NV5 : $(diffenv "$O/nv3.json" "$O/nv5.json") ; entre NV3 et NV6 : $(diffenv "$O/nv3.json" "$O/nv6.json")"
for n in nv5 nv6; do echo "  $n : SSL_CERT_FILE $(jq -r '.env.SSL_CERT_FILE' "$O/$n.json" | court) (présent sur le poste : $([ -e "$(jq -r '.env.SSL_CERT_FILE' "$O/$n.json")" ] && echo OUI || echo non)) ; outputHash $(jq -r '.env.outputHash' "$O/$n.json") ; port du proxy dans preBuild : $(jq -r '.env.preBuild' "$O/$n.json" | grep -o 'HTTPS_PROXY=http://127.0.0.1:[0-9]*' | head -1)"; done
q5=$(fixe "$NH" nv5); q6=$(fixe "$NH" nv6)
echo "  chemin demandé de NV5 $(echo "$q5" | court) : $(etat "$q5") ; égal à la sortie de la dérivation : $([ "$q5" = "$(nix-store -q --outputs "$D5")" ] && echo oui || echo NON)"
echo "  chemin demandé de NV6 $(echo "$q6" | court) : $(etat "$q6") ; égal à la sortie de la dérivation : $([ "$q6" = "$(nix-store -q --outputs "$D6")" ] && echo oui || echo NON)"
echo "  archive à altérer : $A ; adresses du verrou sur registry.npmjs.org : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c '^https://registry.npmjs.org/') ; dont celle-ci : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c "^https://registry.npmjs.org$A$")"
echo "  port à l'écoute : $PP $(ss -ltn | grep -c ":$PP ")"
certificat bon "DNS:registry.yarnpkg.com,DNS:registry.npmjs.org"
certificat faux "DNS:banc.invalid"
echo "  dossier des certificats : droits $(stat -c %a "$C")"

h "témoins du proxy à terminaison TLS, sans réseau (espace réseau neuf, lo seule)"
unshare -rn bash -c '
ip link set lo up
temoin() { # nom certificat options de curl
  local j="$3/mitm-temoin-$1.log"
  : > "$j"; python3 -I "$5/proxy-mitm.py" "$2" "$j" "$4/$6.pem" "$4/$6-cle.pem" & p=$!
  for _ in $(seq 1 50); do grep -q "^écoute" "$j" && break; sleep 0.1; done
  c=$(curl -sS -o /dev/null -w "%{http_code}" $7 -x "http://127.0.0.1:$2" https://registry.npmjs.org/temoin-banc 2> "$3/$1.err"); r=$?
  sleep 0.5; kill $p; wait $p 2> /dev/null
  echo "  $1 : curl code $r ; statut $c ; $(head -1 "$3/$1.err" | cut -c1-140)"
  sed "s/^/    | /" "$j" | cut -c1-160
}
temoin t1 "$1" "$2" "$3" "$4" bon "--cacert $3/bon.pem"
temoin t2 "$1" "$2" "$3" "$4" faux "--cacert $3/faux.pem"
temoin t3 "$1" "$2" "$3" "$4" faux "-k"
exit 0
' _ "$PP" "$O" "$C" "$D"
echo "  code de unshare : $?"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "témoins avec réseau : l'archive à altérer, sur registry.npmjs.org"
U=https://registry.npmjs.org$A
I=$(jq -r --arg u "$U" '[.packages | to_entries[] | select(.value.resolved == $u) | .value.integrity][0]' "$L")
conforme() { [ "sha512-$(openssl dgst -sha512 -binary "$1" | base64 -w0)" = "$I" ] && echo oui || echo NON; }
mitm_lancer "$O/mitm-t4.log" bon "$A"
c=$(curl -sS -o "$O/t4.tgz" -w '%{http_code}' --cacert "$C/bon.pem" -x "$P" "$U" 2> "$O/t4.err"); r=$?
echo "  T4, bon nom, archive altérée, --cacert : curl code $r ; statut $c ; $(stat -c %s "$O/t4.tgz" 2> /dev/null) octets ; corps reçu par curl conforme au sha512 du verrou : $(conforme "$O/t4.tgz") ; égal au corps ALTÉRÉ du journal : $(grep -q " ALTÉRÉ .* sha512 $(openssl dgst -sha512 -r "$O/t4.tgz" | cut -d' ' -f1)$" "$O/mitm-t4.log" && echo oui || echo NON)"
mitm_arreter
analyse "$O/mitm-t4.log" -
mitm_lancer "$O/mitm-t56.log" faux
c=$(curl -sS -o /dev/null -w '%{http_code}' --cacert "$C/faux.pem" -x "$P" "$U" 2> "$O/t5.err"); echo "  T5, mauvais nom, --cacert : curl code $? ; statut $c ; $(head -1 "$O/t5.err" | cut -c1-140)"
c=$(curl -sS -o "$O/t6.tgz" -w '%{http_code}' -k -x "$P" "$U" 2> "$O/t6.err"); r=$?
echo "  T6, mauvais nom, -k : curl code $r ; statut $c ; corps conforme au sha512 du verrou : $(conforme "$O/t6.tgz")"
mitm_arreter
analyse "$O/mitm-t56.log" -

construire() { # nom dérivation
  local debut r
  debut=$(date +%s)
  timeout 960 nix build -L --no-link --print-out-paths "$2^*" > "$O/$1.out" 2> "$O/$1.log"; r=$?
  echo "  code $r$([ "$r" = 124 ] && echo ' (GARDE ATTEINTE)') ; sortie $(court < "$O/$1.out" | tr '\n' ' '); « got: » $(empreinte_obtenue "$O/$1.log" || true) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/$1.log") ; « hash mismatch » : $(grep -c 'hash mismatch' "$O/$1.log")"
  echo "  lignes préfixées : $(prefixees "$1" | wc -l) ; « nv-proxy: » $(prefixees "$1" | grep -c '^nv-proxy: ') ; « couldn't fetch » $(prefixees "$1" | grep -c "couldn't fetch")"
  prefixees "$1" | grep '^nv-proxy: ' | sed 's/^/    /'
  prefixees "$1" | grep -iE "couldn't|error|certificate|ssl|\[60\]" | awk '!vu[$0]++' | head -6 | court | sed -E 's/\?[^ "]*/?…/g' | cut -c1-300 | sed 's/^/    | /'
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -E '^error|specified:|got:' | awk '!vu[$0]++' | head -4 | court | cut -c1-300 | sed 's/^/    ! /'
}

h "NV5 : empreinte réelle (NH), nom neuf, archive altérée par le proxy"
mitm_lancer "$O/mitm-nv5.log" bon "$A"
construire nv5 "$D5"
mitm_arreter
G5=$(empreinte_obtenue "$O/nv5.log"); g5=""; [ -n "$G5" ] && g5=$(fixe "$G5" nv5)
echo "  chemin demandé (NH) $(echo "$q5" | court) : $(etat "$q5")"
echo "  chemin du vrai hash $(echo "${g5:-aucun}" | court) : $([ -n "$g5" ] && etat "$g5") ; dériveur $([ -n "$g5" ] && nix-store -q --deriver "$g5" 2> /dev/null | court) ; « got: » différent de NH : $([ -n "$G5" ] && [ "$G5" != "$NH" ] && echo oui || echo NON)"
analyse "$O/mitm-nv5.log" "$([ -n "$g5" ] && [ -d "$g5/_cacache/content-v2" ] && echo "$g5/_cacache/content-v2" || echo -)"

h "NV6 : empreinte réelle (NH), nom neuf, certificat de banc au mauvais nom"
mitm_lancer "$O/mitm-nv6.log" faux
construire nv6 "$D6"
mitm_arreter
echo "  chemin demandé (NH) $(echo "$q6" | court) : $(etat "$q6")"
analyse "$O/mitm-nv6.log" -
h "fin"
