# Chantier d'auto-amorçage, V : relevé des membres des couches d'une image sbuild-debian13 (nom, type, mode, propriétaire,
# taille, mtime, sha256 ou cible du lien), archive intérieure opt/sbuild/trixie-amd64.tar comprise. Joué sur l'hôte (couches de la
# graine gardées par G1) et dans les pods de construction (python3 de l'image), avec la même sortie, pour comparer ligne à ligne.
# Usage : python3 -I v-releve.py layout <dossier-disposition-OCI> [digest-du-manifeste]
#         python3 -I v-releve.py brut <étiquette>=<archive.tar>…   (archives restées dans /w si le script s'est arrêté avant la
#         disposition)
import hashlib, json, os, sys, tarfile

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
                v = sha(f)
                k = "fichier"
            elif m.issym(): v, k = "-> " + m.linkname, "lien"
            elif m.islnk(): v, k = "=> " + m.linkname, "dur"
            elif m.isdir(): v, k = "-", "dossier"
            else: v, k = "-", "autre%s" % m.type.decode(errors="replace")
            print("%s\t%s\t%s\t%o\t%d:%d\t%d\t%d\t%s" % (etiquette, n, k, m.mode, m.uid, m.gid, m.size, m.mtime, v))

if sys.argv[1] == "layout":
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
