"""Bornes restantes, septième passe (01/12/2026) : contrôle d'une archive npm altérée en gzip valide, face à la référence.
Usage : python3 -I npm-gzip-controle.py <archive de référence> <archive altérée> <intégrité du verrou (jeton sha512-…)>
Écrit, sans rien changer : pour chaque archive, sa longueur, si gzip la décompresse en entier et si tarfile la lit ; la
liste des membres (noms, tailles) comparée ; les octets qui diffèrent entre les deux tar décompressés, avec le membre où
ils tombent et s'ils sont dans un en-tête ou dans les données ; l'empreinte sha512 de chaque archive face au verrou."""
import base64
import gzip
import hashlib
import io
import sys
import tarfile

ref_chemin, alt_chemin, integrite = sys.argv[1:4]
attendu = base64.b64decode(integrite.partition("-")[2]).hex() if integrite.startswith("sha512-") else None


def lire(chemin, nom):
    brut = open(chemin, "rb").read()
    try:
        tar = gzip.decompress(brut)
        gz = "oui"
    except (OSError, EOFError) as e:
        print(f"  {nom} : {len(brut)} octets ; gzip : NON ({type(e).__name__})")
        return brut, None, None
    try:
        with tarfile.open(fileobj=io.BytesIO(tar), mode="r:") as t:
            membres = [(m.name, m.size, m.offset, m.offset_data, m.isfile()) for m in t.getmembers()]
        tf = "oui"
    except tarfile.TarError as e:
        membres, tf = None, f"NON ({type(e).__name__})"
    s = hashlib.sha512(brut).hexdigest()
    print(f"  {nom} : {len(brut)} octets ; gzip décompresse en entier : {gz} ({len(tar)} octets) ; tarfile lit : {tf} ; "
          f"{len(membres) if membres else 0} membres ; sha512 égal au verrou : {'oui' if s == attendu else 'non'}")
    return brut, tar, membres


_, ref_tar, ref_m = lire(ref_chemin, "référence")
_, alt_tar, alt_m = lire(alt_chemin, "altérée")
if ref_tar is None or alt_tar is None or ref_m is None or alt_m is None:
    sys.exit(0)
print(f"  membres (nom, taille, position) identiques : {'oui' if ref_m == alt_m else 'NON'} ; longueur des tar égale : "
      f"{'oui' if len(ref_tar) == len(alt_tar) else 'NON'}")
diff = [i for i in range(min(len(ref_tar), len(alt_tar))) if ref_tar[i] != alt_tar[i]]
print(f"  octets différents entre les tar décompressés : {len(diff)}")
for i in diff[:5]:
    ou = "hors membre"
    for nom, taille, debut, donnees, regulier in ref_m:
        if debut <= i < donnees:
            ou = f"en-tête de {nom}"
        elif donnees <= i < donnees + taille:
            ou = f"données de {nom}, octet {i - donnees} sur {taille}"
    print(f"    position {i} : {ref_tar[i]:#04x} -> {alt_tar[i]:#04x} ; {ou}")
