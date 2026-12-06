"""Contrôle, à la façon prévue pour closure, du dossier cache/download écrit par go (cadrage-gomod-binaire.md, GM22 à GM25).

Chaque .zip et chaque .mod face aux sommes lues avant go (h1 recalculé, dirhash Hash1), chaque .info (Version égale à la version
du chemin), les autres fichiers comptés par sorte ; puis, si une sortie de Hermeto est donnée, listes des .zip et .mod et octets
des .info face à elle. Écrit la liste des zips (« module version », triée) dans <sortie>.zips.
Usage : python3 -I gomod_controle.py <cache/download> <cache/download de Hermeto | -> <sortie .zips> <go.sum ou go.work.sum>...
"""
import base64
import collections
import hashlib
import io
import json
import pathlib
import sys
import zipfile

dl, herm, liste = pathlib.Path(sys.argv[1]), sys.argv[2], sys.argv[3]
zips, mods = {}, {}
for s in sys.argv[4:]:
    for l in open(s, encoding="utf-8"):
        f = l.split()
        if len(f) != 3:
            continue
        if f[1].endswith("/go.mod"):
            mods[(f[0], f[1][: -len("/go.mod")])] = f[2]
        else:
            zips[(f[0], f[1])] = f[2]


def h1(files):
    t = "".join(f"{hashlib.sha256(b).hexdigest()}  {n}\n" for n, b in sorted(files))
    return "h1:" + base64.b64encode(hashlib.sha256(t.encode()).digest()).decode()


def unesc(s):
    r, up = [], False
    for c in s:
        if c == "!":
            up = True
            continue
        r.append(c.upper() if up else c)
        up = False
    return "".join(r)


sortes = collections.Counter()
ecarts = []
pris, infos = [], {}
if not dl.is_dir():
    print("   pas de cache/download")
    pathlib.Path(liste).write_text("")
    sys.exit()
for p in sorted(dl.rglob("*")):
    if not p.is_file():
        continue
    rel = p.relative_to(dl).as_posix()
    if rel.startswith("sumdb/"):
        sortes["sumdb/"] += 1
        continue
    if "/@v/" not in rel:
        sortes["autre: " + rel] += 1
        continue
    m, f = rel.split("/@v/", 1)
    m = unesc(m)
    ext = f.rsplit(".", 1)[-1] if "." in f else f
    v = unesc(f[: -len(ext) - 1]) if "." in f else ""
    sortes[ext] += 1
    b = p.read_bytes()
    if ext == "zip":
        z = zipfile.ZipFile(io.BytesIO(b))
        calc = h1([(i.filename, z.read(i)) for i in z.infolist()])
        if (m, v) not in zips:
            ecarts.append(f"zip hors des sommes : {m} {v}")
        elif zips[(m, v)] != calc:
            ecarts.append(f"zip de h1 différent : {m} {v}")
        pris.append(f"{m} {v}")
    elif ext == "mod":
        calc = h1([("go.mod", b)])
        if (m, v) not in mods:
            ecarts.append(f".mod hors des sommes : {m} {v}")
        elif mods[(m, v)] != calc:
            ecarts.append(f".mod de h1 différent : {m} {v}")
    elif ext == "info":
        j = json.loads(b)
        infos[(m, v)] = j
        if j.get("Version") != v:
            ecarts.append(f".info de Version différente : {m} {v} {j.get('Version')}")
for (m, v) in infos:
    if f"{m} {v}" not in pris:
        ecarts.append(f".info sans zip : {m} {v}")
pathlib.Path(liste).write_text("".join(x + "\n" for x in sorted(pris)))
cles = collections.Counter(k for j in infos.values() for k in j)
print(f"   fichiers par sorte : {dict(sorted(sortes.items()))} ; clés des .info : {dict(sorted(cles.items()))}")
print(f"   contrôle face aux sommes : {len(ecarts)} écart(s)" + "".join("\n     " + e for e in ecarts[:10]))
if herm != "-":
    h = pathlib.Path(herm)

    def noms(d, ext):
        return {x.relative_to(d).as_posix() for x in d.rglob("*." + ext) if "sumdb/" not in x.relative_to(d).as_posix()}

    for ext in ("zip", "mod", "info"):
        a, b = noms(dl, ext), noms(h, ext)
        print(f"   .{ext} : go {len(a)}, Hermeto {len(b)}, mêmes noms {'oui' if a == b else 'NON'}"
              + ("" if a == b else f" (go seul {sorted(a - b)[:4]}, Hermeto seul {sorted(b - a)[:4]})"))
    egaux = sum(1 for x in noms(dl, "info") & noms(h, "info") if (dl / x).read_bytes() == (h / x).read_bytes())
    print(f"   .info d'octets égaux à ceux de Hermeto : {egaux}")
