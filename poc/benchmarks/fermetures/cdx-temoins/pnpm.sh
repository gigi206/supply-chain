#!/usr/bin/env bash
# Témoin pnpm (PN1 à PN6) : fetchPnpmDeps et node_modules par Nix, puis pnpm sbom (pnpm 11 de nixpkgs) hors réseau,
# en ligne, en mode verrou seul, et sans node_modules.
source "$(dirname "$0")/commun.sh"
T=$W/pnpm; O=$T/sorties
mkdir -p "$O"
h "début du témoin pnpm"
assembler pnpm pnpm_e2e_v11 "$T/src"
E=$D/pnpm.nix
nb() { nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; hash = \"$1\"; }).$2" 2> "$O/$3.log"; }

X=$(nb "$FAUX" outils outils); echo "  outils : $X ; node $("$X/bin/node" --version) ; pnpm $(env -i HOME="$T/v.home" PATH="$X/bin:/usr/bin:/bin" unshare -rn pnpm --version 2>&1 | tail -1)"
h "PN1 : aide de pnpm sbom (hors réseau, HOME vide)"
chmod -R u+w "$T/aide.home" 2> /dev/null; rm -rf "$T/aide.home"; mkdir -p "$T/aide.home"
env -i HOME="$T/aide.home" PATH="$X/bin:/usr/bin:/bin" unshare -rn pnpm sbom --help > "$O/aide.log" 2>&1; echo "  code $?"
sed 's/^/    /' "$O/aide.log" | head -40

h "PN3, passe 1 : empreinte inconnue (fakeHash)"
nb "$FAUX" deps pn3-passe1 > /dev/null; PH=$(empreinte_obtenue "$O/pn3-passe1.log"); echo "  empreinte obtenue au premier téléchargement : $PH"
grep -i -E 'error|warn|packageManager|11\.9\.0|switch' "$O/pn3-passe1.log" | grep -v 'hash mismatch' | head -8 | cut -c1-220 | sed 's/^/    /'
h "PN3, passe 2 : dépendances et node_modules"
P=$(nb "$PH" deps pn3-passe2); echo "  dépendances : $P"
M=$(nb "$PH" modules pn3-modules); echo "  code $? ; node_modules : $M"
tail -4 "$O/pn3-modules.log" | cut -c1-200 | sed 's/^/    /'
echo "  entrées de node_modules : $(ls -A "$M/node_modules" 2> /dev/null | tr '\n' ' ')"

lancer() { # nom réseau(oui|non) modules(nix|installer|non) mode(defaut|verrou) gestionnaire(libre|fige)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home"
  local run=(env -i HOME="$c.home" XDG_DATA_HOME="$c.home/data" XDG_CACHE_HOME="$c.home/cache" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C)
  # (journal 1 : les variables manage_package_manager_versions n'ont pas figé pnpm 11, qui a voulu passer à 11.9.0 :
  #  hors réseau, échec sur registry.npmjs.org/pnpm ; en ligne, « using pnpm v11.9.0 ». Journal 2 : le réglage du crochet
  #  de nixpkgs pour pnpm 11, pnpm_config_pm_on_fail=ignore, lu dans pnpm-config-hook.sh, l. 28 à 30.)
  [ "${5:-libre}" = fige ] && run+=(pnpm_config_pm_on_fail=ignore)
  [ "$3" = nix ] || [ "$3" = nixstore ] && { cp -a "$M/node_modules" "$c/"; chmod -R u+w "$c/node_modules"; }
  # (journal 2 : sur le seul node_modules de Nix, pnpm sbom n'a écrit aucune licence ; il lit le store de pnpm, vide ici.
  #  Journal 3 : « nixstore » extrait aussi le store de la sortie de fetchPnpmDeps, comme le crochet de nixpkgs
  #  (pnpm-config-hook.sh, tar --zstd puis sqlite3 de index.db.sql), avec zstd et sqlite3 déjà présents sur le poste.)
  if [ "$3" = nixstore ]; then
    mkdir -p "$c.home/store"; tar --zstd -xf "$P/pnpm-store.tar.zst" -C "$c.home/store"; chmod -R u+w "$c.home/store"
    [ -f "$c.home/store/v11/index.db.sql" ] && { sqlite3 "$c.home/store/v11/index.db" < "$c.home/store/v11/index.db.sql"; rm "$c.home/store/v11/index.db.sql"; }
    run+=(pnpm_config_store_dir="$c.home/store")
    echo "  store extrait : $(du -sh "$c.home/store" | cut -f1)"
  fi
  [ "$3" = installer ] && (cd "$c" && "${run[@]}" pnpm install --frozen-lockfile --ignore-scripts > "$O/$1-install.log" 2>&1; echo "  pnpm install : code $? ; $(tail -1 "$O/$1-install.log" | cut -c1-150)")
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  local opt=(); [ "$4" = verrou ] && opt=(--lockfile-only)
  (cd "$c" && "${run[@]}" "${pre[@]}" pnpm sbom --sbom-format cyclonedx "${opt[@]}" > "$O/$1.cdx.json" 2> "$O/$1.log")
  echo "  $1 : code $? ; SBOM JSON valide : $(jq -e '.bomFormat' "$O/$1.cdx.json" > /dev/null 2>&1 && echo oui || echo non) ; stderr : $(tail -2 "$O/$1.log" | tr '\n' ' ' | cut -c1-220)"
}
h "PN2 : hors réseau, node_modules de Nix, gestionnaire libre"; lancer hors-libre non nix defaut libre
h "PN4 : hors réseau, node_modules de Nix, gestionnaire figé"; lancer hors non nix defaut fige
h "PN4 bis : hors réseau, node_modules et store de Nix, gestionnaire figé"; lancer hors-store non nixstore defaut fige
h "PN5 : hors réseau, verrou seul, sans node_modules"; lancer verrou-hors non non verrou fige
h "témoin négatif : hors réseau, sans node_modules, mode par défaut"; lancer negatif non non defaut fige
h "PN4 : en ligne, pnpm install puis SBOM"; lancer enligne oui installer defaut fige
h "PN2 : en ligne, gestionnaire libre"; lancer enligne-libre oui installer defaut libre
h "PN5 : en ligne, verrou seul"; lancer verrou-enligne oui non verrou fige

h "comparaisons (chemins des copies de travail remplacés)"
echo "  hors contre en ligne : $(comparer "$O/hors.cdx.json" "$O/enligne.cdx.json" "$T/hors" "$T/enligne")"
echo "  hors avec le store de Nix contre en ligne : $(comparer "$O/hors-store.cdx.json" "$O/enligne.cdx.json" "$T/hors-store" "$T/enligne")"
diff <(normaliser "$O/hors-store.cdx.json" | sed "s|$T/hors-store|COPIE|g") <(normaliser "$O/enligne.cdx.json" | sed "s|$T/enligne|COPIE|g") 2> /dev/null | head -12 | cut -c1-200 | sed 's/^/    /'
echo "  témoin négatif contre verrou seul hors réseau : $(comparer "$O/negatif.cdx.json" "$O/verrou-hors.cdx.json" "$T/negatif" "$T/verrou-hors")"
echo "  verrou seul, hors contre en ligne : $(comparer "$O/verrou-hors.cdx.json" "$O/verrou-enligne.cdx.json" "$T/verrou-hors" "$T/verrou-enligne")"
echo "  en ligne, gestionnaire figé contre libre : $(comparer "$O/enligne.cdx.json" "$O/enligne-libre.cdx.json" "$T/enligne" "$T/enligne-libre")"
echo "  outils nommés : figé $(jq -c '[.metadata.tools.components[]? | "\(.name)@\(.version)"]' "$O/enligne.cdx.json" 2> /dev/null) ; libre $(jq -c '[.metadata.tools.components[]? | "\(.name)@\(.version)"]' "$O/enligne-libre.cdx.json" 2> /dev/null)"
diff <(normaliser "$O/hors.cdx.json" | sed "s|$T/hors|COPIE|g") <(normaliser "$O/enligne.cdx.json" | sed "s|$T/enligne|COPIE|g") 2> /dev/null | head -20 | cut -c1-200 | sed 's/^/    /'
h "contenu"
for f in hors-libre hors hors-store enligne verrou-hors verrou-enligne negatif; do jq -e '.bomFormat' "$O/$f.cdx.json" > /dev/null 2>&1 && echo "  $f : $(stats "$O/$f.cdx.json")"; done
jq -e '.bomFormat' "$O/enligne.cdx.json" > /dev/null 2>&1 && jq -r '.components[] | "    \(.purl) | \([.licenses[]? | .license.id // .license.name // .expression] | join(",")) | \(.scope // "-")"' "$O/enligne.cdx.json"
h "PN6 : contre le SBOM attendu de Hermeto"
for f in hors enligne verrou-hors; do jq -e '.bomFormat' "$O/$f.cdx.json" > /dev/null 2>&1 && { echo " $f :"; ecarts "$I/pnpm/scenarios/pnpm_e2e_v11/out/bom.json" "$O/$f.cdx.json"; }; done
h "fin du témoin pnpm ; sha256 des SBOM gardés"
(cd "$O" && sha256sum ./*.cdx.json) | sed 's/^/  /'
