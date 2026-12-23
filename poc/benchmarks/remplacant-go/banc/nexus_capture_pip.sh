#!/usr/bin/env bash
# Recapture du vrai Nexus pour pip avec les roues (cadrage-pip-binaire.md, « Recapture du vrai Nexus avec les roues »,
# prédictions RP-A, RP-B et RP-C commitées avant ce script). Modèle : nexus_capture_cargo.sh. Deux captures neuves, dans des
# dossiers et des manifestes à part (les captures validées ne bougent pas) :
#   RP-A : lecture anonyme ouverte, requireAuthentication faux, closure sans identifiants ;
#   RP-B : lecture anonyme coupée, requireAuthentication vrai, closure avec les identifiants CANARIS ;
#   RP-C : Nexus retiré, frontal en mode copie sur une copie de la capture RP-B, --exige-auth : les captures se rejouent.
# closure fetch --wheels --hermeto-proxies sur pip-sigstore ; pip par https://localhost:18443 (pip refuse un hôte par adresse
# IP, PW9), cargo par https://127.0.0.1:18443 (origine du dl, CheckCargoDL) ; HTTPS_PROXY mort ; réseau ouvert (le Nexus joint
# PyPI et crates.io, git joint github.com) ; strace -f -e trace=execve, sans -v. À la fin : conteneur, volume et mot de passe
# effacés.
# Usage : bash nexus_capture_pip.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
MOD=$(cd "$BANC/../fermeture" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
N=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus
CA=$N/captures-pip-roues-anonyme; CB=$N/captures-pip-roues-auth
IMAGE=docker.io/sonatype/nexus3@sha256:2f5fe227cc673b2ac3ec8ac2ebe4c4e3dfa4717ac837396be4469917e5254849
for x in "$CA" "$CB"; do [ -e "$x" ] && { echo "ARRÊT : $x existe déjà"; exit 1; }; done
if podman container exists closure-nexus || podman volume exists closure-nexus-data || [ -e "$N/admin.secret" ]; then
  echo "ARRÊT : un Nexus de banc existe déjà (conteneur, volume ou $N/admin.secret)"; exit 1
fi
MI=$HOME/.local/share/mise/installs
PY=$MI/python/3.13.12/bin
. "$(dirname "$0")/go_closure.sh"; GO=$GO_CLOSURE  # chaîne qui compile closure
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/pip-sigstore
P3=/usr/bin/python3
PORT=18443; MORT=http://127.0.0.1:9
PIPB=https://localhost:$PORT/repository/pypi-proxy/simple/
CARB=https://127.0.0.1:$PORT/repository/cargo-proxy/
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd
mkdir -p "$W/bin" "$W/tls"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; commit $(git -C "$MOD" rev-parse --short HEAD)"
(cd "$MOD" && env -u GOROOT CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -trimpath -buildvcs=false -ldflags='-s -w -buildid=' \
  -o "$W/bin/closure" ./cmd/closure) || { echo "ARRÊT : construction"; exit 1; }
echo "binaire : $(sha256sum "$W/bin/closure" | cut -c1-16) ; $("$PY/python3" -I -B -m pip --version | cut -d' ' -f1-2)"

# autorité et certificat du frontal : DNS:localhost et IP:127.0.0.1 (ac_banc.sh ne porte que l'adresse)
(cd "$W/tls" && openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=ac-banc-mandataire \
  -keyout ac.key -out ac.pem -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null \
  && openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=localhost -keyout srv.key -out srv.csr 2>/dev/null \
  && printf 'subjectAltName=DNS:localhost,IP:127.0.0.1\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n' > ext \
  && openssl x509 -req -in srv.csr -CA ac.pem -CAkey ac.key -CAcreateserial -days 2 -extfile ext -out srv.pem 2>/dev/null) \
  || { echo "ARRÊT : certificat"; exit 1; }
umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/juste"; umask 022

mandataire() {  # $1 copie, $2 journal, $3 mode, puis options
  "$P3" -I -B "$BANC/mandataire_banc.py" "$PORT" "$1" "$2" "$W/tls/srv.pem" "$W/tls/srv.key" "$3" "${@:4}" > /dev/null 2>&1 &
  echo $! > "$W/mandataire.pid"; sleep 1
}
arreter() { kill "$(cat "$W/mandataire.pid")" 2>/dev/null; wait "$(cat "$W/mandataire.pid")" 2>/dev/null; }
lance() {  # $1 étape, $2 « oui » : identifiants canaris
  local d=$W/$1 t0 r; mkdir -p "$d/maison"; cp -r "$F/src" "$d/src"
  local v=(HERMETO_PIP__PROXY_URL="$PIPB" HERMETO_CARGO__PROXY_URL="$CARB")
  [ "$2" = oui ] && v+=(HERMETO_PIP__PROXY_LOGIN="$LOGIN" HERMETO_PIP__PROXY_PASSWORD="$MDP" HERMETO_CARGO__PROXY_LOGIN="$LOGIN" HERMETO_CARGO__PROXY_PASSWORD="$MDP")
  t0=$(date +%s)
  env -i HOME="$d/maison" PATH="$PY:/usr/bin:/bin" SSL_CERT_FILE="$W/tls/ac.pem" HTTPS_PROXY="$MORT" HTTP_PROXY="$MORT" "${v[@]}" \
    strace -f -qq -e trace=execve -o "$d/strace.txt" \
    "$W/bin/closure" fetch "$d/src" "$d/out" '[{"type": "pip", "path": "install"}]' --wheels --hermeto-proxies > "$d/log" 2>&1
  r=$?; echo "$r $(( $(date +%s) - t0 ))" > "$d/code"
}
bilan() {  # $1 étape, $2 journal du frontal
  "$P3" -I -B - "$W/$1" "$2" "$F/nous-roues" "$W" "$HOME" "$1" "$PORT" <<'PY'
import collections, hashlib, json, os, re, sys
d, j, nr, w, home, etape, port = sys.argv[1:8]
code, s = open(os.path.join(d, "code")).read().split()
out = os.path.join(d, "out")
c = json.load(open(os.path.join(out, "closure.json"))) if os.path.exists(os.path.join(out, "closure.json")) else {"files": [], "refused": []}
fs = c["files"]
def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()
def deps_pip(o):
    p = os.path.join(o, "deps/pip")
    return {f: sha(os.path.join(p, f)) for f in os.listdir(p)} if os.path.isdir(p) else {}
a, b = deps_pip(nr), deps_pip(out)
raisons = collections.Counter(re.sub(r"[0-9a-f]{16,}", "<hex>", y["reason"])[:150] for y in c["refused"])
def genre(p):
    if "/pypi-proxy/simple/" in p: return "index"
    if "/pypi-proxy/packages/" in p: return "roue" if p.split("?")[0].endswith(".whl") else "sdist"
    if p.endswith("/cargo-proxy/config.json"): return "cargo-config"
    if "/cargo-proxy/crates/" in p: return "cargo-crate"
    if "/cargo-proxy/" in p: return "cargo-index"
    return "autre"
jc = collections.Counter()
for l in open(j) if os.path.exists(j) else []:
    x = l.split()
    if x:
        jc[f"{x[0]} {genre(x[1])} {x[2] if len(x) > 2 else '-'}"] += 1
urls = collections.Counter(("préfixe des fichiers du mandataire" if f["url"].startswith(f"https://localhost:{port}/repository/pypi-proxy/packages/")
                            else f["url"].split("/")[2]) for f in fs if f["path"].endswith(".whl"))
progs, suspens = collections.Counter(), {}
def compte(p, r):
    if r == "0":
        progs[os.path.basename(p) if not p.endswith("tmp-pip/bin/python3") else "python3 (lien de closure)"] += 1
for l in open(os.path.join(d, "strace.txt")):
    m = re.match(r'(\d+) +execve\("([^"]+)", .*\) = (-?\d+)', l)
    if m:
        compte(m.group(2), m.group(3)); continue
    m = re.match(r'(\d+) +execve\("([^"]+)", .*<unfinished \.\.\.>', l)
    if m:
        suspens[m.group(1)] = m.group(2); continue
    m = re.match(r'(\d+) +<\.\.\. execve resumed>.*= (-?\d+)', l)
    if m and m.group(1) in suspens:
        compte(suspens.pop(m.group(1)), m.group(2))
roues = sum(1 for f in fs if f["path"].startswith("pip/") and f["path"].endswith(".whl"))
sdists = sum(1 for f in fs if f["path"].startswith("pip/") and not f["path"].endswith(".whl"))
print(f"{etape} : code {code} en {s} s ; roues {roues} ; sdists {sdists} ; refus {len(c['refused'])} "
      f"({'; '.join(f'{k} ×{v}' for k, v in raisons.most_common(2)) or 'aucun'})")
print(f"  deps/pip égal à nous-roues : {a == b} ({len(b)} fichiers) ; URL des roues : {dict(urls)}")
print(f"  journal du frontal : {dict(sorted(jc.items()))}")
print(f"  lancements : {dict(sorted(progs.items()))} ; tmp-pip restant : {os.path.exists(os.path.join(out, 'tmp-pip'))}")
log = open(os.path.join(d, "log")).read().replace(home, "~").replace(w, "<W>")
for l in log.splitlines():
    if "pip" in l.lower() or "files," in l:
        print("  journal de closure : " + l[:240])
PY
}

podman run -d --name closure-nexus -p 127.0.0.1:18081:8081 -v closure-nexus-data:/nexus-data "$IMAGE" > /dev/null || { echo "ARRÊT : podman run"; exit 1; }
mkdir -p "$N" && chmod 700 "$N"
"$P3" -I -B "$BANC/nexus_banc.py" http://127.0.0.1:18081 closure-nexus "$N/admin.secret" > "$W/nexus-banc.log" 2>&1 || { echo "ARRÊT : nexus_banc.py"; exit 1; }
echo "Nexus : $(podman container inspect -f '{{.ImageName}}' closure-nexus | cut -c1-90)"

# RP-A
"$P3" -I -B "$BANC/nexus_pip.py" http://127.0.0.1:18081 "$N/admin.secret" anonyme faux | tail -1
mandataire "$CA" "$W/rp-a.journal" relais --nexus http://127.0.0.1:18081 --capture --note-auth "$W/juste"
lance RP-A non; arreter; bilan RP-A "$W/rp-a.journal"
# RP-B
"$P3" -I -B "$BANC/nexus_pip.py" http://127.0.0.1:18081 "$N/admin.secret" ferme vrai | tail -1
mandataire "$CB" "$W/rp-b.journal" relais --nexus http://127.0.0.1:18081 --capture --note-auth "$W/juste"
lance RP-B oui; arreter; bilan RP-B "$W/rp-b.journal"

podman rm -f closure-nexus > /dev/null; podman volume rm closure-nexus-data > /dev/null; rm -f "$N/admin.secret"
echo "Nexus retiré : conteneur $(podman container exists closure-nexus && echo présent || echo absent), volume $(podman volume exists closure-nexus-data && echo présent || echo absent), mot de passe $([ -e "$N/admin.secret" ] && echo présent || echo absent)"

# RP-C : copie de la capture RP-B (les bancs copient), mode copie, identifiants exigés
cp -r "$CB" "$W/copie-c"
mandataire "$W/copie-c" "$W/rp-c.journal" copie --exige-auth "$W/juste"
lance RP-C oui; arreter; bilan RP-C "$W/rp-c.journal"

for x in anonyme:"$CA" auth:"$CB"; do
  nom=${x%%:*}; dir=${x#*:}
  if [ -d "$dir" ]; then (cd "$dir" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum) > "$BANC/nexus-captures-pip-roues-$nom.sha256"; fi
  echo "captures $nom : $(wc -l < "$BANC/nexus-captures-pip-roues-$nom.sha256" 2>/dev/null) fichiers, $(du -sh "$dir" 2>/dev/null | cut -f1)"
  "$P3" -I -B -c '
import collections, json, os, sys
c = collections.Counter()
for r, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        if f.endswith(".whl.meta"):
            m = json.load(open(os.path.join(r, f)))
            c[(m.get("code"), m.get("type"), m.get("location"))] += 1
print(f"  .meta des roues : {dict(c)}")' "$dir"
done
echo "canaris dans les captures : $(grep -rlF -e "$LOGIN" -e "$MDP" -e "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" "$CA" "$CB" 2>/dev/null | wc -l) fichier(s)"
echo "mot de passe canari dans les journaux de closure et strace : $(cat "$W"/RP-?/log "$W"/RP-?/strace.txt | grep -cF -e "$MDP" -e "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)") ligne(s)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
