#!/usr/bin/env python3
"""Brique 13a, volet rpm/deb : licences déclarées d'un deb construit, en SBOM CycloneDX pour licences.py.

Lit le deb sans rien extraire sur disque ni exécuter (ar, puis tar.xz par la bibliothèque standard) :
  1. membres ar exigés, dans cet ordre : debian-binary (« 2.0 »), control.tar.xz, data.tar.xz ; tout autre membre ou
     compression : refus ;
  2. ./control de control.tar.xz : Package, Version, Architecture ;
  3. ./usr/share/doc/<Package>/copyright de data.tar.xz : fichier ordinaire exigé (lien refusé) ;
  4. analyse DEP-5 1.0 (en-tête Format exigé, sinon NOASSERTION) : chaque paragraphe Files doit avoir Files, Copyright
     et License ; chaque nom de licence employé doit avoir son texte (dans le paragraphe ou dans un paragraphe License
     autonome) ; « and » et « or » sont réécrits en AND et OR ; « with » n'est pas traité (refus, jamais deviné) ;
     aucun nom DEP-5 n'est traduit en SPDX (Expat, GPL-2+… restent tels quels : licences.py les jugera invalides) ;
  5. expression du paquet : AND des expressions des paragraphes Files, chacune entre parenthèses si composée.

Sortie : lignes « clé : valeur » sur la sortie standard (journal), SBOM CycloneDX dans le fichier --sbom.
Code 1 sur un refus (lignes « REFUS : … »), 0 sinon ; NOASSERTION n'est pas un refus ici : licences.py le refusera.

Usage : paquets.py deb <fichier.deb> --sbom <sortie.json>
        paquets.py dep5 <fichier copyright> --sbom <sortie.json> --purl <purl>   (témoins, sans deb)
        paquets.py modules <fichier.deb>
        paquets.py stdlib <fichier.deb> <deb de golang-X.Y-src> --sbom <sortie.json>
        paquets.py noms <fichier.deb> <deb de golang-X.Y-src> --spdx-details <dossier details de la liste SPDX>

Mode noms (ajouté le 12/11/2026, étude, « Oui, prépare-la ») : pour chaque paragraphe Files du copyright du paquet de Go, chaque
motif est classé : debian/ (empaquetage, hors binaire), src/cmd/ (outils de la chaîne, non importables hors de cmd), …/testdata/
(ignoré par go build), sinon paquet de la bibliothèque standard, cherché dans le binaire du deb par ses noms de fonctions qualifiés
(« \\0<paquet>. » : chaque nom de la table des fonctions, conservée malgré -s -w, suit un octet nul) ; un motif à joker dans le chemin du dossier est « indéterminé » et compte
comme lié. Un paragraphe est « lié » si un de ses motifs l'est ; chaque motif lié est journalisé en entier. Limite : un paquet présent
ne veut pas dire que ce fichier-là est compilé (contraintes d'architecture ou de système, fichiers _test). Puis, pour chaque nom de licence hors SPDX ou hors politique, son
paragraphe License autonome est comparé, en mots normalisés (pas la correspondance de SPDX), aux textes SPDX candidats. Aucun SBOM,
aucun verdict : une étude pour décision. Code 1 sur un refus.

Mode stdlib (ajouté le 12/11/2026, décision « Axe 3, puis 1+2 ») : la version de Go lue dans chaque binaire de ./usr/bin du deb
(une seule version exigée) doit être la version amont (sans époque ni révision Debian) du paquet golang-*-src donné ; le copyright
DEP-5 de ce paquet devient l'expression d'un second composant du SBOM, pkg:deb/debian/<paquet>@<version>?arch=<arch>, à côté du
composant du deb lui-même (même expression qu'en mode deb). C'est la licence que Debian déclare pour tout le paquet source de la
bibliothèque standard, fichiers non compilés compris : une borne haute, pas la licence des seuls fichiers compilés.

Mode modules (ajouté le 12/11/2026) : pour chaque fichier ordinaire de ./usr/bin du deb, lu en mémoire, jamais écrit ni exécuté,
les informations de build de Go (en-tête « \\xff Go buildinf: », format en ligne de go1.18 et après ; un format plus ancien est
refusé) : version de Go, module principal, dépendances, réglages de build. Chaque dépendance est rapprochée des paragraphes Files
du copyright (le DERNIER paragraphe qui correspond à vendor/<module>/… s'applique, comme en DEP-5) : KO si aucun paragraphe propre
ne la couvre (couverte par « * » seul, elle prendrait la licence du projet). La bibliothèque standard de Go, compilée dans le
binaire sans être dans vendor/ ni dans le copyright, est toujours signalée en ÉCART, avec le champ Built-Using du control. Code 1 sur un KO ou un refus.
Bascule de M5 (préparée à sec le 14/11/2026, « Oui, prépare-la ») : si le control porte Static-Built-Using, il doit avoir
exactement une entrée « golang-X.Y (= X.Y.Z-révision) » dont X.Y.Z est la version de Go des informations de build du binaire (paquet
source et version amont ; la révision Debian n'est pas contrôlée), sinon KO ; l'ÉCART dit alors « hors des paragraphes Files du
copyright » et si l'en-tête du copyright a un Comment (présence seule, contenu non contrôlé). Champ absent : sortie inchangée.

Mode amont (ajouté à sec le 27/11/2026, brique 07d étape 8 : deb compilé par Go amont, sans paquet golang-X.Y-src) :
  paquets.py amont <fichier.deb> <archive officielle de Go, tar.gz> --sbom <sortie.json> --table <JSON> [--spdx-details <dossier>]
la version de Go du binaire unique de ./usr/bin doit être la première ligne de go/VERSION de l'archive ; la table (revue par le
propriétaire, liée à la version et au sha256 de l'archive) donne, pour chaque fichier de l'archive, la forme du texte (« fichier »
entier, « en-tête » : lignes « // » du début, préfixe retiré, ou « bloc » : lignes de commentaire de la ligne « debut » à la ligne
« fin », préfixe et blancs retirés, « debut » unique dans le fichier ; forme ajoutée le 27/11/2026), son sha256, son expression (ou null : hors de l'expression), et
s'il ne vaut que lié au binaire (chaîne cherchée dans le binaire, témoins runtime/asm_amd64.s présent et runtime/asm_arm.s absent).
Une entrée n'est appliquée que si son texte a le sha256 de la table ET si elle porte une revue ; sinon le second composant est
NOASSERTION (licences.py le refusera). Fichiers lus en mémoire, jamais extraits ; tout membre hors de go/, absent, répété ou non
ordinaire : refus. Second composant : pkg:generic/go@<X.Y.Z>?checksum=sha256:<archive>. Constat (pas un refus) : les blocs « Texte
de la licence Go » et « Texte de la licence X11 » du Comment d'en-tête du copyright du deb sont comparés, en mots normalisés, aux
textes de l'archive. Limite : la table est une liste fermée (les notices déjà relevées par la 13a), pas une recherche de toutes les
notices des sources liées.
"""
import argparse
import fnmatch
import hashlib
import io
import json
import os
import re
import sys
import tarfile

FORMAT = re.compile(r"^https?://www\.debian\.org/doc/packaging-manuals/copyright-format/1\.0/?$")


class Refus(Exception):
    journal: list = []


def membres_ar(b):
    if b[:8] != b"!<arch>\n":
        raise Refus("pas une archive ar")
    out, i = [], 8
    while i < len(b):
        h = b[i:i + 60]
        if len(h) < 60 or h[58:60] != b"`\n":
            raise Refus("en-tête ar invalide")
        nom, taille = h[:16].decode("ascii").strip().rstrip("/"), int(h[48:58])
        out.append((nom, b[i + 60:i + 60 + taille]))
        i += 60 + taille + (taille & 1)
    return out


def fichier_tar(donnees, chemin):
    with tarfile.open(fileobj=io.BytesIO(donnees), mode="r:xz") as t:
        trouves = [m for m in t.getmembers() if m.name in (chemin, chemin.lstrip("./"), "./" + chemin.lstrip("./"))]
        if len(trouves) != 1:
            raise Refus(f"{chemin} : {len(trouves)} entrée(s) dans l'archive, 1 attendue")
        m = trouves[0]
        if not m.isfile():
            raise Refus(f"{chemin} : pas un fichier ordinaire (type {m.type!r})")
        f = t.extractfile(m)
        if f is None:
            raise Refus(f"{chemin} : illisible")
        return f.read()


def paragraphes(texte):
    """Paragraphes deb822 : liste de dict champ -> (première ligne, lignes de continuation)."""
    out, cur, champ = [], {}, None
    for n, ligne in enumerate(texte.splitlines(), 1):
        if not ligne.strip():
            if cur:
                out.append(cur)
            cur, champ = {}, None
        elif ligne[0] in " \t":
            if champ is None:
                raise Refus(f"ligne {n} : continuation sans champ")
            cur[champ][1].append(ligne.strip())
        else:
            m = re.match(r"^([A-Za-z0-9][A-Za-z0-9-]*):\s*(.*)$", ligne)
            if not m:
                raise Refus(f"ligne {n} : champ illisible")
            champ = m.group(1).lower()
            if champ in cur:
                raise Refus(f"ligne {n} : champ {m.group(1)} répété")
            cur[champ] = (m.group(2).strip(), [])
    if cur:
        out.append(cur)
    return out


def expression_dep5(court):
    """Nom court DEP-5 vers expression : « and » / « or » réécrits, « with » refusé ; rien d'autre n'est traduit."""
    mots = court.replace(",", " , ").split()
    if any(m.lower() == "with" for m in mots):
        raise Refus(f"« with » non traité : {court}")
    if "," in mots:
        raise Refus(f"virgule non traitée : {court}")
    noms = [m for m in mots if m.lower() not in ("and", "or")]
    expr = " ".join(m.upper() if m.lower() in ("and", "or") else m for m in mots)
    return expr, noms


def texte_licence(p):
    """Forme canonique d'un paragraphe License autonome (preuve des traductions) : nom, puis lignes de continuation."""
    return p["license"][0] + "\n" + "\n".join(p["license"][1])


def analyser(texte, souple=False, trad=None, ecarter=None):
    """(expression du paquet ou NOASSERTION, lignes de journal) ; Refus sur un DEP-5 mal formé.

    souple=False (modes deb et dep5, mesurés) : refus au premier défaut ; Files et Copyright exigés sur leur première ligne.
    souple=True (composant de la bibliothèque standard, copyright de Debian non écrit par nous) : Files et Copyright comptent
    aussi quand leur valeur commence à la ligne suivante ; tous les paragraphes sont journalisés et tous les défauts listés,
    puis un seul Refus en donne le nombre ; aucune expression n'est rendue s'il y en a un.
    """
    j, defauts = [], []
    ps = paragraphes(texte)
    if not ps or "format" not in ps[0] or not FORMAT.match(ps[0]["format"][0]):
        j.append("format : absent ou autre que DEP-5 1.0 -> NOASSERTION")
        return "NOASSERTION", j
    j.append(f"format : DEP-5 1.0 ; paragraphes : {len(ps)}")
    autonomes = {p["license"][0]: p for p in ps[1:] if "files" not in p and "license" in p and p["license"][1]}
    textes = set(autonomes)
    exprs = []
    trad = trad or {}
    appliquees = {}
    for nom_t, e in trad.items():   # traductions par nom (mode souple seul) : texte égal à la preuve ET revue exigés
        p_t = autonomes.get(nom_t)
        h = hashlib.sha256(texte_licence(p_t).encode("utf-8")).hexdigest() if p_t else None
        if not souple:
            continue
        if h is None:
            j.append(f"traduction {nom_t} -> {e['expression']} : NON appliquée (pas de paragraphe License autonome)")
        elif h != e["texte_sha256"]:
            j.append(f"traduction {nom_t} -> {e['expression']} : NON appliquée (texte sha256 {h}, preuve {e['texte_sha256']})")
        elif not e.get("revue"):
            j.append(f"traduction {nom_t} -> {e['expression']} : NON appliquée (entrée non revue ; texte conforme à la preuve, sha256 {h})")
        else:
            appliquees[nom_t] = e["expression"]
            j.append(f"traduction {nom_t} -> {e['expression']} : appliquée (texte sha256 {h} ; revue : {e['revue']})")

    def present(p, c):
        return c in p and bool(p[c][0] or (souple and c != "license" and any(p[c][1])))

    for k, p in enumerate(ps[1:], 2):
        if "files" not in p:
            continue
        try:
            manque = [c for c in ("files", "copyright", "license") if not present(p, c)]
            if manque:
                raise Refus(f"paragraphe {k} : champ(s) manquant(s) : {', '.join(manque)}")
            expr, noms = expression_dep5(p["license"][0])
            sans_texte = [n for n in noms if n not in textes and not (p["license"][1] and len(noms) == 1)]
            if sans_texte:
                raise Refus(f"paragraphe {k} : texte de licence absent pour {', '.join(sans_texte)}")
        except Refus as e:
            if not souple:
                raise
            defauts.append(str(e))
            j.append(f"Files {' '.join([p['files'][0]] + p['files'][1])[:120]} : License « {p.get('license', ('', []))[0]} » -> DÉFAUT : {e}")
            continue
        if appliquees:
            expr = " ".join(f"({appliquees[m]})" if m in appliquees and " " in appliquees[m] else appliquees.get(m, m) for m in expr.split())
        fichiers = " ".join([p["files"][0]] + p["files"][1])
        if ecarter and k in ecarter:   # défauts DEP-5 déjà vérifiés plus haut : l'écart ne touche que l'expression
            j.append(f"Files {fichiers[:120]} : License « {p['license'][0]} » -> {expr} ÉCARTÉ (paragraphe {k} non lié)")
            continue
        j.append(f"Files {fichiers[:120] if souple else fichiers} : License « {p['license'][0]} » -> {expr}")
        exprs.append(f"({expr})" if " " in expr else expr)
    if defauts:
        e = Refus(f"{len(defauts)} défaut(s) : " + " | ".join(defauts))
        e.journal = j
        raise e
    if not exprs:
        raise Refus("aucun paragraphe Files")
    return " AND ".join(exprs), j


def fichiers_dep5(texte):
    """[(motifs Files, licence)] dans l'ordre du fichier ; Refus si l'en-tête DEP-5 manque."""
    ps = paragraphes(texte)
    if not ps or "format" not in ps[0] or not FORMAT.match(ps[0]["format"][0]):
        raise Refus("copyright sans en-tête DEP-5 1.0")
    return [(" ".join([p["files"][0]] + p["files"][1]).split(), p.get("license", ("", []))[0]) for p in ps[1:] if "files" in p]


MAGIC = b"\xff Go buildinf:"


def uvarint(b, i):
    x, s = 0, 0
    while True:
        if i >= len(b) or s > 63:
            raise Refus("varint illisible dans les informations de build")
        c = b[i]
        x |= (c & 0x7F) << s
        i += 1
        if c < 0x80:
            return x, i
        s += 7


def infos_build(b):
    """(version de Go, lignes de modinfo) ; Refus si absentes, en double ou d'un format ancien."""
    trouves, i = [], b.find(MAGIC)
    while i >= 0:
        trouves.append(i)
        i = b.find(MAGIC, i + 1)
    if len(trouves) != 1:
        raise Refus(f"en-tête des informations de build : {len(trouves)} occurrence(s), 1 attendue")
    i = trouves[0]
    if len(b) < i + 32 or not b[i + 15] & 2:
        raise Refus("informations de build d'un format antérieur à go1.18 : non traité")
    n, j = uvarint(b, i + 32)
    version = b[j:j + n].decode("utf-8")
    n, j = uvarint(b, j + n)
    mod = b[j:j + n]
    if len(mod) < 33 or mod[-17:-16] != b"\n":
        raise Refus("modinfo illisible")
    return version, mod[16:-16].decode("utf-8").splitlines()


def modules(deb):
    """Lignes de journal ; True si aucun KO."""
    ms = membres_ar(deb)
    if [n for n, _ in ms] != ["debian-binary", "control.tar.xz", "data.tar.xz"]:
        raise Refus(f"membres ar : {[n for n, _ in ms]}")
    ctl = paragraphes(fichier_tar(ms[1][1], "./control").decode("utf-8"))[0]
    nom = ctl["package"][0]
    bu = " ".join([ctl["built-using"][0]] + ctl["built-using"][1]) if "built-using" in ctl else "absent"
    print(f"control : Built-Using {bu}")
    sbu = " ".join([ctl["static-built-using"][0]] + ctl["static-built-using"][1]) if "static-built-using" in ctl else None
    if sbu is not None:
        print(f"control : Static-Built-Using {sbu}")
    texte_cr = fichier_tar(ms[2][1], f"./usr/share/doc/{nom}/copyright").decode("utf-8")
    stanzas = fichiers_dep5(texte_cr)
    com = "présent" if "comment" in paragraphes(texte_cr)[0] else "absent"
    ok, binaires = True, []
    with tarfile.open(fileobj=io.BytesIO(ms[2][1]), mode="r:xz") as t:
        for m in t.getmembers():
            if m.name.startswith("./usr/bin/") and m.isfile():
                f = t.extractfile(m)
                if f is None:
                    raise Refus(f"{m.name} : illisible")
                binaires.append((m.name, f.read()))
    if not binaires:
        raise Refus("aucun fichier dans ./usr/bin")
    for chemin, b in binaires:
        print(f"## binaire {chemin} : {len(b)} octets, sha256 {hashlib.sha256(b).hexdigest()}")
        version, lignes = infos_build(b)
        print(f"go : {version}")
        if sbu is not None:
            mv = re.fullmatch(r"go(\d+)\.(\d+)\.(\d+)", version)
            mf = re.fullmatch(r"golang-(\d+\.\d+) \(= ((\d+\.\d+\.\d+)-[0-9A-Za-z.+~]+)\)", sbu)
            if not mv:
                print(f"KO   Static-Built-Using {sbu} : version du buildinfo {version} hors de la forme goX.Y.Z")
                ok = False
            elif not mf:
                print(f"KO   Static-Built-Using {sbu} : forme attendue « golang-X.Y (= X.Y.Z-révision) », une seule entrée")
                ok = False
            elif mf.group(1) != f"{mv.group(1)}.{mv.group(2)}" or mf.group(3) != f"{mv.group(1)}.{mv.group(2)}.{mv.group(3)}":
                print(f"KO   Static-Built-Using {sbu} : ne correspond pas à {version} du buildinfo")
                ok = False
            else:
                print(f"OK   Static-Built-Using {sbu} : paquet source et version amont égaux à {version} du buildinfo")
        deps = []
        for l in lignes:
            c = l.split("\t")
            if c[0] in ("path", "mod", "build"):
                print(f"{c[0]} : {' '.join(c[1:])}")
            elif c[0] == "dep":
                deps.append(c[1:3])
                print(f"dep : {' '.join(c[1:])}")
            elif c[0] == "=>":
                print(f"remplacement : {' '.join(c[1:])}")
                ok = False
                print("KO   remplacement de module : non traité")
            else:
                print(f"KO   ligne de modinfo inconnue : {c[0]}")
                ok = False
        print(f"dépendances compilées : {len(deps)}")
        for dep, v in deps:
            cand = f"vendor/{dep}/fichier.go"
            app = [(motifs, lic) for motifs, lic in stanzas if any(fnmatch.fnmatchcase(cand, x) for x in motifs)]
            if not app or app[-1][0] == ["*"]:
                print(f"KO   dep {dep} {v} : aucun paragraphe Files propre (couverte par « * » seul : {bool(app)})")
                ok = False
            else:
                print(f"OK   dep {dep} {v} : paragraphe Files {' '.join(app[-1][0])} ({app[-1][1]})")
        for motifs, lic in stanzas:
            for x in motifs:
                if x.startswith("vendor/") and not any(fnmatch.fnmatchcase(f"vendor/{d}/fichier.go", x) for d, _ in deps):
                    print(f"ÉCART paragraphe Files {x} ({lic}) : aucun module compilé ne lui correspond")
        # le copyright décrit les sources du paquet ; la bibliothèque standard n'y est pas (constat, pas un KO)
        if sbu is None:
            print(f"ÉCART bibliothèque standard de {version} : compilée dans le binaire, hors des sources, donc hors du copyright ; Built-Using {bu}")
        else:
            print(f"ÉCART bibliothèque standard de {version} : compilée dans le binaire, hors des sources, donc hors des paragraphes Files du copyright ; Comment d'en-tête {com}, contenu non contrôlé ; Static-Built-Using {sbu}")
    return ok


def lire_deb(b):
    """(champs du control, membres ar) d'un deb ; mêmes exigences qu'en mode deb."""
    ms = membres_ar(b)
    if [n for n, _ in ms] != ["debian-binary", "control.tar.xz", "data.tar.xz"] or ms[0][1] != b"2.0\n":
        raise Refus(f"membres ar ou debian-binary inattendus : {[n for n, _ in ms]}")
    ctl = paragraphes(fichier_tar(ms[1][1], "./control").decode("utf-8"))
    if len(ctl) != 1 or any(c not in ctl[0] for c in ("package", "version", "architecture")):
        raise Refus("control : Package, Version ou Architecture absent")
    return {k: v[0] for k, v in ctl[0].items()}, ms


def statuts(expr, spdx, politique):
    """Lignes de journal : pour chaque nom distinct de l'expression, identifiant SPDX ou non, classe dans la politique."""
    ids = {l["licenseId"].lower(): l["licenseId"] for l in spdx["licenses"]}
    out = []
    for n in sorted({m.strip("()") for m in expr.split()} - {"AND", "OR", ""}, key=str.lower):
        i = ids.get(n.lower())
        cl = next((c for c in ("deny", "warn", "allow") if i and any(fnmatch.fnmatchcase(i, x) for x in politique.get(c, []))), None)
        out.append(f"nom {n} : SPDX {i or 'non'} ; politique : {cl or ('absente' if i else '-')}")
    return out


def stdlib(deb, src, trad=None, spdx=None, politique=None, lies=False):
    """Composants du SBOM (deb, puis paquet source de la bibliothèque standard) ; Refus sur toute incohérence."""
    ctl, ms = lire_deb(deb)
    nom = ctl["package"]
    versions, bins = set(), []
    with tarfile.open(fileobj=io.BytesIO(ms[2][1]), mode="r:xz") as t:
        for m in t.getmembers():
            if m.name.startswith("./usr/bin/") and m.isfile():
                f = t.extractfile(m)
                if f is None:
                    raise Refus(f"{m.name} : illisible")
                bins.append(f.read())
                v, _ = infos_build(bins[-1])
                print(f"binaire {m.name} : {v}")
                versions.add(v)
    if len(versions) != 1:
        raise Refus(f"versions de Go dans ./usr/bin : {sorted(versions)}, une seule attendue")
    go = versions.pop()
    sctl, sms = lire_deb(src)
    print(f"paquet de la bibliothèque standard : {sctl['package']} {sctl['version']} {sctl['architecture']}")
    if not re.fullmatch(r"golang-\d+\.\d+-src", sctl["package"]):
        raise Refus(f"{sctl['package']} n'est pas un paquet golang-X.Y-src")
    amont = re.sub(r"^\d+:", "", sctl["version"]).rsplit("-", 1)[0]
    if "go" + amont != go:
        raise Refus(f"version amont {amont} du paquet, {go} dans le binaire")
    print(f"OK   {go} du binaire = version amont {amont} de {sctl['package']}")
    ecartes = set()
    if lies:   # règle des paragraphes non liés : un seul binaire, chaque motif probant contre, sinon gardé
        if len(bins) != 1:
            raise Refus(f"règle des paragraphes non liés : {len(bins)} binaire(s) dans ./usr/bin, 1 attendu")
        idx = index_source(sms[2][1])
        if not idx:
            raise Refus("règle des paragraphes non liés : aucun paquet de la source indexé")
        print(f"## règle des paragraphes non liés : {len(idx)} paquet(s) dans la source, {sum(idx.values())} à absence probante possible")
        ps = paragraphes(fichier_tar(sms[2][1], f"./usr/share/doc/{sctl['package']}/copyright").decode("utf-8"))
        nf = 0
        for k, p in enumerate(ps[1:], 2):
            if "files" not in p:
                continue
            nf += 1
            cl = classer(p, bins[0], idx)
            if not any(c[2] for c in cl):
                ecartes.add(k)
                print(f"écarté : paragraphe {k} ({p.get('license', ('', []))[0]}) ; {len(cl)} motif(s)")
                for x, c, _ in cl:
                    print(f"  motif : {x} ({c})")
            else:   # gardé : les motifs qui le gardent, entiers
                print(f"gardé : paragraphe {k} ({p.get('license', ('', []))[0]}) ; {sum(c[2] for c in cl)} motif(s) qui le gardent sur {len(cl)}")
                for x, c, g in cl:
                    if g:
                        print(f"  motif : {x} ({c})")
        print(f"écartés : {len(ecartes)} sur {nf} paragraphe(s) Files")
    comps = []
    for n, c, v, a, membres in ((nom, None, ctl["version"], ctl["architecture"], ms),
                                (sctl["package"], None, sctl["version"], sctl["architecture"], sms)):
        cr = fichier_tar(membres[2][1], f"./usr/share/doc/{n}/copyright")
        print(f"## copyright de {n} : sha256 {hashlib.sha256(cr).hexdigest()} ({len(cr)} octets)")
        try:
            expr, j = analyser(cr.decode("utf-8"), souple=(n != nom),
                               trad={e["nom"]: e for e in (trad or []) if e["paquet"] == n and e["version"] == v} if n != nom else None,
                               ecarter=ecartes if n != nom else None)
        except Refus as e:
            for l in getattr(e, "journal", []):
                print(l)
            raise
        for l in j:
            print(l)
        purl = f"pkg:deb/debian/{n}@{v}?arch={a}"
        print(f"{purl} : {expr}")
        if spdx is not None and n != nom:
            for l in statuts(expr, spdx, politique or {}):
                print(l)
        comps += sbom(purl, n, v, expr)["components"]
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "components": comps}


SUFFIXES = {"aix", "android", "darwin", "dragonfly", "freebsd", "hurd", "illumos", "ios", "js", "linux", "nacl", "netbsd",
            "openbsd", "plan9", "solaris", "wasip1", "windows", "zos", "386", "amd64", "arm", "arm64", "loong64", "mips",
            "mipsle", "mips64", "mips64le", "ppc64", "ppc64le", "riscv64", "s390x", "sparc64", "wasm", "unix"}


def index_source(data_tar):
    """{paquet : True si un .go hors _test.go, sans contrainte de build ni suffixe d'OS ou d'architecture, a une fonction à corps}."""
    idx = {}
    with tarfile.open(fileobj=io.BytesIO(data_tar), mode="r:xz") as t:
        for m in t.getmembers():
            r = re.fullmatch(r"\./usr/(?:share|lib)/go-\d+\.\d+/src/(.+)/([^/]+)\.go", m.name)
            if not r or not m.isfile() or r.group(2).endswith("_test"):
                continue
            pq, base = r.groups()
            idx.setdefault(pq, False)
            if set(base.split("_")[1:]) & SUFFIXES:
                continue
            f = t.extractfile(m)
            x = f.read().decode("utf-8", "replace") if f else ""
            if re.search(r"^//go:build ", x, re.M):
                continue
            if re.search(r"^func [^\n]*\{\s*$", x, re.M):
                idx[pq] = True
    return idx


def classer(p, b, idx=None):
    """[(motif, classe, garde)] ; idx=None : classement de l'étude noms ; idx donné : l'absence n'écarte que si elle est probante."""
    classes = []
    for x in " ".join([p["files"][0]] + p["files"][1]).split():
        if x.startswith("debian/"):
            classes.append((x, "empaquetage", False))
        elif x.startswith("src/cmd/"):
            classes.append((x, "cmd", False))
        elif "/testdata/" in x:
            classes.append((x, "testdata", False))
        elif x == "*" or not x.startswith("src/") or "*" in x.rsplit("/", 1)[0]:
            classes.append((x, "indéterminé", True))
        else:
            pq = x[4:].rsplit("/", 1)[0]
            n = b.count(b"\x00" + (pq + ".").encode())
            ns = b.count(b"\x00" + (pq + "/").encode()) if idx is not None and "*" in x.rsplit("/", 1)[1] else 0
            if ns:   # règle seule : en DEP-5, * traverse les /, le motif couvre les sous-paquets
                classes.append((x, f"{pq} : {n}, sous-paquets : {ns}", True))
            elif idx is None or n > 0:
                classes.append((x, f"{pq} : {n}", n > 0))
            elif not idx.get(pq):
                classes.append((x, f"{pq} : 0, absence non probante ({'aucune fonction à corps hors contrainte' if pq in idx else 'paquet absent de la source'})", True))
            else:
                classes.append((x, f"{pq} : 0, absence probante", False))
    return classes


CANDIDATS = {"FreeBSD": ["BSD-2-Clause-FreeBSD", "BSD-2-Clause-Views", "BSD-2-Clause"], "BSD-3-clause-svgpan": ["BSD-3-Clause"],
             "X11": ["X11", "MIT"], "MPEG": [], "noderivs": []}


def mots(x):
    return re.sub(r"[^a-z0-9]+", " ", x.lower()).split()


def etude_noms(deb, src, details):
    """Lignes de journal de l'étude ; Refus sur une incohérence."""
    import difflib
    ctl, ms = lire_deb(deb)
    bins = []
    with tarfile.open(fileobj=io.BytesIO(ms[2][1]), mode="r:xz") as t:
        for m in t.getmembers():
            if m.name.startswith("./usr/bin/") and m.isfile():
                f = t.extractfile(m)
                if f is None:
                    raise Refus(f"{m.name} : illisible")
                bins.append((m.name, f.read()))
    if len(bins) != 1:
        raise Refus(f"{len(bins)} fichier(s) dans ./usr/bin, 1 attendu")
    nb, b = bins[0]
    print(f"binaire {nb} : {infos_build(b)[0]}")
    for pq, attendu in (("runtime", True), ("fmt", True), ("cmd/link/internal/ld", False)):
        n = b.count(b"\x00" + (pq + ".").encode())
        ok = (n > 0) == attendu
        print(f"{'OK  ' if ok else 'KO  '} témoin {pq} : {n} occurrence(s) de « \\0{pq}. », {'présence' if attendu else 'absence'} attendue")
        if not ok:
            raise Refus(f"témoin {pq} contredit la méthode")
    sctl, sms = lire_deb(src)
    if not re.fullmatch(r"golang-\d+\.\d+-src", sctl["package"]):
        raise Refus(f"{sctl['package']} n'est pas un paquet golang-X.Y-src")
    cr = fichier_tar(sms[2][1], f"./usr/share/doc/{sctl['package']}/copyright").decode("utf-8")
    ps = paragraphes(cr)
    autonomes = {p["license"][0]: p for p in ps[1:] if "files" not in p and "license" in p and p["license"][1]}
    lies = {}
    print(f"## paragraphes Files de {sctl['package']} {sctl['version']}")
    for k, p in enumerate(ps[1:], 2):
        if "files" not in p:
            continue
        lic = p.get("license", ("", []))[0]
        classes = classer(p, b)
        lie = any(c[2] for c in classes)
        lies.setdefault(lic, []).append(lie)
        resume = " ; ".join(sorted({c[1] if ":" not in c[1] else c[1] for c in classes}))
        print(f"paragraphe {k} ({lic}) : {'LIÉ' if lie else 'non lié'} ; {len(classes)} motif(s) : {resume[:200]}")
        for x, c, l in classes:   # motifs liés ou indéterminés, entiers : ce qui fait pencher le paragraphe
            if l:
                print(f"  motif lié : {x} ({c})")
    print("## noms de licence")
    for lic, l in sorted(lies.items(), key=lambda x: x[0].lower()):
        print(f"nom {lic} : {sum(l)} paragraphe(s) lié(s) sur {len(l)}")
    print("## comparaison des textes (mots normalisés, pas la correspondance de SPDX)")
    for lic, cands in CANDIDATS.items():
        p = autonomes.get(lic)
        if p is None:
            print(f"{lic} : pas de paragraphe License autonome")
            continue
        a = mots("\n".join(p["license"][1]))
        print(f"{lic} : {len(a)} mots ; sha256 {hashlib.sha256(texte_licence(p).encode('utf-8')).hexdigest()}")
        for c in cands:
            f = f"{details}/{c}.json"
            if not os.path.isfile(f):
                print(f"  {c} : texte absent de la liste")
                continue
            d = json.load(open(f, encoding="utf-8"))
            bb = mots(d.get("licenseText", ""))
            sm = difflib.SequenceMatcher(a=a, b=bb, autojunk=False)
            ecarts = [op for op in sm.get_opcodes() if op[0] != "equal"]
            print(f"  {c}{' (déprécié)' if d.get('isDeprecatedLicenseId') else ''} : {len(bb)} mots, ratio {sm.ratio():.3f}, {len(ecarts)} écart(s)")
            for op, i1, i2, j1, j2 in ecarts[:6]:
                print(f"    {op} : {' '.join(a[i1:i2])[:70]} | {' '.join(bb[j1:j2])[:70]}")
    return True


def entete(texte):
    """En-tête de commentaire d'un fichier source de Go : lignes « // » du début, préfixe « // » ou « //» retiré."""
    out = []
    for ligne in texte.splitlines():
        if ligne == "//" or ligne.startswith("// "):
            out.append(ligne[3:])
        else:
            break
    return "\n".join(out)


def bloc(texte, debut, fin):
    """Bloc de commentaire d'un fichier source : de la ligne « debut » (unique) à la première ligne « fin » qui suit, comparées
    après retrait du préfixe « // » et des blancs ; chaque ligne rendue sous cette forme. Refus si un repère manque."""
    lignes = [re.sub(r"^\s*//", "", x).strip() for x in texte.splitlines()]
    i = [n for n, x in enumerate(lignes) if x == debut]
    if len(i) != 1:
        raise Refus(f"repère de début « {debut} » : {len(i)} ligne(s), 1 attendue")
    j = [n for n in range(i[0], len(lignes)) if lignes[n] == fin]
    if not j:
        raise Refus(f"repère de fin « {fin} » absent après le début")
    return "\n".join(lignes[i[0]:j[0] + 1])


def lire_archive_go(b, chemins):
    """Fichiers ordinaires demandés de l'archive officielle de Go (tar.gz, racine go/), lus en mémoire ; Refus sinon."""
    try:
        t = tarfile.open(fileobj=io.BytesIO(b), mode="r:gz")
    except tarfile.TarError as e:
        raise Refus(f"archive de Go illisible (tar.gz attendu) : {e}")
    out, vus, n = {}, {}, 0
    with t:
        for m in t:
            n += 1
            if not (m.name == "go" or m.name.startswith("go/")):
                raise Refus(f"membre hors de la racine go/ : {m.name!r}")
            if m.name in chemins:
                vus[m.name] = vus.get(m.name, 0) + 1
                if not m.isfile():
                    raise Refus(f"{m.name} : pas un fichier ordinaire (type {m.type!r})")
                f = t.extractfile(m)
                if f is None:
                    raise Refus(f"{m.name} : illisible")
                out[m.name] = f.read()
    for c in chemins:
        if vus.get(c, 0) != 1:
            raise Refus(f"{c} : {vus.get(c, 0)} entrée(s) dans l'archive, 1 attendue")
    print(f"archive : {n} membre(s), tous sous go/")
    return out


def comparer(a, details_id, details):
    """Lignes de comparaison en mots normalisés d'un texte avec un texte SPDX (pas la correspondance de SPDX)."""
    f = f"{details}/{details_id}.json"
    if not os.path.isfile(f):
        return [f"  {details_id} : texte absent de la liste"]
    bb = mots(json.load(open(f, encoding="utf-8")).get("licenseText", ""))
    return ecarts_mots(mots(a), bb, details_id)


def ecarts_mots(a, bb, etiquette):
    import difflib
    sm = difflib.SequenceMatcher(a=a, b=bb, autojunk=False)
    ec = [op for op in sm.get_opcodes() if op[0] != "equal"]
    out = [f"  {etiquette} : {len(a)} mots contre {len(bb)}, ratio {sm.ratio():.3f}, {len(ec)} écart(s)"]
    for op, i1, i2, j1, j2 in ec[:8]:
        out.append(f"    {op} : {' '.join(a[i1:i2])[:70]} | {' '.join(bb[j1:j2])[:70]}")
    return out


def bloc_comment(cr, debut, fin):
    """Bloc du Comment d'en-tête du copyright entre deux lignes repères (« . » = ligne vide), ou None."""
    p = paragraphes(cr)[0]
    if "comment" not in p:
        return None
    lignes = p["comment"][1]
    if debut not in lignes:
        return None
    i = lignes.index(debut) + 1
    j = lignes.index(fin) if fin in lignes[i:] else len(lignes)
    return "\n".join("" if x == "." else x for x in lignes[i:j])


def amont(deb, arch, table, details=None):
    """Composants du SBOM (deb, puis Go amont de l'archive) ; Refus sur toute incohérence."""
    ctl, ms = lire_deb(deb)
    nom = ctl["package"]
    bins = []
    with tarfile.open(fileobj=io.BytesIO(ms[2][1]), mode="r:xz") as t:
        for m in t.getmembers():
            if m.name.startswith("./usr/bin/") and m.isfile():
                f = t.extractfile(m)
                if f is None:
                    raise Refus(f"{m.name} : illisible")
                bins.append(f.read())
                print(f"binaire {m.name} : {infos_build(bins[-1])[0]}")
    if len(bins) != 1:
        raise Refus(f"{len(bins)} fichier(s) dans ./usr/bin, 1 attendu")
    b = bins[0]
    go = infos_build(b)[0]
    if not re.fullmatch(r"go\d+\.\d+\.\d+", go):
        raise Refus(f"version de Go du binaire hors de la forme goX.Y.Z : {go}")
    entrees = table.get("entrees") or []
    for e in entrees:
        if e.get("forme") not in ("fichier", "en-tête", "bloc") or not str(e.get("chemin", "")).startswith("go/") \
                or (e.get("forme") == "bloc" and not (e.get("debut") and e.get("fin"))):
            raise Refus(f"entrée de table illisible : {e.get('chemin')!r}, forme {e.get('forme')!r}")
    fic = lire_archive_go(arch, ["go/VERSION"] + [e["chemin"] for e in entrees])
    v = (fic["go/VERSION"].decode("utf-8").splitlines() or [""])[0]
    if v != go:
        raise Refus(f"go/VERSION de l'archive : {v!r}, {go} dans le binaire")
    print(f"OK   {go} du binaire = go/VERSION de l'archive")
    sa = hashlib.sha256(arch).hexdigest()
    ta = table.get("archive") or {}
    if ta.get("version") != go or ta.get("sha256") != sa:
        raise Refus(f"table pour l'archive {ta.get('version')} {ta.get('sha256')}, pas pour {go} {sa}")
    print(f"OK   table liée à cette archive ({go}, sha256 {sa})")
    for x, attendu in (("runtime/asm_amd64.s", True), ("runtime/asm_arm.s", False)):
        if (x.encode() in b) != attendu:
            raise Refus(f"témoin {x} : {'absent' if attendu else 'présent'} du binaire, la méthode de lien est contredite")
        print(f"OK   témoin {x} : {'présent' if attendu else 'absent'} du binaire")
    exprs, manque, textes = [], [], {}
    for e in entrees:
        brut = fic[e["chemin"]].decode("utf-8")
        texte = brut if e["forme"] == "fichier" else entete(brut) if e["forme"] == "en-tête" else bloc(brut, e["debut"], e["fin"])
        textes.setdefault(e["chemin"], texte)
        s = hashlib.sha256(texte.encode("utf-8")).hexdigest()
        print(f"## {e['chemin']} ({e['forme']}) : {len(texte.splitlines())} ligne(s), sha256 {s}")
        if details and e.get("candidat"):
            for ligne in comparer(texte, e["candidat"], details):
                print(ligne)
        if e.get("lien_binaire"):
            lie = e["lien_binaire"].encode() in b
            print(f"lien : « {e['lien_binaire']} » {'présent' if lie else 'absent'} dans le binaire")
            if not lie:
                print("écartée : fichier non lié au binaire")
                continue
        if s != e.get("texte_sha256"):
            print(f"ÉCART texte : sha256 {s}, table {e.get('texte_sha256')} : entrée non appliquée")
            manque.append(e["chemin"])
            continue
        if not e.get("revue"):
            print("entrée non revue par le propriétaire : non appliquée")
            manque.append(e["chemin"])
            continue
        print(f"appliquée : {e.get('expression') or 'hors de l expression'} ; revue : {e['revue']}")
        if e.get("expression") and e["expression"] not in exprs:
            exprs.append(e["expression"])
    expr = "NOASSERTION" if manque or not exprs else " AND ".join(exprs)
    print(f"entrées non appliquées : {len(manque)}{' (' + ', '.join(manque) + ')' if manque else ''}")
    cr = fichier_tar(ms[2][1], f"./usr/share/doc/{nom}/copyright").decode("utf-8")
    print("## constat : Comment d'en-tête du copyright du deb comparé aux textes de l'archive (pas un refus)")
    for debut, fin, chemins in (("Texte de la licence Go :", "Texte de la licence X11 :", ("go/LICENSE", "go/PATENTS")),
                                ("Texte de la licence X11 :", None, ("go/src/runtime/memmove_amd64.s",))):
        bloc = bloc_comment(cr, debut, fin)
        if bloc is None:
            print(f"  bloc « {debut} » absent du Comment")
            continue
        if not all(c in textes for c in chemins):
            print(f"  bloc « {debut} » : {', '.join(chemins)} hors de la table, non comparé")
            continue
        for ligne in ecarts_mots(mots(bloc), mots("\n".join(textes[c] for c in chemins)), f"« {debut} » contre {' + '.join(chemins)}"):
            print(ligne)
    comps = []
    rex, j = analyser(cr)
    for ligne in j:
        print(ligne)
    purl = f"pkg:deb/debian/{nom}@{ctl['version']}?arch={ctl['architecture']}"
    print(f"{purl} : {rex}")
    comps += sbom(purl, nom, ctl["version"], rex)["components"]
    purl = f"pkg:generic/go@{go[2:]}?checksum=sha256:{sa}"
    print(f"{purl} : {expr}")
    comps += sbom(purl, "go", go[2:], expr)["components"]
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "components": comps}


def sbom(purl, nom, version, expr):
    comp = {"type": "application", "name": nom, "version": version, "purl": purl}
    if expr != "NOASSERTION":
        comp["licenses"] = [{"expression": expr}]
    return {"bomFormat": "CycloneDX", "specVersion": "1.6", "components": [comp]}


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("mode", choices=["deb", "dep5", "modules", "stdlib", "noms", "amont"])
    p.add_argument("fichier")
    p.add_argument("source", nargs="?", help="mode stdlib : deb de golang-X.Y-src ; mode amont : archive officielle de Go")
    p.add_argument("--table", help="mode amont : table des textes de l'archive, revue, liée à l'archive (JSON)")
    p.add_argument("--sbom")
    p.add_argument("--purl")
    p.add_argument("--traductions", help="mode stdlib : traductions par nom, revues, liées au texte (JSON)")
    p.add_argument("--spdx", help="mode stdlib : licenses.json, pour journaliser le statut de chaque nom")
    p.add_argument("--policy", help="mode stdlib : politique, pour le même statut")
    p.add_argument("--lies", action="store_true", help="mode stdlib : écarter les paragraphes Files non liés au binaire")
    p.add_argument("--spdx-details", help="mode noms : dossier details de la liste SPDX")
    a = p.parse_args(argv)
    try:
        b = open(a.fichier, "rb").read()
        print(f"sha256 de l'entrée : {hashlib.sha256(b).hexdigest()} ({len(b)} octets)")
        if a.mode == "modules":
            return 0 if modules(b) else 1
        if a.mode == "noms":
            if not a.source or not a.spdx_details:
                raise Refus("deb de golang-X.Y-src et --spdx-details exigés")
            return 0 if etude_noms(b, open(a.source, "rb").read(), a.spdx_details) else 1
        if not a.sbom:
            raise Refus("--sbom exigé")
        if a.mode == "amont":
            if not a.source or not a.table:
                raise Refus("archive de Go et --table exigées")
            arch = open(a.source, "rb").read()
            print(f"sha256 de l'archive de Go : {hashlib.sha256(arch).hexdigest()} ({len(arch)} octets)")
            print(f"table : sha256 {hashlib.sha256(open(a.table, 'rb').read()).hexdigest()}")
            json.dump(amont(b, arch, json.load(open(a.table, encoding="utf-8")), a.spdx_details), open(a.sbom, "w"), indent=1)
            return 0
        if a.mode == "stdlib":
            if not a.source:
                raise Refus("deb de golang-X.Y-src exigé")
            src = open(a.source, "rb").read()
            print(f"sha256 du paquet de la bibliothèque standard : {hashlib.sha256(src).hexdigest()} ({len(src)} octets)")
            trad = json.load(open(a.traductions, encoding="utf-8")) if a.traductions else None
            spdx = json.load(open(a.spdx, encoding="utf-8")) if a.spdx else None
            pol = json.load(open(a.policy, encoding="utf-8")) if a.policy else None
            json.dump(stdlib(b, src, trad, spdx, pol, a.lies), open(a.sbom, "w"), indent=1)
            return 0
        if a.mode == "deb":
            ms = membres_ar(b)
            noms = [n for n, _ in ms]
            if noms != ["debian-binary", "control.tar.xz", "data.tar.xz"]:
                raise Refus(f"membres ar : {noms}")
            if ms[0][1] != b"2.0\n":
                raise Refus("debian-binary différent de 2.0")
            ctl = paragraphes(fichier_tar(ms[1][1], "./control").decode("utf-8"))
            if len(ctl) != 1 or any(c not in ctl[0] for c in ("package", "version", "architecture")):
                raise Refus("control : Package, Version ou Architecture absent")
            nom, version, arch = (ctl[0][c][0] for c in ("package", "version", "architecture"))
            if not re.fullmatch(r"[a-z0-9][a-z0-9.+-]+", nom):
                raise Refus(f"nom de paquet invalide : {nom!r}")
            print(f"paquet : {nom} {version} {arch}")
            cr = fichier_tar(ms[2][1], f"./usr/share/doc/{nom}/copyright")
            purl = f"pkg:deb/debian/{nom}@{version}?arch={arch}"
        else:
            if not a.purl:
                raise Refus("--purl exigé en mode dep5")
            m = re.fullmatch(r"pkg:deb/[^/]+/([^@]+)@([^?#]+)(\?.*)?", a.purl)
            if not m:
                raise Refus(f"purl invalide : {a.purl}")
            cr, purl, nom, version = b, a.purl, m.group(1), m.group(2)
        print(f"copyright : sha256 {hashlib.sha256(cr).hexdigest()} ({len(cr)} octets)")
        expr, j = analyser(cr.decode("utf-8"))
        for l in j:
            print(l)
        print(f"purl : {purl}")
        print(f"expression du paquet : {expr}")
        json.dump(sbom(purl, nom, version, expr), open(a.sbom, "w"), indent=1)
        return 0
    except (Refus, UnicodeDecodeError, tarfile.TarError, ValueError) as e:
        print(f"REFUS : {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
