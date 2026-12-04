"""Banc différentiel de yamlstrict (Go) face à verrous/yaml_strict.py (oracle gelé à 2c396824), hors réseau.

Textes comparés : chaque *.yaml, *.yml et yarn.lock de yarn 2+ (contenant « __metadata ») des corpus du cache, hors node_modules ;
pour chacun, des altérations de ligne (même tirage que essai_yaml.py : random.Random(1), même fonction recopiée ici) ; puis les cas
fixes de essai_yaml.py. Pour chaque texte : même valeur (ordre des clés compris) ou refus des deux côtés. Les textes de refus
différents sont comptés à part.

Usage : python3 -I diff_yaml.py <binaire sonde-yaml> <dossier de travail> [altérations par fichier, 100 par défaut]
"""
import json
import pathlib
import random
import subprocess
import sys

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI.parent.parent / "fermetures"))
from verrous import yaml_strict as Y  # noqa: E402

CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
CORPUS = ["hermeto/src", "fermetures/partie-b", "fermetures/inedits", "fermetures/arbre", "fermetures/sample-app"]

# Recopiés de essai_yaml.py (gelé), qui importe PyYAML et ne peut donc pas être importé ici.
FIXES = ["--- :\n", "--- {a: b}\n", "--- a: b\n", "---\t:\n", "... :\n", "... {a: b}\n", "--- :\r\n", "a: 1\n--- :\n", "a: 1\n... x: y\n",
         "a: |\n  x\n--- : y\n", "---\na: 1\n", "--- \r\na: 1\n", "---: x\n", "...: x\n", "a:\n  --- : x\n"]


# Cas ajoutés pour ce banc : ce qui sépare Python de Go (blancs et caractères imprimables d'Unicode, points de code, échappements JSON).
EXTRAS = ["a: b\u00a0\n", "a:\u00a0b\n", "\u00a0a: b\n", "a: b\x1c\n", "a:\x1cb\n", "a: \u2003b\u2003\n", "a: x\u200bb\n", "a: é: b\n",
          "a: \"\\u00e9\\t\"\n", "a: \"\x01\"\n", "a: \"\\ud83d\\ude00\"\n", "a: 'it''s'\n", "a: |\n  é\n  ü\n", "é: [x, y, {z: w}]\n",
          "- a: 1\n  b: 2\n- c\n", "a:\n- 1\n- 2\n", "a: {b: c, d: [e]}\n", "a: b # c\n", "a: \"b # c\"\n", "\"a b\": c\n",
          "'a''b': c\n", "a: b\r\nc: d\r\n", "a: x\u2028y\n", "a: x\u0085\n", "k\u3000: v\n", "a: |-\n  x\n\n", "a: |\n  x\n  \n",
          "? a: b\n", "?a: b\n", "-a: b\n", "a: 'x\n", "a: \"x\\\"\n", "a: [\"x\", 'y']\n", "a: {}\n", "a: []\n", "a: ~\n", "a: null\n",
          "a:\n  b:\n    c: d\n  e: f\n", "a: x\u00adb\n", "a: x\ufeffb\n", "\ufeffa: b\n", "a: \U0001F600\n", "a: \U000e0001\n"]


def alterer(t, rnd):
    l = t.split("\n")
    i = rnd.randrange(len(l))
    quoi = rnd.randrange(9)
    if quoi == 0:
        l[i] = " " + l[i]
    elif quoi == 1:
        l[i] = l[i][1:]
    elif quoi == 2:
        del l[i]
    elif quoi == 3:
        l.insert(i, l[rnd.randrange(len(l))])
    elif quoi == 4 and l[i]:
        j = rnd.randrange(len(l[i]))
        l[i] = l[i][:j] + rnd.choice("'\"{}[],:#&*!|>-? \\@%`~<=") + l[i][j:]
    elif quoi == 5 and l[i]:
        j = rnd.randrange(len(l[i]))
        l[i] = l[i][:j] + l[i][j + 1:]
    elif quoi == 6:
        l[i] = l[i] + rnd.choice([" # x", "#x", ": x", " :", " 'a'", " \"a\"", ",", " |", " >-", " {}", " []"])
    elif quoi == 7:
        l[i] = l[i].replace(": ", ":", 1)
    else:
        l[i] = l[i].replace(" ", "\t", 1)
    return "\n".join(l)


def canon(x):
    if isinstance(x, dict):
        return {"d": [[k, canon(v)] for k, v in x.items()]}
    if isinstance(x, list):
        return [canon(v) for v in x]
    return x


def fichiers():
    r = []
    for c in CORPUS:
        for f in sorted((CACHE / c).rglob("*")):
            if "node_modules" in f.parts or not f.is_file() or f.is_symlink():
                continue
            if f.suffix in (".yaml", ".yml") or f.name == "yarn.lock":
                try:
                    t = f.read_bytes().decode("utf-8")
                except (UnicodeDecodeError, OSError):
                    continue
                if f.name == "yarn.lock" and "__metadata" not in t:
                    continue
                r.append((f, t))
    return r


def oracle(t):
    try:
        return {"ok": canon(Y.lire(t))}
    except Y.Illisible as e:
        return {"refus": str(e)}
    except Exception as e:  # noqa: BLE001  (autre exception : à voir, elle n'est pas un refus de l'oracle)
        return {"autre": f"{type(e).__name__}: {e}"}


sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import traduction  # noqa: E402

CLES_SONDE = {"file": "fichier", "refusal": "refus", "value": "valeur", "default": "defaut", "other": "autre"}


if __name__ == "__main__":
    sonde, travail = sys.argv[1], pathlib.Path(sys.argv[2])
    n_alt = int(sys.argv[3]) if len(sys.argv) > 3 else 100
    travail.mkdir(parents=True, exist_ok=True)
    textes, quoi = [], []
    rnd = random.Random(1)
    fs = fichiers()
    for f, t in fs:
        textes.append(t)
        quoi.append(str(f.relative_to(CACHE)))
        vus = set()
        for _ in range(n_alt):
            u = alterer(t, rnd)
            if u in vus or u == t:
                continue
            vus.add(u)
            textes.append(u)
            quoi.append(f"{f.relative_to(CACHE)} (altéré {len(vus)})")
    for k, u in enumerate(FIXES):
        textes.append(u)
        quoi.append(f"fixe {k} {u!r}")
    for k, u in enumerate(EXTRAS):
        textes.append(u)
        quoi.append(f"extra {k} {u!r}")
    entree = travail / "textes.json"
    entree.write_text(json.dumps(textes, ensure_ascii=False))
    p = subprocess.run([sonde, str(entree)], capture_output=True, check=True)
    go = json.loads(p.stdout, object_pairs_hook=lambda ps: {"d": [[k, v] for k, v in ps]})
    assert len(go) == len(textes)
    egaux = ecarts = refus_deux = msg_diff = 0
    for t, q, g in zip(textes, quoi, go):
        g = {CLES_SONDE.get(k, k): v for k, v in g["d"]}  # clés de la sonde, passées en anglais
        g = {k: (v if k != "ok" else v) for k, v in g.items()}
        o = oracle(t)
        if "ok" in o and "ok" in g and o["ok"] == g["ok"]:
            egaux += 1
        elif "refus" in o and "refus" in g:
            refus_deux += 1
            try:
                o["refus"] = traduction.message(o["refus"])
            except traduction.Intraduisible:
                pass
            if o["refus"] != g["refus"]:
                msg_diff += 1
                if msg_diff <= 10:
                    print("MESSAGE", q, "|", o["refus"][:140], "|", g["refus"][:140])
        else:
            ecarts += 1
            if ecarts <= 30:
                print("ÉCART", q, "| oracle :", str(o)[:200], "| go :", str(g)[:200])
    print(f"BILAN|{len(fs)} fichiers, {len(textes)} textes : {egaux} valeurs égales, {refus_deux} refusés des deux côtés "
          f"({msg_diff} messages différents), {ecarts} écarts")
    sys.exit(1 if ecarts else 0)
