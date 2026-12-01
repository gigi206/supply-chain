#!/usr/bin/env bash
# Restes, deuxième passe, lectures après coup (01/12/2026), sur les écarts des journaux restes2-hermeto-2, restes2-nix-1,
# restes2-npm-1 et restes2-maven-1. Lecture seule, hors réseau ; aucun identifiant n'est affiché (les journaux relus n'en
# portent pas, et les comptes le vérifient).
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
P=$(dirname "$SX")/../lib/python3.14/site-packages/sbomnix
PY=$(head -1 "$(dirname "$SX")/.sbomnix-wrapped" | sed 's/^#!//')
H=$W/restes2-hermeto/sorties; N=$W/restes2-nix/sorties; X=$W/restes2-maven/sorties

h "L1 : refus TLS, côté serveur (H3 sans ligne, B2 avec 15)"
echo "  python des serveurs : $(command -v python3) ; $(python3 -I -c 'import sys; print(sys.version.split()[0])')"
SS=$(python3 -I -c 'import socketserver; print(socketserver.__file__)')
echo "  socketserver, _handle_request_noblock :"; grep -n -A6 'def _handle_request_noblock' "$SS" | grep -E 'get_request|except OSError|return' | sed 's/^/    /'
for f in "$H/serveur-18443.out" "$N/serveur-18443.out"; do
  echo "  ${f#$W/} : lignes $(wc -l < "$f") ; lignes « ssl » $(grep -c -i ssl "$f") ; erreurs distinctes : $(grep -o -E 'ssl\.SSL[A-Za-z]*Error: [^(]*' "$f" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
done

h "L2 : relances de Hermeto, par essai"
for n in h1 h2 h3 h4 h5 h6; do
  echo "  $n : « Retrying request » $(grep -c 'Retrying request' "$H/$n.log") ; exceptions relancées $(grep -o 'exception=[A-Za-z]*' "$H/$n.log" | sort | uniq -c | tr -s ' ' | tr '\n' ' ') ; « Downloading » $(grep -c 'Downloading ' "$H/$n.log")"
done
echo "  H5, lignes qui nomment example.com, un statut ou une réponse :"
grep -n -E 'example\.com|404|Not Found|ClientResponseError|status' "$H/h5.log" | cut -c1-200 | sed 's/^/    /'
echo "  H3, première et dernière heure de tentative : $(grep -o -E '^[0-9-]+ [0-9:,]+ DEBUG (Downloading|Retrying)' "$H/h3.log" | sed -n '1p;$p' | cut -c12-23 | tr '\n' ' ')"

h "L3 : licence déclarée par l'archive ant"
J=$(find -L "$(cat "$X/x1.sortie")" -name 'ant.jar' | head -1)
python3 -I -c 'import sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
noms = [n for n in z.namelist() if "LICENSE" in n.upper() or "NOTICE" in n.upper()]
print("  entrées :", " ".join(noms))
for n in noms:
    if "LICENSE" in n.upper():
        print("  début de", n, ":", " ".join(z.read(n).decode(errors="replace").split()[:6]))' "$J"

h "L4 : filtre des noms d'archive de sbomnix, sur les noms des essais Maven"
grep -n 'jar' "$P/artifacts.py" | sed 's/^/  /'
for n in ant.jar ant-launcher.jar ant-1.10.14 ant-launcher-1.10.14; do
  echo "  $n : écarté $("$PY" -I -c 'import sys; sys.path.insert(0, sys.argv[2]); from sbomnix.artifacts import is_non_package_artifact_name as f; print(f(sys.argv[1]))' "$n" "$P/.." 2>&1 | tail -1)"
done
echo "  mentions d'org/apache/ant dans le SBOM de X3, par clé : $(jq -r '[paths(strings) as $p | select(getpath($p) | test("org[./]apache[./]ant")) | ($p | map(tostring) | join("."))] | join(" ; ")' "$X/x3.cdx.json")"

h "L5 : crochet d'importNpmLock, après l'installation"
grep -n 'npm install\|patchShebangs\|npm rebuild\|canonicalizeSymlinksScript\|mv .package' "$S/pkgs/build-support/node/import-npm-lock/hooks/npm-config-hook.sh" | sed 's/^/  /'
h "fin"
