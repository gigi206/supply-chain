#!/usr/bin/env bash
# Restes qui demandent sudo, vérification à sec (01/12/2026) : évaluation seule des dérivations prévues (aucun serveur, aucune
# construction, aucun sudo), syntaxe des scripts, et ordre de lecture du netrc dans le démon. Les dérivations sont évaluées
# avec le verrou et le certificat de restes2-nix, à la place de ceux que la phase « avant » créera. Aucun identifiant affiché.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
R2=$W/restes2-nix; JB=$R2/basic.json
E=$D/generic-auth.nix
PW=$(jq -r '.artifacts[0].auth.basic.password' "$JB"); U=$(jq -r '.artifacts[0].auth.basic.username' "$JB")
compte() { echo "mot de passe $(grep -c -F -- "$PW" "$1" 2> /dev/null) | nom $(grep -c -F -- "$U" "$1" 2> /dev/null)"; }

h "Z1 : derivation-builder.cc (Nix 2.34.9), lecture du netrc et de l'autorité, puis chroot et changement d'utilisateur"
F2=$NS/unix_build_derivation-builder.cc
sed -n '1296,1298p;1308,1320p' "$F2" | sed 's/^/  /'
grep -n '^        enterChroot();\|^        setUser();\|^void DerivationBuilderImpl::setUser\|setuid(buildUser' "$F2" | sed 's/^/  /'

h "Z2 : dérivation de S1 (mode netrc-env), évaluée sans construction"
x="(builtins.head (import $E { verrou = \"$JB\"; mode = \"netrc-env\"; prefixe = \"r3-sec\"; ca = \"$R2/cert.pem\"; }).fichiers)"
d=$(nix eval --impure --raw --expr "$x.drvPath" 2> "$W/restes3-sec.log"); echo "  $(basename "$d") : identifiants $(compte "$d")"
nix derivation show "$d" 2> /dev/null | jq -r '(.derivations // .) | to_entries[0].value | .structuredAttrs // .env | "  impureEnvVars avec CDX_TEMOIN : \([.impureEnvVars[] | select(startswith("CDX_TEMOIN"))] | join(","))\n  netrcPhase : \(.netrcPhase)\n  SSL_CERT_FILE : \(.SSL_CERT_FILE // "dans env") ; curlOptsList : \(.curlOptsList | length) élément(s)"'
echo "  SSL_CERT_FILE (env) : $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | .SSL_CERT_FILE? // empty] | unique | join(",")')"
GA1=$(nix eval --impure --raw --expr "(builtins.head (import $E { verrou = \"$W/generic-auth/generic_e2e_basic_auth.json\"; mode = \"curl\"; prefixe = \"ga1\"; }).fichiers).drvPath" 2> /dev/null)
echo "  dérivation de GA1 $([ -n "$GA1" ] && [ "$GA1" = "$(cat "$W/generic-auth/sorties/ga1.drv")" ] && echo "inchangée ($(basename "$GA1"))" || echo "CHANGÉE ($GA1)")"

h "Z3 : témoin d'exposition et builtin:fetchurl, évalués sans construction"
t=$(nix eval --impure --raw --expr "(import $D/impure-temoin.nix { phase = \"sec\"; }).drvPath" 2> /dev/null)
echo "  $(basename "$t") : $(nix derivation show "$t" 2> /dev/null | jq -r '(.derivations // .) | to_entries[0].value | "sortie \(.outputs.out | tostring) ; impureEnvVars \(.env.impureEnvVars // (.structuredAttrs.impureEnvVars | join(" ")))"')"
b=$(nix eval --impure --raw --expr "(import <nix/fetchurl.nix> { url = \"http://127.0.0.1:18448/repository/pypi-proxy/packages/six/1.17.0/six-1.17.0-py2.py3-none-any.whl\"; sha256 = \"$(jq -r '.artifacts[0].checksum' "$JB" | sed 's/^sha256://')\"; name = \"r3-sec-six-1.17.0-py2.py3-none-any.whl\"; }).drvPath" 2> /dev/null)
echo "  $(basename "$b") : $(nix derivation show "$b" 2> /dev/null | jq -r '(.derivations // .) | to_entries[0].value | "builder \(.builder) ; system \(.system) ; url \(.env.url)"') ; identifiants $(compte "$b")"

h "Z4 : syntaxe des scripts et expressions"
for s in restes3-root.sh restes3-mesurer.sh restes3-lecture.sh; do bash -n "$D/$s" && echo "  $s : syntaxe correcte"; done
for n in generic-auth.nix impure-temoin.nix; do nix-instantiate --parse "$D/$n" > /dev/null && echo "  $n : analyse correcte"; done
python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1]).read()); print("  serveur-auth.py : analyse correcte")' "$D/serveur-auth.py"
h "fin"
