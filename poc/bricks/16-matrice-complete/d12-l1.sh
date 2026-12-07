#!/usr/bin/env bash
# Brique 16, Debian 12, jalon L1 : liste du chroot bookworm par mmdebstrap --simulate de la graine, sans réseau ni sudo.
# Prédictions L1-1 à L1-11 : resultats/d12-l1-predictions.md (ef4dd688). Accord : « Sans crochet (usrmerge) »,
# 2026-12-07T10:39:02Z (script écrit, commité, relu par le conseiller, puis lancé).
#   1. entrées revérifiées : couches 999a0ae4 (racine) et afb00709 (chroot trixie) de la graine 627a3614, digests lus dans
#      construire-deb.signee.yaml et le manifeste en cache ; index de trixie (InRelease attendu lu dans la pipeline signée du
#      constructeur) et de bookworm (InRelease et Packages.xz attendus lus dans d12-releve-reseau.log)
#   2. racine extraite (sans ./dev, remplacé par un montage de /dev de l'hôte), deux miroirs file:// copiés dedans
#   3. simulation dans unshare -n (aucune interface hors lo) puis chroot : mmdebstrap --simulate --mode=root --variant=buildd
#      --debug, sans crochet, cible /tmp/cible-<suite> neuve ; lignes « Inst » d'apt
#   4. témoin : ensemble simulé de trixie égal aux paquets installés du chroot de 627a3614 ; sinon, aucune liste écrite
#   5. bookworm : liste au format de 06-deb-sbuild/builder/paquets.txt, écrite si L1-5, L1-7 et L1-9 tiennent
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/l1 (effacé à la fin), du journal et de la liste.
# Retouché après la relecture du conseiller (après 71b97e83) : architecture lue sans ancre de fin de ligne ; nombre de lignes
# Inst et trois premières au journal ; umask 022 et miroirs lisibles par tous ; L1-1 sur les lignes Get/Hit/Ign/Err en
# http(s) (motif de construire-deb, ligne 73) ; L1-11 borné à 16/ et aux dossiers d'entrée ; le code de sortie fait foi pour L1-3.
# Passage 1 (2026-12-07T10:47:56Z, resultats/d12-l1-passage1.log) : témoin tenu, L1-10 en écart (141), liste non écrite parce que
# le script exigeait 0 écart, au-delà des prédictions ; condition d'écriture ramenée au témoin, à L1-7 et à L1-9.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-l1.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
W=$HOME/.cache/supply-chain-poc/16/l1
J=$R/resultats/d12-l1.log
S=$R/debian12/chroot-bookworm.txt
GR=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
TX=$HOME/.cache/supply-chain-poc/06/rejeu-entrees/s1-06/hote
BW=$HOME/.cache/supply-chain-poc/16/d12/bookworm
PIPE=$R/auto-amorcage/pipelines/builder-sbuild.signee.yaml
TACHE=poc/bricks/07d-deb-go126/deb/construire-deb.signee.yaml
RELEVE=$R/resultats/d12-releve-reseau.log
for x in "$J" "$S" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$PIPE" "$TACHE" "$RELEVE" "$TX/InRelease" "$TX/Packages.xz" "$BW/InRelease" "$BW/Packages.xz" "$BW/integre"; do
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
simuler() { # suite : sortie d'apt dans $W/sim-<suite>.out, code renvoyé
  local s=$1
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; s=$2
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp \
      mmdebstrap --simulate --mode=root --variant=buildd --debug "$s" "/tmp/cible-$s" \
      "deb [check-valid-until=no] file:///miroir-$s $s main"' _ "$W/racine" "$s" > "$W/sim-$s.out" 2>&1
}
inst() { # sortie d'apt : « nom version architecture » des lignes Inst, union triée
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); v = ""; a = ""
         for (i = 3; i <= NF; i++) if (substr($i, 1, 1) == "(") { v = substr($i, 2); break }
         if (match($0, /\[[a-z0-9]+\]\)/)) a = substr($0, RSTART + 1, RLENGTH - 3)
         print n, v, a}' "$1" | sort -u
}
installes() { # fichier status : « nom version architecture » des paquets install ok installed
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; a = ""; st = ""
         for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
           if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^Status: /) st = substr($i, 9) }
         if (st == "install ok installed") print n, v, a}' "$1" | sort -u
}
etape() {
  echo "## 1. entrées (L1-2)"
  local cg man lr lc ir ix bi bx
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
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est extrait"; return; }
  echo "## 2. racine et miroirs"
  mkdir -p "$W"
  ns mkdir "$W/racine"
  ns tar -xf "$GR/blobs/sha256/$lr" -C "$W/racine" --exclude='./dev/*' || { arret "extraction de la racine"; return; }
  echo "racine extraite : $(ns find "$W/racine" -xdev | wc -l) entrées ; $(ns chroot "$W/racine" /usr/bin/mmdebstrap --version 2>&1 | head -1)"
  miroir trixie "$TX"; miroir bookworm "$BW"
  echo "## 3. témoin : trixie"
  local rt rb
  simuler trixie; rt=$?
  grep -m1 '^interfaces de l espace' "$W/sim-trixie.out"
  attendu "L1-1 trixie : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/sim-trixie.out" | sed 's/.*: //')" lo
  attendu "L1-1 trixie : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/sim-trixie.out")" 0
  echo "L1-3 : le code de sortie fait foi (apt 3 vérifie par sqv, messages différents)"
  attendu "L1-3 trixie : lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed' "$W/sim-trixie.out")" 0
  attendu "L1-4 trixie : code de la simulation" "$rt" 0
  [ "$rt" = 0 ] || tail -n 40 "$W/sim-trixie.out"
  inst "$W/sim-trixie.out" > "$W/sim-trixie.txt"
  echo "lignes Inst (trixie) : $(grep -c '^Inst ' "$W/sim-trixie.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/sim-trixie.out" | sed 's/^/  | /'
  echo "architectures lues (trixie) : $(awk '{print $3}' "$W/sim-trixie.txt" | sort | uniq -c | paste -sd' ')"
  tar -xOf "$GR/blobs/sha256/$lc" opt/sbuild/trixie-amd64.tar | tar -xOf - ./var/lib/dpkg/status > "$W/status-trixie" \
    || arret "lecture du dpkg/status du chroot de la graine"
  installes "$W/status-trixie" > "$W/reel-trixie.txt"
  echo "simulés : $(wc -l < "$W/sim-trixie.txt") ; installés dans le chroot de la graine : $(wc -l < "$W/reel-trixie.txt")"
  echo "simulés seulement :"; comm -23 "$W/sim-trixie.txt" "$W/reel-trixie.txt" | sed 's/^/  /'
  echo "installés seulement :"; comm -13 "$W/sim-trixie.txt" "$W/reel-trixie.txt" | sed 's/^/  /'
  attendu "L1-5 témoin : différence symétrique" "$(comm -3 "$W/sim-trixie.txt" "$W/reel-trixie.txt" | wc -l)" 0
  attendu "L1-6 paquets du chroot de la graine" "$(wc -l < "$W/reel-trixie.txt")" 122
  local temoin=$KO
  echo "## 4. bookworm"
  simuler bookworm; rb=$?
  attendu "L1-1 bookworm : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/sim-bookworm.out" | sed 's/.*: //')" lo
  attendu "L1-1 bookworm : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/sim-bookworm.out")" 0
  attendu "L1-3 bookworm : lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed' "$W/sim-bookworm.out")" 0
  attendu "L1-7 bookworm : code de la simulation" "$rb" 0
  [ "$rb" = 0 ] || tail -n 40 "$W/sim-bookworm.out"
  inst "$W/sim-bookworm.out" > "$W/sim-bookworm.txt"
  echo "lignes Inst (bookworm) : $(grep -c '^Inst ' "$W/sim-bookworm.out") ; les trois premières :"; grep -m3 '^Inst ' "$W/sim-bookworm.out" | sed 's/^/  | /'
  local p
  for p in usrmerge libfile-find-rule-perl perl; do attendu "L1-8 présent : $p" "$(awk -v p="$p" '$1 == p' "$W/sim-bookworm.txt" | wc -l)" 1; done
  attendu "L1-8 absent : usr-is-merged" "$(awk '$1 == "usr-is-merged"' "$W/sim-bookworm.txt" | wc -l)" 0
  xz -dc "$BW/Packages.xz" | awk 'BEGIN {RS = ""; FS = "\n"} {n = v = a = h = z = f = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10)
        if ($i ~ /^Architecture: /) a = substr($i, 15); if ($i ~ /^SHA256: /) h = substr($i, 9); if ($i ~ /^Size: /) z = substr($i, 7)
        if ($i ~ /^Filename: /) f = substr($i, 11) }
      print n, v, a, h, z, f}' | sort -u > "$W/index-bookworm.txt"
  awk 'NR == FNR {k[$1 " " $2 " " $3]; next} ($1 " " $2 " " $3) in k' "$W/sim-bookworm.txt" "$W/index-bookworm.txt" | sort -u > "$W/liste.txt"
  local k9=$KO
  attendu "L1-9 paquets simulés absents de l'index de bookworm (seule source : main au 05/11)" \
    "$(( $(wc -l < "$W/sim-bookworm.txt") - $(awk '{print $1, $2, $3}' "$W/liste.txt" | sort -u | wc -l) ))" 0
  attendu "L1-9 une seule ligne d'index par paquet" "$(wc -l < "$W/liste.txt")" "$(wc -l < "$W/sim-bookworm.txt")"
  local l9=$((KO - k9))
  local n
  n=$(wc -l < "$W/sim-bookworm.txt")
  echo "paquets simulés pour bookworm : $n"
  if [ "$n" -ge 110 ] && [ "$n" -le 140 ]; then attendu "L1-10 entre 110 et 140" oui oui; else attendu "L1-10 entre 110 et 140" "$n" "110 à 140"; fi
  echo "liste :"; awk '{print "  " $1, $2, $3}' "$W/liste.txt"
  # Écriture selon les prédictions (L1-5 et L1-7) et l'en-tête (L1-9) : L1-10, borne extrapolée, ne bloque pas (passage 1)
  if [ "$temoin" = 0 ] && [ "$rb" = 0 ] && [ "$l9" = 0 ]; then
    mkdir -p "${S%/*}"
    cp "$W/liste.txt" "$S"
    echo "liste écrite : $S, $(wc -l < "$S") lignes, sha256 $(h256 "$S")"
  else
    echo "liste NON écrite (témoin, L1-7 ou L1-9 en écart)"
  fi
}
debut=$(date -u +%FT%TZ)
avant=$(git status --porcelain | sort)
touch "$HOME/.cache/supply-chain-poc/16/l1-repere"
T=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" d12-l1-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# d12-l1.sh, $debut, $(git rev-parse --short=8 HEAD)"
  etape
  echo "## 5. traces (L1-11)"
  autres=$(find "$HOME/.cache/supply-chain-poc/16" "$GR" "$TX" -type f -newer "$HOME/.cache/supply-chain-poc/16/l1-repere" \
    -not -path "$W/*" -not -path "$T" 2> /dev/null | wc -l)
  attendu "L1-11 fichiers écrits sous 16/ et les dossiers d'entrée, hors de 16/l1 et du journal brut" "$autres" 0
  nouveaux=$(comm -13 <(printf '%s\n' "$avant") <(git status --porcelain | sort) | awk '{print $2}' | paste -sd' ')
  echo "dépôt, nouveaux chemins : ${nouveaux:-aucun}"
  if [ -e "$W" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/l1" -delete || echo "  find : code $?"
  fi
  attendu "L1-11 dossier 16/l1 effacé" "$(test -e "$W" && echo présent || echo absent)" absent
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
find "$HOME/.cache/supply-chain-poc/16/l1-repere" -delete
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
