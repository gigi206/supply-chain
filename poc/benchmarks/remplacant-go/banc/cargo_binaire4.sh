#!/usr/bin/env bash
# Mesures CB-A et CB-S du chapitre cargo (cadrage-cargo-binaire.md, prédictions écrites avant ce script) :
#   CB-A : cargo vendor SANS jeton devant un config.json qui déclare auth-required (captures copiées à part, index rempli en amont) ;
#   CB-S : détection d'une cale rustup copiée (et non liée) sous le nom cargo, sans réseau.
# Identifiants CANARIS du banc. Usage : bash cargo_binaire4.sh <dossier de travail neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
PORT=18443; M=https://127.0.0.1:$PORT/repository/cargo-proxy/
B64=$(printf '%s:%s' canari-login-7f3a canari-mdp-91bd | base64 -w0)
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$TC/cargo" --version)"
if ! (cd "$CAP" && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then echo "ARRÊT : captures changées"; exit 1; fi
bash "$BANC/ac_banc.sh" "$W/tls"
umask 077; printf 'Basic %s' "$B64" > "$W/exige"; umask 022
mkdir -p "$W/seul" "$W/git"; ln -s "$TC/cargo" "$W/seul/cargo"; ln -s /usr/bin/git "$W/git/git"
copie() { mkdir -p "$2"; (cd "$1" && tar --exclude=./.cargo --exclude=./.git -cf - .) | (cd "$2" && tar -xf -); }
reglages() {  # $1 CARGO_HOME, $2 « jeton » ou ""
  mkdir -p "$1"
  { printf '[registries.cargo-proxy]\nindex = "sparse+%s"\n' "$M"; [ "$2" = jeton ] && printf 'token = "Basic %s"\n' "$B64"
    printf '\n[source.crates-io]\nreplace-with = "cargo-proxy"\n'; [ "$2" = jeton ] && printf '\n[registry]\nglobal-credential-providers = ["cargo:token"]\n'; } > "$1/config.toml"
  chmod 600 "$1/config.toml"
}
crates() {
  python3 -I - "$1/p/Cargo.lock" "$1/ch/registry/cache" <<'PY'
import hashlib, os, sys, tomllib
lock = tomllib.load(open(sys.argv[1], "rb"))
reg = {f"{p['name']}-{p['version']}": p.get("checksum") for p in lock.get("package", []) if str(p.get("source", "")).startswith(("registry+", "sparse+"))}
vu, dossiers = {}, []
if os.path.isdir(sys.argv[2]):
    for dd in sorted(os.listdir(sys.argv[2])):
        dossiers.append(dd)
        for f in os.listdir(os.path.join(sys.argv[2], dd)):
            if f.endswith(".crate"):
                vu[f[:-6]] = hashlib.sha256(open(os.path.join(sys.argv[2], dd, f), "rb").read()).hexdigest()
print(f"verrou {len(reg)} ; cache {len(vu)} dans {dossiers} ; sha256 égaux {sum(1 for k, v in vu.items() if reg.get(k) == v)}")
PY
}
classes() {  # demandes du journal par classe (config.json, index, crates) et par en-tête
  [ -f "$1" ] || { echo "aucune demande"; return; }
  awk '{c = ($2 ~ /config\.json$/) ? "config.json" : (($2 ~ /\/crates\//) ? "crates" : "index"); print c "/" $1 "/" ($3 == "" ? "-" : $3)}' "$1" | sort | uniq -c | tr '\n' ' ' | tr -s ' '
}
fin() { tail -c 300 "$1/log" | tr '\n' ' ' | tr -s ' '; }
# cargo sous unshare -rn avec le mandataire de banc : $1 dossier du cas, $2 copie des captures, $3 options du mandataire, puis les
# arguments de cargo vendor
isole() {
  local d=$1 cap=$2 opts=$3; shift 3
  { printf 'cd %q\n' "$d/p"; printf '%q ' env -i "PATH=$W/seul" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow \
      CARGO_TERM_COLOR=never "SSL_CERT_FILE=$W/tls/ac.pem" "$TC/cargo" vendor "$@"; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  mkdir -p "$d/maison"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $cap $d/journal $W/tls/srv.pem $W/tls/srv.key copie $opts > /dev/null 2>&1 &
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
}

# copie des captures (cargo-proxy seul), index rempli une fois en mode amont (réseau), sans identifiants
mkdir -p "$W/cap"; cp -r "$CAP/cargo-proxy" "$W/cap/cargo-proxy"
d=$W/remplir; copie "$F/cargo-fd/src" "$d/p"; reglages "$d/ch" ""; mkdir -p "$d/maison"
python3 -I "$BANC/mandataire_banc.py" "$PORT" "$W/cap" "$d/journal" "$W/tls/srv.pem" "$W/tls/srv.key" amont > /dev/null 2>&1 & pid=$!; sleep 1
(cd "$d/p" && env -i "PATH=$W/seul" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow CARGO_TERM_COLOR=never \
  "SSL_CERT_FILE=$W/tls/ac.pem" "$TC/cargo" vendor --locked --versioned-dirs --respect-source-config "$d/vendor" > "$d/log" 2>&1); r=$?
kill $pid; wait $pid 2>/dev/null
echo "index rempli (mode amont) : code $r ; $(classes "$d/journal") ; $(crates "$d")"
# seconde copie : config.json avec auth-required
cp -r "$W/cap" "$W/cap2"
python3 -I - "$W/cap2/cargo-proxy/config.json.corps" <<'PY'
import json, sys
p = sys.argv[1]; d = json.load(open(p)); d["auth-required"] = True; open(p, "w").write(json.dumps(d))
PY


d=$W/A; copie "$F/cargo-fd/src" "$d/p"; reglages "$d/ch" ""
isole "$d" "$W/cap2" "--note-auth $W/exige" --locked --versioned-dirs --respect-source-config "$d/vendor"; r=$?
echo "CB-A (sans jeton, auth-required) : code $r ; $(classes "$d/journal") ; $(crates "$d") ; $(fin "$d" | cut -c1-220)"
mkdir -p "$W/S/vide" "$W/S/rh" "$W/S/ch" "$W/S/copie"; cp "$HOME/.cargo/bin/rustup" "$W/S/copie/cargo"
for b in "$TC/cargo" "$W/S/copie/cargo"; do
  (cd "$W/S/vide" && env -i PATH=/usr/bin:/bin HOME="$W/S/vide" RUSTUP_HOME="$W/S/rh" CARGO_HOME="$W/S/ch" unshare -rn "$b" --version > "$W/S/log" 2>&1); r=$?
  echo "CB-S $([ "$b" = "$TC/cargo" ] && echo "vrai cargo" || echo "copie de rustup nommée cargo") : code $r ; $(fin "$W/S" | cut -c1-200)"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
