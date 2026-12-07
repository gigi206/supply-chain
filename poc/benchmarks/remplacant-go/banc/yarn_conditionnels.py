"""Mesure YR0 (cadrage-yarn-registre.md), lecture seule : pour les 3 paquets conditionnels de Traefik webui, archive de closure
recontrôlée contre le complément, puis comparée fichier par fichier au zip de yarn (sortie de Hermeto 0.64.0).
Usage : python3 -I yarn_conditionnels.py <sortie de la façade> <deps/yarn/cache de Hermeto> <complement.json>"""
import base64, hashlib, io, json, sys, tarfile, zipfile, pathlib
out, herm, comp = map(pathlib.Path, sys.argv[1:4])
c = json.load(open(comp))
cas = [("@rolldown/binding-linux-x64-gnu", "1.2.15"), ("@unrs/resolver-binding-linux-x64-gnu", "1.11.1"), ("lightningcss-linux-x64-gnu", "1.33.0")]
for nom, v in cas:
    base = nom.rsplit("/", 1)[-1]
    tgz = out / "deps/npm" / nom / "-" / f"{base}-{v}.tgz"
    b = tgz.read_bytes()
    k = "pkg:npm/" + nom.replace("@", "%40", 1) + "@" + v if nom.startswith("@") else f"pkg:npm/{nom}@{v}"
    att = c[k]
    s512 = hashlib.sha512(b).hexdigest()
    print(nom, v, "complément:", json.dumps(att)[:160])
    print("  sha512 archive égal au complément :", s512 == att["sha512"])
    t = {}
    with tarfile.open(fileobj=io.BytesIO(b)) as tf:
        for m in tf.getmembers():
            if m.isfile():
                assert m.name.startswith("package/"), m.name
                t[m.name[len("package/"):]] = tf.extractfile(m).read()
            elif not m.isdir():
                print("  membre non ordinaire de l'archive :", m.name, m.type)
    zn = [z for z in (herm).iterdir() if z.name.startswith(nom.replace("/", "-") + "-npm-" + v + "-")]
    assert len(zn) == 1, zn
    pre = "node_modules/" + nom + "/"
    zz, autres = {}, []
    with zipfile.ZipFile(zn[0]) as zf:
        for i in zf.infolist():
            if i.is_dir():
                continue
            if i.filename.startswith(pre):
                zz[i.filename[len(pre):]] = zf.read(i)
            else:
                autres.append(i.filename)
    print("  fichiers : archive", len(t), "zip", len(zz), "hors préfixe dans le zip", autres)
    print("  mêmes chemins :", set(t) == set(zz), "; contenus égaux :", all(t[p] == zz.get(p) for p in t))
    for p in sorted(set(t) ^ set(zz)):
        print("   écart de chemin :", p)
    for p in sorted(set(t) & set(zz)):
        if t[p] != zz[p]:
            print("   contenu différent :", p)
