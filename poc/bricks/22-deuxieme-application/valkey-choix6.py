#!/usr/bin/env python3
"""Brique 22, étape C, complément du choix 6. Hôte seul, sans réseau (lancer sous unshare -rn). Aucun binaire de valkey n'est exécuté.

Prédit :
  1 l'expression du détecteur de valkey de Syft 1.46.0 (lue dans ses sources) ne trouve rien dans notre binaire : 0
  2 l'option +sbom-cataloger ne change rien au SBOM de caddy
  3 aujourd'hui, le garde-fou de scanner.sh (au moins une PURL versionnée) laisse passer l'image de valkey sans que valkey soit vu : 1 PURL
  4 un SBOM dans l'image qui nomme aussi la glibc et les bibliothèques embarquées : la glibc ancienne (2.41-12) donne au moins un avis ;
    pour les versions réelles, aucune prédiction, le compte est relevé
Usage : python3 -I valkey-choix6.py <dossier 22 du cache> <dossier de travail, absent> <base Grype> <syft> <grype>
"""
import json
import os
import re
import subprocess
import sys
import tarfile

c, w, base, syft, grype = sys.argv[1:]
env = {"PATH": "/usr/bin:/bin", "HOME": w, "SYFT_CHECK_FOR_APP_UPDATE": "false", "GRYPE_CHECK_FOR_APP_UPDATE": "false", "GRYPE_DB_AUTO_UPDATE": "false",
       "GRYPE_DB_VALIDATE_AGE": "false", "GRYPE_DB_CACHE_DIR": base}
OPTION = ["--select-catalogers", "+sbom-cataloger"]
ko = 0


def jouer(*a):
    r = subprocess.run(a, env=env, capture_output=True, text=True, check=False)
    if r.returncode:
        sys.exit(f"KO {a[0]} : {r.returncode} {r.stderr[:300]}")


def dire(nom, tenu, vu):
    global ko
    ko += not tenu
    print(("OK   " if tenu else "KO   ") + f"{nom} : {vu}")


def scan(source, sortie, *options):
    jouer(syft, "scan", source, *options, "-o", f"cyclonedx-json={sortie}", "-q")
    return open(sortie).read()


def paquets(texte):
    return sorted((x["name"], x.get("version", ""), x.get("purl", ""), x.get("cpe", "")) for x in json.loads(texte).get("components", []) if x["type"] not in ("file", "operating-system"))


os.makedirs(w)
b = open(f"{c}/t-construire-valkey/racine/usr/bin/valkey-server", "rb").read()
n = len(re.findall(rb"[^\d](\d+.\d+\.\d+)buildkitsandbox-\d+", b))
dire("1 détecteur de Syft 1.46.0 sur notre binaire", n == 0, n)
with tarfile.open(f"{c}/t-construire-valkey/sortie/image.tar") as t:
    t.extractall(w + "/valkey", filter="data")
# caddy : image df740531 de la brique 21, gardée dans le cache (lecture seule)
caddy = f"{c}/../21/caddy-b3/oci"
if "df740531e3808c91a6e6314b4d8d386dff4ce0a205b5df25f3f57718ebd73c54" not in open(caddy + "/index.json").read():
    sys.exit("KO image de caddy inattendue")
sans, avec = scan(f"oci-dir:{caddy}", w + "/caddy-sans.json"), scan(f"oci-dir:{caddy}", w + "/caddy-avec.json", *OPTION)
dire("2 caddy, paquets vus sans puis avec l'option", paquets(sans) == paquets(avec) != [], f"{len(paquets(sans))} et {len(paquets(avec))}, " + ("mêmes" if paquets(sans) == paquets(avec) else "différents"))
v = scan(f"oci-dir:{w}/valkey", w + "/valkey.json")
purls = re.findall(r'"purl": *"(pkg:[^"@]+@[^"]*)"', v)
dire("3 garde-fou de scanner.sh sur l'image de valkey, PURL versionnées", len(purls) == 1 and "valkey" not in purls[0], purls)


def bom(glibc):
    G = "pkg:generic/{}@{}"
    L = [("valkey", "9.2.2", G, "lfprojects:valkey"), ("lua", "5.1.5", G, "lua:lua"), ("jemalloc", "5.3.0", G, "jemalloc:jemalloc"), ("lz4", "1.10.0", G, "lz4_project:lz4"),
         ("libc6", glibc, "pkg:deb/debian/{}@{}?arch=amd64&distro=debian-13&upstream=glibc", None)]
    r = []
    for n, x, p, z in L:
        k = {"type": "library", "bom-ref": n, "name": n, "version": x, "purl": p.format(n, x.replace("+", "%2B"))}
        if z:
            k["cpe"] = f"cpe:2.3:a:{z}:{x}:*:*:*:*:*:*:*"
        r.append(k)
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "version": 1, "components": r}


for nom, glibc in (("glibc ancienne", "2.41-12"), ("versions réelles", "2.41-12+deb13u4")):
    d = f"{w}/{glibc}"
    os.makedirs(d + "/racine/usr/share/sbom")
    json.dump(bom(glibc), open(d + "/racine/usr/share/sbom/valkey.cdx.json", "w"))
    p = paquets(scan(f"dir:{d}/racine", d + "/sbom.json", *OPTION))
    json.dump({**bom(glibc), "components": [{"type": "library", "name": a, "version": e, "purl": f, **({"cpe": g} if g and f.startswith("pkg:generic/") else {})} for a, e, f, g in p]}, open(d + "/fusion.json", "w"))
    jouer(grype, f"sbom:{d}/fusion.json", "-o", "json", "--file", d + "/grype.json", "-q")
    m = json.load(open(d + "/grype.json"))["matches"]
    par = {x[0]: sorted(f"{y['vulnerability']['id']} {y['vulnerability']['severity']} {y['vulnerability']['fix']['state']}" for y in m if y["artifact"]["name"] == x[0]) for x in p}
    if glibc == "2.41-12":
        dire("4 glibc 2.41-12, avis", len(par.get("libc6", [])) >= 1, len(par.get("libc6", [])))
    print(f"  {nom} : " + " ; ".join(f"{k} {len(z)}" for k, z in par.items()))
    if glibc != "2.41-12":
        for k, z in par.items():
            for y in z:
                print(f"    {k} : {y}")
print(f"bilan : {ko} KO")
sys.exit(ko != 0)
