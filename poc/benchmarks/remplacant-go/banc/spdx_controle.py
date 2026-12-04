"""Contrôle des SBOM SPDX 2.3 (bom.spdx.json) écrits par l'outil, règle par règle de la spécification SPDX 2.3 (clauses 6 à 11),
faute d'un schéma JSON officiel local. Identifiants de licences et d'exceptions : liste SPDX 3.28.0 de l'image cdxgen locale
(/opt/cdxgen/data/spdx-license-list.json, copiée à côté sous le nom donné en argument).

Contrôlé : champs obligatoires du document (spdxVersion, dataLicense CC0-1.0, SPDXID, name, documentNamespace URI absolu sans « # »,
creationInfo.created au format date UTC, creators préfixés Tool:/Organization:/Person:) ; paquets (SPDXID unique au format idstring,
name, downloadLocation, filesAnalyzed, licenseConcluded et licenseDeclared : NOASSERTION, NONE ou expression dont chaque identifiant
est dans la liste ou un LicenseRef défini dans hasExtractedLicensingInfos, checksums d'algorithme connu et de longueur juste,
externalRefs de catégorie connue, purl de forme pkg:type/…) ; relations (type connu, extrémités existantes, DESCRIBES depuis le document).

Usage : python3 -I spdx_controle.py <spdx-license-list.json> <bom.spdx.json …>
"""
import json
import re
import sys

liste = json.load(open(sys.argv[1]))
LICENCES = set(liste["licenses"])      # identifiant -> fiche (dont isDeprecated) ; les identifiants dépréciés restent valides
EXCEPTIONS = set(liste["exceptions"])
IDSTRING = re.compile(r"[A-Za-z0-9.\-]+")
SPDXID = re.compile(r"SPDXRef-[A-Za-z0-9.\-]+")
DATE = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
ALGOS = {"SHA1": 40, "SHA224": 56, "SHA256": 64, "SHA384": 96, "SHA512": 128, "SHA3-256": 64, "SHA3-384": 96, "SHA3-512": 128,
         "BLAKE2b-256": 64, "BLAKE2b-384": 96, "BLAKE2b-512": 128, "MD2": 32, "MD4": 32, "MD5": 32, "ADLER32": 8}
CATEGORIES = {"SECURITY", "PACKAGE-MANAGER", "PACKAGE_MANAGER", "PERSISTENT-ID", "PERSISTENT_ID", "OTHER"}
RELATIONS = {"DESCRIBES", "DESCRIBED_BY", "CONTAINS", "CONTAINED_BY", "DEPENDS_ON", "DEPENDENCY_OF", "DEPENDENCY_MANIFEST_OF",
             "BUILD_DEPENDENCY_OF", "DEV_DEPENDENCY_OF", "OPTIONAL_DEPENDENCY_OF", "PROVIDED_DEPENDENCY_OF", "TEST_DEPENDENCY_OF",
             "RUNTIME_DEPENDENCY_OF", "EXAMPLE_OF", "GENERATES", "GENERATED_FROM", "ANCESTOR_OF", "DESCENDANT_OF", "VARIANT_OF",
             "DISTRIBUTION_ARTIFACT", "PATCH_FOR", "PATCH_APPLIED", "COPY_OF", "FILE_ADDED", "FILE_DELETED", "FILE_MODIFIED",
             "EXPANDED_FROM_ARCHIVE", "DYNAMIC_LINK", "STATIC_LINK", "DATA_FILE_OF", "TEST_CASE_OF", "BUILD_TOOL_OF", "DEV_TOOL_OF",
             "TEST_OF", "TEST_TOOL_OF", "DOCUMENTATION_OF", "OPTIONAL_COMPONENT_OF", "METAFILE_OF", "PACKAGE_OF", "AMENDS",
             "PREREQUISITE_FOR", "HAS_PREREQUISITE", "REQUIREMENT_DESCRIPTION_FOR", "SPECIFICATION_FOR", "OTHER"}


def expression(e, refs):
    """None si e est une expression SPDX 2.3 valide (annexe D), sinon la raison."""
    if e in ("NOASSERTION", "NONE"):
        return None
    jetons = re.findall(r"\(|\)|[^\s()]+", e)
    i, prof, attendu_terme = 0, 0, True
    while i < len(jetons):
        t = jetons[i]
        if attendu_terme:
            if t == "(":
                prof += 1
            elif t.startswith("LicenseRef-") or t.startswith("DocumentRef-"):
                if not IDSTRING.fullmatch(t.split(":")[-1].replace("LicenseRef-", "")) or (t.startswith("LicenseRef-") and t not in refs):
                    return f"LicenseRef non défini ou mal formé : {t}"
                attendu_terme = False
            else:
                base = t[:-1] if t.endswith("+") else t
                if base not in LICENCES:
                    return f"identifiant hors de la liste SPDX : {t}"
                attendu_terme = False
                if i + 2 < len(jetons) and jetons[i + 1] == "WITH":
                    if jetons[i + 2] not in EXCEPTIONS:
                        return f"exception hors de la liste SPDX : {jetons[i + 2]}"
                    i += 2
        else:
            if t == ")":
                prof -= 1
                if prof < 0:
                    return "parenthèse fermante en trop"
            elif t in ("AND", "OR"):
                attendu_terme = True
            else:
                return f"opérateur attendu, trouvé {t}"
        i += 1
    if attendu_terme or prof:
        return "expression incomplète"
    return None


def controler(chemin):
    d = json.load(open(chemin))
    f = []
    if d.get("spdxVersion") != "SPDX-2.3":
        f.append("spdxVersion")
    if d.get("dataLicense") != "CC0-1.0":
        f.append("dataLicense")
    if d.get("SPDXID") != "SPDXRef-DOCUMENT":
        f.append("SPDXID du document")
    if not d.get("name"):
        f.append("name du document")
    ns = d.get("documentNamespace", "")
    if not re.match(r"[a-z][a-z0-9+.-]*://", ns) or "#" in ns:
        f.append(f"documentNamespace {ns!r}")
    ci = d.get("creationInfo") or {}
    if not DATE.fullmatch(ci.get("created", "")):
        f.append(f"creationInfo.created {ci.get('created')!r}")
    if not ci.get("creators") or not all(re.match(r"(Tool|Organization|Person): .+", c) for c in ci["creators"]):
        f.append(f"creators {ci.get('creators')!r}")
    refs = {x.get("licenseId") for x in d.get("hasExtractedLicensingInfos", [])}
    for x in d.get("hasExtractedLicensingInfos", []):
        if not re.fullmatch(r"LicenseRef-[A-Za-z0-9.\-]+", x.get("licenseId", "")) or not x.get("extractedText"):
            f.append(f"hasExtractedLicensingInfos {x.get('licenseId')!r}")
    ids = {"SPDXRef-DOCUMENT"}
    for p in d.get("packages", []):
        i = p.get("SPDXID", "")
        if not SPDXID.fullmatch(i) or i in ids:
            f.append(f"SPDXID {i!r}")
        ids.add(i)
        for k in ("name", "downloadLocation"):
            if not p.get(k):
                f.append(f"{i} {k}")
        if p.get("filesAnalyzed") not in (False, None) and "packageVerificationCode" not in p:
            f.append(f"{i} filesAnalyzed sans packageVerificationCode")
        for k in ("licenseConcluded", "licenseDeclared"):
            if k in p and (r := expression(p[k], refs)):
                f.append(f"{i} {k} : {r}")
        for c in p.get("checksums", []):
            n = ALGOS.get(c.get("algorithm"))
            if not n or not re.fullmatch("[0-9a-f]{%d}" % n, c.get("checksumValue", "")):
                f.append(f"{i} checksum {c}")
        for r in p.get("externalRefs", []):
            if r.get("referenceCategory") not in CATEGORIES:
                f.append(f"{i} referenceCategory {r.get('referenceCategory')!r}")
            if r.get("referenceType") == "purl" and not re.match(r"pkg:[a-z0-9.+-]+/", r.get("referenceLocator", "")):
                f.append(f"{i} purl {r.get('referenceLocator')!r}")
    decrit = False
    for r in d.get("relationships", []):
        t = r.get("relationshipType")
        if t not in RELATIONS:
            f.append(f"relationshipType {t!r}")
        for k in ("spdxElementId", "relatedSpdxElement"):
            v = r.get(k, "")
            if v not in ids and not v.startswith("DocumentRef-") and v not in ("NONE", "NOASSERTION"):
                f.append(f"relation vers un élément absent : {v}")
        decrit |= t == "DESCRIBES" and r.get("spdxElementId") == "SPDXRef-DOCUMENT"
    if not decrit and not d.get("documentDescribes"):
        f.append("aucun DESCRIBES")
    return len(d.get("packages", [])), len(d.get("relationships", [])), f


total, fautes = 0, {}
for c in sys.argv[2:]:
    n, r, f = controler(c)
    total += 1
    if f:
        fautes[c] = f
    print(f"{'OK  ' if not f else 'FAUTE'} {c} : {n} paquets, {r} relations{'' if not f else ' ; ' + str(len(f)) + ' fautes, dont ' + '; '.join(f[:3])}")
print(f"bilan : {total - len(fautes)} documents sans faute sur {total}")
