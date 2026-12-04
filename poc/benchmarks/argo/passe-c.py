#!/usr/bin/env python3
"""Jalon 1c de l'ADR 0008, passe C (04/12/2026, à sec) : lectures à l'échelle du cluster des scripts de la 08 et de la 08c.

Usage : python3 -I passe-c.py resultats/passe-c-lignes-<n>.tsv   (résumé sur la sortie standard, à garder en resultats/passe-c-<n>.log)

1. Recherche : fichiers .sh, .jq et .py de poc/bricks/08-trust-plane et 08c-durcissement à e91e91eb (git show, pas l'arbre de
   travail, où la 08 diffère), hors resultats/ et essais/. Trois familles de motifs :
     F1 API sur plusieurs espaces ou de portée cluster (-A, --all-namespaces, types de portée cluster, can-i --list, --raw) ;
     F2 nœud entier (crictl, ctr, hubble observe, cilium-dbg, tcpdump) ;
     F3 journaux du cluster (audit de l'API, d'OpenBao, de Zot ; Loki).
   « local -A » et « declare -A » (tableaux de bash) sont écartés. Adresses IPv4 masquées dans le fichier écrit.
2. Couverture : chaque ligne trouvée figure une fois et une seule dans passe-c-tri.tsv, et le tri ne cite aucune autre ligne.
3. Résumé par classe et par lanceur ; lignes de la classe fenetre.
Le motif des « 52 lignes » de l'ADR (24/11/2026) n'est pas retrouvé : celui-ci le remplace, il ne le reproduit pas.
"""
import collections
import pathlib
import re
import subprocess
import sys

REV = "e91e91eb"
ICI = pathlib.Path(__file__).resolve().parent
RACINE = pathlib.Path(subprocess.run(["git", "-C", str(ICI), "rev-parse", "--show-toplevel"],
                                     capture_output=True, text=True, check=True).stdout.strip())
TYPES = (r"ns|namespaces?|nodes?|clusterroles?|clusterrolebindings?|crds?|customresourcedefinitions?|"
         r"validatingwebhookconfigurations?|mutatingwebhookconfigurations?|ccnp|ciliumclusterwidenetworkpolic\w*|"
         r"validatingpolic\w*|validatingadmissionpolic\w*|imagevalidatingpolic\w*|mutatingpolic\w*|clusterpolic\w*|policyexceptions?|runtimeclass\w*|"
         r"priorityclass\w*|storageclass\w*|pv|persistentvolumes|apiservices?|ciliumnodes?|ciliumidentit\w*|ciliumendpoints?")
F1 = re.compile(r"(\s-A(\s|$|\x27|\")|--all-namespaces|\bget\s+(-o\s+\S+\s+)?(" + TYPES + r")\b|can-i\s+--list|"
                r"--raw\s+\S*/api/v1/(pods|namespaces|nodes)\b)")
F2 = re.compile(r"(\bcrictl\s+(ps|pods|images|inspect)|\bctr\b.*\b(containers|images|tasks)\s+(ls|list)|hubble\s+observe|"
                r"cilium(-dbg)?\s+(endpoint|policy|bpf|identity|service|monitor|metrics|status)\b|\btcpdump\b)")
# Passages 1 à 3 : cilium(-dbg) suivi des cinq premières sous-commandes seulement ; monitor, metrics et status ajoutés au passage 4.
F3 = re.compile(r"(audit_api|audit\.log|logcli|loki/api|query_range|\{namespace=~)")
TABLEAU = re.compile(r"^\s*(local\s+|declare\s+)-A\s")
IPV4 = re.compile(r"\b\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}\b")
PRIVE = re.compile(r"(10|192\\?\.168|172\\?\.(1[6-9]|2\d|3[01]))\\?\.[0-9\\.\[\]+*]+")   # plages privées écrites en expression (points échappés)


def git(*a):
    return subprocess.run(["git", "-C", str(RACINE), *a], capture_output=True, text=True, check=True).stdout


def recherche():
    fichiers = [f for f in git("ls-tree", "-r", "--name-only", REV, "--", "poc/bricks/08-trust-plane",
                               "poc/bricks/08c-durcissement").splitlines()
                if re.search(r"\.(sh|jq|py)$", f) and not re.search(r"/(resultats|essais)/", f)]
    lignes = []
    for f in fichiers:
        for n, t in enumerate(git("show", f"{REV}:{f}").splitlines(), 1):
            fam = "".join(k for k, r in (("F1", F1), ("F2", F2), ("F3", F3)) if r.search(t))
            if fam and not TABLEAU.match(t):
                lignes.append((f.removeprefix("poc/bricks/"), n, fam, PRIVE.sub("<IP>", IPV4.sub("<IP>", t.strip()))[:220]))
    return fichiers, lignes


def tri():
    entrees = []
    for l in (ICI / "passe-c-tri.tsv").read_text().splitlines():
        if not l or l.startswith("#") or l.startswith("fichier\t"):
            continue
        f, nums, _etape, lanceur, classe, _motif = l.split("\t")
        for n in nums.split(","):
            entrees.append((f, int(n), lanceur, classe))
    return entrees


def main():
    sortie = pathlib.Path(sys.argv[1])
    assert not sortie.exists(), f"{sortie} existe déjà : jamais réécrit"
    fichiers, lignes = recherche()
    sortie.write_text("fichier\tligne\tfamilles\ttexte\n" + "".join(f"{f}\t{n}\t{fam}\t{t}\n" for f, n, fam, t in lignes))
    entrees = tri()
    trouve = collections.Counter((f, n) for f, n, _, _ in lignes)
    cite = collections.Counter((f, n) for f, n, _, _ in entrees)
    print(f"# passe-c.py, {REV} ; fichiers lus : {len(fichiers)} ; lignes trouvées : {len(lignes)} ({sortie.name})")
    print("familles : " + ", ".join(f"{k} {v}" for k, v in sorted(collections.Counter(
        x for _, _, fam, _ in lignes for x in re.findall(r"F\d", fam)).items())))
    print("lignes par fichier :")
    for f, v in sorted(collections.Counter(f for f, _, _, _ in lignes).items(), key=lambda x: (-x[1], x[0])):
        print(f"  {v:3d} {f}")
    ko = 0
    for k in sorted(set(trouve) | set(cite)):
        if trouve[k] != 1 or cite[k] != 1:
            print(f"KO   {k[0]}:{k[1]} trouvée {trouve[k]} fois, triée {cite[k]} fois")
            ko += 1
    print(f"{'OK  ' if ko == 0 else 'KO  '} couverture : {len(cite)} lignes triées, {ko} écart(s)")
    print("par classe : " + ", ".join(f"{k} {v}" for k, v in sorted(collections.Counter(c for _, _, _, c in entrees).items())))
    print("par lanceur : " + ", ".join(f"{k} {v}" for k, v in sorted(collections.Counter(l for _, _, l, _ in entrees).items())))
    print("classe fenetre :")
    for f, n, l, c in entrees:
        if c == "fenetre":
            print(f"  {f}:{n} ({l})")
    sys.exit(1 if ko else 0)


main()
