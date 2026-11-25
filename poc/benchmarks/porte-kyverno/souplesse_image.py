"""Souplesse sur plusieurs paquets : réglages de l'enveloppe face à ec validate input, sur les règles d'image (bibliothèque et porte.rego).
Une entrée en violation sur plusieurs paquets, include et exclude croisés : collections, paquets, règles, termes. Codes comparés : ceux
que les deux jugent. Local, espace réseau vide. Usage : unshare -rn /usr/bin/python3 -I souplesse_image.py <cache> [detail]"""
import importlib.util, itertools, json, pathlib, re, shutil, subprocess, sys

ICI, C = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1])
t = C / "travail-souplesse-image"
shutil.rmtree(t, ignore_errors=True)
t.mkdir()


def charger(nom):
    s = importlib.util.spec_from_file_location(nom, ICI / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


k, g, cal, R = charger("cas_image"), charger("generer"), charger("calibrer"), charger("regles_image")
PAQUETS = ["attestation_type", "slsa_build_build_service", "slsa_build_scripted_build", "slsa_provenance_available", "slsa_source_correlated", "slsa_source_version_controlled", "tasks", "trusted_task"]
ok = ko = 0


def compte(bon, texte):
    global ok, ko
    ok, ko = ok + bon, ko + (not bon)
    if not bon or "detail" in sys.argv:
        print("OK  " if bon else "KO  ", texte)


# 1. Collections : celles des annotations de la bibliothèque, restreintes aux codes portés
lues = {}
for p in PAQUETS:
    for b in re.findall(r"# METADATA\n((?:#.*\n)+)", (cal.BIBLIO / f"release/{p}/{p}.rego").read_text()):
        if m := re.search(r"#   short_name: (\S+)", b):
            c = re.search(r"#   collections:\n((?:#   - \S+\n)+)", b)
            for x in re.findall(r"- (\S+)", c[1]) if c else []:
                lues.setdefault(x, set()).add(f"{p}.{m[1]}")
for c, l in sorted(lues.items()):
    portes = l & set(R.REGLES)
    compte(portes == set(R.COLLECTIONS.get(c, [])), f"collection @{c} : {len(portes)} codes portés, {len(l - portes)} non portés ({sorted(l - portes - set(R.SANS_OBJET))})")

# 2. include et exclude
g.generer("regles_image", t / "politiques")
j = t / "politiques/codes.json"
j.write_text(json.dumps({n: {**x, "intouchable": False, "prealable": ""} for n, x in json.loads(j.read_text()).items()}))   # sémantique seule, sans la garde
d = t / "regles"
d.mkdir()
shutil.copytree(cal.BIBLIO / "lib", d / "lib")
shutil.copytree(cal.BIBLIO / "release/lib", d / "release-lib")
for p in PAQUETS:
    shutil.copytree(cal.BIBLIO / "release" / p, d / p)
for f in d.rglob("*_test.rego"):
    f.unlink()
shutil.copy(cal.BRIQUE / "porte.rego", d / "porte.rego")
# Hors réseau, ec réessaie chaque appel (48 s par jugement) : les deux fonctions simulées par l'oracle le sont ici dans la copie des règles.
SIMULES = {"ec.oci.image_manifests(lib.pipelinerun_bundle_refs)": "{}", "ec.sigstore.verify_attestation(ref, sigstore.opts)": '{"success": false, "errors": [ref, sigstore.opts.public_key], "attestations": []}'}
vus = 0
for f in d.rglob("*.rego"):
    x = f.read_text()
    for a, b in SIMULES.items():
        vus += x.count(a)
        x = x.replace(a, b)
    f.write_text(x)
assert vus == 4, f"{vus} appels simulés"
(t / "donnees").mkdir()
shutil.copy(cal.BRIQUE / "taches.yml", t / "donnees/taches.yml")
CAS = k.cas([k.modifie(k.prov([k.preparer(), k.construire(kata=False), k.publier(), k.modifie(k.intruse(), lambda x: x["status"]["conditions"][0].__setitem__("status", "False"))]),
                       lambda e: e["predicate"]["runDetails"]["builder"].__setitem__("id", "https://tekton.dev/chains/v2"))],
            source={"git": {"url": k.GIT, "revision": "d" * 40}}, signatures=0, fermetures={})
f, fe, pol, rg = t / "brut.json", t / "ec.json", t / "politique.json", t / "reglages.json"
f.write_text(json.dumps(k.entree_brute(CAS)))
fe.write_text(json.dumps({a: b for a, b in k.entree_oracle(CAS).items() if a != "fermetures"}))
CODES = set(R.REGLES)


def ec(inc, exc):
    src = {"name": "s", "policy": [str(d)], "data": [str(t / "donnees")], "ruleData": {"allowed_builder_ids": R.BUILDERS}, "config": ({"include": inc} if inc else {}) | ({"exclude": exc} if exc else {})}
    pol.write_text(json.dumps({"sources": [src]}))
    r = subprocess.run([str(C / "bin/ec"), "validate", "input", "--file", str(fe), "--policy", str(pol), "--info", "--output", "json"], capture_output=True, text=True, timeout=180,
                       env={"PATH": "/usr/bin:/bin", "HOME": str(t), "TMPDIR": str(t)})
    try:
        x = json.loads(r.stdout)["filepaths"][0]
        l = lambda q: {(v["metadata"]["code"], v["metadata"].get("term", "")) for v in x.get(q) or [] if v.get("metadata", {}).get("code") in CODES}   # sans code : « Include criterion … »
        return l("violations"), l("warnings")
    except (ValueError, KeyError, IndexError):
        return f"ILLISIBLE {(r.stdout + r.stderr).strip()[-300:]}"


def porte(inc, exc):
    m = lambda l: [{"valeur": x, "motif": "essai"} for x in l]
    rg.write_text(json.dumps(({"inclure": m(inc)} if inc else {}) | ({"exclure": m(exc)} if exc else {})))
    r = subprocess.run([str(C / "bin/porte"), "juger", "-kyverno", str(C / "bin/kyverno-1.20.0"), "-politiques", str(t / "politiques"), "-brut", str(f), "-reglages", str(rg)], capture_output=True, text=True,
                       timeout=180, env={"PATH": "/usr/bin:/bin", "HOME": str(t), "TMPDIR": str(t)})
    v = json.loads(r.stdout)
    if v["verdict"] == "panne":
        return f"PANNE {v['motif']}"
    return tuple({(x["code"], x.get("terme", "")) for x in v[q]} for q in ("violations", "avertissements"))


AVEC_TERME = {"slsa_source_correlated.expected_source_code_reference", "tasks.successful_pipeline_tasks", "trusted_task.trusted", "trusted_task.tagged", "trusted_task.pinned"}


def norme(l):
    """Termes comparés pour les codes dont la bibliothèque en rend un ; sinon le code seul."""
    return {(c, x if c in AVEC_TERME else "") for c, x in l}


INC = [[], ["@slsa3"], ["@slsa3", "trusted_task", "porte"], ["@minimal"], ["@redhat_rpms", "porte"], ["trusted_task"], ["trusted_task.trusted"], ["tasks.*", "porte.construction_kata"], ["*"]]
EXC = [[], ["porte"], ["trusted_task"], ["trusted_task.trusted"], ["trusted_task.trusted:intruse"], ["trusted_task:intruse"], ["@slsa3"], ["@minimal"], ["tasks.successful_pipeline_tasks:intruse"], ["tasks.successful_pipeline_tasks:autre"],
       ["slsa_source_correlated.*"], ["slsa_build_build_service.slsa_builder_id_accepted", "porte.construction_kata"], ["*"]]
o, p = ec([], []), porte([], [])
print("# témoin sans réglage | ec", sorted(norme(o[0])) if not isinstance(o, str) else o, "|", len(o[1]), "avertissements | porte", sorted(norme(p[0])), "|", len(p[1]), "avertissements")
n0, stricts = ok, 0
for i, e in itertools.product(INC, EXC):
    o, p = ec(i, e), porte(i, e)
    if isinstance(p, str) and not isinstance(o, str) and o == (set(), set()) and "aucune règle jugée" in p:
        stricts += 1   # plus strict, classé : ec réussit (une règle non portée passe, ou tous les constats sont exclus par leur terme), l'enveloppe échoue
        print("STRICT", f"include {i}, exclude {e}")
        continue
    if isinstance(o, str) or isinstance(p, str):
        bon = isinstance(o, str) and isinstance(p, str) and "no successes, warnings, or failures" in o and "aucune règle jugée" in p
    else:
        bon = all(norme(x) == norme(y) for x, y in zip(o, p))
    compte(bon, f"include {i}, exclude {e}\n      ec    {o if isinstance(o, str) else [sorted(norme(x)) for x in o]}\n      porte {p if isinstance(p, str) else [sorted(norme(x)) for x in p]}")
print(f"include/exclude : {ok - n0} identiques sur {len(INC) * len(EXC)}, {stricts} plus strictes")
print("BILAN|identiques", ok, "|écarts", ko)
sys.exit(ko > 0)
