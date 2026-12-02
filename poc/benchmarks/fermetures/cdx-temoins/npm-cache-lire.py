# Bornes restantes, neuvième passe (02/12/2026) : lecture d'un cache npm (_cacache) produit par prefetch-npm-deps, sans
# npm et sans réseau. Les entrées de l'index (index-v5, une ligne « <empreinte>\t<json> » par écriture) donnent la clé,
# l'intégrité et les métadonnées ; le contenu est au chemin tiré de l'intégrité (content-v2/<algo>/<hex en 2/2/reste>).
# Usage :
#   python3 -I npm-cache-lire.py <cache> packument <nom>
#       nombre de clés de packuments (make-fetch-happen:request-cache:https://registry.npmjs.org/…), entrées de la clé du
#       nom donné, et pour chacune : en-tête accept des métadonnées s'il y en a, versions du document ;
#   python3 -I npm-cache-lire.py <cache> membre <morceau de clé> <suffixe de membre>
#       entrées dont la clé contient le morceau donné, et pour chacune : intégrité (préfixe), taille, sha512 du contenu
#       (préfixe), puis sha256 et taille du premier membre de l'archive tar.gz dont le nom finit par le suffixe donné.
import base64
import gzip
import hashlib
import io
import json
import pathlib
import sys
import tarfile

cache = pathlib.Path(sys.argv[1])
mode = sys.argv[2]


def entrees():
    for f in sorted((cache / "index-v5").rglob("*")):
        if not f.is_file():
            continue
        for ligne in f.read_text().splitlines():
            if "\t" not in ligne:
                continue
            try:
                yield json.loads(ligne.split("\t", 1)[1])
            except ValueError:
                continue


def contenu(integrite):
    algo, b = integrite.split()[0].split("-", 1)
    h = base64.b64decode(b).hex()
    return (cache / "content-v2" / algo / h[:2] / h[2:4] / h[4:]).read_bytes()


tout = [e for e in entrees() if e.get("integrity")]
if mode == "packument":
    nom = sys.argv[3]
    # (note du 02/12/2026, dixième passe : ce compte prend toutes les clés sous registry.npmjs.org, archives comprises
    #  (chemin en /-/), et pas seulement les packuments. Pour le verrou NR de la neuvième passe, aucune archive n'y était
    #  prise : 63 est bien le nombre de packuments. Journal n-bornes11-relecture-2, R1. Le compte est laissé tel quel, des
    #  journaux en dépendent)
    pref = "make-fetch-happen:request-cache:https://registry.npmjs.org/"
    cles = sorted({e["key"] for e in tout if e["key"].startswith(pref)})
    print(f"clés de packuments : {len(cles)}")
    for e in [e for e in tout if e["key"] == pref + nom]:
        meta = e.get("metadata") or {}
        accept = ((meta.get("reqHeaders") or {}).get("accept")) or "absent"
        doc = json.loads(contenu(e["integrity"]))
        print(f"entrée {nom} : accept « {accept[:40]} » ; versions {' '.join(sorted((doc.get('versions') or {}).keys()))} ; "
              f"dist-tags {json.dumps(doc.get('dist-tags'))}")
elif mode == "membre":
    morceau, suffixe = sys.argv[3], sys.argv[4]
    for e in [e for e in tout if morceau in e["key"]]:
        c = contenu(e["integrity"])
        ligne = (f"entrée : intégrité {e['integrity'][:16]}… ; taille {len(c)} ; sha512 du contenu "
                 f"{hashlib.sha512(c).hexdigest()[:16]}…")
        try:
            with tarfile.open(fileobj=io.BytesIO(gzip.decompress(c))) as t:
                m = next((m for m in t.getmembers() if m.isfile() and m.name.endswith(suffixe)), None)
                if m is None:
                    ligne += f" ; aucun membre en « {suffixe} »"
                else:
                    f = t.extractfile(m)
                    d = f.read() if f is not None else b""
                    ligne += f" ; membre {m.name} : {len(d)} octets, sha256 {hashlib.sha256(d).hexdigest()[:16]}…"
        except (OSError, tarfile.TarError) as x:
            ligne += f" ; archive illisible ({type(x).__name__})"
        print(ligne)
else:
    sys.exit(f"mode inconnu : {mode}")
