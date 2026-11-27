#!/usr/bin/env python3
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R7 : copie de lien-go.py (1.0.0-3, non modifié). Écarts, tous des remplacements
# explicites : DEB (sample-app_1.0.0-4_amd64.deb) ; O4 vers 07d/openpgp-go-4/signer (openpgp-go-4.sh signer) ; journaux relus
# construction-go-4-pipeline.log (motif E3 s6-07d-deb4-N : deux PipelineRuns, une seule valeur, 17cc214b) et
# openpgp-go-4-signer.log. Usage : python3 -I lien-go-4.py <mode> … (lancé par signes-go-4.sh). Texte d'origine :
# Brique 07d, étape 7 de la carte (décision « Chaîne complète » du 26/11/2026) : données de la 07d pour les modules d'O5 de la 09.
# Le contrôle indépendant n'est pas copié : o5-signes.py (et o5-lien.py, qu'il charge) sont importés tels quels depuis la 09, et
# seules les données changent :
#   - nom du deb (sample-app_1.0.0-3_amd64.deb) ;
#   - fichiers gardés : dépôt apt signé et clé publique de 07d/openpgp-go/signer (openpgp-go.sh signer) ;
#   - valeurs attendues relues dans les journaux archivés de la 07d (construction-go-pipeline.log, openpgp-go-signer.log) et,
#     pour la clé OpenPGP du PoC (la même), dans o2-cle.log de la 09 ; motif trouvé avec une seule valeur, comme o5-lien.py ;
#   - construire et predicats limités aux deux cas de la 07d (deb, depot-apt), écrits avec les fonctions d'origine ; ceux de la 09
#     lisent le rpm sans condition. controle, enonce, extraire et attendus (avec son crochet de banc) sont ceux de la 09.
# Usage : python3 -I lien-go.py <mode> … (mêmes modes qu'o5-signes.py ; lancé par signes-go.sh)
import importlib.util
import json
import os
import re

ICI = os.path.dirname(os.path.abspath(__file__))
H09 = os.path.join(os.path.dirname(ICI), "09-openpgp-signing")
_spec = importlib.util.spec_from_file_location("o5_signes", os.path.join(H09, "o5-signes.py"))
assert _spec is not None and _spec.loader is not None
S = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(S)
L = S.L
H64 = L.H64

DEB = "sample-app_1.0.0-4_amd64.deb"
O4 = os.path.expanduser("~/.cache/supply-chain-poc/07d/openpgp-go-4/signer")
FICHIERS = {
    "deb": os.path.join(O4, "depot/pool/main/s/sample-app", DEB),
    "depot-apt": os.path.join(O4, "depot"),
    "cle": os.path.join(O4, "cle-publique.asc"),
}


def attendus_07d():
    a = {}
    p6 = "07d-deb-go126/resultats/construction-go-4-pipeline.log"
    a["deb_manifeste"] = L.archive(p6, rf"^OK   E3 s6-07d-deb4-\d : artefact égal au digest attendu \(pod d'essai\) : (sha256:{H64})$")
    a["deb_fichier"] = L.archive(p6, rf"deb produit : {re.escape(DEB)} ({H64}) ")
    p4 = "07d-deb-go126/resultats/openpgp-go-4-signer.log"
    a["inrelease"] = L.archive(p4, rf"^produits : InRelease ({H64}) ;")
    a["release"] = L.archive(p4, rf"^produits : .* ; Release ({H64}) ;")
    a["release_gpg"] = L.archive(p4, rf"^produits : .* ; Release\.gpg ({H64})")
    a["outils_deb"] = L.archive(p4, r"^outils : (.+)$")
    p2 = "09-openpgp-signing/resultats/o2-cle.log"
    a["empreinte"] = L.archive(p2, r"^empreinte créée : ([0-9A-F]{40})$")
    a["cle_sha"] = L.archive(p2, rf"cle-publique\.asc : 600 [0-9]+ \(mode, octets\), sha256 ({H64})")
    return a


def construire(sortie):
    a = S.attendus()
    f = S.arbre(L.FICHIERS["depot-apt"])
    print(f"### depot-apt : {len(f)} membre(s) lus")
    S.membres_controles("depot-apt", f, a)
    dm, n = S.ecrire_layout(os.path.join(sortie, "depot-apt"), f)
    if S.lire_layout(os.path.join(sortie, "depot-apt"), dm) != f:
        raise L.Refus("depot-apt : membres relus ≠ membres écrits")
    print(f"OK   depot-apt : layout {dm} (couche {n} octets, {len(f)} membre(s))")
    with open(os.path.join(sortie, "digests"), "w") as o:
        o.write(f"depot-apt {dm}\n")


def predicats(layouts, chains, sortie):
    a = S.attendus()
    ch = json.load(open(chains, encoding="utf-8"))
    dg = S.digests(layouts)
    cle = L.sha(L.FICHIERS["cle"])
    L.egal("sha256 de cle-publique.asc", cle, a["cle_sha"])
    openpgp = {"fingerprint": a["empreinte"], "publicKeySha256": cle}
    orig = {"repository": S.ORIGINES["deb"], "manifest": a["deb_manifeste"], "file": {"name": DEB, "sha256": a["deb_fichier"]}}
    c = ch["deb"]
    prov = {"verifiedWith": "cosign verify-attestation --type slsaprovenance1, clé publique de Chains (brique 08)",
            "chainsPublicKeySha256": c["cle"], "envelopes": c["enveloppes"], "verifiedAt": c["date"],
            "transparencyLog": "non (PoC hors ligne)", "timestampTokens": "non vérifiés par cette étape"}
    p = {"deb": {"link": "identity", "unsigned": orig, "openpgp": openpgp,
                 "signed": {"repository": S.DEPOTS["deb"], "manifestCopiedFrom": S.ORIGINES["deb"],
                            "file": {"name": DEB, "sha256": a["deb_fichier"]}},
                 "tools": a["outils_deb"], "chainsProvenance": prov}}
    f = S.lire_layout(os.path.join(layouts, "depot-apt"), dg["depot-apt"])
    p["depot-apt"] = {"link": "repository", "unsigned": orig, "openpgp": openpgp,
                      "signed": {"repository": S.DEPOTS["depot-apt"], "root": S.RACINES["depot-apt"]},
                      "covers": [{"path": k, "sha256": S.h(f[k])} for k in sorted(f)],
                      "tools": a["outils_deb"], "chainsProvenance": prov}
    os.makedirs(sortie, exist_ok=True)
    for k, v in p.items():
        with open(os.path.join(sortie, f"{k}.json"), "w", encoding="utf-8") as o:
            json.dump(v, o, indent=2, ensure_ascii=False, sort_keys=True)
            o.write("\n")
        print(f"     prédicat {k} : lien {v['link']}, origine {v['unsigned']['manifest'][:19]}…, dépôt {v['signed']['repository']}"
              + (f", {len(v['covers'])} fichiers couverts" if "covers" in v else ""))


L.DEB = S.DEB = DEB
L.FICHIERS = FICHIERS
L.attendus = attendus_07d
S.construire = construire
S.predicats = predicats
S.temoins = None  # rpm seulement (essai_attest), non rejoué par la 07d

if __name__ == "__main__":
    S.main()
