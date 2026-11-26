"""Partie B branchée sur fermer.py : chaque verrou de la partie B (lu à son commit fixé) est fermé par l'outil.
Mesure ce qui est téléchargé et vérifié, et pourquoi le reste est refusé (B2, B3, B4). Les sous-modules (grpc) ne sont pas fermés ici.
Réglage du projet (décision du propriétaire, 26/11/2026) : les hôtes revus de chaque projet, écrits hors de ses sources et relus par
fermer.lire_reglage. conan : complément relevé une fois par fermer.proposer (premier relevé, après les contrôles de la recette), puis figé.

Usage : partie_b_fermer.py [motif]
"""
import collections
import json
import subprocess
import sys

import fermer as F
import partie_b as P
from verrous import commun as X

W = P.W.parent / "partie-b-fermer"
# hôtes revus, par projet : ceux que leurs verrous demandent hors de la liste de l'outil (relevé à sec du 26/11)
HOTES = {"c-glib": ["wrapdb.mesonbuild.com", "gitlab.gnome.org"],
         "cpp-rippled": ["sqlite.org", "ftp.gnu.org", "sourceware.org", "archives.boost.io", "strawberryperl.com", "www.nasm.us", "cmake.org"],
         "cpp-openvino": ["download.open-mpi.org", "distfiles.ariadne.space", "ftp.gnu.org", "cmake.org"],
         "cpp-memgraph": ["archive.apache.org", "downloads.sourceforge.net", "sourceware.org", "www.apache.org", "raw.githubusercontent.com",
                          "distfiles.ariadne.space", "download.java.net", "ftp.gnu.org", "cmake.org", "www.antlr.org"],
         "java-gradle": ["repo.gradle.org", "dl.google.com", "releases.usethesource.io", "plugins.gradle.org", "plugins-artifacts.gradle.org"],
         "java-signal": ["dl.google.com", "raw.githubusercontent.com", "dl.cloudsmith.io", "build-artifacts.signal.org", "plugins.gradle.org",
                         "plugins-artifacts.gradle.org"]}
# Gradle (décision du propriétaire, 26/11 : « Relever les dépôts ») : dépôts Maven déclarés par les scripts de build du projet à son commit
# fixé, dans l'ordre déclaré (dépendances, puis greffons) ; mavenLocal() ignoré (poste du développeur), dépôts Ivy non lus par l'outil.
# Hôtes ci-dessus : ceux de ces dépôts, plus plugins-artifacts.gradle.org, où plugins.gradle.org redirige (sonde du 26/11).
# L'adresse cloudsmith porte un jeton de lecture que Signal publie dans son propre settings.gradle.kts (dépôt public).
DEPOTS_MAVEN = {"java-gradle": ["https://repo.gradle.org/gradle/public", "https://dl.google.com/dl/android/maven2", "https://releases.usethesource.io/maven",
                                "https://repo.maven.apache.org/maven2", "https://repo.gradle.org/gradle/enterprise-libs-release-candidates",
                                "https://plugins.gradle.org/m2"],
                "java-signal": ["https://dl.google.com/dl/android/maven2", "https://repo.maven.apache.org/maven2",
                                "https://raw.githubusercontent.com/signalapp/maven/master/sqlcipher/release",
                                "https://raw.githubusercontent.com/signalapp/maven/master/aesgcmprovider/release",
                                "https://dl.cloudsmith.io/qxAgwaeEE1vN8aLU/mobilecoin/mobilecoin/maven",
                                "https://build-artifacts.signal.org/libraries/maven", "https://plugins.gradle.org/m2"]}


def raison(x):
    """Raison ramenée à sa famille, pour compter."""
    r = x["raison"]
    for k in ("redirection hors de la liste", "hors de la liste", "aucune empreinte", "sha1 seulement", "md5", "ne dit pas le dépôt", "fausse", "valeur calculée",
              "sans commit", ": 404", "sans révision", "sha256 relu absent", "non servi par", "absent des", "module Gradle"):
        if k in r:
            return k
    return r[:60]


if __name__ == "__main__":
    print(subprocess.run(["date", "-u", "+%Y-%m-%dT%H:%M:%SZ"], capture_output=True, text=True).stdout.strip())
    motif = sys.argv[1] if len(sys.argv) > 1 else ""
    tot = collections.Counter()
    for nom, depot, commit, sous, fs, genre, cat in P.CAS:
        if motif not in nom or genre == "sousmodules":
            continue
        d = P.prendre(nom, depot, commit, sous, fs)
        sortie = W / nom
        subprocess.run(["rm", "-rf", str(sortie)])
        reglage = None
        if nom in HOTES:
            fr = W / f"{nom}.reglage.json"
            W.mkdir(parents=True, exist_ok=True)
            fr.write_text(json.dumps({"hotes": HOTES[nom], **({"depots_maven": DEPOTS_MAVEN[nom]} if nom in DEPOTS_MAVEN else {})}))
            reglage = F.lire_reglage(fr, d)
        comp = {}
        if genre == "conan":
            fc = W / f"{nom}.complement.json"
            if not fc.exists():
                fc.write_text(json.dumps(F.proposer(d, [{"type": genre}])[0], indent=1, sort_keys=True))
            comp = json.loads(fc.read_text())
        try:
            f, faits, b = F.fermer(d, sortie, [{"type": genre}], complement=comp, reglage=reglage)
        except X.Refus as e:
            print(f"{nom}|{genre}|REFUS : {e}", flush=True)
            tot["refus entiers"] += 1
            continue
        familles = collections.Counter(raison(x) for x in f.refus)
        formes = collections.Counter(x["chemin"].split("/")[0] + ("/.git.tar" if x["chemin"].endswith(".git.tar") else "") for x in f.fichiers)
        preuves = collections.Counter("+".join(x["preuve"]) for x in f.fichiers)
        tete = {x["name"]: x["value"] for x in b["metadata"]["properties"]}
        manques = [x["value"][:90] for x in b["metadata"]["properties"] if x["name"] == "supply-chain:manque"]
        depots = len((reglage or {}).get("depots_maven", []))
        print(f"{nom}|{genre}|réglage {len((reglage or {}).get('hotes', []))} hôtes{f', {depots} dépôts Maven' if depots else ''}, complément {len(comp)}|complète {tete['supply-chain:fermeture-complete']}, "
              f"{len(manques)} manques {manques[:2]}|non fermés dans le SBOM {sum(1 for c in b['components'] if any(p['name'] == 'supply-chain:non-ferme' for p in c.get('properties', [])))}", flush=True)
        print(f"{nom}|{genre}|{len(f.fichiers)} fichiers, {sum(x['taille'] for x in f.fichiers)} octets|{dict(formes)}|preuves {dict(preuves)}|{len(b['components'])} composants|"
              f"{len(f.refus)} refus {dict(familles)}|{[(x['purl'][:70], x['raison'][:90]) for x in f.refus[:2]]}", flush=True)
        tot["cas"] += 1
        tot["fichiers"] += len(f.fichiers)
        tot["refus"] += len(f.refus)
        subprocess.run(["rm", "-rf", str(sortie / "deps")])  # gros, non relus : fermeture.json et bom.json gardés
    print("BILAN|" + json.dumps(tot, ensure_ascii=False))
