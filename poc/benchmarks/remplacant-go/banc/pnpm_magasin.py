"""Dispositif du banc (chapitre pnpm, PB-S et PB-F2) : magasin de pnpm face au verrou. Pour chaque entrée de `packages:` qui a un
`integrity` sha512, cherche l'empreinte (hexadécimale ou base64) dans les chemins du magasin et dans le texte de ses fichiers
d'index (.json, ou tout fichier de moins de 1 Mo sous un dossier dont le nom contient « index »). Rend aussi la répartition
des fichiers par dossier de premier niveau.
Usage : python3 -I pnpm_magasin.py <pnpm-lock.yaml> <magasin>"""
import base64, collections, os, re, sys

verrou, magasin = sys.argv[1], sys.argv[2]
t = open(verrou, encoding="utf-8").read()
partie = t.split("\npackages:\n", 1)[1].split("\nsnapshots:\n", 1)[0] if "\npackages:\n" in t else ""
sri = re.findall(r"integrity: (sha512-[A-Za-z0-9+/=]+)", partie)
hexa = {s: base64.b64decode(s[7:]).hex() for s in sri}
niveaux, chemins, textes = collections.Counter(), [], []
for racine, _, fichiers in os.walk(magasin):
    for f in fichiers:
        p = os.path.join(racine, f)
        rel = os.path.relpath(p, magasin)
        niveaux[rel.split(os.sep)[0] + ("/" + rel.split(os.sep)[1] if rel.count(os.sep) > 1 else "")] += 1
        chemins.append(rel)
        if (f.endswith(".json") or "index" in rel) and os.path.getsize(p) < 1 << 20:
            try:
                textes.append(open(p, encoding="utf-8", errors="replace").read())
            except OSError:
                pass
tous = "\n".join(chemins)
texte = "\n".join(textes)
par_chemin = sum(1 for s in sri if hexa[s] in tous or hexa[s][:64] in tous)
par_texte = sum(1 for s in sri if s in texte or s[7:] in texte or hexa[s] in texte)
print(f"PB-S : {len(sri)} integrity sha512 au verrou ; {len(chemins)} fichiers ; trouvées par chemin : {par_chemin} ; "
      f"dans le texte des index ({len(textes)} fichiers lus) : {par_texte}")
print("  répartition : " + " ; ".join(f"{k} {v}" for k, v in sorted(niveaux.items(), key=lambda x: -x[1])[:8]))
