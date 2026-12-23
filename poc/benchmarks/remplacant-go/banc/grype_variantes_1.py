import json,sys,pathlib,re
W,T=map(pathlib.Path,sys.argv[1:3])
s=json.loads((W/"f-lodash/bom.spdx.json").read_text())
a=json.loads(json.dumps(s)); a["packages"][0]["name"]="depot"; (T/"lodash-racine-depot.json").write_text(json.dumps(a))
a=json.loads(json.dumps(s)); a["packages"][1]["name"]="autre"; (T/"lodash-paquet-autre.json").write_text(json.dumps(a))
def purl(f,fn,out):
    d=json.loads((W/f).read_text())
    for c in d["components"]: c["purl"]=fn(c["purl"])
    (T/out).write_text(json.dumps(d))
purl("f-deb/bom.json",lambda p:p.replace("distro=trixie","distro=debian-13"),"deb-13.json")
purl("f-deb/bom.json",lambda p:re.sub(r"&distro=trixie","",p),"deb-sans.json")
purl("f-rpm/bom.json",lambda p:p.replace("rocky_enterprise_software_foundation","rocky").replace("?","?distro=rocky-9&",1),"rpm-rocky9.json")
purl("f-rpm/bom.json",lambda p:p.replace("rocky_enterprise_software_foundation","redhat").replace("?","?distro=rhel-9&",1),"rpm-rhel9.json")
d=json.loads((W/"f-deb/bom.json").read_text()); print([c["purl"] for c in d["components"] if re.search("binutils|/perl|libc6|openssl|libxml2",c["purl"])][:12])
