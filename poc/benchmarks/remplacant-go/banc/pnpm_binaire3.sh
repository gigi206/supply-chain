#!/usr/bin/env bash
# Phase 3 des mesures du chapitre pnpm (cadrage-pnpm-binaire.md, prédictions écrites avant ce script) : PB-B2, PB-B3 (magasin
# copié, install hors ligne avec trustLockfile, puis un fichier altéré), PB-A2 (archive altérée par le mandataire de banc sous
# la commande retenue), PB-C (sha512 des fichiers du magasin), PB-P2b (.npmrc à port mort à la racine : témoin positif),
# PB-F2d (index de PB-F2-defu). Les magasins de la phase 2 sont lus, jamais modifiés (copies).
# Usage : bash pnpm_binaire3.sh <dossier de la phase 2> <dossier de travail neuf>
set -u
P2=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
REP=$(date -u +%Y-%m-%dT%H:%M:%SZ)
echo "début $REP ; pnpm $(sha256sum "$PN" | cut -c1-16)"
mkdir -p "$W/bin"; ln -s "$PN" "$W/bin/pnpm"
bash "$BANC/ac_banc.sh" "$W/tls"
lance() {  # comme pnpm_binaire2.sh ; HORS=1 : unshare -rn
  local n=$1 cwd=$2; shift 2
  local d=$W/$n; mkdir -p "$d"/{home,config,cache,data,state,pnpm-home}
  local e=(env -i "PATH=$W/bin" "HOME=$d/home" "XDG_CONFIG_HOME=$d/config" "XDG_CACHE_HOME=$d/cache"
    "XDG_DATA_HOME=$d/data" "XDG_STATE_HOME=$d/state" "PNPM_HOME=$d/pnpm-home" pnpm_config_fetch_retries=0)
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; do e+=("$1"); shift; done
  local s=(strace -f -o "$d/strace" -e trace=execve,connect)
  if [ "${HORS:-0}" = 1 ]; then (cd "$cwd" && unshare -rn "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1)
  else (cd "$cwd" && "${s[@]}" "${e[@]}" "$W/bin/pnpm" "$@" > "$d/log" 2>&1); fi
}
fin() { grep -v '^\s*$' "$W/$1/log" | tail -3 | tr '\n' ' ' | sed "s#$HOME#~#g; s#$W#<W>#g" | cut -c1-300; }
copie() { cp -r "$F/$1/depot" "$W/$2"; rm -rf "$W/$2/.git"; }
plateformes() { python3 -I -c 'import re,sys; t=open(sys.argv[1]).read(); v={k:sorted(set(x for l in re.findall(k+r": \[([^\]]*)\]", t) for x in re.findall(r"[\w-]+", l))) for k in ("os","cpu","libc")}; print(" ".join("--%s=%s" % (k, ",".join(v[k])) for k in v if v[k]))' "$1"; }
cles() {  # $1 index.db, $2 verrou : clés de l'index face aux integrity du verrou
  python3 -I - "$1" "$2" "${3:-}" <<'PY'
import re, sqlite3, sys
c = sqlite3.connect(f"file:{sys.argv[1]}?mode=ro", uri=True)
t = open(sys.argv[2]).read().split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0]
lock = dict((v, k) for k, v in re.findall(r"\n  '?([^\n']+?)'?:\n    resolution: \{integrity: (sha512-[A-Za-z0-9+/=]+)", "\n" + t))
keys = {k.split("\t")[0] for (k,) in c.execute("select key from package_index")}
nom = sys.argv[3]
extra = ""
if nom:
    i = [s for s, k in lock.items() if k == nom]
    extra = f" ; {nom} dans les clés : {'oui' if i and i[0] in keys else 'non'}"
print(f"index : {len(keys)} clés ; au verrou : {len(keys & set(lock))} sur {len(lock)} ; manquantes : {sorted(lock[s] for s in set(lock) - keys)[:5]}{extra}")
PY
}
INST=(install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore)
PLN=$(plateformes "$F/pnpm-ni/depot/pnpm-lock.yaml")

# PB-F2d
echo "PB-F2d (PB-F2-defu) : $(cles "$P2/PB-F2-defu/store/v11/index.db" "$F/pnpm-defu/depot/pnpm-lock.yaml")"
echo "PB-F2 (PB-F2-ni, rappel) : $(cles "$P2/PB-F2-ni/store/v11/index.db" "$F/pnpm-ni/depot/pnpm-lock.yaml")"

# PB-C : sha512 des fichiers du magasin de PB-F2-ni contre leur nom
python3 -I - "$P2/PB-F2-ni/store/v11/files" <<'PY'
import hashlib, os, sys, collections
r = collections.Counter(); ex = []
for d, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        p = os.path.join(d, f); nom = os.path.basename(d) + f
        base = nom.split("-")[0]
        h = hashlib.sha512(open(p, "rb").read()).hexdigest()
        k = "égal" if h == base else "différent"
        r[k + (" (suffixe " + nom[len(base):] + ")" if nom != base else "")] += 1
        if h != base and len(ex) < 3:
            ex.append(nom[:40])
print("PB-C : " + " ; ".join(f"{k} {v}" for k, v in sorted(r.items())) + (f" ; exemples différents : {ex}" if ex else ""))
PY

# PB-B2, PB-B3
cp -a "$P2/PB-F2-ni/store" "$W/magasin"
copie pnpm-ni B2; HORS=1 lance PB-B2 "$W/B2" PNPM_CONFIG_TRUST_LOCKFILE=true "${INST[@]}" --offline $PLN --store-dir "$W/magasin"; r=$?
echo "PB-B2 : code $r ; .tgz $(find "$W/B2" "$W/PB-B2" -name '*.tgz' | wc -l) ; node_modules/.pnpm : $(ls "$W/B2/node_modules/.pnpm" 2>/dev/null | wc -l) ; fin : $(fin PB-B2)"
cible=$(find "$W/B2/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
h=$(sha512sum "$cible" | cut -d' ' -f1); mf=$W/magasin/v11/files/${h:0:2}/${h:2}
echo "  fichier altéré : ${cible#$W/} (magasin : $([ -f "$mf" ] && echo trouvé || echo ABSENT))"
chmod u+w "$mf" 2>/dev/null; printf '\n' >> "$mf"
copie pnpm-ni B3; HORS=1 lance PB-B3 "$W/B3" PNPM_CONFIG_TRUST_LOCKFILE=true "${INST[@]}" --offline $PLN --store-dir "$W/magasin"; r=$?
c3=$(find "$W/B3/node_modules/.pnpm" -path '*/node_modules/tinyexec/package.json' | head -1)
echo "PB-B3 : code $r ; package.json de tinyexec installé : $([ -n "$c3" ] && { [ "$(sha512sum "$c3" | cut -d' ' -f1)" = "$h" ] && echo intact || echo ALTÉRÉ; } || echo absent) ; fin : $(fin PB-B3)"

# PB-A2 : archive de tinyexec altérée par le mandataire de banc (mode amont, copie vide), commande retenue
V=$(grep -oE "^  tinyexec@[0-9][^:']*" "$F/pnpm-ni/depot/pnpm-lock.yaml" | head -1 | sed 's/^  tinyexec@//')
mkdir -p "$W/amont"
python3 -I "$BANC/mandataire_banc.py" 18443 "$W/amont" "$W/a2.journal" "$W/tls/srv.pem" "$W/tls/srv.key" amont --altere "/-/tinyexec-$V.tgz" > /dev/null 2>&1 &
pid=$!; sleep 1
copie pnpm-ni A2; lance PB-A2 "$W/A2" "SSL_CERT_FILE=$W/tls/ac.pem" PNPM_CONFIG_TRUST_LOCKFILE=true "${INST[@]}" --registry https://127.0.0.1:18443/repository/npm-proxy/ --store-dir "$W/PB-A2/store"; r=$?
kill $pid; wait $pid 2>/dev/null
echo "PB-A2 (tinyexec@$V altérée) : code $r ; demandes : $(awk '{print $1}' "$W/a2.journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';') ; lignes : $(grep -E 'TARBALL_INTEGRITY|optional|Excluding' "$W/PB-A2/log" | tr '\n' ' ' | cut -c1-250) ; fin : $(fin PB-A2)"
[ -f "$W/PB-A2/store/v11/index.db" ] && echo "  $(cles "$W/PB-A2/store/v11/index.db" "$F/pnpm-ni/depot/pnpm-lock.yaml" "tinyexec@$V")" || echo "  pas d'index.db"

# PB-P2b : .npmrc à port mort à la racine du projet
copie pnpm-defu P2b; printf 'registry=http://127.0.0.1:9/\n' > "$W/P2b/.npmrc"
lance PB-P2b "$W/P2b" "${INST[@]}" --store-dir "$W/PB-P2b/store"; r=$?
echo "PB-P2b : code $r ; connexions au port 9 : $(grep -c 'htons(9)' "$W/PB-P2b/strace") ; fin : $(fin PB-P2b)"
echo "écrit depuis $REP sous les dossiers de pnpm de l'hôte : $(find "$HOME/.local/share/pnpm" "$HOME/.cache/pnpm" "$HOME/.local/state/pnpm" "$HOME/.local/share/mise/installs/aqua-pnpm-pnpm" -newermt "$REP" | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
