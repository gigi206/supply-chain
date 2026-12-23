"""Une ligne par avis (identifiant, paquet, version, type), sans coupe ; écarts entre les deux bases."""
import collections, json, sys
T = sys.argv[1]
def lire(n):
    s = open(f"{T}/{n}.json").read()
    d = {}
    for x in json.loads(s[s.index('{'):])["matches"]:
        v, a = x["vulnerability"], x["artifact"]
        k = (a["name"], a["version"], a["type"], v["id"])
        e = d.setdefault(k, {"g": v["severity"], "fix": ",".join(v["fix"]["versions"]) or v["fix"]["state"] or "-", "kev": bool(v.get("knownExploited")),
                             "cve": sorted({r["id"] for r in x.get("relatedVulnerabilities") or []} - {v["id"]}), "ou": set(), "epss": max([p.get("percentile", 0) for p in v.get("epss") or []] or [0])})
        e["ou"] |= {l["path"] for l in a["locations"]}
    return d
vues = {n: lire(n) for n in ("ancienne", "ancienne-dossier", "jour", "jour-dossier")}
def union(x, y):
    d = {k: dict(e, vue="archive") for k, e in vues[x].items()}
    for k, e in vues[y].items(): d[k] = dict(e, vue="les deux" if k in d else "dossier")
    return d
a, j = union("ancienne", "ancienne-dossier"), union("jour", "jour-dossier")
for n, d in [*vues.items(), ("union ancienne", a), ("union jour", j)]:
    print(f"{n} : {len(d)} avis, {dict(collections.Counter(e['g'] for e in d.values()))}, KEV {sum(e['kev'] for e in d.values())}")
print("disparus :", sorted(set(a) - set(j)))
print("neufs :", len(set(j) - set(a)))
print("| paquet | version | type | avis | alias | gravité | KEV | corrigé en | neuf | vue | emplacements |\n|---|---|---|---|---|---|---|---|---|---|---|")
for k in sorted(j):
    e = j[k]; o = sorted(e["ou"])
    print("|", " | ".join([*k, " ".join(e["cve"]), e["g"], "oui" if e["kev"] else "non", e["fix"], "" if k in a else "neuf", e["vue"], f"{len(o)} : {o[0] if o else ''}"]), "|")
