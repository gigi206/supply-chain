"""Provenances réelles deb et rpm (copies de bancs de la 05) : forme et parité. Lecture seule du cache."""
import base64, importlib.util, json, pathlib, shutil, sys
ICI = pathlib.Path(__file__).resolve().parent
C = pathlib.Path('/home/gigi/.cache/supply-chain-argo-l3/porte')
sys.argv = ['x', str(C), '1.20.0']


def charger(n):
    s = importlib.util.spec_from_file_location(n, ICI / f'{n}.py')
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    return m


p = charger('parite_image')
t = C / 'travail-debrpm'
shutil.rmtree(t, ignore_errors=True)
t.mkdir()
p.gen.generer('regles_image', t / 'politiques')
B = pathlib.Path('/home/gigi/.cache/supply-chain-poc/05')
cas = {}
for f in [B / 'banc-m4c-provenance-copie/nominal', B / 'banc-m4c-provenance-copie/deb', B / 'banc-m4c-provenance-copie/kata_retire', B / 'banc-m4c-provenance-copie/kata_ailleurs', B / 'banc-provenance/nominal', B / 'banc-m4c-provenance-copie/deux']:
    x = json.loads((f / 'enveloppes.json').read_text()) if (f / 'enveloppes.json').read_text().lstrip()[:1] in '[{' and '\n{' not in (f / 'enveloppes.json').read_text().strip() else [json.loads(l) for l in (f / 'enveloppes.json').read_text().splitlines() if l.strip()]
    l = x if isinstance(x, list) else x.get('enveloppes') or [x]
    e = []
    for y in l:
        y = y.get('envelope', y) if isinstance(y, dict) else y
        if isinstance(y, dict) and 'payload' in y:
            e.append(json.loads(base64.b64decode(y['payload'])))
        elif isinstance(y, dict) and 'predicate' in y:
            e.append(y)
    n = f.parent.name.split('-')[1] + '/' + f.name
    if not e:
        print(n, 'aucune enveloppe lue', type(x), str(x)[:200])
        continue
    s = e[-1]['subject'][0]
    src = {}
    for y in e:
        for d in y['predicate'].get('buildDefinition', {}).get('resolvedDependencies', []):
            if str(d.get('uri', '')).startswith('git+') and 'sha1' in d.get('digest', {}):
                src = {'git': {'url': d['uri'][4:], 'revision': d['digest']['sha1']}}
    print(n, len(e), 'énoncés', s['name'], s['digest']['sha256'][:12], [sum(1 for d in y['predicate'].get('buildDefinition', {}).get('resolvedDependencies', []) if d.get('name') == 'pipelineTask') for y in e])
    cas[n] = p.k.cas(e, source=src, fermetures={}, ref=f"{s['name']}@sha256:{s['digest']['sha256']}")
import copy
for n in list(cas):
    if n == 'm4c/deb':
        continue
    c = copy.deepcopy(cas[n])
    for e in c['enonces']:   # squelette de banc (pas de runSpec, builder par défaut) : remis à la forme du service ; tâches réelles intactes
        e['predicate']['buildDefinition']['externalParameters'] = {'runSpec': {'pipelineRef': {'resolver': 'bundles'}}}
        e['predicate']['runDetails']['builder']['id'] = p.k.BUILDER
    cas[n + ' remis en forme'] = c
o = p.cal.oracle({n: p.k.entree_oracle(c) for n, c in cas.items()}, t)
for n, c in cas.items():
    r = p.juger(t, n, c)
    print(p.classer(o[n], *r), n, '| oracle', sorted({x[0] for x in o[n]['refus']}), '| ici', sorted(r[0]), r[3][:200])
