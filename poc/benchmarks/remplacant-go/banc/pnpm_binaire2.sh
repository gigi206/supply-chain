#!/usr/bin/env bash
# Phase 2 des mesures du chapitre pnpm (cadrage-pnpm-binaire.md, section 5, prédictions écrites avant ce script) : réseau ouvert,
# bascule de version coupée par --pm-on-fail=ignore (prouvée en phase 1 : PB-V2b, PB-V3b), vrai pnpm 12.26.0, environnement
# vidé, dossiers de pnpm et magasin sous le banc, relances coupées (pnpm_config_fetch_retries=0, mesuré en phase 1).
#   PB-F, PB-H, PB-X, PB-S : fetch sur pnpm-ni et pnpm-defu, execve, connect, noms DNS, lecture du magasin ;
#   PB-TL : fetch sur pnpm-ni par le mandataire de banc en mode amont, sans puis avec PNPM_CONFIG_TRUST_LOCKFILE=true ;
#   PB-I, PB-F2 : install --frozen-lockfile --ignore-scripts --ignore-pnpmfile, puis toutes les plateformes du verrou ;
#   PB-R : pnpm-workspace.yaml retiré, puis réduit à packages et catalogs (fetch et install) ;
#   PB-B : install --offline depuis le magasin de PB-I déplacé (sans réseau), puis un fichier du magasin altéré ;
#   PB-K : .pnpmfile.cjs canari (module et readPackage), avec et sans node dans le PATH, avec et sans --ignore-pnpmfile ;
#   PB-G2 : preinstall canari à la racine, install sans puis avec --ignore-scripts, puis fetch ;
#   PB-P1, PB-P2 : pnpm-workspace.yaml puis .npmrc (port mort) dans un parent, sur pnpm-ni et pnpm-defu ;
#   PB-D : package.json désaccordé avec le verrou ; PB-A : un integrity du verrou changé.
# Usage : bash pnpm_binaire2.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP ; pnpm $(sha256sum "$PN" | cut -c1-16) ; node pour PB-K : $("$NODE/node" --version)"
mkdir -p "$W/bin"; ln -s "$PN" "$W/bin/pnpm"
bash "$BANC/ac_banc.sh" "$W/tls"
# lance : $1 nom, $2 dossier courant, puis variables (NOM=valeur) et arguments de pnpm. XPATH : dossiers ajoutés au PATH ;
# HORS=1 : sans réseau (unshare -rn). Sortie $W/$1/log, strace $W/$1/strace, code rendu.
lance() {
  local n=$1 cwd=$2; shift 2
  local d=$W/$n; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  local e=(env -i "PATH=$W/bin${XPATH:+:$XPATH}" "HOME=$d/home" "XDG_CONFIG_HOME=$d/config" "XDG_CACHE_HOME=$d/cache"
    "XDG_DATA_HOME=$d/data" "XDG_STATE_HOME=$d/state" "PNPM_HOME=$d/pnpm-home" pnpm_config_fetch_retries=0)
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  local s=(strace -f -s 512 -x -o "$d/strace" -e trace=execve,connect,sendto,sendmmsg)
  if [ "${HORS:-0}" = 1 ]; then (cd "$cwd" && unshare -rn "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
  else (cd "$cwd" && "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1); fi
}
execs() { grep -oE 'execve\("[^"]*"' "$W/$1/strace" | sed -E 's/execve\("//; s/"$//' | grep -v '^/usr/bin/env$' | sed "s#$HOME#~#g; s#$W#<W>#g" | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
fin() { grep -v '^\s*$' "$W/$1/log" | tail -2 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-260; }
tgz() { find "$@" -name '*.tgz' 2>/dev/null | wc -l; }
ligne() {  # $1 nom, $2 code, $3 magasin (ou "")
  local m=""; [ -n "${3:-}" ] && m=" ; magasin : $(find "$3" -type f 2>/dev/null | wc -l) fichiers, .tgz $(tgz "$3")"
  echo "$1 : code $2$m ; .tgz sous home/cache/data : $(tgz "$W/$1") ; execve :$(execs "$1") ; fin : $(fin "$1")"
}
copie() { cp -r "$F/$1/depot" "$W/$2"; rm -rf "$W/$2/.git"; }
PM=--pm-on-fail=ignore

# PB-F, PB-H, PB-X, PB-S
for c in ni defu; do
  copie "pnpm-$c" "F-$c"; t0=$(date +%s); lance "PB-F-$c" "$W/F-$c" fetch $PM --store-dir "$W/PB-F-$c/store"; r=$?
  ligne "PB-F-$c" $r "$W/PB-F-$c/store"; echo "  durée $(( $(date +%s) - t0 )) s ; .tgz dans la copie : $(tgz "$W/F-$c") ; node_modules : $([ -d "$W/F-$c/node_modules" ] && find "$W/F-$c/node_modules" -maxdepth 2 | wc -l || echo absent)"
  echo "  PB-H : $(python3 -I "$BANC/pnpm_dns.py" "$W/PB-F-$c/strace")"
done
echo "PB-S : premiers niveaux du magasin de PB-F-ni :"; (cd "$W/PB-F-ni/store" && find . -maxdepth 3 -type d | head -12)
python3 -I "$BANC/pnpm_magasin.py" "$W/F-ni/pnpm-lock.yaml" "$W/PB-F-ni/store"

# PB-TL : mandataire de banc en mode amont (copie vide), registre du mandataire
M=https://127.0.0.1:18443/repository/npm-proxy/
for v in sans avec; do
  mkdir -p "$W/amont-$v"
  python3 -I "$BANC/mandataire_banc.py" 18443 "$W/amont-$v" "$W/tl-$v.journal" "$W/tls/srv.pem" "$W/tls/srv.key" amont > /dev/null 2>&1 &
  pid=$!; sleep 1
  tl=(); [ $v = avec ] && tl=(PNPM_CONFIG_TRUST_LOCKFILE=true)
  copie pnpm-ni "TL-$v"; lance "PB-TL-$v" "$W/TL-$v" "SSL_CERT_FILE=$W/tls/ac.pem" "${tl[@]}" fetch $PM --registry "$M" --store-dir "$W/PB-TL-$v/store"; r=$?
  kill $pid; wait $pid 2>/dev/null
  echo "PB-TL-$v : code $r ; demandes : $(awk '{print $1 " " (($2 ~ /\/-\/.*\.tgz$/) ? "archive" : "métadonnées")}' "$W/tl-$v.journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; fin : $(fin "PB-TL-$v")"
done

# PB-I, PB-F2
INST=(install --frozen-lockfile --ignore-scripts --ignore-pnpmfile $PM)
copie pnpm-ni I-ni; lance PB-I "$W/I-ni" "${INST[@]}" --store-dir "$W/PB-I/store"; r=$?
ligne PB-I $r "$W/PB-I/store"; echo "  node_modules/.pnpm : $(ls "$W/I-ni/node_modules/.pnpm" 2>/dev/null | wc -l) entrées ; .tgz dans la copie : $(tgz "$W/I-ni")"
for c in ni defu; do
  pl=$(python3 -I -c 'import re,sys; t=open(sys.argv[1]).read(); v={k:sorted(set(x for l in re.findall(k+r": \[([^\]]*)\]", t) for x in re.findall(r"[\w-]+", l))) for k in ("os","cpu","libc")}; print(" ".join("--%s=%s" % (k, ",".join(v[k])) for k in v if v[k]))' "$F/pnpm-$c/depot/pnpm-lock.yaml")
  copie "pnpm-$c" "F2-$c"; lance "PB-F2-$c" "$W/F2-$c" "${INST[@]}" $pl --store-dir "$W/PB-F2-$c/store"; r=$?
  ligne "PB-F2-$c" $r "$W/PB-F2-$c/store"; echo "  options : $pl"; python3 -I "$BANC/pnpm_magasin.py" "$W/F2-$c/pnpm-lock.yaml" "$W/PB-F2-$c/store"
done

# PB-R
copie pnpm-ni R0; rm "$W/R0/pnpm-workspace.yaml"
copie pnpm-ni R1; python3 -I -c 'import sys,re; t=open(sys.argv[1]).read(); i=t.index("catalogs:"); j=t.index("\nonlyBuiltDependencies:"); open(sys.argv[1],"w").write("packages: []\n"+t[i:j+1])' "$W/R1/pnpm-workspace.yaml"
for x in R0 R1; do
  cp -r "$W/$x" "$W/$x-i"
  lance "PB-$x-fetch" "$W/$x" fetch $PM --store-dir "$W/PB-$x-fetch/store"; echo "PB-$x fetch : code $? ; $(fin "PB-$x-fetch")"
  lance "PB-$x-install" "$W/$x-i" "${INST[@]}" --store-dir "$W/PB-$x-install/store"; echo "PB-$x install : code $? ; $(fin "PB-$x-install")"
done

# PB-B : magasin de PB-I déplacé, install hors ligne, puis un fichier altéré
mv "$W/PB-I/store" "$W/magasin-deplace"
copie pnpm-ni B0; HORS=1 lance PB-B0 "$W/B0" "${INST[@]}" --offline --store-dir "$W/magasin-deplace"; r=$?; ligne PB-B0 $r
cible=$(find "$W/magasin-deplace" -type f -size +2k -path '*files*' | sort | head -1)
printf 'ALTERE-CANARI\n' >> "$cible"; echo "  fichier altéré : ${cible#$W/}"
copie pnpm-ni B1; HORS=1 lance PB-B1 "$W/B1" "${INST[@]}" --offline --store-dir "$W/magasin-deplace"; r=$?
ligne PB-B1 $r; echo "  altération installée dans node_modules : $(grep -rlF ALTERE-CANARI "$W/B1/node_modules" 2>/dev/null | wc -l) fichier(s)"

# PB-K : .pnpmfile.cjs canari
for k in a b c d e; do
  copie pnpm-defu "K-$k"
  printf 'require("fs").writeFileSync(%s, "x");\nmodule.exports = { hooks: { readPackage(p) { require("fs").writeFileSync(%s, "x"); return p; } } };\n' \
    "\"$W/canari-module-$k\"" "\"$W/canari-read-$k\"" > "$W/K-$k/.pnpmfile.cjs"
done
XPATH=$NODE lance PB-K-a "$W/K-a" fetch $PM --store-dir "$W/PB-K-a/store"; r=$?
echo "PB-K-a (fetch, node) : code $r ; canaris module $([ -e "$W/canari-module-a" ] && echo OUI || echo non), readPackage $([ -e "$W/canari-read-a" ] && echo OUI || echo non) ; execve :$(execs PB-K-a)"
XPATH=$NODE lance PB-K-b "$W/K-b" fetch --ignore-pnpmfile $PM --store-dir "$W/PB-K-b/store"; r=$?
echo "PB-K-b (fetch --ignore-pnpmfile, node) : code $r ; canaris module $([ -e "$W/canari-module-b" ] && echo OUI || echo non), readPackage $([ -e "$W/canari-read-b" ] && echo OUI || echo non) ; execve :$(execs PB-K-b)"
lance PB-K-c "$W/K-c" fetch $PM --store-dir "$W/PB-K-c/store"; r=$?
echo "PB-K-c (fetch, sans node) : code $r ; canaris module $([ -e "$W/canari-module-c" ] && echo OUI || echo non), readPackage $([ -e "$W/canari-read-c" ] && echo OUI || echo non) ; fin : $(fin PB-K-c)"
XPATH=$NODE lance PB-K-d "$W/K-d" install --frozen-lockfile --ignore-scripts $PM --store-dir "$W/PB-K-d/store"; r=$?
echo "PB-K-d (install, node) : code $r ; canaris module $([ -e "$W/canari-module-d" ] && echo OUI || echo non), readPackage $([ -e "$W/canari-read-d" ] && echo OUI || echo non) ; execve :$(execs PB-K-d)"
XPATH=$NODE lance PB-K-e "$W/K-e" "${INST[@]}" --store-dir "$W/PB-K-e/store"; r=$?
echo "PB-K-e (install --ignore-pnpmfile, node) : code $r ; canaris module $([ -e "$W/canari-module-e" ] && echo OUI || echo non), readPackage $([ -e "$W/canari-read-e" ] && echo OUI || echo non)"

# PB-G2 : preinstall canari à la racine (PATH avec node et /usr/bin:/bin, pour que le témoin positif puisse se déclencher)
for g in a b c; do
  copie pnpm-defu "G-$g"
  v="node -e \"require('fs').writeFileSync('$W/canari-pre-$g','x')\""
  python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); p.setdefault("scripts", {})["preinstall"]=sys.argv[2]; json.dump(p, open(sys.argv[1],"w"), indent=2)' "$W/G-$g/package.json" "$v"
done
XPATH=$NODE:/usr/bin:/bin lance PB-G2-a "$W/G-a" install --frozen-lockfile $PM --store-dir "$W/PB-G2-a/store"; r=$?
echo "PB-G2-a (install) : code $r ; canari $([ -e "$W/canari-pre-a" ] && echo OUI || echo non) ; execve :$(execs PB-G2-a | cut -c1-300)"
XPATH=$NODE:/usr/bin:/bin lance PB-G2-b "$W/G-b" install --frozen-lockfile --ignore-scripts $PM --store-dir "$W/PB-G2-b/store"; r=$?
echo "PB-G2-b (install --ignore-scripts) : code $r ; canari $([ -e "$W/canari-pre-b" ] && echo OUI || echo non)"
XPATH=$NODE:/usr/bin:/bin lance PB-G2-c "$W/G-c" fetch $PM --store-dir "$W/PB-G2-c/store"; r=$?
echo "PB-G2-c (fetch) : code $r ; canari $([ -e "$W/canari-pre-c" ] && echo OUI || echo non)"

# PB-P1, PB-P2 : parents
for c in ni defu; do
  mkdir -p "$W/P1-$c/parent"; printf "packages:\n  - '**'\n" > "$W/P1-$c/parent/pnpm-workspace.yaml"; copie "pnpm-$c" "P1-$c/parent/copie"
  lance "PB-P1-$c" "$W/P1-$c/parent/copie" fetch $PM --store-dir "$W/PB-P1-$c/store"; echo "PB-P1-$c (parent pnpm-workspace.yaml) : code $? ; $(fin "PB-P1-$c")"
  mkdir -p "$W/P2-$c/parent"; printf 'registry=http://127.0.0.1:9/\n' > "$W/P2-$c/parent/.npmrc"; copie "pnpm-$c" "P2-$c/parent/copie"
  lance "PB-P2-$c" "$W/P2-$c/parent/copie" fetch $PM --store-dir "$W/PB-P2-$c/store"; echo "PB-P2-$c (parent .npmrc) : code $? ; connect au port 9 : $(grep -c 'htons(9)' "$W/PB-P2-$c/strace") ; $(fin "PB-P2-$c")"
done

# PB-D, PB-A
copie pnpm-defu D0; python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); k=sorted(p["devDependencies"])[0]; p["devDependencies"][k]="0.0.1-desaccord"; json.dump(p, open(sys.argv[1],"w"), indent=2); print(k)' "$W/D0/package.json" > "$W/D0.nom"
cp -r "$W/D0" "$W/D1"
lance PB-D-fetch "$W/D0" fetch $PM --store-dir "$W/PB-D-fetch/store"; echo "PB-D fetch ($(cat "$W/D0.nom")) : code $? ; $(fin PB-D-fetch)"
lance PB-D-install "$W/D1" "${INST[@]}" --store-dir "$W/PB-D-install/store"; echo "PB-D install : code $? ; $(fin PB-D-install)"
copie pnpm-defu A0; python3 -I -c 'import re,sys; t=open(sys.argv[1]).read(); m=re.search(r"integrity: sha512-([A-Za-z0-9+/])", t); c="A" if m.group(1)!="A" else "B"; open(sys.argv[1],"w").write(t[:m.start(1)]+c+t[m.end(1):]); print([l for l in t[:m.start()].split("\n") if re.match(r"^  \S", l)][-1].strip())' "$W/A0/pnpm-lock.yaml" > "$W/A0.nom"
lance PB-A "$W/A0" fetch $PM --store-dir "$W/PB-A/store"; echo "PB-A ($(cat "$W/A0.nom")) : code $? ; $(fin PB-A)"

echo "écrit depuis $REP sous les dossiers de pnpm de l'hôte : $(find "$HOME/.local/share/pnpm" "$HOME/.cache/pnpm" "$HOME/.local/state/pnpm" "$HOME/.local/share/mise/installs/aqua-pnpm-pnpm" -newermt "$REP" | wc -l) ; ~/.config/pnpm : $([ -e "$HOME/.config/pnpm" ] && echo présent || echo absent)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
