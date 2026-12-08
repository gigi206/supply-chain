#!/usr/bin/env bash
# Compléments CB (troisième script) du chapitre cargo (cadrage-cargo-binaire.md, prédictions écrites avant ce script) :
#   CB-M1f/M2f : cargo fetch --locked (rustc dans le PATH) sous mandataire exigeant l'en-tête, config.json sans puis avec
#                auth-required ; CB-M1b : CB-M1 (vendor) relancée ; CB-G3 : cargo-randr, cargo-uuid, cargo-yazi par vendor, voie (b).
# Identifiants CANARIS du banc. Usage : bash cargo_binaire3.sh <dossier de travail neuf>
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


# isole_fetch : comme isole, avec cargo fetch et le dossier de la chaîne (rustc compris) dans le PATH
isole_fetch() {
  local d=$1 cap=$2 opts=$3
  { printf 'cd %q\n' "$d/p"; printf '%q ' env -i "PATH=$TC" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow \
      CARGO_TERM_COLOR=never "SSL_CERT_FILE=$W/tls/ac.pem" "$TC/cargo" fetch --locked; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  mkdir -p "$d/maison"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $cap $d/journal $W/tls/srv.pem $W/tls/srv.key copie $opts > /dev/null 2>&1 &
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
}
for x in M1f:cap M2f:cap2; do
  IFS=: read -r nom cap <<< "$x"
  d=$W/$nom; copie "$F/cargo-fd/src" "$d/p"; reglages "$d/ch" jeton
  isole_fetch "$d" "$W/$cap" "--exige-auth $W/exige"; r=$?
  echo "CB-$nom (fetch, $cap) : code $r ; $(classes "$d/journal") ; $(crates "$d") ; $(fin "$d" | cut -c1-160)"
done
d=$W/M1b; copie "$F/cargo-fd/src" "$d/p"; reglages "$d/ch" jeton
isole "$d" "$W/cap" "--exige-auth $W/exige" --locked --versioned-dirs --respect-source-config "$d/vendor"; r=$?
echo "CB-M1b (vendor, cap, relancée) : code $r ; $(classes "$d/journal") ; $(crates "$d") ; $(fin "$d" | cut -c1-160)"
for c in cargo-randr cargo-uuid cargo-yazi; do
  d=$W/G3-$c; copie "$F/git/$c/src" "$d/p"; mkdir -p "$d/maison" "$d/ch"
  (cd "$d/p" && env -i "PATH=$W/seul:$W/git" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow CARGO_TERM_COLOR=never \
    "GIT_CONFIG_GLOBAL=$F/git/$c/depots-O/gitconfig" GIT_CONFIG_NOSYSTEM=1 CARGO_NET_GIT_FETCH_WITH_CLI=true \
    /usr/bin/strace -f -e trace=execve,connect -o "$d/strace" "$TC/cargo" vendor --locked --versioned-dirs "$d/vendor" > "$d/log" 2>&1); r=$?
  echo "CB-G3 $c : code $r ; $(crates "$d") ; programmes : $(grep -oE 'execve\("[^"]+"' "$d/strace" | sed -E 's/execve\("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr '\n' ' ' | tr -s ' ') ; connexions hors DNS, Fastly et AF_UNSPEC : $(grep 'connect(' "$d/strace" | grep -v -e '127.0.0.53' -e '151.101.' -e '2a04:4e42' -e AF_UNIX -e AF_UNSPEC -c) ; $(fin "$d" | cut -c1-120)"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
