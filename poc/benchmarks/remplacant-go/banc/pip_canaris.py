"""Paquets canaris de la phase 1 du chapitre pip (cadrage-pip-binaire.md, section 3), écrits sans réseau.

Écrit dans <index> : un sdist à backend interne (backend-path), un sdist setuptools, une roue canari (module et .pth), trois
roues d'une même exigence (cp313 x86_64, cp313 aarch64, py3-none-any), deux roues abi3 (cp39, cp311) ; et dans <verrous> les
fichiers d'exigences hachés (sha256) de chaque cas. Chaque code canari écrit un fichier dans <canaris> quand il s'exécute.

Usage : python3 -I pip_canaris.py <index> <verrous> <canaris>
"""
import base64
import hashlib
import io
import os
import sys
import tarfile
import zipfile

T = 1700000000


def sdist(index, nom, fichiers):
    base = nom.replace("-", "_") + "-1.0"
    fichiers = dict(fichiers)
    fichiers["PKG-INFO"] = f"Metadata-Version: 2.1\nName: {nom}\nVersion: 1.0\n"
    p = os.path.join(index, base + ".tar.gz")
    with tarfile.open(p, "w:gz", format=tarfile.PAX_FORMAT) as t:
        for n in sorted(fichiers):
            b = fichiers[n].encode()
            i = tarfile.TarInfo(f"{base}/{n}")
            i.size, i.mtime, i.mode = len(b), T, 0o644
            t.addfile(i, io.BytesIO(b))
    return p


def roue(index, nom, etiquette, fichiers):
    d = nom.replace("-", "_")
    di = f"{d}-1.0.dist-info"
    fichiers = dict(fichiers)
    fichiers[f"{di}/METADATA"] = f"Metadata-Version: 2.1\nName: {nom}\nVersion: 1.0\n"
    fichiers[f"{di}/WHEEL"] = f"Wheel-Version: 1.0\nGenerator: banc\nRoot-Is-Purelib: {'true' if etiquette.endswith('any') else 'false'}\nTag: {etiquette}\n"
    rec = []
    for n in sorted(fichiers):
        h = hashlib.sha256(fichiers[n].encode()).digest()
        rec.append(f"{n},sha256={base64.urlsafe_b64encode(h).rstrip(b'=').decode()},{len(fichiers[n].encode())}")
    rec.append(f"{di}/RECORD,,")
    fichiers[f"{di}/RECORD"] = "\n".join(rec) + "\n"
    p = os.path.join(index, f"{d}-1.0-{etiquette}.whl")
    with zipfile.ZipFile(p, "w", zipfile.ZIP_DEFLATED) as z:
        for n in sorted(fichiers):
            zi = zipfile.ZipInfo(n, date_time=(2023, 11, 14, 22, 13, 20))
            zi.external_attr = 0o644 << 16
            z.writestr(zi, fichiers[n])
    return p


def sha(p):
    return hashlib.sha256(open(p, "rb").read()).hexdigest()


def main():
    index, verrous, canaris = sys.argv[1:4]
    for d in (index, verrous, canaris):
        os.makedirs(d, exist_ok=True)
    ecrit = f"import os\nopen(os.path.join({canaris!r}, %r + '-' + str(os.getpid())), 'w').close()\n"
    be = sdist(index, "canari-backend", {
        "pyproject.toml": '[build-system]\nrequires = []\nbuild-backend = "canari_be"\nbackend-path = ["."]\n\n'
                          '[project]\nname = "canari-backend"\nversion = "1.0"\n',
        "canari_be.py": ecrit % "sdist-backend" + (
            "def get_requires_for_build_wheel(config_settings=None):\n    return []\n\n"
            "def prepare_metadata_for_build_wheel(metadata_directory, config_settings=None):\n"
            "    d = os.path.join(metadata_directory, 'canari_backend-1.0.dist-info')\n"
            "    os.makedirs(d, exist_ok=True)\n"
            "    open(os.path.join(d, 'METADATA'), 'w').write('Metadata-Version: 2.1\\nName: canari-backend\\nVersion: 1.0\\n')\n"
            "    return 'canari_backend-1.0.dist-info'\n\n"
            "def build_wheel(wheel_directory, config_settings=None, metadata_directory=None):\n"
            "    raise RuntimeError('build_wheel non attendu')\n")})
    st = sdist(index, "canari-setup", {
        "pyproject.toml": '[build-system]\nrequires = ["setuptools>=40"]\nbuild-backend = "setuptools.build_meta"\n',
        "setup.py": ecrit % "sdist-setup" + "from setuptools import setup\nsetup(name='canari-setup', version='1.0')\n"})
    ro = roue(index, "canari-roue", "py3-none-any", {
        "canari_roue/__init__.py": ecrit % "roue-import",
        "canari_roue.pth": "import os; open(os.path.join(%r, 'roue-pth-' + str(os.getpid())), 'w').close()\n" % canaris})
    pl = [roue(index, "canari-plat", e, {"canari_plat/__init__.py": ecrit % "plat-import"})
          for e in ("cp313-cp313-manylinux_2_17_x86_64", "cp313-cp313-manylinux_2_17_aarch64", "py3-none-any")]
    ab = [roue(index, "canari-abi3", e, {"canari_abi3/__init__.py": ecrit % "abi3-import"})
          for e in ("cp39-abi3-manylinux2014_x86_64", "cp311-abi3-manylinux2014_x86_64")]

    def verrou(nom, ligne):
        open(os.path.join(verrous, nom), "w").write(ligne + "\n")
    verrou("backend.txt", f"canari-backend==1.0 --hash=sha256:{sha(be)}")
    verrou("setup.txt", f"canari-setup==1.0 --hash=sha256:{sha(st)}")
    verrou("roue.txt", f"canari-roue==1.0 --hash=sha256:{sha(ro)}")
    verrou("plat.txt", "canari-plat==1.0 " + " ".join(f"--hash=sha256:{sha(p)}" for p in pl))
    verrou("abi3.txt", "canari-abi3==1.0 " + " ".join(f"--hash=sha256:{sha(p)}" for p in ab))
    verrou("direct.txt", f"canari-abi3 @ file://{ab[0]} --hash=sha256:{sha(ab[0])}")
    for p in sorted(os.listdir(index)):
        print(f"{sha(os.path.join(index, p))[:16]}  {p}")


if __name__ == "__main__":
    main()
