"""Partie B, hors de Hermeto : composer (PHP), conan, meson, CMake FetchContent, sous-modules git (C, C++), et poetry, Pipfile,
Gradle (verification-metadata.xml), NuGet (packages.lock.json). Lecture seule, rien n'est exécuté ni évalué.

Ce que ces verrous épinglent n'est pas égal :
  fort   : sha256/sha512 du fichier (meson, poetry, Pipfile, Gradle, NuGet), commit git entier (composer, sous-modules, CMake par commit)
  faible : composer sans shasum ni commit, conan (révision = md5 de la recette) : l'entrée est « à compléter »
"""
import base64
import configparser
import pathlib
import re
import xml.etree.ElementTree as ET

from . import commun as X
from .python import lire_toml


# --- PHP ---

def composer(racine, sous=".", options=None):
    base = X.dans(racine, sous)
    d = X.est_dict(X.lire_json(X.texte(base / "composer.lock")), "composer.lock")
    if not isinstance(d.get("packages"), list):
        raise X.Refus("composer.lock : forme non prévue")
    r = []
    for liste, props in (("packages", []), ("packages-dev", ["dev"])):
        for p in d.get(liste) or []:
            X.est_dict(p, liste)
            nom, ver = p.get("name"), p.get("version")
            if not re.fullmatch(r"[a-z0-9_.-]+/[a-z0-9_.-]+", nom or "") or not isinstance(ver, str):
                raise X.Refus(f"composer.lock : paquet {nom!r} {ver!r}")
            s, dist = p.get("source") or {}, p.get("dist") or {}
            if p.get("type") == "metapackage":
                r.append(X.entree("composer", nom, ver, "local", url="metapackage"))
            elif dist.get("type") == "path":
                r.append(X.entree("composer", nom, ver, "local", url=dist.get("url")))
            elif dist.get("shasum") and dist.get("type") in ("zip", "tar"):
                # sha1 seulement : empreinte faible, gardée, mais il faut mieux (commit ou complément)
                h = X.hexa("sha1", dist["shasum"])
                com = s.get("reference") if s.get("type") == "git" and re.fullmatch(r"[0-9a-f]{40}", s.get("reference") or "") else None
                if com:
                    r.append(X.entree("composer", nom, ver, "git", commit=com, depot=s["url"], hashes=h, props=props))
                else:
                    r.append(X.entree("composer", nom, ver, "url", url=dist["url"], hashes=h, props=props, motif="sha1 seulement"))
            elif s.get("type") == "git":
                r.append(X.entree("composer", nom, ver, "git", commit=s.get("reference"), depot=s.get("url"), props=props))
            elif dist.get("url"):
                r.append(X.entree("composer", nom, ver, "url", url=dist["url"], props=props))
            else:
                raise X.Refus(f"composer.lock : {nom} sans source")
    return r


# --- C et C++ ---

def conan(racine, sous=".", options=None):
    d = X.est_dict(X.lire_json(X.texte(X.dans(racine, sous) / "conan.lock")), "conan.lock")
    if d.get("version") not in ("0.5",):
        raise X.Refus(f"conan.lock de version {d.get('version')!r} non prévue")
    if set(d) - {"version", "requires", "build_requires", "python_requires", "config_requires", "overrides"}:
        raise X.Refus(f"conan.lock : champs non prévus {sorted(d)}")
    r = []
    for k, props in (("requires", []), ("build_requires", ["build"]), ("python_requires", ["build"]), ("config_requires", ["build"])):
        for x in d.get(k) or []:
            m = re.fullmatch(r"([a-z0-9_+.-]+)/([^@#%\s]+)(?:@([^#%\s]+))?(?:#([0-9a-f]{32}))?(?:%[0-9.]+)?", x)
            if not m:
                raise X.Refus(f"conan.lock : {x!r}")
            q = {"rrev": m.group(4)} if m.group(4) else {}
            if m.group(3):
                u, _, ch = m.group(3).partition("/")
                q |= {"user": u, **({"channel": ch} if ch else {})}
            r.append(X.entree("conan", m.group(1), m.group(2), "registre", hashes={}, props=props, qualif=q,
                              motif="révision de recette (md5) seulement" if m.group(4) else "sans révision"))
    return r


def meson(racine, sous=".", options=None):
    base, r = X.dans(racine, sous) / "subprojects", []
    for f in sorted(base.glob("*.wrap")):
        c = configparser.RawConfigParser(strict=True)
        try:
            c.read_string(X.texte(f))
        except configparser.Error as e:
            raise X.Refus(f"{f.name} : {e}")
        if c.has_section("wrap-file"):
            w = c["wrap-file"]
            for a in ("source", "patch"):
                if f"{a}_url" in w:
                    h = X.hexa("sha256", w[f"{a}_hash"]) if f"{a}_hash" in w else {}
                    nom = w.get(f"{a}_filename") or pathlib.PurePosixPath(w[f"{a}_url"]).name
                    r.append(X.entree("generic", nom, None, "url", url=w[f"{a}_url"], hashes=h, props=["meson"]))
        elif c.has_section("wrap-git"):
            w = c["wrap-git"]
            rev = w.get("revision", "")
            r.append(X.entree("generic", f.stem, rev if re.fullmatch(r"[0-9a-f]{40}", rev) else (rev or None), "git",
                              commit=rev if re.fullmatch(r"[0-9a-f]{40}", rev) else None, depot=w.get("url"), props=["meson"]))
        elif not c.has_section("wrap-redirect"):
            raise X.Refus(f"{f.name} : wrap non prévu {c.sections()}")
    return r


def _arguments(t):
    """Appels FetchContent_Declare/ExternalProject_Add : [(fonction, [mots])], commentaires retirés, guillemets simples seulement."""
    t = re.sub(r"#\[(=*)\[.*?\]\1\]", "", t, flags=re.S)
    t = re.sub(r"(?m)#.*$", "", t)
    r = []
    for m in re.finditer(r"\b(FetchContent_Declare|ExternalProject_Add|file)\s*\(", t, re.I):
        i, prof, q = m.end(), 1, False
        while i < len(t) and prof:
            c = t[i]
            q = not q if c == '"' and t[i - 1] != "\\" else q
            prof += 0 if q else (c == "(") - (c == ")")
            i += 1
        mots = [a or b for a, b in re.findall(r'"((?:[^"\\]|\\.)*)"|([^\s"()]+)', t[m.end():i - 1])]
        r.append((m.group(1).lower(), mots))
    return r


def cmake(racine, sous=".", options=None):
    base, r = X.dans(racine, sous), []
    for f in sorted(list(base.rglob("CMakeLists.txt")) + list(base.rglob("*.cmake"))):
        for fonction, mots in _arguments(X.texte(f)):
            if not mots or (fonction == "file" and mots[0].upper() != "DOWNLOAD"):
                continue
            if fonction == "file":
                nom, url = pathlib.PurePosixPath(mots[1]).name, mots[1]
                o = {k.upper(): mots[i + 1] for i, k in enumerate(mots[:-1]) if k.upper() == "EXPECTED_HASH"}
                o = {"URL": url, **({"URL_HASH": o["EXPECTED_HASH"]} if o else {})}
            else:
                nom = mots[0]
                o = {k.upper(): mots[i + 1] for i, k in enumerate(mots[:-1]) if k.upper() in ("URL", "URL_HASH", "URL_MD5", "GIT_REPOSITORY", "GIT_TAG", "SOURCE_DIR")}
            if "${" in "".join(o.get(k, "") for k in ("URL", "URL_HASH", "GIT_REPOSITORY", "GIT_TAG")):
                r.append(X.entree("generic", nom, None, "url", url=o.get("URL") or o.get("GIT_REPOSITORY"), props=["cmake"], motif="valeur calculée par CMake, non évaluée"))
            elif "GIT_REPOSITORY" in o:
                tag = o.get("GIT_TAG", "")
                com = tag if re.fullmatch(r"[0-9a-f]{40}", tag) else None
                r.append(X.entree("generic", nom, tag or None, "git", commit=com, depot=o["GIT_REPOSITORY"], props=["cmake"]))
            elif "URL" in o:
                h = {}
                if "URL_HASH" in o:
                    a, _, v = o["URL_HASH"].partition("=")
                    h = X.hexa(a, v.lower())
                r.append(X.entree("generic", nom, None, "url", url=o["URL"], hashes=h, props=["cmake"]))
    return r


def sousmodules(racine, sous=".", options=None):
    """.gitmodules, et les commits notés dans l'arbre (options["arbre"] : {chemin: commit}, relevé de git ls-tree)."""
    base, r = X.dans(racine, sous), []
    f = base / ".gitmodules"
    if not f.is_file():
        return r
    c = configparser.RawConfigParser(strict=True)
    c.read_string("\n".join(l.strip() for l in X.texte(f).splitlines()))
    arbre = (options or {}).get("arbre") or {}
    for s in c.sections():
        url, chemin = c[s].get("url"), c[s].get("path")
        com = arbre.get(chemin)
        r.append(X.entree("generic", chemin, com, "git", commit=com, depot=url, props=["sous-module"]))
    return r


# --- autres formats de langages couverts ---

def poetry(racine, sous=".", options=None):
    d, r = lire_toml(X.texte(X.dans(racine, sous) / "poetry.lock")), []
    if str((d.get("metadata") or {}).get("lock-version")).split(".")[0] != "2":
        raise X.Refus(f"poetry.lock de version {(d.get('metadata') or {}).get('lock-version')!r} non prévue")
    for p in d.get("package", []):
        nom, ver, s = X.nom_pypi(p["name"]), p["version"], p.get("source") or {}
        g = p.get("groups")
        props = ["dev"] if p.get("category") == "dev" or (g and "main" not in g) else []
        if s.get("type") == "git":
            r.append(X.entree("pypi", nom, ver, "git", commit=s.get("resolved_reference"), depot=s.get("url"), props=props))
        elif s.get("type") in ("directory", "file"):
            r.append(X.entree("pypi", nom, ver, "local" if s["type"] == "directory" else "fichier", url=s.get("url")))
        elif s.get("type") in (None, "legacy", "url"):
            fs = p.get("files") or []
            for f in fs:
                a, _, v = f["hash"].partition(":")
                r.append(X.entree("pypi", nom, ver, "url" if s.get("type") == "url" else "registre", url=s.get("url") if s.get("type") == "url" else None,
                                  hashes=X.hexa(a, v), props=props))
            if not fs:
                r.append(X.entree("pypi", nom, ver, "registre", props=props))
        else:
            raise X.Refus(f"poetry.lock : source non prévue {s!r}")
    return r


def pipfile(racine, sous=".", options=None):
    d, r = X.est_dict(X.lire_json(X.texte(X.dans(racine, sous) / "Pipfile.lock")), "Pipfile.lock"), []
    if (d.get("_meta") or {}).get("pipfile-spec") != 6:
        raise X.Refus("Pipfile.lock : forme non prévue")
    for k, props in (("default", []), ("develop", ["dev"])):
        for nom, p in (d.get(k) or {}).items():
            if "git" in p:
                r.append(X.entree("pypi", X.nom_pypi(nom), None, "git", commit=p.get("ref"), depot=p["git"], props=props))
            elif "version" in p:
                m = re.fullmatch(r"==(.+)", p["version"])
                if not m:
                    raise X.Refus(f"Pipfile.lock : {nom} {p['version']!r}")
                for h in p.get("hashes") or [None]:
                    r.append(X.entree("pypi", X.nom_pypi(nom), m.group(1), "registre", hashes=X.hexa(*h.split(":", 1)) if h else {}, props=props))
            else:
                r.append(X.entree("pypi", X.nom_pypi(nom), None, "local", url=p.get("path")))
    return r


NS = "{https://schema.gradle.org/dependency-verification}"


def gradle(racine, sous=".", options=None):
    t = X.texte(X.dans(racine, sous) / "gradle/verification-metadata.xml")
    if "<!DOCTYPE" in t or "<!ENTITY" in t:
        raise X.Refus("verification-metadata.xml : DTD refusée")
    try:
        x = ET.fromstring(t)
    except ET.ParseError as e:
        raise X.Refus(f"verification-metadata.xml : {e}")
    r = []
    for c in x.iter(NS + "component"):
        for a in c.findall(NS + "artifact"):
            for alg in ("sha512", "sha256"):
                for e in a.findall(NS + alg):
                    r.append(X.entree("maven", f"{c.get('group')}/{c.get('name')}", c.get("version"), "registre", url=a.get("name"), hashes=X.hexa(alg, e.get("value"))))
                    for aussi in e.findall(NS + "also-trust"):
                        r.append(X.entree("maven", f"{c.get('group')}/{c.get('name')}", c.get("version"), "registre", url=a.get("name"), hashes=X.hexa(alg, aussi.get("value"))))
            if not any(a.findall(NS + k) for k in ("sha512", "sha256")):
                r.append(X.entree("maven", f"{c.get('group')}/{c.get('name')}", c.get("version"), "registre", url=a.get("name"),
                                  motif="signature PGP ou empreinte faible seulement"))
    return r


def nuget(racine, sous=".", options=None):
    d, r = X.est_dict(X.lire_json(X.texte(X.dans(racine, sous) / "packages.lock.json").lstrip("﻿")), "packages.lock.json"), []
    if d.get("version") not in (1, 2):
        raise X.Refus(f"packages.lock.json de version {d.get('version')!r} non prévue")
    for cadre, ps in (d.get("dependencies") or {}).items():
        for nom, p in ps.items():
            if p.get("type") == "Project":
                r.append(X.entree("nuget", nom, None, "local"))
                continue
            h = {"sha512": base64.b64decode(p["contentHash"], validate=True).hex()} if p.get("contentHash") else {}
            # contentHash : sha512 du paquet sans sa signature de dépôt (mesuré sur 12 paquets de nuget.org), pas du fichier téléchargé
            r.append(X.entree("nuget", nom, p["resolved"], "registre", hashes=h, forme=X.NUGET_SANS_SIGNATURE if h else None))
    return r


LECTEURS = {"composer": composer, "conan": conan, "meson": meson, "cmake": cmake, "sousmodules": sousmodules, "poetry": poetry,
            "pipfile": pipfile, "gradle": gradle, "nuget": nuget}
