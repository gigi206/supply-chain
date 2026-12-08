#!/usr/bin/env bash
# Mesure D-C4 du chapitre cargo (décision du propriétaire « Mesurer le vrai Nexus (Reco.) », cadrage-cargo-binaire.md, prédictions
# MN1 à MN4, MN1-H et MN2-H écrites avant ce script) : vrai Nexus 3.94.0 (image présente, conteneur et volume neufs), configuré
# par nexus_banc.py puis nexus_cargo.py, derrière le frontal TLS du banc (mandataire_banc.py en relais, --note-auth : il note
# l'en-tête sans rien exiger, le Nexus exige). cargo 1.99.1 en vendor sur fd, réglages de Hermeto ; Hermeto 0.64.0 sur MN1 et MN2.
# Identifiants CANARIS. Réseau ouvert (le Nexus joint index.crates.io). À la fin : conteneur, volume et mot de passe effacés.
# Usage : bash nexus_cargo.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
N=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus
IMAGE=docker.io/sonatype/nexus3@sha256:2f5fe227cc673b2ac3ec8ac2ebe4c4e3dfa4717ac837396be4469917e5254849
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
HM=$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto
PORT=18443; M=https://127.0.0.1:$PORT/repository/cargo-proxy/
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
if podman container exists closure-nexus || podman volume exists closure-nexus-data || [ -e "$N/admin.secret" ]; then
  echo "ARRÊT : un Nexus de banc existe déjà (conteneur, volume ou $N/admin.secret)"; exit 1
fi
mkdir -p "$W"
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$TC/cargo" --version)"
bash "$BANC/ac_banc.sh" "$W/tls"
umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/juste"; umask 022
mkdir -p "$W/seul" "$W/cales"; ln -s "$TC/cargo" "$W/seul/cargo"
printf '#!/bin/sh\nSSL_CERT_FILE=%s CARGO_HTTP_CAINFO=%s exec %s "$@"\n' "$W/tls/ac.pem" "$W/tls/ac.pem" "$TC/cargo" > "$W/cales/cargo"; chmod +x "$W/cales/cargo"
podman run -d --name closure-nexus -p 127.0.0.1:18081:8081 -v closure-nexus-data:/nexus-data "$IMAGE" > /dev/null || exit 1
mkdir -p "$N" && chmod 700 "$N"
python3 -I "$BANC/nexus_banc.py" http://127.0.0.1:18081 closure-nexus "$N/admin.secret" > "$W/nexus-banc.log" 2>&1 || { echo "ARRÊT : nexus_banc.py ($W/nexus-banc.log)"; exit 1; }
echo "Nexus : $(podman container inspect -f '{{.ImageName}}' closure-nexus | cut -c1-90) ; $(tail -1 "$W/nexus-banc.log")"

copie() { mkdir -p "$2"; (cd "$1" && tar --exclude=./.cargo --exclude=./.git -cf - .) | (cd "$2" && tar -xf -); }
crates() {
  python3 -I - "$1/p/Cargo.lock" "$1/ch/registry/cache" <<'PY'
import hashlib, os, sys, tomllib
lock = tomllib.load(open(sys.argv[1], "rb"))
reg = {f"{p['name']}-{p['version']}": p.get("checksum") for p in lock.get("package", []) if str(p.get("source", "")).startswith(("registry+", "sparse+"))}
vu = {}
if os.path.isdir(sys.argv[2]):
    for dd in os.listdir(sys.argv[2]):
        for f in os.listdir(os.path.join(sys.argv[2], dd)):
            if f.endswith(".crate"):
                vu[f[:-6]] = hashlib.sha256(open(os.path.join(sys.argv[2], dd, f), "rb").read()).hexdigest()
print(f"verrou {len(reg)} ; cache {len(vu)} ; sha256 égaux {sum(1 for k, v in vu.items() if reg.get(k) == v)}")
PY
}
classes() {
  [ -s "$1" ] || { echo "aucune demande"; return; }
  awk '{c = ($2 ~ /config\.json$/) ? "config.json" : (($2 ~ /\/crates\//) ? "crates" : "index"); print c "/" $1 "/" ($3 == "" ? "-" : $3)}' "$1" | sort | uniq -c | tr '\n' ' ' | tr -s ' '
}
fin() { tail -c 300 "$1" | tr '\n' ' ' | tr -s ' '; }
canaris() { grep -c -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" -e "$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)" "$@" 2>/dev/null | awk -F: '{s += $NF} END {print s + 0}'; }
frontal() {  # $1 journal
  python3 -I "$BANC/mandataire_banc.py" "$PORT" "$W/copie" "$1" "$W/tls/srv.pem" "$W/tls/srv.key" relais --nexus http://127.0.0.1:18081 --note-auth "$W/juste" > /dev/null 2>&1 &
  echo $! > "$W/frontal.pid"; sleep 1
}
arreter() { kill "$(cat "$W/frontal.pid")" 2>/dev/null; wait "$(cat "$W/frontal.pid")" 2>/dev/null; }
# vendor : $1 dossier, $2 mot de passe
vendor() {
  local d=$1 pw=$2; copie "$F/cargo-fd/src" "$d/p"; mkdir -p "$d/maison" "$d/ch"
  { printf '[registries.cargo-proxy]\nindex = "sparse+%s"\ntoken = "Basic %s"\n\n[source.crates-io]\nreplace-with = "cargo-proxy"\n\n' "$M" "$(printf '%s:%s' "$LOGIN" "$pw" | base64 -w0)"
    printf '[registry]\nglobal-credential-providers = ["cargo:token"]\n'; } > "$d/ch/config.toml"; chmod 600 "$d/ch/config.toml"
  frontal "$d/journal"
  (cd "$d/p" && env -i "PATH=$W/seul" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow CARGO_TERM_COLOR=never \
    "SSL_CERT_FILE=$W/tls/ac.pem" "$TC/cargo" vendor --locked --versioned-dirs --respect-source-config "$d/vendor" > "$d/log" 2>&1); local r=$?
  arreter; return $r
}
# config.json par le frontal, sans puis avec les identifiants justes
configjson() {
  local d=$1; mkdir -p "$d"; frontal "$d/journal-config"
  echo "config.json sans identifiants : $(curl -s --cacert "$W/tls/ac.pem" -o "$d/config-sans" -w '%{http_code}' "${M}config.json") $(head -c 200 "$d/config-sans" | tr '\n' ' ') ; avec : $(curl -s --cacert "$W/tls/ac.pem" -u "$LOGIN:$MDP" -o "$d/config-avec" -w '%{http_code}' "${M}config.json") $(head -c 200 "$d/config-avec" | tr '\n' ' ')"
  arreter
}
hermeto() {  # $1 dossier
  local d=$1; mkdir -p "$d/maison"; cp -r "$F/cargo-fd/depot" "$d/source"
  frontal "$d/journal"; mkdir -p "$d/cargo-vide"
  # Hermeto ne passe à cargo ni HOME ni CARGO_HOME (CB-E) : cargo prend le dossier de l'utilisateur courant (passage 1 : le
  # ~/.cargo de l'hôte). Sous unshare -rm, c'est root : un dossier vide est monté sur /root (passage 2 : /root/.cargo)
  { printf 'mount --bind %q /root || exit 97\n' "$d/cargo-vide"
    printf '%q ' env -i "HOME=$d/maison" "PATH=$W/cales:/usr/bin:/bin" "SSL_CERT_FILE=$W/tls/ac.pem" "REQUESTS_CA_BUNDLE=$W/tls/ac.pem" \
      "HERMETO_CARGO__PROXY_URL=$M" "HERMETO_CARGO__PROXY_LOGIN=$LOGIN" "HERMETO_CARGO__PROXY_PASSWORD=$MDP" \
      timeout 1800 "$HM" fetch-deps '{"type": "cargo"}' --source "$d/source" --output "$d/output"; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  unshare -rm bash "$d/cmd.sh"; local r=$?
  arreter; return $r
}

for x in MN1:ferme:vrai MN2:ferme:faux MN3:anonyme:vrai MN4:ferme:vrai; do
  IFS=: read -r nom anon req <<< "$x"
  python3 -I "$BANC/nexus_cargo.py" http://127.0.0.1:18081 "$N/admin.secret" "$anon" "$req" > "$W/$nom-nexus.log" 2>&1 || { echo "ARRÊT : nexus_cargo.py ($W/$nom-nexus.log)"; break; }
  echo "== $nom : $(tail -1 "$W/$nom-nexus.log")"
  if [ "$nom" = MN4 ]; then  # mot de passe faux, en dernier (passage 1 : le Nexus limite ensuite le compte, 429)
    vendor "$W/MN4" "$FAUX"; r=$?
    echo "MN4 (mot de passe faux) : code $r ; $(classes "$W/MN4/journal") ; canaris dans la sortie de cargo : $(canaris "$W/MN4/log") ; $(fin "$W/MN4/log" | cut -c1-200)"
    continue
  fi
  echo "$nom $(configjson "$W/$nom-config")"
  vendor "$W/$nom" "$MDP"; r=$?
  echo "$nom cargo vendor : code $r ; $(classes "$W/$nom/journal") ; $(crates "$W/$nom") ; canaris dans la sortie de cargo : $(canaris "$W/$nom/log") ; $(fin "$W/$nom/log" | cut -c1-200)"
  if [ "$nom" != MN3 ]; then
    hermeto "$W/$nom-H"; r=$?
    echo "$nom-H Hermeto 0.64.0 : code $r ; $(classes "$W/$nom-H/journal") ; crates écrites : $(ls "$W/$nom-H/output/deps/cargo" 2>/dev/null | wc -l) ; $(grep -m1 -E '^Error|ERROR' "$W/$nom-H/log" | cut -c1-200)"
  fi
done
podman rm -f closure-nexus > /dev/null; podman volume rm closure-nexus-data > /dev/null; rm -f "$N/admin.secret"
echo "Nexus retiré : conteneur $(podman container exists closure-nexus && echo présent || echo absent), volume $(podman volume exists closure-nexus-data && echo présent || echo absent), mot de passe $([ -e "$N/admin.secret" ] && echo présent || echo effacé)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
