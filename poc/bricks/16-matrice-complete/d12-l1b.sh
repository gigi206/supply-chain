#!/usr/bin/env bash
# Brique 16, Debian 12, jalon L1b : liste du chroot bookworm sur deux miroirs (main et bookworm-security), par mmdebstrap
# --simulate de la graine, sans réseau ni sudo. Script frère de d12-l1.sh, qui reste tel quel.
# Prédictions L1b-1 à L1b-13 : resultats/d12-l1b-predictions.md (8dc58b46, retouches b4ae112e). Suite de « Ajouter -security
# (Reco.) » (2026-12-07T11:24:47Z) ; lancement local sous l'accord permanent du 18/11 (script commité, relu, puis lancé).
#   1. entrées revérifiées : celles de L1, plus InRelease (attendu lu dans d12-sante-reseau.log, ligne 20) et Packages.xz
#      (attendu lu ligne 23 et dans l'InRelease) de bookworm-security, sous 16/sante/sec ; base à une source lue par
#      git show 63e9824d, sha256 contrôlé
#   2. racine extraite, trois miroirs file:// (trixie, bookworm, bookworm-security)
#   3. témoin trixie inchangé ; simulation de bookworm avec les deux sources, dans cet ordre
#   4. rapprochement de chaque triplet sur les deux index ; origines des lignes Inst
#   5. source nommée par apt : apt-get download --print-uris <nom>=<version> sur un état apt à part (/tmp/apt-l1b de la
#      racine, statut vide), mêmes sources dans le même ordre ; APT::Sandbox::User=root (espace sans réseau, uid décalé) ;
#      Acquire::Languages=none, comme mmdebstrap (ligne 3147 de la couche 999a0ae4) : les miroirs n'ont pas de Translation-en
# Retouché après la relecture du conseiller (après d2e6ded3) : Acquire::Languages=none ; lignes brutes de --print-uris au journal.
#   6. liste : chaque ligne prise dans l'index du miroir qu'apt nomme ; écrite (remplace debian12/chroot-bookworm.txt) si le
#      témoin, L1b-7, le rapprochement et le geste 5 tiennent
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/l1b (effacé à la fin), du journal et de la liste.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-l1b.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
W=$HOME/.cache/supply-chain-poc/16/l1b
J=$R/resultats/d12-l1b.log
S=$R/debian12/chroot-bookworm.txt
BASE=63e9824d
GR=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
TX=$HOME/.cache/supply-chain-poc/06/rejeu-entrees/s1-06/hote
BW=$HOME/.cache/supply-chain-poc/16/d12/bookworm
SEC=$HOME/.cache/supply-chain-poc/16/sante/sec
PIPE=$R/auto-amorcage/pipelines/builder-sbuild.signee.yaml
TACHE=poc/bricks/07d-deb-go126/deb/construire-deb.signee.yaml
RELEVE=$R/resultats/d12-releve-reseau.log
RSANTE=$R/resultats/d12-sante-reseau.log
SRC_BW="deb [check-valid-until=no] file:///miroir-bookworm bookworm main"
SRC_SEC="deb [check-valid-until=no] file:///miroir-bookworm-security bookworm-security main"
for x in "$J" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$S" "$PIPE" "$TACHE" "$RELEVE" "$RSANTE" "$TX/InRelease" "$TX/Packages.xz" "$BW/InRelease" "$BW/Packages.xz" \
  "$BW/integre" "$SEC/InRelease" "$SEC/Packages.xz" "$SEC/integre"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
xz_attendu() { # InRelease : « sha256 taille » de main/binary-amd64/Packages.xz
  awk '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$1"
}
ns() { unshare --map-auto --map-root-user "$@"; }
miroir() { # suite dossier-source : miroir file:// dans la racine, avec la copie by-hash (comme prefetch-deb, lignes 74 et 75)
  local s=$1 d=$2 m l
  m=$W/racine/miroir-$1/dists/$1
  l=$(xz_attendu "$d/InRelease")
  ns mkdir -p "$m/main/binary-amd64/by-hash/SHA256"
  ns cp "$d/InRelease" "$m/InRelease"
  ns cp "$d/Packages.xz" "$m/main/binary-amd64/Packages.xz"
  ns cp "$d/Packages.xz" "$m/main/binary-amd64/by-hash/SHA256/${l% *}"
  ns chmod -R a+rX "$W/racine/miroir-$1"
}
simuler() { # suite source... : sortie d'apt dans $W/sim-<suite>.out, code renvoyé
  local s=$1; shift
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; s=$2; shift 2
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp \
      mmdebstrap --simulate --mode=root --variant=buildd --debug "$s" "/tmp/cible-$s" "$@"' _ "$W/racine" "$s" "$@" > "$W/sim-$s.out" 2>&1
}
uris() { # geste 5 : URI qu'apt nomme pour chaque « nom=version » de $W/racine/tmp/demandes, dans $W/uris.out, code renvoyé
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp sh -c "set -e; cd /tmp
      a=/tmp/apt-l1b
      mkdir -p \$a/sources.list.d \$a/preferences.d \$a/state/lists/partial \$a/cache/archives/partial
      : > \$a/status; : > \$a/preferences
      printf \"%s\n\" \"\$1\" \"\$2\" > \$a/sources.list
      set -- -o Dir::Etc::SourceList=\$a/sources.list -o Dir::Etc::SourceParts=\$a/sources.list.d \
        -o Dir::Etc::Preferences=\$a/preferences -o Dir::Etc::PreferencesParts=\$a/preferences.d \
        -o Dir::State=\$a/state -o Dir::State::status=\$a/status -o Dir::Cache=\$a/cache \
        -o APT::Architecture=amd64 -o Acquire::Languages=none -o APT::Sandbox::User=root -o Debug::NoLocking=1
      apt-get \"\$@\" update
      echo == URI
      apt-get \"\$@\" download --print-uris \$(cat /tmp/demandes)" _ "$2" "$3"' _ "$W/racine" "$SRC_BW" "$SRC_SEC" > "$W/uris.out" 2>&1
}
inst() { # sortie d'apt : « nom version architecture » des lignes Inst, union triée
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); v = ""; a = ""
         for (i = 3; i <= NF; i++) if (substr($i, 1, 1) == "(") { v = substr($i, 2); break }
         if (match($0, /\[[a-z0-9]+\]\)/)) a = substr($0, RSTART + 1, RLENGTH - 3)
         print n, v, a}' "$1" | sort -u
}
origines() { # sortie d'apt : « nom classe » des lignes Inst, classe = main, security ou les-deux, lue sur l'archive
  # (oldstable ou oldstable-security) du texte entre la version et « [ », quel que soit le libellé qui la précède
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); o = $0; sub(/^[^(]*\([^ ]+ /, "", o); sub(/ \[[a-z0-9]+\]\).*$/, "", o)
         d = (o ~ /\/oldstable(,|$)/); s = (o ~ /\/oldstable-security(,|$)/)
         print n, (d && s ? "les-deux" : (s ? "security" : (d ? "main" : "autre:" o)))}' "$1" | sort -u
}
index() { # Packages.xz : « nom version architecture sha256 taille chemin »
  xz -dc "$1" | awk 'BEGIN {RS = ""; FS = "\n"} {n = v = a = h = z = f = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
        if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^SHA256: /) h = substr($i, 9); if ($i ~ /^Size: /) z = substr($i, 7)
        if ($i ~ /^Filename: /) f = substr($i, 11) }
      print n, v, a, h, z, f}' | sort -u
}
etape() {
  echo "## 1. entrées (L1b-2)"
  local cg man lr lc ir ix bi bx si sx
  cg=$(grep -oE 'sbuild-debian13@sha256:[0-9a-f]{64}' "$TACHE" | head -1); cg=${cg#*sha256:}
  attendu "digest de la graine lu dans $TACHE (ligne 12)" "${cg:0:12}" 627a3614d734
  man=$GR/blobs/sha256/$cg
  attendu "manifeste de la graine : sha256 égal à son nom" "$(h256 "$man")" "$cg"
  read -r lr lc < <(python3 -I -c 'import json, sys; m = json.load(open(sys.argv[1])); print(*[l["digest"][7:] for l in m["layers"]])' "$man")
  attendu "couche racine : sha256 égal à son nom" "$(h256 "$GR/blobs/sha256/$lr")" "$lr"
  attendu "couche du chroot : sha256 égal à son nom" "$(h256 "$GR/blobs/sha256/$lc")" "$lc"
  attendu "couche racine attendue" "${lr:0:8}" 999a0ae4
  ir=$(grep -A1 -m1 -- '- name: inrelease' "$PIPE" | grep -oE '[0-9a-f]{64}')
  attendu "trixie : InRelease égal à celui de la pipeline signée ($PIPE, ligne 21)" "$(h256 "$TX/InRelease")" "$ir"
  ix=$(xz_attendu "$TX/InRelease")
  attendu "trixie : Packages.xz (InRelease)" "$(h256 "$TX/Packages.xz") $(stat -c %s "$TX/Packages.xz")" "$ix"
  bi=$(grep -m1 "sha256 de l'InRelease égal à celui de J1" "$RELEVE" | grep -oE '[0-9a-f]{64}')
  bx=$(grep -m1 '^OK   bookworm : sha256 de Packages.xz' "$RELEVE" | grep -oE '[0-9a-f]{64}')
  attendu "bookworm : InRelease égal au relevé (d12-releve-reseau.log)" "$(h256 "$BW/InRelease")" "$bi"
  attendu "bookworm : Packages.xz égal au relevé" "$(h256 "$BW/Packages.xz")" "$bx"
  attendu "bookworm : Packages.xz (InRelease)" "$(h256 "$BW/Packages.xz") $(stat -c %s "$BW/Packages.xz")" "$(xz_attendu "$BW/InRelease")"
  si=$(grep -m1 "sha256 de l'InRelease :" "$RSANTE" | grep -oE '[0-9a-f]{64}')
  sx=$(grep -m1 '^OK   S1 : sha256 de Packages.xz' "$RSANTE" | grep -oE '[0-9a-f]{64}')
  attendu "bookworm-security : InRelease égal au relevé de santé (d12-sante-reseau.log, ligne 20)" "$(h256 "$SEC/InRelease")" "$si"
  attendu "bookworm-security : Packages.xz égal au relevé de santé (ligne 23)" "$(h256 "$SEC/Packages.xz")" "$sx"
  attendu "bookworm-security : Packages.xz (InRelease)" "$(h256 "$SEC/Packages.xz") $(stat -c %s "$SEC/Packages.xz")" "$(xz_attendu "$SEC/InRelease")"
  echo "bookworm-security : $(grep -cE '^(NotAutomatic|ButAutomaticUpgrades):' "$SEC/InRelease") ligne(s) NotAutomatic ou ButAutomaticUpgrades"
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est extrait"; return; }
  mkdir -p "$W"
  git show "$BASE:$S" > "$W/base.txt" || { arret "lecture de la base $BASE"; return; }
  attendu "base à une source ($BASE) : sha256" "$(h256 "$W/base.txt" | cut -c1-8)" d49db0fb
  echo "## 2. racine et miroirs"
  ns mkdir "$W/racine"
  ns tar -xf "$GR/blobs/sha256/$lr" -C "$W/racine" --exclude='./dev/*' || { arret "extraction de la racine"; return; }
  echo "racine extraite : $(ns find "$W/racine" -xdev | wc -l) entrées ; $(ns chroot "$W/racine" /usr/bin/mmdebstrap --version 2>&1 | head -1)"
  miroir trixie "$TX"; miroir bookworm "$BW"; miroir bookworm-security "$SEC"
  echo "## 3. témoin : trixie"
  local rt rb ru
  simuler trixie "deb [check-valid-until=no] file:///miroir-trixie trixie main"; rt=$?
  attendu "L1b-1 trixie : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/sim-trixie.out" | sed 's/.*: //')" lo
  attendu "L1b-1 trixie : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/sim-trixie.out")" 0
  echo "L1b-3 : le code de sortie fait foi (apt 3 vérifie par sqv, messages différents)"
  attendu "L1b-3 trixie : lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed' "$W/sim-trixie.out")" 0
  attendu "L1b-4 trixie : code de la simulation" "$rt" 0
  [ "$rt" = 0 ] || tail -n 40 "$W/sim-trixie.out"
  inst "$W/sim-trixie.out" > "$W/sim-trixie.txt"
  tar -xOf "$GR/blobs/sha256/$lc" opt/sbuild/trixie-amd64.tar | tar -xOf - ./var/lib/dpkg/status > "$W/status-trixie" \
    || arret "lecture du dpkg/status du chroot de la graine"
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
         for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
           if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
         if (st == "install ok installed") print n, v, a}' "$W/status-trixie" | sort -u > "$W/reel-trixie.txt"
  echo "simulés : $(wc -l < "$W/sim-trixie.txt") ; installés dans le chroot de la graine : $(wc -l < "$W/reel-trixie.txt")"
  comm -3 "$W/sim-trixie.txt" "$W/reel-trixie.txt" | sed 's/^/  diff | /'
  attendu "L1b-5 témoin : différence symétrique" "$(comm -3 "$W/sim-trixie.txt" "$W/reel-trixie.txt" | wc -l)" 0
  attendu "L1b-6 paquets du chroot de la graine" "$(wc -l < "$W/reel-trixie.txt")" 122
  local temoin=$KO
  echo "## 4. bookworm, deux sources"
  simuler bookworm "$SRC_BW" "$SRC_SEC"; rb=$?
  attendu "L1b-1 bookworm : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/sim-bookworm.out" | sed 's/.*: //')" lo
  attendu "L1b-1 bookworm : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/sim-bookworm.out")" 0
  attendu "L1b-3 bookworm : lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed' "$W/sim-bookworm.out")" 0
  attendu "L1b-7 bookworm : code de la simulation" "$rb" 0
  [ "$rb" = 0 ] || tail -n 40 "$W/sim-bookworm.out"
  inst "$W/sim-bookworm.out" > "$W/sim-bookworm.txt"
  echo "lignes Inst (bookworm) : $(grep -c '^Inst ' "$W/sim-bookworm.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/sim-bookworm.out" | sed 's/^/  | /'
  echo "lignes Inst à deux origines (trois premières) :"; grep '^Inst ' "$W/sim-bookworm.out" | grep -E '/oldstable(-security)?, ' | head -3 | sed 's/^/  | /'
  awk '{print $1, $2, $3}' "$W/base.txt" | sort -u > "$W/base-triplets.txt"
  attendu "L1b-8 noms : différence symétrique avec la base" "$(comm -3 <(awk '{print $1}' "$W/sim-bookworm.txt" | sort -u) <(awk '{print $1}' "$W/base-triplets.txt" | sort -u) | wc -l)" 0
  echo "triplets changés (retirés < , ajoutés >) :"; comm -3 "$W/base-triplets.txt" "$W/sim-bookworm.txt" | sed -e 's/^\t/  > /' -e 's/^\([^ ]\)/  < \1/'
  attendu "L1b-9 triplets retirés" "$(comm -23 "$W/base-triplets.txt" "$W/sim-bookworm.txt" | wc -l)" 18
  attendu "L1b-9 triplets ajoutés" "$(comm -13 "$W/base-triplets.txt" "$W/sim-bookworm.txt" | wc -l)" 18
  attendu "L1b-9 noms des triplets changés" "$(comm -3 "$W/base-triplets.txt" "$W/sim-bookworm.txt" | awk '{print $1}' | sort -u | paste -sd' ')" \
    "apt libapt-pkg6.0 liblzma5 libpam-modules libpam-modules-bin libpam-runtime libpam0g libpcre2-8-0 libperl5.36 libssl3 libzstd1 linux-libc-dev patch perl perl-base perl-modules-5.36 xz-utils zlib1g"
  attendu "L1b-11 présent : usrmerge" "$(awk '$1 == "usrmerge"' "$W/sim-bookworm.txt" | wc -l)" 1
  attendu "L1b-11 absent : usr-is-merged" "$(awk '$1 == "usr-is-merged"' "$W/sim-bookworm.txt" | wc -l)" 0
  echo "## 5. rapprochement et origines (L1b-10, L1b-10a)"
  index "$BW/Packages.xz" > "$W/index-main.txt"
  index "$SEC/Packages.xz" > "$W/index-sec.txt"
  awk 'NR == FNR {k[$1 " " $2 " " $3]; next} ($1 " " $2 " " $3) in k' "$W/sim-bookworm.txt" "$W/index-main.txt" | sort -u > "$W/dans-main.txt"
  awk 'NR == FNR {k[$1 " " $2 " " $3]; next} ($1 " " $2 " " $3) in k' "$W/sim-bookworm.txt" "$W/index-sec.txt" | sort -u > "$W/dans-sec.txt"
  local k10=$KO manquants conflits deux
  manquants=$(comm -23 "$W/sim-bookworm.txt" <(cat "$W/dans-main.txt" "$W/dans-sec.txt" | awk '{print $1, $2, $3}' | sort -u) | wc -l)
  deux=$(comm -12 <(awk '{print $1, $2, $3}' "$W/dans-main.txt" | sort -u) <(awk '{print $1, $2, $3}' "$W/dans-sec.txt" | sort -u) | wc -l)
  conflits=$(awk 'NR == FNR {m[$1 " " $2 " " $3] = $4 " " $5; next} (($1 " " $2 " " $3) in m) && m[$1 " " $2 " " $3] != ($4 " " $5)' \
    "$W/dans-main.txt" "$W/dans-sec.txt" | wc -l)
  attendu "L1b-10 triplets absents des deux index" "$manquants" 0
  attendu "L1b-10 triplets dans les deux index, sha256 ou taille différents" "$conflits" 0
  attendu "L1b-10 triplets dans les deux index" "$deux" 8
  attendu "L1b-10 une seule ligne par triplet dans main" "$(wc -l < "$W/dans-main.txt")" "$(awk '{print $1, $2, $3}' "$W/dans-main.txt" | sort -u | wc -l)"
  attendu "L1b-10 une seule ligne par triplet dans -security" "$(wc -l < "$W/dans-sec.txt")" "$(awk '{print $1, $2, $3}' "$W/dans-sec.txt" | sort -u | wc -l)"
  local l10=$((KO - k10))
  origines "$W/sim-bookworm.out" > "$W/origines.txt"
  attendu "L1b-10a une seule classe d'origine par nom" "$(awk '{print $1}' "$W/origines.txt" | uniq -d | wc -l)" 0
  attendu "L1b-10a origines (les-deux main security)" "$(for c in les-deux main security; do awk -v c="$c" '$2 == c' "$W/origines.txt" | wc -l; done | paste -sd' ')" "8 115 18"
  grep ' autre:' "$W/origines.txt" | sed 's/^/  origine non reconnue | /'
  echo "## 6. source nommée par apt (L1b-10b)"
  awk '{print $1 "=" $2}' "$W/sim-bookworm.txt" | ns tee "$W/racine/tmp/demandes" > /dev/null
  uris; ru=$?
  attendu "L1b-1 geste 5 : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/uris.out" | sed 's/.*: //')" lo
  attendu "L1b-1 geste 5 : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/uris.out")" 0
  attendu "L1b-10b code d'apt-get (update puis download --print-uris)" "$ru" 0
  [ "$ru" = 0 ] || tail -n 40 "$W/uris.out"
  # URI décodées (apt peut coder des caractères du chemin en %xx), puis « miroir chemin »
  sed -n '/^== URI$/,$p' "$W/uris.out" | grep -oE "^'file:/+miroir-[a-z-]+/pool/[^']+'" \
    | python3 -I -c 'import sys, urllib.parse; [print(urllib.parse.unquote(l.strip())) for l in sys.stdin]' \
    | sed -E "s#^'file:/+miroir-([a-z-]+)/(pool/[^']+\.deb)'\$#\1 \2#" | sort -u > "$W/uris.txt"
  attendu "L1b-10b lignes d'URI au format attendu (miroir chemin)" "$(awk 'NF != 2 || $2 !~ /^pool\//' "$W/uris.txt" | wc -l)" 0
  echo "lignes brutes après « == URI » (trois premières) :"; sed -n '/^== URI$/,$p' "$W/uris.out" | sed -n '2,4p' | sed 's/^/  | /'
  echo "URI lues : $(wc -l < "$W/uris.txt") ; par miroir : $(awk '{print $1}' "$W/uris.txt" | sort | uniq -c | paste -sd' ')"
  # Ligne de la liste : celle de l'index du miroir qu'apt nomme, appariée par le chemin
  awk 'FILENAME ~ /uris/ {u[$1 " " $2] = 1; next}
       FILENAME ~ /dans-main/ && (("bookworm " $6) in u) {print}
       FILENAME ~ /dans-sec/ && (("bookworm-security " $6) in u) {print}' "$W/uris.txt" "$W/dans-main.txt" "$W/dans-sec.txt" | sort -u > "$W/liste.txt"
  local l5=$KO
  attendu "L1b-10b triplets avec une URI d'apt" "$(awk '{print $1, $2, $3}' "$W/liste.txt" | sort -u | wc -l)" "$(wc -l < "$W/sim-bookworm.txt")"
  attendu "L1b-10b une seule URI par triplet" "$(wc -l < "$W/liste.txt")" "$(wc -l < "$W/sim-bookworm.txt")"
  attendu "L1b-10b URI hors des deux index" "$(( $(wc -l < "$W/uris.txt") - $(wc -l < "$W/liste.txt") ))" 0
  l5=$((KO - l5))
  echo "source des 8 versions égales :"; comm -12 <(awk '{print $1, $2, $3}' "$W/dans-main.txt" | sort -u) <(awk '{print $1, $2, $3}' "$W/dans-sec.txt" | sort -u) \
    | while read -r n v _; do awk -v n="$n" -v v="$v" '$1 == n && $2 == v {print "  " n, v, ($6 ~ /^pool\/updates\//) ? "-security" : "main"}' "$W/liste.txt"
        grep -F "/${n}_" "$W/uris.out" | sed 's/^/    brute | /'; done
  attendu "L1b-10b chemins (pool/updates/main/ pool/main/), prédiction main pour les 8" \
    "$(grep -c ' pool/updates/main/[^ ]*\.deb$' "$W/liste.txt") $(grep -c ' pool/main/[^ ]*\.deb$' "$W/liste.txt")" "18 123"
  echo "## 7. liste (L1b-12)"
  echo "liste :"; awk '{print "  " $1, $2, $3, $6}' "$W/liste.txt"
  local hl
  hl=$(h256 "$W/liste.txt")
  echo "sha256 de la liste : $hl ; seconde issue (-security pour les 8) : e5c1ed862fc625c1688e7de4692ea94e9e786b7e47303a8f6038df5b9fab6f75"
  attendu "L1b-12 sha256 de la liste (prédiction main pour les 8)" "$hl" 66cb6aec7e3036d6f5c7b94a50c75094d3846c177a2485de2989f16b34c7891f
  attendu "L1b-12 somme des tailles" "$(awk '{s += $5} END {print s}' "$W/liste.txt")" 107382124
  if [ "$temoin" = 0 ] && [ "$rb" = 0 ] && [ "$l10" = 0 ] && [ "$ru" = 0 ] && [ "$l5" = 0 ]; then
    cp "$W/liste.txt" "$S"
    echo "liste écrite : $S, $(wc -l < "$S") lignes, sha256 $(h256 "$S") (remplace la base $BASE)"
  else
    echo "liste NON écrite (témoin, L1b-7, L1b-10 ou geste 5 en écart)"
  fi
}
debut=$(date -u +%FT%TZ)
avant=$(git status --porcelain | sort)
sec_avant="$(h256 "$SEC/InRelease") $(h256 "$SEC/Packages.xz")"
touch "$HOME/.cache/supply-chain-poc/16/l1b-repere"
T=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" d12-l1b-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# d12-l1b.sh, $debut, $(git rev-parse --short=8 HEAD)"
  etape
  echo "## 8. traces (L1b-13)"
  autres=$(find "$HOME/.cache/supply-chain-poc/16" "$GR" "$TX" -type f -newer "$HOME/.cache/supply-chain-poc/16/l1b-repere" \
    -not -path "$W/*" -not -path "$T" 2> /dev/null | wc -l)
  attendu "L1b-13 fichiers écrits sous 16/ et les dossiers d'entrée, hors de 16/l1b et du journal brut" "$autres" 0
  attendu "L1b-13 16/sante/sec inchangé (InRelease, Packages.xz)" "$(h256 "$SEC/InRelease") $(h256 "$SEC/Packages.xz")" "$sec_avant"
  nouveaux=$(comm -13 <(printf '%s\n' "$avant") <(git status --porcelain | sort) | awk '{print $2}' | paste -sd' ')
  echo "dépôt, chemins nouveaux ou modifiés : ${nouveaux:-aucun}"
  if [ -e "$W" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/l1b" -delete || echo "  find : code $?"
  fi
  attendu "L1b-13 dossier 16/l1b effacé" "$(test -e "$W" && echo présent || echo absent)" absent
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
find "$HOME/.cache/supply-chain-poc/16/l1b-repere" -delete
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
