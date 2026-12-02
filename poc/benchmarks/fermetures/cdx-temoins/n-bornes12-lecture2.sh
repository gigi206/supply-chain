#!/usr/bin/env bash
# Bornes restantes, onzième passe (02/12/2026) : lectures après la relecture indépendante, sans réseau ni construction.
#   P1  : README, passes précédentes : tunnel vers storage.googleapis.com dans la FOD de traefik (GPX, GPY), sonde de la
#         base de sommes et accès direct mesurés hors de Nix (GL, GG, huitième passe) ;
#   P2  : PF0 : rangs de la sonde, de sa réponse et de la première requête vers sum.golang.org, dans les lignes du journal
#         de construction préfixées par le nom de la dérivation ; premières lignes qui ne viennent pas de go ;
#   P3  : GDT : chemins copiés depuis le cache binaire ;
#   P4  : go : -mod explicite et mode vendor par défaut (modload/init.go) ; -mod dans les informations de construction
#         (load/pkg.go) ;
#   P5  : GDP et GD4C : « go: downloading » et lignes dep avec h1, face aux constructions proxyVendor ;
#   P6  : NF1 et NF1C : membres de l'archive de is-positive au cache de la copie de NF1 et de la sortie de NAT, fichiers
#         installés par NF1C ;
#   P7  : module.nix, installation ; fetchzip, dossier racine ;
#   P8  : proxys altérés de peirates au store, dossier de travail n-gomod12 ;
#   P9  : NF3 : ligne « NAR égal » ; NF5 : lignes du proxy ;
#   P10 : PF2 et GD5 : lignes du journal de construction (code, hash mismatch, go.sum, phases).
source "$(dirname "$0")/commun.sh"
OG=$W/n-gomod12/sorties; ON=$W/n-npm-fetch12/sorties
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g; s|(tar\.gz/)[0-9a-f]{7,40}|\1<commit>|g; s|(is-positive-)[0-9a-f]{7,40}|\1<commit>|g'; }
etat() { if nix path-info "$1" > /dev/null 2>&1; then echo "$([ -e "$1" ] && echo présent || echo absent), valide"; else echo "$([ -e "$1" ] && echo présent || echo absent), invalide"; fi; }
R=$F/README.md

h "P1 : README, passes précédentes"
for n in 7049 7050 7403 8576 8577 8578 8621; do echo "  l. $n : $(sed -n "${n}p" "$R" | cut -c1-400)"; done

h "P2 : PF0, rangs dans les lignes préfixées du journal de construction"
awk '{printf "    %4d  %s\n", NR, $0}' "$OG/pf0.pref" | sed -n '1,3p;17,20p;44,54p' | sed -E 's/ \([0-9.]+m?s\)$//' | cut -c1-200
echo "  première ligne « # get » : rang $(grep -n '^# get ' "$OG/pf0.pref" | head -1 | cut -d: -f1) ; lignes avant elle qui ne commencent ni par « # get » ni par « pf- » : $(awk '/^# get /{exit} !/^pf-/{c++} END{print c+0}' "$OG/pf0.pref")"
echo "  dernière ligne de go : $(grep '^# get ' "$OG/pf0.pref" | tail -1 | sed -E 's/ \([0-9.]+m?s\)$//')"

h "P3 : GDT, chemins copiés"
sed 's/\x1b\[[0-9;]*m//g' "$OG/gdt.log" | grep -E "copying path|will be fetched|download|fetched" | court | head -6 | sed 's/^/    | /'

h "P4 : go, -mod"
num "$G/modload/init.go" 1550 1570
num "$G/modload/init.go" 1627 1642
grep -n '"-mod"\|BuildMod\b' "$G/load/pkg.go" | head -8 | sed 's/^/    /'

h "P5 : GDP et GD4C face aux constructions proxyVendor"
for c in gdp:traefik gd4c:cdx-temoin-n-gomod12-gd4c gh2s:cdx-temoin-n-gomod11-gh2s gh3s:cdx-temoin-n-gomod11-gh3s; do
  echo "  ${c%%:*} : « go: downloading » $(sed 's/\x1b\[[0-9;]*m//g' "$OG/${c%%:*}.log" | grep "^${c#*:}> " | grep -c 'go: downloading')"
done
grep -nE 'go version -m.*dont avec h1' "$F/resultats/cdx-temoin-n-gomod12-1.log" | cut -c1-200 | sed 's/^/    gomod12 /'
grep -nE 'dont avec h1' "$F/resultats/cdx-temoin-n-gomod11-1.log" | head -6 | cut -c1-160 | sed 's/^/    gomod11 /'

h "P6 : NF1 et NF1C"
JN=$F/resultats/cdx-temoin-n-npm-fetch12-1.log
HS=$(grep -o 'premier téléchargement : sha256-[^ ]*' "$F/resultats/cdx-temoin-npm-fetch-2.log" | head -1 | awk '{print $NF}')
G1=$(awk '/\] NF1 :/{x=1} /\] NF1C :/{x=0} x' "$JN" | grep -o '« got: » sha256-[A-Za-z0-9+/=]*' | awk '{print $4}' | head -1)
for p in "copie de NF1:$(nix-store --print-fixed-path --recursive sha256 "$G1" cdx-temoin-n-npm-nf1-npm-deps)" "sortie de NAT:$(nix-store --print-fixed-path --recursive sha256 "$HS" cdx-temoin-n-npm-nat-npm-deps)"; do
  echo "  ${p%%:*} ($(echo "${p#*:}" | court)) : membres de l'archive de codeload au cache :"
  python3 -I - "${p#*:}/_cacache" << 'FIN' | court | sed 's/^/    | /'
import base64, gzip, io, json, pathlib, sys, tarfile
c = pathlib.Path(sys.argv[1])
for f in sorted((c / "index-v5").rglob("*")):
    if not f.is_file():
        continue
    for l in f.read_text().splitlines():
        if "\t" not in l:
            continue
        e = json.loads(l.split("\t", 1)[1])
        if "codeload.github.com/kevva/is-positive" not in e.get("key", ""):
            continue
        algo, b64 = e["integrity"].split("-", 1)
        hx = base64.b64decode(b64).hex()
        p = c / "content-v2" / algo / hx[:2] / hx[2:4] / hx[4:]
        with tarfile.open(fileobj=io.BytesIO(gzip.decompress(p.read_bytes()))) as t:
            print("clé", e["key"].split("codeload.github.com", 1)[1], ";", " ".join(f"{m.name}({m.size})" for m in t.getmembers() if m.isfile()))
FIN
done
NC=$(ls -d /nix/store/*-cdx-temoin-n-npm-nf1c-0 | head -1)
echo "  NF1C, node_modules/is-positive : $(cd "$NC/node_modules/is-positive" && find . -type f | sort | tr '\n' ' ')"
echo "  journal de NF1C : lignes « ENOTCACHED » $(sed 's/\x1b\[[0-9;]*m//g' "$ON/nf1c.log" | grep -c ENOTCACHED) ; « git » $(sed 's/\x1b\[[0-9;]*m//g' "$ON/nf1c.log" | grep -ci 'git')"

h "P7 : module.nix (installation), fetchzip (dossier racine)"
num "$S/pkgs/build-support/go/module.nix" 177 186
num "$S/pkgs/build-support/fetchzip/default.nix" 92 104

h "P8 : proxys altérés de peirates au store, dossier de travail"
for p in /nix/store/*-proxy-altere-pe; do echo "  $(echo "$p" | court) : $(etat "$p") ; $(du -sb "$p" | cut -f1) octets ; fichiers : $(cd "$p" && find . -type f | sort | tr '\n' ' ')"; done
echo "  $W/n-gomod12 : $(ls "$W/n-gomod12" | tr '\n' ' ') ; http/ $([ -e "$W/n-gomod12/http" ] && echo PRÉSENT || echo absent) ; http-essai/ $([ -e "$W/n-gomod12/http-essai" ] && echo PRÉSENT || echo absent)" | sed "s|$HOME|~|g"

h "P9 : NF3 et NF5"
grep -n 'NAR égal\|is not valid' "$JN" | court | cut -c1-200 | sed 's/^/    /'
grep -E ' (CONNECT|FERMÉ|REQ) ' "$ON/mitm-nf5.log" | cut -d' ' -f2- | court | sed 's/^/    | /'

h "P10 : PF2 et GD5"
for c in pf2:cdx-temoin-n-gomod12-pf2-go-modules gd5:cdx-temoin-n-gomod12-gd5-source; do
  echo "  ${c%%:*} :"
  sed 's/\x1b\[[0-9;]*m//g' "$OG/${c%%:*}.log" | grep -E "^${c#*:}> Running phase|hash mismatch|specified:|got:|^error|exit code|pf-gosum" | court | cut -c1-200 | sed 's/^/    | /'
done
h "fin"
