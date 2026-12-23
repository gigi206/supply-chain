#!/usr/bin/env bash
# Avis de Grype sur les SBOM de closure face à une référence indépendante (cadrage-noms-sbom.md) :
#   deb  : les 162 paquets du verrou installés par mmdebstrap, rpm : les 222 installés par dnf, hors réseau, dans les images du rejeu ;
#          la base de paquets de la racine (dpkg, rpmdb) et son os-release sont lues par syft 1.38.0, puis Grype 0.104.1.
#   racine : lodash en generic dans un dossier « lodash », et dans un dossier « openssl » ; SBOM propres et façade.
# Compare les triplets (avis, paquet, version). Grype et syft tournent sans réseau. Usage :
#   bash grype_reference.sh <binaire closure> <dossier de travail neuf>
set -u
B=$(realpath "$1"); W=$2; [ ! -e "$W" ] || { echo "ARRÊT : $W existe"; exit 1; }
C=$HOME/.cache/supply-chain-argo-l3; R=$C/remplacant-go; mkdir -p "$W/m" "$W/bin" "$W/ref-deb" "$W/ref-rpm" "$W/lodash" "$W/openssl"; W=$(realpath "$W")
ln -s "$B" "$W/bin/hermeto"
deb() {
  "$B" fetch "$R/deb/src" "$W/deb" '[{"type":"deb"}]' --settings "$R/deb/settings.json" --cache "$R/deb/cache" | tail -1
  "$B" env "$W/deb" "$W/deb-env" > /dev/null; . "$W/deb-env/closure.env"
  podman run --rm --privileged --network none -v "$W/deb:$W/deb:ro" -v "$W/ref-deb:/out" -e SRC="$CLOSURE_APT_SOURCES" localhost/debian-amorce:o2 bash -c \
    'mmdebstrap --mode=root --variant=essential --include=build-essential,debhelper,golang-go,nodejs --hook-dir=/usr/share/mmdebstrap/hooks/file-mirror-automount --format=directory trixie /tmp/root "$SRC" > /out/journal.log 2>&1; mkdir -p /out/racine/etc /out/racine/var/lib/dpkg; cp -L /tmp/root/etc/os-release /out/racine/etc/; cp /tmp/root/var/lib/dpkg/status /out/racine/var/lib/dpkg/; chmod -R a+rX /out/racine'
}
rpm_() {
  "$B" fetch "$R/rpm/src" "$W/rpm" '[{"type":"rpm"}]' --settings "$R/rpm/settings.json" --cache "$R/rpm/cache" | tail -1
  "$B" env "$W/rpm" "$W/rpm-env" > /dev/null
  P=$(python3 -I -c "import json,sys; print(' '.join(sorted({c['name'].split('/')[-1] for c in json.load(open(sys.argv[1]))['components']})))" "$W/rpm/bom.json")
  podman run --rm --network none -v "$W/rpm:$W/rpm:ro" -v "$W/rpm-env:$W/rpm-env:ro" -v "$W/ref-rpm:/out" -e R="$W/rpm-env/rpm/x86_64/repos.d" -e P="$P" localhost/rocky98:o2 bash -c \
    'rpm --root /tmp/r --initdb && rpm --root /tmp/r --import /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9 && dnf -y --installroot=/tmp/r --releasever=9 --setopt=reposdir=$R --setopt=install_weak_deps=False install $P > /out/journal.log 2>&1; mkdir -p /out/racine/etc /out/racine/var/lib; cp -r /tmp/r/var/lib/rpm /out/racine/var/lib/; cp -L /tmp/r/etc/os-release /out/racine/etc/ || cp -L /etc/os-release /out/racine/etc/; chmod -R a+rX /out/racine'
  cp -r "$R/rpm/src" "$W/src-rpm"; printf 'closure:\n  hosts:\n  - dl.rockylinux.org\n' > "$W/config.yaml"; facade rpm "$W/src-rpm" '[{"type": "rpm"}]' --config-file "$W/config.yaml"
}
facade() {  # nom, sources, paquets, options globales
  (cd "$2" && git init -q && git remote add origin https://example.org/x && git add -A && git -c user.name=b -c user.email=b@example.org commit -q -m x)
  for f in cyclonedx spdx; do env -i HOME="$W/m" PATH=/usr/bin:/bin CLOSURE_CACHE="$R/rpm/cache" "$W/bin/hermeto" "${@:4}" fetch-deps --source "$2" --output "$W/facade-$1-$f" --sbom-output-type $f "$3" > "$W/facade-$1-$f.log" 2>&1 || echo "façade $1 $f : code $?"; done
}
racine() {
  lu=https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz; ls=$(curl -s -f -L --max-time 60 "$lu" | sha256sum | cut -c1-64)
  printf 'metadata:\n  version: "1.0"\nartifacts:\n  - download_url: %s\n    filename: lodash.tgz\n    checksum: "sha256:%s"\n' "$lu" "$ls" > "$W/openssl/artifacts.lock.yaml"
  sed 's/"1.0"/"closure-1.0"/; $a\    purl: pkg:npm/lodash@4.17.20' "$W/openssl/artifacts.lock.yaml" > "$W/lodash/artifacts.lock.yaml"
  for d in lodash openssl; do "$B" fetch "$W/$d" "$W/s-$d" '[{"type":"generic"}]' | tail -1; done
  facade lodash "$W/lodash" '[{"type": "generic"}]'
}
deb & rpm_ & racine & wait
python3 -I - "$W" <<'PY'
import concurrent.futures as cf, json, pathlib, shutil, subprocess, sys
W = pathlib.Path(sys.argv[1]); H = pathlib.Path.home(); I = H / ".local/share/mise/installs"
env = {"PATH": "/usr/bin:/bin", "HOME": str(W / "m"), "GRYPE_DB_CACHE_DIR": str(H / ".cache/supply-chain-argo-l3/cdx-temoins/grype/db"), "GRYPE_DB_AUTO_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_VALIDATE_AGE": "false", "SYFT_CHECK_FOR_APP_UPDATE": "false"}
def lancer(*a): return subprocess.run(["unshare", "-rn", *map(str, a)], env=env, capture_output=True, text=True)
for t in ("deb", "rpm"):
    r = lancer(I / "aqua-anchore-syft/1.38.0/syft", "scan", f"dir:{W}/ref-{t}/racine", "-o", f"cyclonedx-json={W}/ref-{t}.json"); cs = json.loads((W / f"ref-{t}.json").read_text())["components"]
    cs = [c for c in cs if c.get("purl", "").startswith(f"pkg:{t}/")]; print(f"référence {t} : syft code {r.returncode}, {len(cs)} paquets ; forme : {[c['purl'] for c in cs if 'libc6@' in c['purl'] or 'glibc@' in c['purl'] or 'libstdc' in c['purl'] or 'binutils@' in c['purl']][:4]}")
shutil.copy(H / ".cache/supply-chain-argo-l3/remplacant-go/rpm/hermeto/out/bom.json", W / "hermeto-rpm.json")
np = lambda f: sorted((c["name"], c["purl"]) for c in json.loads((W / f).read_text())["components"])
a, b = np("hermeto-rpm.json"), np("facade-rpm-cyclonedx/bom.json"); print(f"façade rpm face à Hermeto : noms et PURL {'égaux' if a == b else 'DIFFÉRENTS'} ({len(a)}, {len(b)}) ; PURL seules {'égales' if sorted(x[1] for x in a) == sorted(x[1] for x in b) else 'DIFFÉRENTES'}")
cas = [("ref-deb.json", ""), ("deb/bom.json", ""), ("deb/bom.spdx.json", ""), ("deb/bom.json", "debian:13"), ("ref-rpm.json", ""), ("rpm/bom.json", ""), ("rpm/bom.json", "rockylinux:9.7"), ("rpm/bom.spdx.json", "rockylinux:9.7"),
       ("facade-rpm-cyclonedx/bom.json", ""), ("facade-rpm-cyclonedx/bom.json", "rockylinux:9.7"), ("facade-rpm-spdx/bom.json", "rockylinux:9.7"), ("hermeto-rpm.json", "rockylinux:9.7"),
       ("s-lodash/bom.json", ""), ("s-lodash/bom.spdx.json", ""), ("facade-lodash-cyclonedx/bom.json", ""), ("facade-lodash-spdx/bom.json", ""), ("s-openssl/bom.json", ""), ("s-openssl/bom.spdx.json", "")]
def lire(c):
    r = lancer(I / "aqua-anchore-grype/0.104.1/grype", f"sbom:{W}/{c[0]}", "-o", "json", *(["--distro", c[1]] if c[1] else []))
    m = json.loads(r.stdout)["matches"] if r.returncode == 0 else []
    return r.returncode, {(x["vulnerability"]["id"], x["artifact"]["name"], x["artifact"]["version"]) for x in m}, "distribution inconnue signalée" if "distro" in r.stderr else ""
with cf.ThreadPoolExecutor(4) as ex: res = dict(zip(cas, ex.map(lire, cas)))
for (n, d), (code, s, note) in res.items():
    l = f"{n:32} {d or '-':13} code {code} ; {len(s):4} triplets, {len({x[0] for x in s}):3} identifiants, {len({x[1] for x in s}):3} paquets"
    t = "deb" if n.startswith("deb") else "rpm" if "rpm" in n else ""
    if t and not n.startswith("ref"):
        ref = res[(f"ref-{t}.json", "")][1]; a, b = ref - s, s - ref
        l += f" ; face à la référence : manquent {len(a)} ({len({x[0] for x in ref} - {x[0] for x in s})} identifiants) {sorted(a)[:2] if a else ''}, en plus {len(b)} {sorted(b)[:2] if b else ''}"
    elif "lodash" in n or "openssl" in n: l += f" ; {sorted(s)}"
    print(l + (f" ; {note}" if note else ""))
PY
