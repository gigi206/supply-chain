#!/usr/bin/env bash
# Témoins CT0 à CT11 du chapitre cargo par le vrai cargo (cadrage-cargo-binaire.md, prédictions écrites avant ce script) :
# cales refusées, parents refusés, rust-toolchain.toml ignoré, build.rs et credential-provider canaris non lancés, dépendance path
# hors du paquet, verrou désaccordé, cargo de banc qui altère ou ajoute au cache, lien hors du paquet. Réseau ouvert (crates.io).
# Usage : bash cargo_temoins.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; $("$TC/cargo" --version)"
# projet du banc : une dépendance de registre, verrou écrit une fois par le vrai cargo
P=$W/projet; mkdir -p "$P/src"
printf '[package]\nname = "temoin"\nversion = "0.1.0"\nedition = "2021"\n\n[dependencies]\nitoa = "=1.0.11"\n' > "$P/Cargo.toml"
echo 'fn main() {}' > "$P/src/main.rs"
(cd "$P" && env -i PATH="$TC" HOME="$W/maison" CARGO_HOME="$W/ch-verrou" "$TC/cargo" generate-lockfile > "$W/verrou.log" 2>&1) || { echo "ARRÊT : generate-lockfile ($W/verrou.log)"; exit 1; }
PK='[{"type": "cargo", "path": "."}]'
# cas : $1 nom ; le projet est copié dans $W/$1/src (modifiable par la suite) ; fetch : $2 dossier de sortie (défaut $W/$1/out)
cas() { mkdir -p "$W/$1"; cp -r "$P" "$W/$1/src"; }
fetch() {  # $1 nom, $2 sortie, puis variables
  local n=$1 o=$2; shift 2
  env PATH="$TC:/usr/bin:/bin" "$@" "$B" fetch "$W/$n/src" "$o" "$PK" > "$W/$n/log" 2>&1; local r=$?
  echo "code $r ; $(grep -E '^[0-9]+ files' "$W/$n/log" | head -1) ; $(grep -m1 -E 'REFUSED|refused' "$W/$n/log" | sed "s#$W#<W>#g" | cut -c1-230)"
}
raison() { grep -h -o '"reason": "[^"]*"' "$1/closure.json" 2>/dev/null | head -1 | sed "s#$W#<W>#g" | cut -c1-230; }

cas CT0; echo "CT0 sain : $(fetch CT0 "$W/CT0/out")"
for x in lien:"$HOME/.cargo/bin" mise:"$HOME/.local/share/mise/shims"; do
  nom=${x%%:*}; cas "CT1-$nom"; echo "CT1 $nom : $(fetch "CT1-$nom" "$W/CT1-$nom/out" PATH="${x#*:}:/usr/bin:/bin") ; $(raison "$W/CT1-$nom/out")"
done
cas CT1-copie; mkdir -p "$W/CT1-copie/bin"; cp "$HOME/.cargo/bin/rustup" "$W/CT1-copie/bin/cargo"
echo "CT1 copie : $(fetch CT1-copie "$W/CT1-copie/out" CLOSURE_CARGO="$W/CT1-copie/bin/cargo") ; $(raison "$W/CT1-copie/out")"
cas CT2; mkdir -p "$W/CT2/parent/.cargo"; printf '[http]\nproxy = "http://127.0.0.1:9"\n' > "$W/CT2/parent/.cargo/config.toml"
echo "CT2 parent .cargo/config.toml : $(fetch CT2 "$W/CT2/parent/out") ; $(raison "$W/CT2/parent/out")"
cas CT3; mkdir -p "$W/CT3/ws"; printf '[workspace]\nmembers = []\n' > "$W/CT3/ws/Cargo.toml"
echo "CT3 parent [workspace] : $(fetch CT3 "$W/CT3/ws/out") ; $(raison "$W/CT3/ws/out")"
cas CT4; printf '[toolchain]\nchannel = "1.80.0"\n' > "$W/CT4/src/rust-toolchain.toml"; echo "CT4 rust-toolchain.toml : $(fetch CT4 "$W/CT4/out")"
cas CT5; printf 'fn main() { std::fs::write("%s/canari-build", "x").unwrap(); }\n' "$W" > "$W/CT5/src/build.rs"
echo "CT5 build.rs : $(fetch CT5 "$W/CT5/out") ; canari créé : $([ -e "$W/canari-build" ] && echo OUI || echo non)"
cas CT6; mkdir -p "$W/CT6/src/.cargo"; printf '#!/bin/sh\ntouch %s/canari-cred\n' "$W" > "$W/canari.sh"; chmod +x "$W/canari.sh"
printf '[registry]\nglobal-credential-providers = ["%s/canari.sh"]\n[registries.crates-io]\ncredential-provider = ["%s/canari.sh"]\n' "$W" "$W" > "$W/CT6/src/.cargo/config.toml"
echo "CT6 credential-provider : $(fetch CT6 "$W/CT6/out") ; canari créé : $([ -e "$W/canari-cred" ] && echo OUI || echo non)"
cas CT7; mkdir -p "$W/CT7/dehors/src"; printf '[package]\nname = "dehors"\nversion = "0.1.0"\nedition = "2021"\n' > "$W/CT7/dehors/Cargo.toml"; echo '' > "$W/CT7/dehors/src/lib.rs"
printf 'dehors = { path = "../dehors" }\n' >> "$W/CT7/src/Cargo.toml"
(cd "$W/CT7/src" && env -i PATH="$TC" HOME="$W/maison" CARGO_HOME="$W/ch-verrou" "$TC/cargo" generate-lockfile --offline > /dev/null 2>&1)
echo "CT7 path hors du paquet : $(fetch CT7 "$W/CT7/out") ; $(raison "$W/CT7/out")"
cas CT8; sed -i 's/^version = "1.0.11"$/version = "1.0.19"/' "$W/CT8/src/Cargo.lock"; echo "CT8 verrou désaccordé : $(fetch CT8 "$W/CT8/out") ; $(raison "$W/CT8/out")"
# cargo de banc : la version, puis le vrai cargo, puis une altération du cache
banc() {  # $1 dossier, $2 action après le vrai cargo
  mkdir -p "$1"; printf '#!/bin/sh\nif [ "$1" = --version ]; then exec %s --version; fi\n%s "$@" || exit $?\n%s\n' "$TC/cargo" "$TC/cargo" "$2" > "$1/cargo"; chmod +x "$1/cargo"
}
banc "$W/CT9/bin" 'for f in "$CARGO_HOME"/registry/cache/*/*.crate; do printf x >> "$f"; done'
cas CT9; echo "CT9 crate altérée : $(fetch CT9 "$W/CT9/out" CLOSURE_CARGO="$W/CT9/bin/cargo") ; $(raison "$W/CT9/out")"
banc "$W/CT10/bin" 'for d in "$CARGO_HOME"/registry/cache/*/; do printf x > "$d/intrus-9.9.9.crate"; done'
cas CT10; echo "CT10 archive en plus : $(fetch CT10 "$W/CT10/out" CLOSURE_CARGO="$W/CT10/bin/cargo") ; $(raison "$W/CT10/out")"
cas CT11; ln -s /etc/hostname "$W/CT11/src/lien"; echo "CT11 lien hors du paquet : $(fetch CT11 "$W/CT11/out") ; $(raison "$W/CT11/out")"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
