#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (2026-11-27), pas R1 : génère le Comment: d'en-tête de packaging/debian/copyright depuis l'archive
# épinglée de Go amont, au lieu d'un texte écrit à la main (cause de la 1.0.0-4 : « repris du fichier LICENSE », jamais mesuré).
# Textes : entrées revues de la table de la 13a (traductions-go-amont.json : go/LICENSE, go/PATENTS, en-tête de
# runtime/memmove_amd64.s, blocs de fiat-crypto et de SunPro), plus la notice de domaine public de aes_generic.go (sans entrée dans la
# table : elle n'entre dans aucune expression ; chemin, repères et sha256 ci-dessous, mesurés à 2026-11-27T12:53:54Z). Extraction par
# les fonctions entete() et bloc() de paquets.py (mêmes règles que le constat) ; chaque sha256 est comparé à celui de la table.
# Contrôles : deux générations égales ; décodage inverse du fichier produit (chaque texte redonne son sha256) ; tout ce qui suit
# l'en-tête égal octet pour octet à celui du commit bf5ad049 (1.0.0-3) ; règles de retrait de l'introduction mesurées ; constat de paquets.py (blocs « Go » et « X11 ») ; expression DEP-5 du deb inchangée ;
# faits de l'introduction mesurés sur le binaire du deb 1.0.0-3 (même code Go ; R2 vérifie le binaire de la 1.0.0-4).
# Limite : le constat de paquets.py ne couvre pas les trois blocs neufs ; seul le décodage inverse les couvre.
# Usage (racine du dépôt) : bash <ce fichier> <journal> verifier|ecrire
set -uo pipefail
export LC_ALL=C.UTF-8
J=$1 MODE=$2
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
case $MODE in verifier|ecrire) ;; *) echo "mode : verifier ou ecrire"; exit 1 ;; esac
GOA=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GOA_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
DEB3=$HOME/.cache/supply-chain-poc/07d/openpgp-go-entree/deb/sample-app_1.0.0-3_amd64.deb
DEB3_SHA=7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048
CR=poc/bricks/07d-deb-go126/packaging/debian/copyright
{
echo "# Comment: de debian/copyright généré depuis go1.26.11, mode $MODE, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
python3 -I - "$GOA" "$GOA_SHA" "$DEB3" "$DEB3_SHA" poc/bricks/13a-licences "$CR" "$MODE" \
  <(git show "HEAD:$CR") <(git show "bf5ad049:$CR") <<'EOP'
import hashlib, io, sys, tarfile
GOA, GOA_SHA, DEB3, DEB3_SHA, D13A, CR, MODE, HEADCR, CR0 = sys.argv[1:10]
sys.path.insert(0, D13A)
import json
import paquets as P
HEAD = open(HEADCR, encoding="utf-8").read()   # tube de git show : lu une seule fois
N = KO = 0
def attendu(lib, v, att):
    global N, KO
    N += 1; ok = v == att; KO += not ok
    print(f"{'OK  ' if ok else 'KO  '} {lib} : {v}" + ("" if ok else f" (attendu {att})"))
def sha(x): return hashlib.sha256(x if isinstance(x, bytes) else x.encode("utf-8")).hexdigest()
a = open(GOA, "rb").read(); d = open(DEB3, "rb").read()
attendu("sha256 de l'archive", sha(a), GOA_SHA)
attendu("sha256 du deb 1.0.0-3", sha(d), DEB3_SHA)
table = json.load(open(f"{D13A}/traductions-go-amont.json", encoding="utf-8"))
attendu("table liée à l'archive", (table["archive"]["version"], table["archive"]["sha256"]), ("go1.26.11", GOA_SHA))
E = {e["chemin"]: e for e in table["entrees"]}
attendu("entrées de la table, toutes revues", (len(E), all(e.get("revue") for e in E.values())), (5, True))
PD = {"chemin": "go/src/crypto/internal/fips140/aes/aes_generic.go", "forme": "bloc", "debut": "rijndael-alg-fst.c",
      "fin": "EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.",
      "texte_sha256": "ee16f079f3bb6829f925c958917e455acef4b90d2939b5a32ae495563175c4df"}
LIC, PAT = "go/LICENSE", "go/PATENTS"
MEM = "go/src/runtime/memmove_amd64.s"
FIAT = "go/src/crypto/internal/fips140/edwards25519/scalar.go"
SUN = "go/src/math/log.go"
# binaire du deb 1.0.0-3, et fichiers sources liés (méthode de x11-fichiers.py : chemin relatif présent dans le binaire)
k, data = 8, None
while k < len(d):
    h = d[k:k + 60]; n = h[:16].decode().strip(); t = int(h[48:58])
    if n == "data.tar.xz": data = d[k + 60:k + 60 + t]
    k += 60 + t + (t & 1)
b = tarfile.open(fileobj=io.BytesIO(data), mode="r:xz").extractfile("./usr/bin/sample-app").read()
attendu("sha256 du binaire du deb 1.0.0-3", sha(b)[:8], "ce1a6502")
src = {}
with tarfile.open(fileobj=io.BytesIO(a), mode="r:gz") as t:
    for m in t:
        if m.isfile() and m.name.startswith("go/src/") and "/testdata/" not in m.name and not m.name.endswith("_test.go") \
                and m.name.endswith((".go", ".s", ".h", ".c")):
            src[m.name] = t.extractfile(m).read()
lies = sorted(c for c in src if c[7:].encode() in b)
attendu("fichiers liés (701 comme R0)", len(lies), 701)
def porteurs(motif): return [c[7:] for c in lies if motif.encode() in src[c]]
attendu("fichiers liés portant « Stephen L. Moshier » (notice 8)", porteurs("Stephen L. Moshier"), [])
attendu("fichiers liés portant « Lucent Technologies » (notice 3)", porteurs("Lucent Technologies"), [MEM[7:]])
attendu("fichiers liés portant « Vita Nuova » (notice 3)", porteurs("Vita Nuova"), [MEM[7:]])
for nom in ("Russ Cox", "Bruce Ellis", "Forsyth"):   # nom seul : plus large que la ligne de copyright datée
    attendu(f"fichiers liés portant « {nom} » (notice 3)", porteurs(nom), [])
attendu("fichiers liés portant « Sun Microsystems » (notice 9)", porteurs("Sun Microsystems"), [SUN[7:]])
attendu("fichiers liés portant « The fiat-crypto Authors »", porteurs("The fiat-crypto Authors"), [FIAT[7:]])
attendu("fichiers liés portant « placed in the public domain »", porteurs("placed in the public domain"), [PD["chemin"][7:]])
fic = P.lire_archive_go(a, [LIC, PAT, MEM, FIAT, SUN, PD["chemin"]])
def extraire(e):
    brut = fic[e["chemin"]].decode("utf-8")
    return brut if e["forme"] == "fichier" else P.entete(brut) if e["forme"] == "en-tête" else P.bloc(brut, e["debut"], e["fin"])
T = {}
for c, e in list(E.items()) + [(PD["chemin"], PD)]:
    T[c] = extraire(e)
    attendu(f"sha256 du texte de {c} ({e['forme']}) = table", sha(T[c]), e["texte_sha256"])
# règles de l'introduction, mesurées : retrait gardé pour l'en-tête ; aucun blanc de début ni de fin pour les blocs
attendu("en-tête de memmove : lignes en retrait gardées", sum(1 for l in T[MEM].split("\n") if l[:1] == " "), 3)
attendu("blocs : aucune ligne à blanc de début ou de fin", [c for c in (FIAT, SUN, PD["chemin"]) for l in T[c].split("\n") if l != l.strip()], [])
INTRO = [
    "Le binaire /usr/bin/sample-app contient, liée statiquement, la bibliothèque",
    "standard de Go amont go1.26.11, sans paquet Debian (brique 07d) : archive",
    "officielle de go.dev go1.26.11.linux-amd64.tar.gz, sha256",
    f"{GOA_SHA}.",
    "Les textes ci-dessous sont recopiés de cette archive par",
    "poc/bricks/07d-deb-go126/copyright-go-amont.sh : go/LICENSE et go/PATENTS à",
    "l'octet près ; pour l'en-tête de runtime/memmove_amd64.s, seul le préfixe",
    "« // » suivi d'une espace est retiré, le retrait des lignes est gardé ; pour",
    "les trois autres notices, prises au milieu d'un fichier, le préfixe « // » et",
    "les blancs de début et de fin de ligne sont retirés.",
    "« Texte de la licence Go » : go/LICENSE (BSD-3-Clause), puis go/PATENTS.",
    "« Texte de la licence X11 » : en-tête de",
    "runtime/memmove_amd64.s (Inferno, MIT). Les autres notices sont celles des",
    "fichiers de go/src liés au binaire relevées par notices-liees.log et",
    "notices-liees-large.log (brique 07d) : fiat-crypto, SunPro, et le domaine",
    "public du code de référence de Rijndael (sans identifiant SPDX).",
    "Par rapport à la révision 1.0.0-3 : la notice 2 (The Go Authors) est portée",
    "par go/LICENSE ; la notice 3 (Lucent, Vita Nuova, Russ Cox, Ellis, Forsyth)",
    "est réduite à l'en-tête de runtime/memmove_amd64.s, seul fichier lié qui porte",
    "« Lucent Technologies » ou « Vita Nuova » ; aucun fichier lié ne porte",
    "« Russ Cox », « Bruce Ellis » ni « Forsyth » ;",
    "la notice 8 (Moshier) est retirée, aucun fichier lié ne la porte ; la notice 9",
    "(Sun Microsystems) est remplacée par le bloc entier de math/log.go.",
]
SECTIONS = [
    ("Notice de crypto/internal/fips140/edwards25519/scalar.go (fiat-crypto, BSD-1-Clause) :", [FIAT]),
    ("Notice de math/log.go (SunPro) :", [SUN]),
    ("Notice de crypto/internal/fips140/aes/aes_generic.go (domaine public) :", [PD["chemin"]]),
    ("Texte de la licence Go :", [LIC, PAT]),
    ("Texte de la licence X11 :", [MEM]),
]
def lignes(texte):
    x = texte.split("\n")
    if x and x[-1] == "": x = x[:-1]
    for l in x:
        if "\t" in l or "\r" in l or l != l.rstrip() or l == "." or (l and not l.strip()):
            raise P.Refus(f"ligne non codable en DEP-5 : {l!r}")
    return x
def generer():
    head = HEAD
    i = head.index("\n\nFiles: *\n")
    entete3 = head.split("\n")[:3]
    if not (entete3[0].startswith("Format: ") and entete3[1].startswith("Upstream-Name: ") and entete3[2].startswith("Source: ")
            and head.split("\n")[3].startswith("Comment: ")):
        raise P.Refus("en-tête de HEAD inattendu")
    C, pos = list(INTRO), []
    for titre, chemins in SECTIONS:
        C += ["", titre]
        for c in chemins:
            C.append(""); pos.append((c, len(C), len(lignes(T[c])))); C += lignes(T[c])
    out = "\n".join(entete3) + "\nComment: " + C[0] + "\n" + "".join((" ." if x == "" else " " + x) + "\n" for x in C[1:]) \
        + head[i + 1:]
    return out, C, pos, head[i + 1:]
g1, C, pos, queue = generer()
g2 = generer()[0]
attendu("deux générations égales", g1 == g2, True)
# décodage inverse du texte produit
L = g1.split("\n")
j = next(n for n, x in enumerate(L) if x.startswith("Comment: "))
D = [L[j][len("Comment: "):]]
for x in L[j + 1:]:
    if not x.startswith(" "): break
    D.append("" if x == " ." else x[1:])
attendu("décodage inverse du Comment: égal aux lignes générées", D == C, True)
for c, s, n in pos:
    txt = "\n".join(D[s:s + n]) + ("\n" if T[c].endswith("\n") else "")
    attendu(f"décodage de {c} : sha256 du texte", sha(txt), sha(T[c]))
# la queue est prise dans HEAD : la comparer à HEAD ne prouverait rien ; témoin indépendant, le copyright du commit bf5ad049 (1.0.0-3)
c0 = open(CR0, encoding="utf-8").read()
attendu("partie qui suit l'en-tête égale à celle du commit bf5ad049 (octet pour octet)", g1[g1.index("\n\nFiles: *\n"):] == c0[c0.index("\n\nFiles: *\n"):], True)
na = sum(1 for ch in "\n".join(D) if ord(ch) > 127)
print(f"Comment: {len(D)} lignes ; caractères non ASCII : {na} ({''.join(sorted(set(ch for ch in ''.join(D) if ord(ch) > 127)))})")
# constat de paquets.py, comme dans amont()
for debut, fin, chemins in (("Texte de la licence Go :", "Texte de la licence X11 :", (LIC, PAT)), ("Texte de la licence X11 :", None, (MEM,))):
    blc = P.bloc_comment(g1, debut, fin)
    r = P.ecarts_mots(P.mots(blc or ""), P.mots("\n".join(T[c] for c in chemins)), f"« {debut} » contre {' + '.join(chemins)}")
    for x in r: print(x)
    attendu(f"constat « {debut} » : écarts", r[0].rsplit(", ", 1)[-1], "0 écart(s)")
attendu("expression DEP-5 du deb inchangée", P.analyser(g1)[0], P.analyser(HEAD)[0])
print(f"sha256 du copyright généré : {sha(g1)} ({len(g1.encode())} octets, {g1.count(chr(10))} lignes)")
if MODE == "ecrire" and KO == 0:
    open(CR, "w", encoding="utf-8").write(g1)
    print(f"écrit : {CR}")
attendu(f"{CR} égal au texte généré (cmp)", open(CR, "rb").read() == g1.encode("utf-8"), True)
print(f"## bilan : {N} cas, {KO} écart(s)")
EOP
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
