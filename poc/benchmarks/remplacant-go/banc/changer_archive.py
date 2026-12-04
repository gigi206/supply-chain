"""Aide du banc : remplace (lien rompu) l'archive donnée par une archive valide au plus gros source C/C++ modifié (zip ou tar.gz/xz)."""
import io, os, sys, tarfile, zipfile, pathlib
p = pathlib.Path(sys.argv[1]); b = p.read_bytes(); s = io.BytesIO(); ext = (".c", ".cc", ".cpp", ".h", ".hpp")
if p.name.endswith(".zip"):
    with zipfile.ZipFile(io.BytesIO(b)) as a, zipfile.ZipFile(s, "w", zipfile.ZIP_DEFLATED) as n:
        g = max((i for i in a.infolist() if i.filename.endswith(ext)), key=lambda i: i.file_size)
        for i in a.infolist():
            n.writestr(i, a.read(i) + (b"\n/* altered */\n" if i is g else b""))
else:
    mode = "xz" if p.name.endswith("xz") else "gz"
    with tarfile.open(fileobj=io.BytesIO(b), mode="r:" + mode) as a, tarfile.open(fileobj=s, mode="w:" + mode) as n:
        ms = a.getmembers(); g = max((m for m in ms if m.isreg() and m.name.endswith(ext)), key=lambda m: m.size)
        for m in ms:
            x = a.extractfile(m).read() if m.isreg() else None
            if m is g:
                x += b"\n/* altered */\n"; m.size = len(x)
            n.addfile(m, io.BytesIO(x) if x is not None else None)
os.unlink(p); p.write_bytes(s.getvalue()); print(p.name)
