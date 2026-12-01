#!/usr/bin/env bash
# Bornes restantes, gomod (01/12/2026) : ligne h1 du zip retirée de go.sum (celle de GR), dans la même FOD que GS et GR
# (n-gosum.nix), sous d'autres réglages de la base de sommes, puis avec un contenu de module altéré.
# Usage : n-gosum3.sh sec|lancer
#   GB  : GOSUMDB="sum.golang.org http://127.0.0.1:18459", port fermé : base de sommes injoignable ;
#   GC1 : GOSUMDB=off ;
#   GC2 : GONOSUMDB=<le module> ;
#   GC3 : GOPRIVATE=<le module> et GONOPROXY=none (sans GONOPROXY, GOPRIVATE ferait aussi quitter le proxy file://) ;
#   GA  : le zip du module altéré, servi par un proxy file:// placé avant l'ancienne sortie, GOSUMDB=off, VRAI vendorHash ;
#   GAS : le même zip altéré, base de sommes par défaut, empreinte fausse.
# (journal 1 : le relevé de releverSumdb arrêtait GC1, GC2, GC3 et GA après go mod download, un dossier de la base de sommes
#  étant absent ; les essais passent releveTolerant = true, et C0 vérifie que releveTolerant = false laisse GR inchangée)
# Tous relèvent la base de sommes (releverSumdb). GB, GC1, GC2, GC3 et GAS partent d'une empreinte fausse ; GA du vendorHash,
# sous un nom neuf : le mode sec vérifie que sa sortie n'existe pas déjà (piège des sorties fixes).
# Le go.sum de GR est refait ici, par la même sélection que n-gosum2.sh (qui efface son dossier au démarrage).
# Le mode sec vérifie aussi que les options envSup et proxyAlt, à leurs valeurs par défaut, laissent inchangées les dérivations
# de GS1 et GS2 (journal cdx-temoin-n-gosum-1) et de GM et GR (journal cdx-temoin-n-gosum2-1).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum3; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
GSA=$W/n-gosum/go.sum-altere
J1=$F/resultats/cdx-temoin-n-gosum-1.log; J2=$F/resultats/cdx-temoin-n-gosum2-1.log
MOD=cloud.google.com/go/auth/oauth2adapt
PORT=18459

h "mode $mode ; vendorHash de X3' : $VH"
drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }

h "go.sum de GM et GR (même sélection que n-gosum2.sh), proxy altéré"
python3 -I - "$SRC/go.sum" "$ANCIEN" "$T" > "$O/choix.txt" << 'FIN'
import base64, hashlib, io, os, re, shutil, sys, zipfile
src, ancien, t = sys.argv[1:4]
def esc(p): return "".join("!" + c.lower() if c.isupper() else c for c in p)
def h1(zbytes):  # dirhash.Hash1 de go sur les fichiers d'un zip de module
    z = zipfile.ZipFile(io.BytesIO(zbytes))
    noms = sorted(i.filename for i in z.infolist() if not i.filename.endswith("/"))
    resume = "".join(f"{hashlib.sha256(z.read(n)).hexdigest()}  {n}\n" for n in noms)
    return "h1:" + base64.b64encode(hashlib.sha256(resume.encode()).digest()).decode()
lignes = open(src).read().splitlines()
for i, l in enumerate(lignes):
    p = l.split()
    if len(p) != 3 or p[1].endswith("/go.mod") or not re.fullmatch(r"v\d+\.\d+\.\d+", p[1]):
        continue
    m, v, h = p
    base = os.path.join(ancien, esc(m), "@v", esc(v))
    if not (os.path.isfile(base + ".zip") and os.path.isfile(base + ".mod")):
        continue
    j = next((k for k, x in enumerate(lignes) if x.split()[:2] == [m, v + "/go.mod"]), None)
    if j is None:
        continue
    hm = lignes[j].split()[2]; corps = hm[3:]
    nouveau = "h1:" + corps[:10] + ("B" if corps[10] != "B" else "C") + corps[11:]
    gm = list(lignes); gm[j] = f"{m} {v}/go.mod {nouveau}"
    gr = [x for k, x in enumerate(lignes) if k != i]
    open(os.path.join(t, "go.sum-gm"), "w").write("\n".join(gm) + "\n")
    open(os.path.join(t, "go.sum-gr"), "w").write("\n".join(gr) + "\n")
    print(f"module : {m}@{v}")
    print(f"GR : ligne {i + 1} retirée, h1 du zip {h}")
    orig = open(base + ".zip", "rb").read()
    print(f"h1 recalculé du zip d'origine : {h1(orig)} ; égal à go.sum : {'oui' if h1(orig) == h else 'NON'}")
    za = zipfile.ZipFile(io.BytesIO(orig)); sortie = io.BytesIO(); cible = None
    with zipfile.ZipFile(sortie, "w", zipfile.ZIP_DEFLATED) as zb:
        for info in za.infolist():
            data = za.read(info.filename)
            if cible is None and info.filename.endswith(".go") and not info.filename.endswith("_test.go"):
                cible = info.filename; data += b"\n// cdx-temoin : contenu altere\n"
            zb.writestr(info.filename, data)
    alt = os.path.join(t, "proxy-altere", esc(m), "@v"); os.makedirs(alt)
    open(os.path.join(alt, esc(v) + ".zip"), "wb").write(sortie.getvalue())
    for ext in (".info", ".mod"):
        shutil.copyfile(base + ext, os.path.join(alt, esc(v) + ext))
    print(f"zip altéré : fichier {cible}, une ligne de commentaire ajoutée ; {len(za.infolist())} entrées")
    print(f"h1 du zip altéré : {h1(sortie.getvalue())}")
    break
FIN
sed 's/^/  /' "$O/choix.txt"
GR=$T/go.sum-gr; GMF=$T/go.sum-gm; ALT=$T/proxy-altere
echo "  lignes différentes de GR : $(diff "$SRC/go.sum" "$GR" | grep -c '^[<>]') ; fichiers du proxy altéré : $(find "$ALT" -type f | sed "s|^$ALT/||" | sort | tr '\n' ' ')"
for x in info mod; do echo "  .$x du proxy altéré identique à l'ancienne sortie : $(cmp -s "$ALT/$MOD/@v/v0.3.1.$x" "$ANCIEN/$MOD/@v/v0.3.1.$x" && echo oui || echo NON)"; done

h "C0 : envSup et proxyAlt à leurs valeurs par défaut"
a1=$(grep -o 'GS1 : /nix/store/[^ ]*' "$J1" | awk '{print $3}'); a2=$(grep -o 'GS2 : /nix/store/[^ ]*' "$J1" | awk '{print $3}')
am=$(grep -o 'GM : /nix/store/[^ ]*' "$J2" | awk '{print $3}'); ar=$(grep -o 'GR : /nix/store/[^ ]*' "$J2" | awk '{print $3}')
[ -f "$GSA" ] && echo "  go.sum altéré de GS : présent" || echo "  go.sum altéré de GS : ABSENT"
n1=$(drv gs1 "$VH" ""); n2=$(drv gs2 "$FAUX" "goSumAltere = \"$GSA\";")
nm=$(drv gm "$FAUX" "goSumAltere = \"$GMF\";"); nr=$(drv gr "$FAUX" "goSumAltere = \"$GR\"; releverSumdb = true;")
nr0=$(drv gr "$FAUX" "goSumAltere = \"$GR\"; releverSumdb = true; envSup = { }; proxyAlt = null; releveTolerant = false;")
echo "  GS1 inchangée : $([ "$a1" = "$n1" ] && echo oui || echo NON) ; GS2 : $([ "$a2" = "$n2" ] && echo oui || echo NON) ; GM : $([ "$am" = "$nm" ] && echo oui || echo NON) ; GR : $([ "$ar" = "$nr" ] && [ "$nr" = "$nr0" ] && echo oui || echo NON)"

h "dérivations des essais"
R="goSumAltere = \"$GR\"; releverSumdb = true; releveTolerant = true;"
declare -A DV
DV[gb]=$(drv gb "$FAUX" "$R envSup = { GOSUMDB = \"sum.golang.org http://127.0.0.1:$PORT\"; };")
DV[gc1]=$(drv gc1 "$FAUX" "$R envSup = { GOSUMDB = \"off\"; };")
DV[gc2]=$(drv gc2 "$FAUX" "$R envSup = { GONOSUMDB = \"$MOD\"; };")
DV[gc3]=$(drv gc3 "$FAUX" "$R envSup = { GOPRIVATE = \"$MOD\"; GONOPROXY = \"none\"; };")
DV[ga]=$(drv ga "$VH" "$R envSup = { GOSUMDB = \"off\"; }; proxyAlt = \"$ALT\";")
DV[gas]=$(drv gas "$FAUX" "$R proxyAlt = \"$ALT\";")
ESSAIS="gb gc1 gc2 gc3 ga gas"
for e in $ESSAIS; do
  d=${DV[$e]}; nix build --dry-run "$d^*" > "$O/dry-$e.txt" 2>&1
  echo "  $e : $d ; à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$e.txt" | grep -c '^  /nix/store')"
done
oga=$(nix-store -q --outputs "${DV[ga]}")
echo "  sortie de GA : $oga ; déjà présente : $([ -e "$oga" ] && echo OUI || echo non)"
echo "  port $PORT à l'écoute : $(ss -ltn | grep -c ":$PORT ")"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

essai() { # nom
  local d=${DV[$1]}
  h "$1 : construction"
  [ "$1" = gb ] && echo "  port $PORT à l'écoute juste avant : $(ss -ltn | grep -c ":$PORT ")"
  nix build -L --no-link "$d^*" > /dev/null 2> "$O/$1.log"; local r=$?
  local got; got=$(empreinte_obtenue "$O/$1.log")
  echo "  code $r ; « got: » de Nix ${got:-absent} ; égal au vendorHash : $([ "${got:-x}" = "$VH" ] && echo oui || echo non)"
  echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$O/$1.log") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$O/$1.log") ; « hash mismatch in fixed-output » : $(grep -c 'hash mismatch in fixed-output' "$O/$1.log") ; « connection refused » : $(grep -c 'connection refused' "$O/$1.log") ; « builder for » : $(grep -c 'builder for' "$O/$1.log")"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -o 'gs-env: .*' | sed 's/^/  /'
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -o 'gs-sumdb: .*' | sed 's/^/  /'
  echo "  sortie de GA après l'essai : $([ "$1" = ga ] && { [ -e "$oga" ] && echo PRÉSENTE || echo absente; } || echo sans objet)"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -E 'verifying|downloaded:|go.sum:|sum.golang.org:|SECURITY|dial tcp|reading http|specified:|got:|error|refused' | grep -v 'gs-' | head -10 | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g' | cut -c1-240 | sed 's/^/    | /'
}
for e in $ESSAIS; do essai "$e"; done
h "fin"
