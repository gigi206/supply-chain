#!/usr/bin/env bash
# Témoin P-Grype du cadrage (README.md, section 6) : Grype 0.104.1 lit chaque SBOM de closure (CycloneDX 1.6 et SPDX 2.3), et ses avis
# sont comparés à ceux du SBOM de Hermeto 0.64.0 du même projet, quand il existe (sorties du 27/11). Prédictions PG : revue-adr-0009.md.
# Grype tourne sans réseau (unshare -rn) sur la base du banc des fermetures, lue telle quelle. Les fermetures sont prises par le réseau.
# Usage : bash grype_sbom.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
[ ! -e "$W" ] || { echo "ARRÊT : $W existe déjà"; exit 1; }
BANC=$(cd "$(dirname "$0")" && pwd); D=$(cd "$BANC/../../../.." && pwd)
C=$HOME/.cache/supply-chain-argo-l3; R=$C/remplacant-go; REEL=$C/fermetures/reel; MI=$HOME/.local/share/mise/installs
G=$MI/aqua-anchore-grype/0.104.1/grype; DB=$C/cdx-temoins/grype/db
O=$HOME/.cache/supply-chain-poc/outils
export PATH="$MI/python/3.13.12/bin:$MI/node/22.22.0/bin:$O/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin:$HOME/.rustup/toolchains/1.99.1-x86_64-unknown-linux-gnu/bin:$MI/aqua-pnpm-pnpm/12.26.0:$O/corepack/bin:/usr/bin:/bin"
export COREPACK_HOME=$O/corepack COREPACK_ENABLE_NETWORK=0; unset GOROOT
mkdir -p "$W/v" "$W/maison"
grype_() { unshare -rn env HOME="$W/maison" GRYPE_DB_CACHE_DIR="$DB" GRYPE_DB_AUTO_UPDATE=false GRYPE_CHECK_FOR_APP_UPDATE=false GRYPE_DB_VALIDATE_AGE=false "$G" "$@"; }
echo "début $(date -u +%FT%TZ) ; closure $(sha256sum < "$B" | cut -c1-16) ; $("$G" version | sed -n 's/^Version: *//p') ; base : $(grype_ db status | sed -n 's/^Built: *//p')"
prendre() {  # nom, sources, paquets, options...
  local n=$1 s=$2 p=$3; shift 3
  "$B" fetch "$s" "$W/$n" "$p" "$@" > "$W/v/$n.log" 2>&1; echo "$n : closure code $? ; $(tail -1 "$W/v/$n.log" | cut -c1-160)"
}
mkdir -p "$W/lodash"
lu=https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz; ls=$(curl -s -f -L --max-time 120 "$lu" | sha256sum | cut -c1-64)
printf 'metadata:\n  version: "closure-1.0"\nartifacts:\n  - download_url: %s\n    filename: lodash.tgz\n    checksum: "sha256:%s"\n    purl: pkg:npm/lodash@4.17.20\n' "$lu" "$ls" > "$W/lodash/artifacts.lock.yaml"
sed 's/closure-1.0/1.0/; /purl:/d' "$W/lodash/artifacts.lock.yaml" > "$W/lodash.tmp"; mkdir -p "$W/lodash-nu"; mv "$W/lodash.tmp" "$W/lodash-nu/artifacts.lock.yaml"
prendre f-sample "$D/poc/sample-app" '[{"type":"gomod"},{"type":"npm","path":"web"}]' &
prendre f-go-oras "$REEL/go-oras/src" '[{"type":"gomod"}]' &
prendre f-go-yq "$REEL/go-yq/src" '[{"type":"gomod"}]' &
prendre f-npm-setup-node "$REEL/npm-setup-node/src" '[{"type":"npm"}]' &
prendre f-npm-cache "$REEL/npm-cache/src" '[{"type":"npm"}]' &
prendre f-cargo-fd "$REEL/cargo-fd/src" '[{"type":"cargo"}]' &
prendre f-pnpm-ni "$REEL/pnpm-ni/src" '[{"type":"pnpm"}]' &
prendre f-yarn-traefik "$REEL/yarn-traefik/src" '[{"type":"yarn","path":"webui"}]' --supplement "$REEL/yarn-traefik/complement.json" &
wait
prendre f-pip-sigstore "$REEL/pip-sigstore/src" '[{"type":"pip","path":"install"}]' &
prendre f-uv-docker "$REEL/uv-docker/src" '[{"type":"x-uv"}]' &
prendre f-propshaft "$REEL/ruby/propshaft/src" '[{"type":"bundler"}]' &
prendre f-lodash "$W/lodash" '[{"type":"generic"}]' &
prendre f-lodash-nu "$W/lodash-nu" '[{"type":"generic"}]' &
prendre f-deb "$R/deb/src" '[{"type":"deb"}]' --settings "$R/deb/settings.json" --cache "$R/deb/cache" &
prendre f-rpm "$R/rpm/src" '[{"type":"rpm"}]' --settings "$R/rpm/settings.json" --cache "$R/rpm/cache" &
wait
lire() { grype_ "sbom:$1" -o json --file "$W/v/$2.json" "${@:3}" > "$W/v/$2.err" 2>&1; echo $? > "$W/v/$2.code"; }
for d in "$W"/f-*; do n=$(basename "$d"); n=${n#f-}
  lire "$d/bom.json" "$n.cdx" & lire "$d/bom.spdx.json" "$n.spdx" &
  h=$REEL/$n/hermeto/bom.json; [ -f "$h" ] && lire "$h" "$n.hermeto" &
  wait
done
lire "$W/f-deb/bom.json" deb.distro --distro debian:13; lire "$W/f-rpm/bom.json" rpm.distro --distro rockylinux:9
python3 -I - "$W/v" <<'PY'
import json, pathlib, sys
v = pathlib.Path(sys.argv[1])
def avis(n):
    c = v / f"{n}.code"
    if not c.exists(): return None, None
    code = c.read_text().strip()
    if code != "0": return code, set()
    return code, {(m["vulnerability"]["id"], m["artifact"]["name"], m["artifact"]["version"]) for m in json.loads((v / f"{n}.json").read_text())["matches"]}
for n in sorted(x.name[:-9] for x in v.glob("*.cdx.code")):
    (cc, a), (cs, b), (ch, h) = avis(n + ".cdx"), avis(n + ".spdx"), avis(n + ".hermeto")
    l = f"{n} : CycloneDX code {cc}, {len(a)} avis ; SPDX code {cs}, {len(b)} avis ; mêmes avis : {'oui' if a == b else 'NON ' + str(sorted(a ^ b)[:4])}"
    if h is not None: l += f" ; Hermeto code {ch}, {len(h)} avis, absents de closure : {len(h - a)} {sorted(h - a)[:3] if h - a else ''}, en plus chez closure : {len(a - h)} {sorted(a - h)[:3] if a - h else ''}"
    print(l)
for n in ("deb.distro", "rpm.distro"):
    c, a = avis(n); print(f"{n} (distribution donnée en option) : code {c}, {len(a)} avis")
print("lodash :", sorted(avis("lodash.cdx")[1])); print("lodash sans purl déclaré :", sorted(avis("lodash-nu.cdx")[1]))
PY
echo "fin $(date -u +%FT%TZ)"
