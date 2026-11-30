#!/usr/bin/env bash
# Relectures npm (NR1 à NR3), témoin négatif de fetchNpmDeps (NBN) et relecture des correspondances pnpm de Grype (PG1).
# NR : lecture des SBOM et des copies gardés ; npm ls hors réseau, en lecture seule, avec un HOME neuf.
# NBN : sur une copie neuve, l'integrity d'un paquet du registre est remplacée par celle d'un contenu vide ; fetchNpmDeps puis
# l'installation par le crochet par défaut (makeCacheWritable, comme au journal cdx-temoin-npm-fetch-2).
source "$(dirname "$0")/commun.sh"
A=$W/npm; B=$W/npm-fetch; O=$B/sorties
S1=$A/sorties/enligne.cdx.json; S2=$A/sorties/hors-ignorer.cdx.json; S3=$B/sorties/hors.cdx.json
C1=$A/enligne; C2=$A/hors-ignorer; C3=$B/hors

h "NR1 : références externes, imbriqués compris (npm ci ; importNpmLock ; fetchNpmDeps)"
for f in "$S1" "$S2" "$S3"; do
  echo "  ${f#$W/} : sha256 $(sha256sum < "$f" | cut -c1-16)"
  jq -r '[.components[], (.components[] | .components[]?)] |
    "    composants \(length) | avec référence distribution \([.[] | select([.externalReferences[]? | select(.type == "distribution")] | length > 0)] | length) | distribution avec empreinte \([.[] | select(([.externalReferences[]? | select(.type == "distribution") | (.hashes // []) | length] | add // 0) > 0)] | length) | types de références \([.[] | .externalReferences[]? | .type] | group_by(.) | map("\(.[0]) \(length)") | join(", "))"' "$f"
done
k=$(jq -r '[.components[] | select(([.externalReferences[]? | (.hashes // []) | length] | add // 0) > 0) | .name] | sort | .[0]' "$S1")
echo "  exemple, $k :"
for f in "$S1" "$S2" "$S3"; do echo "    ${f#$W/} : $(jq -c --arg k "$k" '[.components[] | select(.name == $k) | .externalReferences] | .[0]' "$f" | cut -c1-300)"; done

h "NR2 : verrou caché de node_modules dans chaque copie"
for c in "$C1" "$C2" "$C3"; do
  L=$c/node_modules/.package-lock.json
  if [ -f "$L" ]; then
    echo "  ${c#$W/} : paquets $(jq '.packages | length' "$L") | avec integrity $(jq '[.packages[] | select(.integrity)] | length' "$L") | resolved $(jq -r '[.packages[] | .resolved // "aucun" | capture("^(?<p>[a-z+]+:|/nix/store/|aucun)").p // "autre"] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$L")"
    echo "    date du verrou caché $(stat -c %Y "$L") | dossiers de paquets plus récents $(find "$c/node_modules" -mindepth 1 -maxdepth 2 -type d -newer "$L" | wc -l) | dates des dossiers $(find "$c/node_modules" -mindepth 1 -maxdepth 1 -type d -printf '%T@\n' | cut -d. -f1 | sort -u | head -3 | tr '\n' ' ')"
  else echo "  ${c#$W/} : pas de verrou caché"; fi
  echo "    verrou racine : integrity $(jq '[.packages[] | select(.integrity)] | length' "$c/package-lock.json") | resolved $(jq -r '[.packages[] | .resolved // "aucun" | capture("^(?<p>[a-z+]+:|/nix/store/|aucun)").p // "autre"] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$c/package-lock.json")"
done

h "NR3 : npm ls --all --long, hors réseau, dans chaque copie"
X=$(nix build --impure --no-link --print-out-paths --expr "(import $D/npm.nix { src = \"$A/src\"; }).outils" 2> /dev/null)
echo "  npm $("$X/bin/npm" --version)"
for c in "$C1" "$C2" "$C3"; do
  n=$(basename "$(dirname "$c")")-$(basename "$c"); H=$W/npm-relecture/$n.home; rm -rf "$H"; mkdir -p "$H"
  (cd "$c" && env -i HOME="$H" npm_config_cache="$H/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C unshare -rn \
     npm ls --all --long --json > "$H/ls.json" 2> "$H/ls.err"); r=$?
  echo "  ${c#$W/} : code $r | nœuds $(jq '[.. | objects | select(has("version"))] | length' "$H/ls.json") | avec integrity $(jq '[.. | objects | select(.integrity)] | length' "$H/ls.json") | avec resolved $(jq '[.. | objects | select(.resolved)] | length' "$H/ls.json") | resolved $(jq -r '[.. | objects | .resolved? // empty | capture("^(?<p>[a-z+]+:|/nix/store/)").p // "autre"] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$H/ls.json")"
done

h "NBN : témoin négatif de fetchNpmDeps, une integrity du verrou remplacée"
N=$B/negatif; chmod -R u+w "$N" 2> /dev/null; rm -rf "$N"; cp -r "$B/src" "$N"
p=$(jq -r '[.packages | to_entries[] | select((.value.resolved // "") | startswith("https://registry.npmjs.org/")) | select((.value.integrity // "") | startswith("sha512-")) | .key] | sort | .[0]' "$N/package-lock.json")
V=sha512-$(python3 -I -c 'import hashlib, base64; print(base64.b64encode(hashlib.sha512(b"").digest()).decode())')
jq --arg p "$p" --arg v "$V" '.packages[$p].integrity = $v' "$N/package-lock.json" > "$N/verrou.tmp" && mv "$N/verrou.tmp" "$N/package-lock.json"
echo "  paquet $p : integrity d'origine $(jq -r --arg p "$p" '.packages[$p].integrity' "$B/src/package-lock.json") ; remplacée par $V"
echo "  différences de verrou avec la source : $(diff <(jq -S . "$B/src/package-lock.json") <(jq -S . "$N/package-lock.json") | grep -c '^[<>]') lignes"
NH=$(empreinte_obtenue "$O/nb1-passe1.log"); echo "  empreinte globale du verrou d'origine (journal cdx-temoin-npm-fetch-1) : $NH"
nn() { nix build -L --impure --no-link --print-out-paths --expr "(import $D/npm-fetch.nix { src = \"$N\"; npmDepsHash = \"$1\"; cacheEcrivable = true; }).$2" 2> "$O/$3.log"; }
nn "$FAUX" deps nbn-passe1 > /dev/null; NN=$(empreinte_obtenue "$O/nbn-passe1.log")
echo "  passe 1 (fakeHash) : empreinte obtenue $NN ; égale à celle d'origine : $([ "$NN" = "$NH" ] && echo oui || echo non)"
grep -iE 'integrity|mismatch|error' "$O/nbn-passe1.log" | grep -v 'hash mismatch in fixed-output' | head -4 | cut -c1-200 | sed 's/^/    /'
if [ -n "$NN" ]; then
  P=$(nn "$NN" deps nbn-passe2); echo "  passe 2, dépendances : code $? ; ${P:-aucune sortie}"
  M=$(nn "$NN" modules nbn-modules); echo "  installation : code $? ; ${M:-aucune sortie}"
  grep -E 'npm (ERR|error)|EINTEGRITY|integrity|ERROR' "$O/nbn-modules.log" | head -6 | cut -c1-220 | sed 's/^/    /'
fi

h "PG1 : correspondances de Grype sur pnpm (jugements gardés des journaux cdx-temoin-grype 1 et 2)"
for f in hermeto-pnpm gen16-pnpm; do
  echo "  $f : sha256 $(sha256sum < "$W/grype/sorties/$f.json" | cut -c1-16)"
  jq -r '[.matches[] | {n: .artifact.name, v: .artifact.version, p: .artifact.purl, t: ([.matchDetails[].type] | unique | join(",")), s: ([.matchDetails[].searchedBy | keys[]] | unique | join(",")), ns: .vulnerability.namespace}] | group_by(.n) | .[] | "    \(.[0].n)@\(.[0].v) (\(.[0].p)) : \(length) correspondances | types \([.[].t] | unique | join(" ")) | cherché par \([.[].s] | unique | join(" ")) | espaces \([.[].ns] | unique | join(" "))"' "$W/grype/sorties/$f.json"
done
echo "  détail d'une correspondance de Hermeto sur hono :"
jq -c '[.matches[] | select(.artifact.name | test("hono"))] | .[0] | {artifact: .artifact.name, purl: .artifact.purl, cpes: .artifact.cpes, vuln: .vulnerability.id, detail: [.matchDetails[] | {type, matcher, searchedBy, found}]}' "$W/grype/sorties/hermeto-pnpm.json" | cut -c1-900 | sed 's/^/    /'
