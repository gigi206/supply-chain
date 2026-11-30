#!/usr/bin/env bash
# Témoin cargo (CA1 à CA6) : importCargoLock, puis cargo cyclonedx hors réseau sur ces sources, en ligne, et sans elles.
source "$(dirname "$0")/commun.sh"
T=$W/cargo; O=$T/sorties
mkdir -p "$O"
h "début du témoin cargo"
assembler cargo cargo_e2e "$T/src"
E=$D/cargo.nix

h "CA1, passe 1 : empreinte du dépôt git inconnue (fakeHash)"
nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; gitHash = \"$FAUX\"; }).vendor" > "$O/ca1-passe1.log" 2>&1
echo "  code $? ; lignes d'erreur : $(grep -c -i error "$O/ca1-passe1.log")"
GH=$(empreinte_obtenue "$O/ca1-passe1.log"); echo "  empreinte obtenue au premier téléchargement : $GH"
h "CA1, passe 2"
V=$(nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; gitHash = \"$GH\"; }).vendor" 2> "$O/ca1-passe2.log")
echo "  code $? ; vendor : $V"
echo "  crates dans le vendor : $(find -L "$V" -mindepth 1 -maxdepth 1 -type d | wc -l) ; .cargo-checksum.json avec package non nul : $(grep -l -v '"package":null' "$V"/*/.cargo-checksum.json 2> /dev/null | wc -l)"
echo "  config du vendor :"; sed 's/^/    /' "$V/.cargo/config.toml"
X=$(nix build --impure --no-link --print-out-paths --expr "(import $E { src = \"$T/src\"; gitHash = \"$GH\"; }).outils" 2> "$O/outils.log")
echo "  outils : $X ; $("$X/bin/cargo" --version) ; $("$X/bin/cargo-cyclonedx" cyclonedx --version 2>&1 | head -1)"

lancer() { # nom réseau(oui|non) config(oui|non) cible : cargo cyclonedx sur une copie neuve, HOME et CARGO_HOME privés
  # (journal 2 : HOME et CARGO_HOME n'étaient pas effacés entre deux lancements ; journal 3 : ils le sont)
  local c=$T/$1; chmod -R u+w "$c" "$c.home" 2> /dev/null; rm -rf "$c" "$c.home"; cp -r "$T/src" "$c"; mkdir -p "$c.home/cargo"
  # Journal 1 : la config du vendor nomme un dossier relatif (« cargo-vendor-dir »), celui que place le crochet de nixpkgs
  # dans le dossier de construction ; lu depuis CARGO_HOME, il manquait. Journal 2 : le dossier est écrit en absolu.
  [ "$3" = oui ] && sed "s|^directory = \"cargo-vendor-dir\"|directory = \"$V\"|" "$V/.cargo/config.toml" > "$c.home/cargo/config.toml"
  local pre=(); [ "$2" = non ] && pre=(unshare -rn)
  local cible=(); [ -n "${4:-}" ] && cible=(--target "$4")
  (cd "$c" && env -i HOME="$c.home" CARGO_HOME="$c.home/cargo" PATH="$X/bin:/usr/bin:/bin" LC_ALL=C \
     "${pre[@]}" cargo cyclonedx -f json "${cible[@]}" > "$O/$1.log" 2>&1)
  local r=$?
  echo "  $1 : code $r ; SBOM écrits : $(find "$c" -name '*.cdx.json' | wc -l) ; dernière ligne : $(tail -1 "$O/$1.log" | cut -c1-160)"
  mkdir -p "$O/$1.cdx"; find "$c" -name '*.cdx.json' -exec cp {} "$O/$1.cdx/" \;
  return 0
}
h "CA2 : hors réseau, sources de Nix, cible de l'hôte"; lancer hors non oui
h "CA2 bis : hors réseau, sources de Nix, toutes cibles"; lancer hors-all non oui all
h "CA6 : témoin négatif, hors réseau, sans les sources de Nix"; lancer negatif non non
h "CA3 : en ligne, CARGO_HOME vide, cible de l'hôte"; lancer enligne oui non
h "CA3 bis : en ligne, toutes cibles"; lancer enligne-all oui non all

h "CA3 : hors réseau contre en ligne, fichier par fichier (normalisés)"
# (journal 3 : les seuls écarts étaient les chemins des copies de travail, hors/ et enligne/, dans les bom-ref des paquets
#  locaux ; journal 4 : ces chemins sont remplacés par COPIE avant la comparaison, et rien d'autre)
for f in "$O"/hors.cdx/*.cdx.json; do b=$(basename "$f"); echo "  $b : $(comparer "$f" "$O/enligne.cdx/$b" "$T/hors" "$T/enligne")"; done
for f in "$O"/hors-all.cdx/*.cdx.json; do b=$(basename "$f"); echo "  toutes cibles, $b : $(comparer "$f" "$O/enligne-all.cdx/$b" "$T/hors-all" "$T/enligne-all")"; done
echo "  dépendances de développement du Cargo.toml racine : $(sed -n '/^\[dev-dependencies\]/,/^\[/p' "$T/src/Cargo.toml" | grep -E '^[a-z]' | tr '\n' ' ')"
h "CA4, CA5 : contenu de chaque SBOM hors réseau"
for f in "$O"/hors.cdx/*.cdx.json "$O"/hors-all.cdx/*.cdx.json; do echo "  ${f#$O/} : $(stats "$f")"; done
echo "  empreintes des composants : algorithmes $(jq -r '[.components[] | .hashes[]?.alg] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O"/hors-all.cdx/*.cdx.json | sort -u | tr '\n' ' ')"
echo "  licences, formes : $(jq -r '[.components[] | .licenses[]? | keys[0]] | group_by(.) | map("\(.[0]) \(length)") | join(", ")' "$O"/hors-all.cdx/*.cdx.json | sort -u | tr '\n' ' ')"
h "CA4 : union des SBOM contre le SBOM attendu de Hermeto"
echo " cible de l'hôte :"; ecarts "$I/cargo/scenarios/cargo_e2e/out/bom.json" "$O"/hors.cdx/*.cdx.json
echo " toutes cibles :"; ecarts "$I/cargo/scenarios/cargo_e2e/out/bom.json" "$O"/hors-all.cdx/*.cdx.json
echo "  racines des SBOM (metadata.component) : $(jq -r '.metadata.component.purl' "$O"/hors-all.cdx/*.cdx.json | sed 's/?.*//' | tr '\n' ' ')"
h "fin du témoin cargo ; sha256 des SBOM gardés"
(cd "$O" && sha256sum hors.cdx/* hors-all.cdx/* enligne.cdx/* enligne-all.cdx/* negatif.cdx/* 2> /dev/null) | sed 's/^/  /'
