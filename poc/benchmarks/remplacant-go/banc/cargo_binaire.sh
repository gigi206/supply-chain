#!/usr/bin/env bash
# Mesures CB du chapitre cargo par le vrai cargo (cadrage-cargo-binaire.md, prédictions et additif écrits avant ce script).
# Vrai cargo 1.99.1 de la chaîne rustup (jamais la cale), copies jetables sans .cargo/ ni .git/, env -i, CARGO_HOME neuf.
#   CB-F/F2 fetch --locked (ripgrep, fd) ; CB-V vendor ; CB-X/X2 execve et PATH sans rustc ; CB-H connexions ; CB-P/P2 parents ;
#   CB-K credential-provider canari ; CB-G dépendance git par la voie (b) ; CB-D verrou désaccordé ; CB-T autorité TLS ;
#   CB-V2 vendor/ de closure env contre cargo vendor (fd) ; CB-E environnement de cargo chez Hermeto ; CB-R cale rustup.
# Usage : bash cargo_binaire.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
HM=$HOME/.cache/supply-chain-poc/outils/hermeto/bin/hermeto
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$TC/cargo" --version)"
# un PATH qui ne contient que cargo (CB-X2) ; le PATH ordinaire : le dossier de la chaîne
mkdir -p "$W/seul"; ln -s "$TC/cargo" "$W/seul/cargo"

copie() { mkdir -p "$2"; (cd "$1" && tar --exclude=./.cargo --exclude=./.git -cf - .) | (cd "$2" && tar -xf -); }
# lance : $1 dossier du cas (projet dans $1/p), $2 PATH, puis variables en plus (NOM=val) et la commande cargo
lance() {
  local d=$1 p=$2; shift 2
  mkdir -p "$d/maison" "$d/ch"
  local e=(env -i "PATH=$p" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow CARGO_TERM_COLOR=never)
  while [ $# -gt 0 ] && [[ $1 =~ ^[A-Z_][A-Z0-9_]*= ]]; do e+=("$1"); shift; done
  (cd "$d/p" && "${e[@]}" /usr/bin/strace -f -e trace=execve,connect -o "$d/strace" "$@" > "$d/log" 2>&1)
}
# crates : le cache de cargo face aux entrées de registre de Cargo.lock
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
egaux = sum(1 for k, v in vu.items() if reg.get(k) == v)
print(f"verrou {len(reg)} ; cache {len(vu)} dans {dossiers} ; sha256 égaux au checksum {egaux} ; manquants {sorted(set(reg) - set(vu))[:5]} ; en plus {sorted(set(vu) - set(reg))[:5]}")
PY
}
programmes() { grep -oE 'execve\("[^"]+"' "$1/strace" | sed -E 's/execve\("//; s/"$//' | xargs -r -n1 basename | sort | uniq -c | tr '\n' ' ' | tr -s ' '; }
connexions() {
  python3 -I - "$1/strace" <<'PY2'
import collections, re, sys
c = collections.Counter()
for l in open(sys.argv[1]):
    m = re.search(r'connect\(.*?sin6?_port=htons\((\d+)\).*?(?:inet_addr\("([^"]+)"\)|inet_pton\(AF_INET6, "([^"]+)")', l)
    if m:
        c[f"{m.group(2) or m.group(3)}:{m.group(1)}"] += 1
    elif re.search(r'connect\(.*AF_UNIX', l):
        c["unix"] += 1
print(" ".join(f"{k}×{v}" for k, v in sorted(c.items())) or "aucune")
PY2
}
fin() { tail -c 300 "$1/log" | tr '\n' ' ' | tr -s ' '; }

echo "== hôtes : index.crates.io $(getent ahostsv4 index.crates.io | awk '{print $1}' | sort -u | tr '\n' ' ') ; static.crates.io $(getent ahostsv4 static.crates.io | awk '{print $1}' | sort -u | tr '\n' ' ')"
for c in ripgrep fd; do
  for n in 1 2; do
    d=$W/F$n-$c; copie "$F/cargo-$c/src" "$d/p"; lance "$d" "$TC" "$TC/cargo" fetch --locked; r=$?
    echo "CB-F$([ $n = 2 ] && echo 2) $c : code $r ; $(crates "$d")"
    [ $n = 1 ] && echo "CB-X fetch $c : $(programmes "$d")" && echo "CB-H fetch $c : $(connexions "$d")"
  done
  a=$(cd "$W/F1-$c/ch/registry/cache" && find . -name '*.crate' -exec sha256sum {} + | sort); b=$(cd "$W/F2-$c/ch/registry/cache" && find . -name '*.crate' -exec sha256sum {} + | sort)
  echo "CB-F2 $c : mêmes octets aux deux passages : $([ "$a" = "$b" ] && echo oui || echo NON)"
  d=$W/V-$c; copie "$F/cargo-$c/src" "$d/p"; lance "$d" "$TC" "$TC/cargo" vendor --locked --versioned-dirs "$d/vendor"; r=$?
  echo "CB-V $c : code $r ; $(crates "$d") ; vendor : $(ls "$d/vendor" 2>/dev/null | wc -l) dossiers"
  echo "CB-X vendor $c : $(programmes "$d")"
done
d=$W/X2-fetch; copie "$F/cargo-fd/src" "$d/p"; lance "$d" "$W/seul" "$TC/cargo" fetch --locked; echo "CB-X2 fetch, PATH sans rustc : code $? ; $(crates "$d") ; $(fin "$d" | cut -c1-160)"
d=$W/X2-vendor; copie "$F/cargo-fd/src" "$d/p"; lance "$d" "$W/seul" "$TC/cargo" vendor --locked --versioned-dirs "$d/vendor"; echo "CB-X2 vendor, PATH sans rustc : code $? ; $(fin "$d" | cut -c1-160)"

# CB-P : .cargo/config.toml dans un parent (mandataire HTTP mort) ; CB-P2 : Cargo.toml à [workspace] dans un parent
d=$W/P; mkdir -p "$d/parent/.cargo"; printf '[http]\nproxy = "http://127.0.0.1:9"\n' > "$d/parent/.cargo/config.toml"
copie "$F/cargo-fd/src" "$d/parent/p"; mkdir -p "$d/maison" "$d/ch"
(cd "$d/parent/p" && env -i "PATH=$TC" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_TERM_COLOR=never "$TC/cargo" fetch --locked > "$d/log" 2>&1); echo "CB-P parent .cargo/config.toml : code $? ; $(fin "$d" | cut -c1-200)"
d=$W/P2; mkdir -p "$d/ws"; printf '[workspace]\nmembers = []\n' > "$d/ws/Cargo.toml"
copie "$F/cargo-fd/src" "$d/ws/p"; mkdir -p "$d/maison" "$d/ch"
(cd "$d/ws/p" && env -i "PATH=$TC" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_TERM_COLOR=never "$TC/cargo" fetch --locked > "$d/log" 2>&1); echo "CB-P2 parent Cargo.toml [workspace] : code $? ; $(fin "$d" | cut -c1-200)"

# CB-K : .cargo/config.toml du projet laissé, credential-provider et global-credential-providers canaris
d=$W/K; copie "$F/cargo-fd/src" "$d/p"; mkdir -p "$d/p/.cargo"
printf '#!/bin/sh\ntouch %s/canari-k\n' "$d" > "$d/canari.sh"; chmod +x "$d/canari.sh"
printf '[registry]\nglobal-credential-providers = ["%s/canari.sh"]\n[registries.crates-io]\ncredential-provider = ["%s/canari.sh"]\n' "$d" "$d" > "$d/p/.cargo/config.toml"
lance "$d" "$TC" "$TC/cargo" fetch --locked; echo "CB-K credential-provider canari : code $? ; canari créé : $([ -e "$d/canari-k" ] && echo OUI || echo non) ; $(programmes "$d")"

# CB-G : cargo-rand, voie (b) : git par la ligne de commande, gitconfig du cas (file:// seul, insteadOf vers le dépôt nu)
d=$W/G; copie "$F/git/cargo-rand/src" "$d/p"; mkdir -p "$d/git"; ln -s /usr/bin/git "$d/git/git"
lance "$d" "$TC:$d/git" "GIT_CONFIG_GLOBAL=$F/git/cargo-rand/depots-O/gitconfig" GIT_CONFIG_NOSYSTEM=1 CARGO_NET_GIT_FETCH_WITH_CLI=true "$TC/cargo" fetch --locked; r=$?
echo "CB-G cargo-rand (b) : code $r ; $(crates "$d") ; git : $(ls "$d/ch/git/db" 2>/dev/null | tr '\n' ' ') ; $(programmes "$d") ; $(connexions "$d")"

# CB-D : verrou désaccordé (version de la première entrée de registre changée)
d=$W/D; copie "$F/cargo-fd/src" "$d/p"
python3 -I - "$d/p/Cargo.lock" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p).read()
m = re.search(r'\[\[package\]\]\nname = "([^"]+)"\nversion = "([^"]+)"\nsource = "registry', t)
t = t[:m.start(2)] + m.group(2) + "9" + t[m.end(2):]; open(p, "w").write(t); print("version changée :", m.group(1))
PY
lance "$d" "$TC" "$TC/cargo" fetch --locked; echo "CB-D verrou désaccordé : code $? ; $(fin "$d" | cut -c1-200)"

# CB-T : autorité TLS de banc, mandataire de banc en copie (config.json capturé), SSL_CERT_FILE seul puis CARGO_HTTP_CAINFO seul
bash "$BANC/ac_banc.sh" "$W/tls"
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
for x in ssl:SSL_CERT_FILE cainfo:CARGO_HTTP_CAINFO; do
  nom=${x%%:*}; var=${x#*:}; d=$W/T-$nom; copie "$F/cargo-fd/src" "$d/p"; mkdir -p "$d/ch"
  printf '[source.crates-io]\nreplace-with = "banc"\n[source.banc]\nregistry = "sparse+https://127.0.0.1:18443/repository/cargo-proxy/"\n' > "$d/ch/config.toml"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py 18443 $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie > /dev/null 2>&1 & sleep 1
    cd $d/p && env -i PATH=$TC HOME=$d/maison CARGO_HOME=$d/ch CARGO_TERM_COLOR=never $var=$W/tls/ac.pem $TC/cargo fetch --locked > $d/log 2>&1; r=\$?; kill %1; exit \$r"
  echo "CB-T $var seul : code $? ; demandes : $(awk '{print $1, $2}' "$d/journal" 2>/dev/null | head -3 | tr '\n' ';') ; $(fin "$d" | cut -c1-160)"
done

# CB-V2 : vendor/ de closure env face à cargo vendor --versioned-dirs (fd)
d=$W/V2; copie "$F/cargo-fd/src" "$d/src"
"$B" fetch "$d/src" "$d/out" '[{"type": "cargo", "path": "."}]' > "$d/fetch.log" 2>&1 && "$B" env "$d/out" "$d/travail" > /dev/null 2>&1
python3 -I - "$d/travail/cargo/vendor" "$W/V-fd/vendor" <<'PY'
import hashlib, json, os, sys
def arbre(d):
    r = {}
    for b, _, fs in os.walk(d):
        for f in fs:
            p = os.path.join(b, f); r[os.path.relpath(p, d)] = open(p, "rb").read()
    return r
a, b = arbre(sys.argv[1]), arbre(sys.argv[2])
crates = {k for k in set(a) | set(b) if not k.endswith(".cargo-checksum.json")}
dif = sorted(k for k in crates if a.get(k) != b.get(k))
ck = sorted(k for k in set(a) | set(b) if k.endswith(".cargo-checksum.json"))
octets = sum(1 for k in ck if a.get(k) == b.get(k))
sens = sum(1 for k in ck if k in a and k in b and json.loads(a[k]) == json.loads(b[k]))
print(f"CB-V2 fd : fichiers de crates {len(crates)}, différents {len(dif)} {dif[:4]} ; .cargo-checksum.json {len(ck)} : égaux octet pour octet {octets}, égaux en JSON {sens}")
PY

# CB-E : environnement de cargo lancé par Hermeto 0.64.0 (fd, réseau)
d=$W/E; copie "$F/cargo-fd/src" "$d/src"; mkdir -p "$d/maison"
(env -i HOME="$d/maison" PATH="$TC:/usr/bin:/bin" /usr/bin/strace -f -v -s 512 -e trace=execve -o "$d/strace" "$HM" fetch-deps cargo --source "$d/src" --output "$d/out" > "$d/log" 2>&1); r=$?
echo "CB-E Hermeto : code $r ; environnement de cargo : $(grep -m1 -E 'execve\("[^"]*/cargo", \["cargo", "vendor"' "$d/strace" | grep -oE '\], \[.*\]\) ' | cut -c1-300)"

# CB-R : la cale rustup (lien ~/.cargo/bin/cargo -> rustup), RUSTUP_HOME et CARGO_HOME vides, projet à rust-toolchain.toml
d=$W/R; copie "$F/cargo-fd/src" "$d/p"; printf '[toolchain]\nchannel = "1.80.0"\n' > "$d/p/rust-toolchain.toml"; mkdir -p "$d/rh" "$d/ch" "$d/maison"
touch "$W/repere"; sleep 1
(cd "$d/p" && unshare -rn env -i PATH=/usr/bin:/bin HOME="$d/maison" RUSTUP_HOME="$d/rh" CARGO_HOME="$d/ch" "$HOME/.cargo/bin/cargo" fetch --locked > "$d/log" 2>&1)
echo "CB-R cale rustup : code $? ; $(fin "$d" | cut -c1-240) ; écrit sous ~/.rustup et ~/.cargo depuis le repère : $(find "$HOME/.rustup" "$HOME/.cargo" -newer "$W/repere" 2>/dev/null | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
