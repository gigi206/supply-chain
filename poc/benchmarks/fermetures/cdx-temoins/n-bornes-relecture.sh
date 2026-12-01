#!/usr/bin/env bash
# Bornes des cases N (01/12/2026) : relecture des sorties de YQ, NY et UX, en lecture seule, écrite après les journaux
# cdx-temoin-n-yarn-prive-1, n-npm-registre-1 et n-uv2-1, sans prédiction. Relève :
#   YQ : les lignes de l'outil depuis la phase de construction (le filtre du journal cherchait « Fail: », l'outil écrit
#        « Failed to fetch ») ;
#   NY : nom@version distincts avec integrity et algorithmes, resolved distincts, lignes de npm ls sur le verrou caché, et le
#        code de cyclonedx-npm 7.0.1 qui pose la référence de distribution ;
#   UX : les fichiers du cache d'uv (5 dans chaque passage, 0 prédit).
source "$(dirname "$0")/commun.sh"
h "YQ : lignes de l'outil"
sed 's/\x1b\[[0-9;]*m//g' "$W/n-yarn-prive/sorties/yq.log" | grep '^offline> ' | sed -n '/Running phase: buildPhase/,$p' | cut -c1-200 | sed 's/^/  | /'
echo "  « Failed to fetch » : $(grep -c 'Failed to fetch' "$W/n-yarn-prive/sorties/yq.log") ; adresses distinctes : $(grep -o 'Failed to fetch[^:]*: [^ ]*' "$W/n-yarn-prive/sorties/yq.log" | awk '{print $NF}' | sort -u | tr '\n' ' ')"

court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
# (ajouté après le journal cdx-temoin-n-bornes-relecture-1 : l'étalon du verrou, en nom@version distincts, pour le comparer
#  aux nom@version distincts de npm ls)
VL=$W/n-npm-registre/src/package-lock.json
echo "  verrou de NY : entrées $(jq '[.packages | keys[] | select(. != "")] | length' "$VL") ; nom@version distincts avec integrity $(jq '[.packages | to_entries[] | select(.key != "") | select(.value.integrity) | "\(.key | sub(".*node_modules/"; ""))@\(.value.version)"] | unique | length' "$VL")"
for p in /nix/store/v1czyr69ykp9a7azc2njrw3bjkdgqxgx-cdx-temoin-npm-construction-0 \
         /nix/store/53kjj9lsyd2i99qazwzw0qyki389bb9j-cdx-temoin-npm-construction-0 \
         /nix/store/mivjlfqzk2nc6xdmadxmcz3ql3n4h8s8-cdx-temoin-npm-construction-0 \
         /nix/store/xwahqmrlx1bfhapahrygq6b27xzsgm3w-cdx-temoin-npm-construction-0; do
  c=$p/constat
  h "NY : $(basename "$p" | cut -c1-8)…"
  echo "  npm ls : objets avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$c/npm-ls.json") ; nom@version distincts avec integrity $(jq '[.. | objects | select(.integrity) | "\(.name)@\(.version)"] | unique | length' "$c/npm-ls.json") ; resolved distincts $(jq '[.. | objects | select(.resolved) | .resolved] | unique | length' "$c/npm-ls.json")"
  jq -r '[.. | objects | select(.integrity) | {k: "\(.name)@\(.version)", a: (.integrity | sub("-.*"; ""))}] | unique | .[].a' "$c/npm-ls.json" | sort | uniq -c | sed 's/^/    integrity distinctes : /'
  echo "  objets marqués deduped : $(jq '[.. | objects | select(.deduped)] | length' "$c/npm-ls.json" 2> /dev/null)"
  echo "  npm ls, lignes sur le verrou caché (shrinkwrap, hidden, out of date) : $(grep -c -i -E 'shrinkwrap|hidden|out of date' "$c/npm-ls.err")"
  grep -i -E 'shrinkwrap|hidden|out of date' "$c/npm-ls.err" | court | head -3 | cut -c1-200 | sed 's/^/    | /'
done

h "cyclonedx-npm 7.0.1 : référence de distribution"
B=$W/npm/outil/node_modules/@cyclonedx/cyclonedx-npm/dist
echo "  builders.js, l. 355 à 368 :"; sed -n 355,368p "$B/builders.js" | sed 's/^/    /'
echo "  _helpers.js :"; grep -n 'npmResolvedIgnoreMatcher = ' "$B/_helpers.js" | sed 's/^/    /'

h "UX : fichiers du cache d'uv"
for n in ux1 ux2; do
  echo "  $n :"; find "$W/n-uv2/$n.home/uv-cache" -type f 2> /dev/null | sed "s|$W/n-uv2/$n.home/||" | sort | sed 's/^/    /'
done
h "fin"
