"""Projets minimaux pour les formes d'entrée de Pipfile.lock (cadrage-pipfile-formes.md) : une seule entrée « x », aucune autre
dépendance. Formes tirées de ce qu'écrit pipenv (clean_resolved_dep et LockedRequirement de pipenv 2026.12.4, lus) :
  version     : {"version": "==1.0", "hashes": [sha256]} (témoin registre) ;
  path        : {"editable": true, "path": "lib"} (témoin local) ; path-dev : la même dans develop ;
  git         : {"git": URL, "ref": commit} (témoin) ; git-sans-ref : {"git": URL} ;
  hg          : {"hg": URL, "ref": commit} (VCS autre que git) ;
  file-https  : {"file": "https://…/x-1.0.tar.gz", "hashes": [sha256]} ; file-https-nu : la même sans hashes ;
  file-http   : {"file": "http://…", "hashes": [sha256]} ;
  file-relatif: {"file": "dist/x-1.0.tar.gz", "hashes": [sha256 du fichier]}, fichier présent (file:// réécrit par pipenv) ;
  file-fileurl: {"file": "file:///<absolu>/x-1.0.tar.gz", "hashes": [...]} ;
  file-et-path: {"file": "https://…", "path": "lib"} ;
  file-relatif-faux : file-relatif avec une empreinte fausse ; file-double : file-https avec deux sha256 ;
  file-pypi   : entrée « cfgv », {"file": archive réelle de files.pythonhosted.org, "hashes": [son sha256]} (relevés dans la
                fermeture py-pipenv du rejeu « final », non retapés) ; file-pypi-faux : la même avec une empreinte fausse ;
  vide        : {} ; markers : {"markers": "python_version >= '3'"} ; index : {"index": "pypi"}.
Usage : python3 -I pipfile_formes.py <dossier> <forme> [url de base]
Écrit <dossier>/source (racine des sources, Pipfile.lock et ce qu'il désigne)."""
import hashlib
import json
import os
import sys

D, F = sys.argv[1], sys.argv[2]
BASE = sys.argv[3] if len(sys.argv) > 3 else "https://example.org/paquets"
SRC = os.path.join(D, "source")
os.makedirs(SRC, exist_ok=True)
ARCHIVE = b"archive x-1.0 du banc\n"
H = "sha256:" + hashlib.sha256(ARCHIVE).hexdigest()
COMMIT = "0123456789abcdef0123456789abcdef01234567"
FAUX = "sha256:" + "0" * 64
CFGV = "https://files.pythonhosted.org/packages/4e/b5/721b8799b04bf9afe054a3899c6cf4e880fcf8563cc71c15610242490a0c/cfgv-3.5.0.tar.gz"
H_CFGV = "sha256:d5b1034354820651caa73ede66a6294d6e95c1b00acc5e9b098e917404669132"


def ecrire(rel, donnees):
    f = os.path.join(SRC, rel)
    os.makedirs(os.path.dirname(f), exist_ok=True)
    with open(f, "wb") as h:
        h.write(donnees)


ENTREES = {
    "version": {"version": "==1.0", "hashes": [H]},
    "path": {"editable": True, "path": "lib"},
    "path-dev": {"editable": True, "path": "lib"},
    "git": {"git": "https://example.org/x.git", "ref": COMMIT},
    "git-sans-ref": {"git": "https://example.org/x.git"},
    "hg": {"hg": "https://example.org/x", "ref": COMMIT},
    "file-https": {"file": BASE + "/x-1.0.tar.gz", "hashes": [H]},
    "file-https-nu": {"file": BASE + "/x-1.0.tar.gz"},
    "file-http": {"file": BASE.replace("https://", "http://", 1) + "/x-1.0.tar.gz", "hashes": [H]},
    "file-relatif": {"file": "dist/x-1.0.tar.gz", "hashes": [H]},
    "file-fileurl": {"file": "file://" + os.path.abspath(os.path.join(SRC, "dist/x-1.0.tar.gz")), "hashes": [H]},
    "file-et-path": {"file": BASE + "/x-1.0.tar.gz", "path": "lib"},
    "file-relatif-faux": {"file": "dist/x-1.0.tar.gz", "hashes": [FAUX]},
    "file-double": {"file": BASE + "/x-1.0.tar.gz", "hashes": [H, FAUX]},
    "file-pypi": {"file": CFGV, "hashes": [H_CFGV]},
    "file-pypi-faux": {"file": CFGV, "hashes": [FAUX]},
    "vide": {},
    "markers": {"markers": "python_version >= '3'"},
    "index": {"index": "pypi"},
}
if F not in ENTREES:
    sys.exit("forme inconnue : " + F)
section = "develop" if F == "path-dev" else "default"
lock = {"_meta": {"pipfile-spec": 6, "sources": [{"name": "pypi", "url": "https://pypi.org/simple", "verify_ssl": True}]},
        "default": {}, "develop": {}}
lock[section]["cfgv" if F.startswith("file-pypi") else "x"] = ENTREES[F]
ecrire("Pipfile.lock", (json.dumps(lock, indent=4) + "\n").encode())
ecrire("Pipfile", b'[packages]\nx = "*"\n')
if F in ("path", "path-dev", "file-et-path"):
    ecrire("lib/pyproject.toml", b'[project]\nname = "x"\nversion = "1.0"\n')
if F in ("file-relatif", "file-fileurl", "file-relatif-faux"):
    ecrire("dist/x-1.0.tar.gz", ARCHIVE)
