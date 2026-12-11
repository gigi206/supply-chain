#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon L1 : listes de l'amorce, de la racine et du chroot noble, forme A. Prédictions A1 à A7, R1,
# L1 à L8 : resultats/u24-l1-predictions.md (4c253980, retouché en 9729e2d2). Accord nommé : « Autoriser A (Reco.) »,
# question 2026-12-11T16:25:25Z, réponse 17:09:41Z (journal de la session) ; reprises locales incluses, aucune reprise réseau.
#   amorce  hors réseau : entrées revérifiées (A1), couche 245c91b0 de ubuntu:24.04 extraite dans 16/u24-l1/racine, miroir
#           file:// copié en 0644 (noble et noble-security, main et universe, by-hash), apt-get update puis
#           apt-get install -s --no-install-recommends mmdebstrap xz-utils dans unshare -n puis chroot (A2 à A7) ; sources de
#           l'image écartées, listes dans /tmp de la racine ; liste de l'amorce dans 16/u24-l1/amorce.txt
#   reseau  snapshot.ubuntu.com seul, une seule fois : plafond (40 fichiers, 40 000 000 octets) vérifié avant toute requête ;
#           règles de N3 (curl -q, HTTPS, sans -L, une redirection vers le même hôte, arrêt sur 5xx, 000 ou taille fausse) ;
#           sha256 et tailles contre l'index (R1) ; .deb gardés dans 16/u24-l1/paquets jusqu'à T
#   local   hors réseau : installation réelle de l'amorce par la commande de construire-builder, sans DEBIAN_FRONTEND, entrée
#           /dev/null, timeout 600 (L1 ; 124 lu « attente de debconf ») ; témoin du status (L2) ; xz, mmdebstrap, crochets ;
#           mmdebstrap --simulate de la racine (minbase, --include) et du chroot (buildd) (L3 à L7) ; trois listes sous
#           ubuntu2404/ si A4, L1, L3, L4 et L6 tiennent ; racine extraite effacée (L8)
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-l1, du journal brut (effacé après filtrage), du journal et des
# listes. Le status de dpkg n'est jamais écrit au journal (lignes Maintainer). Ni kubectl, ni ssh, ni VM, ni Zot, ni sudo.
# Retouché après la relecture du conseiller (sur dc60ea51) : dossier des listes créé avant le chroot ; une racine neuve par
# étape (16/u24-l1/racine-<étape>.XXXXXX), effacée à toute sortie, pour que les reprises locales partent d'un état propre ;
# montage lié en lecture seule essayé seul avant (code 0, écriture refusée) ; A5 exige 12 et 26 classes relues ; contrôle des
# paquets Essential: yes dans la racine et le chroot (L3 et L4) ; listes écrites même si universe est en écart (question).
# Passage 1 d'amorce (2026-12-11T17:18:34Z, resultats/u24-l1-amorce-passage1.log) : échec du miroir, pas de l'amorce. Le
# fichier docker-gzip-indexes de l'image (Acquire::GzipIndexes, CompressionTypes::Order gz) ne fait demander que Packages.gz,
# absent du cache. Correction : ce fichier est retiré de la racine extraite d'amorce seulement, avant apt-get update ; il ne
# règle que le format des index, pas la résolution. La racine de local le garde : mmdebstrap y lance son propre apt-get
# update, comme le fera la tâche dans cette image ; s'il lit la configuration de l'hôte, L3 le montrera (constat pour T).
# Usage (racine du dépôt) : ACCORD="Autoriser A (Reco.)" bash poc/bricks/16-matrice-complete/u24-l1.sh amorce|reseau|local
set -uo pipefail
export LC_ALL=C
umask 022
E=${1:-}
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-l1
U24=$C16/u24
COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
N3P=$C16/u24-node-n3/paquets
J=$R/resultats/u24-l1-$E.log
LI=$R/ubuntu2404
SNAP=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
UA='User-Agent: releve-sante-poc'
SUITES="noble noble-security"
COMPOSANTS="main universe"
INCLURE_NOMS="sbuild libsbuild-perl mmdebstrap uidmap iproute2"
INCLURE_ATTENDU="sbuild=0.85.7,libsbuild-perl=0.85.7,mmdebstrap=1.4.3-6,uidmap=1:4.13+dfsg1-4ubuntu3,iproute2=6.1.0-1ubuntu6"
MAX_FICHIERS=40
MAX_OCTETS=40000000
[ "${ACCORD:-}" = "Autoriser A (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
case $E in
  amorce) test ! -e "$W/paquets" || { echo "téléchargement déjà fait : $W/paquets"; exit 1; } ;;
  reseau) grep -qx 'bilan : téléchargement admis' "$R/resultats/u24-l1-amorce.log" 2>/dev/null || { echo "amorce non admise"; exit 1; }
          test ! -e "$W/paquets" || { echo "existe déjà : $W/paquets"; exit 1; } ;;
  local) grep -qx 'bilan : paquets complets' "$R/resultats/u24-l1-reseau.log" 2>/dev/null || { echo "paquets incomplets"; exit 1; }
         for f in amorce.txt amorce-triples.txt index.txt essentiels.txt; do test -s "$W/$f" || { echo "sortie d'amorce absente : $f"; exit 1; }; done
         test -d "$W/miroir" || { echo "miroir absent : $W/miroir"; exit 1; }
         for f in amorce-noble.txt racine-noble.txt chroot-noble.txt; do test ! -e "$LI/$f" || { echo "existe déjà : $LI/$f"; exit 1; }; done ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
for x in "$COUCHE" "$R/resultats/u24-i-lecture.log" "$R/resultats/u24-releve-reseau.log" "$R/resultats/u24-releve-reprise.log"; do
  test -s "$x" || { echo "entrée absente : $x"; exit 1; }
done
N=0; KO=0; ARRET=0; L6KO=0; RAC=
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); ARRET=1; }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
inrel() { # InRelease, chemin relatif : « sha256 taille »
  awk -v f="$2" '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == f {print $1, $2}' "$1"
}
inst() { # sortie d'apt : « nom version architecture » des lignes Inst (mises à jour comprises), triée
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); v = ""; a = ""
         for (i = 3; i <= NF; i++) if (substr($i, 1, 1) == "(") { v = substr($i, 2); break }
         if (match($0, /\[[a-z0-9]+\]\)/)) a = substr($0, RSTART + 1, RLENGTH - 3)
         print n, v, a}' "$1" | sort -u
}
maj() { # sortie d'apt : « nom ancienne nouvelle » des lignes Inst de mise à jour
  awk '$1 == "Inst" && substr($3, 1, 1) == "[" {n = $2; sub(/:.*/, "", n); o = substr($3, 2, length($3) - 2); v = substr($4, 2); print n, o, v}' "$1" | sort -u
}
installes() { # fichier status : « nom version architecture » des paquets install ok installed
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
         for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
           if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
         if (st == "install ok installed") print n, v, a}' "$1" | sort -u
}
index_noble() { # index des quatre Packages du cache : « nom version architecture sha256 taille chemin », trié, sans doublon
  local s c
  for s in $SUITES; do for c in $COMPOSANTS; do
    awk 'BEGIN {RS = ""; FS = "\n"} {n = v = a = h = z = f = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
        if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^SHA256: /) h = substr($i, 9); if ($i ~ /^Size: /) z = substr($i, 7)
        if ($i ~ /^Filename: /) f = substr($i, 11) }
      print n, v, a, h, z, f}' "$U24/$s/$c/Packages"
  done; done | sort -u
}
vmax() { local m="" x; for x in "$@"; do if [ -z "$m" ] || dpkg --compare-versions "$x" gt "$m"; then m=$x; fi; done; echo "$m"; }
liste() { # $1 = triples simulés, $2 = index : lignes d'index des triples
  awk 'NR == FNR {k[$1 " " $2 " " $3]; next} ($1 " " $2 " " $3) in k' "$1" "$2" | sort -u
}
l6() { # nom triples liste : rapprochement à l'index
  local nom=$1 t=$2 l=$3
  local k=$KO
  attendu "L6 $nom : paquets simulés absents de l'index de noble et noble-security" \
    "$(( $(wc -l < "$t") - $(awk '{print $1, $2, $3}' "$l" | sort -u | wc -l) ))" 0
  attendu "L6 $nom : une seule ligne d'index par paquet" "$(wc -l < "$l")" "$(wc -l < "$t")"
  L6KO=$((L6KO + KO - k))
}
essentiels() { # nom liste : chaque paquet Essential: yes de l'index (amd64 ou all) figure dans la liste, par son nom
  local manque
  manque=$(comm -23 "$W/essentiels.txt" <(awk '{print $1}' "$2" | sort -u) | paste -sd' ')
  echo "  Essential: yes dans l'index : $(wc -l < "$W/essentiels.txt") ; absents de la liste $1 : ${manque:-aucun}"
  attendu "$3 $1 : paquets Essential: yes de l'index absents de la liste" "$(comm -23 "$W/essentiels.txt" <(awk '{print $1}' "$2" | sort -u) | wc -l)" 0
}
extraire() { # racine neuve de la couche, dans RAC
  RAC=$(mktemp -d -p "$W" "racine-$E.XXXXXX")
  ns tar -xf "$COUCHE" -C "$RAC" --exclude='./dev/*' --exclude='dev/*' || { arret "extraction de la racine"; return 1; }
  echo "racine extraite : ${RAC##*/}, $(ns find "$RAC" -xdev | wc -l) entrées ; listes d'apt de l'image : $(ns find "$RAC/var/lib/apt/lists" -mindepth 1 -maxdepth 1 -type f -not -name lock | wc -l) fichier(s)"
}
effacer() { # racine de l'étape, à toute sortie
  [ -n "$RAC" ] && [ -e "$RAC" ] || return 0
  case $RAC in "$HOME"/.cache/supply-chain-poc/16/u24-l1/racine-*) unshare --map-auto --map-root-user find "$RAC" -delete || echo "  find : code $?" ;; esac
}
univers() { awk '$6 ~ /^pool\/universe\// {print $1}' "$1" | sort | paste -sd' '; }
reseau_vu() { # fichier de sortie : interfaces et lignes http(s) (A3)
  attendu "A3 $2 : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$1" | sed 's/.*: //')" lo
  attendu "A3 $2 : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$1")" 0
}
# Espace de noms sans réseau : /dev, /proc, miroir (et paquets) en lecture seule, puis commande dans le chroot. $1 = sortie,
# $2 = délai (s), le reste = commande. L'entrée standard est /dev/null.
dans_racine() {
  local out=$1 delai=$2; shift 2
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; w=$2; d=$3; shift 3
    mkdir -p "$r/dev" "$r/proc" "$r/miroir" "$r/paquets" "$r/tmp/l1-listes"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    mount --bind "$w/miroir" "$r/miroir"; mount -o remount,bind,ro "$r/miroir"
    if [ -d "$w/paquets" ]; then mount --bind "$w/paquets" "$r/paquets"; mount -o remount,bind,ro "$r/paquets"; fi
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    set +e
    timeout "$d" chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp "$@" < /dev/null
    rc=$?
    echo "code de la commande : $rc"
    exit $rc' _ "$RAC" "$W" "$delai" "$@" > "$out" 2>&1
}
APT_SIM=(-o Dir::Etc::SourceList=/miroir/l1.list -o Dir::Etc::SourceParts=/miroir/vide -o Dir::State::Lists=/tmp/l1-listes)
SOURCES=("deb [check-valid-until=no] file:///miroir noble main universe" "deb [check-valid-until=no] file:///miroir noble-security main universe")

etape_amorce() {
  echo "## A1 entrées"
  local ia is s c f l ip
  attendu "A1 couche : sha256 égal à son nom" "$(h256 "$COUCHE")" "$COUCHE_ID"
  attendu "A1 couche égale à celle de I3 (u24-i-lecture.log)" "$(grep -m1 'I3 sha256 de la couche' "$R/resultats/u24-i-lecture.log" | grep -oE '[0-9a-f]{64}')" "$COUCHE_ID"
  ia=$(grep -m1 "^OK   noble : sha256 de l'InRelease" "$R/resultats/u24-releve-reseau.log" | grep -oE '[0-9a-f]{64}')
  is=$(grep -m1 "^OK   noble-security : sha256 de l'InRelease gardé" "$R/resultats/u24-releve-reprise.log" | grep -oE '[0-9a-f]{64}')
  attendu "A1 noble : InRelease égal au relevé" "$(h256 "$U24/noble/InRelease")" "$ia"
  attendu "A1 noble-security : InRelease égal à la reprise du relevé" "$(h256 "$U24/noble-security/InRelease")" "$is"
  for s in $SUITES; do for c in $COMPOSANTS; do for f in Packages Packages.xz; do
    attendu "A1 $s/$c/$f (InRelease)" "$(h256 "$U24/$s/$c/$f") $(stat -c %s "$U24/$s/$c/$f")" "$(inrel "$U24/$s/InRelease" "$c/binary-amd64/$f")"
  done; done; done
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est extrait"; return; }
  echo "## racine et miroir"
  mkdir -p "$W"
  extraire || return
  ns find "$RAC/etc/apt/apt.conf.d" -maxdepth 1 -name docker-gzip-indexes -delete
  echo "docker-gzip-indexes retiré de la racine d'amorce : $(test -e "$RAC/etc/apt/apt.conf.d/docker-gzip-indexes" && echo NON || echo oui)"
  [ ! -e "$W/miroir" ] || find "$W/miroir" -delete
  mkdir -p "$W/miroir/vide"
  printf '%s\n' "${SOURCES[@]}" > "$W/miroir/l1.list"
  for s in $SUITES; do
    mkdir -p "$W/miroir/dists/$s"; cp "$U24/$s/InRelease" "$W/miroir/dists/$s/InRelease"
    for c in $COMPOSANTS; do
      ip=$W/miroir/dists/$s/$c/binary-amd64
      mkdir -p "$ip/by-hash/SHA256"
      for f in Packages Packages.xz; do
        l=$(inrel "$U24/$s/InRelease" "$c/binary-amd64/$f")
        cp "$U24/$s/$c/$f" "$ip/$f"; cp "$U24/$s/$c/$f" "$ip/by-hash/SHA256/${l% *}"
      done
    done
  done
  chmod -R a+rX "$W/miroir"
  echo "miroir : $(find "$W/miroir" -type f | wc -l) fichiers ; droits : $(find "$W/miroir" -type f -printf '%m\n' | sort -u | paste -sd' ')"
  echo "## A2 et A2b : apt-get update (configuration de l'image, sources écartées)"
  local ru rs
  dans_racine "$W/amorce-update.out" 600 apt-get "${APT_SIM[@]}" update; ru=$?
  reseau_vu "$W/amorce-update.out" update
  grep -E '^(Get|Hit|Ign|Err|W:|E:)' "$W/amorce-update.out" | head -n 30 | sed 's/^/  | /'
  attendu "A2 lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed|signatures couldn.t be verified' "$W/amorce-update.out")" 0
  attendu "A2b code d'apt-get update" "$ru" 0
  attendu "A2b lignes Err" "$(grep -c '^Err' "$W/amorce-update.out")" 0
  [ "$ru" = 0 ] || { tail -n 30 "$W/amorce-update.out"; arret "échec du miroir (pas de l'amorce) : correction et reprise locale"; return; }
  echo "## A4 à A7 : apt-get install -s --no-install-recommends mmdebstrap xz-utils"
  dans_racine "$W/amorce-sim.out" 600 apt-get "${APT_SIM[@]}" install -s --no-install-recommends mmdebstrap xz-utils; rs=$?
  reseau_vu "$W/amorce-sim.out" "install -s"
  attendu "A4 code de la simulation" "$rs" 0
  attendu "A4 lignes Remv" "$(grep -c '^Remv ' "$W/amorce-sim.out")" 0
  local bloquants=$KO   # A1 à A4 : tout écart bloque le téléchargement
  if [ "$rs" != 0 ]; then
    echo "cause (lignes d'apt) :"; grep -E '^E:|Depends:|Breaks:|Conflicts:|but .* is to be installed|is not going to be installed' "$W/amorce-sim.out" | head -n 40 | sed 's/^/  | /'
    arret "amorce insatisfiable avec noble et noble-security : question de repli"; return
  fi
  echo "lignes Inst : $(grep -c '^Inst ' "$W/amorce-sim.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/amorce-sim.out" | sed 's/^/  | /'
  inst "$W/amorce-sim.out" > "$W/amorce-triples.txt"
  maj "$W/amorce-sim.out" > "$W/amorce-maj.txt"
  echo "## A5 mises à jour"
  awk '/plus ancienne : /{p = 1; next} /plus récente : /{p = 2; next} /absente des index/{p = 0} p && /^    /{print p, $1}' "$R/resultats/u24-i-lecture.log" > "$W/classes-i4.txt"
  attendu "A5 classes de I4 relues : plus anciens" "$(awk '$1 == 1' "$W/classes-i4.txt" | wc -l)" 12
  attendu "A5 classes de I4 relues : plus récents" "$(awk '$1 == 2' "$W/classes-i4.txt" | wc -l)" 26
  sed 's/^/  mise à jour : /' "$W/amorce-maj.txt"
  attendu "A5 mises à jour parmi les 12 plus anciens" "$(awk 'NR == FNR {if ($1 == 1) k[$2]; next} $1 in k' "$W/classes-i4.txt" "$W/amorce-maj.txt" | wc -l)" 0
  attendu "A5 paquets des 26 plus récents touchés" "$(awk 'NR == FNR {if ($1 == 2) k[$2]; next} $1 in k' "$W/classes-i4.txt" "$W/amorce-triples.txt" | wc -l)" 0
  attendu "A5 mises à jour hors des 12 plus anciens" "$(awk 'NR == FNR {if ($1 == 1) k[$2]; next} !($1 in k)' "$W/classes-i4.txt" "$W/amorce-maj.txt" | wc -l)" 0
  echo "## A6, A7 et rapprochement"
  index_noble > "$W/index.txt"
  local s2 c2
  for s2 in $SUITES; do for c2 in $COMPOSANTS; do
    awk 'BEGIN {RS = ""; FS = "\n"} /\nEssential: yes(\n|$)/ && /\nArchitecture: (amd64|all)(\n|$)/ {for (i = 1; i <= NF; i++) if ($i ~ /^Package: /) print substr($i, 10)}' "$U24/$s2/$c2/Packages"
  done; done | sort -u > "$W/essentiels.txt"
  echo "  index : $(wc -l < "$W/index.txt") lignes"
  liste "$W/amorce-triples.txt" "$W/index.txt" > "$W/amorce.txt"
  local k0=$KO l6a
  l6 amorce "$W/amorce-triples.txt" "$W/amorce.txt"
  l6a=$((KO - k0))
  local p v
  for p in "mmdebstrap 1.4.3-6" "xz-utils 5.6.1+really5.4.5-1ubuntu0.4"; do
    v=${p#* }; attendu "A6 ${p% *} à la version" "$(awk -v n="${p% *}" '$1 == n {print $2}' "$W/amorce.txt")" "$v"
  done
  for p in perl python3 tzdata; do attendu "A6 présent : $p" "$(awk -v n="$p" '$1 == n' "$W/amorce.txt" | wc -l)" 1; done
  attendu "A6 paquets de universe" "$(univers "$W/amorce.txt")" mmdebstrap
  local n
  n=$(wc -l < "$W/amorce.txt")
  if [ "$n" -ge 15 ] && [ "$n" -le 35 ]; then attendu "A7 entre 15 et 35 (extrapolation, non bloquant)" oui oui; else attendu "A7 entre 15 et 35 (extrapolation, non bloquant)" "$n" "15 à 35"; fi
  echo "  octets : $(awk '{s += $5} END {print s}' "$W/amorce.txt")"
  echo "liste de l'amorce (nom, version, architecture, taille, chemin) :"; awk '{print "  " $1, $2, $3, $5, $6}' "$W/amorce.txt"
  # Téléchargement admis si A1 à A4 tiennent, si l'amorce est rapprochée de l'index (L6) et si universe n'apporte que
  # mmdebstrap (A6) ; A5 et A7 ne bloquent pas
  if [ "$bloquants" = 0 ] && [ "$l6a" = 0 ] && [ "$(univers "$W/amorce.txt")" = mmdebstrap ]; then
    echo "bilan : téléchargement admis"
  else
    echo "bilan : téléchargement NON admis"
  fi
}

etape_reseau() {
  local n o h z p f c l lh u
  n=$(wc -l < "$W/amorce.txt"); o=$(awk '{s += $5} END {print s}' "$W/amorce.txt")
  echo "## plafond : $n fichiers, $o octets (au plus $MAX_FICHIERS et $MAX_OCTETS)"
  { [ "$n" -le "$MAX_FICHIERS" ] && [ "$o" -le "$MAX_OCTETS" ]; } || { arret "plafond dépassé : aucune requête"; return; }
  mkdir "$W/paquets"
  : > "$W/hotes.txt"; : > "$W/codes.tsv"
  echo "## requêtes"
  while read -r p _ _ h z f; do
    [ "$ARRET" = 0 ] || { printf '%s\tnon tentée\n' "$p" >> "$W/codes.tsv"; continue; }
    u=$SNAP/$f; o=$W/paquets/${f##*/}
    echo "${u#https://}" | cut -d/ -f1 >> "$W/hotes.txt"
    c=000
    for essai in 1 2; do
      read -r c l < <(curl -q -sS --proto '=https' --max-time 300 -H "$UA" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" < /dev/null || echo "000 -")
      case $c in
        3??) [ "$essai" = 1 ] || { echo "  $p : seconde redirection, non suivie"; break; }
             lh=${l#https://}; lh=${lh%%/*}
             if [ "${l#https://}" != "$l" ] && [ "$lh" = snapshot.ubuntu.com ]; then echo "$lh" >> "$W/hotes.txt"; u=$l; echo "  $p : $c vers le même hôte, suivie une fois"
             else echo "  $p : $c vers ${lh:-?}, non suivie"; break; fi ;;
        *) break ;;
      esac
    done
    printf '%s\t%s\n' "$p" "$c" >> "$W/codes.tsv"
    if [ "$c" != 200 ]; then
      [ ! -e "$o" ] || mv -f "$o" "$o.corps-$c"
      arret "$p a rendu $c : aucune reprise réseau"
      continue
    fi
    [ "$(stat -c %s "$o")" = "$z" ] || { arret "$p de taille fausse"; continue; }
    [ "$(h256 "$o")" = "$h" ] || { arret "$p : sha256 différent de l'index"; continue; }
  done < "$W/amorce.txt"
  echo "## R1"
  attendu "R1 requêtes en 200" "$(awk -F'\t' '$2 == 200' "$W/codes.tsv" | wc -l)" "$n"
  attendu "R1 .deb conformes à l'index (taille et sha256)" "$(while read -r _ _ _ h z f; do [ -s "$W/paquets/${f##*/}" ] && [ "$(stat -c %s "$W/paquets/${f##*/}")" = "$z" ] && [ "$(h256 "$W/paquets/${f##*/}")" = "$h" ] && echo x; done < "$W/amorce.txt" | wc -l)" "$n"
  attendu "R1 hôtes vus (noms, pas connexions prouvées)" "$(sort -u "$W/hotes.txt" | paste -sd' ')" snapshot.ubuntu.com
  echo "  erreurs de curl : $(grep -c . "$W/curl-err.txt") ligne(s)"
  echo "  octets reçus : $(find "$W/paquets" -name '*.deb' -printf '%s\n' | awk '{s += $1} END {print s + 0}')"
  if [ "$KO" = 0 ]; then echo "bilan : paquets complets"; else echo "bilan : paquets INCOMPLETS"; fi
}

etape_local() {
  echo "## revérification des .deb"
  local ok=0 n f h fichiers=() rl rr rc
  n=$(wc -l < "$W/amorce.txt")
  while read -r _ _ _ h _ f; do
    [ "$(h256 "$W/paquets/${f##*/}")" = "$h" ] && ok=$((ok + 1)); fichiers+=("/paquets/${f##*/}")
  done < "$W/amorce.txt"
  attendu ".deb de l'amorce revérifiés" "$ok" "$n"
  chmod -R a+rX "$W/paquets"
  [ "$KO" = 0 ] || { arret ".deb altérés : rien n'est installé"; return; }
  extraire || return
  ns cp "$RAC/var/lib/dpkg/status" "$W/status-avant"
  echo "## L1 installation réelle (commande de construire-builder, sans DEBIAN_FRONTEND, entrée /dev/null)"
  dans_racine "$W/local-install.out" 180 apt-get install -y --no-install-recommends "${fichiers[@]}"; rl=$?
  reseau_vu "$W/local-install.out" installation
  grep -E '^(W:|E:)|debconf|^[0-9]+ (upgraded|newly)' "$W/local-install.out" | head -n 30 | sed 's/^/  | /'
  [ "$rl" != 124 ] || echo "code 124 : attente de debconf (tzdata) ; la variante de T portera DEBIAN_FRONTEND=noninteractive ; reprise locale"
  attendu "L1 code de l'installation" "$rl" 0
  [ "$rl" = 0 ] || { tail -n 30 "$W/local-install.out"; arret "installation de l'amorce"; return; }
  echo "## L2 témoin et contrôles"
  ns cp "$RAC/var/lib/dpkg/status" "$W/status-apres"
  installes "$W/status-avant" > "$W/avant.txt"; installes "$W/status-apres" > "$W/apres.txt"
  awk 'NR == FNR {k[$1]; print $1, $2, $3; next} !($1 in k)' "$W/amorce-triples.txt" "$W/avant.txt" | sort -u > "$W/attendu.txt"
  echo "  installés : $(wc -l < "$W/avant.txt") avant, $(wc -l < "$W/apres.txt") après"
  comm -3 "$W/attendu.txt" "$W/apres.txt" | sed 's/^/  écart : /'
  attendu "L2 témoin : différence symétrique (status après, status avant + liste)" "$(comm -3 "$W/attendu.txt" "$W/apres.txt" | wc -l)" 0
  dans_racine "$W/local-outils.out" 60 bash -c 'xz --version | head -n 1; mmdebstrap --version; ls /usr/share/mmdebstrap/hooks/ | paste -sd" "'
  sed 's/^/  | /' "$W/local-outils.out"
  attendu "L2 xz" "$(grep -m1 '^xz ' "$W/local-outils.out" | cut -d' ' -f1-4)" "xz (XZ Utils) 5.4.5"
  attendu "L2 mmdebstrap" "$(grep -m1 '^mmdebstrap ' "$W/local-outils.out")" "mmdebstrap 1.4.3"
  attendu "L2 crochet file-mirror-automount" "$(test -d "$RAC/usr/share/mmdebstrap/hooks/file-mirror-automount" && echo présent || echo absent)" présent
  echo "  documentation intégrée (POD), lignes « merged » :"
  awk '/^=head1/ {p = 1} p' "$RAC/usr/bin/mmdebstrap" | grep -niE 'merged' | head -n 20 | sed 's/^/  | /'
  echo "## L3 racine"
  local inc="" p v
  for p in $INCLURE_NOMS; do
    # shellcheck disable=SC2046
    v=$(vmax $(awk -v n="$p" '$1 == n && $3 != "i386" {print $2}' "$W/index.txt" | sort -u))
    inc="$inc${inc:+,}$p=$v"
  done
  attendu "L3 --include lu dans l'index (version maximale de noble et noble-security)" "$inc" "$INCLURE_ATTENDU"
  dans_racine "$W/sim-racine.out" 1200 mmdebstrap --simulate --mode=root --variant=minbase --include="$inc" --debug noble /tmp/cible-racine "${SOURCES[@]}"; rr=$?
  reseau_vu "$W/sim-racine.out" racine
  attendu "L3 code de la simulation de la racine" "$rr" 0
  [ "$rr" = 0 ] || { grep -E '^E:|Depends:' "$W/sim-racine.out" | head -n 30; tail -n 20 "$W/sim-racine.out"; }
  echo "  lignes Inst : $(grep -c '^Inst ' "$W/sim-racine.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/sim-racine.out" | sed 's/^/  | /'
  inst "$W/sim-racine.out" > "$W/racine-triples.txt"
  liste "$W/racine-triples.txt" "$W/index.txt" > "$W/racine.txt"
  l6 racine "$W/racine-triples.txt" "$W/racine.txt"
  essentiels racine "$W/racine.txt" L3
  for p in ${INCLURE_ATTENDU//,/ }; do
    attendu "L3 racine : ${p%%=*}" "$(awk -v n="${p%%=*}" '$1 == n {print $2}' "$W/racine.txt")" "${p#*=}"
  done
  attendu "L3 racine : paquets de universe" "$(univers "$W/racine.txt")" mmdebstrap
  echo "## L4 chroot"
  dans_racine "$W/sim-chroot.out" 1200 mmdebstrap --simulate --mode=root --variant=buildd --debug noble /tmp/cible-chroot "${SOURCES[@]}"; rc=$?
  reseau_vu "$W/sim-chroot.out" chroot
  attendu "L4 code de la simulation du chroot" "$rc" 0
  [ "$rc" = 0 ] || { grep -E '^E:|Depends:' "$W/sim-chroot.out" | head -n 30; tail -n 20 "$W/sim-chroot.out"; }
  echo "  lignes Inst : $(grep -c '^Inst ' "$W/sim-chroot.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/sim-chroot.out" | sed 's/^/  | /'
  inst "$W/sim-chroot.out" > "$W/chroot-triples.txt"
  liste "$W/chroot-triples.txt" "$W/index.txt" > "$W/chroot.txt"
  l6 chroot "$W/chroot-triples.txt" "$W/chroot.txt"
  essentiels chroot "$W/chroot.txt" L4
  attendu "L4 chroot : build-essential présent" "$(awk '$1 == "build-essential"' "$W/chroot.txt" | wc -l)" 1
  attendu "L4 chroot : dpkg-dev" "$(awk '$1 == "dpkg-dev" {print $2}' "$W/chroot.txt")" 1.22.6ubuntu6.6
  attendu "L4 chroot : paquets de universe" "$(univers "$W/chroot.txt")" ""
  echo "## L5 critère de N3"
  local d
  for p in "libc6 2.39-0ubuntu8.13" "libstdc++6 14.2.0-4ubuntu2~24.04.1" "libgcc-s1 14.2.0-4ubuntu2~24.04.1" "libatomic1 14.2.0-4ubuntu2~24.04.1"; do
    attendu "L5 chroot : ${p% *}" "$(awk -v n="${p% *}" '$1 == n {print $2}' "$W/chroot.txt")" "${p#* }"
    d=$N3P/${p% *}_${p#* }_amd64.deb
    attendu "L5 sha256 d'index de ${p% *} égal au .deb de N3" "$(awk -v n="${p% *}" '$1 == n {print $4}' "$W/chroot.txt")" "$(test -s "$d" && h256 "$d" || echo absent)"
  done
  echo "## L7 comptes"
  n=$(wc -l < "$W/chroot.txt")
  if [ "$n" -ge 110 ] && [ "$n" -le 160 ]; then attendu "L7 chroot entre 110 et 160 (extrapolation, non bloquant)" oui oui; else attendu "L7 chroot entre 110 et 160 (extrapolation, non bloquant)" "$n" "110 à 160"; fi
  echo "  racine : $(wc -l < "$W/racine.txt") paquets, $(awk '{s += $5} END {print s}' "$W/racine.txt") octets ; chroot : $n paquets, $(awk '{s += $5} END {print s}' "$W/chroot.txt") octets"
  echo "  amorce et racine en commun : $(comm -12 <(awk '{print $1, $2, $3}' "$W/amorce.txt" | sort) <(awk '{print $1, $2, $3}' "$W/racine.txt" | sort) | wc -l)"
  echo "## listes"
  # Écriture si A4 (amorce admise), L1, L3, L4 (codes) et L6 tiennent ; un écart de universe n'empêche pas l'écriture : il
  # bloque T et va à la question
  if [ "$rl" = 0 ] && [ "$rr" = 0 ] && [ "$rc" = 0 ] && [ "$L6KO" = 0 ]; then
    mkdir -p "$LI"
    cp "$W/amorce.txt" "$LI/amorce-noble.txt"; cp "$W/racine.txt" "$LI/racine-noble.txt"; cp "$W/chroot.txt" "$LI/chroot-noble.txt"
    for f in amorce-noble.txt racine-noble.txt chroot-noble.txt; do echo "liste écrite : $LI/$f, $(wc -l < "$LI/$f") lignes, sha256 $(h256 "$LI/$f")"; done
  else
    echo "listes NON écrites (code de L1, L3 ou L4, ou L6 en écart)"
  fi
}

debut=$(date -u +%FT%TZ)
avant=$(git status --porcelain | sort)
REP=$C16/u24-l1-repere-$E
touch "$REP"
T=$(mktemp -p "$C16" u24-l1-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# u24-l1.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum "$0" | cut -c1-16)"
  case $E in amorce) etape_amorce ;; reseau) etape_reseau ;; local) etape_local ;; esac
  if [ -n "$RAC" ]; then
    echo "## L8 racine de l'étape : effacement"
    effacer
    attendu "L8 racine de l'étape effacée" "$(test -e "$RAC" && echo présente || echo absente)" absente
  fi
  echo "## traces (L8)"
  autres=$(find "$C16" -type f -newer "$REP" -not -path "$W/*" -not -path "$T" 2> /dev/null | wc -l)
  attendu "L8 fichiers écrits sous 16/, hors de 16/u24-l1 et du journal brut" "$autres" 0
  nouveaux=$(comm -13 <(printf '%s\n' "$avant") <(git status --porcelain | sort) | awk '{print $2}' | paste -sd' ')
  echo "dépôt, nouveaux chemins : ${nouveaux:-aucun}"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
find "$REP" -delete
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# fin $(date -u +%FT%TZ), code $c" >> "$J"
cat "$J"
exit $c
