#!/usr/bin/env bash
# Cases N, yarn 4 (01/12/2026) : plugin yarn de CycloneDX dans une dérivation (n-plugin.nix). Usage : n-plugin.sh sec|lancer
#   sec    : évalue la dérivation, nix build --dry-run ; rien n'est construit.
#   lancer : serveur du poste sur 127.0.0.1:18451 ; contrôle de la sonde depuis le poste (même bash) ; construction ;
#            sondes, SBOM, comparaison au SBOM yarn du propriétaire (forme de C1 : document trié, sans numéro de série,
#            horodatage ni outils).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-plugin.nix
T=$W/n-plugin; O=$T/sorties
PORT=18451
PL=$HOME/.cache/supply-chain-argo-l3/test2-temoin/plugin-dl/x/package
R=/home/gigi/test2/sbom-pipeline/out/yarn.cdx.json
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O" "$T/vide"
ARGS="{ pluginDir = \"$PL\"; port = $PORT; }"
h "mode $mode"
echo "  plugin : $(jq -r '.name + " " + .version' "$PL/package.json") ; référence : sha256 $(sha256sum "$R" | cut -c1-16)…"
d=$(nix eval --impure --raw --expr "(import $E $ARGS).drvPath" 2>> "$O/eval.err"); echo "  dérivation : $d"
nix build --dry-run "$d^*" > "$O/dry.txt" 2>&1
echo "  dry-run : à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry.txt" | grep -c '^  /nix/store') ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry.txt" | grep -c '^  /nix/store')"
sed -n '/will be built/,$p' "$O/dry.txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-|    |'
BASH_N=$(nix eval --impure --raw --expr "(builtins.getFlake \"github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888\").legacyPackages.x86_64-linux.bash.outPath" 2>> "$O/eval.err")
echo "  bash de la sonde : $BASH_N ($([ -x "$BASH_N/bin/bash" ] && echo présent || echo ABSENT))"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

python3 -I "$D/serveur-miroir.py" "$PORT" "$T/vide" "$O/serveur.jsonl" > "$O/serveur.log" 2>&1 &
SP=$!; sleep 1
echo "  serveur du poste à l'écoute : $(ss -ltn | grep -c "127.0.0.1:$PORT ")"
h "contrôle de la sonde, depuis le poste"
if timeout 5 "$BASH_N/bin/bash" -c "exec 3<>/dev/tcp/127.0.0.1/$PORT; printf 'GET /sonde-hote HTTP/1.0\r\n\r\n' >&3; head -1 <&3"; then echo "  connexion : oui"; else echo "  connexion : non"; fi
h "construction"
p=$(nix build -L --impure --no-link --print-out-paths --expr "import $E $ARGS" 2> "$O/construction.log"); r=$?
echo "  code $r ; sortie ${p:-aucune}"
kill "$SP" 2> /dev/null; wait "$SP" 2> /dev/null
echo "  requêtes reçues par le serveur du poste :"; jq -r '"    \(.chemin) \(.statut)"' "$O/serveur.jsonl" 2> /dev/null | sort | uniq -c
if [ -n "$p" ]; then
  echo "  interfaces vues par la construction : $(tr '\n' ' ' < "$p/interfaces.txt")"
  echo "  sonde de la construction :"; sed 's/^/    | /' "$p/sonde.txt"
  echo "  zips avant $(cat "$p/zips-avant.txt") ; après $(cat "$p/zips-apres.txt") ; code du plugin $(cat "$p/plugin.code")"
  sed 's/\x1b\[[0-9;]*m//g' "$p/plugin.log" | grep -v '^    at ' | tail -3 | cut -c1-200 | sed 's/^/    | /'
  if [ -s "$p/yarn.cdx.json" ]; then
    echo "  $(stats "$p/yarn.cdx.json")"
    norm() { jq -S 'del(.serialNumber, .metadata.timestamp, .metadata.tools)' "$1"; }
    norm "$R" > "$O/ref.norm.json"; norm "$p/yarn.cdx.json" > "$O/n-plugin.norm.json"
    echo "  lignes différentes face au SBOM du propriétaire : $(diff "$O/ref.norm.json" "$O/n-plugin.norm.json" | grep -c '^[<>]')"
    diff "$O/ref.norm.json" "$O/n-plugin.norm.json" | head -8 | cut -c1-200 | sed 's/^/    /'
    cp "$p/yarn.cdx.json" "$O/yarn-n-plugin.cdx.json"
  else
    echo "  aucun SBOM écrit"
  fi
fi
h "fin"
