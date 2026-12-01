#!/usr/bin/env bash
# Bornes restantes, troisième passe, npm (01/12/2026) : provenance réseau des archives, relevée au niveau de l'hôte.
# Usage : n-npm-fetch4.sh sec|lancer
#   NV2 : la FOD fetchNpmDeps de NV0 (scénario de NY, empreinte fausse, donc certificats vérifiés par le paquet cacert comme
#         pour NV0), avec un nom neuf et HTTPS_PROXY et https_proxy exportés par preBuild vers le proxy CONNECT de banc
#         (npm-fetch-proxy.nix, proxy-journal.py) : hôtes joints et octets relayés.
# Le mode sec vérifie que la copie du scénario redonne la dérivation de NF0, que NV2 n'a pas d'attributs structurés et ne
# diffère de NV0 que par les clés attendues (nom, preBuild, sortie), et joue le témoin du proxy sans réseau.
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
T=$W/n-npm-fetch4; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
J2=$F/resultats/cdx-temoin-n-npm-fetch2-1.log; J3=$F/resultats/cdx-temoin-n-npm-fetch3-1.log
NH=$(grep -o '« got: » sha256-[^ ]*' "$J3" | head -1 | awk '{print $4}')
PORT=18459; PP=18461; P=http://127.0.0.1:$PP
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
envj() { nix derivation show "$1" | jq -S '.derivations | to_entries[0].value'; }
proxy_lancer() { # journal
  : > "$1"; python3 -I "$D/proxy-journal.py" "$PP" "$1" & PID=$!
  for _ in $(seq 1 50); do ss -ltn | grep -q ":$PP " && break; sleep 0.1; done
  echo "  proxy de banc : port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"
}
proxy_arreter() { kill "$PID" 2> /dev/null; wait "$PID" 2> /dev/null; echo "  proxy de banc arrêté ; port $PP à l'écoute : $(ss -ltn | grep -c ":$PP ")"; }

h "mode $mode ; « got: » de NV0 (journal $(basename "$J3")) : $NH"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch3 : $(cmp -s "$L" "$W/n-npm-fetch3/src/package-lock.json" && echo oui || echo NON)"
echo "  hôtes des adresses resolved : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved // "AUCUNE"' "$L" | sed -E 's#^(https?://[^/]*)/.*#\1#' | sort | uniq -c | tr -s ' \n' ' ')"
D0=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; }).deps.drvPath" 2>> "$O/eval.err")
echo "  NV0 recalculée : $D0 ; égale à NF0 (journal $(basename "$J2")) : $([ "$D0" = "$(grep -o 'NF0 : /nix/store/[^ ]*' "$J2" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
D2=$(nix eval --impure --raw --expr "(import $D/npm-fetch-proxy.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; nom = \"nv2\"; proxy = \"$P\"; }).drvPath" 2>> "$O/eval.err")
echo "  NV2 : $D2"
envj "$D0" > "$O/nv0.json"; envj "$D2" > "$O/nv2.json"
echo "  attributs structurés (clé structuredAttrs de la dérivation) : NV0 $(jq 'has("structuredAttrs")' "$O/nv0.json"), NV2 $(jq 'has("structuredAttrs")' "$O/nv2.json") ; env.__structuredAttrs de NV2 : « $(jq -r '.env.__structuredAttrs' "$O/nv2.json") »"
echo "  clés d'env qui diffèrent entre NV0 et NV2 : $(jq -n --slurpfile a "$O/nv0.json" --slurpfile b "$O/nv2.json" '$a[0].env as $x | $b[0].env as $y | [($x + $y) | keys[] | select($x[.] != $y[.])] | join(" ")' -r)"
echo "  SSL_CERT_FILE de NV2 : $(jq -r '.env.SSL_CERT_FILE' "$O/nv2.json" | court) ; outputHash : $(jq -r '.env.outputHash' "$O/nv2.json")"
q=$(fixe "$FAUX" nv2); v=$(fixe "$NH" nv2)
echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo PRÉSENT || echo absent) ; chemin sous l'empreinte de NV0 $(echo "$v" | court) : $([ -e "$v" ] && echo PRÉSENT || echo absent)"
echo "  ports à l'écoute : $PORT $(ss -ltn | grep -c ":$PORT ") ; $PP $(ss -ltn | grep -c ":$PP ")"
h "témoin du proxy de banc, sans réseau"
proxy_lancer "$O/proxy-temoin.log"
curl -sS -o /dev/null -x "$P" "https://127.0.0.1:$PORT/" 2> "$O/curl1.err"; echo "  CONNECT vers 127.0.0.1:$PORT (fermé) : curl code $? ; $(head -1 "$O/curl1.err" | cut -c1-120)"
proxy_arreter
sed 's/^/    | /' "$O/proxy-temoin.log"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "NV2 : fetchNpmDeps à travers le proxy de banc"
proxy_lancer "$O/proxy-nv2.log"
debut=$(date +%s)
nix build -L --no-link "$D2^*" > /dev/null 2> "$O/nv2.log"; r=$?
proxy_arreter
G2=$(empreinte_obtenue "$O/nv2.log")
echo "  code $r ; « got: » ${G2:-absent} ; égal à celui de NV0 : $([ "${G2:-x}" = "$NH" ] && echo oui || echo NON) ; durée $(( $(date +%s) - debut )) s ; lignes « building » : $(grep -c "building '/nix/store/" "$O/nv2.log")"
sed 's/\x1b\[[0-9;]*m//g' "$O/nv2.log" | grep -o 'nv-proxy: .*' | sed 's/^/  /'
PJ=$O/proxy-nv2.log
echo "  proxy : $(grep -c ' OUVERT ' "$PJ") ouverts, $(grep -c ' FERMÉ ' "$PJ") fermés, $(grep -c ' ÉCHEC ' "$PJ") échecs, $(grep -c ' REFUS ' "$PJ") refus, $(grep -c ' ERREUR ' "$PJ") erreurs"
awk '$2 == "FERMÉ" { n[$3]++; m[$3] += $5; d[$3] += $7 } END { for (k in n) printf "    %s : %d tunnels, montant %d octets, descendant %d octets\n", k, n[k], m[k], d[k] }' "$PJ" | sort
grep -E ' (ÉCHEC|REFUS|ERREUR) ' "$PJ" | head -5 | sed 's/^/    | /'
echo "  hôtes des tunnels ouverts :"; grep ' OUVERT ' "$PJ" | awk '{print $3}' | sort | uniq -c | sed 's/^/    /'
v=$(fixe "${G2:-$NH}" nv2)
echo "  sortie sous « got: » $(echo "$v" | court) : $([ -e "$v" ] && echo présente || echo absente), $(nix path-info "$v" > /dev/null 2>&1 && echo valide || echo invalide)"
if [ -d "$v/_cacache/content-v2" ]; then
  echo "    contenus du cache : $(find "$v/_cacache/content-v2" -type f | wc -l) fichiers, $(find "$v/_cacache/content-v2" -type f -printf '%s\n' | awk '{s += $1} END {print s}') octets"
fi
echo "  chemin demandé (empreinte fausse) : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"
h "fin"
