#!/usr/bin/env bash
# Mesures NB-V2 et NB-SW (cadrage-npm-binaire.md) : la copie « Archives locales » de npm-fecha (npm_vrais_projet.py, section
# « packages » réécrite) sous trois formes de verrou, vrai registre, commande de (a') :
#   V2 : lockfileVersion 2, avec une section héritée « dependencies » qui garde l'URL git d'origine (forme de npm 7 et 8) ;
#   SW : le verrou v3 renommé npm-shrinkwrap.json ;
#   SW2 : la forme V2 renommée npm-shrinkwrap.json.
# Usage : bash npm_v2.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$HOME/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git/npm-fecha
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
for c in V2 SW SW2; do
  d=$W/$c
  python3 -I "$BANC/npm_vrais_projet.py" "$F" "$d" > /dev/null
  python3 -I - "$d/copie" "$c" "$F/src/package-lock.json" <<'EOF'
import json, pathlib, sys
d, cas, orig = pathlib.Path(sys.argv[1]), sys.argv[2], json.load(open(sys.argv[3]))
v = json.loads((d / "package-lock.json").read_text())
if cas in ("V2", "SW2"):
    v["lockfileVersion"] = 2
    dep = {}
    for k, e in orig["packages"].items():
        if not k.startswith("node_modules/"):
            continue
        n = k.split("node_modules/")[-1]
        r = e.get("resolved", "")
        if r.startswith("git+"):
            dep[n] = {"version": r, "from": "fecha@github:taylorhakes/fecha#" + r.rsplit("#", 1)[1]}
        else:
            x = {"version": e["version"] if "name" not in e else "npm:" + e["name"] + "@" + e["version"], "resolved": r, "integrity": e["integrity"]}
            dep[n] = x
    v["dependencies"] = dep
nom = "npm-shrinkwrap.json" if cas.startswith("SW") else "package-lock.json"
(d / "package-lock.json").unlink()
(d / nom).write_text(json.dumps(v, indent=2) + "\n")
print(f"{cas} : {nom}, lockfileVersion {v['lockfileVersion']}, section dependencies {'oui' if 'dependencies' in v else 'non'}")
EOF
  mkdir -p "$d/maison"; : > "$d/vu"; : > "$d/vg"
  (cd "$d/copie" && env -i "PATH=/usr/bin:/bin" "HOME=$d/maison" timeout 600 strace -f -qq -e trace=execve -o "$d/strace" \
    "$NODE/node" "$CLI" ci --ignore-scripts --no-audit --no-fund --include=dev --include=optional --include=peer \
    --prefix "$d/copie" --userconfig "$d/vu" --globalconfig "$d/vg" --cache "$d/cache" --registry https://registry.npmjs.org/ \
    --update-notifier=false > "$d/log" 2>&1)
  r=$?
  echo "  npm ci : code $r ; $(grep -m1 -E 'npm error code' "$d/log") ; exécutions : $(grep -E 'execve\(' "$d/strace" | grep -v -E '= -1' | grep -o -E 'execve\("[^"]*"' | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  echo "  installés : $(for n in fecha fecha-4.2.0 fecha-4.2.2; do printf '%s@%s ' "$n" "$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["version"])' "$d/copie/node_modules/$n/package.json" 2>/dev/null || echo absent)"; done)"
  python3 -I "$BANC/npm_vrais_lire.py" "$d/cache/_cacache" "$F/src/package-lock.json" "$F/nous/deps" | sed -n '2p' | sed 's/^/  /'
  echo "  verrou de la copie après npm : $(python3 -I -c 'import json,sys; v=json.load(open(sys.argv[1])); print("lockfileVersion", v["lockfileVersion"], "; fecha-4.2.0 :", v["packages"]["node_modules/fecha-4.2.0"]["resolved"][:30])' "$d/copie/$( [ "${c:0:2}" = SW ] && echo npm-shrinkwrap.json || echo package-lock.json)")"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
