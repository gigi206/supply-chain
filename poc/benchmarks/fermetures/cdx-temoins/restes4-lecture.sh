#!/usr/bin/env bash
# Restes, quatrième passe (01/12/2026) : lectures du cadrage, relues au journal resultats/cdx-temoins-restes4-lecture-<n>.log.
# Lecture seule : sources de fetchurl (nixpkgs 9de57ddb), mode pur par défaut de nix eval, refus de builtins.fetchurl sans
# somme en mode pur (vers un port où rien n'écoute), et code de sbomnix 1.10.0 qui traite les entrées sources et les dériveurs.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source/pkgs/build-support/fetchurl
SP=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/lib/python3.14/site-packages
principal() {
h "L1 : builder.sh, netrc et options de curl (l. 36-46)"; sed -n 36,46p "$S/builder.sh" | sed 's/^/  /'
h "L2 : builder.sh, miroirs par empreinte (l. 100-123)"; sed -n 100,123p "$S/builder.sh" | sed 's/^/  /'
h "L3 : builder.sh, ordre des essais (l. 217-219)"; sed -n 217,219p "$S/builder.sh" | sed 's/^/  /'
h "L4 : default.nix, netrc"; grep -n "netrc" "$S/default.nix" | sed 's/^/  /'
h "L5 : nix eval sans --impure, puis avec : builtins ? currentTime"
echo "  sans : $(nix eval --expr 'builtins ? currentTime' 2>&1) ; avec : $(nix eval --impure --expr 'builtins ? currentTime' 2>&1)"
h "L6 : builtins.fetchurl sans somme, sans --impure, vers 127.0.0.1:18447 (rien n'y écoute)"
[ "$(ss -ltn | grep -cE ':18447 ')" = 0 ] || { echo "  port 18447 pris : arrêt"; exit 1; }
nix eval --raw --expr 'builtins.fetchurl { url = "http://127.0.0.1:18447/x"; }' 2>&1 | grep -v '^\s*$' | sed 's/^/  /'
echo "  code ${PIPESTATUS[0]}"
h "L7 : sbomnix, arêtes de construction (closure.py l. 103-141)"; sed -n 103,141p "$SP/sbomnix/closure.py" | sed 's/^/  /'
h "L8 : sbomnix, recherche du dériveur (derivers.py l. 17-56)"; sed -n 17,56p "$SP/sbomnix/derivers.py" | sed 's/^/  /'
}
n=1; while [ -e "$F/resultats/cdx-temoins-restes4-lecture-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoins-restes4-lecture-$n.log
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -3 "$L"
