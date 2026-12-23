import json,sys,pathlib
W,T=map(pathlib.Path,sys.argv[1:3])
for f,o in(("f-deb","deb"),("f-rpm","rpm")):
    d=json.loads((W/f/"bom.json").read_text()); print(o,"noms CycloneDX :",[c["name"] for c in d["components"][:3]])
    for c in d["components"]: c["name"]=c["name"].rsplit("/",1)[-1]
    (T/f"{o}-nom.json").write_text(json.dumps(d))
    s=json.loads((W/f/"bom.spdx.json").read_text())
    for p in s["packages"]: p["name"]=p["name"].rsplit("/",1)[-1]
    (T/f"{o}-nom-spdx.json").write_text(json.dumps(s))
    if o=="rpm":
        for c in d["components"]: c["purl"]=c["purl"].replace("rocky_enterprise_software_foundation","rocky")
        (T/"rpm-nom-rocky.json").write_text(json.dumps(d))
