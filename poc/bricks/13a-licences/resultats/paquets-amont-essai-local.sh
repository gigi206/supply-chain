#!/usr/bin/env bash
# Banc hors réseau du mode amont de paquets.py (brique 13a pour la 07d, étape 8, préparé à sec le 27/11/2026). Archives de Go
# synthétiques (petits tar.gz bâtis en mémoire avec les vrais LICENSE, PATENTS, VERSION et memmove_amd64.s de l'archive épinglée,
# lus sans rien extraire) et tables synthétiques, revue « banc » (ce n'est pas une revue du propriétaire) ; vrais debs lus en
# lecture seule (1.0.0-3 de la 07d, 1.0.0-2 de la 06), sha256 exigés. Rien n'est écrit hors du dossier de travail (0700, effacé à
# la fin) et du journal ; aucun fichier de la 13a n'est modifié.
# Révision du 27/11/2026 (forme « bloc », entrées fiat-crypto et SunPro) : quatre cas de bloc ajoutés, attendus des cas existants
# ajustés aux cinq entrées ; journal neuf (-2), celui du premier passage reste tel quel.
# Critère : une ligne OK par cas (code et motif attendus), aucune ligne KO en colonne 0.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/13a-licences/resultats/paquets-amont-essai-local.sh <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
ici=$(cd "$(dirname "$0")" && pwd)
P=$ici/../paquets.py
L=$ici/../licences.py
SPDX=${SPDX:?liste SPDX (mise exec)}
W=$HOME/.cache/supply-chain-poc/13a/amont-banc
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
DEB3=$HOME/.cache/supply-chain-poc/07d/openpgp-go-entree/deb/sample-app_1.0.0-3_amd64.deb
DEB3_SHA=7d39e4281891213f60a6665d6214a10ea16e2f2de432389c2bad61bbb340f048
DEB2=$HOME/.cache/supply-chain-poc/08/travail/s3-06/build-1/sample-app_1.0.0-2_amd64.deb
DEB2_SHA=f66bbeb2aba31e5220b332ff3941697dce7660259aa182047a58e77f4f51892b
GOA=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GOA_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
TABLE=$ici/../traductions-go-amont.json
N=0; KO=0
{
echo "# paquets-amont-essai-local.sh, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), paquets.py $(sha256sum < "$P" | cut -c1-16), table $(sha256sum < "$TABLE" | cut -c1-16), python $(python3 -I -c 'import sys; print(sys.version.split()[0])')"
for x in "$DEB3:$DEB3_SHA" "$DEB2:$DEB2_SHA" "$GOA:$GOA_SHA"; do
  f=${x%:*}; s=$(sha256sum < "$f" | cut -c1-64)
  [ "$s" = "${x##*:}" ] && echo "OK   sha256 de ${f##*/}" || { echo "KO   sha256 de ${f##*/} : $s"; exit 1; }
done
mkdir -p "$W" && chmod 0700 "$W"
python3 -I - "$ici/.." "$GOA" "$TABLE" "$W" <<'EOP'
import copy, hashlib, io, json, sys, tarfile
sys.path.insert(0, sys.argv[1])
import paquets
NOMS = ["go/VERSION", "go/LICENSE", "go/PATENTS", "go/src/runtime/memmove_amd64.s",
        "go/src/crypto/internal/fips140/edwards25519/scalar.go", "go/src/math/log.go"]
reel = paquets.lire_archive_go(open(sys.argv[2], "rb").read(), NOMS)
table = json.load(open(sys.argv[3], encoding="utf-8"))
W = sys.argv[4]

def archive(nom, fichiers, liens=(), dossiers=("go",)):
    out = io.BytesIO()
    with tarfile.open(fileobj=out, mode="w:gz") as t:
        for d in dossiers:
            i = tarfile.TarInfo(d); i.type = tarfile.DIRTYPE; i.mode = 0o755; t.addfile(i)
        for n, b in fichiers:
            i = tarfile.TarInfo(n); i.size = len(b); i.mode = 0o644; t.addfile(i, io.BytesIO(b))
        for n, cible in liens:
            i = tarfile.TarInfo(n); i.type = tarfile.SYMTYPE; i.linkname = cible; t.addfile(i)
    b = out.getvalue()
    open(f"{W}/{nom}.tar.gz", "wb").write(b)
    return hashlib.sha256(b).hexdigest()

def tab(nom, sha, revue="banc (pas une revue du propriétaire)", modif=None):
    t = copy.deepcopy(table)
    t["archive"]["sha256"] = sha
    for e in t["entrees"]:
        e["revue"] = revue
    if modif:
        modif(t)
    json.dump(t, open(f"{W}/{nom}.json", "w", encoding="utf-8"), indent=1)

base = [(n, reel[n]) for n in NOMS]
def rempl(n, b):
    return [(x, b if x == n else y) for x, y in base]
s = archive("a-nominal", base, dossiers=("go", "go/src", "go/src/runtime", "go/src/math"))
tab("t-nominal", s)
tab("t-sans-revue", s, revue=None)
def lien_arm(t):
    t["entrees"][2]["lien_binaire"] = "runtime/memmove_arm.s"
tab("t-lien-absent", s, modif=lien_arm)
tab("t-autre-archive", "9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec")
def forme(t):
    t["entrees"][0]["forme"] = "autre"
tab("t-entree-illisible", s, modif=forme)
tab("t-version", archive("a-version", rempl("go/VERSION", reel["go/VERSION"].replace(b"go1.26.11", b"go1.26.10"))))
assert b"Google LLC" in reel["go/LICENSE"]
tab("t-licence", archive("a-licence", rempl("go/LICENSE", reel["go/LICENSE"].replace(b"Google LLC", b"Google Inc."))))
m = reel["go/src/runtime/memmove_amd64.s"]
assert b"free of charge" in m
tab("t-notice", archive("a-notice", rempl("go/src/runtime/memmove_amd64.s", m.replace(b"free of charge", b"for a fee"))))
tab("t-lien", archive("a-lien", [x for x in base if x[0] != "go/LICENSE"], liens=[("go/LICENSE", "PATENTS")]))
tab("t-sans-patents", archive("a-sans-patents", [x for x in base if x[0] != "go/PATENTS"]))
tab("t-hors-racine", archive("a-hors-racine", base + [("autre/x", b"x\n")]))
tab("t-doublon", archive("a-doublon", base + [("go/LICENSE", reel["go/LICENSE"])]))
sc = "go/src/crypto/internal/fips140/edwards25519/scalar.go"; lg = "go/src/math/log.go"
DEB = b"fiat-crypto code comes under the following license."
assert reel[sc].count(DEB) == 1 and b"is preserved." in reel[lg]
tab("t-bloc-debut-absent", archive("a-bloc-debut-absent", rempl(sc, reel[sc].replace(DEB, b"fiat-crypto code comes under a license."))))
tab("t-bloc-debut-double", archive("a-bloc-debut-double", rempl(sc, reel[sc] + b"\n// " + DEB + b"\n")))
tab("t-bloc-fin-absente", archive("a-bloc-fin-absente", rempl(lg, reel[lg].replace(b"is preserved.", b"is kept."))))
tab("t-bloc-modifie", archive("a-bloc-modifie", rempl(lg, reel[lg].replace(b"freely granted", b"granted for a fee"))))
print("archives et tables synthétiques écrites")
EOP
cas() { # nom deb archive table code-attendu motif (grep -E sur la sortie)
  N=$((N + 1)); local rc=0
  python3 -I "$P" amont "$2" "$3" --sbom "$W/$1.sbom.json" --table "$4" --spdx-details "$SPDX/details" > "$W/$1.out" 2>&1 || rc=$?
  if [ "$rc" = "$5" ] && grep -qE -- "$6" "$W/$1.out" && ! grep -q '^Traceback' "$W/$1.out"; then
    echo "OK   $1 : code $rc ; $(grep -m1 -E -- "$6" "$W/$1.out" | cut -c1-170)"
  else echo "KO   $1 : code $rc (attendu $5), motif « $6 »"; tail -4 "$W/$1.out" | sed 's/^/     /'; KO=$((KO + 1)); fi
}
echo "## cas"
cas nominal "$DEB3" "$W/a-nominal.tar.gz" "$W/t-nominal.json" 0 '^pkg:generic/go@1\.26\.11\?checksum=sha256:[0-9a-f]{64} : BSD-3-Clause AND MIT AND BSD-1-Clause AND SunPro$'
cas sans-revue "$DEB3" "$W/a-nominal.tar.gz" "$W/t-sans-revue.json" 0 '^entrées non appliquées : 5 '
cas version "$DEB3" "$W/a-version.tar.gz" "$W/t-version.json" 1 "^REFUS : go/VERSION de l'archive : 'go1\.26\.10', go1\.26\.11 dans le binaire"
cas licence-modifiee "$DEB3" "$W/a-licence.tar.gz" "$W/t-licence.json" 0 '^entrées non appliquées : 1 \(go/LICENSE\)'
cas notice-modifiee "$DEB3" "$W/a-notice.tar.gz" "$W/t-notice.json" 0 '^entrées non appliquées : 1 \(go/src/runtime/memmove_amd64\.s\)'
cas lien-absent "$DEB3" "$W/a-nominal.tar.gz" "$W/t-lien-absent.json" 0 '^pkg:generic/go@1\.26\.11\?checksum=sha256:[0-9a-f]{64} : BSD-3-Clause AND BSD-1-Clause AND SunPro$'
cas lien-symbolique "$DEB3" "$W/a-lien.tar.gz" "$W/t-lien.json" 1 "^REFUS : go/LICENSE : pas un fichier ordinaire"
cas membre-absent "$DEB3" "$W/a-sans-patents.tar.gz" "$W/t-sans-patents.json" 1 '^REFUS : go/PATENTS : 0 entrée\(s\)'
cas hors-racine "$DEB3" "$W/a-hors-racine.tar.gz" "$W/t-hors-racine.json" 1 "^REFUS : membre hors de la racine go/ : 'autre/x'"
cas doublon "$DEB3" "$W/a-doublon.tar.gz" "$W/t-doublon.json" 1 '^REFUS : go/LICENSE : 2 entrée\(s\)'
cas deb-pour-archive "$DEB3" "$DEB3" "$W/t-nominal.json" 1 '^REFUS : archive de Go illisible'
cas ancien-deb "$DEB2" "$W/a-nominal.tar.gz" "$W/t-nominal.json" 1 "^REFUS : go/VERSION de l'archive : 'go1\.26\.11', go1\.24\.4 dans le binaire"
cas autre-archive "$DEB3" "$W/a-nominal.tar.gz" "$W/t-autre-archive.json" 1 '^REFUS : table pour l.archive go1\.26\.11 9849f4e0'
cas entree-illisible "$DEB3" "$W/a-nominal.tar.gz" "$W/t-entree-illisible.json" 1 "^REFUS : entrée de table illisible : 'go/LICENSE', forme 'autre'"
cas bloc-debut-absent "$DEB3" "$W/a-bloc-debut-absent.tar.gz" "$W/t-bloc-debut-absent.json" 1 '^REFUS : repère de début « fiat-crypto code comes under the following license\. » : 0 ligne'
cas bloc-debut-double "$DEB3" "$W/a-bloc-debut-double.tar.gz" "$W/t-bloc-debut-double.json" 1 '^REFUS : repère de début « fiat-crypto code comes under the following license\. » : 2 ligne'
cas bloc-fin-absente "$DEB3" "$W/a-bloc-fin-absente.tar.gz" "$W/t-bloc-fin-absente.json" 1 '^REFUS : repère de fin « is preserved\. » absent'
cas bloc-modifie "$DEB3" "$W/a-bloc-modifie.tar.gz" "$W/t-bloc-modifie.json" 0 '^entrées non appliquées : 1 \(go/src/math/log\.go\)'
echo "## lignes du cas nominal (lien, application, constat)"
grep -E '^(OK|##|lien|appliquée|écartée|entrées|ÉCART)|contre go/|^  [A-Za-z0-9.-]+ : [0-9]+ mots|^    (insert|delete|replace)' "$W/nominal.out" | cut -c1-170 | sed 's/^/  /'
echo "## licences.py sur les SBOM du banc"
jl() { # nom code-attendu motif
  N=$((N + 1)); local rc=0
  python3 -I "$L" --sbom "$W/$1.sbom.json" --policy "$ici/../policy.json" --spdx "$SPDX/licenses.json" --exceptions "$SPDX/exceptions.json" > "$W/$1.lic.json" 2>"$W/$1.lic.err" || rc=$?
  local r; r=$(python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); print("erreurs %d, NOASSERTION %d, invalides %d" % (d["violations"]["error"], d["noassertion"], d["invalid"]))' "$W/$1.lic.json" 2>&1)
  if [ "$rc" = "$2" ] && grep -qF -- "$3" <<< "$r"; then echo "OK   licences.py $1 : code $rc ; $r"
  else echo "KO   licences.py $1 : code $rc (attendu $2) ; $r (attendu « $3 »)"; KO=$((KO + 1)); fi
}
jl nominal 0 "erreurs 0, NOASSERTION 0, invalides 0"
jl sans-revue 1 "NOASSERTION 1"
jl lien-absent 0 "erreurs 0, NOASSERTION 0, invalides 0"
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
find "$W" -delete
sed -i "s#$HOME#~#g" "$J"
cat "$J"
