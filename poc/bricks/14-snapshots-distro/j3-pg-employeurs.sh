#!/usr/bin/env bash
# Brique 14, J3 : employeurs de la Core Team de PostgreSQL, relus hors ligne dans la page des contributeurs téléchargée par
# j3-pulp-lecture.sh lecture (« Lance la lecture », 2026-12-03T09:45:23Z). Ni nom ni adresse n'est écrit : seulement, pour chaque
# membre, le texte qui suit l'adresse (employeur et lieu), coupé à 40 caractères.
# Puis, dans la page de sécurité téléchargée, les lignes citant une CVE de 2026 et celles corrigées en 17.12.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-pg-employeurs.sh > poc/bricks/14-snapshots-distro/resultats/j3-pg-employeurs.log 2>&1
set -euo pipefail
export LC_ALL=C
W=$(find "$HOME/.cache/supply-chain-poc/14" -maxdepth 1 -type d -name 'pulp-lecture-2*' | sort | tail -1)
echo "# j3-pg-employeurs.sh, début $(date -u +%FT%TZ)"
python3 -I - "$W/pg-community_contributors_" <<'PY'
import html, re, sys
t = open(sys.argv[1], encoding='utf-8', errors='replace').read()
i = t.find('Core Team'); seg = t[i:i + 20000]; fin = seg.find('Major Contributors'); seg = seg[:fin if fin > 0 else len(seg)]
m = []
for r in re.findall(r'<tr>(.*?)</tr>', seg, re.S):
    c = re.findall(r'<td[^>]*>(.*?)</td>', r, re.S)
    if not c: continue
    x = ' '.join(html.unescape(re.sub(r'<[^>]+>', ' ', c[0])).split())
    if ')' in x: m.append(x.split(')', 1)[1].strip()[:40])
print(f"membres de la Core Team : {len(m)}")
for x in m: print(f"  après l'adresse : {x}")
print(f"premiers mots distincts (indice d'employeurs distincts) : {len({x.split()[0] for x in m if x})}")
PY
echo "## page de sécurité : CVE de 2026 et version corrigée"
python3 -I - "$W/pg-support_security_" <<'PY'
import html, re, sys
t = open(sys.argv[1], encoding='utf-8', errors='replace').read()
n = c = 0
for r in re.findall(r'<tr>(.*?)</tr>', t, re.S):
    x = [' '.join(html.unescape(re.sub(r'<[^>]+>', ' ', y)).split()) for y in re.findall(r'<td[^>]*>(.*?)</td>', r, re.S)]
    if not x or not re.search(r'CVE-2026-\d+', x[0]): continue
    n += 1
    if len(x) > 2 and '17.12' in x[2]: c += 1
print(f"lignes du tableau citant une CVE de 2026 : {n} ; dont corrigées en 17.12 (colonne « Fixed ») : {c}")
PY
echo "# fin $(date -u +%FT%TZ)"
