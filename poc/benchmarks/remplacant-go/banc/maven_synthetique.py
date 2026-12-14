"""Projet synthétique M-B' (cadrage-maven-binaire.md, prédictions de la phase 2) : depuis la sortie JSON de `closure read` d'un
verrou Maven, écrit un réacteur (pom.xml racine + modules m01…mNN, packaging pom, sans parent) où chaque entrée de registre est
une dépendance (type jar ou pom, classifieur tiré du nom de fichier) avec l'exclusion *:*. La k-ième version d'une clé
groupe:artefact:type:classifieur va dans le module k. Écrit aussi entrees.json (chemin relatif -> sha256 du verrou).
Usage : python3 -I maven_synthetique.py <closure-read.json> <dossier de sortie>"""
import json
import pathlib
import sys
import urllib.parse
from xml.sax.saxutils import escape

lu = json.loads(pathlib.Path(sys.argv[1]).read_text())
out = pathlib.Path(sys.argv[2])
cles = {}
entrees = {}
for paquet in lu:
    for e in paquet["entries"]:
        if e["source"] != "registry":
            continue
        chemin = urllib.parse.urlsplit(e["url"]).path.split("/maven2/", 1)[1]
        p = chemin.split("/")
        g, a, v, f = ".".join(p[:-3]), p[-3], p[-2], p[-1]
        debut = f"{a}-{v}"
        if not f.startswith(debut):
            raise SystemExit(f"nom inattendu : {chemin}")
        reste = f[len(debut):]
        ext = reste.rsplit(".", 1)[1]
        classif = reste[1:-len(ext) - 1] if reste.startswith("-") else ""
        if ext not in ("jar", "pom"):
            raise SystemExit(f"extension inattendue : {chemin}")
        cles.setdefault((g, a, ext, classif), set()).add(v)
        entrees[chemin] = e["hashes"]["sha256"]
modules = {}
for (g, a, t, c), vs in sorted(cles.items()):
    for k, v in enumerate(sorted(vs)):
        modules.setdefault(k, []).append((g, a, v, t, c))
out.mkdir(parents=True)
noms = [f"m{k + 1:02d}" for k in sorted(modules)]
tete = '<project xmlns="http://maven.apache.org/POM/4.0.0"><modelVersion>4.0.0</modelVersion><groupId>closure.synthetique</groupId>'
(out / "pom.xml").write_text(tete + "<artifactId>racine</artifactId><version>0</version><packaging>pom</packaging><modules>"
                             + "".join(f"<module>{n}</module>" for n in noms) + "</modules></project>\n")
for k, n in zip(sorted(modules), noms):
    deps = []
    for g, a, v, t, c in modules[k]:
        deps.append(f"<dependency><groupId>{escape(g)}</groupId><artifactId>{escape(a)}</artifactId><version>{escape(v)}</version>"
                    + (f"<type>{t}</type>" if t != "jar" else "") + (f"<classifier>{escape(c)}</classifier>" if c else "")
                    + "<exclusions><exclusion><groupId>*</groupId><artifactId>*</artifactId></exclusion></exclusions></dependency>")
    (out / n).mkdir()
    (out / n / "pom.xml").write_text(tete + f"<artifactId>{n}</artifactId><version>0</version><packaging>pom</packaging>"
                                     + "<dependencies>" + "".join(deps) + "</dependencies></project>\n")
(out.parent / "entrees.json").write_text(json.dumps(entrees, indent=1, sort_keys=True))
print(f"{len(entrees)} entrées, {len(cles)} clés, {len(noms)} modules ; dépendances par module : "
      + " ".join(str(len(modules[k])) for k in sorted(modules)))
