#!/usr/bin/env bash
# Bornes restantes, deuxième passe, gomod (01/12/2026), dans la FOD de GS et GR (n-gosum.nix). Usage : n-gosum4.sh sec|lancer
#   GRI : voie de GR (ligne h1 du zip retirée de go.sum, base de sommes par défaut, proxy file:// de l'ancienne sortie, donc
#         sonde « supported » en 404 puis accès direct à sum.golang.org), avec HTTPS_PROXY sur un port fermé de 127.0.0.1 :
#         sum.golang.org injoignable pour go. Empreinte fausse.
#   T0  : contenu altéré (proxy file:// placé avant l'ancienne sortie), ligne retirée, GOSUMDB=off, empreinte fausse : relève
#         l'empreinte X du contenu altéré (premier relevé).
#   T1A : empreinte X, MÊME nom que T0 : le chemin fixe est celui que T0 a laissé valide ; aucune construction attendue.
#   T1B : empreinte X, nom NEUF : vraie construction, go et Nix sur le contenu altéré.
#   GP  : go.sum de GS2 (h1 du zip de cloud.google.com/go/auth changé), GOPROXY=https://proxy.golang.org,direct (proxy par
#         défaut de go), empreinte fausse. Télécharge depuis proxy.golang.org (environ 374 Mo).
# Le go.sum de GR et le zip altéré sont refaits par la même sélection que n-gosum3.sh. Le zip altéré garde cette fois les
# ZipInfo d'origine (dates comprises) : il ne dépend plus de l'heure (journal n-bornes3-lecture-1, L5), et son chemin dans le
# store est le même d'un passage à l'autre.
# Le mode sec vérifie que releverProxy, à sa valeur par défaut, laisse inchangées les dérivations de GS1, GS2, GM, GR
# (journaux n-gosum-1 et n-gosum2-1) et de GB, GC1, GC2, GC3 (journal n-gosum3-2).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum4; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
GSA=$W/n-gosum/go.sum-altere
J1=$F/resultats/cdx-temoin-n-gosum-1.log; J2=$F/resultats/cdx-temoin-n-gosum2-1.log; J3=$F/resultats/cdx-temoin-n-gosum3-2.log
MOD=cloud.google.com/go/auth/oauth2adapt
PORT=18459
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }

h "mode $mode ; vendorHash de X3' : $VH"
drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }

h "go.sum de GR (même sélection que n-gosum3.sh), proxy altéré à ZipInfo d'origine"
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
    gr = [x for k, x in enumerate(lignes) if k != i]
    open(os.path.join(t, "go.sum-gr"), "w").write("\n".join(gr) + "\n")
    print(f"module : {m}@{v}")
    print(f"GR : ligne {i + 1} retirée, h1 du zip {h}")
    orig = open(base + ".zip", "rb").read()
    print(f"h1 recalculé du zip d'origine : {h1(orig)} ; égal à go.sum : {'oui' if h1(orig) == h else 'NON'}")
    za = zipfile.ZipFile(io.BytesIO(orig)); sortie = io.BytesIO(); cible = None
    with zipfile.ZipFile(sortie, "w") as zb:
        for info in za.infolist():
            data = za.read(info.filename)
            if cible is None and info.filename.endswith(".go") and not info.filename.endswith("_test.go"):
                cible = info.filename; data += b"\n// cdx-temoin : contenu altere\n"
            zb.writestr(info, data)  # ZipInfo d'origine : nom, date, méthode de compression, attributs
    alt = os.path.join(t, "proxy-altere", esc(m), "@v"); os.makedirs(alt)
    open(os.path.join(alt, esc(v) + ".zip"), "wb").write(sortie.getvalue())
    for ext in (".info", ".mod"):
        shutil.copyfile(base + ext, os.path.join(alt, esc(v) + ext))
    zz = zipfile.ZipFile(io.BytesIO(sortie.getvalue()))
    print(f"zip altéré : fichier {cible}, une ligne de commentaire ajoutée ; {len(za.infolist())} entrées")
    print(f"h1 du zip altéré : {h1(sortie.getvalue())}")
    print(f"dates des entrées du zip altéré : {sorted(set(i.date_time for i in zz.infolist()))} ; méthodes : {sorted(set(i.compress_type for i in zz.infolist()))}")
    print(f"sha256 du zip altéré : {hashlib.sha256(sortie.getvalue()).hexdigest()[:16]}…")
    break
FIN
sed 's/^/  /' "$O/choix.txt"
GR=$T/go.sum-gr; ALT=$T/proxy-altere
echo "  go.sum de GR identique à celui de n-gosum3 (même contenu) : $(cmp -s "$GR" "$W/n-gosum3/go.sum-gr" && echo oui || echo NON) ; go.sum de GS2 : $([ -f "$GSA" ] && echo présent || echo ABSENT)"
for x in info mod; do echo "  .$x du proxy altéré identique à l'ancienne sortie : $(cmp -s "$ALT/$MOD/@v/v0.3.1.$x" "$ANCIEN/$MOD/@v/v0.3.1.$x" && echo oui || echo NON)"; done

h "C0 : releverProxy à sa valeur par défaut"
a1=$(grep -o 'GS1 : /nix/store/[^ ]*' "$J1" | awk '{print $3}'); a2=$(grep -o 'GS2 : /nix/store/[^ ]*' "$J1" | awk '{print $3}')
am=$(grep -o 'GM : /nix/store/[^ ]*' "$J2" | awk '{print $3}'); ar=$(grep -o 'GR : /nix/store/[^ ]*' "$J2" | awk '{print $3}')
n1=$(drv gs1 "$VH" ""); n2=$(drv gs2 "$FAUX" "goSumAltere = \"$GSA\";")
nr=$(drv gr "$FAUX" "goSumAltere = \"$GR\"; releverSumdb = true; releverProxy = false;")
echo "  GS1 inchangée : $([ "$a1" = "$n1" ] && echo oui || echo NON) ; GS2 : $([ "$a2" = "$n2" ] && echo oui || echo NON) ; GR : $([ "$ar" = "$nr" ] && echo oui || echo NON) ; GM : non recalculée (son go.sum n'est pas refait ici ; journal $(basename "$J2") : ${am:+présente})"
R="goSumAltere = \"$GR\"; releverSumdb = true; releveTolerant = true;"
for e in "gb:envSup = { GOSUMDB = \"sum.golang.org http://127.0.0.1:$PORT\"; };" "gc1:envSup = { GOSUMDB = \"off\"; };" \
         "gc2:envSup = { GONOSUMDB = \"$MOD\"; };" "gc3:envSup = { GOPRIVATE = \"$MOD\"; GONOPROXY = \"none\"; };"; do
  n=${e%%:*}; a=$(grep -o "^  $n : /nix/store/[^ ]*" "$J3" | awk '{print $3}')
  echo "  $n inchangée : $([ "$a" = "$(drv "$n" "$FAUX" "$R ${e#*:}")" ] && echo oui || echo NON)"
done

h "dérivations des essais"
declare -A DV
DV[gri]=$(drv gri "$FAUX" "$R releverProxy = true; envSup = { HTTPS_PROXY = \"http://127.0.0.1:$PORT\"; };")
DV[t0]=$(drv t0 "$FAUX" "$R envSup = { GOSUMDB = \"off\"; }; proxyAlt = \"$ALT\";")
DV[gp]=$(drv gp "$FAUX" "goSumAltere = \"$GSA\"; envSup = { GOPROXY = \"https://proxy.golang.org,direct\"; };")
for e in gri t0 gp; do
  d=${DV[$e]}; nix build --dry-run "$d^*" > "$O/dry-$e.txt" 2>&1
  echo "  $e : $d ; à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$e.txt" | grep -c '^  /nix/store')"
done
echo "  proxy altéré dans le store (dérivation de T0) : $(nix-store -q --references "${DV[t0]}" | grep -- '-proxy-altere$' | court)"
echo "  port $PORT à l'écoute : $(ss -ltn | grep -c ":$PORT ")"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

releve() { # nom journal
  local l=$O/$1.log
  echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$l") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$l") ; « hash mismatch in fixed-output » : $(grep -c 'hash mismatch in fixed-output' "$l") ; « connection refused » : $(grep -c 'connection refused' "$l") ; « proxyconnect » : $(grep -c 'proxyconnect' "$l") ; « builder for » : $(grep -c 'builder for' "$l") ; lignes « building » : $(grep -c "building '/nix/store/" "$l")"
  sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -o 'gs-\(env\|proxy\|sumdb\): .*' | sed 's/^/  /'
  sed 's/\x1b\[[0-9;]*m//g' "$l" | grep -E 'verifying|downloaded:|go.sum:|sum.golang.org:|SECURITY|dial tcp|proxyconnect|reading http|specified:|got:|error|refused' | grep -v 'gs-' | head -10 | court | cut -c1-260 | sed 's/^/    | /'
}
contenu() { # sortie : module altéré dans la sortie
  local p=$1
  echo "  sortie $(echo "$p" | court) : $([ -e "$p" ] && echo présente || echo absente), $(nix path-info "$p" > /dev/null 2>&1 && echo valide || echo invalide) ; dériveur $(nix-store -q --deriver "$p" 2> /dev/null | court)"
  [ -e "$p" ] || return 0
  echo "    .ziphash du module : $(cat "$p/$MOD/@v/v0.3.1.ziphash" 2> /dev/null || echo absent) ; zip égal au zip altéré : $(cmp -s "$p/$MOD/@v/v0.3.1.zip" "$ALT/$MOD/@v/v0.3.1.zip" && echo oui || echo NON)"
}
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-gosum-$2-go-modules" 2> /dev/null; }

h "gri : voie de GR, HTTPS_PROXY sur un port fermé"
echo "  port $PORT à l'écoute juste avant : $(ss -ltn | grep -c ":$PORT ")"
nix build -L --no-link "${DV[gri]}^*" > /dev/null 2> "$O/gri.log"; r=$?
got=$(empreinte_obtenue "$O/gri.log"); echo "  code $r ; « got: » de Nix ${got:-absent}"
releve gri
q=$(fixe "$FAUX" gri); echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"

h "t0 : contenu altéré, GOSUMDB=off, empreinte fausse (premier relevé)"
nix build -L --no-link "${DV[t0]}^*" > /dev/null 2> "$O/t0.log"; r=$?
X=$(empreinte_obtenue "$O/t0.log"); echo "  code $r ; « got: » de Nix ${X:-absent} ; égal au vendorHash : $([ "${X:-x}" = "$VH" ] && echo oui || echo non) ; égal à celui de GA (sha256-L6dwmIZy…) : $(case $X in sha256-L6dwmIZy*) echo oui;; *) echo non;; esac)"
releve t0
[ -n "$X" ] || { h "branche d'échec : pas d'empreinte X, T1A et T1B ne sont pas lancés"; X=""; }
if [ -n "$X" ]; then
  P0=$(fixe "$X" t0); contenu "$P0"
  echo "  chemin de l'empreinte demandée (fausse) : $(fixe "$FAUX" t0 | court), $([ -e "$(fixe "$FAUX" t0)" ] && echo présent || echo absent), $(nix path-info "$(fixe "$FAUX" t0)" > /dev/null 2>&1 && echo valide || echo invalide)"

  h "t1a : empreinte X, même nom que T0"
  DV[t1a]=$(drv t0 "$X" "$R envSup = { GOSUMDB = \"off\"; }; proxyAlt = \"$ALT\";")
  echo "  dérivation : ${DV[t1a]} ; sortie attendue = chemin valide de T0 : $([ "$(nix-store -q --outputs "${DV[t1a]}")" = "$P0" ] && echo oui || echo NON)"
  p=$(nix build -L --no-link --print-out-paths "${DV[t1a]}^*" 2> "$O/t1a.log"); echo "  code $? ; $(echo "${p:-aucune sortie}" | court)"
  releve t1a; contenu "$P0"

  h "t1b : empreinte X, nom neuf"
  DV[t1b]=$(drv t1b "$X" "$R envSup = { GOSUMDB = \"off\"; }; proxyAlt = \"$ALT\";")
  P1=$(nix-store -q --outputs "${DV[t1b]}")
  echo "  dérivation : ${DV[t1b]} ; sortie $(echo "$P1" | court), avant l'essai : $([ -e "$P1" ] && echo PRÉSENTE || echo absente)"
  p=$(nix build -L --no-link --print-out-paths "${DV[t1b]}^*" 2> "$O/t1b.log"); echo "  code $? ; $(echo "${p:-aucune sortie}" | court)"
  releve t1b; contenu "$P1"
fi

h "gp : go.sum de GS2, proxy par défaut de go"
debut=$(date +%s)
nix build -L --no-link "${DV[gp]}^*" > /dev/null 2> "$O/gp.log"; r=$?
got=$(empreinte_obtenue "$O/gp.log"); echo "  code $r ; « got: » de Nix ${got:-absent} ; durée $(( $(date +%s) - debut )) s"
releve gp
q=$(fixe "$FAUX" gp); echo "  chemin demandé $(echo "$q" | court) : $([ -e "$q" ] && echo présent || echo absent), $(nix path-info "$q" > /dev/null 2>&1 && echo valide || echo invalide)"
# (corrigé après le journal n-gosum4-1 : une édition faite avant le cadrage avait collé « h "fin" » à la ligne précédente ; le
#  journal finit donc par « invalideh fin », sans ligne « fin » horodatée. Rien d'autre n'en dépend.)
h "fin"
