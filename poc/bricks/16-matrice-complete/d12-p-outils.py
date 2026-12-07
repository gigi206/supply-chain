#!/usr/bin/env python3
# Brique 16, Debian 12, jalon P : outils de d12-p.sh (lancé par python3 -I, sur l'hôte, sans réseau).
#   fichiers <manifeste> <couches> <dossier>                       manifeste calculé pour les fichiers d'un dossier (P-5a)
#   verrou <manifeste> <couches> <verrou> <suite>=<InRelease>...   manifeste calculé de la fermeture d'un verrou (P-5, P-6) :
#                                                                  pour chaque suite, InRelease, Packages.xz et Translation-en.xz
#                                                                  (sha256 et taille lus dans l'InRelease) et leurs copies by-hash ;
#                                                                  puis les paquets du verrou (colonnes 4 à 6), sous miroir/
# Le manifeste suit la commande de publier-fermeture@7fa92ad3 (lignes 39 à 43 du script signé) : une couche par fichier, titre =
# chemin relatif, ordre LC_ALL=C, type de couche ….file.v1, configuration vide, type d'artefact et annotation de date fixes.
# <couches> reçoit une ligne « titre sha256 taille » par couche, dans l'ordre du manifeste. Aucun fichier n'est lu hors des
# chemins donnés ; aucun paquet n'est nécessaire (seuls les sha256 et tailles du verrou servent).
import hashlib
import json
import os
import sys

TYPE = 'application/vnd.supply-chain.deps-closure.v1'
TYPE_FICHIER = 'application/vnd.supply-chain.deps-closure.file.v1'
VIDE = {'mediaType': 'application/vnd.oci.empty.v1+json',
        'digest': 'sha256:' + hashlib.sha256(b'{}').hexdigest(), 'size': 2, 'data': 'e30='}


def sha_fichier(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''):
            h.update(b)
    return h.hexdigest()


def depuis_inrelease(suite, p):
    r = [(f'miroir/dists/{suite}/InRelease', sha_fichier(p), os.path.getsize(p))]
    vus = {}
    dans = False
    with open(p, encoding='utf-8') as f:
        for ligne in f.read().split('\n'):
            if ligne.startswith('SHA256:'):
                dans = True
                continue
            if ligne[:1] != ' ':
                dans = False
            if dans and ligne.strip():
                h, z, n = ligne.split()
                vus.setdefault(n, []).append((h, int(z)))
    for n in ('main/binary-amd64/Packages.xz', 'main/i18n/Translation-en.xz'):
        if len(vus.get(n, [])) != 1:
            sys.exit(f'verrou : {len(vus.get(n, []))} ligne(s) SHA256 pour {suite}/{n}')
        h, z = vus[n][0]
        r.append((f'miroir/dists/{suite}/{n}', h, z))
        r.append((f'miroir/dists/{suite}/{n.rsplit("/", 1)[0]}/by-hash/SHA256/{h}', h, z))
    return r


def ecrire(sortie, couches, ent):
    ent = sorted(ent, key=lambda e: e[0].encode('utf-8'))
    if len({e[0] for e in ent}) != len(ent):
        sys.exit('titre en double')
    m = {'schemaVersion': 2, 'mediaType': 'application/vnd.oci.image.manifest.v1+json', 'artifactType': TYPE, 'config': VIDE,
         'layers': [{'mediaType': TYPE_FICHIER, 'digest': 'sha256:' + h, 'size': z,
                     'annotations': {'org.opencontainers.image.title': t}} for t, h, z in ent],
         'annotations': {'org.opencontainers.image.created': '1970-01-01T00:00:00Z'}}
    b = json.dumps(m, separators=(',', ':'), ensure_ascii=False).encode('utf-8')
    with open(sortie, 'wb') as f:
        f.write(b)
    with open(couches, 'w', encoding='utf-8') as f:
        for t, h, z in ent:
            f.write(f'{t} {h} {z}\n')
    print('sha256:' + hashlib.sha256(b).hexdigest())


def cmd_fichiers(sortie, couches, dossier):
    ent = []
    for racine, _, noms in os.walk(dossier):
        for n in noms:
            p = os.path.join(racine, n)
            if n != 'bom.json':   # find -type f ! -name bom.json : à toute profondeur
                ent.append((os.path.relpath(p, dossier), sha_fichier(p), os.path.getsize(p)))
    ecrire(sortie, couches, ent)


def cmd_verrou(sortie, couches, verrou, suites):
    ent = []
    for a in suites:
        s, p = a.split('=', 1)
        ent += depuis_inrelease(s, p)
    with open(verrou, encoding='utf-8') as f:
        for ligne in f.read().split('\n'):
            if not ligne.strip() or ligne.startswith('#'):
                continue
            c = ligne.split()
            ent.append(('miroir/' + c[5], c[3], int(c[4])))
    ecrire(sortie, couches, ent)


if __name__ == '__main__':
    c, a = sys.argv[1], sys.argv[2:]
    if c == 'fichiers':
        cmd_fichiers(a[0], a[1], a[2])
    elif c == 'verrou':
        cmd_verrou(a[0], a[1], a[2], a[3:])
    else:
        sys.exit(f'commande inconnue : {c}')
