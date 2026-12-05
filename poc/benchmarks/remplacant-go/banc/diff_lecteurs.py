"""Banc différentiel des lecteurs de verrous : closure read (Go) face à verrous.LECTEURS de fermer.py (gelé à 2c396824), hors réseau.

Cas : chaque verrou des corpus du cache (hors node_modules), avec son type ; racine = dossier du verrou, sous-dossier « . » (Gradle :
dossier parent de gradle/ ; meson : parent de subprojects/). Pour chaque cas : même liste d'entrées, dans le même ordre (empreintes
comparées comme dictionnaires), ou refus des deux côtés. Une exception de Python autre qu'un refus est comptée « erreur » et vaut refus.
Les textes de refus différents sont comptés à part, sans être des écarts. Écart voulu, compté à part : « dev » sur une entrée de
source local, que l'oracle ne donne jamais (cadrage-local-dev-js.md) ; seulement si les listes deviennent égales sans lui.
Second écart voulu, compté à part : un artifacts.lock.yaml sans liste artifacts, que l'oracle lit comme une liste vide et
que closure refuse (cadrage-generic.md, volet 3) ; seulement pour ce message de refus.

Altérations (--alterations N <dossier de travail>) : chaque cas est copié (hors node_modules et .git, 20 Mo au plus) dans le dossier de
travail, puis son verrou est altéré N fois (random.Random(1) : ligne ôtée, doublée ou échangée ; caractère ôté, ajouté ou changé ;
retrait changé ; ligne coupée) ; chaque texte altéré est lu par les deux côtés. Elles exercent les chemins de refus.

Sorties de l'oracle traduites par traduction.py (table du passage du code en anglais, stricte) avant comparaison ; une entrée
intraduisible est un écart.

Usage : python3 -I diff_lecteurs.py <binaire closure> <journal> [--alterations N <dossier>] [type …]
"""
import collections
import json
import pathlib
import random
import shutil
import subprocess
import sys

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI.parent.parent / "fermetures"))
sys.path.insert(0, str(ICI))
import verrous  # noqa: E402
import traduction  # noqa: E402
from verrous import commun as X  # noqa: E402
from verrous import yaml_strict  # noqa: E402

CACHE = pathlib.Path.home() / ".cache/supply-chain-argo-l3"
CORPUS = ["hermeto/src", "fermetures/partie-b", "fermetures/inedits", "fermetures/arbre", "fermetures/sample-app"]
NOMS = {"package-lock.json": "npm", "npm-shrinkwrap.json": "npm", "yarn.lock": "yarn", "pnpm-lock.yaml": "pnpm", "Cargo.lock": "cargo",
        "uv.lock": "uv", "requirements.txt": "pip", "Gemfile.lock": "bundler", "lockfile.json": "maven", "go.mod": "gomod",
        "artifacts.lock.yaml": "generic", "composer.lock": "composer", "conan.lock": "conan", "poetry.lock": "poetry",
        "Pipfile.lock": "pipfile", "packages.lock.json": "nuget", ".gitmodules": "sousmodules", "rpms.lock.yaml": "rpm"}


def cas():
    r = set()
    for c in CORPUS:
        base = CACHE / c
        for f in base.rglob("*"):
            if "node_modules" in f.parts or not f.is_file():
                continue
            if f.name in NOMS:
                if f.name == "npm-shrinkwrap.json" or (f.name == "package-lock.json" and (f.parent / "npm-shrinkwrap.json").is_file()):
                    if f.name == "package-lock.json":
                        continue
                r.add((NOMS[f.name], f.parent))
            elif f.name == "verification-metadata.xml" and f.parent.name == "gradle":
                r.add(("gradle", f.parent.parent))
            elif f.suffix == ".wrap" and f.parent.name == "subprojects":
                r.add(("meson", f.parent.parent))
            elif f.name == "CMakeLists.txt" and c == "fermetures/partie-b" and not (f.parent.parent / "CMakeLists.txt").exists():
                r.add(("cmake", f.parent))
    return sorted(r, key=lambda x: (x[0], str(x[1])))


def python(t, racine):
    if t not in verrous.LECTEURS:
        return "absent", None
    try:
        return "ok", json.loads(json.dumps(verrous.LECTEURS[t](racine, ".", {}), ensure_ascii=False))
    except (X.Refus, yaml_strict.Illisible) as e:
        return "refus", str(e)
    except Exception as e:  # noqa: BLE001 : l'oracle plante, ce qui vaut refus
        return "erreur", f"{type(e).__name__}: {e}"


def go(binaire, t, racine):
    tg = {"sousmodules": "git-submodules"}.get(t, t)
    p = subprocess.run([binaire, "read", str(racine), json.dumps([{"type": tg, "path": "."}])], capture_output=True, timeout=300)
    if p.returncode:
        return "erreur", p.stderr.decode(errors="replace")[-300:]
    x = json.loads(p.stdout)[0]
    if "refusal" in x:
        return "refus", x["refusal"]
    return "ok", x["entries"]


VERROU = {"npm": "package-lock.json", "yarn": "yarn.lock", "pnpm": "pnpm-lock.yaml", "cargo": "Cargo.lock", "uv": "uv.lock",
          "pip": "requirements.txt", "bundler": "Gemfile.lock", "maven": "lockfile.json", "gomod": "go.sum", "generic": "artifacts.lock.yaml",
          "composer": "composer.lock", "conan": "conan.lock", "poetry": "poetry.lock", "pipfile": "Pipfile.lock", "nuget": "packages.lock.json",
          "sousmodules": ".gitmodules", "gradle": "gradle/verification-metadata.xml", "cmake": "CMakeLists.txt", "rpm": "rpms.lock.yaml"}
SIGNES = list('abcdef0123456789 :"\'{}[]-#=@/.,\t()!^~')


def alterer(t, rnd):
    l = t.split("\n")
    i = rnd.randrange(len(l))
    quoi, s = rnd.randrange(9), l[i]
    if quoi == 0:
        del l[i]
    elif quoi == 1:
        l.insert(i, s)
    elif quoi == 2 and i + 1 < len(l):
        l[i], l[i + 1] = l[i + 1], l[i]
    elif quoi == 3 and s:
        j = rnd.randrange(len(s))
        l[i] = s[:j] + s[j + 1:]
    elif quoi == 4:
        j = rnd.randrange(len(s) + 1)
        l[i] = s[:j] + rnd.choice(SIGNES) + s[j:]
    elif quoi == 5 and s:
        j = rnd.randrange(len(s))
        l[i] = s[:j] + rnd.choice(SIGNES) + s[j + 1:]
    elif quoi == 6:
        l[i] = " " + s
    elif quoi == 7 and s.startswith(" "):
        l[i] = s[1:]
    elif s:
        l[i] = s[:rnd.randrange(len(s))]
    return "\n".join(l)


def taille(d):
    return sum(f.stat().st_size for f in d.rglob("*") if f.is_file() and "node_modules" not in f.parts and ".git" not in f.parts)


def alterations(t, racine, n, travail, rnd):
    """[(dossier copié, texte)] : n textes altérés du verrou du cas, posés tour à tour dans la copie."""
    nom = VERROU.get(t)
    if t == "meson":
        w = sorted((racine / "subprojects").glob("*.wrap"))
        nom = w[0].relative_to(racine).as_posix() if w else None
    if not nom or not (racine / nom).is_file() or taille(racine) > 20 << 20:
        return
    d = travail / f"{t}-{abs(hash(str(racine))) % 10 ** 12}"
    shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(racine, d, symlinks=True, ignore=shutil.ignore_patterns("node_modules", ".git"))
    try:
        orig = (racine / nom).read_text(encoding="utf-8")
    except UnicodeDecodeError:
        return
    if not orig:
        return
    for _ in range(n):
        x = orig
        for _ in range(rnd.choice((1, 1, 2, 3))):
            x = alterer(x, rnd)
        (d / nom).write_text(x, encoding="utf-8")
        yield d
    shutil.rmtree(d, ignore_errors=True)


def premier_ecart(a, b):
    for i, (x, y) in enumerate(zip(a, b)):
        if x != y:
            k = sorted(set(x) | set(y))
            return f"entrée {i} : " + " ; ".join(f"{c}: py={x.get(c)!r} go={y.get(c)!r}" for c in k if x.get(c) != y.get(c))
    return f"longueurs py={len(a)} go={len(b)}"


def sans_dev_local(es):
    """Entrées Go sans « dev » sur les entrées de source local : seul écart voulu avec l'oracle, qui ne le leur donne jamais
    (cadrage-local-dev.md, cadrage-local-dev-js.md). Un cas n'est rangé en « écart voulu » que si les listes deviennent égales."""
    return [dict(e, props=[p for p in e["props"] if p != "dev"]) if e.get("source") == "local" and "dev" in (e.get("props") or []) else e
            for e in es]


def comparer(binaire, t, racine, rel, tot, lignes):
    """Compare un cas ; renvoie 1 si les textes de refus diffèrent."""
    gp, vp = python(t, racine)
    gg, vg = go(binaire, t, racine)
    try:
        vp = traduction.objet(vp, traduction.CLES_ENTREE) if gp == "ok" else traduction.message(vp) if gp == "refus" else vp
    except traduction.Intraduisible as e:
        if gp == "ok":
            tot[(t, "ÉCART")] += 1
            lignes.append(f"ÉCART {t} {rel} : intraduisible {str(e)[:300]!r}")
            return 0
        tot[(t, "refus intraduisible")] += 1
    if gp == "absent":
        tot[(t, "go seul : " + gg)] += 1
        lignes.append(f"GO SEUL {t} {rel} : {gg} " + (f"{len(vg)} entrées" if gg == "ok" else vg[:200]))
        return 0
    if gp == "ok" and gg == "ok":
        if vp == vg:
            tot[(t, "égaux")] += 1
        elif vp == sans_dev_local(vg):
            tot[(t, "écart voulu : dev local")] += 1
            lignes.append(f"VOULU {t} {rel} : dev sur " + ", ".join(e["name"] for e in vg if e.get("source") == "local" and "dev" in (e.get("props") or [])))
        else:
            tot[(t, "ÉCART")] += 1
            lignes.append(f"ÉCART {t} {rel} : {premier_ecart(vp, vg)}"[:1500])
    elif gp != "ok" and gg != "ok":
        tot[(t, "refus des deux")] += 1
        if gp == "erreur":
            tot[(t, "dont erreur python")] += 1
        if vp != vg:
            lignes.append(f"MESSAGE {t} {rel} : py={vp[:200]!r} go={vg[:200]!r}")
            return 1
    elif t == "generic" and gp == "ok" and vp == [] and gg != "ok" and "missing or unreadable artifacts list" in str(vg):
        # écart voulu (cadrage-generic.md, volet 3) : l'oracle lit une liste vide là où artifacts manque ; closure refuse
        tot[(t, "écart voulu : artifacts absente")] += 1
        lignes.append(f"VOULU {t} {rel} : artifacts absente, refusé")
    else:
        tot[(t, "ÉCART")] += 1
        lignes.append(f"ÉCART {t} {rel} : py={gp} {str(vp)[:300]!r} go={gg} {str(vg)[:300]!r}")
    return 0


if __name__ == "__main__":
    binaire, journal = sys.argv[1], pathlib.Path(sys.argv[2])
    a = sys.argv[3:]
    n_alt, travail = 0, None
    if "--alterations" in a:
        i = a.index("--alterations")
        n_alt, travail = int(a[i + 1]), pathlib.Path(a[i + 2])
        a = a[:i] + a[i + 3:]
    types = set(a)
    tot, lignes, messages = collections.Counter(), [], 0
    rnd = random.Random(1)
    for t, racine in cas():
        if types and t not in types:
            continue
        rel = racine.relative_to(CACHE)
        if n_alt:
            for k, d in enumerate(alterations(t, racine, n_alt, travail, rnd)):
                messages += comparer(binaire, t, d, f"{rel} (altération {k})", tot, lignes)
        else:
            messages += comparer(binaire, t, racine, rel, tot, lignes)
    r = [f"{t:12} {k:22} {n}" for (t, k), n in sorted(tot.items())]
    ecarts = sum(n for (t, k), n in tot.items() if k == "ÉCART")
    voulus = sum(n for (t, k), n in tot.items() if k == "écart voulu : dev local")
    voulus_a = sum(n for (t, k), n in tot.items() if k == "écart voulu : artifacts absente")
    r.append(f"total : {sum(n for (t, k), n in tot.items() if k in ('égaux', 'refus des deux', 'ÉCART', 'écart voulu : dev local', 'écart voulu : artifacts absente'))} cas avec oracle, "
             f"{ecarts} écarts, {voulus} écarts voulus (dev d'une entrée local), {voulus_a} écarts voulus (artifacts absente), {messages} messages de refus différents")
    journal.write_text("\n".join(r + [""] + lignes) + "\n")
    print("\n".join(r))
