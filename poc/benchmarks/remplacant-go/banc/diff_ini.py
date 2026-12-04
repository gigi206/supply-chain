"""Banc différentiel du lecteur INI strict (Go) face à configparser.RawConfigParser(strict=True) (Python 3.13, celui de l'oracle).

Usage : python3 -I diff_ini.py <binaire sonde-ini>

Fichiers : chaque *.wrap et .gitmodules des corpus du cache (hors node_modules et .git), plus des cas écrits à la main.
Un .gitmodules passe d'abord par le prétraitement de verrous/au_dela.py (sousmodules) : "\\n".join(l.strip() for l in t.splitlines()) ;
le fichier prétraité est donné aux deux lecteurs. Compare sections (ordre), options (ordre de options(), DEFAULT compris), valeurs
de get(), clés de DEFAULT, ou refus des deux côtés. Code de sortie 1 s'il y a un écart.
"""
import configparser
import json
import os
import pathlib
import subprocess
import sys
import tempfile

CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
RACINES = ["hermeto/src", "fermetures/partie-b", "fermetures/inedits", "fermetures/arbre", "fermetures/sample-app", "fermetures/reel"]

CAS = {
    "simple": "[wrap-file]\ndirectory = zlib-1.3\nsource_url = https://x/z.tar.gz\nsource_hash = abc\n",
    "deux-points": "[s]\na: 1\nb = c: d\nc : e = f\n",
    "section-double": "[a]\nx = 1\n[a]\ny = 2\n",
    "option-double": "[a]\nx = 1\nX = 2\n",
    "default": "[DEFAULT]\nk = d\n[a]\nx = 1\n[b]\nk = b\n[DEFAULT]\nz = 2\n",
    "default-double": "[DEFAULT]\nk = 1\n[DEFAULT]\nk = 2\n",
    "continuation": "[a]\nx = un\n  deux\n\n  trois\n\ny = 4\n",
    "continuation-commentaire": "[a]\nx = un\n# note\n  deux\n",
    "commentaires": "# tête\n; autre\n[a]\nx = 1 # pas un commentaire\n  ; continuation ?\n",
    "sans-section": "x = 1\n[a]\n",
    "ligne-invalide": "[a]\nx = 1\nmauvaise ligne\ny = 2\n",
    "option-vide": "[a]\n= 3\n",
    "entete-suite": "[a] suite\nx = 1\n[b]c]\ny = 2\n",
    "entete-vide": "[]\nx = 1\n",
    "majuscules": "[Sec]\nCle_URL = V\n",
    "vide": "",
    "cr": "[a]\r\nx = 1\r\n",
    "retrait-premiere": "  [a]\n  x = 1\n    y = 2\n",
    "valeur-vide": "[a]\nx =\ny = 2\n",
}


CLES_SONDE = {"file": "fichier", "refusal": "refus", "value": "valeur", "default": "defaut", "other": "autre"}

def fichiers():
    r = []
    for rac in RACINES:
        n = 0
        for d, sous, fs in os.walk(CACHE / rac):
            sous[:] = sorted(x for x in sous if x not in ("node_modules", ".git"))
            for f in sorted(fs):
                if f.endswith(".wrap") or f == ".gitmodules":
                    r.append(pathlib.Path(d) / f)
                    n += 1
        print(f"{rac} : {n} fichiers")
    return r


def python(t):
    c = configparser.RawConfigParser(strict=True)
    try:
        c.read_string(t)
    except configparser.Error as e:
        return {"refus": str(e)}
    return {"sections": [[s, [[k, c.get(s, k)] for k in c.options(s)]] for s in c.sections()],
            "defaut": [[k, v] for k, v in c.defaults().items()]}


if __name__ == "__main__":
    binaire = sys.argv[1]
    with tempfile.TemporaryDirectory(dir=os.environ.get("BANC_TMP")) as t:
        textes = {}
        for i, f in enumerate(fichiers()):
            x = f.read_bytes().decode("utf-8")
            if f.name == ".gitmodules":
                x = "\n".join(l.strip() for l in x.splitlines())
            textes[str(f)] = x
        for nom, x in CAS.items():
            textes[f"cas-{nom}"] = x
        chemins = {}
        for i, (k, x) in enumerate(textes.items()):
            p = pathlib.Path(t) / f"{i}.ini"
            p.write_bytes(x.encode("utf-8"))
            chemins[str(p)] = k
        go = {}
        ps = list(chemins)
        for i in range(0, len(ps), 200):
            out = subprocess.run([binaire, *ps[i:i + 200]], capture_output=True, text=True, check=True).stdout
            for l in out.splitlines():
                d = {CLES_SONDE.get(k, k): v for k, v in json.loads(l).items()}  # clés de la sonde, passées en anglais
                go[chemins[d.pop("fichier")]] = d
    ecarts, egaux, refus = [], 0, 0
    for k, x in textes.items():
        py, g = python(x), go[k]
        if "refus" in py and "refus" in g:
            refus += 1
            if k.startswith("cas-"):
                print(f"  refus commun {k} : py « {py['refus']!r} » | go « {g['refus']!r} »")
        elif py == g:
            egaux += 1
        else:
            ecarts.append((k, py, g))
    print(f"{len(textes)} textes ({len(CAS)} cas) : {egaux} égaux, {refus} refus communs, {len(ecarts)} écarts")
    for k, py, g in ecarts:
        print("ÉCART", k, "| py :", json.dumps(py, ensure_ascii=False)[:400], "| go :", json.dumps(g, ensure_ascii=False)[:400])
    sys.exit(1 if ecarts else 0)
