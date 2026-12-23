"""Classe chaque avis de l'union des deux vues (cadrage-tri-avis.md). Échoue si un avis n'a pas exactement une classe."""
import collections, importlib.util, io, contextlib, os, sys
sys.argv = [sys.argv[0], sys.argv[1]]
ici = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("tri", ici + "/tri_avis.py"); m = importlib.util.module_from_spec(sp)
with contextlib.redirect_stdout(io.StringIO()): sp.loader.exec_module(m)
R = []  # (classe, paquet, prédicat sur (version, avis, entrée), raison)
def r(c, p, ids, pourquoi, v=None): R.append((c, p, set(ids.split()) if ids != "*" else None, v, pourquoi))
# A : corrigé
r("A", "libssh2", "*", "correctif de nixpkgs, contenu lu ; le paquet évalué est le chemin de l'image")
r("A", "busybox", "CVE-2025-60876 CVE-2025-46394", "correctif de nixpkgs, contenu lu")
r("A", "golang.org/x/net", "GO-2026-5026 GO-2026-5942 GO-2026-6603 GO-2026-6610 GO-2026-6611 GO-2026-6612 GO-2026-6617 GO-2026-7051 GO-2026-7052",
  "plage « stdlib » de l'avis officiel : corrigé au plus tard en Go 1.27.5 (branche propre à Go)")
r("A", "golang.org/x/mod", "GO-2026-6179 GO-2026-6180", "plage « toolchain » de l'avis officiel : corrigé en Go 1.27.0-rc.3", "v0.36.1-0.20261204171627-32bf2f0c693c")
# B : code absent
r("B", "ada", "CVE-2024-9410", "homonyme : l'avis vise le site Ada.cx, pas la bibliothèque ada")
r("B", "sqlite", "CVE-2026-119586", "vise le programme sqlite3, absent de l'image (nixpkgs le corrige aussi)")
r("B", "golang.org/x/crypto", "*", "paquets ssh et openpgp absents des sources livrées et des binaires")
r("B", "golang.org/x/net", "GO-2026-6860 GO-2026-6866", "paquet html absent")
r("B", "golang.org/x/text", "GO-2026-6629", "paquet secure/precis absent")
for v in ("v0.14.0", "v0.19.0", "v0.20.0", "v0.29.0", "v0.33.0"): r("B", "golang.org/x/mod", "*", "go.mod des générateurs d'assembleur de Go : le module n'est pas livré", v)
# E : condition relevée absente
r("E", "openssl", "CVE-2026-84785 CVE-2026-107494 CVE-2026-124709 CVE-2026-88822 CVE-2026-95691", "pile QUIC d'OpenSSL : aucun des 560 binaires ne nomme ses fonctions d'entrée")
r("E", "openssl", "CVE-2026-95690", "DTLS : aucun binaire ne nomme ses fonctions d'entrée")
r("E", "openssl", "CVE-2026-84786", "DANE : idem")
r("E", "openssl", "CVE-2026-107496", "CMS_encrypt : idem")
r("E", "cross-spawn", "*", "Windows seulement ; module non chargé par npm ci")
r("E", "picomatch", "*", "module non chargé par npm ci")
r("E", "promzard", "*", "module non chargé par npm ci (sert à npm init)")
r("E", "tar", "GHSA-3wwj-8j6r-q339 GHSA-4pf9-5fpx-xmr6 GHSA-6wwr-g865-f46r GHSA-gvrf-jx37-rjv5 GHSA-hqgx-p3r3-2cfg GHSA-jmj2-9c5q-vw73 GHSA-mhqm-9wj8-w7r4",
  "évasion par lien symbolique : npm écarte tous les liens (essai : 2 liens par tar seul, 0 par npm)")
r("E", "tar", "GHSA-25mm-r35j-6hgm", "extraction synchrone ; npm extrait en asynchrone")
r("E", "tar", "GHSA-72fp-85cc-g945", "node sans zstd ; celui de l'image l'a")
r("E", "python", "CVE-2026-107784", "Windows seulement")
# C : jugé hors du chemin
r("C", "openssl", "CVE-2026-120666 CVE-2026-88823 CVE-2026-95692", "AES-SIV et AES-GCM-SIV par l'API directe ; npm n'en demande pas, TLS non plus")
r("C", "openssl", "CVE-2026-121482", "demande le contrôle des listes de révocation, que node et curl n'activent que sur option")
r("C", "openssl", "CVE-2026-107493", "demande une pile fournie par l'appelant ; curl passe NULL (lu) ; greffon pkinit de krb5 non lu, sans configuration krb5")
r("C", "openssl", "CVE-2026-35190", "serveur TLS avec l'option Suite B ; rien ici ne sert en TLS par OpenSSL")
r("C", "busybox", "CVE-2024-58251", "netstat, non appelé par la tâche ; non corrigé")
r("C", "sqlite", "CVE-2026-152923", "SQL choisi par l'attaquant sur FTS5 ; ni npm ci ni le script Python n'ouvrent de base")
r("C", "python", "CVE-2025-15367 CVE-2026-103995 CVE-2026-115559 CVE-2026-115791 CVE-2026-116566 CVE-2026-124249 CVE-2026-147483 CVE-2026-16052 CVE-2026-19552",
  "Python ne sert qu'à lire du JSON (json, os, sys) ; aucun module visé")
r("C", "golang.org/x/text", "GO-2026-5970", "NON corrigé dans Go 1.27.5 et lié dans closure par net/http ; blocage non atteint par les fonctions employées (1 872 000 chaînes, témoin 7 858 blocages et 7 092 paniques)")
r("C", "@sigstore/core", "*", "chargé ; la vérification de signatures n'est activée que par npm audit signatures")
r("C", "sigstore", "*", "idem")
r("C", "glob", "*", "interruption par AbortSignal, non employée")
r("C", "http-cache-semantics", "*", "cache partagé entre utilisateurs ; ici un cache neuf par demande")
r("C", "ip-address", "*", "ne sert qu'aux mandataires SOCKS ; closure n'en transmet pas")
r("C", "minimatch", "GHSA-c859-jr93-m5j4", "minimatch.escape, non appelé par npm")
r("C", "pacote", "*", "dépendances git ; closure les remplace par des fichiers locaux")
r("C", "postcss-selector-parser", "*", "sélecteurs de npm query et npm sbom, pas de npm ci")
# D : atteint, ou atteinte non écartée
r("D", "tar", "GHSA-343g-5v7x-x325 GHSA-5qxq-cgm8-6j7r GHSA-xm6h-2993-3ch9 GHSA-7c32-79xj-j3jp", "épuisement de mémoire par un linkpath profond : MESURÉ à travers npm (4 000 segments : 2 s, 525 Mo)")
r("D", "tar", "GHSA-98v3-7xjr-fg83", "extraction jamais finie : MESURÉ à travers npm ; npm ci sort en code 1")
r("D", "tar", "GHSA-9239-v992-p74f GHSA-9hmx-4f52-v64x", "épuisement de mémoire à la décompression ; lu, non mesuré")
r("D", "tar", "GHSA-ffhw-4r4q-5cwv", "linkpath global posé sur un fichier : sert les dénis de service ci-dessus")
r("D", "tar", "GHSA-mpg7-vg3p-wc3m GHSA-rgjp-p5j7-w36x GHSA-p96f-8xj2-g85p GHSA-qv2w-fc3h-pm27 GHSA-wpwg-r92p-fjjh GHSA-ph3c-p786-j4rp", "noms ou découpage faussés, ou arrêt de npm : ne touche que node_modules, que closure jette")
r("D", "brace-expansion", "*", "motifs « workspaces » du package.json du projet : déni de service, lu, non mesuré")
r("D", "minimatch", "GHSA-g3hv-75wg-m249", "idem, par glob (optimizationLevel 2)")
r("D", "semver", "*", "plages de versions du verrou du projet : déni de service, lu, non mesuré")
t = []; faute = 0
for k, e in sorted(m.j.items()):
    c = [x for x in R if x[1] == k[0] and (x[2] is None or k[3] in x[2]) and (x[3] is None or x[3] == k[1])]
    if len(c) != 1: print("KO  ", k, len(c), "classe(s)"); faute += 1; continue
    t.append((c[0][0], k, e, c[0][4]))
if faute: sys.exit(1)
print(f"{len(t)} avis, une classe chacun : {dict(sorted(collections.Counter(x[0] for x in t).items()))}")
print("gravité par classe :", {c: dict(collections.Counter(x[2]['g'] for x in t if x[0] == c)) for c in "ABECD"})
print("\n| classe | paquet | version | avis | alias | gravité (Grype) | KEV | corrigé en | raison |\n|---|---|---|---|---|---|---|---|---|")
for c, k, e, w in sorted(t, key=lambda x: ("DCEBA".index(x[0]), x[1])):
    print("|", " | ".join([c, k[0], k[1], k[3], " ".join(e["cve"]), e["g"], "oui" if e["kev"] else "non", e["fix"].replace(",", ", "), w]), "|")
