"""Compare ce qu'uv laisse sur le disque aux empreintes de uv.lock (UV-1 et UV-4, cadrage-uv-binaire.md).

Usage : python3 -I uv_cache.py <uv.lock> <dossier>...   (le premier dossier est le cache, seul compté pour UV-4)
"""
import hashlib, os, re, sys, tarfile, tomllib, zipfile

verrou, *dossiers = sys.argv[1:]
with open(verrou, "rb") as f:
    paquets = tomllib.load(f)["package"]
empreintes = {}
for p in paquets:
    for a in p.get("wheels", []) + ([p["sdist"]] if "sdist" in p else []):
        empreintes[a["hash"].split(":", 1)[1]] = a["url"].rsplit("/", 1)[1]
print(f"   empreintes au verrou : {len(empreintes)}")
for d in dossiers:
    fichiers, communs, zips, tars, noms = 0, [], [], [], []
    for racine, _, fs in os.walk(d):  # sans suivre les liens
        for n in fs:
            c = os.path.join(racine, n)
            if os.path.islink(c) or not os.path.isfile(c):
                continue
            fichiers += 1
            h = hashlib.file_digest(open(c, "rb"), "sha256").hexdigest()
            r = os.path.relpath(c, d)
            if h in empreintes:
                communs.append(f"{r} = {empreintes[h]}")
            if zipfile.is_zipfile(c):  # reconnaît aussi un zip précédé d'autres octets (.http qui embarquerait le corps)
                zips.append(r)
            elif os.path.getsize(c) and tarfile.is_tarfile(c):
                tars.append(r)
            if re.search(r"\.(whl|tar\.gz|zip)$", n):
                noms.append(r)
    print(f"   {os.path.basename(d)} : {fichiers} fichiers ; au sha256 du verrou : {len(communs)} {communs[:3]} ; "
          f"zips : {len(zips)} {zips[:5]} ; tars : {len(tars)} {tars[:5]} ; .whl, .tar.gz ou .zip par le nom : {len(noms)} {noms[:5]}")
cache = dossiers[0]
print("   compartiments :", " ".join(sorted(x for x in os.listdir(cache) if os.path.isdir(os.path.join(cache, x)))))
infos = {}
for racine, ds, _ in os.walk(cache):
    for n in ds:
        if n.endswith(".dist-info"):
            infos.setdefault(n, 0)
            infos[n] += 1
attendus = {re.sub(r"[-_.]+", "-", p["name"]).lower(): p["version"] for p in paquets if "registry" in p["source"]}
tires = {}
for n in infos:
    nom, _, version = n[: -len(".dist-info")].partition("-")
    tires[re.sub(r"[-_.]+", "-", nom).lower()] = version
roues = sum(len(p.get("wheels", [])) for p in paquets)
print(f"   roues tirées (dist-info du cache) : {sum(infos.values())}, {len(tires)} paquets, sur {roues} roues et {len(attendus)} paquets "
      f"du registre ; versions du verrou : {sum(attendus.get(k) == v for k, v in tires.items())} ; "
      f"non tirés : {sorted(set(attendus) - set(tires))}")
