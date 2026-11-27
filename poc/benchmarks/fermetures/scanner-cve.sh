#!/usr/bin/env bash
# Fermetures, évaluation (branche claude/argo-l3, 27/11/2026) : ce dont le scanner en service (07a) a besoin pour remonter une
# CVE, mesuré sur l'hôte (accord du propriétaire « Oui, lance la mesure »). Rien dans le cluster ni sur la principale, aucune
# écriture dans Zot (lecture anonyme de la base seulement), aucune installation : syft 1.38.0 et grype 0.104.1 de mise, comparés
# aux archives épinglées par plateforme.sh (07a) ; scan-outil construit depuis les sources de la principale (bibliothèque standard).
# Grype tourne sous unshare -rn avec les seules variables que pose scanner.sh (mode analyser) et un HOME et un XDG vides.
#   preparer  dossier de travail neuf ; archives et binaires comparés ; scan-outil construit ; base vulndb/grype du jour tirée en
#             anonyme, vérifiée (digest de la couche, empreinte annoncée), importée, archive effacée
#   choisir   lecture seule de la base importée : produits candidats (grype db search) ; formes réelles de Syft (stdlib et chi
#             d'un binaire Go du banc de la 07d) et de Hermeto (composant generic de generic_e2e)
#   passage   les cas (prédictions commitées avant) : chaque SBOM jugé tel quel puis par scan-outil fusion ; ingestion relevée
#   effacer   dossier de travail effacé (base comprise)
# Usage (dossier fermetures) : bash scanner-cve.sh preparer|choisir|passage|effacer   (journal : journal.sh du brouillon)
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
M=claude/focused-fermi-ul5y20
A=poc/bricks/07a-sbom-grype
W=$HOME/.cache/supply-chain-argo-l3/scanner-cve
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
TGZ=$HOME/.cache/supply-chain-poc/07a/telechargements
REG_HOTE=192.168.161.13:5000
BASE=vulndb/grype:2026-11-27
BASE_MANIFESTE=sha256:9026f342dd74829fc7a3127a56b1f71ac54b119d27e0f8458c6c77d079491b67   # relevé du 27/11, 11:40:42Z
GO_TEMOIN=$HOME/.cache/supply-chain-poc/07d/banc-pod/temoin/x/usr/bin/sample-app   # go1.24.4 (07d, scan-hote : témoin f66bbeb2)
HERMETO_GENERIC=$HOME/.cache/supply-chain-argo-l3/hermeto/src/tests/integration/generic/scenarios/generic_e2e/out/bom.json
GRYPE=$(mise which grype 2> /dev/null); SYFT=$(mise which syft 2> /dev/null); GO=$(mise which go 2> /dev/null)
[ -x "$GRYPE" ] && [ -x "$SYFT" ] && [ -x "$GO" ] || { echo "ARRÊT : grype, syft ou go introuvable par mise which" >&2; exit 1; }

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
empreinte() { sha256sum | cut -d' ' -f1; }
z() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA crane "$@" < /dev/null; }
hors() { # outil args… : sous unshare -rn, environnement de scanner.sh (analyser) seulement, HOME et XDG vides
  local o=$1; shift
  unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/home" XDG_CONFIG_HOME="$W/home/.config" XDG_CACHE_HOME="$W/home/.cache" \
    XDG_DATA_HOME="$W/home/.local/share" GRYPE_DB_CACHE_DIR="$W/dbcache" GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false \
    GRYPE_CHECK_FOR_APP_UPDATE=false SYFT_CHECK_FOR_APP_UPDATE=false "$o" "$@" < /dev/null
}

preparer() {
  [ ! -e "$W" ] || arret "dossier de travail déjà présent : $W"
  mkdir -p "$W/anonyme" "$W/home" "$W/archives" "$W/outil"
  echo "## archives épinglées (plateforme.sh de la principale) et binaires de mise"
  local gs ss
  gs=$(git show "$M:$A/plateforme.sh" < /dev/null | sed -n 's/^GRYPE_TGZ_SHA=\([0-9a-f]*\).*/\1/p')
  ss=$(git show "$M:$A/plateforme.sh" < /dev/null | sed -n 's/^SYFT_TGZ_SHA=\([0-9a-f]*\).*/\1/p')
  attendu "archive grype 0.104.1 = GRYPE_TGZ_SHA" "$(empreinte < "$TGZ/grype_0.104.1_linux_amd64.tar.gz")" "$gs"
  attendu "archive syft 1.38.0 = SYFT_TGZ_SHA" "$(empreinte < "$TGZ/syft_1.38.0_linux_amd64.tar.gz")" "$ss"
  tar -xzf "$TGZ/grype_0.104.1_linux_amd64.tar.gz" -C "$W/archives" grype
  tar -xzf "$TGZ/syft_1.38.0_linux_amd64.tar.gz" -C "$W/archives" syft
  attendu "binaire grype de mise = binaire de l'archive épinglée" "$(empreinte < "$GRYPE")" "$(empreinte < "$W/archives/grype")"
  attendu "binaire syft de mise = binaire de l'archive épinglée" "$(empreinte < "$SYFT")" "$(empreinte < "$W/archives/syft")"
  echo "     grype : $(hors "$GRYPE" version 2>&1 | grep -E '^(Version|Syft Version|SupportedDbSchema):' | tr -s ' ' | paste -sd';' -)"
  echo "     syft : $(hors "$SYFT" version 2>&1 | grep -E '^Version:' | tr -s ' ')"
  rm -rf "$W/archives"
  echo "## scan-outil, construit depuis la principale ($(git log -1 --format=%h "$M" -- ":/$A/outil" < /dev/null))"
  git show "$M:$A/outil/main.go" > "$W/outil/main.go" < /dev/null
  git show "$M:$A/outil/go.mod" > "$W/outil/go.mod" < /dev/null
  (cd "$W/outil" && unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/home" GOTOOLCHAIN=local GOFLAGS=-mod=mod GOPROXY=off CGO_ENABLED=0 \
    GOCACHE="$W/home/gocache" GOPATH="$W/home/gopath" "$GO" build -trimpath -o scan-outil . < /dev/null) > "$W/outil/build.out" 2>&1
  attendu "scan-outil construit (code, binaire présent)" "$? $([ -x "$W/outil/scan-outil" ] && echo présent)" "0 présent"
  echo "     go : $("$GO" version | cut -d' ' -f3) ; scan-outil sha256 $(empreinte < "$W/outil/scan-outil" | cut -c1-16)"
  echo "## base $BASE (lecture anonyme)"
  attendu "digest du manifeste (relevé du 27/11)" "$(z digest "$REG_HOTE/$BASE")" "$BASE_MANIFESTE"
  z manifest "$REG_HOTE/$BASE@$BASE_MANIFESTE" > "$W/base.manifeste"
  local c e
  c=$(jq -r '.layers[] | select(.mediaType == "application/vnd.anchore.grype.db.v6+zstd") | .digest' "$W/base.manifeste")
  e=$(jq -r '.annotations["dev.anchore.grype.db.checksum"]' "$W/base.manifeste")
  z blob "$REG_HOTE/${BASE%:*}@$c" > "$W/db.tar.zst"
  attendu "couche : sha256 = digest du manifeste = empreinte annoncée" "sha256:$(empreinte < "$W/db.tar.zst")" "$c"
  attendu "empreinte annoncée (dev.anchore.grype.db.checksum) = couche" "$e" "$c"
  echo "     couche $(wc -c < "$W/db.tar.zst") octets"
  local t; t=$(date +%s)
  hors "$GRYPE" db import "$W/db.tar.zst" > "$W/import.out" 2>&1
  attendu "import (code)" "$?" 0
  echo "     import : $(( $(date +%s) - t )) s ; $(du -sm "$W/dbcache" | cut -f1) Mo"
  hors "$GRYPE" db status 2>&1 | grep -E '^(Built|Schema|Checksum|Status)' | sed 's/^/     /'
  rm -f "$W/db.tar.zst" "$W/import.out"
}

recherche() { # libellé args de grype db search… : vulnérabilités et paquets touchés, en JSON, résumés
  echo "### $1"; shift
  hors "$GRYPE" db search "$@" -o json > "$W/recherche.json" 2> "$W/recherche.err"
  echo "     code $? ; entrées $(jq 'length' "$W/recherche.json" 2> /dev/null || echo illisible)"
  jq -r '.[0:12][]? | "     \(.vulnerability.id // .id // "-") | \(.package.name // "-") | \(.package.ecosystem // "-") | \(.vulnerability.severity // "-") | \(.affected_packages // .affected // [] | tostring | .[0:150])"' "$W/recherche.json" 2> /dev/null
  head -c 300 "$W/recherche.err"
}

choisir() {
  [ -d "$W/dbcache" ] || arret "base non importée : preparer d'abord"
  echo "## base importée"
  hors "$GRYPE" db status 2>&1 | grep -E '^(Built|Schema|Status)' | sed 's/^/     /'
  echo "## forme du JSON de grype db search (une entrée)"
  hors "$GRYPE" db search --pkg pkg:npm/lodash -o json 2> /dev/null | jq -c '.[0] | paths(scalars) | map(tostring) | join(".")' | head -40 | sed 's/^/     /'
  echo "## candidats"
  recherche "npm lodash (PURL)" --pkg pkg:npm/lodash
  recherche "zlib (CPE)" --pkg 'cpe:2.3:a:zlib:zlib:*:*:*:*:*:*:*:*'
  recherche "curl, Debian 12" --pkg curl --distro debian:12
  recherche "curl, Debian (écosystème deb)" --ecosystem deb --pkg curl
  recherche "Go stdlib (PURL)" --pkg pkg:golang/stdlib
  echo "## formes réelles de Syft : binaire Go du banc de la 07d ($(empreinte < "$GO_TEMOIN" | cut -c1-16))"
  hors "$SYFT" scan "file:$GO_TEMOIN" -o cyclonedx-json="$W/syft-temoin.json" -q
  echo "     code $? ; composants $(jq '.components | length' "$W/syft-temoin.json")"
  jq -c '.components[] | select(.name == "stdlib" or (.name | test("go-chi/chi"))) | {name, version, purl, type, cpe: (.cpe // null), cpes: ([.properties[]? | select(.name | test("cpe")) | .value] | length)}' "$W/syft-temoin.json" | sed 's/^/     /'
  echo "## forme réelle de Hermeto : composant generic (generic_e2e, $(empreinte < "$HERMETO_GENERIC" | cut -c1-16))"
  jq -c '.components[] | select(.purl | startswith("pkg:generic"))' "$HERMETO_GENERIC" | sed 's/^/     /'
}

plages_de() { # libellé args de grype db search… : « identifiant | espace de noms | paquet ou CPE | contrainte | correction », triées
  echo "### $1"; shift
  hors "$GRYPE" db search "$@" -o json 2> /dev/null > "$W/plages.json"
  jq -r '.[] | .vulnerability.id as $v | .packages[]? as $p | ($p.detail.ranges // [{}])[] |
    "     \($v) | \($p.namespace // "-") | \($p.package.name // "-")\(if $p.cpes then " " + ($p.cpes | tostring | .[0:80]) else "" end) | \(.version.constraint // "-") | \(.fix.version // "-") \(.fix.state // "")"' \
    "$W/plages.json" | sort -u | head -"${LIGNES:-40}"
  echo "     entrées $(jq 'length' "$W/plages.json") ; clés d'un paquet : $(jq -r '[.[0].packages[0] | keys[]] | join(",")' "$W/plages.json")"
}

plages() {
  [ -d "$W/dbcache" ] || arret "base non importée : preparer d'abord"
  plages_de "lodash (npm)" --pkg pkg:npm/lodash
  plages_de "zlib (CPE)" --pkg 'cpe:2.3:a:zlib:zlib:*:*:*:*:*:*:*:*'
  plages_de "zlib (nom)" --pkg zlib
  LIGNES=60 plages_de "curl, Debian 12" --pkg curl --distro debian:12
  LIGNES=30 plages_de "stdlib de Go, GO-2026-*" --pkg pkg:golang/stdlib --modified-after 2026-06-01
  plages_de "chi v5" --pkg pkg:golang/github.com/go-chi/chi/v5
}

IMAGE_ESSAI=builds/essai-scanner@sha256:0000000000000000000000000000000000000000000000000000000000000000   # nom seul (metadata)
NUL64=0000000000000000000000000000000000000000000000000000000000000000   # empreinte de remplacement (Grype ne la lit pas)
ZLIB_URL=https://zlib.net/fossils/zlib-1.2.11.tar.gz
LODASH_URL=https://registry.npmjs.org/lodash/-/lodash-4.17.20.tgz
CHI5="GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3 GHSA-mqqf-5wvp-8fh8 GO-2026-5775 GO-2026-5777"   # VEX du deb 734e2abd (07d)
ZLIB2="CVE-2018-25032 CVE-2022-37434"   # plages nvd:cpe de zlib qui contiennent 1.2.11 (scanner-cve-plages-1)
LODASH4="GHSA-29mw-wpgm-hmr9 GHSA-35jh-r3h4-6jhm GHSA-r5fr-rjxr-66jc GHSA-xxjr-mmjv-4gpg"   # plages npm qui contiennent 4.17.20
LODASH_CPE="CVE-2020-28500 CVE-2021-23337 CVE-2025-13465 CVE-2026-4800"   # plages nvd:cpe de lodash qui contiennent 4.17.20 (plages-2)

gabarit() { # composant (JSON) : SBOM CycloneDX 1.6 de la forme de scan-outil fusion, un seul composant
  jq -n --argjson c "$1" --arg i "$IMAGE_ESSAI" '($i | capture("^(?:[^/]+/)*(?<n>[^/@:]+)@(?<d>sha256:[0-9a-f]{64})$")) as $m
    | ("pkg:oci/" + $m.n + "@" + $m.d) as $p
    | {bomFormat: "CycloneDX", specVersion: "1.6", version: 1,
       metadata: {tools: {components: [{type: "application", name: "sbom_merge"}]},
                  component: {type: "container", name: $m.n, version: $m.d, "bom-ref": $p, purl: $p}},
       components: [$c]}'
}

ingere() { # SBOM : ce que le décodeur de Syft 1.38.0 lit (syft convert) : « n artefact(s) ; nom|version|type|purl|CPE »
  hors "$SYFT" convert "$1" -o syft-json 2> /dev/null | jq -r '"\(.artifacts | length) artefact(s)" + ([.artifacts[] | " ; \(.name)|\(.version)|\(.type)|\(.purl)|\(.cpes | length) CPE"] | join(""))'
}

juge() { # SBOM [options de grype] : identifiants trouvés, triés (vide : aucun) ; détail des correspondances dans $W/derniere.json
  hors "$GRYPE" "sbom:$1" "${@:2}" -o json -q > "$W/derniere.json" 2> "$W/derniere.err"
  jq -r '[.matches[].vulnerability.id] | unique | join(" ")' "$W/derniere.json"
}

espaces() { jq -r '[.matches[] | "\(.vulnerability.namespace)/\(.matchDetails[0].type)"] | unique | join(",")' "$W/derniere.json"; }

cas() { # id libellé composant attendu-tel-quel attendu-par-fusion [options de grype…] : jugé tel quel puis par la fusion
  local id=$1 lib=$2 c=$3 a1=$4 a2=$5 r; shift 5
  echo "## $id : $lib${*:+ (grype $*)}"
  gabarit "$c" > "$W/cas/$id.json"
  (cd "$W/cas" && "$W/outil/scan-outil" fusion "$id.json" vide.json essai vide "$IMAGE_ESSAI" > "$id-fusion.json" 2> "$id-fusion.err")
  echo "     ingéré tel quel : $(ingere "$W/cas/$id.json")"
  echo "     ingéré après fusion : $(ingere "$W/cas/$id-fusion.json")"
  r=$(juge "$W/cas/$id.json" "$@"); echo "     espaces et types (tel quel) : $(espaces)"
  attendu "$id tel quel" "${r:-aucun}" "$a1"
  r=$(juge "$W/cas/$id-fusion.json" "$@"); echo "     espaces et types (fusion) : $(espaces)"
  attendu "$id par la fusion" "${r:-aucun}" "$a2"
}

passage() {
  [ -d "$W/dbcache" ] && [ -x "$W/outil/scan-outil" ] && [ -s "$W/syft-temoin.json" ] || arret "preparer puis choisir d'abord"
  rm -rf "$W/cas"; mkdir -p "$W/cas"; echo '{"components": []}' > "$W/cas/vide.json"
  hors "$GRYPE" db status 2>&1 | grep -E '^(Built|Status)' | sed 's/^/     /'
  local chi stdlib g1 g2 g3 g4 l1 l2 d1 d2 r1 r2 n1 n2
  chi=$(jq -c '.components[] | select(.name == "github.com/go-chi/chi/v5")' "$W/syft-temoin.json")
  stdlib=$(jq -c '.components[] | select(.name == "stdlib")' "$W/syft-temoin.json")
  g1=$(jq -nc --arg p "pkg:generic/zlib-1.2.11.tar.gz?checksum=sha256:$NUL64&download_url=$ZLIB_URL" --arg u "$ZLIB_URL" \
    '{"bom-ref": $p, externalReferences: [{type: "distribution", url: $u}], name: "zlib-1.2.11.tar.gz",
      properties: [{name: "hermeto:found_by", value: "hermeto"}], purl: $p, type: "file"}')   # forme de generic_e2e (Hermeto 0.64.0)
  g2=$(jq -c --arg p "pkg:generic/zlib@1.2.11?checksum=sha256:$NUL64&download_url=$ZLIB_URL" '.name = "zlib" | .version = "1.2.11" | .purl = $p | .["bom-ref"] = $p' <<< "$g1")
  g3=$(jq -c '.cpe = "cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*"' <<< "$g2")
  g4=$(jq -c '.purl = "pkg:github/madler/zlib@v1.2.11" | .["bom-ref"] = .purl | .version = "v1.2.11"' <<< "$g2")
  l1=$(jq -nc --arg p "pkg:generic/lodash@4.17.20?checksum=sha256:$NUL64&download_url=$LODASH_URL" --arg u "$LODASH_URL" \
    '{"bom-ref": $p, externalReferences: [{type: "distribution", url: $u}], name: "lodash", version: "4.17.20",
      properties: [{name: "hermeto:found_by", value: "hermeto"}], purl: $p, type: "file"}')
  l2=$(jq -c '.purl = "pkg:npm/lodash@4.17.20" | .["bom-ref"] = .purl | .type = "library"' <<< "$l1")
  d1='{"type": "library", "name": "curl", "version": "7.88.1-10", "purl": "pkg:deb/debian/curl@7.88.1-10?arch=amd64", "bom-ref": "pkg:deb/debian/curl@7.88.1-10?arch=amd64"}'
  d2=$(jq -c '.purl = "pkg:deb/debian/curl@7.88.1-10?arch=amd64&distro=debian-12" | .["bom-ref"] = .purl' <<< "$d1")
  cas T1 "témoin : chi v5.2.3, forme de Syft" "$chi" "$CHI5" "$CHI5"
  cas G1 "zlib, forme de Hermeto (sans version)" "$g1" aucun aucun
  cas G1a "zlib, forme de Hermeto" "$g1" aucun aucun --add-cpes-if-none
  cas G2 "zlib, pkg:generic avec version" "$g2" aucun aucun
  cas G2a "zlib, pkg:generic avec version" "$g2" "$ZLIB2" "$ZLIB2" --add-cpes-if-none
  cas G3 "zlib, pkg:generic avec version et CPE" "$g3" "$ZLIB2" aucun
  cas G4 "zlib, PURL typé pkg:github" "$g4" aucun aucun
  cas L1 "lodash, pkg:generic avec version" "$l1" aucun aucun
  cas L2 "lodash, PURL typé pkg:npm" "$l2" "$LODASH4" "$LODASH4"
  cas D1 "curl de Debian 12, PURL de Syft sans distro" "$d1" aucun aucun
  echo "## D2 : curl, distro=debian-12 dans le PURL ; D3 : sans distro, option --distro debian:12"
  gabarit "$d2" > "$W/cas/D2.json"; gabarit "$d1" > "$W/cas/D3.json"
  for x in D2 D3; do (cd "$W/cas" && "$W/outil/scan-outil" fusion "$x.json" vide.json essai vide "$IMAGE_ESSAI" > "$x-fusion.json"); done
  echo "     D2 ingéré : $(ingere "$W/cas/D2.json") ; après fusion : $(ingere "$W/cas/D2-fusion.json")"
  r1=$(juge "$W/cas/D2.json"); n1=$(espaces); r2=$(juge "$W/cas/D2-fusion.json")
  attendu "D2 : trouvées (> 0), espaces de noms, tel quel = par la fusion" "$([ -n "$r1" ] && echo oui) $n1 $([ "$r1" = "$r2" ] && echo égales)" "oui debian:distro:debian:12/exact-direct-match égales"
  echo "     D2 : $(wc -w <<< "$r1") identifiants"
  r2=$(juge "$W/cas/D3.json" --distro debian:12); n2=$(juge "$W/cas/D3-fusion.json" --distro debian:12)
  attendu "D3 (--distro) = D2, tel quel et par la fusion" "$([ "$r2" = "$r1" ] && echo égal) $([ "$n2" = "$r1" ] && echo égal)" "égal égal"
  echo "## S1 : stdlib go1.24.4, forme de Syft (avec CPE), tel quel puis par la fusion"
  gabarit "$stdlib" > "$W/cas/S1.json"
  (cd "$W/cas" && "$W/outil/scan-outil" fusion S1.json vide.json essai vide "$IMAGE_ESSAI" > S1-fusion.json)
  echo "     ingéré tel quel : $(ingere "$W/cas/S1.json")"
  echo "     ingéré après fusion : $(ingere "$W/cas/S1-fusion.json")"
  r1=$(juge "$W/cas/S1.json"); jq -r '[.matches[] | select(.matchDetails | map(.type) | index("cpe-match")) | .vulnerability.id] | unique | join(" ")' "$W/derniere.json" > "$W/cas/S1-cpe.txt"
  echo "     tel quel : $(wc -w <<< "$r1") identifiants, $(espaces)"
  r2=$(juge "$W/cas/S1-fusion.json"); echo "     fusion : $(wc -w <<< "$r2") identifiants, $(espaces)"
  attendu "S1 : fusion strictement incluse dans tel quel" "$(comm -13 <(tr ' ' '\n' <<< "$r1" | sort) <(tr ' ' '\n' <<< "$r2" | sort) | grep -c .) $([ "$(wc -w <<< "$r2")" -lt "$(wc -w <<< "$r1")" ] && echo moins)" "0 moins"
  attendu "S1 : identifiants perdus par la fusion = identifiants trouvés par CPE seulement" "$(comm -23 <(tr ' ' '\n' <<< "$r1" | sort) <(tr ' ' '\n' <<< "$r2" | sort) | paste -sd' ' -)" "$(comm -23 <(tr ' ' '\n' < "$W/cas/S1-cpe.txt" | sort) <(tr ' ' '\n' <<< "$r2" | sort) | paste -sd' ' -)"
  echo "     perdus par la fusion : $(comm -23 <(tr ' ' '\n' <<< "$r1" | sort) <(tr ' ' '\n' <<< "$r2" | sort) | paste -sd' ' - | cut -c1-300)"
}

passage2() { # additif après le passage 1 : les composants de type « file » ne sont pas ingérés ; mêmes cas en type « library »
  [ -d "$W/dbcache" ] && [ -x "$W/outil/scan-outil" ] || arret "preparer d'abord"
  mkdir -p "$W/cas"; echo '{"components": []}' > "$W/cas/vide.json"
  local g1 g2 g3 g4 l1
  g1=$(jq -nc --arg p "pkg:generic/zlib-1.2.11.tar.gz?checksum=sha256:$NUL64&download_url=$ZLIB_URL" --arg u "$ZLIB_URL" \
    '{"bom-ref": $p, externalReferences: [{type: "distribution", url: $u}], name: "zlib-1.2.11.tar.gz",
      properties: [{name: "hermeto:found_by", value: "hermeto"}], purl: $p, type: "library"}')   # G1, seul le type change
  g2=$(jq -c --arg p "pkg:generic/zlib@1.2.11?checksum=sha256:$NUL64&download_url=$ZLIB_URL" '.name = "zlib" | .version = "1.2.11" | .purl = $p | .["bom-ref"] = $p' <<< "$g1")
  g3=$(jq -c '.cpe = "cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*"' <<< "$g2")
  g4=$(jq -c '.purl = "pkg:github/madler/zlib@v1.2.11" | .["bom-ref"] = .purl | .version = "v1.2.11"' <<< "$g2")
  l1=$(jq -nc --arg p "pkg:generic/lodash@4.17.20?checksum=sha256:$NUL64&download_url=$LODASH_URL" --arg u "$LODASH_URL" \
    '{"bom-ref": $p, externalReferences: [{type: "distribution", url: $u}], name: "lodash", version: "4.17.20",
      properties: [{name: "hermeto:found_by", value: "hermeto"}], purl: $p, type: "library"}')
  cas G1L "zlib, forme de Hermeto, type library" "$g1" aucun aucun
  cas G1La "zlib, forme de Hermeto, type library" "$g1" aucun aucun --add-cpes-if-none
  cas G2L "zlib, pkg:generic avec version, type library" "$g2" aucun aucun
  cas G2La "zlib, pkg:generic avec version, type library" "$g2" "$ZLIB2" "$ZLIB2" --add-cpes-if-none
  cas G3L "zlib, pkg:generic avec version et CPE, type library" "$g3" "$ZLIB2" aucun
  cas G4L "zlib, PURL typé pkg:github, type library" "$g4" aucun aucun
  cas L1L "lodash, pkg:generic avec version, type library" "$l1" aucun aucun
  cas L1La "lodash, pkg:generic avec version, type library" "$l1" "$LODASH_CPE" "$LODASH_CPE" --add-cpes-if-none
}

ids_et_alias() { # fichier grype.json : « identifiant » et ses alias (relatedVulnerabilities), un par ligne, triés
  jq -r '.matches[] | .vulnerability.id, (.relatedVulnerabilities[]?.id)' "$1" | sort -u
}

passage3() { # relecture du conseiller après le passage 2 : pertes de la fusion dédoublonnées par alias, deb à nom source différent
  # (libcurl4 de curl, upstream=), --add-cpes-if-none après la fusion sur stdlib et chi
  [ -d "$W/dbcache" ] && [ -x "$W/outil/scan-outil" ] || arret "preparer d'abord"
  rm -rf "$W/cas"; mkdir -p "$W/cas"; echo '{"components": []}' > "$W/cas/vide.json"
  hors "$GRYPE" db status 2>&1 | grep -E '^(Built|Status)' | sed 's/^/     /'
  [ -s "$W/syft-temoin.json" ] || hors "$SYFT" scan "file:$GO_TEMOIN" -o cyclonedx-json="$W/syft-temoin.json" -q
  local chi stdlib d2 lc lu r1 r2 r3 k p
  chi=$(jq -c '.components[] | select(.name == "github.com/go-chi/chi/v5")' "$W/syft-temoin.json")
  stdlib=$(jq -c '.components[] | select(.name == "stdlib")' "$W/syft-temoin.json")
  echo "## S1 : stdlib go1.24.4 ; pertes de la fusion dédoublonnées par les alias des correspondances gardées"
  gabarit "$stdlib" > "$W/cas/S1.json"
  (cd "$W/cas" && "$W/outil/scan-outil" fusion S1.json vide.json essai vide "$IMAGE_ESSAI" > S1-fusion.json)
  r1=$(juge "$W/cas/S1.json"); cp "$W/derniere.json" "$W/cas/S1-grype.json"
  r2=$(juge "$W/cas/S1-fusion.json"); cp "$W/derniere.json" "$W/cas/S1-fusion-grype.json"
  attendu "S1 : identifiants tel quel, par la fusion" "$(wc -w <<< "$r1") $(wc -w <<< "$r2")" "145 62"
  echo "     gardés par la fusion : $r2"
  ids_et_alias "$W/cas/S1-fusion-grype.json" > "$W/cas/gardes-et-alias"
  comm -23 <(tr ' ' '\n' <<< "$r1" | sort) <(tr ' ' '\n' <<< "$r2" | sort) > "$W/cas/perdus"
  comm -23 "$W/cas/perdus" "$W/cas/gardes-et-alias" > "$W/cas/perdus-reels"
  echo "     identifiants perdus : $(grep -c . "$W/cas/perdus") ; dont alias d'une correspondance gardée : $(comm -12 "$W/cas/perdus" "$W/cas/gardes-et-alias" | grep -c .) ; perdus sans alias gardé : $(grep -c . "$W/cas/perdus-reels")"
  echo "     perdus sans alias gardé : $(paste -sd' ' "$W/cas/perdus-reels" | cut -c1-900)"
  attendu "S1 : perdus sans alias gardé, tous trouvés par CPE seulement (nvd:cpe)" "$(jq -r '[.matches[] | select(.matchDetails | map(.type) | index("cpe-match")) | .vulnerability.id] | unique | .[]' "$W/cas/S1-grype.json" | comm -13 - "$W/cas/perdus-reels" | grep -c .)" 0
  echo "## S1a, T1a : --add-cpes-if-none après la fusion"
  r3=$(juge "$W/cas/S1-fusion.json" --add-cpes-if-none); echo "     S1a : $(wc -w <<< "$r3") identifiants, $(espaces)"
  attendu "S1a : fusion + --add-cpes-if-none = tel quel" "$([ "$r3" = "$r1" ] && echo égal || echo "différent : $(wc -w <<< "$r3")")" égal
  gabarit "$chi" > "$W/cas/T1.json"
  (cd "$W/cas" && "$W/outil/scan-outil" fusion T1.json vide.json essai vide "$IMAGE_ESSAI" > T1-fusion.json)
  r1=$(juge "$W/cas/T1.json"); r3=$(juge "$W/cas/T1-fusion.json" --add-cpes-if-none)
  attendu "T1a : fusion + --add-cpes-if-none = tel quel (les 5)" "$r3" "$r1"
  echo "## D4, D5 : libcurl4 (paquet source curl), distro=debian-12, sans puis avec upstream=curl ; référence D2 (curl)"
  d2='{"type": "library", "name": "curl", "version": "7.88.1-10", "purl": "pkg:deb/debian/curl@7.88.1-10?arch=amd64&distro=debian-12"}'
  lc='{"type": "library", "name": "libcurl4", "version": "7.88.1-10", "purl": "pkg:deb/debian/libcurl4@7.88.1-10?arch=amd64&distro=debian-12"}'
  lu='{"type": "library", "name": "libcurl4", "version": "7.88.1-10", "purl": "pkg:deb/debian/libcurl4@7.88.1-10?arch=amd64&distro=debian-12&upstream=curl"}'
  for x in D2:"$d2" D4:"$lc" D5:"$lu"; do
    k=${x%%:*}; gabarit "${x#*:}" > "$W/cas/$k.json"
    (cd "$W/cas" && "$W/outil/scan-outil" fusion "$k.json" vide.json essai vide "$IMAGE_ESSAI" > "$k-fusion.json")
    echo "     $k ingéré : $(ingere "$W/cas/$k.json") ; après fusion : $(ingere "$W/cas/$k-fusion.json")"
  done
  r1=$(juge "$W/cas/D2.json"); echo "     D2 : $(wc -w <<< "$r1") identifiants, $(espaces)"
  r2=$(juge "$W/cas/D4.json"); p=$(juge "$W/cas/D4-fusion.json")
  attendu "D4 libcurl4 sans upstream : tel quel, par la fusion" "${r2:-aucun} | ${p:-aucun}" "aucun | aucun"
  r3=$(juge "$W/cas/D5.json"); k=$(espaces); p=$(juge "$W/cas/D5-fusion.json")
  attendu "D5 libcurl4 avec upstream=curl : = D2 (57), correspondance indirecte, par la fusion aussi" "$([ "$r3" = "$r1" ] && echo égal) $k $([ "$p" = "$r1" ] && echo égal)" "égal debian:distro:debian:12/exact-indirect-match égal"
}

case "${1:-}" in
  preparer) preparer ;;
  passage3) passage3 ;;
  choisir) choisir ;;
  plages) plages ;;
  passage) passage ;;
  passage2) passage2 ;;
  plages2) plages_de "lodash (CPE)" --pkg 'cpe:2.3:a:lodash:lodash:*:*:*:*:*:*:*:*' ;;
  effacer) rm -rf -- "${W:?}"; attendu "dossier de travail effacé" "$([ -e "$W" ] && echo présent || echo absent)" absent ;;
  *) echo "usage : bash scanner-cve.sh preparer|choisir|passage|effacer" >&2; exit 2 ;;
esac
echo "## bilan : $N cas, $KO écart(s)"
[ "$KO" = 0 ]
