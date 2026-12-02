"""Bornes restantes, septième passe (01/12/2026) : témoin sans réseau du mode gzip de proxy-mitm.py.
Usage : python3 -I proxy-mitm-essai-gzip.py <proxy-mitm.py>
Lit dans proxy-mitm.py les imports et les seules fonctions basculer et alterer_gzip (le serveur n'est pas lancé), puis les
applique à une archive npm synthétique (package.json, un fichier .js, un README) : écrit le membre touché, l'octet, les
octets qui diffèrent après décompression, si l'archive altérée se relit, et si deux appels donnent le même résultat.
(Corrigé le 02/12/2026, onzième passe : alterer_gzip lit deux variables du module, suffixe_gzip depuis la dixième passe et
forme_gzip depuis la onzième, que ce banc ne lisait pas : il échouait par NameError depuis la dixième passe, où il n'a pas
été lancé. Elles reçoivent ici leur valeur sans variable d'environnement : « .js » et None.
Précisé après la relecture indépendante : l'échec sur la version de la dixième passe est déduit ; sur celle de la onzième,
avant correction, il a été observé, NameError sur forme_gzip, sortie non journalisée.)"""
import ast
import gzip
import io
import sys
import tarfile

arbre = ast.parse(open(sys.argv[1], encoding="utf-8").read())
corps: list[ast.stmt] = [n for n in arbre.body if isinstance(n, (ast.Import, ast.ImportFrom))
                         or (isinstance(n, ast.FunctionDef) and n.name in ("basculer", "alterer_gzip"))]
espace: dict = {"suffixe_gzip": ".js", "forme_gzip": None}
exec(compile(ast.Module(body=corps, type_ignores=[]), sys.argv[1], "exec"), espace)
b = io.BytesIO()
with tarfile.open(fileobj=b, mode="w:") as t:
    for nom, data in (("package/package.json", b'{"name":"x","version":"1.0.0"}\n'),
                      ("package/src/index.js", b"module.exports = 'abcdef';\n"), ("package/README.md", b"# x\n")):
        i = tarfile.TarInfo(nom)
        i.size = len(data)
        t.addfile(i, io.BytesIO(data))
tar = b.getvalue()
r = espace["alterer_gzip"](gzip.compress(tar))
envoye, position, membre, dans, avant, apres = r
tar2 = gzip.decompress(envoye)
diff = [i for i in range(len(tar)) if tar[i] != tar2[i]]
with tarfile.open(fileobj=io.BytesIO(tar2)) as t:
    relu = [(m.name, len(t.extractfile(m).read())) for m in t.getmembers() if m.isfile()]
print(f"  membre {membre}, octet {dans}, {avant:#04x} -> {apres:#04x} ; position dans le tar {position} ; octets différents "
      f"après décompression : {diff} ; longueurs des tar égales : {'oui' if len(tar) == len(tar2) else 'NON'} ; "
      f"archive altérée relue : {relu} ; deux appels identiques : "
      f"{'oui' if espace['alterer_gzip'](gzip.compress(tar))[0] == envoye else 'NON'}")
