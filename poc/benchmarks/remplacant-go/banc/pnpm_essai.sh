#!/usr/bin/env bash
# Essai du code pnpm (cadrage-pnpm-binaire.md, « Prédictions des tests et de l'essai » et additifs, écrits avant le code) :
# closure fetch sur pnpm-ni et pnpm-defu (vrai pnpm de l'hôte dans le PATH), puis contrôles : code, refus, fichiers du magasin
# face à closure.json, clés de l'index lues par le sqlite3 de Python (copie, immutable=1) face au verrou, en-tête, licences et
# SHA-256 du bom.json ; noms des fichiers de pnpm-ni face au magasin de la phase 5 (même commande) ; construction hors ligne de
# pnpm-ni par closure env seul (unshare -rn).
# Usage : bash pnpm_essai.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
M=$(cd "$BANC/../fermeture" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/bin"
MI=$HOME/.local/share/mise/installs
PN=$MI/aqua-pnpm-pnpm/12.26.0
. "$(dirname "$0")/go_closure.sh"; GO=$GO_CLOSURE  # chaîne qui compile closure
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
B5=$HOME/.cache/supply-chain-argo-l3/remplacant-go/pnpm-b5
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; commit $(git -C "$M" rev-parse --short HEAD)"
(cd "$M" && env -u GOROOT CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' -o "$W/bin/closure" ./cmd/closure) || { echo "ARRÊT : construction"; exit 1; }
for cas in ni defu; do
  o=$W/out-$cas
  t0=$(date +%s)
  env -i HOME="$W/maison" PATH="$PN:/usr/bin:/bin" "$W/bin/closure" fetch "$F/pnpm-$cas/depot" "$o" '[{"type": "pnpm"}]' > "$W/$cas.log" 2>&1; r=$?
  echo "== pnpm-$cas : code $r en $(( $(date +%s) - t0 )) s"
  sed "s#$HOME#~#g; s#$W#<W>#g" "$W/$cas.log" | grep -i 'pnpm' | cut -c1-260 | sed 's/^/  journal : /'
  python3 -I - "$o" "$F/pnpm-$cas/depot/pnpm-lock.yaml" "$W/lu-$cas" <<'PY'
import collections, hashlib, json, os, re, shutil, sqlite3, sys
o, verrou, lu = sys.argv[1:4]
c = json.load(open(os.path.join(o, "closure.json")))
fs = c["files"]
print(f"  closure.json : {len(fs)} fichiers ; refus {len(c['refused'])} ; preuves {dict(collections.Counter(tuple(f['proof']) for f in fs))} ; url non vides {sum(1 for f in fs if f['url'])}")
store = os.path.join(o, "deps", "pnpm", "store")
sur_disque = sorted(os.path.relpath(os.path.join(d, x), os.path.join(o, "deps")) for d, _, xs in os.walk(os.path.join(o, "deps")) for x in xs)
print(f"  deps/ : {len(sur_disque)} fichiers ; hors deps/pnpm/store : {sum(1 for p in sur_disque if not p.startswith('pnpm/store/'))} ; listés = disque : {sorted(f['path'] for f in fs) == sur_disque}")
mal = sum(1 for f in fs if hashlib.sha256(open(os.path.join(o, 'deps', f['path']), 'rb').read()).hexdigest() != f["sha256"])
print(f"  sha256 de closure.json faux : {mal}")
os.makedirs(lu); shutil.copy(os.path.join(store, "v11", "index.db"), lu)
h = open(os.path.join(lu, "index.db"), "rb").read(100)
db = sqlite3.connect(f"file:{os.path.join(lu, 'index.db')}?mode=ro&immutable=1", uri=True)
cles = {k.split("\t")[0] for (k,) in db.execute("select key from package_index")}
t = open(verrou).read().split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0]
integ = set(re.findall(r"integrity: (sha\d+-[A-Za-z0-9+/=]+)", t))
print(f"  index.db : octets 18-19 {h[18]} {h[19]} ; {len(cles)} clés (Python) ; = integrity du verrou ({len(integ)}) : {cles == integ} ; purls portés {len([f for f in fs if f['proof'] == ['pnpm-index']][0]['purls'])}")
b = json.load(open(os.path.join(o, "bom.json")))
cs = b["components"]
print(f"  bom.json : {len(cs)} composants ; avec licences {sum(1 for x in cs if x.get('licenses'))} ; avec SHA-256 {sum(1 for x in cs if any(y['alg'] == 'SHA-256' for y in x.get('hashes', [])))} ; avec SHA-512 {sum(1 for x in cs if any(y['alg'] == 'SHA-512' for y in x.get('hashes', [])))}")
PY
  echo "  restes : tmp-pnpm $([ -e "$o/tmp-pnpm" ] && echo PRÉSENT || echo absent) ; v11/projects $([ -e "$o/deps/pnpm/store/v11/projects" ] && echo PRÉSENT || echo absent)"
done
echo "noms des fichiers de pnpm-ni égaux à ceux du magasin de la phase 5 : $(diff <(cd "$W/out-ni/deps/pnpm/store/v11/files" && find . -type f | sort) <(cd "$B5/S/v11/files" && find . -type f | sort) > /dev/null && echo oui || echo NON) ; contenus : $(diff -rq "$W/out-ni/deps/pnpm/store/v11/files" "$B5/S/v11/files" > /dev/null && echo égaux || echo DIFFÉRENTS)"
# construction hors ligne de pnpm-ni par closure env seul
E=$W/e; mkdir -p "$E/maison" "$E/x"; cp -r "$F/pnpm-ni/src" "$E/src"
"$W/bin/closure" env "$W/out-ni" "$E/travail" > "$E/env.log" 2>&1; echo "closure env : code $? ; variables pnpm : $(grep -o '^export [A-Za-z_]*pnpm[A-Za-z_]*\|^export PNPM[A-Z_]*' "$E/travail/closure.env" | sed 's/export //' | tr '\n' ' ')"
timeout 900 unshare -rn bash -c ". $E/travail/closure.env; export HOME=$E/maison XDG_DATA_HOME=$E/x/data XDG_CACHE_HOME=$E/x/cache XDG_STATE_HOME=$E/x/state XDG_CONFIG_HOME=$E/x/config CI=1 PATH=$PN:/usr/bin:/bin pnpm_config_fetch_retries=0; cd $E/src && pnpm install --frozen-lockfile --ignore-scripts > $E/install.log 2>&1"; r=$?
echo "construction : code $r ; $(grep -o 'Packages: +[0-9]*' "$E/install.log") ; typescript@6.0.3 : $([ -d "$E/src/node_modules/.pnpm/typescript@6.0.3" ] && echo installé || echo ABSENT) ; magasin après : $(cd "$W/out-ni/deps/pnpm/store/v11" && ls -A | tr '\n' ' ')"
"$W/bin/closure" env "$W/out-ni" "$E/travail2" > "$E/env2.log" 2>&1; echo "second closure env : code $?"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
