#!/usr/bin/env python3
# Brique 16, Ubuntu 24.04, racine Debian 13 : manifeste attendu, calculé depuis les couches déjà mesurées (journaux des bancs).
# Contrôle : la même formule doit redonner les manifestes publiés de noble (4f4bc2bc) et de Debian 12 (5b257f00).
# Usage (racine du dépôt) : python3 -I poc/bricks/16-matrice-complete/u24-r13-manifeste.py
import hashlib
def man(l1,s1,l2,s2):
    cfg='{"architecture":"amd64","config":{"Env":["PATH=/usr/sbin:/usr/bin:/sbin:/bin","HOME=/w/home"]},"os":"linux","rootfs":{"type":"layers","diff_ids":["sha256:%s","sha256:%s"]}}'%(l1,l2)
    c=hashlib.sha256(cfg.encode()).hexdigest()
    m='{"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"mediaType":"application/vnd.oci.image.config.v1+json","digest":"sha256:%s","size":%d},"layers":[{"mediaType":"application/vnd.oci.image.layer.v1.tar","digest":"sha256:%s","size":%d},{"mediaType":"application/vnd.oci.image.layer.v1.tar","digest":"sha256:%s","size":%d}]}'%(c,len(cfg),l1,s1,l2,s2)
    return hashlib.sha256(m.encode()).hexdigest()
import re,sys
def lire(p):
    t=open(p,encoding='utf-8').read()
    m=re.search(r'couche racine sha256:([0-9a-f]{64}) \((\d+) octets\) ; couche du chroot sha256:([0-9a-f]{64}) \((\d+) octets\).*?manifeste sha256:([0-9a-f]{64})',t); return m.groups()
R='poc/bricks/16-matrice-complete/resultats/'
u=lire(R+'u24-t-banc.log'); d=lire(R+'d12-t-banc.log')
for n,x in(('noble publié',u),('debian12 publié',d)): print(n,man(x[0],int(x[1]),x[2],int(x[3])),'=',x[4],man(x[0],int(x[1]),x[2],int(x[3]))==x[4])
print('prédit',man(d[0],int(d[1]),u[2],int(u[3])),d[0],d[1],u[2],u[3])
