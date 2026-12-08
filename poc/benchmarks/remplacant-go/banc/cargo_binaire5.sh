#!/usr/bin/env bash
# Mesures CB-G4 et CB-S2 du chapitre cargo (cadrage-cargo-binaire.md, additif de 13:24:41Z, prédictions écrites avant ce script) :
#   CB-G4 : les quatre cas git, dépôts et gitconfig produits par closure (closure fetch du code actuel, puis closure unpack), lus par
#           cargo vendor en voie (b), PATH = cargo seul + git ;
#   CB-S2 : sonde --version avec RUSTUP_TOOLCHAIN=closure-sonde, parent à rust-toolchain.toml, réseau ouvert, strace -e connect,
#           pour le vrai cargo et pour une copie de rustup nommée cargo.
# Usage : bash cargo_binaire5.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$TC/cargo" --version)"
mkdir -p "$W/seul" "$W/git"; ln -s "$TC/cargo" "$W/seul/cargo"; ln -s /usr/bin/git "$W/git/git"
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
for c in cargo-rand cargo-randr cargo-uuid cargo-yazi; do
  d=$W/G4-$c; mkdir -p "$d"; copie "$F/git/$c/src" "$d/src"
  "$B" fetch "$d/src" "$d/out" '[{"type": "cargo", "path": "."}]' > "$d/fetch.log" 2>&1; rf=$?
  g=$("$B" unpack "$d/out" "$d/depots" 2> "$d/unpack.log"); ru=$?
  copie "$F/git/$c/src" "$d/p"; mkdir -p "$d/maison" "$d/ch"
  (cd "$d/p" && env -i "PATH=$W/seul:$W/git" "HOME=$d/maison" "CARGO_HOME=$d/ch" CARGO_RESOLVER_INCOMPATIBLE_RUST_VERSIONS=allow CARGO_TERM_COLOR=never \
    "GIT_CONFIG_GLOBAL=$g" GIT_CONFIG_NOSYSTEM=1 CARGO_NET_GIT_FETCH_WITH_CLI=true \
    /usr/bin/strace -f -e trace=execve,connect -o "$d/strace" "$TC/cargo" vendor --locked --versioned-dirs "$d/vendor" > "$d/log" 2>&1); r=$?
  echo "CB-G4 $c : fetch code $rf ; unpack code $ru ($(basename "$g")) ; cargo vendor code $r ; $(crates "$d") ; connexions hors DNS, Fastly, AF_UNSPEC : $(grep 'connect(' "$d/strace" | grep -v -e '127.0.0.53' -e '151.101.' -e '2a04:4e42' -e AF_UNIX -e AF_UNSPEC -c) ; $(tail -c 240 "$d/log" | tr '\n' ' ' | tr -s ' ')"
done
d=$W/S2; mkdir -p "$d/parent/vide" "$d/rh" "$d/ch" "$d/copie"; printf '[toolchain]\nchannel = "1.80.0"\n' > "$d/parent/rust-toolchain.toml"
cp "$HOME/.cargo/bin/rustup" "$d/copie/cargo"
for b in "$TC/cargo" "$d/copie/cargo"; do
  (cd "$d/parent/vide" && env -i PATH=/usr/bin:/bin HOME="$d/parent/vide" RUSTUP_HOME="$d/rh" CARGO_HOME="$d/ch" RUSTUP_TOOLCHAIN=closure-sonde \
    /usr/bin/strace -f -e trace=connect -o "$d/strace" "$b" --version > "$d/log" 2>&1); r=$?
  echo "CB-S2 $([ "$b" = "$TC/cargo" ] && echo "vrai cargo" || echo "copie de rustup") : code $r ; connexions hors AF_UNIX et AF_UNSPEC : $(grep 'connect(' "$d/strace" | grep -v -e AF_UNIX -e AF_UNSPEC -c) ; écrit sous RUSTUP_HOME : $(find "$d/rh" -mindepth 1 | wc -l) ; $(tail -c 240 "$d/log" | tr '\n' ' ' | tr -s ' ')"
done
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
