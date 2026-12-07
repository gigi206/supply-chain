"""Lecture seule du cache de npm face au verrou d'origine d'un vrai cas (cadrage-npm-binaire.md, NB-V, NB-VM, NB-VW).

Chaque entrée https du verrou (registre ou non) est cherchée dans content-v2 par son integrity ; ses octets sont comparés
à nous/deps/npm (forme à plat) ou à nous/deps/npm-url/<sha256(url)[:16]>/<nom du fichier de l'URL>. Les entrées git sont
comptées à part. Les clés d'index-v5 dont l'URL est donnée par --cle sont relevées avec leur integrity.
Usage : python3 -I npm_vrais_lire.py <_cacache> <package-lock.json> <nous/deps> [--cle <url>]
"""
import base64, hashlib, json, pathlib, sys

cache, verrou, nous = (pathlib.Path(x) for x in sys.argv[1:4])
cle = sys.argv[sys.argv.index("--cle") + 1] if "--cle" in sys.argv else None
contenu = {}
fichiers = [f for f in (cache / "content-v2").rglob("*") if f.is_file()] if (cache / "content-v2").is_dir() else []
for f in fichiers:
    b = f.read_bytes()
    for a in ("sha512", "sha384", "sha256", "sha1"):
        contenu[a + "-" + base64.b64encode(hashlib.new(a, b).digest()).decode()] = f
reg, url, git, trouves, egaux, absents = 0, 0, 0, 0, 0, []
for k, v in json.loads(verrou.read_text())["packages"].items():
    r = v.get("resolved", "")
    if not k or not r:
        continue
    if r.startswith(("git+", "git:", "github:")):
        git += 1
        continue
    if not r.startswith("https://"):
        continue
    nom = v.get("name") or k.split("node_modules/")[-1]
    est_reg = r.startswith(("https://registry.npmjs.org/", "https://registry.yarnpkg.com/"))
    reg += est_reg
    url += not est_reg
    f = None
    for i in v.get("integrity", "").split():
        f = f or contenu.get(i)
    if f is None:
        absents.append(f"{k} ({'registre' if est_reg else 'https'}{'' if v.get('integrity') else ', sans integrity'})")
        continue
    trouves += 1
    if est_reg:
        ref = nous / "npm" / (nom.lstrip("@").replace("/", "-") + "-" + v["version"] + ".tgz")
    else:
        ref = nous / "npm-url" / hashlib.sha256(r.encode()).hexdigest()[:16] / r.rsplit("/", 1)[-1]
    egaux += ref.is_file() and ref.read_bytes() == f.read_bytes()
print(f"entrées https du verrou : {reg} du registre, {url} hors registre ; git : {git} ; content-v2 : {len(fichiers)} fichiers")
print(f"trouvées par integrity : {trouves} ; égales à nous/deps : {egaux} ; absentes : {len(absents)} {absents}")
if cle:
    n = 0
    for f in (cache / "index-v5").rglob("*") if (cache / "index-v5").is_dir() else []:
        if not f.is_file():
            continue
        for ligne in f.read_text().splitlines():
            if "\t" not in ligne:
                continue
            e = json.loads(ligne.split("\t", 1)[1])
            if cle in e.get("key", ""):
                n += 1
                b = (contenu.get(e.get("integrity", "")) or pathlib.Path("/nonexistent"))
                print(f"index-v5 : clé {e['key']} ; integrity {e.get('integrity', '')[:20]}… ; contenu présent {b.is_file()}")
    print(f"index-v5 à la clé de l'URL : {n}")
