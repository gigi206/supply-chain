#!/usr/bin/env bash
# Sonde du 23/12 (cadrage-noms-sbom.md) : formes de la racine SPDX et du qualificatif distro lues par Grype. Usage : bash grype_racine_formes.sh <dossier neuf avec m/ et lodash/> <~/.cache/…/remplacant-go>
T=$1; R=$2; B=$R/moderniser/bin/neuf-a
lu=https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz; ls=$(curl -s -f -L --max-time 60 $lu | sha256sum | cut -c1-64)
printf 'metadata:\n  version: "closure-1.0"\nartifacts:\n  - download_url: %s\n    filename: lodash.tgz\n    checksum: "sha256:%s"\n    purl: pkg:npm/lodash@4.17.20\n' $lu $ls > $T/lodash/artifacts.lock.yaml
$B fetch $T/lodash $T/f-lodash '[{"type":"generic"}]' | tail -1 &
$B fetch $R/deb/src $T/f-deb '[{"type":"deb"}]' --settings $R/deb/settings.json --cache $R/deb/cache | tail -1 &
$B fetch $R/rpm/src $T/f-rpm '[{"type":"rpm"}]' --settings $R/rpm/settings.json --cache $R/rpm/cache | tail -1 & wait
python3 -I - $T <<'PY'
import copy, json, pathlib, subprocess, sys, concurrent.futures as cf
T = pathlib.Path(sys.argv[1]); H = pathlib.Path.home()
s = json.loads((T / "f-lodash/bom.spdx.json").read_text())
def var(n, f):
    d = copy.deepcopy(s); f(d); (T / f"{n}.json").write_text(json.dumps(d))
def rid(d, i):
    t = json.dumps(d).replace("SPDXRef-root", i); d.clear(); d.update(json.loads(t))
var("tel", lambda d: None)
var("id-docroot", lambda d: rid(d, "SPDXRef-DocumentRoot-Directory-lodash"))
var("id-docroot-FILE", lambda d: (rid(d, "SPDXRef-DocumentRoot-Directory-lodash"), d["packages"][0].update(primaryPackagePurpose="FILE")))
var("purpose-SOURCE", lambda d: d["packages"][0].update(primaryPackagePurpose="SOURCE"))
var("purpose-FILE", lambda d: d["packages"][0].update(primaryPackagePurpose="FILE"))
var("version", lambda d: d["packages"][0].update(versionInfo="0"))
var("nom-suffixe", lambda d: d["packages"][0].update(name="lodash (sources)"))
var("sans-relations", lambda d: d.update(relationships=d["relationships"][:1]))
d0 = json.loads((T / "f-deb/bom.json").read_text())
for q in ("trixie", "debian-trixie", "debian-13", "debian-13.1", "debian-14", "debian"):
    d = copy.deepcopy(d0)
    for c in d["components"]: c["name"] = c["name"].split("/", 1)[1]; c["purl"] = c["purl"].replace("distro=trixie", "distro=" + q)
    (T / f"deb {q}.json").write_text(json.dumps(d))
G = H / ".local/share/mise/installs/aqua-anchore-grype/0.104.1/grype"
env = {"PATH": "/usr/bin:/bin", "HOME": str(T / "m"), "GRYPE_DB_CACHE_DIR": str(H / ".cache/supply-chain-argo-l3/cdx-temoins/grype/db"), "GRYPE_DB_AUTO_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_VALIDATE_AGE": "false"}
def lire(n):
    r = subprocess.run(["unshare", "-rn", str(G), f"sbom:{T}/{n}.json", "-o", "json"], env=env, capture_output=True, text=True)
    j = json.loads(r.stdout) if r.returncode == 0 else {"matches": []}
    return f"{n:18} code {r.returncode} ; {len(j['matches'])} avis, sans version {sum(not m['artifact']['version'] for m in j['matches'])} ; types {sorted({m['artifact']['type'] for m in j['matches']})} ; distro {j.get('distro')} {r.stderr.strip()[:110]}"
with cf.ThreadPoolExecutor(4) as ex:
    print(*ex.map(lire, sorted(p.stem for p in T.glob("*.json"))), sep="\n")
PY
