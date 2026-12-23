"""Classe les avis que les noms Nix masquaient (cadrage-tri-avis.md). Échoue si un avis n'a pas exactement une classe."""
import collections, contextlib, glob, importlib.util, io, json, os, sys
T = sys.argv[1]; ici = os.path.dirname(os.path.abspath(__file__))
sp = importlib.util.spec_from_file_location("tri", ici + "/../tri_avis.py"); m = importlib.util.module_from_spec(sp)
with contextlib.redirect_stdout(io.StringIO()): sp.loader.exec_module(m)
deja = {k[3] for k in m.j} | {c for e in m.j.values() for c in e["cve"]}
R = {}
def r(c, p, ids, w):
    for i in ids.split(): R[(p, i)] = (c, w)
g = "gnu:glibc"
r("A", g, "CVE-2026-100290 CVE-2026-115819 CVE-2026-18374 CVE-2026-19499 CVE-2026-19542 CVE-2026-77117 CVE-2026-80489 CVE-2026-84243 CVE-2026-8674 CVE-2026-86805 CVE-2026-89092 CVE-2026-97399",
  "correctif de la branche 2.44 repris par nixpkgs (2.44-master.patch, glibc 2.44-79)")
r("A", g, "CVE-2026-0861", "versions 2.30 à 2.42 selon l'avis de glibc ; ici 2.44")
r("B", g, "CVE-2019-1010023", "vise ldd, absent de l'image")
r("E", g, "CVE-2026-136270 CVE-2026-95818", "demande un programme setuid ou setgid : aucun dans l'image")
r("E", g, "CVE-2026-146837", "catopen : aucun binaire hors glibc ne l'appelle")
r("E", g, "CVE-2026-146838", "locale yi_US : l'image n'a que C.utf8")
r("D", g, "CVE-2026-121758 CVE-2026-124024", "git ouvre le module de conversion que nomme le dépôt cloné (MESURÉ) ; effet lu : git tombe, la tâche échoue. NON corrigé")
r("C", g, "CVE-2026-126765 CVE-2010-4756", "motif glob choisi par l'attaquant ; seule la bibliothèque GSSAPI de krb5 appelle glob")
r("C", g, "CVE-2026-145112", "manque de mémoire pendant une expression régulière ; celles de la tâche sont écrites par nous, git log et git checkout n'en lisent pas dans le dépôt (jugé). NON corrigé")
r("C", g, "CVE-2019-1010022 CVE-2019-1010024 CVE-2019-1010025", "contournement d'une protection, exige déjà une autre faille ; contesté par glibc")
r("E", "libexpat_project:libexpat", "CVE-2026-137951 CVE-2026-137992 CVE-2026-139881 CVE-2026-141595 CVE-2026-141596 CVE-2026-154165",
  "XML choisi par l'attaquant : git-remote-http ne nomme aucune fonction XML, git-http-push (envoi) et pyexpat ne sont pas appelés. NON corrigé")
r("B", "kernel:util-linux", "CVE-2026-3184", "vise le programme login d'util-linux, absent (bibliothèques seules)")
r("E", "kernel:util-linux", "CVE-2026-53613", "montage restreint par un programme setuid : aucun setuid ; libmount est là, mais aucun binaire ne la charge")
for i in ("unicode", "icu-project"): r("E", i + ":international_components_for_unicode", "CVE-2026-137326", "ni node ni libicui18n ne nomment ucnv_setSubstString, ucnv_clone ou ucnv_safeClone. NON corrigé")
r("B", "gnu:libidn2", "GHSA-j6m4-68hc-mqq9", "homonyme : paquet npm malveillant du même nom")
r("B", "zlib:zlib", "GHSA-g857-hhfv-j68w", "homonyme : zlib de Ruby")
r("B", "cloudflare:zlib", "GHSA-g857-hhfv-j68w", "homonyme : zlib de Ruby")
r("B", "cloudflare:zlib", "CVE-2023-6992", "vise la variante de zlib tenue par Cloudflare ; l'image a zlib d'origine")
r("B", "curl_project:curl", "CVE-2013-2617", "homonyme : paquet Ruby curl")
r("B", "mit:kerberos_5", "CVE-2007-3149", "vise sudo, absent")
r("C", "gnu:coreutils", "CVE-2016-2781", "chroot --userspec, non appelé par la tâche")
r("E", "gnu:gcc", "CVE-2023-4039", "AArch64 seulement ; image x86_64")
r("A", "sqlite:sqlite", "BIT-sqlite-2024-0232 BIT-sqlite-2025-29088 BIT-sqlite-2025-6965", "corrigé en 3.43.2, 3.49.1 et 3.50.2 selon les avis CVE ; ici 3.54.1")
t = {}; faute = 0; doubles = set()
for f in sorted(glob.glob(T + "/noms/*.json")):
    nom, ed, pr = os.path.basename(f)[:-5].split(",")[:3]
    if nom == "temoin": continue
    for x in json.load(open(f))["matches"]:
        v = x["vulnerability"]; i = v["id"]; p = f"{ed}:{pr}"
        if i in deja or i.replace("BIT-" + pr + "-", "CVE-") in deja: doubles.add(i); continue
        if (p, i) not in R: print("KO   sans classe", p, i); faute = 1; continue
        t[(p, i)] = (v["severity"], len(v.get("knownExploited") or []))
if faute or set(R) - set(t): print("KO   règle sans avis", set(R) - set(t)); sys.exit(1)
u = {(p.split(":")[1], i): (R[(p, i)][0], s, k, R[(p, i)][1]) for (p, i), (s, k) in t.items()}
print(f"{len(doubles)} avis déjà triés ; {len(u)} avis masqués, une classe chacun : {dict(sorted(collections.Counter(x[0] for x in u.values()).items()))} ; KEV : {sum(1 for x in u.values() if x[2])}")
print("\n| classe | produit | avis | gravité (Grype) | raison |\n|---|---|---|---|---|")
for (p, i), (c, s, k, w) in sorted(u.items(), key=lambda x: ("DCEBA".index(x[1][0]), x[0])): print(f"| {c} | {p} | {i} | {s} | {w} |")
