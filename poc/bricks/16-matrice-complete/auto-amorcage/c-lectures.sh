#!/usr/bin/env bash
# Chantier d'auto-amorçage, C (préparation à sec de la cascade, demandée par le conseiller) : hôte seul, dépôt seul, aucune requête,
# ni Zot, ni pod, ni VM, ni clé. Deux relevés :
#   1. citations de l'amorce : union des motifs (digest entier, préfixe 7378260c, étiquette trixie-20261104, @AMORCE@, AMORCE=,
#      DEB_M=, DEBIAN_IMAGE=) dans tout le dépôt hors .git et hors de ce dossier ; une classe automatique par fichier (résultat,
#      fichier signé, gabarit, script, porte, document) ; les scripts sont classés à la main dans c-cadrage.md ;
#   2. fermeture transitive des épingles : à partir des bundles des tâches qui portent l'image d'amorce (fichiers signés qui la
#      citent), les fichiers qui citent un de ces bundles (préfixe de 8), puis les bundles de ces fichiers s'ils sont signés
#      (tables F_* de rejeu-bloc.sh : fichier|dépôt|sha256 du fichier|bundle), jusqu'au point fixe.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/c-lectures.sh   (journal : c-lectures.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/c-lectures.log
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
AM=$(sed -n 's/^DEB_M=\([0-9a-f]\{64\}\)$/\1/p' "$repo/poc/bricks/07d-deb-go126/openpgp-go-4.sh")
{
  echo "# c-lectures.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"
  [ -n "$AM" ] || { echo "KO   valeur vide : AM"; exit 1; }
  python3 -I - "$repo" "$AM" <<'PY'
import os, re, sys
repo, am = sys.argv[1:3]
EXCL = os.path.join("poc", "bricks", "16-matrice-complete", "auto-amorcage")
MOTIFS = [("digest", am), ("prefixe", am[:8]), ("etiquette", "trixie-20261104"), ("@AMORCE@", "@AMORCE@"),
          ("AMORCE=", "AMORCE="), ("DEB_M=", "DEB_M="), ("DEBIAN_IMAGE=", "DEBIAN_IMAGE=")]
textes = {}
for d, sous, fichiers in os.walk(repo):
    sous[:] = [s for s in sous if s not in (".git", ".claude")]   # .claude : worktrees des autres sessions (passage 1)
    rel_d = os.path.relpath(d, repo)
    if rel_d == EXCL or rel_d.startswith(EXCL + os.sep): sous[:] = []; continue
    for f in fichiers:
        p = os.path.join(d, f)
        if os.path.islink(p) or not os.path.isfile(p): continue
        try: textes[os.path.relpath(p, repo)] = open(p, encoding="utf-8").read()
        except (UnicodeDecodeError, OSError): pass
print("fichiers texte lus : %d (hors .git, .claude et %s)" % (len(textes), EXCL))
def classe(r, t):
    if "/resultats/" in r: return "resultat"
    if r.endswith(".signee.yaml"): return "signe"
    if r.endswith((".yaml", ".yml")) and "@AMORCE@" in t: return "gabarit"
    if r.endswith((".sh", ".py")): return "script"
    if r.endswith((".rego", ".yml", ".yaml")): return "porte-ou-config"
    return "document"
# DEB_M= et AMORCE= seuls sont trop larges (DEB_M sert aussi ailleurs) : retenus s'ils citent l'amorce sur la même ligne
def cite(t):
    vus = []
    for nom, m in MOTIFS:
        if nom in ("AMORCE=", "DEB_M=", "DEBIAN_IMAGE="):
            if any(m in l and (am[:8] in l or "trixie-20261104" in l) for l in t.split("\n")): vus.append(nom)
        elif nom == "@AMORCE@":
            if m in t: vus.append(nom)
        elif m in t: vus.append(nom)
    return vus
cit = {r: cite(t) for r, t in textes.items()}
cit = {r: v for r, v in cit.items() if v}
par = {}
for r, v in cit.items(): par.setdefault(classe(r, textes[r]), []).append(r)
print("## 1. citations de l'amorce : %d fichiers" % len(cit))
for c in ["signe", "gabarit", "porte-ou-config", "script", "document", "resultat"]:
    l = sorted(par.get(c, []))
    print("classe %-16s %3d" % (c, len(l)))
    if c == "resultat":
        b = {}
        for r in l: b.setdefault(r.split("/")[2] if r.startswith("poc/bricks/") else r.split("/")[0], []).append(r)
        for k in sorted(b): print("  %-24s %3d" % (k, len(b[k])))
    else:
        for r in l: print("  %-72s %s" % (r, ",".join(cit[r])))
# 2. fermeture transitive
rb = textes["poc/bricks/07d-deb-go126/rejeu-bloc.sh"]
F = {}
for m in re.finditer(r"^(?:F_[A-Z_]+=\")?([0-9a-z._/-]+\.signee\.yaml)\|([a-z/._-]+)\|([0-9a-f]{64})\|sha256:([0-9a-f]{64})", rb, re.M):
    F["poc/bricks/" + m.group(1)] = (m.group(2), m.group(4))
print("## 2. fermeture transitive des épingles (tables F_* de rejeu-bloc.sh : %d fichiers signés)" % len(F))
depart = sorted(r for r in par.get("signe", []))
frontiere = []
for r in depart:
    if r in F: frontiere.append((F[r][1], r, 0)); print("niveau 0 : %s -> bundle %s (%s)" % (r, F[r][1][:12], F[r][0]))
    else: print("niveau 0 : %s : signé, cite l'amorce, ABSENT des tables F_* (hors du rejeu)" % r)
vus_b = set(); touches = {}
while frontiere:
    b, origine, n = frontiere.pop(0)
    if b in vus_b: continue
    vus_b.add(b)
    for r, t in sorted(textes.items()):
        if b[:8] in t and r != origine:
            touches.setdefault(r, set()).add((b[:12], n + 1))
            if r.endswith(".signee.yaml") and r in F and F[r][1] not in vus_b:
                frontiere.append((F[r][1], r, n + 1)); print("niveau %d : %s cite %s -> bundle %s (%s)" % (n + 1, r, b[:12], F[r][1][:12], F[r][0]))
            elif r.endswith(".signee.yaml") and r not in F:
                print("niveau %d : %s cite %s : signé, ABSENT des tables F_*" % (n + 1, r, b[:12]))
print("bundles de la fermeture : %d ; fichiers qui en citent au moins un : %d" % (len(vus_b), len(touches)))
tp = {}
for r in touches: tp.setdefault(classe(r, textes[r]), []).append(r)
for c in ["signe", "porte-ou-config", "script", "document", "gabarit", "resultat"]:
    l = sorted(tp.get(c, []))
    print("classe %-16s %3d" % (c, len(l)))
    if c != "resultat":
        for r in l: print("  %-72s %s" % (r, " ".join(sorted("%s(n%d)" % x for x in touches[r]))))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
