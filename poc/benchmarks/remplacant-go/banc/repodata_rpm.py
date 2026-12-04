"""Repodata de « closure env » face à celui de createrepo_c (Hermeto 0.65.1, « inject-files », même rpms.lock.yaml) : pour chaque
dépôt, mêmes paquets (nom, arch, époque, version, release), et pour chacun mêmes champs de primary (checksum, résumé, description,
empaqueteur, url, tailles, plage d'en-tête, licence, vendeur, groupe, hôte de construction, rpm source, provides, requires, conflicts,
obsoletes, dépendances faibles, fichiers) et même filelists. Les listes sont comparées comme ensembles ; l'ordre n'est pas comparé.

Usage : python3 -I repodata_rpm.py <deps/rpm/<arch> de Hermeto> <rpm/<arch> du dossier de travail de closure> <dépôt …>
"""
import collections
import glob
import gzip
import sys
import xml.etree.ElementTree as ET

NS = {"c": "http://linux.duke.edu/metadata/common", "rpm": "http://linux.duke.edu/metadata/rpm", "f": "http://linux.duke.edu/metadata/filelists"}


def un(d, repo, genre):
    f = glob.glob(f"{d}/{repo}/repodata/*-{genre}.xml.gz")
    assert len(f) == 1, (d, repo, genre)
    return ET.fromstring(gzip.open(f[0]).read())


def primary(d, repo):
    r = {}
    for p in un(d, repo, "primary").findall("c:package", NS):
        v = p.find("c:version", NS).attrib
        k = (p.find("c:name", NS).text, p.find("c:arch", NS).text, v["epoch"], v["ver"], v["rel"])
        fmt, x = p.find("c:format", NS), {}
        for t in ("provides", "requires", "conflicts", "obsoletes", "recommends", "suggests", "supplements", "enhances"):
            e = fmt.find("rpm:" + t, NS)
            x[t] = sorted(tuple(sorted(i.attrib.items())) for i in e) if e is not None else []
        x["fichiers"] = sorted((i.get("type", ""), i.text) for i in fmt.findall("c:file", NS))
        x["checksum"] = p.find("c:checksum", NS).text
        for t in ("license", "vendor", "group", "buildhost", "sourcerpm"):
            e = fmt.find("rpm:" + t, NS)
            x[t] = e.text if e is not None else None
        x["header-range"] = tuple(sorted(fmt.find("rpm:header-range", NS).attrib.items()))
        x["size"] = tuple(sorted(p.find("c:size", NS).attrib.items()))
        for t in ("summary", "description", "packager", "url"):
            x[t] = p.find("c:" + t, NS).text or ""
        r[k] = x
    return r


def filelists(d, repo):
    return {(p.get("name"), p.get("arch")): sorted((i.get("type", ""), i.text) for i in p.findall("f:file", NS))
            for p in un(d, repo, "filelists").findall("f:package", NS)}


hermeto, outil, depots = sys.argv[1], sys.argv[2], sys.argv[3:]
ecarts = 0
for repo in depots:
    h, g = primary(hermeto, repo), primary(outil, repo)
    champs, ex = collections.Counter(), {}
    for k in set(h) & set(g):
        for c in h[k]:
            if h[k][c] != g[k][c]:
                champs[c] += 1
                ex.setdefault(c, (k[0], h[k][c], g[k][c]))
    hf, gf = filelists(hermeto, repo), filelists(outil, repo)
    fl = sum(1 for k in set(hf) | set(gf) if hf.get(k) != gf.get(k))
    ecarts += len(set(h) ^ set(g)) + sum(champs.values()) + fl
    print(f"{repo} : {len(h)} paquets createrepo_c, {len(g)} closure, {len(set(h) ^ set(g))} absents d'un côté ; "
          f"champs de primary différents {dict(champs) or 0} ; filelists différents {fl}")
    for c, (n, a, b) in ex.items():
        print(f"  {c} {n} : createrepo_c {str(a)[:200]} | closure {str(b)[:200]}")
print(f"bilan : {ecarts} écarts")
