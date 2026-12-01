# Bornes restantes, quatrième passe (01/12/2026) : lecture du journal de proxy-mitm.py face au verrou npm et au cache.
# Usage : python3 -I npm-mitm-analyse.py <package-lock.json> <journal de proxy-mitm.py> <dossier content-v2 du cache | ->
# Écrit, sans rien changer :
#   - les comptes du journal (CONNECT, échecs, requêtes, réponses, statuts, encodages, Accept-Encoding) ;
#   - les adresses demandées face aux adresses « resolved » du verrou (hôte et chemin décodé, sans partie requête) ;
#   - pour chaque adresse distincte du verrou servie en 200 : l'empreinte du corps reçu par le proxy face à l'intégrité du
#     verrou, pour chaque jeton de l'intégrité ;
#   - pour chaque fichier du cache : son empreinte, à l'algorithme de son chemin, face à son chemin (« conforme au chemin »)
#     et face aux empreintes des corps reçus par le proxy (« tel que reçu »).
import base64
import collections
import hashlib
import json
import os
import sys
import urllib.parse

verrou, journal, cache = sys.argv[1], sys.argv[2], sys.argv[3]


def cle(hote, chemin):
    return (hote, urllib.parse.unquote(chemin))


attendu = collections.defaultdict(set)
for k, v in json.load(open(verrou))["packages"].items():
    if k and v.get("resolved"):
        u = urllib.parse.urlsplit(v["resolved"])
        attendu[cle(u.hostname, u.path)].add(v.get("integrity") or "AUCUNE")

lignes = [l.split() for l in open(journal, encoding="utf-8") if l.strip()]
genres = collections.Counter(l[1] for l in lignes if len(l) > 1 and l[0].startswith("n"))
print(f"    journal : {dict(sorted(genres.items()))}")
connect = collections.Counter(l[2] for l in lignes if len(l) > 2 and l[1] == "CONNECT")
print(f"    CONNECT par cible : {dict(sorted(connect.items()))}")
for g in ("TLS-CLIENT-ÉCHEC", "RUPTURE", "ÉCHEC", "ERREUR", "REFUS", "INACTIF"):
    raisons = collections.Counter(" ".join(l[2:]) for l in lignes if len(l) > 1 and l[1] == g)
    if raisons:
        print(f"    {g} : {dict(raisons.most_common(4))}")
req = [l for l in lignes if len(l) > 5 and l[1] == "REQ"]
rep = [l for l in lignes if len(l) >= 14 and l[1] == "RÉP"]
print(f"    REQ : {len(req)} ; méthodes {dict(collections.Counter(l[2] for l in req))} ; "
      f"chemins distincts {len({cle(l[3], l[4]) for l in req})} ; Accept-Encoding {dict(collections.Counter(l[5] for l in req))}")
print(f"    RÉP : {len(rep)} ; statuts {dict(collections.Counter(l[5] for l in rep))} ; "
      f"encodages {dict(collections.Counter(l[9] for l in rep))}")
demandes = {cle(l[3], l[4]) for l in req}
print(f"    adresses distinctes du verrou : {len(attendu)} ; demandées : {len(demandes & set(attendu))} ; "
      f"non demandées : {len(set(attendu) - demandes)} ; demandes hors du verrou : {len(demandes - set(attendu))}")
for h, c in sorted(demandes - set(attendu))[:5]:
    print(f"      hors du verrou : {h} {c}")
plusieurs = [k for k, v in attendu.items() if len(v) > 1]
print(f"    adresses du verrou à plusieurs intégrités : {len(plusieurs)}")

corps = collections.defaultdict(list)
recus = {"sha1": set(), "sha512": set()}
for l in rep:
    if l[5] == "200":
        corps[cle(l[2], l[3])].append({"sha1": l[11], "sha512": l[13]})
        recus["sha1"].add(l[11])
        recus["sha512"].add(l[13])
conformes = non_conformes = sans_reponse = 0
for k, integrites in sorted(attendu.items()):
    if k not in corps:
        sans_reponse += 1
        continue
    ok = True
    for integrite in integrites:
        for jeton in integrite.split():
            algo, _, b64 = jeton.partition("-")
            if algo not in ("sha1", "sha512"):
                ok = False
                continue
            hexa = base64.b64decode(b64).hex()
            if any(c[algo] != hexa for c in corps[k]):
                ok = False
    if ok:
        conformes += 1
    else:
        non_conformes += 1
        print(f"      NON CONFORME : {k[0]} {k[1]}")
print(f"    corps reçus en 200 face à l'intégrité du verrou : conformes {conformes} ; non conformes {non_conformes} ; "
      f"adresses sans réponse 200 : {sans_reponse}")

if cache != "-":
    fichiers = conformes_chemin = tels_que_recus = octets = 0
    algos = collections.Counter()
    for racine, _, noms in os.walk(cache):
        for nom in noms:
            p = os.path.join(racine, nom)
            rel = os.path.relpath(p, cache).split(os.sep)
            algo, hexa = rel[0], "".join(rel[1:])
            donnees = open(p, "rb").read()
            fichiers += 1
            octets += len(donnees)
            algos[algo] += 1
            if algo in hashlib.algorithms_available and hashlib.new(algo, donnees).hexdigest() == hexa:
                conformes_chemin += 1
            if hashlib.sha1(donnees).hexdigest() in recus["sha1"] and hashlib.sha512(donnees).hexdigest() in recus["sha512"]:
                tels_que_recus += 1
    print(f"    cache : {fichiers} fichiers, {octets} octets, algorithmes des chemins {dict(algos)} ; "
          f"empreinte égale au chemin : {conformes_chemin} ; égale à un corps reçu par le proxy (sha1 et sha512) : {tels_que_recus}")
