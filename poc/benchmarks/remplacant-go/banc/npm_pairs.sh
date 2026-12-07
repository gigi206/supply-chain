#!/usr/bin/env bash
# Mesures NB-PR (cadrage-npm-binaire.md, DN3 révisé) : entrées « peer » et --legacy-peer-deps, vrai registre.
# Cas : C1 npm-chalk (copie « Archives locales », peerDependencies de la racine) ; C2 react-dom@18.2.0 seul, verrou normal
# (react en peer d'un paquet installé) ; C3 même projet, verrou écrit sous --legacy-peer-deps ; C4 react@17.0.2 et
# react-dom@18.2.0 (pair incompatible, NB-L), verrou écrit sous --legacy-peer-deps.
# Options : O1 sans --legacy-peer-deps ; O2 avec ; O3 sans, puis avec dans le même cache si le premier échoue.
# Commande de (a') : node <npm>/bin/npm-cli.js ci --ignore-scripts --include=dev --include=optional --include=peer, env -i,
# HOME neuf, userconfig et globalconfig vides, cache neuf, --update-notifier=false.
# Usage : bash npm_pairs.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git
REG=https://registry.npmjs.org/
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"

npmx() {  # $1 dossier de cas (copie sous $1/copie), $2 journal, $3… arguments de npm ; sortie : code
  local c=$1 j=$2; shift 2; mkdir -p "$c/maison"; : > "$c/vu"; : > "$c/vg"
  (cd "$c/copie" && env -i "PATH=/usr/bin:/bin" "HOME=$c/maison" timeout 900 "$NODE/node" "$CLI" "$@" --prefix "$c/copie" \
    --userconfig "$c/vu" --globalconfig "$c/vg" --cache "$c/cache" --registry "$REG" --update-notifier=false > "$j" 2>&1)
  echo "$?"
}
CI=(ci --ignore-scripts --no-audit --no-fund --include=dev --include=optional --include=peer)
projet() {  # $1 dossier, $2 dépendances JSON, $3 « legacy » ou « normal » : package.json et verrou écrit par npm
  mkdir -p "$1/copie"
  printf '{"name": "pairs", "version": "1.0.0", "private": true, "dependencies": %s}\n' "$2" > "$1/copie/package.json"
  local l=(); [ "$3" = legacy ] && l=(--legacy-peer-deps)
  echo "  verrou ($3) : code $(npmx "$1" "$1/verrou.log" install --package-lock-only --ignore-scripts --no-audit --no-fund "${l[@]}")"
  rm -rf "$1/cache" "$1/maison"
}
union() {  # $1 dossier de cas : entrées du registre du verrou retrouvées au cache par integrity, et versions installées
  python3 -I "$BANC/npm_vrais_lire.py" "$1/cache/_cacache" "$1/copie/package-lock.json" /nonexistent | sed -n '2p' | sed 's/ ; égales à nous\/deps : [0-9]*//'
}
lancer() {  # $1 modèle, $2 cas, $3 option
  local d=$W/$2-$3; mkdir -p "$d"; cp -r "$1/copie" "$d/copie"; rm -rf "$d/copie/node_modules"
  local r r2
  case $3 in
    O1) r=$(npmx "$d" "$d/log" "${CI[@]}") ;;
    O2) r=$(npmx "$d" "$d/log" "${CI[@]}" --legacy-peer-deps) ;;
    O3) r=$(npmx "$d" "$d/log" "${CI[@]}")
        if [ "$r" != 0 ]; then r2=$(npmx "$d" "$d/log2" "${CI[@]}" --legacy-peer-deps); fi ;;
  esac
  echo "$2 $3 : code $r ($(grep -m1 -E 'npm error code' "$d/log" | cut -c1-60))${r2:+ ; second lancement code $r2 ($(grep -m1 -E 'npm error code' "$d/log2" | cut -c1-60))} ; $(union "$d")"
}

echo "== préparation"
python3 -I "$BANC/npm_vrais_projet.py" "$F/npm-chalk" "$W/m-C1" > /dev/null && echo "  C1 : copie de npm-chalk"
projet "$W/m-C2" '{"react-dom": "18.2.0"}' normal
projet "$W/m-C3" '{"react-dom": "18.2.0"}' legacy
projet "$W/m-C4" '{"react": "17.0.2", "react-dom": "18.2.0"}' legacy
for c in C2 C3 C4; do
  echo "  $c : verrou $(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1]))["packages"]; print(len(d)-1, "entrées ; peer :", sorted(k.split("node_modules/")[-1] for k,v in d.items() if v.get("peer")), "; react :", d.get("node_modules/react",{}).get("version","absent"))' "$W/m-$c/copie/package-lock.json")"
done
echo "== mesures"
for c in C1 C2 C3 C4; do for o in O1 O2 O3; do lancer "$W/m-$c" $c $o; done; done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
