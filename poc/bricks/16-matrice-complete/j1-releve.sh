#!/usr/bin/env bash
# Brique 16, J1 : relevé à distance en lecture seule (prédictions : resultats/j1-predictions.md, commit 671a449e).
# Accord du propriétaire : « Lancer J1 (Recommandé) », réponse reçue à 2026-12-04T22:10:31Z, treize hôtes nommés :
#   api.github.com, api.securityscorecards.dev, auth.docker.io, index.docker.io, production.cloudfront.docker.com, quay.io,
#   tuf-repo-cdn.sigstore.dev, snapshot.debian.org, snapshot.ubuntu.com, repo.almalinux.org, vault.almalinux.org,
#   mirror.stream.centos.org, composes.stream.centos.org.
# Étapes :
#   amont    library/{debian,ubuntu,almalinux,centos} de docker-library/official-images (gh) : lignes GitRepo, nombre de mainteneurs
#   images   cinq images, manifestes seulement (crane, cosign tree ; aucun blob) : digest, plateformes, attestations, annotations
#   sante    Scorecard et releve_depot (repris de la 14) sur les dépôts GitHub trouvés par amont et images
#   sources  fichiers d'index (InRelease, repomd.xml et .asc) et listes de versions ; curl HTTPS, sans -L, une redirection
#            suivie au plus, vers le même hôte seulement ; signatures non vérifiées (J2)
#   hotes    hôtes joints par gh, crane et cosign (modes verbeux), noms seuls, face à la liste accordée
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/16-matrice-complete/j1-releve.sh amont images sante sources hotes
set -uo pipefail
export LC_ALL=C
umask 077

here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/16/j1
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
UN_AN=$(date -u -d '1 year ago' +%Y-%m-%d)
IMAGES="docker.io/library/debian:bookworm-slim docker.io/library/ubuntu:24.04 docker.io/library/almalinux:9 quay.io/almalinuxorg/almalinux:9 quay.io/centos/centos:stream10"
ACCORDES="api.github.com api.securityscorecards.dev auth.docker.io index.docker.io production.cloudfront.docker.com quay.io tuf-repo-cdn.sigstore.dev snapshot.debian.org snapshot.ubuntu.com repo.almalinux.org vault.almalinux.org mirror.stream.centos.org composes.stream.centos.org"
GH=$(command -v gh)
mkdir -p "$R" "$T/index"
masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g"; }

# Modes verbeux vers des fichiers du cache ; seuls les noms d'hôtes en sont extraits (étape hotes), puis les fichiers sont vidés.
gh() { GH_DEBUG=1 env -u GITHUB_TOKEN "$GH" "$@" 2>>"$T/gh-verbeux.txt"; }
crane() { command crane --verbose "$@" 2>>"$T/crane-verbeux.txt"; }
cosign_tree() { command cosign tree --verbose "$1" >"$T/tree.txt" 2>"$T/tree-err.txt"; local rc=$?; cat "$T/tree-err.txt" >> "$T/cosign-verbeux.txt"; return $rc; }

etape_amont() {
  : > "$T/depots.txt"
  local f rc
  for f in debian ubuntu almalinux centos; do
    echo "## library/$f"
    rc=0; gh api "repos/docker-library/official-images/contents/library/$f" --jq .content > "$T/lib.b64" || rc=$?
    if [ "$rc" != 0 ] || [ ! -s "$T/lib.b64" ]; then echo "absent ou illisible (rc $rc)"; echo; continue; fi
    base64 -d < "$T/lib.b64" > "$T/library-$f.txt"
    echo "lignes : $(wc -l < "$T/library-$f.txt") ; étiquettes déclarées : $(grep -c '^Tags:' "$T/library-$f.txt")"
    echo "mainteneurs déclarés : $(awk '/^Maintainers:/{m=1} m && /^[A-Za-z-]+:/ && !/^Maintainers:/{m=0} m' "$T/library-$f.txt" | grep -o '(@[^)]*)' | wc -l) (noms et adresses non relevés)"
    echo "GitRepo :"
    grep '^GitRepo:' "$T/library-$f.txt" | sort | uniq -c | sed 's/^/  /'
    grep '^GitRepo:' "$T/library-$f.txt" | grep -oE 'github\.com/[^/ ]+/[^/ ]+' | sed -e 's#github\.com/##' -e 's#\.git$##' >> "$T/depots.txt"
    echo
  done
  sort -u "$T/depots.txt" -o "$T/depots.txt"
  echo "dépôts GitHub retenus pour la santé : $(tr '\n' ' ' < "$T/depots.txt")"
}

image() { # $1 = référence ; repris de la 05 (image), sans crane config
  local rc=0
  echo "### $1"
  echo "digest : $(crane digest "$1")"
  crane manifest "$1" > "$T/index.json"
  echo "type : $(jq -r '.mediaType // "?"' "$T/index.json")"
  echo "plateformes : $(jq -r '[.manifests[]? | select(.platform.os == "linux") | .platform.architecture + (if .platform.variant then "/" + .platform.variant else "" end)] | join(" ")' "$T/index.json")"
  echo "manifestes d'attestation : $(jq '[.manifests[]? | select(.annotations["vnd.docker.reference.type"] == "attestation-manifest")] | length' "$T/index.json")"
  echo "annotations de l'index :"
  jq -r '.annotations // {} | to_entries[] | "  \(.key) = \(.value)"' "$T/index.json"
  echo "annotations du descripteur amd64 :"
  jq -r '.manifests[]? | select(.platform.os == "linux" and .platform.architecture == "amd64") | .annotations // {} | to_entries[] | "  \(.key) = \(.value)"' "$T/index.json"
  echo "amd64 : $(crane digest --platform linux/amd64 "$1")"
  crane manifest --platform linux/amd64 "$1" > "$T/amd64.json"
  echo "annotations du manifeste amd64 :"
  jq -r '.annotations // {} | to_entries[] | "  \(.key) = \(.value)"' "$T/amd64.json"
  jq -r '[.annotations // {} | to_entries[] | select(.key == "org.opencontainers.image.source") | .value] + [.manifests[]? | .annotations // {} | to_entries[] | select(.key == "org.opencontainers.image.source") | .value] | .[]' "$T/index.json" "$T/amd64.json" 2>/dev/null \
    | grep -oE 'github\.com/[^/ ]+/[^/ #]+' | sed -e 's#github\.com/##' -e 's#\.git$##' >> "$T/depots-annotations.txt"
  cosign_tree "$1" || rc=$?
  echo "cosign tree : rc $rc ; $(cat "$T/tree.txt" "$T/tree-err.txt" | grep -c -E 'Signatures|Attestations|SBOMs|https://[^ ]+@sha256') entrée(s)"
  grep -v -E '^\s*$' "$T/tree.txt" | sed 's/^/  /' | head -8
  grep -E 'No Supply Chain|Signatures|Attestations|SBOMs' "$T/tree-err.txt" | sed 's/^/  /' | head -4
  echo
}

etape_images() {
  : > "$T/depots-annotations.txt"
  local i
  for i in $IMAGES; do image "$i"; done
  sort -u "$T/depots-annotations.txt" -o "$T/depots-annotations.txt"
  echo "dépôts GitHub nommés par les annotations : $(tr '\n' ' ' < "$T/depots-annotations.txt")"
}

releve_depot() { # repris de la 14 ; $1 = dépôt GitHub, $2 = début des commits comptés, $3 = début des avis et releases comptés
  local r=$1 v e s
  echo "## $r"
  if ! gh api "repos/$r" --jq '"nom final \(.full_name), archivé \(.archived), licence \(.license.spdx_id), dernier push \(.pushed_at[0:10])"'; then echo "KO   dépôt illisible"; echo; return; fi
  gh api "repos/$r" --jq '"description : \(.description)"'
  v=$(gh api "repos/$r/releases/latest" --jq '"\(.tag_name) du \(.published_at[0:10])"') || v=aucune
  echo "dernière release : ${v:-aucune}"
  echo "releases publiées depuis $3 (100 dernières lues) : $(gh api "repos/$r/releases?per_page=100" --jq '[.[] | select(.draft | not) | select(.published_at > "'"$3"'")] | length')"
  e=$(gh api "repos/$r/tags?per_page=1" --jq '.[0].name // empty')
  if [ -n "$e" ]; then
    s=$(gh api "repos/$r/tags?per_page=1" --jq '.[0].commit.sha')
    echo "première étiquette listée : $e, commit du $(gh api "repos/$r/commits/$s" --jq '.commit.committer.date[0:10]')"
  else echo "aucune étiquette"; fi
  gh api "repos/$r/commits?since=$2&per_page=100" --paginate --jq '.[] | [(.author.login // "-"), (.commit.author.email | split("@")[1]), (.author.type // "-")] | @tsv' > "$T/commits.tsv"
  echo "commits depuis $2 : $(wc -l < "$T/commits.tsv") ; auteurs humains les plus actifs (compte, domaine de l'adresse) :"
  awk -F'\t' '$3 != "Bot" && $1 !~ /bot/ {print $1 "\t" $2}' "$T/commits.tsv" | sort | uniq -c | sort -rn | head -10 | sed 's/^/  /'
  echo "fusionneurs des 100 dernières PR : $(gh pr list --repo "$r" --state merged --limit 100 --json mergedBy --jq '[.[] | .mergedBy.login] | group_by(.) | map("\(.[0]) \(length)") | join(", ")')"
  echo "SECURITY.md : $(gh api "repos/$r/contents/SECURITY.md" --jq .name | grep -x SECURITY.md || echo absent)"
  echo "avis publiés : $(gh api "repos/$r/security-advisories?per_page=100" --jq 'length') ; depuis un an : $(gh api "repos/$r/security-advisories?per_page=100" --jq '[.[] | select(.published_at > "'"$3"'")] | length')"
  gh api "repos/$r/security-advisories?per_page=100" --jq '.[0:4][] | "  \(.ghsa_id) \(.published_at[0:10]) \(.severity) \(.summary)"'
  echo
}

etape_sante() {
  echo "Fenêtres : commits depuis $DEPUIS (90 jours), avis et releases depuis $UN_AN (un an)"
  echo
  local r
  sort -u "$T/depots.txt" "$T/depots-annotations.txt" > "$T/depots-tous.txt"
  : > "$T/projets.tsv"
  while read -r r; do [ -n "$r" ] && printf '%s\t%s\timage de base\toui\n' "${r#*/}" "$r" >> "$T/projets.tsv"; done < "$T/depots-tous.txt"
  "$repo/tools/health/scorecard.sh" "$T/projets.tsv"
  echo
  while read -r r; do [ -n "$r" ] && releve_depot "$r" "$DEPUIS" "$UN_AN"; done < "$T/depots-tous.txt"
}

lire() { # $1 = URL HTTPS, $2 = fichier ; une redirection suivie au plus, vers le même hôte seulement
  local u=$1 o=$2 h c l lh
  h=${u#https://}; h=${h%%/*}
  read -r c l < <(curl -sS --proto '=https' --max-time 30 -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$T/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"
        read -r c l < <(curl -sS --proto '=https' --max-time 30 -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>>"$T/curl-err.txt" || echo "000 -")
        lh=${l#https://}; lh=${lh%%/*}
        case "$c" in 3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie" ;; *) echo "  code après la redirection : $c" ;; esac
      else
        echo "  $u : $c vers l'hôte ${lh:-?}, non suivie"
      fi ;;
    *) echo "  $u : $c" ;;
  esac
  [ "$c" = 200 ]
}

entete_release() { # $1 = fichier InRelease
  echo "  taille : $(wc -c < "$1") octets ; signature en ligne : $(grep -c 'BEGIN PGP SIGNATURE' "$1")"
  grep -E '^(Origin|Suite|Codename|Date|Valid-Until|Signed-By):' "$1" | sed 's/^/  /'
}

repomd() { # $1 = base du dépôt (sans repodata), $2 = préfixe des fichiers
  if lire "$1/repodata/repomd.xml" "$T/index/$2-repomd.xml"; then
    echo "  taille : $(wc -c < "$T/index/$2-repomd.xml") octets ; révision : $(grep -oE '<revision>[0-9]+</revision>' "$T/index/$2-repomd.xml" | grep -oE '[0-9]+' | head -1)"
  fi
  if lire "$1/repodata/repomd.xml.asc" "$T/index/$2-repomd.xml.asc"; then
    echo "  signature détachée : $(grep -c 'BEGIN PGP SIGNATURE' "$T/index/$2-repomd.xml.asc") bloc(s)"
  fi
}

liste() { # $1 = URL d'un répertoire, $2 = motif des entrées gardées, $3 = fichier
  if lire "$1" "$3"; then
    grep -oE 'href="[^"]+"' "$3" | sed -e 's/^href="//' -e 's/"$//' | grep -E "$2" | sort -u > "$3.entrees"
    echo "  entrées ($2) : $(wc -l < "$3.entrees") ; première : $(head -1 "$3.entrees") ; dernière : $(tail -1 "$3.entrees")"
  fi
}

etape_sources() {
  : > "$T/curl-err.txt"
  echo "## Debian 12 (bookworm), snapshot.debian.org, horodatage de la 06 (s4b.sh)"
  lire https://snapshot.debian.org/archive/debian/20261105T000000Z/dists/bookworm/InRelease "$T/index/debian12-InRelease" && entete_release "$T/index/debian12-InRelease"
  echo "## Ubuntu 24.04 (noble), snapshot.ubuntu.com, même horodatage"
  lire https://snapshot.ubuntu.com/ubuntu/20261105T000000Z/dists/noble/InRelease "$T/index/ubuntu2404-InRelease" && entete_release "$T/index/ubuntu2404-InRelease"
  echo "## AlmaLinux 9, repo.almalinux.org (BaseOS x86_64) et versions gardées"
  repomd https://repo.almalinux.org/almalinux/9/BaseOS/x86_64/os alma9
  liste https://repo.almalinux.org/almalinux/ '^9[.0-9]*/?$' "$T/index/alma-repo.html"
  echo "## AlmaLinux, vault.almalinux.org : versions mineures gardées"
  liste https://vault.almalinux.org/ '^9[.0-9]*/?$' "$T/index/alma-vault.html"
  echo "## CentOS Stream 10, mirror.stream.centos.org (BaseOS x86_64)"
  repomd https://mirror.stream.centos.org/10-stream/BaseOS/x86_64/os centos10
  echo "## CentOS Stream 10, composes.stream.centos.org"
  liste https://composes.stream.centos.org/ '^[A-Za-z0-9._-]+/?$' "$T/index/composes-racine.html"
  if grep -qx 'stream-10/' "$T/index/composes-racine.html.entrees" 2>/dev/null; then
    liste https://composes.stream.centos.org/stream-10/production/ '^CentOS-Stream-10-[0-9]' "$T/index/composes-production.html"
  else
    echo "  pas d'entrée stream-10/ à la racine : entrées lues : $(tr '\n' ' ' < "$T/index/composes-racine.html.entrees" 2>/dev/null | cut -c1-300)"
  fi
  echo "## erreurs de curl (noms d'hôtes seuls)"
  grep -oE 'https?://[A-Za-z0-9.-]+|host [A-Za-z0-9.-]+|resolve host: [A-Za-z0-9.-]+' "$T/curl-err.txt" | sort | uniq -c | sed 's/^/  /'
  echo "  lignes d'erreur : $(wc -l < "$T/curl-err.txt")"
}

etape_hotes() {
  local f h hors=0
  for f in gh crane cosign; do
    echo "## $f (mode verbeux, noms seuls)"
    if [ -s "$T/$f-verbeux.txt" ]; then
      grep -oE 'https?://[A-Za-z0-9.-]+' "$T/$f-verbeux.txt" | sed -E 's#https?://##' | sort | uniq -c | sed 's/^/  /' | tee "$T/$f-hotes.txt"
    else echo "  aucun journal verbeux"; : > "$T/$f-hotes.txt"; fi
  done
  echo "## face à la liste accordée"
  for h in $(awk '{print $2}' "$T"/gh-hotes.txt "$T"/crane-hotes.txt "$T"/cosign-hotes.txt | sort -u); do
    case " $ACCORDES " in *" $h "*) echo "  OK   $h" ;; *) echo "  ÉCART $h (non nommé dans la question ; nom relevé dans un journal verbeux, pas forcément joint)"; hors=$((hors + 1)) ;; esac
  done
  echo "noms hors de la liste : $hors"
  for f in gh crane cosign; do : > "$T/$f-verbeux.txt"; done
  echo "journaux verbeux vidés (ils peuvent porter des jetons anonymes de registre)"
}

for e in "$@"; do
  echo "# j1-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j1-$e.log"
  "etape_$e" 2>&1 | masque | tee -a "$R/j1-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j1-$e.log"
done
