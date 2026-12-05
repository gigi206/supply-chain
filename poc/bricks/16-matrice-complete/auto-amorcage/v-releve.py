# Chantier d'auto-amorçage, V : relevé des membres des couches d'une image sbuild-debian13 (nom, type, mode, propriétaire,
# taille, mtime, sha256 ou cible du lien), archive intérieure opt/sbuild/trixie-amd64.tar comprise. Joué sur l'hôte (couches de la
# graine gardées par G1) et dans les pods de construction (python3 de l'image), avec la même sortie, pour comparer ligne à ligne.
# Usage : python3 -I v-releve.py [--status <dossier>] layout <dossier-disposition-OCI> [digest-du-manifeste]
#         python3 -I v-releve.py [--status <dossier>] brut <étiquette>=<archive.tar>…   (archives restées dans /w si le script
#         s'est arrêté avant la disposition)
#         python3 -I v-releve.py status-diff <status-a> <status-b>   (paquets de var/lib/dpkg/status comparés un à un)
# --status : copie var/lib/dpkg/status de chaque couche (racine, intérieur) dans <dossier>/status-<étiquette>.
import hashlib, json, os, re, sys, tarfile

STATUS = None

def sha(f):
    h = hashlib.sha256()
    for x in iter(lambda: f.read(1 << 20), b""): h.update(x)
    return h.hexdigest()

def lister(etiquette, fobj):
    with tarfile.open(fileobj=fobj, mode="r|") as t:
        for m in t:
            n = m.name[2:] if m.name.startswith("./") else m.name
            if m.isfile():
                f = t.extractfile(m)
                if n == "opt/sbuild/trixie-amd64.tar":
                    # archive intérieure lue en flux, puis son sha256 (elle est relue depuis la couche)
                    print("%s\t%s\tfichier\t%o\t%d:%d\t%d\t%d\t(archive intérieure, listée sous « intérieur »)" % (etiquette, n, m.mode, m.uid, m.gid, m.size, m.mtime))
                    lister("intérieur", f)
                    continue
                if n == "var/lib/dpkg/status" and STATUS:
                    b = f.read(); v = hashlib.sha256(b).hexdigest()
                    open(os.path.join(STATUS, "status-" + etiquette), "wb").write(b)
                else: v = sha(f)
                k = "fichier"
            elif m.issym(): v, k = "-> " + m.linkname, "lien"
            elif m.islnk(): v, k = "=> " + m.linkname, "dur"
            elif m.isdir(): v, k = "-", "dossier"
            else: v, k = "-", "autre%s" % m.type.decode(errors="replace")
            print("%s\t%s\t%s\t%o\t%d:%d\t%d\t%d\t%s" % (etiquette, n, k, m.mode, m.uid, m.gid, m.size, m.mtime, v))

a = sys.argv[1:]
if a[0] == "--status":
    STATUS = a[1]; os.makedirs(STATUS, exist_ok=True); a = a[2:]
sys.argv = [sys.argv[0]] + a

def paquets(p):
    pk = {}
    for blk in open(p, encoding="utf-8").read().split("\n\n"):
        m = re.search(r"^Package: (.*)$", blk, re.M)
        if m: pk[m.group(1)] = blk.strip()
    return pk

if sys.argv[1] == "status-diff":
    x, y = paquets(sys.argv[2]), paquets(sys.argv[3])
    d = sorted(n for n in set(x) | set(y) if x.get(n) != y.get(n))
    print("paquets : %d et %d ; différents ou absents d'un côté : %d" % (len(x), len(y), len(d)))
    for n in d[:40]:
        if n in x and n in y:
            fx = dict(re.findall(r"^([A-Za-z-]+): (.*)$", x[n], re.M)); fy = dict(re.findall(r"^([A-Za-z-]+): (.*)$", y[n], re.M))
            print("  %s : champs différents %s" % (n, " ".join(sorted(k for k in set(fx) | set(fy) if fx.get(k) != fy.get(k))) or "(continuation)"))
        else: print("  %s : %s" % (n, "absent du second" if n in x else "absent du premier"))
elif sys.argv[1] == "layout":
    d = sys.argv[2]
    b = os.path.join(d, "blobs", "sha256")
    man = sys.argv[3] if len(sys.argv) > 3 else json.load(open(os.path.join(d, "index.json")))["manifests"][0]["digest"].split(":")[1]
    couches = json.load(open(os.path.join(b, man)))["layers"]
    print("# manifeste %s ; couches %s" % (man, " ".join(c["digest"].split(":")[1] for c in couches)))
    for etiquette, c in zip(["racine", "chroot"], couches):
        with open(os.path.join(b, c["digest"].split(":")[1]), "rb") as f: lister(etiquette, f)
else:
    for a in sys.argv[2:]:
        etiquette, p = a.split("=", 1)
        if os.path.isfile(p):
            with open(p, "rb") as f: lister(etiquette, f)
        else: print("# %s absent : %s" % (etiquette, p))
