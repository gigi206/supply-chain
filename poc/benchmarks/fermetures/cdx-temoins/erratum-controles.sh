#!/usr/bin/env bash
# Contrôles de l'erratum des six témoins (relecture du conseiller) : réglage du bac à sable de Nix, compilation de
# l'extension de racc à l'installation de cyclonedx-ruby, et contenu des six SBOM attendus de Hermeto (oracles).
source "$(dirname "$0")/commun.sh"
h "1. bac à sable de Nix (réglage lu, pas mesuré par une construction)"
nix config show 2> /dev/null | grep -E '^(sandbox|sandbox-fallback|sandbox-paths|build-users-group) ' | sed 's/^/  /'
h "2. racc à l'installation de cyclonedx-ruby (témoin bundler, journal 4)"
G=$W/bundler/outil
ls "$G"/extensions/x86_64-linux/3.4.0/ 2> /dev/null | sed 's/^/  extensions : /'
f=$(ls "$G"/extensions/x86_64-linux/3.4.0/racc-1.8.1/gem_make.out 2> /dev/null); echo "  gem_make.out : ${f:-absent}"
[ -n "$f" ] && grep -E '^(gcc|cc|clang|/)|compiling|linking|make' "$f" | head -6 | cut -c1-200 | sed 's/^/    /'
echo "  objets partagés construits : $(find "$G/extensions" "$G/gems/racc-1.8.1" -name '*.so' 2> /dev/null | sed "s|$G/||" | tr '\n' ' ')"
echo "  compilateurs sur le PATH du témoin (\$X/bin, /usr/bin, /bin) : $(ls /usr/bin/gcc /usr/bin/cc /bin/gcc 2> /dev/null | tr '\n' ' ')"
h "3. oracles : les six SBOM attendus de Hermeto"
for s in cargo/scenarios/cargo_e2e npm/scenarios/npm_smoketest_lockfile3 pnpm/scenarios/pnpm_e2e_v11 \
         bundler/scenarios/bundler_e2e_ruby33 pip/scenarios/pip_e2e_wheels maven/scenarios/maven_e2e; do
  b=$I/$s/out/bom.json
  echo "  $s : $(jq '.components|length' "$b") composants, $(jq '[.components[]|select(.licenses)]|length' "$b") avec licence, $(jq '.dependencies // [] | length' "$b") entrées de dépendances ; sha256 $(sha256sum "$b" | cut -c1-16)"
done
