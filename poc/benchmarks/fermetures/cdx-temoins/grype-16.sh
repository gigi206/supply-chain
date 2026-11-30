#!/usr/bin/env bash
# Témoin Grype, suite (journal 2) : Grype 0.104.1 ne reconnaît pas les SBOM de pnpm sbom, cyclonedx-npm 7.0.1 et cdxgen
# (journal 1). On relève leur specVersion, on les régénère hors réseau en CycloneDX 1.6 sur les mêmes copies de
# travail, et on juge à nouveau. Les couples (paquet, vulnérabilité) sont comparés sans casse.
source "$(dirname "$0")/commun.sh"
T=$W/grype; O=$T/sorties
G=$(cd "$F/../../.." && mise which grype 2> /dev/null); DB=$T/db
hors() { unshare -rn env -i PATH=/usr/bin:/bin HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_CACHE_HOME="$T/home/.cache" \
  GRYPE_DB_CACHE_DIR="$DB" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false GRYPE_CHECK_FOR_APP_UPDATE=false "$G" "$@" < /dev/null; }
h "specVersion des SBOM refusés au journal 1"
for f in "$W/pnpm/sorties/hors-store.cdx.json" "$W/npm/sorties/enligne.cdx.json" "$W/yarn1/sorties/hors.cdx.json" "$W/uv/sorties/cdxgen-hors.cdx.json"; do
  echo "  ${f#$W/} : $(jq -r .specVersion "$f")"; done
echo "  pour comparer, lus au journal 1 : cargo $(jq -r .specVersion "$W/cargo/sorties/hors-all.cdx/rustic.cdx.json"), pip $(jq -r .specVersion "$W/pipenv/sorties/hors.cdx.json"), maven $(jq -r .specVersion "$W/maven/sorties/nix-agg/bom.json"), uv $(jq -r .specVersion "$W/uv/sorties/uv-frozen-hors.cdx.json")"

h "régénération en 1.6, hors réseau, sur les copies de travail gardées"
XP=$(nix build --impure --no-link --print-out-paths --expr "(import $D/pnpm.nix { src = \"$W/pnpm/src\"; hash = \"$FAUX\"; }).outils" 2> /dev/null)
(cd "$W/pnpm/hors-store" && env -i HOME="$W/pnpm/hors-store.home" XDG_DATA_HOME="$W/pnpm/hors-store.home/data" XDG_CACHE_HOME="$W/pnpm/hors-store.home/cache" \
  PATH="$XP/bin:/usr/bin:/bin" pnpm_config_pm_on_fail=ignore pnpm_config_store_dir="$W/pnpm/hors-store.home/store" LC_ALL=C unshare -rn \
  pnpm sbom --sbom-format cyclonedx --sbom-spec-version 1.6 > "$O/pnpm-16.cdx.json" 2> "$O/pnpm-16.err"); echo "  pnpm : code $?"
XN=$(nix build --impure --no-link --print-out-paths --expr "(import $D/npm.nix { src = \"$W/npm/src\"; }).outils" 2> /dev/null)
(cd "$W/npm/enligne" && env -i HOME="$W/npm/enligne.home" npm_config_cache="$W/npm/enligne.home/cache" PATH="$XN/bin:/usr/bin:/bin" LC_ALL=C unshare -rn \
  node "$W/npm/outil/node_modules/@cyclonedx/cyclonedx-npm/bin/cyclonedx-npm-cli.js" --sv 1.6 --output-format JSON --output-file "$O/npm-16.cdx.json" > "$O/npm-16.err" 2>&1); echo "  npm : code $?"
XC=$(nix build --impure --no-link --print-out-paths --expr "(import $D/outils-restes.nix { src = \"$W/yarn1/src\"; }).cdxgen" 2> /dev/null)
for p in "yarn1 js" "uv python"; do set -- $p
  (cd "$W/$1/$( [ "$1" = yarn1 ] && echo hors || echo cdxgen-hors)" && env -i HOME="$T/home" XDG_CACHE_HOME="$T/home/.cache" PATH="$XC/bin:/usr/bin:/bin" LC_ALL=C.UTF-8 unshare -rn \
    cdxgen -t "$2" --no-install-deps --spec-version 1.6 -o "$O/$1-16.cdx.json" . > "$O/$1-16.err" 2>&1); echo "  cdxgen $1 : code $?"
done
for f in pnpm-16 npm-16 yarn1-16 uv-16; do echo "  $f : specVersion $(jq -r .specVersion "$O/$f.cdx.json" 2> /dev/null) ; $(stats "$O/$f.cdx.json" 2> /dev/null)"; done
echo "  en 1.6, mêmes composants qu'en 1.7 : pnpm $(diff <(purls "$O/pnpm-16.cdx.json") <(purls "$W/pnpm/sorties/hors-store.cdx.json") > /dev/null && echo oui || echo non), npm $(diff <(purls "$O/npm-16.cdx.json") <(purls "$W/npm/sorties/enligne.cdx.json") > /dev/null && echo oui || echo non), yarn1 $(diff <(purls "$O/yarn1-16.cdx.json") <(purls "$W/yarn1/sorties/hors.cdx.json") > /dev/null && echo oui || echo non)"

couples() { jq -r '[.matches[] | "\(.artifact.name | ascii_downcase)@\(.artifact.version) \(.vulnerability.id)"] | unique | .[]' "$1" 2> /dev/null | sort; }
juge() { # nom fichier
  hors sbom:"$2" -o json > "$O/$1.json" 2> "$O/$1.err"; local r=$?
  if jq -e .matches "$O/$1.json" > /dev/null 2>&1; then echo "  $1 : code $r | couples $(couples "$O/$1.json" | wc -l) | paquets touchés $(jq '[.matches[] | "\(.artifact.name)@\(.artifact.version)"] | unique | length' "$O/$1.json")"
  else echo "  $1 : code $r | illisible : $(head -c 160 "$O/$1.err" | tr '\n' ' ')"; fi
}
cmp_h() { # nom-générateur nom-hermeto
  local a b; a=$(couples "$O/$1.json"); b=$(couples "$O/$2.json")
  echo "    sans casse : générateur $(echo -n "$a" | grep -c .) | Hermeto $(echo -n "$b" | grep -c .) | communs $(comm -12 <(echo "$a") <(echo "$b") | grep -c .)"
  comm -23 <(echo "$a") <(echo "$b") | grep . | cut -d' ' -f1 | sort | uniq -c | head -6 | sed 's/^/      seulement générateur : /'
  comm -13 <(echo "$a") <(echo "$b") | grep . | cut -d' ' -f1 | sort | uniq -c | head -8 | sed 's/^/      seulement Hermeto : /'
}
h "jugement des SBOM régénérés en 1.6, comparés à Hermeto (jugements du journal 1)"
juge gen16-pnpm "$O/pnpm-16.cdx.json"; cmp_h gen16-pnpm hermeto-pnpm
juge gen16-npm "$O/npm-16.cdx.json"; cmp_h gen16-npm hermeto-npm
juge gen16-yarn1 "$O/yarn1-16.cdx.json"; cmp_h gen16-yarn1 hermeto-yarn1
juge gen16-uv-cdxgen "$O/uv-16.cdx.json"; cmp_h gen16-uv-cdxgen hermeto-uv
h "pip et Maven, sans casse (jugements du journal 1)"
cmp_h gen-pip hermeto-pip
cmp_h gen-maven hermeto-maven
h "Hermeto yarn 1 : 0 correspondance au journal 1 ; types de ses composants"
jq -r '[.components[] | .type] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$I/yarn_classic/scenarios/yarn_classic_e2e/out/bom.json" | sed 's/^/  /'
jq -r '.components[0:3][] | .purl' "$I/yarn_classic/scenarios/yarn_classic_e2e/out/bom.json" | sed 's/^/  /'
