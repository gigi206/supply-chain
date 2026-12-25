# Brique 16, Ubuntu 24.04, racine Debian 13 : la pipeline builder-sbuild comparée aux tâches et aux pods réellement joués par le banc
# (u24-r13-t.sh, passage 1). Hôte seul, aucune requête.
# Usage : python3 -I u24-r13-pipeline.py <pipeline.json> <dossier du banc> <prefetch trixie.json> <prefetch noble.json> <preparer.json> <construire.json>
#   (JSON rendus par yq ; code 1 au premier écart, tous affichés)
import json, re, sys
L = lambda f: json.load(open(f, encoding='utf-8'))
pi, TB = L(sys.argv[1]), sys.argv[2]
fichiers = dict(zip(('prefetch', 'prefetch-noble', 'preparer', 'construire'), sys.argv[3:7]))
ko = 0
def ok(lib, v, a):
    global ko
    print('%s %s : %s%s' % ('OK  ' if v == a else 'KO  ', lib, v, '' if v == a else ' (attendu : %s)' % (a,)))
    ko += v != a
def clair(o):
    if isinstance(o, dict): return {k: clair(v) for k, v in o.items() if v not in ({}, None) or k == 'emptyDir'}
    return [clair(x) for x in o] if isinstance(o, list) else o
par = lambda l: {x['name']: x for x in l}
C = par(pi['spec']['tasks'])
ok('tâches, dans l\'ordre', ' '.join(C), 'prefetch prefetch-noble preparer construire publier')
ok('annotations', len(pi['metadata'].get('annotations', {})), 0)
ok('runAfter', {n: C[n].get('runAfter', []) for n in C}, {'prefetch': [], 'prefetch-noble': ['prefetch'], 'preparer': [], 'construire': ['prefetch', 'prefetch-noble', 'preparer'], 'publier': []})
P = {n: {p['name']: p['value'] for p in C[n]['params']} for n in C}
ok('publier : image et digest', P['publier'], {'image': 'sc-stockage.poc.test:5000/builds/builders/sbuild-ubuntu2404', 'digest': '$(tasks.construire.results.DIGEST_CONSTRUIT)'})
for n, tn, e, pod, cn in (('prefetch', 'prefetch-deb', 'prefetch-racine', 'prefetch-racine', 'prefetch'), ('prefetch-noble', 'prefetch-deb', 'prefetch-noble', 'prefetch-noble', 'prefetch'),
                          ('preparer', 'preparer-builder', 'preparer', 'preparer', 'tirer'), ('construire', 'construire-builder', 'construire', 'construire', None)):
    t = L(fichiers[n]); s = t['spec']; st = s['steps'][0]; tpl = s.get('stepTemplate') or {}
    env = {x['name']: x['value'] for x in L('%s/env-%s.json' % (TB, e))}
    pd = L('%s/essai-u24-r13-%s.json' % (TB, pod))['spec']
    c = [x for x in pd.get('initContainers', []) + pd['containers'] if (x['name'] == cn if cn else any(m['mountPath'] == '/w' for m in x['volumeMounts']))][0]
    ok(n + ' : nom et genre visés', [p['value'] for p in C[n]['taskRef']['params'] if p['name'] != 'bundle'] + [t['metadata']['name']], [tn, 'task', tn])
    ok(n + ' : une seule étape', len(s['steps']), 1)
    ok(n + ' : paramètres fournis = déclarés, sans défaut', (sorted(P[n]), 0), (sorted(p['name'] for p in s['params']), sum('default' in p for p in s['params'])))
    et = {x['name']: x['value'] for x in tpl.get('env', []) + st['env']}
    ok(n + ' : variables = banc', sorted(et), sorted(env))
    lie = {k: re.fullmatch(r'\$\(params\.([a-z0-9-]+)\)', v) for k, v in et.items()}
    ok(n + ' : valeurs différentes du banc, à l\'octet', [k for k, m in lie.items() if (P[n].get(m.group(1), '') if m else et[k]).encode() != env.get(k, '').encode()], [])
    ok(n + ' : chaque paramètre relié à une variable', sorted(m.group(1) for m in lie.values() if m), sorted(P[n]))
    ro = {w['name']: w.get('readOnly', False) for w in s['workspaces']}
    mw = {m['mountPath'][11:]: (m.get('subPath'), m.get('readOnly', False)) for m in c['volumeMounts'] if m['mountPath'].startswith('/workspace/')}
    ok(n + ' : workspaces, sous-chemins et lecture seule', {w['name']: (w.get('subPath'), ro.get(w['name'])) for w in C[n]['workspaces']}, mw)
    ok(n + ' : workspaces déclarés', sorted(ro), sorted(mw))
    tri = lambda l: sorted(l, key=lambda m: json.dumps(m, sort_keys=True))
    ok(n + ' : montages de la tâche = banc', tri(tpl.get('volumeMounts', []) + st.get('volumeMounts', [])), tri([m for m in c['volumeMounts'] if m['mountPath'] != '/resultats' and not m['mountPath'].startswith('/workspace/')]))
    ok(n + ' : volumes de la tâche = banc', tri(s.get('volumes', [])), tri([v for v in pd['volumes'] if v['name'] != 'resultats' and 'persistentVolumeClaim' not in v]))
    ok(n + ' : image = banc', st['image'] == c['image'], True)
    ok(n + ' : contexte de sécurité = banc', {**tpl.get('securityContext', {}), **st.get('securityContext', {})}, c['securityContext'])
    r = clair({**(tpl.get('resources') or {}), **(st.get('resources') or {})})
    if r: ok(n + ' : ressources = banc', r, c['resources'])
    else: print('     %s : ressources non déclarées (défaut de l\'espace)' % n)
print('écarts : %d' % ko)
sys.exit(1 if ko else 0)
