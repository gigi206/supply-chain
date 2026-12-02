"""Bornes restantes, onzième passe (02/12/2026) : témoin sans réseau des formes MITM_FORME et MITM_OCTET de proxy-mitm.py.
Usage : python3 -I proxy-mitm-essai-formes.py <proxy-mitm.py> <dossier de travail vide>
Lit dans proxy-mitm.py les imports et les seules fonctions basculer, reecrire_tar, alterer_forme, alterer_octet et
alterer_gzip (le serveur n'est pas lancé), puis les applique à une archive synthétique à la manière de codeload : en-tête
global pax (commentaire), un dossier racine, package.json, index.js, readme.md, licence ; gzip avec une date non nulle.
Pour chaque forme, il rejoue ce que fait prefetch-npm-deps d'une entrée git (parse/mod.rs, l. 150 à 156 et 192 à 207) avec
le tar et le gzip du poste : extraction « tar --extract --gzip --strip-components=1 » de l'archive reçue, puis archive
refaite « tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner --format=gnu -I 'gzip -n -9' --create ». Il écrit
le code et la première ligne d'erreur de l'extraction, les fichiers extraits qui diffèrent de ceux de l'archive d'origine,
et si l'archive refaite est égale, octet pour octet, à celle refaite depuis l'archive d'origine. Le tar et le gzip de la
FOD sont ceux de nixpkgs, pas ceux du poste : ce banc n'en tient pas lieu."""
import ast
import filecmp
import gzip
import io
import os
import subprocess
import sys
import tarfile

source, travail = sys.argv[1], sys.argv[2]
arbre = ast.parse(open(source, encoding="utf-8").read())
noms = ("basculer", "reecrire_tar", "alterer_forme", "alterer_octet", "alterer_gzip")
corps: list[ast.stmt] = [n for n in arbre.body if isinstance(n, (ast.Import, ast.ImportFrom))
         or (isinstance(n, ast.FunctionDef) and n.name in noms)]
espace: dict = {"suffixe_gzip": ".js", "forme_gzip": None, "octet_fixe": None}
exec(compile(ast.Module(body=corps, type_ignores=[]), source, "exec"), espace)

b = io.BytesIO()
with tarfile.open(fileobj=b, mode="w:", format=tarfile.PAX_FORMAT,
                  pax_headers={"comment": "0123456789abcdef0123456789abcdef01234567"}) as t:
    d = tarfile.TarInfo("x-0123456"); d.type, d.mode, d.mtime = tarfile.DIRTYPE, 0o755, 1500000000
    t.addfile(d)
    for nom, data in (("x-0123456/index.js", b"module.exports = n => n > 0;\n"),
                      ("x-0123456/license", b"MIT\n"),
                      ("x-0123456/package.json", b'{"name":"x","version":"1.0.0"}\n'),
                      ("x-0123456/readme.md", b"# x\n")):
        i = tarfile.TarInfo(nom); i.size, i.mode, i.mtime = len(data), 0o644, 1500000000
        t.addfile(i, io.BytesIO(data))
origine = gzip.compress(b.getvalue(), compresslevel=6, mtime=1500000000)


def recup(nom, archive):
    """Extraction puis archive refaite, comme prefetch-npm-deps ; rend (code, erreur, dossier, archive refaite)."""
    w = os.path.join(travail, nom); p = os.path.join(w, "package"); os.makedirs(p)
    r = subprocess.run(["tar", "--extract", "--gzip", "--strip-components=1", "-C", p], input=archive, capture_output=True)
    err = r.stderr.decode(errors="replace").strip().splitlines()
    if r.returncode != 0:
        return r.returncode, (err[0] if err else ""), p, None
    refait = subprocess.run(["tar", "--sort=name", "--mtime=@0", "--owner=0", "--group=0", "--numeric-owner", "--format=gnu",
                             "-I", "gzip -n -9", "--create", "-C", w, "package"], capture_output=True, check=True).stdout
    return 0, (err[0] if err else ""), p, refait


def ecarts(a, b):
    c = filecmp.dircmp(a, b)
    return sorted([f"seulement témoin : {x}" for x in c.left_only] + [f"seulement altéré : {x}" for x in c.right_only]
                  + [f"diffère : {x}" for x in c.diff_files])


_, _, p0, r0 = recup("origine", origine)
print(f"  origine : {len(origine)} octets ; extraite, fichiers {sorted(os.listdir(p0))}")
cas = [("forme", "ajout"), ("forme", "racine"), ("forme", "renomme"), ("octet", 4), ("octet", -1), ("octet", None)]
for genre, valeur in cas:
    espace["forme_gzip"] = valeur if genre == "forme" else None
    espace["octet_fixe"] = valeur if genre == "octet" else None
    if genre == "forme":
        alt = espace["alterer_gzip"](origine)
        envoye, detail = alt[0], alt[2]
        stable = espace["alterer_gzip"](origine)[0] == envoye
    elif valeur is None:  # bit au milieu du corps, comme NAB (mode sans gzip ni MITM_OCTET)
        envoye = espace["basculer"](origine, len(origine) // 2); detail = f"bit au milieu, octet {len(origine) // 2}"
        stable = True
    else:
        alt = espace["alterer_octet"](origine)
        envoye, detail = alt[0], f"position {alt[1]} sur {len(origine)} {alt[4]:#04x}->{alt[5]:#04x}"
        stable = espace["alterer_octet"](origine)[0] == envoye
    nom = f"{genre}-{valeur}"
    code, err, p, r = recup(nom, envoye)
    print(f"  {nom} : {detail} ; corps changé : {'oui' if envoye != origine else 'NON'} ; deux appels identiques : "
          f"{'oui' if stable else 'NON'} ; extraction code {code}{' « ' + err + ' »' if err else ''}")
    if code == 0:
        print(f"    fichiers extraits qui diffèrent : {ecarts(p0, p) or 'aucun'} ; archive refaite égale à celle de "
              f"l'origine : {'OUI' if r == r0 else 'non'}")
