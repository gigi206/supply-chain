#!/usr/bin/env bash
# Fonctions communes aux six témoins CycloneDX et Nix (30/11/2026). Sourcé par chaque script de témoin.
set -uo pipefail
shopt -s nullglob
export LC_ALL=C
D=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)              # dossier des témoins (dans git)
F=$(cd "$D/.." && pwd)                                         # dossier des fermetures
W=$HOME/.cache/supply-chain-argo-l3/cdx-temoins               # copies de travail et sorties lourdes (hors git)
I=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration
NP=github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888
FAUX=sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=
h() { echo "[$(date -u +%FT%TZ)] $*"; }

assembler() { # famille scénario destination : copie de travail du scénario (corpus.arbre), refaite à chaque appel
  chmod -R u+w "$3" 2> /dev/null; rm -rf "$3"
  python3 -I -c 'import sys, pathlib; sys.path.insert(0, sys.argv[1]); import corpus
corpus.controler(); d = corpus.RACINE / "src/tests/integration" / sys.argv[2] / "scenarios" / sys.argv[3]
corpus.arbre(d, pathlib.Path(sys.argv[4])); print("copie :", sys.argv[4])' "$F" "$1" "$2" "$3"
}

empreinte_obtenue() { # journal d'un nix build en échec : valeur « got: »
  grep -o -E 'got: +sha256-[A-Za-z0-9+/=]+' "$1" | awk '{print $2}' | tail -1
}

normaliser() { # SBOM CycloneDX JSON -> forme comparable (sans numéro de série, horodatage, outils ; tableaux triés)
  jq -S 'del(.serialNumber, .metadata.timestamp, .metadata.tools) | walk(if type == "array" then sort_by(tojson) else . end)' "$1"
}

stats() { # SBOM -> composants, licences, empreintes (composant), empreintes (références), arêtes, directes de la racine
  jq -r '[(.components // [] | length),
          ([.components // [] | .[] | select((.licenses // []) | length > 0)] | length),
          ([.components // [] | .[] | select((.hashes // []) | length > 0)] | length),
          # (corrigé le 30/11 à la relecture de fetchNpmDeps : « add // 0 > 0 » se lisait « add // (0 > 0) », et jq tient 0
          #  pour vrai ; le compte était celui des composants qui ont au moins une référence externe)
          ([.components // [] | .[] | select(([.externalReferences // [] | .[] | (.hashes // []) | length] | add // 0) > 0)] | length),
          ([.dependencies // [] | .[] | (.dependsOn // []) | length] | add // 0),
          (.metadata.component["bom-ref"] as $r | [.dependencies // [] | .[] | select(.ref == $r) | (.dependsOn // []) | length] | add // 0)]
         | "composants \(.[0]) | licences \(.[1]) | empreintes \(.[2]) | empreintes sur références \(.[3]) | arêtes \(.[4]) | directes \(.[5])"' "$1"
}

purls() { # SBOM -> nom@version par PURL, qualificatifs et sous-chemin retirés, trié, sans doublon
  # (cargo, journal 4 : la racine, metadata.component, est comptée ; %2B est lu comme +, Hermeto l'encode, cargo-cyclonedx non)
  # (npm, journal 6 : les composants imbriqués, comme ms@2.1.3 sous send chez cyclonedx-npm, sont comptés)
  jq -r '[.metadata.component, (.components // [])[]] | .. | objects | .purl? // empty' "$@" \
    | sed -E 's/[?#].*$//; s|^pkg:[a-z]+/||; s/%40/@/g; s/%2B/+/g' | sort -u
}

comparer() { # a b chemin_a chemin_b : SBOM normalisés, chemins des copies de travail remplacés par COPIE
  if diff <(normaliser "$1" | sed "s|$3|COPIE|g") <(normaliser "$2" | sed "s|$4|COPIE|g") > /dev/null; then echo "identiques"
  else echo "différents ($(diff <(normaliser "$1" | sed "s|$3|COPIE|g") <(normaliser "$2" | sed "s|$4|COPIE|g") | grep -c '^[<>]') lignes)"; fi
}

ecarts() { # oracle témoin : ensembles de nom@version
  local a b; a=$(mktemp); b=$(mktemp)
  purls "$1" > "$a"; purls "${@:2}" > "$b"
  echo "  Hermeto $(wc -l < "$a") | témoin $(wc -l < "$b") | communs $(comm -12 "$a" "$b" | wc -l)"
  echo "  seulement Hermeto ($(comm -23 "$a" "$b" | wc -l)) : $(comm -23 "$a" "$b" | head -40 | tr '\n' ' ')"
  echo "  seulement témoin ($(comm -13 "$a" "$b" | wc -l)) : $(comm -13 "$a" "$b" | head -40 | tr '\n' ' ')"
  rm -f "$a" "$b"
}
