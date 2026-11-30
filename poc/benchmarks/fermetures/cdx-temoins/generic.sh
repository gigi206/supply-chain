#!/usr/bin/env bash
# Témoin generic (GN1 à GN9, et GNN) : verrous de generic_e2e et generic_e2e_maven, convertis en JSON par yq (poste),
# récupérés par fetchurl de Nix avec la somme du verrou (generic.nix), puis décrits par sbomnix 1.10.0 (déjà dans le store,
# même version que le SBOM de ~/test2) en mode par défaut et en --buildtime, en ligne puis hors réseau. Comparé au SBOM
# attendu de Hermeto par l'URL de distribution, le nom et la somme.
source "$(dirname "$0")/commun.sh"
T=$W/generic; O=$T/sorties; mkdir -p "$O"
E=$D/generic.nix
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")
h "outils"
echo "  yq : $(command -v yq) ; $(yq --version)"
echo "  sbomnix : $SX ; $("$SX" --version 2>&1 | tail -1)"
echo "  nix : $NB ; $(nix --version)"
echo "  cdxgen 13.7.0, fichiers qui citent artifacts.lock : $(grep -rIl 'artifacts.lock' /nix/store/i7n0j2ap2s0n3csxbn6gz55nrmb57p4j-cdxgen-13.7.0 2> /dev/null | wc -l)"

ev() { nix eval --impure --json --expr "(import $E { verrou = \"$1\"; }).$2" 2>> "$O/eval.err"; }
drvs() { nix eval --impure --raw --expr "builtins.concatStringsSep \" \" (map (f: f.drvPath) (import $E { verrou = \"$1\"; }).fichiers)" 2>> "$O/eval.err"; }
construire() { nix build -L --impure --no-link --print-out-paths --expr "(import $E { verrou = \"$1\"; }).tout" 2> "$2"; }
sx() { # nom réseau(en|hors) mode(run|build) cible
  local m=(); [ "$3" = build ] && m=(--buildtime)
  local pre=(); [ "$2" = hors ] && pre=(unshare -rn)
  local c=$T/$1.home; chmod -R u+w "$c" 2> /dev/null; rm -rf "$c"; mkdir -p "$c"
  (cd "$c" && "${pre[@]}" env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
     "$SX" "${m[@]}" --cdx "$O/$1.cdx.json" --csv "$O/$1.csv" --spdx "$O/$1.spdx.json" "$4" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; $(stats "$O/$1.cdx.json" 2> /dev/null) ; specVersion $(jq -r .specVersion "$O/$1.cdx.json" 2> /dev/null)"
  grep -iE 'warn|error|cpe|network|connect|resolve' "$O/$1.log" | sort | uniq -c | sort -rn | head -5 | cut -c1-200 | sed 's/^/      /'
}

for s in generic_e2e generic_e2e_maven; do
  h "scénario $s"
  assembler generic "$s" "$T/$s"
  J=$T/$s.json; B=$I/generic/scenarios/$s/out/bom.json
  yq -o=json . "$T/$s/artifacts.lock.yaml" > "$J"
  echo "  verrou sha256 $(sha256sum < "$T/$s/artifacts.lock.yaml" | cut -c1-16) ; sommes $(jq -r '[.artifacts[].checksum] | join(" ")' "$J")"
  echo "  SBOM attendu de Hermeto : sha256 $(sha256sum < "$B" | cut -c1-16) ; $(stats "$B")"
  jq -r '.components[] | "    Hermeto : \(.purl)"' "$B"

  h "GN5 : URL calculées par generic.nix contre l'URL de distribution de Hermeto"
  if diff <(ev "$J" urls | jq -r '.[]' | sort) <(jq -r '.components[].externalReferences[] | select(.type=="distribution") | .url' "$B" | sort); then
    echo "  identiques : $(ev "$J" urls | jq -r '.[]' | tr '\n' ' ')"; else echo "  différentes"; fi

  h "GN1 : la somme du verrou dans chaque dérivation"
  for d in $(drvs "$J"); do
    echo "  $(basename "$d") : $(nix derivation show "$d" 2> /dev/null | jq -c '[.. | objects | select(has("outputs")) | .outputs.out] | .[0]') ; urls $(nix derivation show "$d" 2> /dev/null | jq -r '[.. | objects | select(has("env")) | .env.urls] | .[0]')"
  done

  h "GN2 : ce que Nix ferait (dry-run)"
  nix build --impure --dry-run --expr "(import $E { verrou = \"$J\"; }).tout" 2>&1 | head -12 | cut -c1-200 | sed 's/^/  /'

  h "GN1, GN3 : construction, substituants par défaut"
  P=$(construire "$J" "$O/$s-construire.log"); echo "  code $? ; ${P:-aucune sortie}"
  grep -iE 'download|copying|building|fetch|trying' "$O/$s-construire.log" | head -6 | cut -c1-200 | sed 's/^/    /'
  for f in "$P"/*; do echo "  $(basename "$f") -> $(readlink "$f") ; sha256 $(sha256sum < "$f" | cut -c1-64)"; done

  h "GN3 bis : nouveau téléchargement depuis l'URL (--rebuild), comparé à la sortie gardée"
  for d in $(drvs "$J"); do
    nix build -L --rebuild --no-link "$d^out" > "$O/$s-$(basename "$d").rebuild.log" 2>&1
    echo "  $(basename "$d") : code $?"
    grep -iE 'download|trying|error|mismatch|differ|not deterministic' "$O/$s-$(basename "$d").rebuild.log" | head -3 | cut -c1-200 | sed 's/^/    /'
  done

  h "GNN : témoin négatif, dernier chiffre de la première somme changé"
  c=$(jq -r '.artifacts[0].checksum' "$J"); n=${c%?}$([ "${c: -1}" = 0 ] && echo 1 || echo 0)
  jq --arg n "$n" '.artifacts[0].checksum = $n' "$J" > "$T/$s.negatif.json"
  echo "  somme du verrou : $c ; remplacée par : $n"
  N=$(construire "$T/$s.negatif.json" "$O/$s-negatif.log"); echo "  code $? ; sortie : ${N:-aucune}"
  grep -iE 'hash mismatch|specified|got:|error' "$O/$s-negatif.log" | head -5 | cut -c1-200 | sed 's/^/    /'

  h "GN6 à GN8 : sbomnix, mode par défaut (sur la sortie) et --buildtime (sur la dérivation), en ligne puis hors réseau"
  R=$(nix eval --impure --raw --expr "(import $E { verrou = \"$J\"; }).tout.drvPath" 2>> "$O/eval.err")
  sx "$s-run-en" en run "$P"; sx "$s-run-hors" hors run "$P"
  sx "$s-build-en" en build "$R"; sx "$s-build-hors" hors build "$R"
  # (les chemins passés à comparer sont les HOME privés : avec « x y », comme au premier journal pipenv, toutes les lettres
  #  x et y seraient remplacées)
  echo "  run hors contre run en ligne : $(comparer "$O/$s-run-hors.cdx.json" "$O/$s-run-en.cdx.json" "$T/$s-run-hors.home" "$T/$s-run-en.home")"
  diff <(normaliser "$O/$s-run-hors.cdx.json") <(normaliser "$O/$s-run-en.cdx.json") | head -8 | cut -c1-160 | sed 's/^/    /'
  echo "  build hors contre build en ligne : $(comparer "$O/$s-build-hors.cdx.json" "$O/$s-build-en.cdx.json" "$T/$s-build-hors.home" "$T/$s-build-en.home")"
  diff <(normaliser "$O/$s-build-hors.cdx.json") <(normaliser "$O/$s-build-en.cdx.json") | head -8 | cut -c1-160 | sed 's/^/    /'
  echo "  composants du mode par défaut, en ligne :"
  jq -r '.components[] | "    \(.type) | \(.name)@\(.version) | \(.purl // "sans purl") | empreintes \((.hashes // []) | length) | licences \((.licenses // []) | length) | références \([.externalReferences[]? | .type] | join(",")) | cpe \(.cpe // "aucun") | url \([.properties[]? | select(.name=="nix:fetch_url") | .value] | join(","))"' "$O/$s-run-en.cdx.json"
  echo "  --buildtime, en ligne : composants avec nix:fetch_url $(jq '[.components[] | select([.properties[]? | select(.name=="nix:fetch_url")] | length > 0)] | length' "$O/$s-build-en.cdx.json") ; avec empreinte $(jq '[.components[] | select((.hashes // []) | length > 0)] | length' "$O/$s-build-en.cdx.json") ; avec cpe $(jq '[.components[] | select(.cpe)] | length' "$O/$s-build-en.cdx.json") ; avec licence $(jq '[.components[] | select((.licenses // []) | length > 0)] | length' "$O/$s-build-en.cdx.json")"

  h "GN9 : face à Hermeto"
  for u in $(jq -r '.components[].externalReferences[] | select(.type=="distribution") | .url' "$B"); do
    echo "  $u : composants de sbomnix qui la portent, défaut $(jq --arg u "$u" '[.components[] | select([.properties[]? | select(.name=="nix:fetch_url") | .value | contains($u)] | any)] | length' "$O/$s-run-en.cdx.json"), --buildtime $(jq --arg u "$u" '[.components[] | select([.properties[]? | select(.name=="nix:fetch_url") | .value | contains($u)] | any)] | length' "$O/$s-build-en.cdx.json")"
  done
  for k in $(jq -r '.artifacts[].checksum | sub("^sha256:"; "")' "$J"); do
    echo "  somme ${k:0:16}… : dans le SBOM de sbomnix, défaut $(grep -c "$k" "$O/$s-run-en.cdx.json"), --buildtime $(grep -c "$k" "$O/$s-build-en.cdx.json") ; dans le SBOM de Hermeto $(grep -c "$k" "$B")"
  done
  echo "  PURL communs (sans qualificatifs) : $(comm -12 <(purls "$B") <(purls "$O/$s-run-en.cdx.json") | wc -l)"
done
h "fin ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
