"""SBOM deb de closure sur un verrou à plusieurs dépôts, face à une référence indépendante (cadrage-noms-sbom.md, additif « Tous les dépôts »).

Verrous écrits ici depuis les vrais InRelease et index (instantané du 05/11/2026), un paquet n'étant pris que dans un dépôt :
  debian : trixie, trixie-security, trixie-updates, trixie-proposed-updates, trixie-backports ;
  bookworm : bookworm, -security, -updates, -backports ;
  seul   : trixie-backports sans trixie (la distribution doit rester inconnue, et être nommée) ;
  sid, testing : sid et forky ; la référence reçoit --distro, syft n'y écrivant que « debian », que Grype étend à toutes les versions de Debian ;
  ubuntu : noble, noble-updates, noble-security.
apt : le vrai apt du conteneur debian-amorce lit les cinq dépôts Debian de la fermeture, sans réseau, et en tire chaque paquet.
Référence : chaque .deb lu par dpkg-deb, rangé dans une base dpkg avec l'os-release du vrai base-files, lue par syft puis Grype (hors réseau).
Usage : python3 -I -B grype_poches.py <binaire closure> <dossier de travail neuf>
"""
import concurrent.futures as cf
import hashlib
import json
import lzma
import os
import pathlib
import re
import subprocess
import sys
import urllib.request

B, W = os.path.abspath(sys.argv[1]), pathlib.Path(os.path.abspath(sys.argv[2]))
if W.exists():
    sys.exit(f"ARRÊT : {W} existe")
H = pathlib.Path.home()
I = H / ".local/share/mise/installs"
DEB, SEC, UBU = (f"https://snapshot.{x}/20261105T000000Z" for x in ("debian.org/archive/debian", "debian.org/archive/debian-security", "ubuntu.com/ubuntu"))
CAS = {
    "debian": ("debian", [("base", DEB, "trixie", "base-files binutils libexpat1 libxml2 perl-base tar"),
                          ("securite", SEC, "trixie-security", "openssl libtiff6 libpng16-16t64 nginx"),
                          ("maj", DEB, "trixie-updates", "tzdata"),
                          ("proposees", DEB, "trixie-proposed-updates", "*6"),
                          ("retro", DEB, "trixie-backports", "curl libcurl4t64 golang-1.26-src qemu-utils")]),
    "bookworm": ("debian", [("base", DEB, "bookworm", "base-files binutils libxml2 perl-base tar"),
                            ("securite", SEC, "bookworm-security", "openssl libtiff6 libpng16-16"),
                            ("maj", DEB, "bookworm-updates", "tzdata"),
                            ("retro", DEB, "bookworm-backports", "golang-1.23-src curl")]),
    "seul": ("debian", [("retro", DEB, "trixie-backports", "curl libcurl4t64")]),
    "sid": ("debian", [("base", DEB, "sid", "base-files tar libxml2")]),
    "testing": ("debian", [("base", DEB, "forky", "base-files tar perl-base")]),
    "ubuntu": ("ubuntu", [("base", UBU, "noble", "base-files binutils perl-base tar"),
                          ("maj", UBU, "noble-updates", "libexpat1 libxml2 busybox-static"),
                          ("securite", UBU, "noble-security", "openssl libtiff6 nginx curl golang-1.22-src")]),
}
ENV = {"PATH": "/usr/bin:/bin", "HOME": str(W / "m"), "GRYPE_DB_CACHE_DIR": str(H / ".cache/supply-chain-argo-l3/cdx-temoins/grype/db"),
       "GRYPE_DB_AUTO_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_VALIDATE_AGE": "false", "SYFT_CHECK_FOR_APP_UPDATE": "false"}


def lire(u):
    for i in range(3):
        try:
            return urllib.request.urlopen(u, timeout=90).read()
        except OSError:
            if i == 2:
                raise


def depot(x):
    """InRelease et index d'un dépôt, l'index contrôlé contre l'InRelease."""
    _, base, suite, _ = x
    r = lire(f"{base}/dists/{suite}/InRelease")
    n = "main/binary-amd64/Packages.xz"
    p = lire(f"{base}/dists/{suite}/{n}")
    assert f" {hashlib.sha256(p).hexdigest()} " in r.decode(), (suite, "index étranger à l'InRelease")
    ps = {}
    for b in lzma.decompress(p).decode().split("\n\n"):
        c = dict(l.split(": ", 1) for l in b.split("\n") if ": " in l and l[0] != " ")
        if c:
            ps.setdefault(c["Package"], c)
    return r, ps


DISTRO = {"sid": "debian:unstable", "testing": "debian:14"}


def grype(f, distro=""):
    r = subprocess.run(["unshare", "-rn", str(I / "aqua-anchore-grype/0.104.1/grype"), f"sbom:{f}", "-o", "json", *(["--distro", distro] if distro else [])], env=ENV, capture_output=True, text=True)
    m = json.loads(r.stdout)["matches"] if r.returncode == 0 else []
    return r.returncode, {(x["vulnerability"]["id"], x["artifact"]["name"], x["artifact"]["version"]) for x in m}


def cas(nom):
    vendeur, depots = CAS[nom]
    d = W / nom
    (d / "src").mkdir(parents=True)
    lus = [depot(x) for x in depots]
    l, pris, ou = ["lockfileVersion: 1", f"lockfileVendor: {vendeur}", "repositories:"], [], {}
    for (i, base, suite, _), (r, _) in zip(depots, lus):
        l += [f"- id: {i}", f"  url: {base}", f"  suite: {suite}", "  components: main", "  architectures: amd64", f"  inrelease: sha256:{hashlib.sha256(r).hexdigest()}"]
    for (i, _, _, noms), (_, ps) in zip(depots, lus):
        autres = {n for x in depots for n in x[3].split()}
        noms = noms.split() if noms[0] != "*" else sorted((n for n in ps if n not in autres and int(ps[n]["Size"]) < 3_000_000 and re.match(r"lib|python3\.|samba|git|vim", n)), key=lambda n: (ps[n].get("Source", n).split()[0], n))[:: max(1, len(ps) // 60)][:int(noms[1:])]
        for n in noms:
            assert n in ps, (nom, i, n)
            pris.append((i, ps[n]))
            ou[n] = i
    l.append("packages:")
    for i, p in pris:
        l += [f"- repository: {i}", f"  name: {p['Package']}", f"  version: '{p['Version']}'", f"  architecture: {p['Architecture']}", f"  filename: {p['Filename']}",
              f"  checksum: sha256:{p['SHA256']}", f"  size: '{p['Size']}'"]
    (d / "src/debs.lock.yaml").write_text("\n".join(l) + "\n")
    (d / "s.json").write_text(json.dumps({"hosts": ["snapshot.debian.org", "snapshot.ubuntu.com"]}))
    r = subprocess.run([B, "fetch", str(d / "src"), str(d / "out"), '[{"type":"deb"}]', "--settings", str(d / "s.json")], capture_output=True, text=True)
    o = [f"== {nom} : closure code {r.returncode} ; {r.stdout.strip().splitlines()[-1] if r.stdout.strip() else r.stderr[-300:]}"]
    o += ["   journal : " + x for x in r.stderr.splitlines() if "distribution" in x]
    s = json.loads((d / "out/bom.json").read_text())
    o.append(f"   nommé dans le SBOM : {[x['value'] for x in s['metadata'].get('properties', []) if x['name'] == 'supply-chain:distribution-unknown']}")
    form = {}
    for c in s["components"]:
        form.setdefault(ou[c["name"].split("/")[-1]], set()).add(re.search(r"distro=([^&]*)", c["purl"])[1])
    o.append(f"   distro par dépôt : { {k: sorted(v) for k, v in sorted(form.items())} }")
    # référence : la base dpkg faite des champs que dpkg-deb lit dans chaque .deb
    ra, st = d / "ref", []
    (ra / "var/lib/dpkg").mkdir(parents=True)
    (ra / "etc").mkdir()
    for f in sorted((d / "out/deps/deb").glob("*/pool/**/*.deb")):
        t = subprocess.run(["dpkg-deb", "-f", str(f)], capture_output=True, text=True, check=True).stdout.rstrip("\n").split("\n")
        st.append("\n".join([t[0], "Status: install ok installed", *t[1:]]))
        if f.name.startswith("base-files_"):
            subprocess.run(["dpkg-deb", "-x", str(f), str(d / "bf")], check=True)
            (ra / "etc/os-release").write_bytes((d / "bf/usr/lib/os-release").read_bytes())
    (ra / "var/lib/dpkg/status").write_text("\n\n".join(st) + "\n")
    if not (ra / "etc/os-release").exists():  # « seul » : pas de base-files dans ce verrou
        (ra / "etc/os-release").write_text('ID=debian\nVERSION_ID="13"\nVERSION_CODENAME=trixie\n')
    r = subprocess.run(["unshare", "-rn", str(I / "aqua-anchore-syft/1.38.0/syft"), "scan", f"dir:{ra}", "-o", f"cyclonedx-json={d}/ref.json"], env=ENV, capture_output=True, text=True)
    k, ref = grype(d / "ref.json")
    if nom in DISTRO:
        o.append(f"   référence sans --distro : {len(ref)} avis")
        k, ref = grype(d / "ref.json", DISTRO[nom])
    forme = {re.search(r"distro=([^&]*)", c["purl"])[1] for c in json.loads((d / "ref.json").read_text())["components"] if c.get("purl", "").startswith("pkg:deb/") and "distro=" in c["purl"]}
    o.append(f"   référence : syft code {r.returncode}, distro {sorted(forme)}, Grype code {k}, {len(ref)} avis, {len({x[0] for x in ref})} failles ; avis par dépôt : { {i: sum(ou[x[1]] == i for x in ref) for i, *_ in depots} }")
    for f in ("bom.json", "bom.spdx.json"):
        k, a = grype(d / "out" / f)
        o.append(f"   {f:13} : code {k}, {len(a)} avis ; manquent {len(ref - a)}, en plus {len(a - ref)} ; par dépôt : { {i: sum(ou[x[1]] == i for x in a) for i, *_ in depots} }")
    if nom == "debian":
        subprocess.run([B, "env", str(d / "out"), str(d / "env")], check=True, capture_output=True)
        ns = " ".join(f"{p['Package']}={p['Version']}" for _, p in pris)
        r = subprocess.run(["podman", "run", "--rm", "--network", "none", "-v", f"{d}:{d}:ro", "-e", f"NS={ns}", "localhost/debian-amorce:o2", "bash", "-c",
                            f". {d}/env/closure.env; export APT_CONFIG; cd /tmp; apt-get -o APT::Sandbox::User=root update > /tmp/u 2>&1; echo \"update code $? ; erreurs $(grep -c '^[EW]:' /tmp/u)\"; grep '^[EW]:' /tmp/u | head -3; "
                            "apt-get -o APT::Sandbox::User=root download $NS > /tmp/v 2>&1; echo \"download code $? ; $(ls /tmp/*.deb 2>/dev/null | wc -l) paquets\"; grep '^E:' /tmp/v | head -3"], capture_output=True, text=True)
        o.append(f"   apt hors réseau : {' | '.join(r.stdout.split(chr(10))[:6])} ; attendus {len(pris)} {r.stderr[-200:]}")
    if nom == "ubuntu":  # apt de l'hôte (Ubuntu), sans droits, état et cache sous le banc
        subprocess.run([B, "env", str(d / "out"), str(d / "env")], check=True, capture_output=True)
        for x in ("etat/lists/partial", "cache/archives/partial", "log", "deb"):
            (d / "apt" / x).mkdir(parents=True)
        (d / "apt/etat/status").touch()
        (d / "apt/parts").mkdir()  # sans les réglages de bureau de l'hôte (/etc/apt/apt.conf.d, index dep11), absents d'un conteneur
        c = d / "env/apt/apt.conf"
        c.write_text(c.read_text() + f'Dir::Etc::Parts "{d}/apt/parts";\n')
        opt = f"-o Dir::State={d}/apt/etat -o Dir::State::status={d}/apt/etat/status -o Dir::Cache={d}/apt/cache -o Dir::Log={d}/apt/log -o APT::Sandbox::User=root"
        ns = " ".join(f"{p['Package']}={p['Version']}" for _, p in pris)
        r = subprocess.run(["unshare", "-rn", "bash", "-c", f". {d}/env/closure.env; export APT_CONFIG; cd {d}/apt/deb; apt-get {opt} update > ../u 2>&1; echo \"update code $? ; erreurs $(grep -c '^[EW]:' ../u)\"; grep '^[EW]:' ../u | head -3; "
                            f"apt-get {opt} download {ns} > ../v 2>&1; echo \"download code $? ; $(ls *.deb 2>/dev/null | wc -l) paquets\"; grep '^E:' ../v | head -3"], capture_output=True, text=True)
        o.append(f"   apt hors réseau : {' | '.join(r.stdout.split(chr(10))[:6])} ; attendus {len(pris)} {r.stderr[-200:]}")
    return "\n".join(o)


(W / "m").mkdir(parents=True)
with cf.ThreadPoolExecutor(4) as ex:
    for t in ex.map(cas, CAS):
        print(t, flush=True)
