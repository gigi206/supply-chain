#!/usr/bin/env bash
# Phase 4 des mesures du chapitre pnpm (cadrage-pnpm-binaire.md : conception sous D-P3 (b) et additif, prédictions écrites avant
# ce script). Copies « comme closure les ferait » : sans .npmrc, .pnpmfile.cjs, .git, node_modules ; pnpm-workspace.yaml réduit
# (pnpm_reduire.py). Commande retenue : install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore, toutes
# les plateformes du verrou, trustLockfile, magasin sous le banc. Réglages de relance de pnpm par défaut, sauf mention.
#   PB-RP, PB-PJ, PB-L, PB-SS, PB-W4 ; PB-P3, PB-IW ; PB-DE ; PB-PK ; PB-A3 ; PB-M (juste, sans, faux, 302 hors préfixe,
#   redirection vers un autre port, 403) ; PB-E (magasin livré : dates neuves, dates normalisées, altération à date remise) ;
#   PB-LF, PB-LD (entrées locales dans le paquet).
# Usage : bash pnpm_binaire4.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
if ! (cd "$CAP" && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then echo "ARRÊT : captures du Nexus changées"; exit 1; fi
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP ; pnpm $(sha256sum "$PN" | cut -c1-16)"
mkdir -p "$W/bin"; ln -s "$PN" "$W/bin/pnpm"
bash "$BANC/ac_banc.sh" "$W/tls"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
B64J=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0); B64F=$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)
umask 077; printf 'Basic %s' "$B64J" > "$W/exige"
printf '//127.0.0.1:18443/repository/npm-proxy/:_auth=%s\n' "$B64J" > "$W/auth-juste"
printf '//127.0.0.1:18443/repository/npm-proxy/:_auth=%s\n' "$B64F" > "$W/auth-faux"; umask 022
# env commun d'un lancement ($1 dossier du cas)
envde() { local d=$1; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  echo "PATH=$W/bin HOME=$d/home XDG_CONFIG_HOME=$d/config XDG_CACHE_HOME=$d/cache XDG_DATA_HOME=$d/data XDG_STATE_HOME=$d/state PNPM_HOME=$d/pnpm-home"; }
# lance : $1 nom, $2 dossier courant, puis variables et arguments de pnpm ; HORS=1 : unshare -rn ; TO : timeout (défaut 900 s)
lance() {
  local n=$1 cwd=$2; shift 2; local d=$W/$n
  local e=(env -i $(envde "$d"))
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  local s=(timeout "${TO:-900}" strace -f -o "$d/strace" -e trace=execve,connect)
  if [ "${HORS:-0}" = 1 ]; then (cd "$cwd" && unshare -rn "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
  else (cd "$cwd" && "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1); fi
}
fin() { grep -v '^\s*$' "$W/$1/log" | tail -2 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-260; }
# copie comme closure : $1 dossier source (projet), $2 destination
copie() {
  mkdir -p "$2"; (cd "$1" && tar --exclude=./.git --exclude=./node_modules --exclude=./.npmrc --exclude=./.pnpmfile.cjs -cf - .) | (cd "$2" && tar -xf -)
  echo "  copie $(basename "$2") : $(python3 -I "$BANC/pnpm_reduire.py" "$1/pnpm-workspace.yaml" "$2/pnpm-workspace.yaml")"
}
plateformes() { python3 -I -c 'import re,sys; t=open(sys.argv[1]).read(); v={k:sorted(set(x for l in re.findall(k+r": \[([^\]]*)\]", t) for x in re.findall(r"[\w-]+", l))) for k in ("os","cpu","libc")}; print(" ".join("--%s=%s" % (k, ",".join(v[k])) for k in v if v[k]))' "$1"; }
cles() {  # $1 index.db, $2 verrou, $3 nom@version facultatif
  python3 -I - "$1" "$2" "${3:-}" <<'PY'
import re, sqlite3, sys
c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
t = open(sys.argv[2]).read().split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0]
lock = dict((v, k) for k, v in re.findall(r"\n  '?([^\n']+?)'?:\n    resolution: \{integrity: (sha512-[A-Za-z0-9+/=]+)", "\n" + t))
keys = {k.split("\t")[0] for (k,) in c.execute("select key from package_index")}
x = ""
if sys.argv[3]:
    i = [s for s, k in lock.items() if k == sys.argv[3]]
    x = f" ; {sys.argv[3]} dans les clés : {'oui' if i and i[0] in keys else 'non'}"
print(f"index : {len(keys)} clés ; au verrou : {len(keys & set(lock))} sur {len(lock)} ; hors verrou : {len(keys - set(lock))}{x}")
PY
}
NI=$F/pnpm-ni/depot; DEFU=$F/pnpm-defu/depot
PLN=$(plateformes "$NI/pnpm-lock.yaml"); PLD=$(plateformes "$DEFU/pnpm-lock.yaml")
INST=(install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore)
TL=PNPM_CONFIG_TRUST_LOCKFILE=true

# PB-RP, PB-W4, PB-PJ, PB-L
for i in 1 2; do
  copie "$NI" "$W/RP$i"; lance "PB-RP$i" "$W/RP$i" $TL "${INST[@]}" $PLN --store-dir "$W/S$i"; echo "PB-RP$i : code $? ; $(fin "PB-RP$i")"
done
echo "PB-RP : files identiques : $(diff -rq "$W/S1/v11/files" "$W/S2/v11/files" > /dev/null && echo oui || echo NON) ; index.db identiques : $(cmp -s "$W/S1/v11/index.db" "$W/S2/v11/index.db" && echo oui || echo NON) ; $(cles "$W/S1/v11/index.db" "$NI/pnpm-lock.yaml")"
echo "  clés des deux index égales : $(diff <(python3 -I -c 'import sqlite3,sys; [print(k) for (k,) in sqlite3.connect(sys.argv[1]).execute("select key from package_index order by key")]' "$W/S1/v11/index.db") <(python3 -I -c 'import sqlite3,sys; [print(k) for (k,) in sqlite3.connect(sys.argv[1]).execute("select key from package_index order by key")]' "$W/S2/v11/index.db") > /dev/null && echo oui || echo NON)"
echo "PB-PJ : $(cd "$W/S1/v11" && find projects -maxdepth 2 | head -5 | tr '\n' ' ') ; liens : $(find "$W/S1/v11/projects" -type l -printf '%l ' 2>/dev/null | sed "s#$W#<W>#g" | cut -c1-200)"
for x in "$W/RP1" "$W/S1" "$W/PB-RP1/home" "127.0.0.1:18443"; do echo "PB-L ${x/#$W/<W>} : index.db $(grep -a -c -F "$x" "$W/S1/v11/index.db") ; projects $(grep -r -a -l -F "$x" "$W/S1/v11/projects" 2>/dev/null | wc -l)"; done
# PB-SS
cp -a "$W/S1" "$W/S1c"
lance PB-SS0 "$W/RP1" store status --store-dir "$W/S1c"; echo "PB-SS sain : code $? ; $(fin PB-SS0)"
f=$(find "$W/S1c/v11/files" -type f -size +2k | sort | head -1); printf 'x' >> "$f"
lance PB-SS1 "$W/RP1" store status --store-dir "$W/S1c"; echo "PB-SS altéré : code $? ; $(fin PB-SS1)"

# PB-P3, PB-IW
mkdir -p "$W/P/parent"; printf "packages:\n  - '**'\n" > "$W/P/parent/pnpm-workspace.yaml"
copie "$DEFU" "$W/P/parent/defu"; lance PB-P3 "$W/P/parent/defu" $TL "${INST[@]}" --store-dir "$W/PB-P3/store"; echo "PB-P3 (defu, yaml réduit écrit, parent à yaml) : code $? ; $(fin PB-P3)"
mkdir -p "$W/P/parent/defu-brut"; (cd "$DEFU" && tar --exclude=./.git -cf - .) | (cd "$W/P/parent/defu-brut" && tar -xf -)
lance PB-IW-defu "$W/P/parent/defu-brut" $TL "${INST[@]}" --ignore-workspace --store-dir "$W/PB-IW-defu/store"; echo "PB-IW defu (sans yaml, --ignore-workspace) : code $? ; $(fin PB-IW-defu)"
copie "$NI" "$W/P/parent/ni"; lance PB-IW-ni "$W/P/parent/ni" $TL "${INST[@]}" --ignore-workspace --store-dir "$W/PB-IW-ni/store"; echo "PB-IW ni (son yaml réduit, --ignore-workspace) : code $? ; $(fin PB-IW-ni)"

# PB-DE (sans réseau, relances coupées)
for v in avec sans; do
  copie "$DEFU" "$W/DE-$v" > /dev/null
  python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); p.pop("packageManager", None); p["devEngines"]={"packageManager": {"name": "pnpm", "version": "11.20.0"}}; json.dump(p, open(sys.argv[1],"w"), indent=2)' "$W/DE-$v/package.json"
  o=(); [ $v = avec ] && o=(--pm-on-fail=ignore)
  HORS=1 lance "PB-DE-$v" "$W/DE-$v" pnpm_config_fetch_retries=0 $TL install --frozen-lockfile --ignore-scripts --ignore-pnpmfile "${o[@]}" --store-dir "$W/PB-DE-$v/store"
  echo "PB-DE $v --pm-on-fail=ignore : code $? ; mentions 11.20.0 : $(grep -c '11\.20\.0' "$W/PB-DE-$v/log") ; $(fin "PB-DE-$v")"
done

# PB-PK
copie "$DEFU" "$W/PK1" > /dev/null
python3 -I -c 'import json,sys; p=json.load(open(sys.argv[1])); p["pnpm"]={"overrides": {"defu-canari-surcharge": "1.0.0"}}; json.dump(p, open(sys.argv[1],"w"), indent=2)' "$W/PK1/package.json"
lance PB-PK1 "$W/PK1" $TL "${INST[@]}" --store-dir "$W/PB-PK1/store"; echo "PB-PK overrides dans package.json : code $? ; $(fin PB-PK1)"
copie "$DEFU" "$W/PK2" > /dev/null; printf 'pnpm_config_registry=http://127.0.0.1:9/\nnpm_config_registry=http://127.0.0.1:9/\n' > "$W/PK2/.env"
lance PB-PK2 "$W/PK2" $TL install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore --store-dir "$W/PB-PK2/store"
echo "PB-PK .env (sans --registry) : code $? ; connexions au port 9 : $(grep -c 'htons(9)' "$W/PB-PK2/strace") ; $(fin PB-PK2)"

# PB-A3 : archive d'un paquet de plateforme altérée (mandataire de banc en mode amont)
mkdir -p "$W/amont"
python3 -I "$BANC/mandataire_banc.py" 18443 "$W/amont" "$W/a3.journal" "$W/tls/srv.pem" "$W/tls/srv.key" amont --altere "/-/linux-s390x-0.25.9.tgz" > /dev/null 2>&1 &
pid=$!; sleep 1
copie "$NI" "$W/A3" > /dev/null
lance PB-A3 "$W/A3" "SSL_CERT_FILE=$W/tls/ac.pem" $TL "${INST[@]}" $PLN --registry https://127.0.0.1:18443/repository/npm-proxy/ --store-dir "$W/PB-A3/store"; r=$?
kill $pid; wait $pid 2>/dev/null
echo "PB-A3 (@esbuild/linux-s390x@0.25.9 altérée) : code $r ; lignes : $(grep -E 'TARBALL_INTEGRITY|optional|Excluding' "$W/PB-A3/log" | head -3 | tr '\n' ' ' | cut -c1-260) ; fin : $(fin PB-A3)"
[ -f "$W/PB-A3/store/v11/index.db" ] && echo "  $(cles "$W/PB-A3/store/v11/index.db" "$NI/pnpm-lock.yaml" "@esbuild/linux-s390x@0.25.9")"

# PB-M : captures du vrai Nexus, mandataire de banc en mode copie, sous unshare -rn ; journaux : <code> <chemin> <note>
mcas() {  # $1 nom, $2 options du mandataire 18443, $3 fichier d'auth ou "", $4 options d'un second mandataire 18444 ou ""
  local n=$1 d=$W/$1; copie "$NI" "$W/M-$n" > /dev/null; mkdir -p "$d"
  local a=(); [ -n "$3" ] && a=(--npmrc-auth-file "$3")
  local e=(env -i $(envde "$d") "SSL_CERT_FILE=$W/tls/ac.pem" $TL)
  { printf 'cd %q\n' "$W/M-$n"; printf '%q ' timeout 900 "${e[@]}" "$W/bin/pnpm" "${INST[@]}" $PLN --registry https://127.0.0.1:18443/repository/npm-proxy/ "${a[@]}" --store-dir "$d/store"; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  local deux=""; [ -n "$4" ] && deux="python3 -I $BANC/mandataire_banc.py 18444 $CAP $d/journal2 $W/tls/srv.pem $W/tls/srv.key copie $4 > /dev/null 2>&1 &"
  local t0; t0=$(date +%s)
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py 18443 $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie $2 > /dev/null 2>&1 & $deux
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1 2>/dev/null; kill %2 2>/dev/null; exit \$r"
  local r=$?
  local can=0 c; for c in "$LOGIN" "$MDP" "$FAUX" "$B64J" "$B64F"; do can=$((can + $(grep -rlF -- "$c" "$d/log" "$d/journal" "$d/store/v11/index.db" 2>/dev/null | wc -l))); done
  echo "PB-M $n : code $r ; $(( $(date +%s) - t0 )) s ; 18443 : $(awk '{print $1"/"($3==""?"-":$3)}' "$d/journal" 2>/dev/null | sort | uniq -c | tr -s ' ' | tr '\n' ';')$([ -n "$4" ] && echo " ; 18444 : $(awk '{print $1"/"($3==""?"-":$3)}' "$d/journal2" 2>/dev/null | sort | uniq -c | tr -s ' ' | tr '\n' ';')") ; canaris : $can ; fin : $(fin "$n")"
}
mcas M-juste "--exige-auth $W/exige" "$W/auth-juste" ""
mcas M-sans "--exige-auth $W/exige" "" ""
mcas M-faux "--exige-auth $W/exige" "$W/auth-faux" ""
mcas M-redirige "--exige-auth $W/exige --redirige /-/typescript-6.0.3.tgz" "$W/auth-juste" ""
mcas M-autre-port "--exige-auth $W/exige --redirige-vers https://127.0.0.1:18444 /-/typescript-6.0.3.tgz" "$W/auth-juste" "--note-auth $W/exige"
mcas M-403 "--exige-auth $W/exige --interdit /-/typescript-6.0.3.tgz" "$W/auth-juste" ""
echo "  M-juste : $(cles "$W/M-juste/store/v11/index.db" "$NI/pnpm-lock.yaml")"

# PB-E : magasin livré (S2 : projects retiré, autre chemin, lecture seule), construction sous unshare -rn, sources d'origine
livre() {  # $1 dossier, $2 « neuves » ou « normalisees »
  if [ "$2" = neuves ]; then cp -r "$W/S2" "$1"; else cp -a "$W/S2" "$1"; find "$1" -exec touch -h -d @1764547200 {} +; fi
  rm -rf "$1/v11/projects"; chmod -R a-w "$1"
}
construit() {  # $1 nom, $2 magasin
  mkdir -p "$W/E-$1"; (cd "$NI" && tar --exclude=./.git -cf - .) | (cd "$W/E-$1" && tar -xf -)
  local h0; h0=$(sha256sum "$2/v11/index.db" | cut -c1-16)
  HORS=1 lance "PB-E-$1" "$W/E-$1" pnpm_config_store_dir="$2" pnpm_config_offline=true $TL pnpm_config_frozen_store=true \
    pnpm_config_manage_package_manager_versions=false install --frozen-lockfile --ignore-scripts
  local r=$?
  echo "PB-E $1 : code $r ; index.db inchangé : $([ "$h0" = "$(sha256sum "$2/v11/index.db" | cut -c1-16)" ] && echo oui || echo NON) ; $(grep -o 'Packages: +[0-9]*' "$W/PB-E-$1/log") ; fin : $(fin "PB-E-$1")"
}
livre "$W/L-a" neuves; construit a "$W/L-a"
livre "$W/L-b" normalisees; construit b "$W/L-b"
pj=$(find "$W/E-b/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
h=$(sha512sum "$pj" | cut -d' ' -f1); mf=$W/L-b/v11/files/${h:0:2}/${h:2}
chmod u+w "$(dirname "$mf")" "$mf"; cp -p "$mf" "$W/date-ref"; printf '\n' >> "$mf"; touch -r "$W/date-ref" "$mf"; chmod a-w "$mf" "$(dirname "$mf")"
construit c "$W/L-b"
pc=$(find "$W/E-c/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
echo "  PB-E c (fichier altéré, date remise) : package.json de tinyexec installé : $([ -n "$pc" ] && { [ "$(sha512sum "$pc" | cut -d' ' -f1)" = "$h" ] && echo intact || echo ALTÉRÉ; } || echo absent)"

# PB-LF, PB-LD : entrées locales dans le paquet (verrou écrit par pnpm hors réseau)
mkdir -p "$W/LF-src/vendor/package" "$W/LD-src/lib"
printf '{"name": "canari-lib", "version": "1.0.0"}\n' > "$W/LF-src/vendor/package/package.json"
(cd "$W/LF-src/vendor" && tar -czf canari-lib-1.0.0.tgz package && rm -r package)
printf '{"name": "lf", "version": "1.0.0", "dependencies": {"canari-lib": "file:vendor/canari-lib-1.0.0.tgz"}}\n' > "$W/LF-src/package.json"
printf '{"name": "lib", "version": "1.0.0"}\n' > "$W/LD-src/lib/package.json"
printf '{"name": "ld", "version": "1.0.0", "dependencies": {"lib": "file:lib"}}\n' > "$W/LD-src/package.json"
for x in LF LD; do
  HORS=1 lance "PB-$x-verrou" "$W/$x-src" pnpm_config_fetch_retries=0 install --lockfile-only --ignore-scripts --pm-on-fail=ignore --store-dir "$W/PB-$x-verrou/store" > /dev/null
  echo "PB-$x verrou : $(grep -A3 -E "^  (canari-lib|lib)@" "$W/$x-src/pnpm-lock.yaml" | tr '\n' ' ' | tr -s ' ' | cut -c1-200)"
  copie "$W/$x-src" "$W/$x" > /dev/null
  HORS=1 lance "PB-$x" "$W/$x" pnpm_config_fetch_retries=0 $TL "${INST[@]}" --store-dir "$W/PB-$x/store"; r=$?
  echo "PB-$x : code $r ; index : $(python3 -I -c 'import sqlite3,sys; print([k for (k,) in sqlite3.connect(sys.argv[1]).execute("select key from package_index")])' "$W/PB-$x/store/v11/index.db" 2>&1 | cut -c1-200) ; fin : $(fin "PB-$x")"
done

echo "écrit depuis $REP sous les dossiers de pnpm de l'hôte : $(find "$HOME/.local/share/pnpm" "$HOME/.cache/pnpm" "$HOME/.local/state/pnpm" "$HOME/.local/share/mise/installs/aqua-pnpm-pnpm" -newermt "$REP" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
