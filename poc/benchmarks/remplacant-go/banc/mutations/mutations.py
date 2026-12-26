"""Témoin N-mutations (README.md, section 6) : chaque refus du code Go de closure est-il tenu par un essai ?

Même idée que mutations.py de fermer.py (population et critère diffèrent, voir cadrage-mutations.md) : les essais unitaires (go test) et le corpus des lecteurs, altérations comprises
(diff_lecteurs.py). Les bancs de récupération (rejeu_final.sh, plus d'une heure) ne sont PAS joués : un refus qui survit ici
peut être tenu par eux.

Un refus neutralisé à la fois, dans une copie du module (instrumenter.go), choisi par MUT_OFF : une seule compilation. Verdicts :
  T  tué par go test (échec, panique, délai de 120 s ou mémoire de 4 Go dépassés)
  L  tué par les lecteurs : un cas refusé devient accepté, un cas accepté change ou plante
  R  atteint, mais un autre refus prend le relais : seul le texte change (aucun fichier admis en plus dans ces cas)
  A  atteint, sans aucun effet visible
  N  jamais atteint dans ce périmètre
La référence des lecteurs est le binaire compilé du dépôt, déjà comparé à l'oracle par diff_lecteurs.py (rejeu 46 : 0 écart).

Usage : GO=<go> python3 -I mutations.py <module closure> <dossier de travail> <journal>
"""
import collections
import concurrent.futures
import hashlib
import json
import os
import pathlib
import queue
import random
import re
import resource
import shutil
import subprocess
import sys
import threading
import time

ICI = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(ICI.parent))
import diff_lecteurs as D  # noqa: E402

MODULE, T, JOURNAL = (pathlib.Path(a).resolve() for a in sys.argv[1:4])
GO = os.environ["GO"]
OUVRIERS, ALTERATIONS, PLAFOND = 6, 60, 1500
MEMOIRE = 4 << 30  # par processus : un refus de taille neutralisé peut allouer sans fin
ENV = {k: v for k, v in os.environ.items() if k != "GOROOT"}
ENV |= {"GOTOOLCHAIN": "local", "CGO_ENABLED": "0", "GOPROXY": "off", "GOFLAGS": "-mod=mod", "TMPDIR": str(T / "tmp")}
sortie = []
ko = 0


def dire(x):
    print(x, flush=True)
    sortie.append(x)


def controle(ok, x):
    global ko
    ko += not ok
    dire(("OK   " if ok else "KO   ") + x)


def go(*a, cwd):
    return subprocess.run([GO, *a], cwd=cwd, env=ENV, capture_output=True, text=True)


def heure():
    return time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


# --- essais Go

def borner():
    resource.setrlimit(resource.RLIMIT_AS, (MEMOIRE, MEMOIRE))
    # au plafond du groupe (6 Go), le noyau doit tuer le mutant qui alloue sans fin, jamais ce script (vu le 2026-12-26 à 11:11Z)
    pathlib.Path("/proc/self/oom_score_adj").write_text("500")


def essais(paquet, binaire, mutant=0, journal=None):
    """'' si les essais passent, sinon la forme de l'échec."""
    e = ENV | {"MUT_OFF": str(mutant)} | ({"MUT_JOURNAL": str(journal)} if journal else {})
    try:
        p = subprocess.run(["nice", str(binaire), "-test.count=1", "-test.failfast", "-test.timeout=120s"], cwd=T / "copie" / paquet, env=e,
                           capture_output=True, text=True, timeout=150, errors="replace", preexec_fn=borner)
    except subprocess.TimeoutExpired:
        return "délai"
    if p.returncode == 0:
        return ""
    t = p.stdout + p.stderr
    return "mémoire" if "out of memory" in t or "cannot allocate memory" in t else "délai" if "test timed out" in t else "panique" if "panic:" in t or "fatal error" in t else "échec"


# --- lecteurs : chaque ouvrier a sa copie des dossiers, car les textes altérés s'y posent tour à tour

copies = queue.Queue()
local = threading.local()


def lire(binaire, cas, mutant=0, journal=None):
    """(genre, valeur) de closure read ; le chemin de la copie est retiré des textes."""
    t, racine, nom, texte = cas
    d = racine
    if texte is not None:
        if not hasattr(local, "base"):
            local.base = copies.get()
        d = local.base / hashlib.sha256(f"{t} {racine}".encode()).hexdigest()[:16]
        if not d.exists():
            shutil.copytree(racine, d, symlinks=True, ignore=shutil.ignore_patterns("node_modules", ".git"))
        (d / nom).write_text(texte, encoding="utf-8")
    e = ENV | {"MUT_OFF": str(mutant)} | ({"MUT_JOURNAL": str(journal)} if journal else {})
    tg = {"sousmodules": "git-submodules"}.get(t, t)
    try:
        p = subprocess.run([str(binaire), "read", str(d), json.dumps([{"type": tg, "path": "."}])], env=e, capture_output=True, timeout=60,
                           preexec_fn=borner)
    except subprocess.TimeoutExpired:
        return "délai", ""
    if p.returncode:
        return "erreur", re.sub(r"0x[0-9a-f]+|goroutine \d+", "", p.stderr.decode(errors="replace"))[:120]
    x = json.loads(p.stdout)[0]

    def net(v):  # un refus de chemin peut citer un voisin de d, donc le dossier de l'ouvrier
        return v.replace(str(d), "<d>").replace(str(d.parent), "<parent>")
    return ("refus", net(x["refusal"])) if "refusal" in x else ("ok", net(json.dumps(x["entries"], sort_keys=True)))


def les_cas():
    """Les cas de diff_lecteurs.py : le corpus, puis les mêmes altérations (même graine, même ordre)."""
    r, rnd, travail = [], random.Random(1), T / "alt"
    for t, racine in D.cas():
        r.append((t, racine, None, None))
    for t, racine in D.cas():
        nom = D.VERROU.get(t)
        if t == "meson":
            w = sorted((racine / "subprojects").glob("*.wrap"))
            nom = w[0].relative_to(racine).as_posix() if w else None
        for d in D.alterations(t, racine, ALTERATIONS, travail, rnd):
            r.append((t, racine, nom, (d / nom).read_text(encoding="utf-8")))
    return r


def main():
    dire(f"# N-mutations, début {heure()}")
    for d in ("copie", "tmp", "alt", "bin", "ouvriers", "atteints"):
        shutil.rmtree(T / d, ignore_errors=True)
    for d in ("tmp", "alt", "bin", "ouvriers", "atteints"):
        (T / d).mkdir(parents=True)
    shutil.copytree(MODULE, T / "copie")
    (T / "banc").unlink(missing_ok=True)
    (T / "banc").symlink_to(MODULE.parent / "banc")  # maven_test.go lit ../../../banc/maven-greffon.sha256
    p = go("run", str(ICI / "instrumenter.go"), str(T / "copie"), str(T / "sites.tsv"), cwd=T)
    if p.returncode:
        sys.exit(p.stderr)
    dire(p.stdout.strip())
    sites = {}
    for x in (T / "sites.tsv").read_text().splitlines():
        n, f, l, genre, texte = x.split("\t", 4)
        sites[int(n)] = (f, int(l), genre, texte)
    drapeaux = ["-trimpath", "-buildvcs=false", "-ldflags=-s -w -buildid="]
    ref, mut = T / "bin/closure-ref", T / "bin/closure-mut"
    for o, m in ((ref, MODULE), (mut, T / "copie")):
        p = go("build", *drapeaux, "-o", str(o), "./cmd/closure", cwd=m)
        if p.returncode:
            sys.exit(p.stderr)
    dire("binaire du dépôt : " + hashlib.sha256(ref.read_bytes()).hexdigest())
    paquets = {}
    for d in sorted({p.parent.relative_to(T / "copie") for p in (T / "copie").rglob("*_test.go")}):
        o = T / "bin" / (str(d).replace("/", "_") + ".test")
        p = go("test", "-c", "-o", str(o), "./" + str(d), cwd=T / "copie")
        if p.returncode:
            sys.exit(p.stderr)
        paquets[str(d)] = o
    pool = concurrent.futures.ThreadPoolExecutor(OUVRIERS)

    dire(f"## essais Go : {len(paquets)} paquets, {heure()}")
    atteint = collections.defaultdict(set)
    for q, o in paquets.items():
        j = T / "atteints" / o.name
        r = essais(q, o, 0, j)
        if r:
            controle(False, f"sans mutant, {q} : {r}")
        for n in (j.read_text().split() if j.exists() else []):
            atteint[int(n)].add(q)
    if ko:
        sys.exit("arrêt : essais rouges sans mutant, la mesure ne vaudrait rien")
    dire(f"refus atteints par go test : {len(atteint)} sur {len(sites)}")
    faux = [(q, o, 10 ** 6 + k) for k in range(3) for q, o in paquets.items()]
    r = [x for x in pool.map(lambda a: essais(*a), faux) if x]
    controle(not r, f"témoin : {len(faux)} passages avec un mutant inexistant, sous la même charge, {len(r)} échec")

    def un(n):
        for q in sorted(atteint[n]):
            r = essais(q, paquets[q], n)
            if r:
                return n, q, r
        return n, None, None
    verdict = {}
    for n, q, r in pool.map(un, sorted(atteint)):
        if q:
            verdict[n] = ("T", f"{r}, {q}")
    dire(f"tués par go test : {len(verdict)} ({dict(collections.Counter(v[1].split(',')[0] for v in verdict.values()))})")

    cas = les_cas()
    dire(f"## lecteurs : {len(cas)} cas, dont {sum(c[3] is None for c in cas)} du corpus et {sum(c[3] is not None for c in cas)} altérés, {heure()}")
    for k in range(OUVRIERS):
        copies.put(T / "ouvriers" / str(k))
        (T / "ouvriers" / str(k)).mkdir()
    compteur = iter(range(10 ** 9))

    def base(c):
        j = T / "atteints" / f"c{next(compteur)}"
        a, b = lire(ref, c), lire(mut, c, 0, j)
        v = {int(x) for x in j.read_text().split()} if j.exists() else set()
        j.unlink(missing_ok=True)
        return a, b, v
    bases = list(pool.map(base, cas))
    controle(all(a == b for a, b, _ in bases), f"copie sans mutant égale au binaire du dépôt : {sum(a == b for a, b, _ in bases)} cas sur {len(cas)}")
    dire(f"sorties du binaire du dépôt : {dict(collections.Counter(a[0] for a, _, _ in bases))}")
    par = collections.defaultdict(list)
    for i, (_, _, v) in enumerate(bases):
        for n in v:
            par[n].append(i)
    dire(f"refus atteints par les lecteurs : {len(par)}")
    ech = random.Random(2).sample(range(len(cas)), 600)
    r = sum(x != bases[i][0] for i, x in zip(ech, pool.map(lambda i: lire(mut, cas[i], 10 ** 6), ech)))
    controle(r == 0, f"témoin : 600 cas avec un mutant inexistant, {r} différence")
    if ko:
        sys.exit("arrêt : lecteurs instables sans mutant, la mesure ne vaudrait rien")

    double, relais, plafonnes = 0, {}, []
    for n in sorted(par):
        genre = None
        idx = par[n]
        if len(idx) > PLAFOND:
            idx = random.Random(n).sample(idx, PLAFOND)
            plafonnes.append(n)
        for debut in range(0, len(idx), 60):
            for i, x in zip(idx[debut:debut + 60], pool.map(lambda i: lire(mut, cas[i], n), idx[debut:debut + 60])):
                b = bases[i][0]
                if x[0] != b[0] or x[0] == "ok" and x != b:
                    genre = ("L", f"{b[0]} -> {x[0]}, {cas[i][0]} {cas[i][1].relative_to(D.CACHE)}")
                    break
                if x != b:
                    relais[n] = f"{cas[i][0]} : {b[1][:90]!r} -> {x[1][:90]!r}"
            if genre:
                break
        if genre and n in verdict:
            double += 1
        elif genre:
            verdict[n] = genre
    dire(f"tués par les lecteurs : {sum(v[0] == 'L' for v in verdict.values())} de plus ({double} l'étaient déjà par go test) ; plafonnés à {PLAFOND} cas : {len(plafonnes)}")
    for n in sites:
        if n not in verdict:
            verdict[n] = ("R", relais[n]) if n in relais else ("A", "go test " + ",".join(sorted(atteint[n])) + (f" ; {len(par[n])} cas de lecteurs" if n in par else "")) if n in par or n in atteint else ("N", "")

    dire(f"## bilan, {heure()}")
    t = collections.Counter(v[0] for v in verdict.values())
    dire(f"{len(sites)} refus : " + " ; ".join(f"{k} {t[k]}" for k in "TLRAN") + f" ; tenus {t['T'] + t['L']} ({100 * (t['T'] + t['L']) / len(sites):.1f} %)")
    dire(f"{'paquet':32} {'refus':>5} " + " ".join(f"{k:>4}" for k in "TLRAN"))
    pq = collections.defaultdict(collections.Counter)
    for n, (f, *_) in sites.items():
        pq[os.path.dirname(f)][verdict[n][0]] += 1
    for d in sorted(pq):
        dire(f"{d:32} {sum(pq[d].values()):5} " + " ".join(f"{pq[d][k]:4}" for k in "TLRAN"))
    dire(f"fin {heure()} ; {ko} KO")
    maison = str(pathlib.Path.home())
    detail = [f"{verdict[n][0]} {n} {f}:{l} [{g}] {x} | {verdict[n][1]}" for n, (f, l, g, x) in sorted(sites.items())]
    JOURNAL.write_text("\n".join(sortie + ["", "## détail"] + detail).replace(maison, "~") + "\n")
    for d in ("tmp", "alt", "ouvriers", "atteints"):
        subprocess.run(["chmod", "-R", "u+w", str(T / d)])
        shutil.rmtree(T / d, ignore_errors=True)
    sys.exit(1 if ko else 0)


if __name__ == "__main__":
    main()
