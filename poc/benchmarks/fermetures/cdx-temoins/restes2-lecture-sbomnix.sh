#!/usr/bin/env bash
# Restes, deuxième passe, lecture (01/12/2026) : recherche des métadonnées par sbomnix 1.10.0, citée par les verdicts de X2 et
# de C2. Lecture seule.
source "$(dirname "$0")/commun.sh"
P=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/lib/python3.14/site-packages/sbomnix
WR=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/.sbomnix-wrapped
PY=$(head -1 "$WR" | sed 's/^#!//')
# (corrigé après le journal cdx-temoins-restes2-lecture-3 : package_meta importe pandas ; la ligne 3 du lanceur de sbomnix, qui
#  ajoute ses dépendances au chemin de Python, est exécutée avant l'import)
h "package_meta.py : filtre, pname tiré du nom, premiers paliers de candidats"
grep -n 'accepts metadata only when the returned drvPath/outPath matches\|if _is_non_package_artifact(component):\|_STD_PNAME_RE = \|_BARE_NAME_RE = \|def _pname_from_package_name\|_STD_PNAME_RE,$\|_BARE_NAME_RE,$\|pname = _pname_from_package_name(name)\|def _candidate_tiers\|_add_tier(tiers, \[_candidate(pname, specs)' "$P/package_meta.py" | sed 's/^/  /'
h "pname tiré par sbomnix des noms des essais"
for n in ant.jar ant-launcher.jar ant-1.10.14 is-number-7.0.0 is-number-7.0.0.tgz; do
  echo "  $n : pname « $("$PY" -I -c 'import sys; n = sys.argv[1]; exec(open(sys.argv[2]).read().splitlines()[2]); from sbomnix.package_meta import _pname_from_package_name as f; print(f(n))' "$n" "$WR" 2>&1 | tail -1) »"
done
h "artifacts.py : lignes qui nomment jar"
echo "  $(grep -c 'jar' "$P/artifacts.py") ligne(s)"
h "fin"
