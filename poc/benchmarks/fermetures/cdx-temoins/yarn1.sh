#!/usr/bin/env bash
# Témoin yarn 1 avec cdxgen (CY1 à CY4, CY6) : fetchYarnDeps et node_modules par Nix (yarnConfigHook), puis
# cdxgen -t js --no-install-deps hors réseau, en ligne (mêmes options, puis FETCH_LICENSE), et sans node_modules.
source "$(dirname "$0")/commun.sh"
T=$W/yarn1; O=$T/sorties
mkdir -p "$O"
h "début du témoin yarn 1"
assembler yarn_classic yarn_classic_e2e "$T/src"
E=$D/outils-restes.nix
nb() { nix build -L --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; yarnHash = \"$1\"; }).$2" 2> "$O/$3.log"; }
h "CY1, passe 1 : fetchYarnDeps, empreinte inconnue (fakeHash)"
nb "$FAUX" yarnDeps cy1-passe1 > /dev/null; YH=$(empreinte_obtenue "$O/cy1-passe1.log"); echo "  empreinte obtenue au premier téléchargement : $YH"
grep -i -E 'warn|ignor|error|file:' "$O/cy1-passe1.log" | grep -v 'hash mismatch' | head -6 | cut -c1-220 | sed 's/^/    /'
P=$(nb "$YH" yarnDeps cy1-passe2); echo "  dépendances : $P ; fichiers : $(ls "$P" | wc -l)"
M=$(nb "$YH" yarnModules cy1-modules); echo "  node_modules : code $? ; ${M:-aucune sortie}"
grep -E 'error|ERROR|warning|offline' "$O/cy1-modules.log" | head -6 | cut -c1-220 | sed 's/^/    /'
[ -n "$M" ] && echo "  paquets : $(find -L "$M/node_modules" -mindepth 2 -maxdepth 3 -name package.json 2> /dev/null | wc -l)"
C=$(nb "$YH" cdxgen outil-cdxgen); N=$(nb "$YH" node outil-node)

lancer() { # nom réseau(oui|non) modules(nix|non) licences(non|registre)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  [ "$3" = nix ] && [ -n "$M" ] && { cp -a "$M/node_modules" "$c/"; chmod -R u+w "$c/node_modules"; }
  # (journal 1 : fetchYarnDeps échoue sur l'entrée « ./external-packages/is-buffer-1.1.6.tgz », il n'y a donc pas de
  #  node_modules de Nix, et « hors » a tourné sans node_modules. Journal 2 : « yarn » installe node_modules en ligne,
  #  hors de Nix, par yarn 1 de nixpkgs, sans scripts, pour voir si cdxgen y lit des licences hors réseau.)
  [ "$3" = yarn ] && (cd "$c" && env -i HOME="$c.home" PATH="$N/bin:/usr/bin:/bin" YARN_CACHE_FOLDER="$c.home/yarn-cache" \
    yarn install --frozen-lockfile --ignore-scripts --non-interactive > "$O/$1-install.log" 2>&1; echo "  yarn install : code $? ; $(tail -1 "$O/$1-install.log" | cut -c1-120)")
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  local run=(env -i HOME="$c.home" XDG_CACHE_HOME="$c.home/cache" PATH="$C/bin:$N/bin:/usr/bin:/bin" LC_ALL=C.UTF-8)
  [ "$4" = registre ] && run+=(FETCH_LICENSE=true)
  (cd "$c" && "${run[@]}" "${pre[@]}" cdxgen -t js --no-install-deps -o "$O/$1.cdx.json" "$c" > "$O/$1.log" 2>&1)
  echo "  $1 : code $? ; SBOM : $(jq -e .bomFormat "$O/$1.cdx.json" > /dev/null 2>&1 && echo oui || echo non) ; lignes réseau ou erreur : $(grep -c -i -E 'ENOTFOUND|EAI_AGAIN|fetch failed|ECONNREFUSED|getaddrinfo|network' "$O/$1.log")"
  grep -i -E 'ENOTFOUND|EAI_AGAIN|fetch failed|getaddrinfo|https?://' "$O/$1.log" | sed -E 's|.*(https?://[^/ ]+).*|\1|' | sort | uniq -c | head -5 | sed 's/^/    hôte tenté : /'
}
h "CY2 : hors réseau, node_modules de Nix"; lancer hors non nix non
h "CY4 : hors réseau, sans node_modules"; lancer sans-modules non non non
h "CY3 : en ligne, node_modules de Nix, mêmes options"; lancer enligne oui nix non
h "CY3 bis : en ligne, node_modules de Nix, FETCH_LICENSE"; lancer enligne-licences oui nix registre
h "CY2 bis : node_modules installé en ligne par yarn 1, puis cdxgen hors réseau"; lancer yarn-hors non yarn non

h "comparaisons (horodatages imbriqués retirés)"
n2() { normaliser "$1" | grep -v '"timestamp"' | sed "s|$2|COPIE|g"; }
for p in "hors enligne" "hors sans-modules" "enligne enligne-licences" "yarn-hors hors"; do set -- $p
  if diff <(n2 "$O/$1.cdx.json" "$T/$1") <(n2 "$O/$2.cdx.json" "$T/$2") > /dev/null 2>&1; then echo "  $1 contre $2 : identiques"; else echo "  $1 contre $2 : différents ($(diff <(n2 "$O/$1.cdx.json" "$T/$1") <(n2 "$O/$2.cdx.json" "$T/$2") | grep -c '^[<>]') lignes)"; fi
done
h "contenu"
for f in hors sans-modules enligne enligne-licences yarn-hors; do jq -e .bomFormat "$O/$f.cdx.json" > /dev/null 2>&1 && echo "  $f : $(stats "$O/$f.cdx.json") ; specVersion $(jq -r .specVersion "$O/$f.cdx.json")"; done
h "CY6 : contre le SBOM attendu de Hermeto"
for f in hors yarn-hors; do jq -e .bomFormat "$O/$f.cdx.json" > /dev/null 2>&1 && { echo " $f :"; ecarts "$I/yarn_classic/scenarios/yarn_classic_e2e/out/bom.json" "$O/$f.cdx.json"; }; done
h "fin ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json 2> /dev/null) | sed 's/^/  /'
