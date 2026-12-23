# Failles que Grype donne sur le SBOM rpm de Hermeto et pas sur la référence : version corrigée connue de Grype ?
import collections, json, os, pathlib, subprocess, sys
H=pathlib.Path.home(); W=pathlib.Path(sys.argv[1])
G=H/".local/share/mise/installs/aqua-anchore-grype/0.104.1/grype"
env=dict(os.environ, GRYPE_DB_CACHE_DIR=str(H/".cache/supply-chain-argo-l3/cdx-temoins/grype/db"), GRYPE_DB_AUTO_UPDATE="false", GRYPE_CHECK_FOR_APP_UPDATE="false", GRYPE_DB_VALIDATE_AGE="false")
def lire(f):
    r=subprocess.run(["unshare","-rn",str(G),f"sbom:{W/f}","--distro","rockylinux:9.7","-o","json"],env=env,capture_output=True)
    assert r.returncode==0, r.stderr[-300:]
    return json.loads(r.stdout)["matches"]
ref={m["vulnerability"]["id"] for m in lire("ref-rpm.json")}
h=lire("hermeto-rpm.json"); f={m["vulnerability"]["id"] for m in lire("facade-rpm-cyclonedx/bom.json")}
hi={m["vulnerability"]["id"] for m in h}
plus=hi-ref
print("référence",len(ref),"; Hermeto",len(hi),"; façade",len(f),"; Hermeto hors référence",len(plus),"; façade hors référence",len(f-ref),"; façade absentes de Hermeto",len(f-hi))
etat=collections.Counter(); ex=[]
vers={c["name"]:c["purl"] for c in json.loads((W/"hermeto-rpm.json").read_text())["components"]}
for m in h:
    if m["vulnerability"]["id"] in plus:
        fx=m["vulnerability"]["fix"]; etat[fx["state"]]+=1
        ex.append((m["vulnerability"]["id"],m["artifact"]["name"],"lu "+m["artifact"]["version"],"corrigé en "+",".join(fx["versions"]),"installé "+vers[m["artifact"]["name"]].split("@")[1].split("?")[0]))
print("état des avis hors référence :",dict(etat)); 
for x in ex[:6]: print("  ",x)
json.dump(ex,open(sys.argv[2],"w"))
