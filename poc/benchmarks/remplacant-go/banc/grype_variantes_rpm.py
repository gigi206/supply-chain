"""Variantes du SBOM rpm de closure face à la référence syft (grype_reference.sh), sans changer l'outil : nom, distribution, paquet source, époque.
Le paquet source est lu ici par une expression régulière sur l'en-tête, ce n'est qu'une sonde. Et pour deb : distribution et paquet source.
Usage : python3 -I grype_variantes_rpm.py <dossier de grype_reference.sh>"""
import concurrent.futures as cf, copy, gzip, json, pathlib, re, subprocess, sys
from urllib.parse import quote
W = pathlib.Path(sys.argv[1]); H = pathlib.Path.home()
env = {"PATH": "/usr/bin:/bin", "HOME": str(W / "m"), "GRYPE_DB_CACHE_DIR": str(H / ".cache/supply-chain-argo-l3/cdx-temoins/grype/db"), "GRYPE_DB_AUTO_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_VALIDATE_AGE": "false"}
fic = {x["sha256"]: W / "rpm/deps" / x["path"] for x in json.loads((W / "rpm/closure.json").read_text())["files"]}
r0 = json.loads((W / "rpm/bom.json").read_text()); amont = {}
for c in r0["components"]:
    m = re.search(rb"\x00([A-Za-z0-9._+~^-]+\.src\.rpm)\x00", fic[next(x["content"] for x in c["hashes"] if x["alg"] == "SHA-256")].read_bytes()[:400000])
    amont[c["bom-ref"]] = m[1].decode() if m else ""
def rpm(src=False, distro="", epoque=False):
    d = copy.deepcopy(r0)
    for c in d["components"]:
        c["name"] = c["name"].split("/", 1)[1]
        if src and amont[c["bom-ref"]]: c["purl"] += "&upstream=" + quote(amont[c["bom-ref"]], safe="")
        if distro: c["purl"] += "&distro=" + distro
        e = re.search(r"[?&]epoch=(\d+)", c["purl"])
        if epoque and e: c["version"] = e[1] + ":" + c["version"]
    return d
srcs = {}
for par in gzip.open(next((W / "deb/deps").rglob("Packages.gz")), "rt").read().split("\n\n"):
    q = dict(l.split(": ", 1) for l in par.splitlines() if ": " in l and not l.startswith(" "))
    if "Package" in q: srcs[(q["Package"], q["Version"], q["Architecture"])] = q.get("Source", "")
def deb(src, distro):
    d = json.loads((W / "deb/bom.json").read_text())
    for c in d["components"]:
        c["name"] = c["name"].split("/", 1)[1]; c["purl"] = c["purl"].replace("distro=trixie", "distro=" + distro)
        m = re.fullmatch(r"(\S+)(?: \((.*)\))?", srcs[(c["name"], c["version"], re.search(r"arch=([^&]*)", c["purl"])[1])])
        if src and m and (m[1] != c["name"] or m[2]): c["purl"] += "&upstream=" + quote(m[1] + ("@" + m[2] if m[2] else ""), safe="")
    return d
cas = {"rpm nom, --distro 9": (rpm(), "rockylinux:9"), "rpm nom, --distro 9.7": (rpm(), "rockylinux:9.7"), "rpm nom époque, --distro 9.7": (rpm(epoque=True), "rockylinux:9.7"),
       "rpm nom source, --distro 9.7": (rpm(True), "rockylinux:9.7"), "rpm nom source époque, --distro 9.7": (rpm(True, "", True), "rockylinux:9.7"),
       "rpm nom source époque distro=rocky-9.7": (rpm(True, "rocky-9.7", True), ""), "rpm nom source distro=rocky-9.7": (rpm(True, "rocky-9.7"), ""), "rpm nom source époque distro=rocky-9": (rpm(True, "rocky-9", True), ""),
       "deb nom distro=debian-13": (deb(False, "debian-13"), ""), "deb nom source distro=debian-13": (deb(True, "debian-13"), ""), "deb nom source distro=debian-13.7": (deb(True, "debian-13.7"), ""),
       "deb nom source distro=debian": (deb(True, "debian"), ""), "deb nom source distro=debian-sid": (deb(True, "debian-sid"), ""), "deb nom source distro=debian-forky": (deb(True, "debian-forky"), "")}
def lire(sbom, distro=""):
    r = subprocess.run(["unshare", "-rn", str(H / ".local/share/mise/installs/aqua-anchore-grype/0.104.1/grype"), f"sbom:{sbom}", "-o", "json", *(["--distro", distro] if distro else [])], env=env, capture_output=True, text=True)
    ep = lambda v: re.sub(r"^\d+:", "", v)
    return {(x["vulnerability"]["id"], x["artifact"]["name"], ep(x["artifact"]["version"])) for x in json.loads(r.stdout)["matches"]}
ref = {t: lire(W / f"ref-{t}.json") for t in ("deb", "rpm")}
def un(k):
    p = W / ("var " + re.sub(r"[^a-z0-9]+", "-", k) + ".json"); p.write_text(json.dumps(cas[k][0])); s = lire(p, cas[k][1]); r = ref[k[:3]]
    return f"{k:42} {len(s):4} avis ; manquent {len(r - s):4} ({len({x[0] for x in r} - {x[0] for x in s})} identifiants) ; en plus {len(s - r):4} ({len({x[0] for x in s} - {x[0] for x in r})} identifiants) {sorted(s - r)[:2]}"
print("référence :", {t: len(x) for t, x in ref.items()}, "; paquets deb à source distincte :", sum("upstream" in c["purl"] for c in deb(True, "x")["components"]))
with cf.ThreadPoolExecutor(4) as ex: print(*ex.map(un, cas), sep="\n")
