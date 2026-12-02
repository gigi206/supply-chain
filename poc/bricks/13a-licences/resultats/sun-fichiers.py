"""Mesure par fichier (brique 13a, point C1, notice Sun du rpm) : fichiers source de Go à en-tête « Sun Microsystems » dans le
golang-src de la fermeture du rpm, et leur présence dans la table des lignes du binaire sample-app du rpm livré (M4c, M5b).
Même critère que x11-fichiers.py et que lien_binaire de traductions-go-amont.json : nom de fichier relatif à src/ présent dans
le binaire (-trimpath). Lit aussi la version de Go inscrite dans le binaire (buildinfo). Rien n'est écrit, rien sur le réseau ;
la charge des rpm (zstd) est décompressée en mémoire par le zstd de l'hôte.
Usage : sun-fichiers.py <rpm sample-app> <sha256> <rpm golang-src> <sha256> (appelé par sun-fichiers.sh)"""
import hashlib, re, struct, subprocess, sys

RPM, RSHA, SRC, SSHA = sys.argv[1:5]
MAGIC = b"\x8e\xad\xe8\x01"


def ko(msg):
    print(f"KO   {msg}")
    sys.exit(1)


def entete(a, k):
    """(fin, {tag: (type, offset, count)}, store) de l'en-tête rpm qui commence à l'octet k"""
    if a[k:k + 4] != MAGIC:
        ko(f"magie d'en-tête absente à l'octet {k}")
    n, taille = struct.unpack(">II", a[k + 8:k + 16])
    idx = {}
    for i in range(n):
        tag, typ, off, cnt = struct.unpack(">IIII", a[k + 16 + 16 * i:k + 32 + 16 * i])
        idx[tag] = (typ, off, cnt)
    debut = k + 16 + 16 * n
    return debut + taille, idx, a[debut:debut + taille]


def chaine(idx, store, tag):
    if tag not in idx:
        return None
    off = idx[tag][1]
    return store[off:store.index(b"\0", off)].decode()


def charge(chemin, sha):
    """archive cpio (newc) de la charge du rpm, après contrôle du sha256, du format et du compresseur"""
    a = open(chemin, "rb").read()
    if hashlib.sha256(a).hexdigest() != sha:
        ko(f"sha256 de {chemin.rsplit('/', 1)[-1]} : {hashlib.sha256(a).hexdigest()}, attendu {sha}")
    if a[:4] != b"\xed\xab\xee\xdb":
        ko("magie du lead rpm absente")
    k, _, _ = entete(a, 96)
    k = (k + 7) & ~7
    fin, idx, store = entete(a, k)
    nevra = f"{chaine(idx, store, 1000)}-{chaine(idx, store, 1001)}-{chaine(idx, store, 1002)}.{chaine(idx, store, 1022)}"
    fmt, comp = chaine(idx, store, 1124), chaine(idx, store, 1125)
    print(f"rpm : {chemin.rsplit('/', 1)[-1]} ; sha256 {sha} ; {nevra} ; charge {fmt}/{comp}")
    if fmt != "cpio" or comp != "zstd":
        ko(f"charge {fmt}/{comp} non prévue")
    p = subprocess.run(["zstd", "-dc"], input=a[fin:], capture_output=True)
    if p.returncode != 0:
        ko(f"zstd -dc : code {p.returncode}")
    return p.stdout


def membres(a):
    """(nom sans « ./ », contenu) de chaque fichier de l'archive cpio newc ; arrêt en KO sur toute incohérence"""
    k = 0
    while True:
        h = a[k:k + 110]
        if len(h) < 110 or h[:6] not in (b"070701", b"070702"):
            ko(f"en-tête cpio illisible à l'octet {k}")
        mode, taille, nl = int(h[14:22], 16), int(h[54:62], 16), int(h[94:102], 16)
        nom = a[k + 110:k + 110 + nl - 1].decode("utf-8", "replace")
        k += (110 + nl + 3) & ~3
        if nom == "TRAILER!!!":
            return
        if k + taille > len(a):
            ko(f"archive tronquée dans {nom}")
        if mode & 0o170000 == 0o100000:
            yield (nom[2:] if nom.startswith("./") else nom.lstrip("/")), a[k:k + taille]
        k = (k + taille + 3) & ~3


def uvarint(b, k):
    v = s = 0
    while True:
        c = b[k]; k += 1
        v |= (c & 0x7f) << s; s += 7
        if c < 0x80:
            return v, k


# 1. binaire du rpm livré
bins = [c for n, c in membres(charge(RPM, RSHA)) if n == "usr/bin/sample-app"]
if len(bins) != 1 or not bins[0]:
    ko(f"usr/bin/sample-app : {len(bins)} membre(s) non vide(s)")
b = bins[0]
print(f"binaire : {len(b)} octets, sha256 {hashlib.sha256(b).hexdigest()}")
i = b.find(b"\xff Go buildinf:")
if i < 0 or not b[i + 15] & 2:
    ko("buildinfo absente ou d'ancien format")
lv, k = uvarint(b, i + 32)
version = b[k:k + lv].decode()
lm, k2 = uvarint(b, k + lv)
modinfo = b[k2:k2 + lm].decode("utf-8", "replace")
print(f"version de Go inscrite dans le binaire : {version}")
print(f"réglages de build lus : {sorted(l.split(chr(9), 2)[1] for l in modinfo.splitlines() if l.startswith('build' + chr(9)))}")


def formes(nom):
    """occurrences du nom de fichier, avec le préfixe réel lu dans le binaire (jusqu'à 60 octets avant)"""
    out, base = set(), nom.rsplit("/", 1)[-1]
    for m in re.finditer(re.escape(base.encode()), b):
        a = b[max(0, m.start() - 60):m.end()]
        p = re.search(rb"[A-Za-z0-9_./-]*$", a[:-len(base)])
        out.add((p.group(0) if p else b"").decode("ascii", "replace") + base)
    return sorted(out)


# 2. fichiers à en-tête Sun dans le golang-src de la fermeture
PREF = "usr/lib/golang/src/"
sun = sorted(n[len(PREF):] for n, c in membres(charge(SRC, SSHA)) if n.startswith(PREF) and b"Sun Microsystems" in c)
print(f"fichiers de src/ contenant « Sun Microsystems » : {len(sun)}")
lies = []
for rel in sun:
    classe = "test" if rel.endswith("_test.go") else "testdata" if "/testdata/" in rel else "cmd" if rel.startswith("cmd/") else "bibliothèque"
    fs = formes(rel)
    present = rel in fs
    if present:
        lies.append(rel)
    print(f"Sun  {classe:12} {rel:34} : {'PRÉSENT' if present else 'absent '} ; occurrences : {fs if fs else 'aucune'}")
for rel, role in (("runtime/asm_amd64.s", "témoin positif"), ("runtime/asm_arm.s", "témoin négatif")):
    fs = formes(rel)
    print(f"{role:17} {rel:34} : {'PRÉSENT' if rel in fs else 'absent '} ; occurrences : {fs if fs else 'aucune'}")
print(f"bilan : {len(lies)} fichier(s) à en-tête Sun lié(s) au binaire du rpm : {lies if lies else 'aucun'}")
