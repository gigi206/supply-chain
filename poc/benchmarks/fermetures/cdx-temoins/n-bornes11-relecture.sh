#!/usr/bin/env bash
# Bornes restantes, dixième passe (02/12/2026) : relecture des sorties brutes, sans réseau ni construction.
#   R1 : clés sous registry.npmjs.org dans les copies de NVT et NA2T : archives (chemin en /-/) et packuments ; packument
#        de npm-without-deps ; lignes de prefetch-npm-deps sur les packuments ;
#   R2 : NAB, lignes d'erreur de prefetch-npm-deps ;
#   R3 : NH0 et NAT, entrée de l'archive de npm-without-deps dans le cache : intégrité de l'index, taille, sha512 du
#        contenu rangé sous cette intégrité, et du contenu de NAT ;
#   R4 : PE0, lignes d'observation pe- ; PE1, fin du journal ;
#   R5 : GT2, requêtes à sum.golang.org et issues.
source "$(dirname "$0")/commun.sh"
O=$W/n-npm-fetch11/sorties; OG=$W/n-gomod11/sorties; JN=$F/resultats/cdx-temoin-n-npm-fetch11-1.log
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(archive/)[0-9a-f]{40}|\1<commit>|g'; }
prefixees() { sed 's/\x1b\[[0-9;]*m//g' "$1" | grep "^$2> " | sed "s/^$2> //"; }
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "cdx-temoin-n-npm-$2-npm-deps" 2> /dev/null; }
got() { awk -v a="] $1 :" -v b="] $2 :" 'index($0, a){x=1} index($0, b){x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1; }
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$F/resultats/cdx-temoin-npm-fetch-2.log" | head -1 | awk '{print $NF}')
GH=$(got NH0 NAB); GV=$(got NVT NVTC); G2=$(got NA2T NA2TC)
cles() { # cache : clés sous registry.npmjs.org, archives et packuments
  python3 -I - "$1" << 'FIN'
import json, pathlib, sys
c = pathlib.Path(sys.argv[1])
cles = set()
for f in (c / "index-v5").rglob("*"):
    if f.is_file():
        for l in f.read_text().splitlines():
            if "\t" in l:
                e = json.loads(l.split("\t", 1)[1])
                cles.add(e["key"])
p = "make-fetch-happen:request-cache:https://registry.npmjs.org/"
r = sorted(k[len(p):] for k in cles if k.startswith(p))
arch = [k for k in r if "/-/" in k]
pk = [k for k in r if "/-/" not in k]
print(f"  clés sous registry.npmjs.org : {len(r)} ; archives (/-/) : {len(arch)} ; packuments : {len(pk)}")
print(f"  archives : {' '.join(a.split('/-/')[1] for a in arch)[:300]}")
print(f"  packument npm-without-deps : {'présent' if 'npm-without-deps' in pk else 'absent'} ; is-positive : {'présent' if 'is-positive' in pk else 'absent'}")
print(f"  clés hors registry.npmjs.org : {len([k for k in cles if not k.startswith(p)])}")
FIN
}

h "R1 : clés sous registry.npmjs.org"
for c in "nvt $GV" "na2t $G2"; do
  set -- $c; p=$(fixe "$2" "$1"); echo "  copie de $1 $(echo "$p" | court) :"; cles "$p/_cacache"
  echo "  lignes de prefetch-npm-deps sur les packuments :"; prefixees "$O/$1.log" "cdx-temoin-n-npm-$1-npm-deps" | grep -iE 'packument' | awk '!v[$0]++' | head -6 | court | sed 's/^/    | /'
done
echo "  verrou NR de la neuvième passe et verrou d'origine : resolved de node_modules/debug : $(jq -r '.packages["node_modules/debug"].resolved // "absent" | sub("^https://(?<h>[^/]+)/.*"; "\(.h)")' "$W/n-npm-fetch10/src-nr/package-lock.json") et $(jq -r '.packages["node_modules/debug"].resolved // "absent" | sub("^https://(?<h>[^/]+)/.*"; "\(.h)")' "$W/n-npm-fetch11/src/package-lock.json") ; autres resolved chez registry.npmjs.org au verrou d'origine : $(jq -r '[.packages | to_entries[] | select(.key != "node_modules/debug") | .value.resolved // "" | select(startswith("https://registry.npmjs.org/"))] | length' "$W/n-npm-fetch11/src/package-lock.json")"

# (note du 02/12/2026, après la relecture indépendante : la ligne ci-dessus compte les resolved vers registry.npmjs.org
#  du verrou d'origine, et non du verrou NR de la neuvième passe ; ce dernier en a 0, et ne diffère du verrou d'origine
#  que par node_modules/debug (n-bornes11-lecture2-1, P16))
h "R2 : NAB, lignes d'erreur"
# (corrigé le 02/12/2026 après le journal n-bornes11-relecture-1, qui n'écrivait que le début de la construction : le
#  filtre retient maintenant les lignes d'erreur)
prefixees "$O/nab.log" cdx-temoin-n-npm-nab-npm-deps | grep -E 'Error|error|failed|Caused|tar|gzip|panick|crc|invalid' | grep -v '^warning' | court | head -12 | sed 's/^/    | /'

h "R3 : archive de npm-without-deps dans le cache, NH0 et NAT"
for c in "nh0 $GH" "nat $HS"; do
  set -- $c; p=$(fixe "$2" "$1"); echo "  $1 $(echo "$p" | court) :"
  python3 -I - "$p/_cacache" << 'FIN'
import base64, hashlib, json, pathlib, sys
c = pathlib.Path(sys.argv[1])
for f in (c / "index-v5").rglob("*"):
    if not f.is_file():
        continue
    for l in f.read_text().splitlines():
        if "\t" not in l:
            continue
        e = json.loads(l.split("\t", 1)[1])
        if "integration-tests" not in e["key"]:
            continue
        algo, b = e["integrity"].split("-", 1)
        h = base64.b64decode(b).hex()
        d = (c / "content-v2" / algo / h[:2] / h[2:4] / h[4:]).read_bytes()
        reel = "sha512-" + base64.b64encode(hashlib.sha512(d).digest()).decode()
        print(f"    intégrité de l'index {e['integrity'][:20]}… ; taille à l'index {e.get('size')} ; contenu rangé sous cette intégrité : {len(d)} octets, sha512 réel {reel[:20]}… ; égal à l'intégrité : {'oui' if reel == e['integrity'] else 'NON'}")
FIN
done
echo "  intégrité au verrou SA : $(jq -r '.packages["node_modules/npm-without-deps"].integrity | .[0:20]' "$W/n-npm-fetch11/src-sa/package-lock.json")…"

h "R4 : PE0 et PE1"
prefixees "$OG/pe0.log" peirates | grep -E '^pe-(avant|env|gosum:|gomod)' | court | sed 's/^/    | /'
echo "  PE1, dernières lignes :"; prefixees "$OG/pe1.log" peirates | tail -4 | court | cut -c1-240 | sed 's/^/    | /'

h "R5 : GT2, requêtes à sum.golang.org"
grep -E '^# get https://sum.golang.org' "$OG/gt2.log" | sed -E 's/ \([0-9.]+m?s\)$//' | sed 's/^/    | /'
echo "  proxy journal de GT2 : $(grep -c ' OUVERT ' "$OG/journal-gt2.log") tunnel(s) ; cibles : $(grep -o ' OUVERT [^ ]*' "$OG/journal-gt2.log" | awk '{print $2}' | sort -u | tr '\n' ' ')"
h "fin"
