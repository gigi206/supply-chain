"""publier-fermeture (versions signées 1 et 2) sur des sorties de closure, à sec (cadrage-publier-fermeture.md, PF-2, 3, 5, 6, 7).
Reprend la classe Banc de poc/benchmarks/fermetures/sbom_publie.py (lue, non modifiée) : Zot jetable en TLS, espace réseau vide, vrai
script du fichier SIGNÉ sous busybox et oras. Son dossier de travail est remplacé par le nôtre.
Usage : par publier_fermeture.sh, sous unshare -rnmpf : publier_fermeture.py <travail> <version 1> <version 2>"""
import importlib.util, json, os, pathlib, shutil, sys

W, V1, V2 = map(pathlib.Path, sys.argv[1:4])
FERM = pathlib.Path(__file__).resolve().parents[2] / "fermetures/sbom_publie.py"
s = importlib.util.spec_from_file_location("sbom_publie", FERM)
sp = importlib.util.module_from_spec(s)
s.loader.exec_module(sp)
sp.C = W / "zot"
sp.C.mkdir()
ko = n = 0


def egal(t, a, b):
    global ko, n
    n += 1
    ko += a != b
    print(f"{'OK  ' if a == b else 'KO  '} {t} : {a}" + ("" if a == b else f" (attendu : {b})"))


def couches(m):
    return sorted(l["annotations"][sp.TITRE] for l in m["layers"])


b = sp.Banc()
try:
    saine, refusee = W / "saine", W / "refusee"
    noms = sorted(sp.arbre(saine))
    print("## PF-2 publication de la fermeture saine")
    c1, s1, d1, m1, _ = b.publier("v2-a", saine, "builds/fermetures/essai-a", V2)
    c2, _, d2, _, _ = b.publier("v2-b", saine, "builds/fermetures/essai-b", V2)
    print("     " + s1.replace(str(W), "…")[:300])
    egal("version 2, codes", (c1, c2), (0, 0))
    egal("version 2, deux passages, même digest", d2, d1)
    egal("version 2, couches = tous les fichiers", couches(m1), noms)
    egal("nombre de couches", len(noms), 7)
    p = b.oras("pull", "-o", str(W / "relue"), b.ref("builds/fermetures/essai-a", d1))
    egal("arbre relu par oras pull, égal à l'octet", (p.returncode, sp.arbre(W / "relue") == sp.arbre(saine)), (0, True))
    c, _, dv1, m, _ = b.publier("v1", saine, "builds/fermetures/essai-v1", V1)
    egal("version 1, couches = tout sauf bom.json", (c, couches(m)), (0, [x for x in noms if x != "bom.json"]))
    print("## PF-3 témoin : nom avec espace")
    c, t, d, m, _ = b.publier("espace", saine, "builds/fermetures/espace", V2, lambda f: (f / "deps/npm/a b.tgz").write_text("x"))
    egal("publication refusée", (c != 0, d), (True, None))
    print("     " + t[-200:])
    print("## PF-5 fermeture avec refus, version 2")
    c, t, d, m, _ = b.publier("refusee", refusee, "builds/fermetures/refusee", V2)
    egal("publiée malgré le refus", c, 0)
    print(f"     refus dans closure.json : {json.loads((refusee / 'closure.json').read_text())['refused']}"[:330])
    print("## PF-6 garde d'une ligne, busybox seul (brouillon, non signé)")
    texte = V2.read_text()
    ancre = '      cd "$f"\n'
    assert texte.count(ancre) == 1
    garde = """      [ ! -e closure.json ] || [ "$(grep -cx ' "refused": \\[\\],' closure.json)" = 1 ] || { echo "fermeture avec refus, non publiée" >&2; exit 1; }\n"""
    g = W / "garde.yaml"
    g.write_text(texte.replace(ancre, ancre + garde))
    print("     " + garde.strip())
    c, t, d, m, _ = b.publier("garde-refus", refusee, "builds/fermetures/garde-refus", g)
    egal("fermeture avec refus", (c, "fermeture avec refus, non publiée" in t), (1, True))
    c, t, d, m, _ = b.publier("garde-saine", saine, "builds/fermetures/garde-saine", g)
    egal("fermeture saine, même digest que sans garde", (c, d), (0, d1))
    print("## PF-7 fermeture sans bom.json (forme deb et rpm)")
    sans = W / "sans-bom"
    shutil.copytree(saine / "deps", sans / "miroir")
    r = [b.publier(f"sans-{i}", sans, f"builds/fermetures/sans-{i}", v) for i, v in ((1, V1), (2, V2), (3, g))]
    egal("codes", [x[0] for x in r], [0, 0, 0])
    egal("versions 1, 2 et brouillon, même digest", len({x[2] for x in r}), 1)
    print("     message de la version 2 : " + r[1][1].replace(str(W), "…")[:260])
finally:
    b.fin()
print(f"## bilan Python : {n} contrôles, {ko} écart(s)")
sys.exit(1 if ko else 0)
