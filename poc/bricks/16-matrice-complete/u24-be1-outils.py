#!/usr/bin/env python3
# Brique 16, Ubuntu 24.04, BE1 : outils de u24-be1.sh (lancé par python3 -I, sur l'hôte, sans réseau). Lit des tars de
# chroot écrits par mmdebstrap ; n'écrit que sur la sortie standard. Le contenu des fichiers n'est jamais affiché (seulement
# des noms d'entrées, des types, des modes et des sha256) : le status de dpkg porte des champs Maintainer.
#   statut <tar>          paquets « install ok installed » de ./var/lib/dpkg/status : « nom version architecture », triés
#   usr <tar>             état de ./bin, ./sbin, ./lib, ./lib64 : lien (cible) ou dossier ou absent
#   prefixe <a> <b>       les 15 premiers blocs de 512 octets de chaque tar (entrées ./dev écrites par mmdebstrap) : noms,
#                         octets différents hors de la somme (148-155) et du champ magique et de la version (257-264), et
#                         bloc 16 hors de ./dev
#   reste <tar>           sha256 du tar sans les 7 680 premiers octets
#   diff <a> <b>          diff entrée par entrée (type, mode, uid, gid, mtime, taille, cible, sha256 du contenu, en-têtes
#                         pax), classé par famille de chemin ; au plus 60 noms affichés
import hashlib
import sys
import tarfile

PREFIXE = 15 * 512


def statut(chemin):
    with tarfile.open(chemin) as t:
        m = t.getmember('./var/lib/dpkg/status')
        f = t.extractfile(m)
        assert f is not None
        texte = f.read().decode('utf-8')
    lignes = set()
    for bloc in texte.split('\n\n'):
        champs = {}
        for ligne in bloc.split('\n'):
            if ': ' in ligne and not ligne.startswith(' '):
                k, v = ligne.split(': ', 1)
                champs[k] = v
        if champs.get('Status') == 'install ok installed':
            lignes.add(f"{champs['Package']} {champs['Version']} {champs['Architecture']}")
    for ligne in sorted(lignes):
        print(ligne)


def usr(chemin):
    with tarfile.open(chemin) as t:
        noms = {m.name: m for m in t.getmembers() if m.name in ('./bin', './sbin', './lib', './lib64')}
    for n in ('./bin', './sbin', './lib', './lib64'):
        m = noms.get(n)
        if m is None:
            print(f'{n[2:]}=absent')
        elif m.issym():
            print(f'{n[2:]}=lien:{m.linkname}')
        elif m.isdir():
            print(f'{n[2:]}=dossier')
        else:
            print(f'{n[2:]}=autre')


def blocs(chemin):
    with open(chemin, 'rb') as f:
        return f.read(PREFIXE + 512)


def prefixe(a, b):
    da, db = blocs(a), blocs(b)
    noms_a = [da[i * 512:i * 512 + 100].rstrip(b'\0').decode() for i in range(15)]
    noms_b = [db[i * 512:i * 512 + 100].rstrip(b'\0').decode() for i in range(15)]
    print('entrées ./dev (a) :', sum(n.startswith('./dev/') for n in noms_a), '; (b) :', sum(n.startswith('./dev/') for n in noms_b))
    print('noms égaux :', 'oui' if noms_a == noms_b else 'non')
    admis = set(range(148, 156)) | set(range(257, 265))
    hors = 0
    dans = 0
    for i in range(15):
        for o in range(512):
            if da[i * 512 + o] != db[i * 512 + o]:
                if o in admis:
                    dans += 1
                else:
                    hors += 1
    print('octets différents dans la somme, le champ magique et la version :', dans)
    print('octets différents ailleurs :', hors)
    print('magique (a) :', repr(da[257:265]), '; (b) :', repr(db[257:265]))
    n16a = da[PREFIXE:PREFIXE + 100].rstrip(b'\0').decode()
    n16b = db[PREFIXE:PREFIXE + 100].rstrip(b'\0').decode()
    print('bloc 16 hors de ./dev :', 'oui' if not n16a.startswith('./dev') else 'non', 'oui' if not n16b.startswith('./dev') else 'non')


def reste(chemin):
    h = hashlib.sha256()
    with open(chemin, 'rb') as f:
        f.seek(PREFIXE)
        for morceau in iter(lambda: f.read(1 << 20), b''):
            h.update(morceau)
    print(h.hexdigest())


def entrees(chemin):
    out = {}
    with tarfile.open(chemin) as t:
        for m in t:
            c = ''
            if m.isfile():
                f = t.extractfile(m)
                assert f is not None
                c = hashlib.sha256(f.read()).hexdigest()
            pax = sorted((k, v) for k, v in m.pax_headers.items() if k not in ('path', 'linkpath', 'size', 'mtime'))
            out[m.name] = (m.type, m.mode, m.uid, m.gid, int(m.mtime), m.size, m.linkname, c, tuple(pax))
    return out


def famille(nom):
    for p in ('./var/cache/debconf/', './var/log/', './var/lib/dpkg/', './var/lib/apt/', './var/cache/', './etc/', './usr/', './dev/'):
        if nom.startswith(p):
            return p[2:-1]
    return 'autres'


def diff(a, b):
    ea, eb = entrees(a), entrees(b)
    print('entrées (a) :', len(ea), '; (b) :', len(eb))
    seul_a = sorted(set(ea) - set(eb))
    seul_b = sorted(set(eb) - set(ea))
    champs = ('type', 'mode', 'uid', 'gid', 'mtime', 'taille', 'cible', 'contenu', 'pax')
    differents = []
    for n in sorted(set(ea) & set(eb)):
        if ea[n] != eb[n]:
            differents.append((n, [champs[i] for i in range(len(champs)) if ea[n][i] != eb[n][i]]))
    print('seulement dans a :', len(seul_a), '; seulement dans b :', len(seul_b), '; différentes :', len(differents))
    classes = {}
    for n in seul_a + seul_b:
        classes[famille(n)] = classes.get(famille(n), 0) + 1
    for n, _ in differents:
        classes[famille(n)] = classes.get(famille(n), 0) + 1
    for k in sorted(classes):
        print(f'  famille {k} : {classes[k]}')
    k = 0
    for n in seul_a:
        if k < 60:
            print(f'  seulement a : {n}')
        k += 1
    for n in seul_b:
        if k < 60:
            print(f'  seulement b : {n}')
        k += 1
    for n, c in differents:
        if k < 60:
            print(f'  différente : {n} ({" ".join(c)})')
        k += 1
    if k > 60:
        print(f'  … {k - 60} de plus')


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'statut':
        statut(sys.argv[2])
    elif cmd == 'usr':
        usr(sys.argv[2])
    elif cmd == 'prefixe':
        prefixe(sys.argv[2], sys.argv[3])
    elif cmd == 'reste':
        reste(sys.argv[2])
    elif cmd == 'diff':
        diff(sys.argv[2], sys.argv[3])
    else:
        sys.exit(f'commande inconnue : {cmd}')
