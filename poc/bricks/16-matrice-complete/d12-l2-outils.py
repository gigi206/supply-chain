#!/usr/bin/env python3
# Brique 16, Debian 12, jalon L2 : outils de d12-l2.sh (lancé par python3 -I, sur l'hôte, sans réseau).
#   inst <sortie d'apt-get -s>                       lignes « nom version arch » des lignes Inst
#   statut <statut> <inst.txt> <Packages...>         statut synthétique : statut lu, plus une strophe par ligne Inst,
#                                                    prise dans les index (nom, version, arch), marquée installée
#   depot <liste> <Packages...>                      index d'un dépôt fermé : une strophe par ligne de la liste
#                                                    (nom version arch sha256 taille chemin), sha256 et chemin égaux
#   ibd <buildinfo>                                  « nom version » des Installed-Build-Depends
#   installes <statut>                               « nom version arch » des paquets installés
#   lignes <noms-versions> <uris> <Packages...>      lignes du verrou : pour chaque « nom version », la strophe de
#                                                    l'index dont le chemin est l'URI qu'apt nomme
import lzma
import re
import sys

GARDES = ('Package', 'Essential', 'Priority', 'Section', 'Installed-Size', 'Maintainer', 'Architecture', 'Multi-Arch',
          'Source', 'Version', 'Replaces', 'Provides', 'Depends', 'Pre-Depends', 'Recommends', 'Suggests', 'Breaks',
          'Conflicts', 'Enhances', 'Built-Using', 'Static-Built-Using', 'Protected')


def lire(p):
    if p.endswith('.xz'):
        with lzma.open(p, 'rb') as f:
            return f.read().decode('utf-8')
    with open(p, encoding='utf-8') as f:
        return f.read()


def strophes(p, cle='Package'):
    for b in lire(p).split('\n\n'):
        b = b.strip('\n')
        if not b:
            continue
        d = {}
        ordre = []
        k = None
        for ligne in b.split('\n'):
            if ligne[:1] in (' ', '\t') and k:
                d[k] += '\n' + ligne
            elif ':' in ligne:
                k, v = ligne.split(':', 1)
                d[k] = v.strip()
                ordre.append(k)
        if cle in d:
            yield d, ordre, b


def index(ps):
    r = {}
    for p in ps:
        for d, ordre, b in strophes(p):
            r.setdefault((d['Package'], d['Version'], d.get('Architecture')), []).append((d, ordre, b))
    return r


def cmd_inst(sortie):
    vus = set()
    for ligne in lire(sortie).split('\n'):
        m = ligne.split()
        if not m or m[0] != 'Inst':
            continue
        nom = m[1].split(':')[0]
        v = a = ''
        for t in m[2:]:
            if t.startswith('('):
                v = t[1:]
                break
        m2 = re.search(r'\[([a-z0-9]+)\]\)', ligne)   # première occurrence de « [arch]) », comme l'awk de T-4
        if m2:
            a = m2.group(1)
        vus.add((nom, v, a))
    for t in sorted(vus):
        print(*t)


def cmd_statut(statut, inst, ps):
    ix = index(ps)
    sys.stdout.write(lire(statut).rstrip('\n') + '\n')
    for ligne in lire(inst).split('\n'):
        if not ligne.strip():
            continue
        nom, v, a = ligne.split()
        cands = ix.get((nom, v, a), [])
        shas = {c[0].get('SHA256') for c in cands}
        if len(shas) != 1:
            sys.exit(f'statut : {len(shas)} strophe(s) distincte(s) pour {nom} {v} {a}')
        d, ordre, _ = cands[0]
        sys.stdout.write('\n')
        for k in ordre:
            if k in GARDES:
                sys.stdout.write(f'{k}: {d[k]}\n')
            if k == 'Package':
                sys.stdout.write('Status: install ok installed\n')


def cmd_depot(liste, ps):
    ix = index(ps)
    n = 0
    for ligne in lire(liste).split('\n'):
        if not ligne.strip() or ligne.startswith('#'):
            continue
        nom, v, a, h, z, chemin = ligne.split()
        cands = [c for c in ix.get((nom, v, a), []) if c[0].get('SHA256') == h and c[0].get('Filename') == chemin
                 and c[0].get('Size') == z]
        if not cands:
            sys.exit(f'depot : aucune strophe pour {nom} {v} {a} {chemin}')
        sys.stdout.write(cands[0][2] + '\n\n')
        n += 1
    print(f'depot : {n} strophes', file=sys.stderr)


def cmd_ibd(buildinfo):
    champ = None
    for d, _, _ in strophes(buildinfo, 'Source'):
        champ = d.get('Installed-Build-Depends')
    if champ is None:
        sys.exit('ibd : champ Installed-Build-Depends absent')
    for el in champ.replace('\n', ' ').split(','):
        el = el.strip()
        if not el:
            continue
        nom, reste = el.split(' ', 1)
        nom = nom.split(':')[0]
        v = reste.strip().removeprefix('(=').removesuffix(')').strip()
        print(nom, v)


def cmd_installes(statut):
    r = set()
    for d, _, _ in strophes(statut):
        if d.get('Status', '').endswith(' installed'):
            r.add((d['Package'], d['Version'], d.get('Architecture', '')))
    for t in sorted(r):
        print(*t)


def cmd_lignes(nv, uris, ps):
    u = {x.strip() for x in lire(uris).split('\n') if x.strip()}
    par_chemin = {}
    for p in ps:
        for d, _, _ in strophes(p):
            par_chemin.setdefault(d.get('Filename'), []).append(d)
    for ligne in lire(nv).split('\n'):
        if not ligne.strip():
            continue
        nom, v = ligne.split()
        trouves = []
        for chemin in u:
            for d in par_chemin.get(chemin, []):
                if d['Package'] == nom and d['Version'] == v:
                    trouves.append((d['Package'], d['Version'], d['Architecture'], d['SHA256'], d['Size'], chemin))
        trouves = sorted(set(trouves))
        if len(trouves) != 1:
            sys.exit(f'lignes : {len(trouves)} ligne(s) pour {nom} {v}')
        print(*trouves[0])


if __name__ == '__main__':
    c, a = sys.argv[1], sys.argv[2:]
    {'inst': lambda: cmd_inst(a[0]), 'statut': lambda: cmd_statut(a[0], a[1], a[2:]), 'depot': lambda: cmd_depot(a[0], a[1:]),
     'ibd': lambda: cmd_ibd(a[0]), 'installes': lambda: cmd_installes(a[0]),
     'lignes': lambda: cmd_lignes(a[0], a[1], a[2:])}[c]()
