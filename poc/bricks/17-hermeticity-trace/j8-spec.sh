#!/usr/bin/env bash
# Brique 17, jalon J8 (voie 1, « Essai signé ») : relevé en lecture seule de spec/predicates/runtime-trace.md du dépôt
# in-toto/attestation au commit 50bf01716982 (celui de l'arbre lu par J1). Accord du propriétaire : « Lance J8
# (Recommandé) », 04/12/2026 (10:47:37Z). Prédictions : resultats/j8-predictions.md.
# Seul hôte contacté : api.github.com, par gh sans GITHUB_TOKEN (identifiants enregistrés de gh : compte du propriétaire).
# Le journal garde le sha256 du fichier, ses titres, les noms des champs avec leur numéro de ligne et les clés de
# l'exemple JSON, sans recopier le texte de la spec ; il passe par le masque d'adresses. Le fichier reste dans
# ~/.cache/supply-chain-poc/17/j8 jusqu'au convertisseur. Ni ssh, ni pod.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j8-spec.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j8
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
DEPOT=in-toto/attestation
COURT=50bf01716982
CHEMIN=spec/predicates/runtime-trace.md
mkdir -p "$T"

chrono() { printf '%s\t%s\t%s\n' "$1" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "${2:-}" >> "$R/chrono.tsv"; }
masque() { sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g'; }

principal() {
  local sha f="$T/runtime-trace.md" blob local_blob
  # P1 : résolution du commit court
  sha=$(gh api "repos/$DEPOT/commits/$COURT" --jq .sha) || { echo "KO   commit $COURT illisible"; return 1; }
  [[ $sha =~ ^[0-9a-f]{40}$ && $sha == "$COURT"* ]] || { echo "KO   résolution inattendue : $sha"; return 1; }
  echo "P1 commit $COURT résolu en $sha"
  gh api "repos/$DEPOT/commits/$sha" --jq '"     date du commit : \(.commit.committer.date)"'
  # lecture du fichier à ce commit (contenu en base64 et SHA du blob)
  gh api "repos/$DEPOT/contents/$CHEMIN?ref=$sha" > "$T/contenu.json" || { echo "KO   $CHEMIN illisible à $sha"; return 1; }
  jq -r .content "$T/contenu.json" | base64 -d > "$f" || { echo "KO   décodage"; return 1; }
  blob=$(jq -r .sha "$T/contenu.json"); local_blob=$(git hash-object --no-filters "$f")
  [ "$blob" = "$local_blob" ] && echo "OK   blob git $blob : recalculé sur le fichier décodé, égal" \
    || { echo "KO   blob annoncé $blob, recalculé $local_blob"; return 1; }
  echo "     sha256 du fichier : $(sha256sum "$f" | cut -d' ' -f1) ; $(wc -c < "$f") octets"
  echo "P2 lignes : $(wc -l < "$f")"
  echo "P3 type et version :"; grep -n -E '^Type URI:|^Version:' "$f" | cut -c1-120 | sed 's/^/     /'
  echo "P4 lignes contenant REQUIRED : $(grep -c 'REQUIRED' "$f")"
  echo "P5 ligne 241 : $(sed -n 241p "$f" | cut -c1-120)"
  echo "P6 titres de niveau 1 à 3 (hors blocs de code) :"
  python3 -I - "$f" <<'PY'
import re, sys
lignes = open(sys.argv[1], encoding="utf-8").read().split("\n")
code = False
for n, l in enumerate(lignes, 1):
    if l.startswith("```"):
        code = not code
        continue
    if not code and re.match(r"#{1,3} ", l):
        print(f"     {n}: {l[:80]}")
PY
  echo "## champs : identifiants entre accents graves, par ligne, dans « Schema » et « Fields » (hors blocs de code)"
  python3 -I - "$f" <<'PY'
import re, sys
lignes = open(sys.argv[1], encoding="utf-8").read().split("\n")
section, code = None, False
ident = re.compile(r"`([A-Za-z_][A-Za-z0-9_.\[\]]*)`")
for n, l in enumerate(lignes, 1):
    if l.startswith("```"):
        code = not code
        continue
    if code:
        continue
    m = re.match(r"(#{2,3}) (.*)", l)
    if m:
        section = m.group(2).strip()
        continue
    if section in ("Schema", "Fields"):
        noms = ident.findall(l)
        if noms:
            print(f"     {section} {n}: " + " ".join(noms))
PY
  echo "## blocs de code : langue, lignes, clés JSON (chemins, sans valeurs)"
  python3 -I - "$f" <<'PY'
import json, re, sys
lignes = open(sys.argv[1], encoding="utf-8").read().split("\n")
blocs, cur, section = [], None, None
for n, l in enumerate(lignes, 1):
    m = re.match(r"(#{2,3}) (.*)", l)
    if cur is None and m:
        section = m.group(2).strip()
    if l.startswith("```"):
        if cur is None:
            cur = {"debut": n, "langue": l[3:].strip() or "-", "section": section, "texte": []}
        else:
            cur["fin"] = n
            blocs.append(cur)
            cur = None
        continue
    if cur is not None:
        cur["texte"].append(l)

def chemins(v, p=""):
    if isinstance(v, dict):
        for k, w in v.items():
            q = f"{p}.{k}" if p else k
            yield q
            yield from chemins(w, q)
    elif isinstance(v, list):
        for w in v:
            yield from chemins(w, p + "[]")

for b in blocs:
    print(f"     bloc {b['debut']}-{b['fin']} ({b['section']}, {b['langue']})")
    try:
        d = json.loads("\n".join(b["texte"]))
        vus = []
        for c in chemins(d):
            if c not in vus:
                vus.append(c)
        print("       JSON valide ; chemins de clés : " + " ".join(vus))
    except ValueError as e:
        cles = []
        for i, l in enumerate(b["texte"], b["debut"] + 1):
            for k in re.findall(r'"([A-Za-z_][A-Za-z0-9_]*)"\s*:', l):
                cles.append(f"{k}@{i}")
        print(f"       JSON non analysable ({str(e)[:60]}) ; clés par ligne : " + " ".join(cles))
PY
  echo "P9 fichiers écrits hors du dépôt : $(find "$T" -type f | wc -l) dans $T"
}

chrono "17 J8 relevé de la spec runtime-trace"
{ echo "# j8-spec.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; principal; echo "code $?" > "$T/rc"; } 2>&1 | masque | tee "$R/j8-spec.log"
rc=$(sed 's/code //' "$T/rc")
echo "# fin (code $rc), $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j8-spec.log"
chrono "17 J8 relevé fait" "code $rc"
exit "$rc"
