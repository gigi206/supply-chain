import json,sys,pathlib
T=pathlib.Path(sys.argv[1])
for f,o,fn in(("deb-nom","deb-corrige",lambda p:p.replace("distro=trixie","distro=debian-13")),
              ("rpm-nom","rpm-corrige",lambda p:p.replace("rocky_enterprise_software_foundation","rocky").replace("?","?distro=rocky-9&",1)),
              ("rpm-nom","rpm-corrige-ns",lambda p:p.replace("?","?distro=rocky-9&",1))):
    d=json.loads((T/f"{f}.json").read_text())
    for c in d["components"]: c["purl"]=fn(c["purl"])
    (T/f"{o}.json").write_text(json.dumps(d))
