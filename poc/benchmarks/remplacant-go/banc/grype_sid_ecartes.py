import json,os,pathlib,subprocess,sys,collections
H=pathlib.Path.home(); P=pathlib.Path(sys.argv[1]); G=str(H/".local/share/mise/installs/aqua-anchore-grype/0.104.1/grype")
E=dict(PATH="/usr/bin:/bin",HOME=str(P/"m"),GRYPE_DB_CACHE_DIR=str(H/".cache/supply-chain-argo-l3/cdx-temoins/grype/db"),GRYPE_DB_AUTO_UPDATE="false",GRYPE_CHECK_FOR_APP_UPDATE="false",GRYPE_DB_VALIDATE_AGE="false")
def g(f,d=""):
    r=subprocess.run(["unshare","-rn",G,f"sbom:{f}","-o","json",*(["--distro",d] if d else [])],env=E,capture_output=True,text=True); return json.loads(r.stdout)["matches"]
for cas,d in (("sid","debian:unstable"),("testing","debian:14")):
    a,b=g(P/cas/"ref.json"),{m["vulnerability"]["id"] for m in g(P/cas/"ref.json",d)}
    plus=[m for m in a if m["vulnerability"]["id"] not in b]
    print(cas,"écartés :",len(plus),"; version de Debian de l'avis :",dict(collections.Counter(m["vulnerability"]["namespace"].rsplit(":",1)[1] for m in plus)),"; état :",dict(collections.Counter(m["vulnerability"]["fix"]["state"] for m in plus)))
    for m in plus[:4]: print("  ",m["vulnerability"]["id"],m["artifact"]["name"],m["artifact"]["version"],m["vulnerability"]["namespace"],m["vulnerability"]["fix"])
