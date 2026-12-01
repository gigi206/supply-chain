#!/usr/bin/env bash
# Cases N, gomod (01/12/2026) : contrôle de go.sum dans la FOD des modules (n-gosum.nix). Usage : n-gosum.sh sec|lancer
#   sec    : prépare le go.sum altéré, évalue les deux dérivations, nix build --dry-run ; rien n'est construit.
#   lancer : GS1 (go.sum intact, vendorHash connu) puis GS2 (go.sum altéré d'un caractère, empreinte fausse).
# Avec une empreinte fausse, un constructeur qui aboutit finit en « hash mismatch … got: » ; un refus de go finit en échec du
# constructeur, sans « got: ». C'est ce qui sépare « altération refusée » d'« altération acceptée ».
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/n-gosum.nix
T=$W/n-gosum; O=$T/sorties; mkdir -p "$O"
SRC=/nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
GS=$T/go.sum-altere

h "mode $mode ; vendorHash de X3' : $VH"
# Module altéré : la première ligne de go.sum (hors /go.mod) dont le .zip est dans la sortie proxyVendor.
python3 -I - "$SRC/go.sum" "$ANCIEN" "$GS" > "$O/choix.txt" << 'FIN'
import os, sys
src, ancien, dest = sys.argv[1:4]
def esc(p): return "".join("!" + c.lower() if c.isupper() else c for c in p)
lignes = open(src).read().splitlines()
for i, l in enumerate(lignes):
    if len(l.split()) != 3:
        continue
    m, v, h = l.split()
    if v.endswith("/go.mod") or not h.startswith("h1:"):
        continue
    if os.path.isfile(os.path.join(ancien, esc(m), "@v", esc(v) + ".zip")):
        # un caractère au milieu du base64 (le dernier avant « = » porte des bits de bourrage)
        corps = h[3:]; c = corps[10]
        n = "B" if c != "B" else "C"
        nouveau = "h1:" + corps[:10] + n + corps[11:]
        lignes[i] = f"{m} {v} {nouveau}"
        open(dest, "w").write("\n".join(lignes) + "\n")
        print(f"ligne {i + 1} : {m}@{v}")
        print(f"go.sum d'origine : {h}")
        print(f"go.sum altéré    : {nouveau}")
        break
FIN
sed 's/^/  /' "$O/choix.txt"
echo "  lignes différentes entre les deux go.sum : $(diff "$SRC/go.sum" "$GS" | grep -c '^[<>]')"

drv() { nix eval --impure --raw --expr "(import $E { nom = \"$1\"; vendorHash = \"$2\"; $3 }).drvPath" 2>> "$O/eval.err"; }
D1=$(drv gs1 "$VH" ""); D2=$(drv gs2 "$FAUX" "goSumAltere = \"$GS\";")
echo "  GS1 : $D1"; echo "  GS2 : $D2"
for d in "$D1" "$D2"; do
  nix build --dry-run "$d^*" > "$O/dry-$(basename "$d").txt" 2>&1
  echo "  dry-run $(basename "$d") : à construire $(grep -c '^  /nix/store/.*\.drv$' "$O/dry-$(basename "$d").txt") ; à télécharger $(sed -n '/will be fetched/,$p' "$O/dry-$(basename "$d").txt" | grep -c '^  /nix/store/')"
  sed -n '/will be built/,/will be fetched/p' "$O/dry-$(basename "$d").txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-|    construit : |'
  sed -n '/will be fetched/,$p' "$O/dry-$(basename "$d").txt" | grep '^  /nix/store' | sed -E 's|^  /nix/store/[a-z0-9]{32}-|    téléchargé : |'
done
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

essai() { # nom dérivation
  h "$1 : construction"
  local p; p=$(nix build -L --no-link --print-out-paths "$2^*" 2> "$O/$1.log"); local r=$?
  echo "  code $r ; sortie ${p:-aucune}"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -o 'gs-env: .*' | sed 's/^/  /'
  echo "  « got: » : $(grep -c 'got:' "$O/$1.log") ; « checksum mismatch » : $(grep -c 'checksum mismatch' "$O/$1.log") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$O/$1.log") ; « builder for » : $(grep -c 'builder for' "$O/$1.log")"
  sed 's/\x1b\[[0-9;]*m//g' "$O/$1.log" | grep -E 'verifying|downloaded:|go.sum:|SECURITY|got:|specified:|error' | head -8 | cut -c1-220 | sed 's/^/    | /'
  if [ -n "$p" ]; then
    echo "  .zip $(find "$p" -name '*.zip' | wc -l) ; .mod $(find "$p" -name '*.mod' | wc -l) ; .info $(find "$p" -name '*.info' | wc -l) ; sumdb $( [ -e "$p/sumdb" ] && echo présent || echo absent)"
    echo "  narHash : $(nix path-info --json "$p" | jq -r '.[] | .narHash' 2> /dev/null) ; contre l'ancienne sortie : $(nix path-info --json "$ANCIEN" | jq -r '.[] | .narHash' 2> /dev/null)"
  fi
}
essai gs1 "$D1"
essai gs2 "$D2"
h "fin"
