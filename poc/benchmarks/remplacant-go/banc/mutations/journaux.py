"""Complément de N-mutations : le texte de chaque refus non tenu se lit-il dans un journal de banc archivé (resultats/) ?

Un texte retrouvé montre que le refus a servi au moins une fois. Un texte absent ne montre rien d'autre que son absence : plusieurs
bancs n'archivent que leur bilan. « court » : moins de 10 caractères fixes, recherche impossible.
Sensible : refus d'empreinte, de signature, de chemin, de lien ou de doublon (mots du texte), pour choisir quoi tenir d'abord.

Usage (depuis poc/benchmarks/remplacant-go) : python3 -I banc/mutations/journaux.py > resultats/mutations-go-journaux.txt
"""
import collections
import pathlib
import re

B = pathlib.Path(__file__).resolve().parents[2]
R = B / "resultats"
r46 = (R / "rejeu-final-46.log").read_text(errors="replace")
tous = "\n".join(f.read_text(errors="replace") for f in sorted(R.rglob("*")) if f.is_file() and not f.name.startswith("mutations") and f.suffix in (".txt", ".log", ".json", ".md"))
SENSIBLE = re.compile(r"digest|mismatch|differs|outside|signature|\blinks?\b|CRC|redirect|duplicate|twice|two ")
compte, lignes = collections.Counter(), []
for x in (R / "mutations-go.txt").read_text().split("## détail")[1].splitlines():
    m = re.match(r"([RAN]) (\d+) (\S+):(\d+) \[\w+\] (.*?) \| ", x + " ")
    if not m:
        continue
    v, n, f, l, texte = m.groups()
    code = "\n".join((B / "fermeture" / f).read_text().split("\n")[int(l) - 1:int(l) + 3])
    lit = re.search(r'"((?:[^"\\]|\\.)*)"', code)
    p = [y for y in (z.replace('\\"', '"').strip() for z in re.split(r"%[#+\-0-9.]*[a-zA-Z%]", lit.group(1) if lit else "")) if len(y) >= 4]
    if sum(map(len, p)) < 10:
        k = "court"
    else:
        rx = re.compile(r"[^\n]{0,300}?".join(map(re.escape, p)))
        k = "rejeu 46" if rx.search(r46) else "autre journal" if rx.search(tous) else "absent"
    s = bool(SENSIBLE.search(texte))
    compte[v, k, "sensible" if s else "autre"] += 1
    if s and k in ("absent", "court"):
        lignes.append(f"{v} {k:7} {f}:{l} {texte}")
for c, n in sorted(compte.items()):
    print(*c, n)
print(f"\n## sensibles, non tenus et sans trace : {len(lignes)}")
print("\n".join(lignes))
