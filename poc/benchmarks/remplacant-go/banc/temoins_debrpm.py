"""Témoins négatifs de « closure fetch » pour deb et rpm : une pièce altérée à la fois, servie par le cache (qui passe avant le réseau,
et n'est pas cru), ou un verrou modifié. Chaque témoin doit donner un refus (code 1 ou 2), et aucun fichier au contenu altéré ne doit
être écrit sous deps/. Sans oracle (Hermeto n'a pas de deb ; pour rpm, fermer.py n'en a pas).

Usage : python3 -I temoins_debrpm.py <binaire closure> <dossier deb du banc> <dossier rpm du banc> <dossier de travail> <journal>
  (dossiers du banc : src/, settings.json, cache/ de la première fermeture)
"""
import hashlib
import json
import pathlib
import shutil
import subprocess
import sys

binaire, deb, rpm, travail, journal = (pathlib.Path(x) for x in sys.argv[1:6])
travail.mkdir(parents=True)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def cache_altere(base, nom, motif, alterer):
    """Copie du cache (liens) où le premier fichier dont le chemin finit par motif est remplacé par une copie altérée."""
    c = travail / f"cache-{nom}"
    shutil.copytree(base / "cache", c, symlinks=True)
    cible = next(p for p in sorted(c.rglob("*")) if str(p).endswith(motif) and (p.is_file() or p.is_symlink()))
    b = alterer(cible.read_bytes())
    cible.unlink()
    cible.write_bytes(b)
    return c, sha(b)


def octet(b):
    i = len(b) // 2
    return b[:i] + bytes([b[i] ^ 1]) + b[i + 1:]


def lancer(base, nom, typ, cache, src=None):
    sortie = travail / f"sortie-{nom}"
    p = subprocess.run([str(binaire), "fetch", str(src or base / "src"), str(sortie), json.dumps([{"type": typ}]),
                        "--settings", str(base / "settings.json"), "--cache", str(cache)], capture_output=True, text=True)
    shas = {sha(f.read_bytes()) for f in (sortie / "deps").rglob("*") if f.is_file()} if (sortie / "deps").exists() else set()
    derniere = ((p.stdout + p.stderr).strip().splitlines() or [""])[-1]
    return p.returncode, shas, derniere


lignes = []


def temoin(nom, code, shas, altere, derniere):
    ok = code in (1, 2) and altere not in shas
    lignes.append(f"{'OK' if ok else 'KO'} {nom} : code {code}, contenu altéré écrit {altere in shas} ({derniere[:170]})")
    print(lignes[-1], flush=True)


for nom, motif in (("deb-paquet", "make_4.4.1-2_amd64.deb"), ("deb-packages-gz", "binary-amd64/Packages.gz"), ("deb-inrelease", "trixie/InRelease")):
    c, s = cache_altere(deb, nom, motif, octet)
    code, shas, derniere = lancer(deb, nom, "deb", c)
    temoin(nom, code, shas, s, derniere)

# verrou qui contredit l'index : sha256 d'un paquet remplacé par celui d'un autre paquet du verrou (empreinte bien formée)
src = travail / "src-deb-verrou"
shutil.copytree(deb / "src", src)
t = (src / "debs.lock.yaml").read_text().splitlines()
sommes = [i for i, l in enumerate(t) if l.strip().startswith("checksum:")]
t[sommes[0]], t[sommes[1]] = t[sommes[1]], t[sommes[0]]
(src / "debs.lock.yaml").write_text("\n".join(t) + "\n")
code, shas, derniere = lancer(deb, "deb-verrou", "deb", deb / "cache", src)
lignes.append(f"{'OK' if code in (1, 2) else 'KO'} deb-verrou (sha256 de deux paquets échangés) : code {code} ({derniere[:170]})")
print(lignes[-1], flush=True)

# taille du verrou contredite
src = travail / "src-deb-taille"
shutil.copytree(deb / "src", src)
t = (src / "debs.lock.yaml").read_text().splitlines()
i = next(i for i, l in enumerate(t) if l.strip().startswith("size:"))
t[i] = t[i].replace("'", "").rstrip() + "1"
t[i] = t[i].split(":")[0] + ": '" + t[i].split(":")[1].strip() + "'"
(src / "debs.lock.yaml").write_text("\n".join(t) + "\n")
code, shas, derniere = lancer(deb, "deb-taille", "deb", deb / "cache", src)
lignes.append(f"{'OK' if code in (1, 2) else 'KO'} deb-taille (taille du verrou fausse) : code {code} ({derniere[:170]})")
print(lignes[-1], flush=True)

c, s = cache_altere(rpm, "rpm-paquet", "make-4.3-8.el9.x86_64.rpm", octet)
code, shas, derniere = lancer(rpm, "rpm-paquet", "rpm", c)
temoin("rpm-paquet", code, shas, s, derniere)

lignes.append(f"bilan : {sum(l.startswith('OK') for l in lignes)} tenus sur {len(lignes)}")
print(lignes[-1])
journal.write_text("\n".join(lignes) + "\n")
