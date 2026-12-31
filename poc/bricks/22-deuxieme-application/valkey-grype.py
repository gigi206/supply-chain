# Brique 22 (cadrage) : sous quelle forme Grype reconnaît-il valkey dans un SBOM ? Hors ligne, base déjà sur l'hôte, SBOM écrits à la main.
# Usage : python3 -I valkey-grype.py <dossier de travail contenant db/6/vulnerability.db>
import json,os,sqlite3,subprocess,sys
R=os.path.dirname(os.path.abspath(__file__)); T=os.path.abspath(sys.argv[1])
b=sqlite3.connect('file:'+T+'/db/6/vulnerability.db?mode=ro',uri=True).execute('select build_timestamp from db_metadata').fetchone()[0]
print('base Grype du',b)
print(subprocess.run(['mise','exec','--','grype','version'],cwd=R,capture_output=True,text=True).stdout.split('\n')[1].strip())
env=dict(os.environ,GRYPE_DB_CACHE_DIR=T+'/db',GRYPE_DB_AUTO_UPDATE='false',GRYPE_CHECK_FOR_APP_UPDATE='false',GRYPE_DB_VALIDATE_AGE='false')
F={'cpe lfprojects':(None,'cpe:2.3:a:lfprojects:valkey:%s:*:*:*:*:*:*:*'),
'cpe linuxfoundation':(None,'cpe:2.3:a:linuxfoundation:valkey:%s:*:*:*:*:*:*:*'),
'cpe valkey-io':(None,'cpe:2.3:a:valkey-io:valkey:%s:*:*:*:*:*:*:*'),
'purl github':('pkg:github/valkey-io/valkey@%s',None),
'purl bitnami':('pkg:bitnami/valkey@%s',None),
'purl generic':('pkg:generic/valkey@%s',None),
'purl github + cpe lfprojects':('pkg:github/valkey-io/valkey@%s','cpe:2.3:a:lfprojects:valkey:%s:*:*:*:*:*:*:*')}
for v in ('8.0.0','9.2.1'):
  for n,(p,c) in F.items():
    o={"type":"application","name":"valkey","version":v,"bom-ref":"v"}
    if p:o['purl']=p%v
    if c:o['cpe']=c%v
    f=T+'/sbom.json'; json.dump({"bomFormat":"CycloneDX","specVersion":"1.6","version":1,"components":[o]},open(f,'w'))
    r=subprocess.run(['mise','exec','--','grype','sbom:'+f,'-o','json','-q'],cwd=R,env=env,capture_output=True,text=True)
    try:m=json.loads(r.stdout)['matches']
    except Exception: print(v,n,'code',r.returncode,'illisible',r.stderr[:200].replace(os.environ['HOME'],'~'));continue
    ids=sorted({x['vulnerability']['id'] for x in m}); print(v,'|',n,'| code',r.returncode,'|',len(ids),'avis',ids[:3])
