#!/usr/bin/env bash
# Restes, quatrième passe (01/12/2026) : compléments demandés par la relecture du conseiller, après le journal
# cdx-temoin-restes4-1. Aucun serveur : les chemins téléchargés sont déjà dans le store. Journal
# resultats/cdx-temoin-restes4-complements-<n>.log, sortie masquée. Prédictions, commitées avant le lancement :
#   K1 : sbomnix sans --buildtime (mode d'exécution, par défaut) sur une dérivation dont la sortie pointe vers le fichier de
#        BP1 (lien symbolique). La construction, sans --impure, ne fait aucune requête (rien n'écoute). Pour sbomnix :
#        incertain ; soit il échoue faute de dériveur, comme BP6a, soit le fichier est absent du SBOM.
#   K2 : sbomnix sans --buildtime sur la sortie de P3 (builtin:fetchurl avec le netrc du démon, restes qui demandent sudo) :
#        sa dérivation est encore dans le store ; le SBOM a un composant, avec nix:fetch_url = l'URL de P3 (18448).
#   K3 : identifiants dans les journaux de construction de MA1 à MA5 (gardés par Nix, et copies dans ~/.cache) et dans les
#        sorties des serveurs : 0.
source "$(dirname "$0")/commun.sh"
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
T=$W/restes4; O=$T/sorties; C=$T/complements; JB=$T/basic.json
chmod -R u+w "$C" 2> /dev/null; rm -rf "$C"; mkdir -p "$C"
U=$(jq -r '.artifacts[0].auth.basic.username' "$JB"); PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB")
B64=$(printf '%s:%s' "$U" "$PW" | base64 -w0)
esc() { printf '%s' "$1" | sed 's/[^^]/[&]/g; s/\^/\\^/g'; }
masquer() { sed -e "s#$(esc "$PW")#<masqué>#g; s#$(esc "$B64")#<masqué>#g; s#$(esc "$U")#<nom>#g"; }
compte() { # fichiers ou dossiers : occurrences du mot de passe et du basique encodé
  echo "mot de passe $(grep -r -F -c -- "$PW" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}') | basique encodé $(grep -r -F -c -- "$B64" "$@" 2> /dev/null | awk -F: '{s+=$NF} END {print s+0}')"
}
compte_flux() { # entrée standard : occurrences
  local t; t=$(cat)
  echo "mot de passe $(printf '%s' "$t" | grep -F -c -- "$PW") | basique encodé $(printf '%s' "$t" | grep -F -c -- "$B64")"
}
K=$(jq -r '.artifacts[0].checksum' "$JB"); HEX=${K#sha256:}
UB=$(jq -r '.artifacts[0].download_url' "$JB")
ROUE=six-1.17.0-py2.py3-none-any.whl
sx() { # nom cible [option]
  local c=$C/sbomnix.home; mkdir -p "$c"
  (cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$(dirname "$(readlink -f "$(command -v nix)")"):/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
    "$SX" ${3:-} --cdx "$C/$1.cdx.json" "$2" > "$C/$1.log" 2>&1)
}
composants() { # SBOM motif
  jq -r --arg n "$2" '.components // [] | .[] | select((.name // "") + (.purl // "") + (."bom-ref" // "") | contains($n))
    | "  composant : nom \(.name) ; version \(.version // "aucune") ; purl \(.purl // "aucune") ; licences \((.licenses // []) | length) ; nix:fetch_url \([.properties // [] | .[] | select(.name == "nix:fetch_url") | .value] | join(" ") | if . == "" then "absent" else . end)"' "$1" 2> /dev/null
}

principal() {
h "préparation : aucun serveur à l'écoute"
echo "  ports 18443 à 18450 à l'écoute : $(ss -ltn | grep -cE ':184(43|46|47|48|49|50) ')"
h "K1 : sbomnix sans --buildtime, sortie qui pointe vers le fichier de BP1"
F1=$(nix-store --print-fixed-path sha256 "$HEX" "bp1-r4-1-$ROUE")
echo "  fichier de BP1 $(basename "$F1") : présent $([ -e "$F1" ] && echo oui || echo NON)"
X1="builtins.fetchurl { url = \"$UB\"; name = \"bp1-r4-1-$ROUE\"; sha256 = \"$HEX\"; }"
X7="let p = $X1; pk = (builtins.getFlake \"$NP\").legacyPackages.x86_64-linux; in pk.runCommand \"bp7-$TAG\" { } \"mkdir \$out; ln -s \${p} \$out/six.whl\""
R7=$(nix build --no-link --print-out-paths --expr "$X7" 2> "$C/k1-construction.log"); r=$?
echo "  construction sans --impure : code $r ; ${R7:-aucune sortie}"
grep -v '^\s*$' "$C/k1-construction.log" | head -3 | cut -c1-200 | sed 's/^/    /'
if [ -n "$R7" ]; then
  echo "  lien : $(readlink "$R7/six.whl" | xargs basename) ; clôture d'exécution : $(nix-store -q --requisites "$R7" | xargs -n1 basename | tr '\n' ' ')"
  sx k1 "$R7"; echo "  sbomnix : code $? ; SBOM écrit : $([ -s "$C/k1.cdx.json" ] && echo oui || echo non) ; $(stats "$C/k1.cdx.json" 2> /dev/null)"
  grep -iE 'critical|error|deriver' "$C/k1.log" | tail -3 | cut -c1-220 | sed 's/^/    /'
  echo "  mentions de bp1- dans le SBOM : $(grep -c 'bp1-r4-1' "$C/k1.cdx.json" 2> /dev/null)"
  composants "$C/k1.cdx.json" "bp1-r4-1"
fi
h "K2 : sbomnix sans --buildtime, sortie de P3 (builtin:fetchurl avec le netrc du démon)"
R3=$(find /nix/store -maxdepth 1 -name "*-r3h-pendant-1-$ROUE" ! -name '*.drv' | head -1)
D3=$(nix-store -q --deriver "$R3" 2> /dev/null)
echo "  sortie ${R3:+$(basename "$R3")} ; dérivation $(basename "${D3:-aucune}") ; présente $([ -e "$D3" ] && echo oui || echo NON) ; constructeur $(nix derivation show "$D3" 2> /dev/null | jq -r '.. | objects | .builder? // empty' | head -1)"
if [ -n "$R3" ]; then
  sx k2 "$R3"; echo "  sbomnix : code $? ; $(stats "$C/k2.cdx.json" 2> /dev/null)"
  grep -iE 'critical|error' "$C/k2.log" | tail -3 | cut -c1-220 | sed 's/^/    /'
  composants "$C/k2.cdx.json" "r3h-pendant-1"
  echo "  racine du SBOM : $(jq -r '.metadata.component | "nom \(.name) ; nix:fetch_url \([.properties // [] | .[] | select(.name == "nix:fetch_url") | .value] | join(" ") | if . == "" then "absent" else . end)"' "$C/k2.cdx.json" 2> /dev/null)"
fi
h "K3 : identifiants dans les journaux de construction de MA1 à MA5 et dans les sorties des serveurs"
for n in ma1 ma2 ma3 ma4 ma5; do
  d=$(cat "$O/$n.drv")
  echo "  $n : journal gardé par Nix ($(nix log "$d" 2> /dev/null | wc -l) lignes) $(nix log "$d" 2> /dev/null | compte_flux) ; copie dans ~/.cache $(compte "$O/$n.log")"
done
echo "  sorties et journaux des serveurs : $(compte "$O"/*.out "$O"/*.jsonl)"
echo "  SBOM des compléments : $(compte "$C"/*.cdx.json)"
}
n=1; while [ -e "$F/resultats/cdx-temoin-restes4-complements-$n.log" ]; do n=$((n + 1)); done
L=$F/resultats/cdx-temoin-restes4-complements-$n.log
TAG=r4c-$n
{ date -u +%Y-%m-%dT%H:%M:%SZ; principal 2>&1 | masquer; echo "CODE DE SORTIE ${PIPESTATUS[0]}"; date -u +%Y-%m-%dT%H:%M:%SZ; } > "$L"
echo "journal : $L"; tail -3 "$L"
