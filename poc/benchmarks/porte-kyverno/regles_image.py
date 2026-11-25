"""Jugement des images en CEL : portage des règles de Conforma incluses par politique/porte/policy.yaml (@slsa3, trusted_task) et de
porte.rego. Tableau des 36 codes et conception : README, jalon 2.

Entrée écrite par l'enveloppe, après vérification des signatures par cosign :
  appelant {digest, depot, source}   horloge   signatures [texte]   provenances [{enonce, taches}]   fermetures {référence: [{enonce, taches}]}
« taches » : contenus décodés des entrées pipelineTask, dans l'ordre. « Forme d'abord » : si image.forme refuse, les autres rendent [].
"""
import json, pathlib, re

BRIQUE = pathlib.Path(__file__).resolve().parents[2] / "bricks/08-trust-plane/politique/porte"
V1, V02 = "https://slsa.dev/provenance/v1", "https://slsa.dev/provenance/v0.2"
TEKTON = "https://tekton.dev/chains/v2/slsa-tekton"
REG = "sc-stockage.poc.test:5000"


def cel(v):
    t = json.dumps(v, ensure_ascii=True)
    assert "'" not in t and "\\" not in t, "donnée à caractère spécial"
    return t.replace('"', "'")


def lire_taches():
    """Liste revue : dépôt du bundle -> digests. Tout autre champ que ref, une étiquette ou un digest illisible : refus de générer."""
    d, cle = {}, None
    for n, l in enumerate((BRIQUE / "taches.yml").read_text().splitlines(), 1):
        if not l.strip() or l.lstrip().startswith("#") or l == "trusted_tasks:":
            continue
        if m := re.fullmatch(r"  (oci://[a-z0-9.-]+(?::[0-9]+)?(?:/[a-z0-9._-]+)+):", l):
            cle = m[1]
            assert cle not in d, f"taches.yml:{n} : dépôt en double"
            d[cle] = []
        elif (m := re.fullmatch(r"    - ref: (sha256:[0-9a-f]{64})", l)) and cle:
            d[cle].append(m[1])
        else:
            raise SystemExit(f"taches.yml:{n} : ligne non prévue : {l[:80]!r}")
    assert d and all(d.values()), "liste revue vide"
    return d


def lire_builders():
    t = (BRIQUE / "policy.yaml").read_text()
    m = re.search(r"^      allowed_builder_ids:\n((?:        - \S+\n)+)", t, re.M)
    assert m, "allowed_builder_ids illisible"
    return re.findall(r"- (\S+)", m[1])


TACHES, BUILDERS = lire_taches(), lire_builders()
BUILD_TYPES = ["tekton.dev/v1/PipelineRun", "tekton.dev/v1beta1/PipelineRun", "https://tekton.dev/attestations/chains/pipelinerun@v2",
               "https://tekton.dev/chains/v2/slsa", TEKTON]
TYPES = ["https://in-toto.io/Statement/v0.1", "https://in-toto.io/Statement/v1"]
VCS = ["git+", "hg+", "bzr+", "svn+"]
ALGOS = ["sha256", "sha224", "sha384", "sha512", "sha512_224", "sha512_256", "sha3_224", "sha3_256", "sha3_384", "sha3_512", "shake128", "shake256",
         "blake2b", "blake2s", "ripemd160", "sm3", "gost", "sha1", "md5", "gitCommit"]
DATE = r"^20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$"   # sans fraction : ordre du texte = ordre des dates
DIGEST, SHA256 = "^sha256:[0-9a-f]{64}$", "sha256:[0-9a-f]{64}"
BUNDLE = r"^[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._-]+)+(:[A-Za-z0-9_.-]+)?(@sha256:[0-9a-f]{64})?$"
REF = r"^[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._-]+)+(:[A-Za-z0-9_.-]+)?@sha256:[0-9a-f]{64}$"
OCI_TA = "oci:.*@sha256:[0-9a-f]{64}"

# ---- aides : textes CEL ----


def est(x, t):
    return f"type({x}) == {t}"


def a(x, c, t=None):
    """x (déjà un objet) a le champ c, du type t."""
    return f"(has({x}.{c})" + (f" && type({x}.{c}) == {t})" if t else ")")


def si_a(x, c, t):
    """x n'a pas le champ c, ou il est du type t."""
    return f"(!has({x}.{c}) || type({x}.{c}) == {t})"


def ou(x, c, defaut):
    return f"(has({x}.{c}) ? {x}.{c} : {defaut})"


def digests(d):
    return f"({est(d, 'map')} && {d}.all(k, k in {cel(ALGOS)} && type({d}[k]) == string && {d}[k].matches('^[a-f0-9]+$')))"


def descripteur(r):
    return (f"({est(r, 'map')} && " + " && ".join(si_a(r, c, "string") for c in ("uri", "name", "downloadLocation", "mediaType", "content"))
            + f" && {si_a(r, 'annotations', 'map')} && (!has({r}.digest) || {digests(r + '.digest')}))")


def descripteurs(x, c):
    return f"(!has({x}.{c}) || (type({x}.{c}) == list && {x}.{c}.all(r, {descripteur('r')})))"


def date(x):
    return f"(type({x}) == string && {x}.matches('{DATE}') && !format.datetime().validate({x}).hasValue())"


def unique(l):
    return f"{l}.all(n1, {l}.exists_one(n2, n2.name == n1.name))"


# Plus étroit que « URI absolue » (schéma de ec) : aucun lecteur d'URI à imiter
URI_BUILDER = "^https://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~@/-]*)?$"
BD, RD = "e.predicate.buildDefinition", "e.predicate.runDetails"
# Schéma des provenances v1 de ec, et : v0.2 refusée, pas de predicate.buildType admis par Conforma hors d'une v1.
FORME_ENONCE = (f"({est('e', 'map')} && {a('e', 'predicateType', 'string')} && e.predicateType != '{V02}'"
                f" && !(has(e.predicate) && type(e.predicate) == map && has(e.predicate.buildType) && e.predicate.buildType in {cel(BUILD_TYPES)})"
                f" && (e.predicateType != '{V1}' || ("
                f"{a('e', '_type', 'string')} && e._type in {cel(TYPES)}"
                f" && {a('e', 'subject', 'list')} && size(e.subject) > 0 && e.subject.all(s, {est('s', 'map')} && {a('s', 'name', 'string')} && s.name != ''"
                f" && has(s.digest) && {digests('s.digest')})"
                f" && {a('e', 'predicate', 'map')} && {a('e.predicate', 'buildDefinition', 'map')} && {a('e.predicate', 'runDetails', 'map')}"
                f" && {a(BD, 'buildType', 'string')} && {BD}.buildType != '' && {a(BD, 'externalParameters', 'map')} && {si_a(BD, 'internalParameters', 'map')}"
                f" && {descripteurs(BD, 'resolvedDependencies')} && {descripteurs(RD, 'byproducts')}"
                f" && {a(RD, 'builder', 'map')} && {a(RD + '.builder', 'id', 'string')} && {RD}.builder.id.matches('{URI_BUILDER}') && {descripteurs(RD + '.builder', 'builderDependencies')} && {si_a(RD + '.builder', 'version', 'map')}"
                f" && (!has({RD}.metadata) || ({est(RD + '.metadata', 'map')} && {si_a(RD + '.metadata', 'invocationId', 'string')}"
                f" && {ou(RD + '.metadata', 'invocationId', chr(39) + '-' + chr(39))} != ''"
                f" && (!has({RD}.metadata.startedOn) || {date(RD + '.metadata.startedOn')}) && (!has({RD}.metadata.finishedOn) || {date(RD + '.metadata.finishedOn')})))"
                ")))")
# Candidat : provenance de PipelineRun (pipelinerun_slsa_provenance_v1 et _is_pipelinerun_v1 de la bibliothèque)
CANDIDAT = (f"(e.predicateType == '{V1}' && {BD}.buildType in {cel(BUILD_TYPES)} && !({a(BD + '.externalParameters', 'runSpec', 'map')}"
            f" && !has({BD}.externalParameters.runSpec.pipelineRef) && !has({BD}.externalParameters.runSpec.pipelineSpec)))")
PT = "has(d.name) && d.name == 'pipelineTask' && has(d.content)"
# Forme d'une provenance à juger (p) : seul format émis par la plateforme, et ce que la bibliothèque lirait ailleurs est absent
FORME_CANDIDAT = (f"(cel.bind(e, p.enonce, {BD}.buildType == '{TEKTON}' && {a(BD + '.externalParameters', 'runSpec', 'map')}"
                  f" && e.predicate.all(k, k in ['buildDefinition', 'runDetails']) && e.subject.all(s, size(s.digest) == 1)"
                  f" && has({BD}.resolvedDependencies) && has({RD}.metadata) && has({RD}.metadata.finishedOn) && !has({RD}.metadata.buildFinishedOn)"
                  f" && {est('p.taches', 'list')} && size(p.taches) == size({BD}.resolvedDependencies.filter(d, {PT}))))")
TEXTE_PARAM = "['bundle', 'name', 'kind', 'revision', 'url', 'pathInRepo']"
VALEUR = "((r.type == 'string' && type(r.value) == string) || (r.type == 'array' && type(r.value) == list) || (r.type == 'object' && type(r.value) == map))"


def paire(u, d, c):
    """Résultats …u et …d : textes non vides, appariés par préfixe, sans préfixe ambigu (la bibliothèque apparie par rang après tri)."""
    nu, nd = len(u), len(d)
    return (f"l.filter(r, r.name.endsWith('{u}')).all(r, type(r.value) == string && r.value.trim() != ''"
            f" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nu}) + '{d}')"
            f" && !l.exists(s, s.name != r.name && s.name.endsWith('{u}') && s.name.startsWith(r.name.substring(0, size(r.name) - {nu}) + '{c}')))"
            f" && l.filter(r, r.name.endsWith('{d}')).all(r, type(r.value) == string && r.value.trim() != ''"
            f" && l.exists(s, s.name == r.name.substring(0, size(r.name) - {nd}) + '{u}'))")


FORME_SORTIES = (paire("IMAGE_URL", "IMAGE_DIGEST", "I") + " && " + paire("ARTIFACT_URI", "ARTIFACT_DIGEST", "A")
                 + " && l.filter(r, r.name.endsWith('IMAGES')).all(r, type(r.value) == string && (r.value == '' || r.value.split(',').all(i,"
                   " size(i.split('@')) == 2 && i.split('@').all(x, x.trim() != ''))))"
                   " && l.filter(r, r.name.endsWith('ARTIFACT_OUTPUTS')).all(r, type(r.value) == map && has(r.value.uri) && type(r.value.uri) == string"
                   " && r.value.uri.trim() != '' && has(r.value.digest) && type(r.value.digest) == string && r.value.digest.trim() != '')")
FORME_TACHE = (f"({est('x', 'map')} && x.all(k, k in ['apiVersion', 'kind', 'metadata', 'spec', 'status'])"
               f" && {a('x', 'metadata', 'map')} && {si_a('x.metadata', 'name', 'string')} && (!has(x.metadata.labels) || ({est('x.metadata.labels', 'map')}"
               " && x.metadata.labels.all(k, type(x.metadata.labels[k]) == string)))"
               f" && {a('x', 'spec', 'map')} && (!has(x.spec.podTemplate) || {est('x.spec.podTemplate', 'map')})"
               # Référence de la tâche
               f" && (!has(x.spec.taskRef) || ({est('x.spec.taskRef', 'map')} && !has(x.spec.taskRef.bundle) && {si_a('x.spec.taskRef', 'name', 'string')}"
               f" && {si_a('x.spec.taskRef', 'kind', 'string')} && {si_a('x.spec.taskRef', 'resolver', 'string')}"
               " && (!has(x.spec.taskRef.params) || (type(x.spec.taskRef.params) == list && x.spec.taskRef.params.all(q, type(q) == map && has(q.name)"
               f" && type(q.name) == string && has(q.value) && (!(q.name in {TEXTE_PARAM}) || type(q.value) == string)) && {unique('x.spec.taskRef.params')}))"
               " && (!has(x.spec.taskRef.resolver) || x.spec.taskRef.resolver != 'bundles' || (has(x.spec.taskRef.params)"
               f" && x.spec.taskRef.params.exists(q, q.name == 'bundle' && q.value.matches('{BUNDLE}'))))))"
               # Paramètres et résultats
               f" && (!has(x.spec.params) || (type(x.spec.params) == list && x.spec.params.all(q, type(q) == map && has(q.name) && type(q.name) == string"
               f" && has(q.value)) && {unique('x.spec.params')}))"
               f" && {a('x', 'status', 'map')} && (!has(x.status.results) || (type(x.status.results) == list && x.status.results.all(r, type(r) == map"
               f" && has(r.name) && type(r.name) == string && has(r.type) && has(r.value) && {VALEUR}) && {unique('x.status.results')}"
               f" && cel.bind(l, x.status.results, {FORME_SORTIES})))"
               " && (!has(x.status.conditions) || (type(x.status.conditions) == list && x.status.conditions.all(c, type(c) == map)))"
               f" && {si_a('x.status', 'steps', 'list')})")
PAIRES = ("cel.bind(l, {r}.filter(v, type(v.value) == string), (l.filter(r, r.name.endsWith('IMAGE_URL')).map(r, l.filter(s, s.name == r.name.substring(0, size(r.name) - 9)"
          " + 'IMAGE_DIGEST').map(s, r.value.trim() + '@' + s.value.trim()))"
          " + l.filter(r, r.name.endsWith('ARTIFACT_URI')).map(r, l.filter(s, s.name == r.name.substring(0, size(r.name) - 12) + 'ARTIFACT_DIGEST')"
          ".map(s, r.value.trim() + '@' + s.value.trim()))"
          " + l.filter(r, r.name.endsWith('IMAGES') && r.value != '').map(r, r.value.split(',').map(i, i.split('@')[0].trim() + '@' + i.split('@')[1].trim()))).flatten())"
          " + {r}.filter(r, r.name.endsWith('ARTIFACT_OUTPUTS')).map(r, r.value.uri.trim() + '@' + r.value.digest.trim())")
# Tâche dérivée (tekton.task_ref, task_params, task_result…) d'un TaskRun bien formé
DERIVER = ("cel.bind(f, " + ou("x.spec", "taskRef", "{}") + ", cel.bind(q, " + ou("f", "params", "[]") + ", cel.bind(g, " + ou("x.metadata", "labels", "{}")
           + ", cel.bind(bd, has(f.resolver) && f.resolver == 'bundles'"
             ", cel.bind(b, bd ? q.filter(w, w.name == 'bundle')[0].value : '', cel.bind(u, b.split('@')[0], cel.bind(dg, size(b.split('@')) == 2 ? b.split('@')[1] : ''"
             ", cel.bind(nq, q.filter(w, w.name == 'name' && w.value != '').map(w, w.value), cel.bind(rs, " + ou("x.status", "results", "[]") + ", {"
             "'run': dyn(x), 'pt': dyn('tekton.dev/pipelineTask' in g ? g['tekton.dev/pipelineTask'] : '?'),"
             " 'nom': dyn(size(f) == 0 ? '<NAMELESS>' : 'tekton.dev/task' in g ? g['tekton.dev/task'] : size(nq) > 0 ? nq[0] : has(f.name) ? f.name : '<NAMELESS>'),"
             " 'genre': dyn((bd ? (q.exists(w, w.name == 'kind') ? q.filter(w, w.name == 'kind')[0].value : 'task') : " + ou("f", "kind", "'task'") + ").lowerAscii()),"
             " 'bundle': dyn(bd), 'depot': dyn(u), 'etiquette': dyn(u.lastIndexOf(':') > u.lastIndexOf('/')),"
             " 'epingle': dyn(bd ? dg != '' : has(f.resolver) && f.resolver == 'git' ? q.exists(w, w.name == 'revision' && w.value.matches('^[0-9a-f]{40}$')) : size(f) == 0),"
             " 'sure': dyn(bd && ('oci://' + u) in variables.liste && dg in variables.liste['oci://' + u]),"
             " 'resultats': dyn(rs), 'params': dyn(has(x.status.results) ? " + ou("x.spec", "params", "[]") + " : []),"
             " 'paires': dyn(" + PAIRES.replace("{r}", "rs") + ")})))))))))")
TACHE = "(k.nom == '{n}' || (k.bundle && k.depot == '" + REG + "/tekton/tasks/{n}'))"


def tache(n):
    return TACHE.replace("{n}", n)


def resultat(k, n):
    """Valeur texte du résultat n, ou '' s'il manque ou n'est pas un texte."""
    return f"({k}.resultats.exists(r, r.name == '{n}' && type(r.value) == string) ? {k}.resultats.filter(r, r.name == '{n}')[0].value : '')"


ATTENDUES = [("preparer-entrees", "FERMETURE_ARTIFACT_INPUTS", "gomod"), ("preparer-deb", "FERMETURE_DEB_ARTIFACT_INPUTS", "deb"),
             ("preparer-deb", "FERMETURE_SOURCES_ARTIFACT_INPUTS", "gomod")]
CONSTRUCTION = f"({tache('construire-image')} || {tache('construire-deb')})"
# Fermetures lues : {ref, depot, digest, git, forme, préparation, résultat} ; CHAINS-GIT_URL exigé, comme dans porte.rego
FERMETURES = "(" + " + ".join(
    f"variables.t.filter(k, {tache(n)} && k.resultats.exists(r, r.name == 'CHAINS-GIT_URL')).map(k, k.resultats.filter(r, r.name == '{r}' && type(r.value) == map"
    f" && has(r.value.uri) && type(r.value.uri) == string && r.value.uri.startsWith('oci://') && has(r.value.digest) && type(r.value.digest) == string"
    f" && r.value.digest.matches('{DIGEST}')).map(r, {{'depot': dyn(r.value.uri.substring(6)), 'digest': dyn(r.value.digest), 'git': dyn({resultat('k', 'CHAINS-GIT_URL')}),"
    f" 'forme': dyn('{f}'), 'prep': dyn('{n}'), 'res': dyn('{r}')}}))" for n, r, f in ATTENDUES) + ").flatten()"
PREFETCH = ("(q.enonce.predicateType == '" + V1 + "' && cel.bind(e, q.enonce, " + BD + ".buildType == '" + TEKTON + "' && " + RD + ".builder.id in variables.builders"
            " && f.depot.matches('^[^/]+/builds/fermetures/') && e.subject.exists(s, s.name == f.depot && has(s.digest.sha256) && 'sha256:' + s.digest.sha256 == f.digest))"
            " && q.taches.all(x, " + FORME_TACHE + ") && cel.bind(c, q.taches.map(x, " + DERIVER + "), size(c) == 2 && c.all(k, k.sure && k.genre == 'task')"
            " && c.exists(k, k.nom == 'publier-fermeture' && " + resultat("k", "IMAGE_URL") + " == f.depot && " + resultat("k", "IMAGE_DIGEST") + " == f.digest)"
            " && (f.forme == 'gomod' ? f.git != '' && c.exists(k, k.nom == 'prefetch-gomod' && " + resultat("k", "CHAINS-GIT_URL") + " == f.git)"
            " : f.forme == 'deb' && c.exists(k, k.nom == 'prefetch-deb'))))")

VARIABLES = [
    ("liste", cel(TACHES)),
    ("builders", cel(BUILDERS)),
    ("prov", "has(object.provenances) && type(object.provenances) == list ? object.provenances : []"),
    ("formeE", f"variables.prov.all(p, type(p) == map && has(p.enonce) && has(p.taches) && cel.bind(e, p.enonce, {FORME_ENONCE}))"),
    ("cand", f"variables.formeE ? variables.prov.filter(p, cel.bind(e, p.enonce, {CANDIDAT})) : []"),
    ("formeC", f"variables.formeE && variables.cand.all(p, {FORME_CANDIDAT})"),
    ("juges", "!variables.formeC ? [] : variables.cand.filter(p, variables.cand.all(q, q.enonce.predicate.runDetails.metadata.finishedOn"
              " <= p.enonce.predicate.runDetails.metadata.finishedOn))"),
    ("ok", f"variables.formeC && variables.juges.all(p, p.taches.all(x, {FORME_TACHE} && cel.bind(k, {DERIVER}, k.genre == 'task')))"),
    ("j", f"!variables.ok ? [] : variables.juges.map(p, {{'e': dyn(p.enonce), 't': dyn(p.taches.map(x, {DERIVER}))}})"),
    ("t", "variables.j.map(y, y.t).flatten()"),
    ("build", "variables.t.filter(k, size(k.paires) > 0)"),
    ("materiaux", "variables.j.map(y, y.e.predicate.buildDefinition.resolvedDependencies.filter(d, has(d.uri) && has(d.digest) && has(d.digest.sha1))).flatten()"),
    ("refs", f"!variables.ok ? [] : variables.prov.filter(p, p.enonce.predicateType == '{V1}' && has(p.enonce.predicate.buildDefinition.resolvedDependencies))"
             f".map(p, p.enonce.predicate.buildDefinition.resolvedDependencies.filter(d, has(d.uri) && has(d.digest) && {cel(VCS)}.exists(v, d.uri.startsWith(v)))"
             ".map(d, d.digest.map(h, d.uri + '@' + h + ':' + d.digest[h])).flatten()).flatten()"),
    ("source", "has(object.appelant) && type(object.appelant) == map && has(object.appelant.source) && type(object.appelant.source) == map"
               " && has(object.appelant.source.git) ? object.appelant.source.git : {}"),
    ("attendues", "size(variables.source) == 0 ? [] : cel.bind(u, 'git+' + variables.source.url, cel.bind(b, u.endsWith('/') ? u.substring(0, size(u) - 1) : u,"
                  " [u, u.endsWith('.git') ? u.substring(0, size(u) - 4) : u, u + '.git', b, b + '.git'])"
                  ".map(x, ['sha1', 'gitCommit'].map(h, x + '@' + h + ':' + variables.source.revision)).flatten())"),
    ("sures", "variables.build.filter(k, k.sure).map(k, k.resultats.map(r, (type(r.value) == string ? [r.value] : type(r.value) == list ? r.value"
              f" : r.value.map(c, r.value[c])).filter(v, type(v) == string).map(v, v.findAll('{SHA256}')).flatten()).flatten()).flatten()"
              " + ['sha256:' + object.appelant.digest]"),
    ("fermes", f"{FERMETURES}"),
]


def sans(x):
    """Référence sans étiquette : dépôt@digest."""
    return (f"cel.bind(z, {x}.split('@')[0], z.lastIndexOf(':') > z.lastIndexOf('/') ? z.substring(0, z.lastIndexOf(':')) : z) + '@' + {x}.split('@')[1]")


def ok(x):
    return f"(!variables.ok ? [] : {x})"


def si(condition, terme="'-'"):
    return f"(!variables.ok || ({condition}) ? [] : [{terme}])"


INTOUCHABLE = {"intouchable": True}
REGLES = {
    "image.forme": ("(variables.ok ? [] : [!variables.formeE ? 'enonce' : !variables.formeC ? 'provenance' : 'tache'])", INTOUCHABLE),
    "builtin.attestation.signature_check": ("(size(variables.prov) > 0 ? [] : ['-'])", INTOUCHABLE),
    "porte.image_signature": ("(has(object.signatures) && type(object.signatures) == list && size(object.signatures) > 0 ? [] : ['-'])", INTOUCHABLE),
    "attestation_type.known_attestation_type": (ok(f"variables.j.filter(y, !(y.e._type in {cel(TYPES)})).map(y, y.e._type)"), {}),
    "attestation_type.pipelinerun_attestation_found": (si("size(variables.j) > 0"), INTOUCHABLE),
    "slsa_provenance_available.attestation_predicate_type_accepted": (ok(f"variables.j.filter(y, !(y.e.predicateType in {cel([V02, V1])})).map(y, y.e.predicateType)"), {}),
    "slsa_build_build_service.slsa_builder_id_found": (ok("variables.j.filter(y, !has(y.e.predicate.runDetails.builder.id)).map(y, '-')"), {}),
    "slsa_build_build_service.slsa_builder_id_accepted": (ok("variables.j.filter(y, !(y.e.predicate.runDetails.builder.id in variables.builders)).map(y, y.e.predicate.runDetails.builder.id)"), {}),
    "slsa_build_scripted_build.build_script_used": (ok("variables.build.filter(k, size(" + ou("k.run.status", "steps", "[]") + ") == 0).map(k, k.pt)"), {}),
    "slsa_build_scripted_build.build_task_image_results_found": (ok("variables.j.filter(y, !y.t.exists(k, size(k.paires) > 0)).map(y, '-')"), {}),
    "slsa_build_scripted_build.subject_build_task_matches": (ok(
        "variables.j.filter(y, y.t.exists(k, size(k.paires) > 0)).map(y, y.e.subject.map(s, s.digest.map(h, s.name + '@' + h + ':' + s.digest[h])).flatten()"
        f".filter(s, !s.matches('{REF}') || !y.t.exists(k, k.paires.exists(w, w.matches('{REF}') && ({sans('w')}) == ({sans('s')}))))).flatten()"), {}),
    "slsa_source_version_controlled.materials_format_okay": (si("size(variables.j) == 0 || size(variables.materiaux) > 0"), {}),
    "slsa_source_version_controlled.materials_uri_is_git_repo": (ok("variables.materiaux.filter(d, !d.uri.startsWith('git+')).map(d, d.uri)"), {}),
    "slsa_source_version_controlled.materials_include_git_sha": (ok("variables.materiaux.filter(d, !d.digest.sha1.matches('^[a-f0-9]{40}$')).map(d, d.digest.sha1)"), {}),
    "slsa_source_correlated.source_code_reference_provided": (si("size(variables.source) > 0"), {}),
    "slsa_source_correlated.attested_source_code_reference": (si("size(variables.refs) > 0"), {}),
    "slsa_source_correlated.expected_source_code_reference": (ok("size(variables.source) == 0 || variables.attendues.exists(x, x in variables.refs) ? [] : variables.refs"), {}),
    "tasks.pipeline_has_tasks": (ok("variables.j.filter(y, size(y.t) == 0).map(y, '-')"), {}),
    "tasks.successful_pipeline_tasks": (ok(
        "variables.t.filter(k, !has(k.run.status.conditions) || cel.bind(c, k.run.status.conditions.filter(c, has(c.type) && c.type == 'Succeeded' && has(c.status)"
        " && c.status in ['True', 'False']), size(c) == 0 || c.exists(x, x.status != 'True'))).map(k, k.pt)"), {}),
    "trusted_task.trusted": (ok("variables.t.filter(k, !k.sure).map(k, k.nom)"), {}),
    "trusted_task.trusted_parameters": (ok(
        "variables.build.map(k, k.params.filter(p, !p.name.endsWith('_ARTIFACT')).map(p, (type(p.value) == string ? [p.value] : type(p.value) == list ? p.value"
        f" : type(p.value) == map ? p.value.map(c, p.value[c]) : []).filter(v, type(v) == string).map(v, v.findAll('{SHA256}')).flatten()"
        ".filter(d, !(d in variables.sures)).map(d, p.name + '=' + d)).flatten()).flatten()"), {}),
    "trusted_task.valid_trusted_artifact_inputs": (ok(
        f"variables.j.map(y, y.t.map(k, k.params.filter(p, p.name.endsWith('_ARTIFACT') && type(p.value) == string && p.value.matches('{OCI_TA}')).map(p, p.value)).flatten()"
        f".filter(v, !y.t.exists(k, k.resultats.exists(r, r.type == 'string' && r.name.endsWith('_ARTIFACT') && r.value == v)))).flatten()"), {}),
    "trusted_task.tagged": (ok("variables.t.filter(k, k.bundle && !k.etiquette).map(k, k.nom)"), {"niveau": "avertissement"}),
    "trusted_task.pinned": (ok("variables.t.filter(k, !k.epingle).map(k, k.nom)"), {"niveau": "avertissement"}),
    "porte.taches_vues": (si("size(variables.t) > 0"), INTOUCHABLE),
    "porte.construction_kata": (ok(f"variables.t.filter(k, {CONSTRUCTION} && (!has(k.run.spec.podTemplate) || !has(k.run.spec.podTemplate.runtimeClassName)"
                                   " || k.run.spec.podTemplate.runtimeClassName != 'kata')).map(k, k.pt)"), {}),
    "porte.preparation_appariee": (ok(f"variables.t.exists(k, {tache('construire-deb')}) && !variables.t.exists(k, {tache('preparer-deb')}) ? ['construire-deb'] : []"), {}),
    "porte.fermeture_plateforme": (ok(
        f"(size(variables.fermes) == 0 ? variables.t.filter(k, {CONSTRUCTION} || {tache('preparer-entrees')} || {tache('preparer-deb')}).map(k, k.pt + ' : aucune fermeture') : [])"
        + "".join(f" + variables.t.filter(k, {tache(n)}).filter(k, !variables.fermes.exists(f, f.prep == '{n}' && f.res == '{r}')).map(k, '{n} sans {r}')" for n, r, _ in ATTENDUES)
        + " + variables.fermes.filter(f, !(has(object.fermetures) && type(object.fermetures) == map && (f.depot + '@' + f.digest) in object.fermetures"
          f" && object.fermetures[f.depot + '@' + f.digest].exists(q, cel.bind(e, q.enonce, {FORME_ENONCE}) && {PREFETCH}))).map(f, f.res + ' ' + f.depot + '@' + f.digest)"), {}),
}

# Tant que image.forme refuse, une règle qui lit variables.ok rend [] sans avoir jugé : le verdict la range en « nonJugees ».
PREALABLE = ("image.forme", "ok")

SANS_OBJET = ["slsa_build_build_service.allowed_builder_ids_provided", "slsa_provenance_available.allowed_predicate_types_provided",
              "slsa_source_correlated.rule_data_provided", "trusted_task.current", "trusted_task.data", "trusted_task.data_format", "trusted_task.future_deny_rule"]
# Collections de la bibliothèque (annotations, commit ebd3fbd2) : souplesse_image.py vérifie qu'elles sont égales à celles qu'il y lit.
_SLSA3 = [c for c in REGLES if c.split(".")[0] not in ("image", "builtin", "porte", "trusted_task")]
_TT = ["trusted_task." + x for x in ("trusted", "trusted_parameters", "valid_trusted_artifact_inputs", "tagged", "pinned")]
COLLECTIONS = {
    "slsa3": _SLSA3,
    "redhat": _SLSA3 + _TT,
    "minimal": ["attestation_type.known_attestation_type", "attestation_type.pipelinerun_attestation_found", "slsa_provenance_available.attestation_predicate_type_accepted",
                "slsa_source_correlated.source_code_reference_provided", "slsa_source_correlated.attested_source_code_reference", "slsa_source_correlated.expected_source_code_reference",
                "slsa_source_version_controlled.materials_format_okay", "slsa_source_version_controlled.materials_uri_is_git_repo", "slsa_source_version_controlled.materials_include_git_sha",
                "tasks.pipeline_has_tasks", "tasks.successful_pipeline_tasks"],
    "redhat_rpms": [c for c in _SLSA3 if c not in ("slsa_build_build_service.slsa_builder_id_found", "slsa_source_correlated.attested_source_code_reference", "slsa_source_correlated.expected_source_code_reference")]
    + ["trusted_task.valid_trusted_artifact_inputs", "trusted_task.tagged", "trusted_task.pinned"],
    "redhat_security": _SLSA3 + [c for c in _TT if c != "trusted_task.tagged"],
}
