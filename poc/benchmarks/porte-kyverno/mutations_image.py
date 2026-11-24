"""Mutations des règles d'image : chaque garde retirée doit changer le verdict d'au moins un cas, par rapport aux règles non modifiées (dont
les verdicts sont figés par la parité). Seules les politiques dont le texte change sont rejouées. Témoin : sans mutation, aucun changement.
Local. Usage : unshare -rn /usr/bin/python3 -I mutations_image.py <cache>"""
import concurrent.futures, importlib.util, json, pathlib, shutil, subprocess, sys

ICI, C, V = pathlib.Path(__file__).resolve().parent, pathlib.Path(sys.argv[1]), "1.20.0"
M = C / "travail-mutations-image"
shutil.rmtree(M, ignore_errors=True)
(M / "x").mkdir(parents=True)
(M / "bricks").symlink_to(ICI.parents[1] / "bricks")


def charger(nom, d=ICI):
    s = importlib.util.spec_from_file_location(nom, d / f"{nom}.py")
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


k, cal = charger("cas_image"), charger("calibrer")
# (texte, remplacement) ; plusieurs occurrences : la première
MUT = [
    # Forme des énoncés
    (" && e.predicateType != '{V02}'\"", '"'), (' && e.predicate.buildType in {cel(BUILD_TYPES)})"', ' && e.predicate.buildType == 1)"'), (" && e._type in {cel(TYPES)}", ""), ("size(e.subject) > 0 && ", ""), (" && s.name != ''\"", '"'),
    ('f" && has(s.digest) && {digests(\'s.digest\')})"', 'f")"'), ("{BD}.buildType != '' && ", ""), (" && {si_a(BD, 'internalParameters', 'map')}", ""), ("{descripteurs(BD, 'resolvedDependencies')} && ", ""), (" && {descripteurs(RD, 'byproducts')}", ""),
    ("{a(RD + '.builder', 'id', 'string')} && ", ""), ("{descripteurs(RD + '.builder', 'builderDependencies')} && ", ""), (" && {si_a(RD + '.builder', 'version', 'map')}", ""), (" && {si_a(RD + '.metadata', 'invocationId', 'string')}", ""),
    ("{ou(RD + '.metadata', 'invocationId', chr(39) + '-' + chr(39))} != ''", "true"), ("{date(RD + '.metadata.startedOn')}", "true"), ("{date(RD + '.metadata.finishedOn')}", "true"),
    (" && !format.datetime().validate({x}).hasValue()", ""), ("[0-9]{2}:[0-9]{2}:[0-9]{2}Z$", "[0-9]{2}:[0-9]{2}:[0-9]{2}([.][0-9]+)?Z$"), ("&& {d}[k].matches('^[a-f0-9]+$')", ""), ("k in {cel(ALGOS)} && ", ""),
    # Candidats et sélection
    (" && !has({BD}.externalParameters.runSpec.pipelineRef)", ""), (" && !has({BD}.externalParameters.runSpec.pipelineSpec)", ""), ("cel.bind(e, p.enonce, {BD}.buildType == '{TEKTON}' && ", "cel.bind(e, p.enonce, "),
    ("{BD}.buildType == '{TEKTON}' && {a(BD + '.externalParameters', 'runSpec', 'map')}\"", "{BD}.buildType == '{TEKTON}'\""), ("e.predicate.all(k, k in ['buildDefinition', 'runDetails'])", "true"), ("e.subject.all(s, size(s.digest) == 1)", "true"),
    (" && has({RD}.metadata) && has({RD}.metadata.finishedOn)", ""), (" && !has({RD}.metadata.buildFinishedOn)", ""), (" && size(p.taches) == size({BD}.resolvedDependencies.filter(d, {PT}))", ""), ("metadata.finishedOn\"\n              \" <= p.", "metadata.finishedOn\"\n              \" >= p."),
    ("variables.cand.all(q, q.enonce", "variables.cand.exists(q, q.enonce"), ("variables.cand.filter(p, variables.cand.all(", "variables.cand.filter(p, true || variables.cand.all("), (", k.genre == 'task')))\"", ", true)))\""),
    # Forme des tâches
    ("x.all(k, k in ['apiVersion', 'kind', 'metadata', 'spec', 'status'])", "true"), ('" && x.metadata.labels.all(k, type(x.metadata.labels[k]) == string)))"', '"))"'), (" && (!has(x.spec.podTemplate) || {est('x.spec.podTemplate', 'map')})", ""),
    (" && !has(x.spec.taskRef.bundle)", ""), (" && {si_a('x.spec.taskRef', 'name', 'string')}", ""), ("{si_a('x.spec.taskRef', 'kind', 'string')} && ", ""), (" && {si_a('x.spec.taskRef', 'resolver', 'string')}", ""),
    (" && (!(q.name in {TEXTE_PARAM}) || type(q.value) == string)", ""), (" && {unique('x.spec.taskRef.params')}", ""), (" && q.value.matches('{BUNDLE}')", ""), ("x.spec.taskRef.params.exists(q, q.name == 'bundle'", "true || x.spec.taskRef.params.exists(q, q.name == 'bundle'"),
    (" && {unique('x.spec.params')}", ""), (" && {VALEUR}", ""), (" && {unique('x.status.results')}", ""), ('f" && cel.bind(l, x.status.results, {FORME_SORTIES})))"', '"))"'), ("has(r.type) && ", "true && "),
    (" && (!has(x.status.conditions) || (type(x.status.conditions) == list && x.status.conditions.all(c, type(c) == map)))", ""), (" && {si_a('x.status', 'steps', 'list')}", ""),
    ("type(r.value) == string && r.value.trim() != ''\"\n            f\" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nu})", "type(r.value) == string\"\n            f\" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nu})"),
    ("f\" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nu}) + '{d}')\"", '""'), ("f\" && !l.exists(s, s.name != r.name && s.name.endsWith('{u}') && s.name.startsWith(r.name.substring(0, size(r.name) - {nu}) + '{c}')))\"", '")"'),
    ("f\" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nd}) + '{u}'))\"", '")"'), (' size(i.split(\'@\')) == 2 && i.split(\'@\').all(x, x.trim() != \'\'))))"', ' true)))"'), (' && has(r.value.uri) && type(r.value.uri) == string"', '"'),
    # Tâche dérivée
    ("size(f) == 0 ? '<NAMELESS>' : ", ""), ("'tekton.dev/task' in g ? g['tekton.dev/task'] : size(nq)", "size(nq)"), ("size(nq) > 0 ? nq[0] : ", ""), ("q.filter(w, w.name == 'kind')[0].value : 'task'", "'task' : 'task'"), (").lowerAscii()", ")"),
    ("u.lastIndexOf(':') > u.lastIndexOf('/')),", "u.lastIndexOf(':') > 0),"), ("bd ? dg != '' : has(f.resolver)", "has(f.resolver)"), (" && w.value.matches('^[0-9a-f]{40}$')", ""), (": size(f) == 0),", ": false),"),
    ("dyn(bd && ('oci://' + u) in variables.liste && dg in variables.liste['oci://' + u])", "dyn(bd && ('oci://' + u) in variables.liste)"), ("dyn(bd && ('oci://' + u) in variables.liste && dg in variables.liste['oci://' + u])", "dyn(bd && variables.liste.exists(c, dg in variables.liste[c]))"),
    ("dyn(has(x.status.results) ? ", "dyn(true ? "), ("'A_'", "'A_'"),
    (" + l.filter(r, r.name.endsWith('ARTIFACT_URI')).map(r, l.filter(s, s.name == r.name.substring(0, size(r.name) - 12) + 'ARTIFACT_DIGEST')\"\n          \".map(s, r.value.trim() + '@' + s.value.trim()))\"", '"'),
    (" && r.value != '').map(r, r.value.split(',')", ").map(r, r.value.split(',')"), ("\" + {r}.filter(r, r.name.endsWith('ARTIFACT_OUTPUTS')).map(r, r.value.uri.trim() + '@' + r.value.digest.trim())\")", '"")'), ("r.value.trim() + '@' + s.value.trim()))\"\n          \" + l.filter(r, r.name.endsWith('ARTIFACT_URI'))", "r.value + '@' + s.value))\"\n          \" + l.filter(r, r.name.endsWith('ARTIFACT_URI'))"),
    # Désignation d'une tâche, fermetures
    ("(k.nom == '{n}' || (k.bundle", "(false || (k.bundle"), ("|| (k.bundle && k.depot == '\" + REG + \"/tekton/tasks/{n}'))", "|| false)"), (" && k.resultats.exists(r, r.name == 'CHAINS-GIT_URL')).map", ").map"), (".startsWith('oci://')", ".size() > 6"), ("r.value.digest.matches('{DIGEST}')", "true"),
    ("q.enonce.predicateType == '\" + V1 + \"' && ", "true && "), ("cel.bind(e, q.enonce, \" + BD + \".buildType == '\" + TEKTON + \"' && ", "cel.bind(e, q.enonce, true && "), (" && \" + RD + \".builder.id in variables.builders\"", "\""), ("f.depot.matches('^[^/]+/builds/fermetures/') && ", ""),
    ("s.name == f.depot && ", ""), ("'sha256:' + s.digest.sha256 == f.digest", "true"), ("size(c) == 2 && ", ""), ("c.all(k, k.sure && k.genre == 'task')", "c.all(k, k.genre == 'task')"), ("c.all(k, k.sure && k.genre == 'task')", "c.all(k, k.sure)"),
    ("k.nom == 'publier-fermeture' && ", ""), (' + resultat("k", "IMAGE_URL") + " == f.depot && "', ' + "true && "'), (' + resultat("k", "IMAGE_DIGEST") + " == f.digest)"', ' + "true)"'), ("f.git != '' && ", ""), ("k.nom == 'prefetch-gomod' && ", ""),
    (' + resultat("k", "CHAINS-GIT_URL") + " == f.git)"', ' + "true)"'), ("c.exists(k, k.nom == 'prefetch-deb')", "true"), ("(f.forme == 'gomod' ? ", "(f.forme != 'zut' ? "), ("q.taches.all(x, \" + FORME_TACHE + \") && ", ""), ("exists(q, cel.bind(e, q.enonce, {FORME_ENONCE}) && {PREFETCH})", "exists(q, {PREFETCH})"),
    ("has(object.fermetures) && type(object.fermetures) == map && (f.depot + '@' + f.digest) in object.fermetures\"", "(f.depot + '@' + f.digest) in object.fermetures\""), ("(size(variables.fermes) == 0 ? variables.t.filter(k, {CONSTRUCTION}", "(false ? variables.t.filter(k, {CONSTRUCTION}"),
    ("f.prep == '{n}' && f.res == '{r}'", "f.prep == '{n}'"), ("f.prep == '{n}' && f.res == '{r}'", "true"), ('("preparer-deb", "FERMETURE_SOURCES_ARTIFACT_INPUTS", "gomod")', '("preparer-deb", "FERMETURE_SOURCES_ARTIFACT_INPUTS", "deb")'),
    # Règles
    ("[!variables.formeE ? 'enonce'", "true ? [] : [!variables.formeE ? 'enonce'"), ("size(variables.prov) > 0 ? []", "true ? []"), ("size(object.signatures) > 0 ? []", "true ? []"), ('si("size(variables.j) > 0")', 'si("true")'), ("!(y.e.predicate.runDetails.builder.id in variables.builders)", "false"),
    ("filter(k, size(\" + ou(\"k.run.status\", \"steps\", \"[]\") + \") == 0)", "filter(k, \" + \"false)"), ("!y.t.exists(k, size(k.paires) > 0)).map(y, '-')", "false).map(y, '-')"), ("({sans('w')}) == ({sans('s')})", "true"), ("z.lastIndexOf(':') > z.lastIndexOf('/') ? z.substring(0, z.lastIndexOf(':')) : z", "z"),
    ("!s.matches('{REF}') || ", ""), ("w.matches('{REF}') && ", ""), ("size(variables.j) == 0 || size(variables.materiaux) > 0", "true"), ("!d.uri.startsWith('git+')", "false"), ("!d.digest.sha1.matches('^[a-f0-9]{40}$')", "false"), ("'^[a-f0-9]{40}$'", "'^[a-f0-9]{40}'"),
    ('si("size(variables.source) > 0")', 'si("true")'), ('si("size(variables.refs) > 0")', 'si("true")'), ("variables.attendues.exists(x, x in variables.refs) ? []", "true ? []"), ("[u, u.endsWith('.git') ? u.substring(0, size(u) - 4) : u, u + '.git', b, b + '.git']", "[u]"), ("['sha1', 'gitCommit']", "['sha1']"),
    (".exists(v, d.uri.startsWith(v)))", ".exists(v, true))"), ("size(y.t) == 0).map(y, '-')", "false).map(y, '-')"), ("!has(k.run.status.conditions) || cel", "has(k.run.status.conditions) && cel"), ("c.type == 'Succeeded' && has(c.status)", "has(c.status)"), ("size(c) == 0 || c.exists(x, x.status != 'True')", "size(c) == 0"),
    ("size(c) == 0 || c.exists(x, x.status != 'True')", "c.exists(x, x.status != 'True')"), ("variables.t.filter(k, !k.sure).map(k, k.nom)", "[]"), (".filter(d, !(d in variables.sures))", ".filter(d, false)"), ("!p.name.endsWith('_ARTIFACT')", "true"), ("variables.build.filter(k, k.sure).map(k, k.resultats", "variables.build.map(k, k.resultats"),
    (" + ['sha256:' + object.appelant.digest]", ""), ("!y.t.exists(k, k.resultats.exists(r, r.type == 'string' && r.name.endsWith('_ARTIFACT') && r.value == v))", "false"), ("k.bundle && !k.etiquette", "false"), ("variables.t.filter(k, !k.epingle).map(k, k.nom)", "[]"), ('si("size(variables.t) > 0")', 'si("true")'),
    ("variables.t.filter(k, {CONSTRUCTION} && (!has(k.run.spec.podTemplate)", "variables.t.filter(k, false && (!has(k.run.spec.podTemplate)"), (" || k.run.spec.podTemplate.runtimeClassName != 'kata')", ")"), ("f\"variables.t.exists(k, {tache('construire-deb')}) && !variables.t.exists", "f\"false && !variables.t.exists"),
]


def une(politiques, f):
    p = subprocess.run([str(C / f"bin/kyverno-{V}"), "apply", *politiques, "--json", str(f), "--policy-report", "--output-format", "json"], capture_output=True, text=True, timeout=240,
                       env={"PATH": "/usr/bin:/bin", "HOME": str(M), "KUBECONFIG": "/dev/null"})
    try:
        return {x["policy"]: x["result"] for x in json.loads(p.stdout)["results"]}
    except (ValueError, KeyError):
        return {"illisible": "?"}


def preparer(c):
    """Entrée de Kyverno, comme l'enveloppe la construit ; None si elle aurait refusé (contenu illisible, sujet absent)."""
    import base64

    def prov(e, d):
        if not any(isinstance(s, dict) and isinstance(s.get("digest"), dict) and s["digest"].get("sha256") == d for s in (e.get("subject") if isinstance(e, dict) and isinstance(e.get("subject"), list) else [])):
            raise ValueError
        b = e.get("predicate")
        b = b.get("buildDefinition") if isinstance(b, dict) else None
        l = b.get("resolvedDependencies") if isinstance(b, dict) else None
        return {"enonce": e, "taches": [json.loads(base64.b64decode(x["content"], validate=True)) for x in (l if isinstance(l, list) else []) if isinstance(x, dict) and x.get("name") == "pipelineTask" and "content" in x]}
    b = k.entree_brute(c)
    depot, d = b["appelant"]["image"].split("@sha256:")
    try:
        return {"appelant": {"digest": d, "depot": depot, "source": b["appelant"]["source"]}, "horloge": b["horloge"], "signatures": b["signatures"], "provenances": [prov(e, d) for e in b["enonces"]],
                "fermetures": {r: [prov(e, r.split("@sha256:")[1]) for e in l] for r, l in b["fermetures"].items()}}
    except (ValueError, TypeError):
        return None


def generer(d, sortie):
    subprocess.run(["/usr/bin/python3", "-I", str(d / "generer.py"), "regles_image", str(sortie)], check=True, capture_output=True, text=True)
    return {f.name: f.read_text() for f in sortie.glob("*.yaml")}


def main():
    print("#", subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    tous = k.tous(C, cal.enonces)
    ecrits = {n: e for n, c in tous.items() if (":" not in n or n == "reel:f5e6bcb0") and (e := preparer(c)) is not None}
    abimes = {n: e for n, c in tous.items() if n.startswith("seule:") and (e := preparer(c)) is not None}
    (M / "e").mkdir()
    fichiers = {}
    for i, (n, e) in enumerate({**ecrits, **abimes}.items()):
        fichiers[n] = M / f"e/{i}.json"
        fichiers[n].write_text(json.dumps(e))
    d = M / "x/porte-kyverno"
    d.mkdir()
    for f in ("generer.py", "regles_image.py"):
        shutil.copy2(ICI / f, d / f)
    base = generer(d, M / "base")
    ref = {}
    with concurrent.futures.ThreadPoolExecutor(8) as ex:
        tout = [str(M / "base" / f) for f in base]
        for n, r in zip(ecrits, ex.map(lambda n: une(tout, fichiers[n]), ecrits)):
            ref[n] = r
        for n, r in zip(abimes, ex.map(lambda n: une([str(M / "base/image-forme.yaml")], fichiers[n]), abimes)):
            ref[n] = r
        print(f"référence : {len(ecrits)} cas écrits × {len(base)} politiques, {len(abimes)} abîmés × image.forme", flush=True)

        def differe(noms, chemins):
            for i in range(0, len(noms), 64):
                for n, r in zip(noms[i:i + 64], ex.map(lambda n: une(chemins, fichiers[n]), noms[i:i + 64])):
                    if any(ref[n].get(p) != x for p, x in r.items()) or len(r) != len(chemins):
                        return n
            return None

        assert differe(list(ecrits)[:64], tout) is None, "témoin : les règles non modifiées diffèrent d'elles-mêmes"
        vues = nulles = 0
        src = (ICI / "regles_image.py").read_text()
        for a, b in MUT:
            if a == b:
                continue
            if a not in src:
                print(f"NULLE motif absent : {a[:110]!r}", flush=True)
                nulles += 1
                continue
            (d / "regles_image.py").write_text(src.replace(a, b, 1))
            try:
                p = generer(d, M / "mut")
            except subprocess.CalledProcessError as x:
                print(f"NULLE ne génère pas : {a[:90]!r} {x.stderr[-120:]!r}", flush=True)
                nulles += 1
                continue
            ch = [f for f in base if p.get(f) != base[f]]
            if not ch:
                print(f"NULLE sans effet sur les politiques : {a[:110]!r}", flush=True)
                nulles += 1
                continue
            n = None
            if "image-forme.yaml" in ch:
                n = differe(list(ecrits), [str(M / "mut/image-forme.yaml")]) or differe(list(abimes), [str(M / "mut/image-forme.yaml")])
            n = n or differe(list(ecrits), [str(M / "mut" / f) for f in ch])
            if n:
                vues += 1
                print(f"vue   {a[:80]!r} par {n}", flush=True)
            else:
                print(f"SURVIT {a[:130]!r} -> {b[:70]!r}", flush=True)
    print(f"BILAN règles d'image : {vues} vues sur {sum(1 for a, b in MUT if a != b)}, {nulles} nulles")


main()
