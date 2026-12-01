#!/usr/bin/env bash
# Bornes des cases N, gomod (01/12/2026) : deux altérations de go.sum de plus, dans la même FOD que GS (n-gosum.nix).
# Usage : n-gosum2.sh sec|lancer
#   GM : la ligne /go.mod d'un module est changée d'un caractère, empreinte fausse ;
#   GR : la ligne h1 du zip du même module est retirée, empreinte fausse, base de sommes relevée (releverSumdb).
# Le module est le premier de go.sum à version publiée (vX.Y.Z, sans pseudo-version) dont le .zip et le .mod sont dans la
# sortie proxyVendor déjà construite. GOPROXY=file:// sur cette sortie, comme GS.
# Le mode sec vérifie aussi que l'option releverSumdb, à sa valeur par défaut, laisse les dérivations de GS1 et GS2 inchangées
# (chemins relevés dans le journal cdx-temoin-n-gosum-1).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum2; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
GSA=$W/n-gosum/go.sum-altere
J1=$F/resultats/cdx-temoin-n-gosum-1.log

h "mode $mode ; vendorHash de X3' : $VH"
drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }
h "C0 : releverSumdb à sa valeur par défaut"
a1=$(grep -o 'GS1 : /nix/store/[^ ]*' "$J1" | awk '{print $3}'); a2=$(grep -o 'GS2 : /nix/store/[^ ]*' "$J1" | awk '{print $3}')
[ -f "$GSA" ] && echo "  go.sum altéré de GS : présent" || echo "  go.sum altéré de GS : ABSENT"
n1=$(drv gs1 "$VH" ""); n1b=$(drv gs1 "$VH" "releverSumdb = false;"); n2=$(drv gs2 "$FAUX" "goSumAltere = \"$GSA\";")
echo "  GS1, journal : $a1"; echo "  GS1, recalculé : $n1"; echo "  GS1, releverSumdb = false : $n1b"
echo "  GS2, journal : $a2"; echo "  GS2, recalculé : $n2"
echo "  GS1 inchangée : $([ "$a1" = "$n1" ] && [ "$n1" = "$n1b" ] && echo oui || echo NON) ; GS2 inchangée : $([ "$a2" = "$n2" ] && echo oui || echo NON)"

h "go.sum de GM et GR"
python3 -I - "$SRC/go.sum" "$ANCIEN" "$T" > "$O/choix.txt" << 'FIN'
import os, re, sys
src, ancien, t = sys.argv[1:4]
def esc(p): return "".join("!" + c.lower() if c.isupper() else c for c in p)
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
    print(f"GM : ligne {j + 1}, /go.mod {hm} devient {nouveau}")
    print(f"GR : ligne {i + 1} retirée, h1 du zip {h}")
    break
FIN
sed 's/^/  /' "$O/choix.txt"
echo "  lignes différentes : GM $(diff "$SRC/go.sum" "$T/go.sum-gm" | grep -c '^[<>]') ; GR $(diff "$SRC/go.sum" "$T/go.sum-gr" | grep -c '^[<>]') ; lignes de go.sum : origine $(wc -l < "$SRC/go.sum"), GR $(wc -l < "$T/go.sum-gr")"
DM=$(drv gm "$FAUX" "goSumAltere = \"$T/go.sum-gm\";"); DR=$(drv gr "$FAUX" "goSumAltere = \"$T/go.sum-gr\"; releverSumdb = true;")
echo "  GM : $DM"; echo "  GR : $DR"
for d in "$DM" "$DR"; do
  nix build --dry-run "$d^*" > "$O/dry-$(basename "$d").txt" 2>&1
  echo "  dry-run $(basename "$d") : à construire $(sed -n '/will be built/,/will be fetched/p' "$O/dry-$(basename "$d").txt" | grep -c '^  /nix/store') ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry-$(basename "$d").txt" | grep -c '^  /nix/store')"
  sed -n '/will be built/,$p' "$O/dry-$(basename "$d").txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-|    |'
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

essai() { # nom dérivation
  h "$1 : construction, empreinte fausse"
  nix build -L --no-link "$2^*" > /dev/null 2> "$O/$1.log"; local r=$?
  local got; got=$(empreinte_obtenue "$O/$1.log")
  echo "  code $r ; « got: » de Nix ${got:-absent} ; égal au vendorHash : $([ "${got:-x}" = "$VH" ] && echo oui || echo non)"
  echo "  « checksum mismatch » : $(grep -c 'checksum mismatch' "$O/$1.log") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$O/$1.log") ; « builder for » : $(grep -c 'builder for' "$O/$1.log")"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -o 'gs-env: .*' | sed 's/^/  /'
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -o 'gs-sumdb: .*' | sed 's/^/  /'
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -E 'verifying|downloaded:|go.sum:|SECURITY|sum.golang.org|specified:|got:|error' | grep -v 'gs-' | head -8 | cut -c1-220 | sed 's/^/    | /'
}
essai gm "$DM"
essai gr "$DR"
h "fin"
