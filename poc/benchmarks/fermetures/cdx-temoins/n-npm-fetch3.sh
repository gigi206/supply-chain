#!/usr/bin/env bash
# Bornes restantes, deuxième passe, npm (01/12/2026) : la réécriture du verrou par prefetch-npm-deps --fixup-lockfile,
# observée dans une vraie construction fetchNpmDeps (npm-construction.nix, voie fetch) sur le scénario de NY
# (npm_yarn_registry_lockfile3 : 72 entrées, 71 à deux empreintes sha1 puis sha512, 1 à une seule sha512 ; journal
# n-bornes3-lecture-1, L6). Usage : n-npm-fetch3.sh sec|lancer
#   NV0 : sommes, par un passage de fetchNpmDeps à empreinte fausse. Le chemin valide de NF0 a été effacé (14:47 UTC) :
#         c'est un nouveau téléchargement, et son « got: » se compare à celui du journal n-npm-fetch2-1 ;
#   NV1 : construction de NF1 (variable du crochet laissée), avec garderVerrou : le verrou du projet après le crochet.
# Le mode sec vérifie que la dérivation de NV0 est celle de NF0, et que garderVerrou, à sa valeur par défaut, laisse celle de
# NF1 inchangée (journal n-npm-fetch2-1).
source "$(dirname "$0")/commun.sh"
mode=${1:-sec}
E=$D/npm-construction.nix
T=$W/n-npm-fetch3; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
OUTIL=$W/npm/outil
HB=$I/npm/scenarios/npm_yarn_registry_lockfile3/out/bom.json
J=$F/resultats/cdx-temoin-n-npm-fetch2-1.log
# (corrigé après le journal n-npm-fetch3-sec-1 : awk lisait le troisième champ, « » », au lieu du quatrième)
NH0=$(grep -o '« got: » sha256-[^ ]*' "$J" | head -1 | awk '{print $4}')
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "mode $mode ; « got: » de NF0 au journal $(basename "$J") : $NH0"
assembler npm npm_yarn_registry_lockfile3 "$T/src" | sed 's/^/  /'
L=$T/src/package-lock.json
echo "  verrou identique à celui de n-npm-fetch2 : $(cmp -s "$L" "$W/n-npm-fetch2/src/package-lock.json" && echo oui || echo NON)"
D0=$(nix eval --impure --raw --expr "(import $D/npm-fetch.nix { src = \"$T/src\"; npmDepsHash = \"$FAUX\"; }).deps.drvPath" 2>> "$O/eval.err")
echo "  NV0 : $D0 ; égale à celle de NF0 : $([ "$D0" = "$(grep -o 'NF0 : /nix/store/[^ ]*' "$J" | head -1 | awk '{print $3}')" ] && echo oui || echo NON)"
base="voie = \"fetch\"; src = \"$T/src\"; outil = \"$OUTIL\";"
drv() { nix eval --impure --raw --expr "(import $E { $base $1 }).drvPath" 2>> "$O/eval.err"; }
n1=$(drv "npmDepsHash = \"$NH0\"; garderVerrou = false;")
echo "  C0 : NF1 inchangée avec garderVerrou = false : $([ "$n1" = "$(grep -o '^  nf1 : /nix/store/[^ ]*' "$J" | awk '{print $3}')" ] && echo oui || echo NON)"
echo "  chemins de NF0 : empreinte obtenue $([ -e "$(nix-store --print-fixed-path --recursive sha256 "$NH0" cdx-temoin-npm-fetch-0-npm-deps)" ] && echo présent || echo absent) ; empreinte fausse $([ -e "$(nix-store --print-fixed-path --recursive sha256 "$FAUX" cdx-temoin-npm-fetch-0-npm-deps)" ] && echo présent || echo absent)"
[ "$mode" = lancer ] || { h "fin du mode sec"; exit 0; }

h "NV0 : fetchNpmDeps, empreinte fausse"
nix build -L --no-link "$D0^*" > /dev/null 2> "$O/nv0.log"; r=$?
NH=$(empreinte_obtenue "$O/nv0.log")
echo "  code $r ; « got: » ${NH:-absent} ; égal à celui de NF0 : $([ "${NH:-x}" = "$NH0" ] && echo oui || echo NON)"
[ -n "$NH" ] || { tail -8 "$O/nv0.log" | court | cut -c1-220 | sed 's/^/    /'; h "fin, sans empreinte"; exit 0; }

h "NV1 : construction, verrou gardé après le crochet"
d=$(drv "npmDepsHash = \"$NH\"; garderVerrou = true;"); echo "  dérivation : $d"
p=$(nix build -L --no-link --print-out-paths "$d^*" 2> "$O/nv1.log"); echo "  code $? ; $(echo "${p:-aucune sortie}" | court)"
echo "  journal : « Executing npmConfigHook » $(grep -c 'Executing npmConfigHook' "$O/nv1.log") ; « Fixing lockfile » $(grep -c 'Fixing lockfile' "$O/nv1.log")"
if [ -z "$p" ]; then
  sed 's/\x1b\[[0-9;]*m//g' "$O/nv1.log" | grep -iE 'npm (error|err)|EINTEGRITY|ENOTCACHED|error:' | court | head -8 | cut -c1-220 | sed 's/^/    | /'
  h "fin, sans sortie"; exit 0
fi
c=$p/constat; B=$c/package-lock.json
echo "  variable : $(cat "$c/variable.txt") ; npm ls code $(cat "$c/npm-ls.code"), avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json" 2> /dev/null) ; cyclonedx-npm code $(cat "$c/cdx.code")"
[ -s "$c/cdx.json" ] && echo "  $(stats "$c/cdx.json")" && ecarts "$HB" "$c/cdx.json"
echo "  verrou après le crochet : $([ -f "$B" ] && echo présent || echo ABSENT) ; JSON valide : $(jq -e . "$B" > /dev/null 2>&1 && echo oui || echo NON) ; lignes $(wc -l < "$B") ; octets $(wc -c < "$B") (source : $(wc -l < "$L") lignes, $(wc -c < "$L") octets)"
python3 -I - "$L" "$B" << 'FIN'
import json, sys
s = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2]))
ps = {k: v for k, v in s["packages"].items() if k}; pb = {k: v for k, v in b["packages"].items() if k}
print(f"  entrées : source {len(ps)}, après {len(pb)} ; mêmes clés : {'oui' if ps.keys() == pb.keys() else 'NON'}")
def jetons(v): return (v.get("integrity") or "").split()
algo = {}
for k, v in pb.items():
    t = jetons(v); cle = " + ".join(x.split("-", 1)[0] for x in t) or "aucune"; algo[cle] = algo.get(cle, 0) + 1
print("  après, empreintes par entrée : " + " ; ".join(f"{a} : {n}" for a, n in sorted(algo.items())))
chg = [k for k in ps if ps[k].get("integrity") != pb[k].get("integrity")]
egal512 = sum(1 for k in chg if jetons(pb[k]) == [x for x in jetons(ps[k]) if x.startswith("sha512-")])
src2 = sum(1 for k in chg if len(jetons(ps[k])) == 2)
print(f"  entrées changées : {len(chg)}, dont à deux empreintes dans la source {src2} ; valeur après = jeton sha512 de la source : {egal512}")
inch = [k for k in ps if k not in chg]
print(f"  entrées inchangées : {len(inch)} ; empreintes de la source : {sorted(set(' + '.join(x.split('-', 1)[0] for x in jetons(ps[k])) for k in inch))}")
def sans(d):
    d = json.loads(json.dumps(d))
    for v in d["packages"].values(): v.pop("integrity", None)
    return d
print(f"  hors integrity, verrous égaux (comparaison d'objets JSON) : {'oui' if sans(s) == sans(b) else 'NON'}")
FIN
h "fin"
