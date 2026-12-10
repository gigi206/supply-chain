#!/usr/bin/env bash
# Phase 5 du chapitre pnpm (cadrage-pnpm-binaire.md, « Additif avant le code », prédictions écrites avant ce script) :
#   PB-H1 contenu de v11/, en-tête et schéma d'index.db après la commande retenue (réseau) ;
#   PB-H2 motifs de la colonne data (SRI, suites hexadécimales de 64, « license ») ;
#   PB-H3 deux constructions sur une copie inscriptible du magasin ; PB-H4 une sur une copie en lecture seule.
# Python ne lit index.db que sur une copie hors du magasin, ouverte immutable=1.
# Usage : bash pnpm_binaire5.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
NI=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pnpm-ni/depot
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP ; pnpm $(sha256sum "$PN" | cut -c1-16)"
mkdir -p "$W/bin"; ln -s "$PN" "$W/bin/pnpm"
envde() { local d=$1; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  echo "PATH=$W/bin HOME=$d/home XDG_CONFIG_HOME=$d/config XDG_CACHE_HOME=$d/cache XDG_DATA_HOME=$d/data XDG_STATE_HOME=$d/state PNPM_HOME=$d/pnpm-home"; }
lance() {  # $1 nom, $2 dossier courant, puis variables et arguments ; HORS=1 : unshare -rn
  local n=$1 cwd=$2; shift 2; local d=$W/$n
  local e=(env -i $(envde "$d"))
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  if [ "${HORS:-0}" = 1 ]; then (cd "$cwd" && unshare -rn timeout 900 "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
  else (cd "$cwd" && timeout 900 "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1); fi
}
fin() { grep -v '^\s*$' "$W/$1/log" | tail -2 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-260; }
plateformes() { python3 -I -c 'import re,sys; t=open(sys.argv[1]).read(); v={k:sorted(set(x for l in re.findall(k+r": \[([^\]]*)\]", t) for x in re.findall(r"[\w-]+", l))) for k in ("os","cpu","libc")}; print(" ".join("--%s=%s" % (k, ",".join(v[k])) for k in v if v[k]))' "$1"; }
v11() { (cd "$1/v11" && find . -maxdepth 1 -mindepth 1 -printf '%f(%y) ' | tr ' ' '\n' | sort | tr '\n' ' '); }
INST=(install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore)
TL=PNPM_CONFIG_TRUST_LOCKFILE=true

# PB-H1
mkdir -p "$W/H1"; (cd "$NI" && tar --exclude=./.git --exclude=./node_modules --exclude=./.npmrc --exclude=./.pnpmfile.cjs -cf - .) | (cd "$W/H1" && tar -xf -)
python3 -I "$BANC/pnpm_reduire.py" "$NI/pnpm-workspace.yaml" "$W/H1/pnpm-workspace.yaml" > /dev/null
lance PB-H1 "$W/H1" $TL "${INST[@]}" $(plateformes "$NI/pnpm-lock.yaml") --store-dir "$W/S"; echo "PB-H1 : code $? ; fin : $(fin PB-H1)"
echo "  v11/ : $(v11 "$W/S")"
mkdir -p "$W/lu"; cp "$W/S/v11/index.db" "$W/lu/index.db"
python3 -I - "$W/lu/index.db" "$NI/pnpm-lock.yaml" <<'PY'
import collections, re, sqlite3, sys
h = open(sys.argv[1], "rb").read(100)
print(f"  en-tête : {h[:16]!r} ; octets 18-19 : {h[18]} {h[19]} ; page {int.from_bytes(h[16:18], 'big')} ; encodage {int.from_bytes(h[56:60], 'big')} ; version de schéma {int.from_bytes(h[44:48], 'big')}")
c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro&immutable=1", uri=True)
for t, n, s in c.execute("select type, name, sql from sqlite_master"):
    print(f"  schéma : {t} {n} : {' '.join((s or '').split())[:160]}")
print(f"  journal_mode lu : {c.execute('pragma journal_mode').fetchone()[0]}")
# PB-H2
sri = re.compile(rb"sha(?:1|256|384|512)-[A-Za-z0-9+/]+=*")
hex64 = re.compile(rb"(?<![0-9a-fA-F])[0-9a-fA-F]{64}(?![0-9a-fA-F])")
r = collections.Counter(); ex = []
for k, d in c.execute("select key, data from package_index"):
    i = k.split("\t")[0].encode()
    s = set(sri.findall(d))
    r["lignes"] += 1
    r["SRI = intégrité de la clé seule" if s == {i} else "SRI autre"] += 1
    if s != {i} and len(ex) < 3:
        ex.append((k[:60], sorted(x[:30] for x in s)))
    r["avec une suite hexa de 64"] += bool(hex64.search(d))
    r["avec « license »"] += b"license" in d
    r["avec « tarIntegrity »"] += b"tarIntegrity" in d
print("PB-H2 : " + " ; ".join(f"{k} {v}" for k, v in r.items()) + (f" ; exemples : {ex}" if ex else ""))
PY

# PB-H3, PB-H4
construit() {  # $1 nom, $2 magasin
  mkdir -p "$W/E-$1"; (cd "$NI" && tar --exclude=./.git -cf - .) | (cd "$W/E-$1" && tar -xf -)
  local h0; h0=$(sha256sum "$2/v11/index.db" | cut -c1-16)
  HORS=1 lance "PB-$1" "$W/E-$1" pnpm_config_fetch_retries=0 pnpm_config_store_dir="$2" pnpm_config_offline=true $TL \
    pnpm_config_frozen_store=true pnpm_config_manage_package_manager_versions=false install --frozen-lockfile --ignore-scripts
  local r=$?
  echo "PB-$1 : code $r ; $(grep -o 'Packages: +[0-9]*' "$W/PB-$1/log") ; index.db inchangé : $([ "$h0" = "$(sha256sum "$2/v11/index.db" | cut -c1-16)" ] && echo oui || echo NON) ; v11/ : $(v11 "$2") ; fichiers sous v11/files : $(find "$2/v11/files" -type f | wc -l) ; fin : $(fin "PB-$1")"
}
cp -a "$W/S" "$W/L-w"; rm -rf "$W/L-w/v11/projects"
echo "  L-w avant : v11/ : $(v11 "$W/L-w") ; fichiers sous v11/files : $(find "$W/L-w/v11/files" -type f | wc -l)"
construit H3a "$W/L-w"
construit H3b "$W/L-w"
cp -a "$W/S" "$W/L-r"; rm -rf "$W/L-r/v11/projects"; chmod -R a-w "$W/L-r"
construit H4 "$W/L-r"
echo "écrit depuis $REP sous les dossiers de pnpm de l'hôte : $(find "$HOME/.local/share/pnpm" "$HOME/.cache/pnpm" "$HOME/.local/state/pnpm" "$HOME/.local/share/mise/installs/aqua-pnpm-pnpm" -newermt "$REP" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
