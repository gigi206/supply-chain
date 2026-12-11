#!/usr/bin/env bash
# Pièce E par type, sans réseau, depuis les fermetures d'un rejeu (dossier f/ de rejeu_final.sh) et le binaire de ce rejeu :
# pip-git (pip), propshaft (Bundler), fd (cargo), yarn_classic_e2e (yarn 1, complément TOFU relevé au banc), chacun suivi de son
# témoin (archive valide modifiée après env) sauf pip. Dossiers neufs sous <dossier>/e, rien n'est effacé.
# Usage : bash pieces_e.sh <dossier du rejeu>
set -u
D=$1; B=$D/bin/closure; E=$D/e; mkdir -p "$E"
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
PY=$HOME/.local/share/mise/installs/python/3.13.12/bin/python3
TC=$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin
BUNDLE=/usr/lib/ruby/gems/3.3.0/gems/bundler-2.5.22/exe/bundle
ok() { echo "$1 : $2"; }

# pip : pip-git (dépendance git servie par la fermeture, flit_core de requirements-build.txt)
"$B" env "$D/f/go-pip-git-pip-git" "$E/pip/travail" >/dev/null && "$PY" -m venv "$E/pip/v" \
  && unshare -rn bash -c ". $E/pip/travail/closure.env; export HOME=$E/pip PATH=$E/pip/v/bin:/usr/bin:/bin; cd $F/pip-git/src && $E/pip/v/bin/pip install --no-index -r requirements.txt > $E/pip/pip.log 2>&1" \
  && ok pip "pip-git installé ($(grep -o 'Successfully installed.*' "$E/pip/pip.log"))" || ok pip "ÉCHEC (voir $E/pip/pip.log)"

# Bundler : propshaft, puis gem valide aux sommes internes recalculées
gem_altere() { "$PY" - "$1" "$2" <<'EOF'
import sys, tarfile, io, gzip, hashlib
src = tarfile.open(sys.argv[1]); parts = {m.name: (m, src.extractfile(m).read()) for m in src.getmembers() if m.isreg()}
m, c = parts["metadata.gz"]; parts["metadata.gz"] = (m, gzip.compress(gzip.decompress(c).replace(b"summary: ", b"summary: altered ", 1)))
sums = {a: {n: getattr(hashlib, a.lower())(parts[n][1]).hexdigest() for n in ("metadata.gz", "data.tar.gz")} for a in ("SHA256", "SHA512")}
y = "---\n" + "".join(f"{a}:\n" + "".join(f"  {n}: {h}\n" for n, h in v.items()) for a, v in sums.items())
m, _ = parts["checksums.yaml.gz"]; parts["checksums.yaml.gz"] = (m, gzip.compress(y.encode()))
out = io.BytesIO(); dst = tarfile.open(fileobj=out, mode="w")
for n, (m, c) in parts.items():
    m.size = len(c); dst.addfile(m, io.BytesIO(c))
dst.close(); open(sys.argv[2], "wb").write(out.getvalue())
EOF
}
for cas in sain temoin; do
  W=$E/gem-$cas; mkdir -p "$W"; cp -al "$D/f/go-ruby-propshaft" "$W/s"
  "$B" env "$W/s" "$W/travail" >/dev/null
  if [ $cas = temoin ]; then g=$(ls "$W"/s/deps/gem/rack-3*.gem | head -1); cp "$g" "$W/orig.gem"; rm "$g"; gem_altere "$W/orig.gem" "$g"; fi
  cp -r "$F/ruby/propshaft/src" "$W/src"
  unshare -rn bash -c ". $W/travail/closure.env; export HOME=$W GEM_HOME=$W/gems BUNDLE_PATH=$W/bundle BUNDLE_VERSION=system PATH=/usr/bin:/bin; cd $W/src && ruby $BUNDLE install --local > $W/bundle.log 2>&1"
  r=$?
  if [ $cas = sain ]; then [ $r = 0 ] && ok bundler "propshaft installé ($(grep -o 'Bundle complete.*' "$W/bundle.log"))" || ok bundler "ÉCHEC ($W/bundle.log)"
  else grep -q 'mismatched checksums' "$W/bundle.log" && ok "bundler témoin" "refus : Bundler found mismatched checksums" || ok "bundler témoin" "NON VU ($W/bundle.log)"; fi
done

# cargo : fd sans jemalloc (sa compilation C échoue au gcc de l'hôte), puis crate vendorisée modifiée
W=$E/cargo; mkdir -p "$W"; "$B" env "$D/f/go-reel-cargo-fd" "$W/travail" >/dev/null; cp -r "$F/cargo-fd/src" "$W/src"
unshare -rn bash -c ". $W/travail/closure.env; export PATH=$TC:/usr/bin:/bin CARGO_TARGET_DIR=$W/target; cd $W/src && cargo build --release --locked --no-default-features > $W/build.log 2>&1" \
  && ok cargo "fd construit ($("$W/target/release/fd" --version))" || ok cargo "ÉCHEC ($W/build.log)"
d=$(ls -d "$W"/travail/cargo/vendor/memchr-*/ | head -1); chmod -R u+w "$d"; echo '// altered' >> "$d/src/lib.rs"
unshare -rn bash -c ". $W/travail/closure.env; export PATH=$TC:/usr/bin:/bin CARGO_TARGET_DIR=$W/target2; cd $W/src && cargo build --release --locked --no-default-features > $W/build2.log 2>&1"
grep -q 'listed checksum' "$W/build2.log" && ok "cargo témoin" "refus : the listed checksum has changed" || ok "cargo témoin" "NON VU"

# yarn 1 : yarn_classic_e2e, complément TOFU pour l'entrée sha1 seul, puis archive valide modifiée
W=$E/yarn1; mkdir -p "$W/dl"; U=https://github.com/sindresorhus/camelcase/archive/2f1e273fc50281098d99627fef0853aa431139b5.tar.gz
curl -sSfL -o "$W/dl/a.tgz" "$U" && echo "{\"$U\": {\"sha256\": \"$(sha256sum < "$W/dl/a.tgz" | cut -c1-64)\"}}" > "$W/complement.json"
cp -r "$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/yarn_classic/scenarios/yarn_classic_e2e/in" "$W/src0"
# yarn 1 par le vrai yarn (cadrage-yarn1-binaire.md) : yarn 1.22.22 dans le cache corepack des outils (outils:yarn1)
COREPACK_HOME=$HOME/.cache/supply-chain-poc/outils/corepack "$B" fetch "$W/src0" "$W/sortie" '[{"type": "yarn"}]' --supplement "$W/complement.json" > /dev/null
for cas in sain temoin; do
  w=$W/$cas; mkdir -p "$w"; cp -al "$W/sortie" "$w/sortie"; cp -r "$W/src0" "$w/src"
  "$B" env "$w/sortie" "$w/travail" >/dev/null && "$B" inject "$w/sortie" "$w/src" '[{"type": "yarn"}]' >/dev/null
  if [ $cas = temoin ]; then f=$(ls "$w"/sortie/deps/npm/ansi-align/-/*.tgz); "$PY" - "$f" <<'EOF'
import sys, tarfile, io, gzip, os
p = sys.argv[1]; src = tarfile.open(p, "r:gz"); out = io.BytesIO(); dst = tarfile.open(fileobj=out, mode="w")
for m in src.getmembers():
    c = src.extractfile(m).read() if m.isreg() else None
    if m.name.endswith("/package.json"):
        c = c.replace(b'"description"', b'"x-altered": true, "description"', 1); m.size = len(c)
    dst.addfile(m, io.BytesIO(c) if c is not None else None)
dst.close(); os.unlink(p); open(p, "wb").write(gzip.compress(out.getvalue()))
EOF
  fi
  docker run --rm --network none --user "$(id -u):$(id -g)" -e HOME="$w" -v "$W:$W" -w "$w/src" node:24 sh -c ". $w/travail/closure.env; yarn install --offline --frozen-lockfile --ignore-scripts --cache-folder $w/yc > $w/yarn.log 2>&1"
  r=$?
  if [ $cas = sain ]; then [ $r = 0 ] && ok "yarn 1" "yarn_classic_e2e installé ($(ls "$w/src/node_modules" | wc -l) paquets)" || ok "yarn 1" "ÉCHEC ($w/yarn.log)"
  else grep -q 'Integrity check failed' "$w/yarn.log" && ok "yarn 1 témoin" "refus : Integrity check failed" || ok "yarn 1 témoin" "NON VU"; fi
done
