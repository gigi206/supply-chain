#!/usr/bin/python3 -I
"""Faux kubectl de caddy-pose-banc.sh : état dans des fichiers, aucun réseau. Les journaux rendus sont ceux des quatre Jobs de la pose
de Debian 12 (16/q-pose), choisis d'après l'image jugée et la liste en place à la création du Job. Pour caddy avant la
pose, la violation porte.fermeture_plateforme est retirée : elle visait un deb, et les règles jouées sur sa provenance ne la rendent pas."""
import glob, hashlib, json, os, re, sys
F = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
Q = os.path.expanduser('~/.cache/supply-chain-poc/16/q-pose/porte-16-q-')
a = sys.argv[1:]
cas = open(F + '/cas').read().strip()
def lire(p): return open(p, encoding='utf-8').read()
def ecrire(p, s): open(p, 'w', encoding='utf-8').write(s)
open(F + '/appels', 'a').write(' '.join(a) + '\n')
cm = json.loads(lire(F + '/cm.json'))
emp = lambda: hashlib.sha256(cm['data']['taches.yml'].encode()).hexdigest()[:16]
AVANT = '2a44a9dd6e01fb6a'
if a[:2] == ['get', 'cm']: print(json.dumps(cm))
elif a[:2] in (['get', 'pipelineruns'], ['get', 'jobs']): print('{"items": []}')
elif a[:2] == ['get', 'job']: print('1', end='')
elif a[:2] == ['get', 'pod']: print(json.dumps({'items': [{'status': {'initContainerStatuses': [{'state': {'terminated': {'startedAt': '2026-01-01T00:00:00Z', 'finishedAt': '2026-01-01T00:00:04Z'}}}]}}]}))
elif a[:2] == ['delete', 'job']: pass
elif a[0] == 'patch':
    sec = '--dry-run=server' in a
    if not sec and cas == 'patch-refuse': sys.exit('Error from server: refused by test')
    if not sec and cas == 'autre-pose':
        cm['data']['taches.yml'] += '# autre\n'; ecrire(F + '/cm.json', json.dumps(cm))
    ops = json.loads(lire(a[a.index('--patch-file') + 1]))
    assert [o['op'] for o in ops] == ['test', 'replace'] and all(o['path'] == '/data/taches.yml' for o in ops)
    if ops[0]['value'] != cm['data']['taches.yml']: sys.exit('The request is invalid: the server rejected our request due to an error in our request')
    if not sec:
        cm['data']['taches.yml'] = ops[1]['value']
        if cas == 'autre-cle' and emp() != AVANT: cm['data']['policy.yaml'] += '# x\n'
        ecrire(F + '/cm.json', json.dumps(cm)); open(F + '/patchs', 'a').write('x\n')
elif a[0] == 'create':
    t = sys.stdin.read(); nom = re.search(r'name: "?(porte-21-pose-[a-z0-9-]+)', t).group(1)
    caddy = 'builds/caddy@' in t; assert caddy or 'sample-app-deb@' in t
    ecrire(F + '/job-' + nom, ('avant' if emp() == AVANT else 'apres') + '-' + ('bookworm' if caddy else 'trixie'))
elif a[0] == 'logs':
    nom = [x for x in a if x.startswith('job/')][0][4:]; c = a[a.index('-c') + 1]; src = lire(F + '/job-' + nom)
    if cas == 'regression' and src == 'apres-trixie': src = 'avant-bookworm'
    if cas == 'sans-verdict' and src == 'apres-trixie':
        print('panne'); sys.exit(0)
    if cas == 'caddy-refuse' and src == 'apres-bookworm': src = 'avant-bookworm'
    if cas == 'caddy-deja-admis' and src == 'avant-bookworm': src = 'apres-bookworm'
    s = lire(glob.glob(Q + src + '-*.' + {'porte': 'log'}.get(c, c))[0])
    if c == 'porte' and src == 'avant-bookworm':
        l = s.split('\n'); i = [k for k, x in enumerate(l) if x.startswith('{')][0]; d = json.loads(l[i])
        for x in d['components']: x['violations'] = [v for v in x.get('violations') or [] if v['metadata']['code'] != 'porte.fermeture_plateforme']
        l[i] = json.dumps(d); s = '\n'.join(l)
    sys.stdout.write(s)
else:
    print('appel non prévu : ' + ' '.join(a), file=sys.stderr); open(F + '/imprevu', 'a').write(' '.join(a) + '\n'); sys.exit(9)
