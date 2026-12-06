# Chantier d'auto-amorçage, OpenPGP (second commit après C4 et C5) : insère dans variante_openpgp de rejeu-bloc.sh les remplacements
# du second passage dans la couche racine de la graine (décision O, « Graine (Reco.) », 2026-12-05T21:18:03Z) :
#   OCI (1), DEB_M (1), $OCI/library/debian (3), assertion de couche() (1) : les six de C5 (c45-predictions.md, point 5) ; écart
#   au dessin de C5 : l'assertion est conditionnée au manifeste de la graine (deux couches, racine en tête), et exige une couche
#   unique sinon, car couche() lit aussi l'artefact du deb à la ligne 186 des préalables (une couche) ;
#   liste tar -t des préalables sans le ./ de tête (1) : noms de la couche racine en ./, constat de c45-predictions.md (ligne 97).
# Un seul outil pour les deux usages : le banc (openpgp-banc.sh, sur une copie) et, après l'accord, le second commit (sur le fichier
# du dépôt). La valeur de DEB_M est lue dans openpgp-go-4.sh, jamais recopiée.
# Usage : python3 -I openpgp-inserer.py <rejeu-bloc.sh à modifier en place> <openpgp-go-4.sh>
import re
import sys

cible, opgp = sys.argv[1], sys.argv[2]
t = open(cible, encoding="utf-8").read()
o = open(opgp, encoding="utf-8").read()

m = re.findall(r"^DEB_M=([0-9a-f]{64})$", o, re.M)
assert len(m) == 1, f"DEB_M : {len(m)} ligne(s) dans {opgp}"
deb_m = m[0]

debut = t.index("variante_openpgp() {")
fin = t.index("\n}\n", debut)
assert t.count("variante_openpgp() {") == 1, "variante_openpgp : définition non unique"
assert "sbuild-debian13" not in t[debut:fin], "variante_openpgp porte déjà les remplacements de la graine"

ancre = '  if bash -n "$v"; then echo "OK   variante d\'openpgp-go-4.sh : syntaxe"'
assert t.count(ancre) == 1, f"ancre : {t.count(ancre)} occurrence(s)"
assert debut < t.index(ancre) < fin, "ancre hors de variante_openpgp"

ajout = (
    "  # C5 de la 16 (décision O, « Graine (Reco.) ») : second passage dans la couche racine de la graine, à la place de l'amorce ;\n"
    "  # les noms de la couche racine commencent par ./ (tar -t) : retirés de la liste lue par les préalables (openpgp-predictions.md)\n"
    "  remplacer_texte \"$v\" 'OCI=$HOME/.cache/supply-chain-poc/08/telechargements/oci/amont' \"OCI=${GRAINE_OCI%/*}\" 1\n"
    f"  remplacer_texte \"$v\" 'DEB_M={deb_m}' \"DEB_M=${{GRAINE#sha256:}}\" 1\n"
    "  remplacer_texte \"$v\" '$OCI/library/debian' '$OCI/sbuild-debian13' 3\n"
    "  remplacer_texte \"$v\" 'assert len(j[\"layers\"]) == 1, \"une seule couche attendue\"' "
    "\"assert (len(j[\\\"layers\\\"]) == 2 and j[\\\"layers\\\"][0][\\\"digest\\\"] == \\\"$RACINE_GRAINE\\\") "
    "if m == \\\"${GRAINE#sha256:}\\\" else len(j[\\\"layers\\\"]) == 1, "
    "\\\"couche racine en tête pour la graine, couche unique sinon\\\"\" 1\n"
    "  remplacer_texte \"$v\" 't=$(tar -tf \"$OCI/sbuild-debian13/blobs/sha256/$l\")' "
    "'t=$(tar -tf \"$OCI/sbuild-debian13/blobs/sha256/$l\" | sed \"s#^[.]/##\")' 1\n"
)
t = t.replace(ancre, ajout + ancre, 1)
open(cible, "w", encoding="utf-8").write(t)
print(f"OK   7 lignes insérées dans variante_openpgp de {cible.rsplit('/', 1)[-1]} (DEB_M lu : {deb_m[:12]})")
