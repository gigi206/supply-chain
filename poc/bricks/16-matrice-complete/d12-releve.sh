#!/usr/bin/env bash
# Brique 16, Debian 12 : premier relevé de l'index de bookworm. Prédictions R1 à R12 et critère du Go de Debian :
# resultats/d12-releve-predictions.md (ade5ca58, retouché en dde504bb). Accord nommé : « Lancer le relevé (Reco.) »,
# 2026-12-07T09:49:21Z. Hôte seul : snapshot.debian.org, quatre fichiers, huit requêtes au plus, aucun .deb.
#   main au 20261105T000000Z (instantané des pipelines signées en service) : InRelease, main/binary-amd64/Packages.xz ;
#   bookworm-backports au 20261207T000000Z : InRelease, main/binary-amd64/Packages.xz (si l'InRelease est servi et signé).
# curl sans -L : une redirection suivie au plus, vers le même hôte seulement (geste de lire() de j1-releve.sh).
# Clés : les trois .asc gardés par J2, importés dans un dossier gpg neuf ; empreintes primaires comparées à j2-reseau.log
# (lues dans le fichier) avant tout gpgv. Statuts de gpgv : VALIDSIG, NO_PUBKEY, ERRSIG, BADSIG et identifiants seulement.
# Rien n'est écrit dans le cluster, Zot, Forgejo ni les VM. Un seul passage.
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-releve.sh
set -uo pipefail
export LC_ALL=C
R=poc/bricks/16-matrice-complete
J=$R/resultats/d12-releve.log
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
HOTE=snapshot.debian.org
SNAP_MAIN=20261105T000000Z
SNAP_BPO=20261207T000000Z
BASE=https://$HOTE/archive/debian
D=$HOME/.cache/supply-chain-poc/16/d12
G=$HOME/.cache/supply-chain-poc/16/j2/d12-gnupg
K=$HOME/.cache/supply-chain-poc/16/j2/reseau
J1_INRELEASE=$HOME/.cache/supply-chain-poc/16/j1/index/debian12-InRelease
J2_LOG=$R/resultats/j2-reseau.log
V=poc/bricks/07d-deb-go126/packaging/verrou-deb.txt
for x in "$D" "$G"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$K/archive-key-12.asc" "$K/archive-key-13.asc" "$K/release-12.asc" "$J1_INRELEASE" "$J2_LOG" "$V"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
mkdir -p "$D"
mkdir -m 700 "$G"
: > "$D/curl-err.txt"; : > "$D/hotes.txt"
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
ge() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$2" ]; }   # $1 >= $2 (versions amont)
amont() { local v=${1#*:}; echo "${v%%-*}"; }                                # sans époque ni révision Debian
champ() { # paquet champ fichier-Packages : valeur du champ pour chaque strophe du paquet
  awk -v p="$1" -v c="$2" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ "^Package: ") n = substr($i, 10); if (index($i, c ": ") == 1) v = substr($i, length(c) + 3) } if (n == p) print v}' "$3"
}
lire() { # $1 = URL HTTPS, $2 = fichier, $3 = délai (s) ; une redirection suivie au plus, vers le même hôte seulement
  local u=$1 o=$2 t=$3 h c l lh
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$D/hotes.txt"
  read -r c l < <(curl -sS --proto '=https' --max-time "$t" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$D/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"
        echo "$lh" >> "$D/hotes.txt"
        read -r c l < <(curl -sS --proto '=https' --max-time "$t" -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>>"$D/curl-err.txt" || echo "000 -")
        lh=${l#https://}; lh=${lh%%/*}
        case "$c" in 3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie" ;; *) echo "  code après la redirection : $c" ;; esac
      else
        echo "  $u : $c vers l'hôte ${lh:-?}, non suivie"
      fi ;;
    *) echo "  $u : $c" ;;
  esac
  [ "$c" = 200 ]
}
statuts() { # fichier InRelease : statuts de gpgv, identifiants seulement (jamais GOODSIG ni uid)
  gpgv --homedir "$G" --keyring "$G/cles.gpg" --status-fd 1 "$1" 2>/dev/null | awk '
    $2 == "VALIDSIG" {print "VALIDSIG", $3, $4, "clé principale", $NF; next}
    $2 == "NO_PUBKEY" || $2 == "ERRSIG" || $2 == "BADSIG" {print $2, $3}'
}
index_xz() { # $1 = InRelease vérifié, $2 = base de l'URL de la suite, $3 = dossier ; contrôle sha256 et taille, décompresse
  local l h s
  l=$(awk '/^SHA256:/ {f = 1; next} /^[A-Z]/ {f = 0} f && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$1")
  h=${l% *}; s=${l#* }
  if lire "$2/main/binary-amd64/Packages.xz" "$3/Packages.xz" 300; then
    attendu "$(basename "$3") : sha256 de Packages.xz (InRelease)" "$(sha256sum < "$3/Packages.xz" | cut -c1-64)" "$h"
    attendu "$(basename "$3") : taille de Packages.xz (InRelease)" "$(stat -c %s "$3/Packages.xz")" "$s"
    [ "$(sha256sum < "$3/Packages.xz" | cut -c1-64)" = "$h" ] && xz -dc "$3/Packages.xz" > "$3/Packages"
  else
    attendu "$(basename "$3") : Packages.xz servi" non oui
  fi
}
go_paquets() { # fichier Packages : Package, Version, Depends des paquets golang-go et golang-X.Y-go
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; d = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10); if ($i ~ /^Depends: /) d = substr($i, 10) } if (n ~ /^golang-go$/ || n ~ /^golang-[0-9][0-9.]*-go$/) print n "\t" v "\t" d}' "$1" | sort -V
}
debut=$(date -u +%FT%TZ)
{
echo "# d12-releve.sh, $debut, $(git rev-parse --short=8 HEAD)"
echo "## clés (reprises de J2, dossier gpg neuf)"
for n in archive-key-12 archive-key-13 release-12; do
  gpg --homedir "$G" --no-default-keyring --keyring "$G/cles.gpg" --batch --quiet --import "$K/$n.asc" 2>/dev/null || echo "KO   import $n.asc"
done
e=$(gpg --homedir "$G" --no-default-keyring --keyring "$G/cles.gpg" --with-colons --fingerprint 2>/dev/null | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}' | sort | paste -sd' ')
a=$(sed -n 21,23p "$J2_LOG" | grep -o 'clé principale [0-9A-F]*' | awk '{print $3}' | sort -u | paste -sd' ')
attendu "attendus lus dans j2-reseau.log (lignes 21 à 23) : trois empreintes" "$(wc -w <<<"$a" | tr -d ' ')" 3
attendu "empreintes primaires recalculées (R3)" "$e" "$a"
REL=$(sed -n 19p "$J2_LOG" | grep -oE '[0-9A-F]{40}$')   # clé « release 12 », ligne 19 de j2-reseau.log
attendu "clé « release 12 » lue dans j2-reseau.log (ligne 19), parmi les trois" "$(grep -cw "${REL:-x}" <<<"$a")" 1
ARCH=$(tr ' ' '\n' <<<"$a" | grep -vx "${REL:-x}" | sort | paste -sd' ')   # les deux clés « archive »
echo "## bookworm, main, $SNAP_MAIN"
M=$D/bookworm; mkdir -p "$M"
if lire "$BASE/$SNAP_MAIN/dists/bookworm/InRelease" "$M/InRelease" 30; then
  attendu "bookworm : sha256 de l'InRelease égal à celui de J1 (R2)" "$(sha256sum < "$M/InRelease" | cut -c1-64)" "$(sha256sum < "$J1_INRELEASE" | cut -c1-64)"
  statuts "$M/InRelease" | tee "$M/statuts.txt" | sed 's/^/  /'
  attendu "bookworm : signataires valides, clés principales (R3)" "$(awk '$1 == "VALIDSIG" {print $NF}' "$M/statuts.txt" | sort -u | paste -sd' ')" "$a"
  attendu "bookworm : statuts autres que VALIDSIG" "$(grep -vc '^VALIDSIG' "$M/statuts.txt")" 0
  echo "  $(grep -E '^(Suite|Codename|Version|Date|Valid-Until):' "$M/InRelease" | paste -sd';')"
  [ "$KO" = 0 ] && index_xz "$M/InRelease" "$BASE/$SNAP_MAIN/dists/bookworm" "$M"
else
  attendu "bookworm : InRelease servi" non oui
fi
echo "## bookworm-backports, $SNAP_BPO"
B=$D/bookworm-backports; mkdir -p "$B"; BPO=non
if lire "$BASE/$SNAP_BPO/dists/bookworm-backports/InRelease" "$B/InRelease" 30; then
  statuts "$B/InRelease" | tee "$B/statuts.txt" | sed 's/^/  /'
  sb=$(awk '$1 == "VALIDSIG" {print $NF}' "$B/statuts.txt" | sort -u | paste -sd' ')
  hors=0; for k in $sb; do grep -qw "$k" <<<"$a" || hors=$((hors + 1)); done
  attendu "bookworm-backports : au moins un signataire valide, aucun hors des trois clés" "$([ -n "$sb" ] && echo oui || echo non),$hors" "oui,0"
  attendu "bookworm-backports : statuts autres que VALIDSIG" "$(grep -vc '^VALIDSIG' "$B/statuts.txt")" 0
  echo "  $(grep -E '^(Suite|Codename|Version|Date|Valid-Until):' "$B/InRelease" | paste -sd';')"
  echo "  sha256 de l'InRelease : $(sha256sum < "$B/InRelease" | cut -c1-64)"
  if [ -n "$sb" ] && [ "$hors" = 0 ]; then
    BPO=oui
    [ "$sb" = "$ARCH" ] && grep -q '^Valid-Until:' "$B/InRelease" && verdict R5 tenue || verdict R5 "non tenue (signataires : $sb ; Valid-Until : $(grep -c '^Valid-Until:' "$B/InRelease"))"
    index_xz "$B/InRelease" "$BASE/$SNAP_BPO/dists/bookworm-backports" "$B"
  fi
else
  verdict R5 "non tenue : InRelease des rétroportages non servi (résultat, pas un échec)"
fi
echo "## hôtes joints (R1)"
sort "$D/hotes.txt" | uniq -c | sed 's/^/  /'
attendu "hôtes joints : $HOTE seul" "$(sort -u "$D/hotes.txt" | paste -sd' ')" "$HOTE"
echo "  lignes d'erreur de curl : $(wc -l < "$D/curl-err.txt")"
grep -oE 'https?://[A-Za-z0-9.-]+|host [A-Za-z0-9.-]+|resolve host: [A-Za-z0-9.-]+' "$D/curl-err.txt" | sort | uniq -c | sed 's/^/  /'
[ "$(sort -u "$D/hotes.txt" | paste -sd' ')" = "$HOTE" ] && [ ! -s "$D/curl-err.txt" ] && verdict R1 tenue || verdict R1 "non tenue"
if [ "$KO" != 0 ] || [ ! -s "$M/Packages" ]; then
  echo "ARRÊT : clés, signatures ou index non conformes ($KO écart(s)) ; index non lus"
else
  [ "$(sha256sum < "$M/InRelease" | cut -c1-64)" = "$(sha256sum < "$J1_INRELEASE" | cut -c1-64)" ] && verdict R2 tenue
  verdict R3 tenue
  verdict R4 tenue
  echo "## Go, main ($SNAP_MAIN)"
  go_paquets "$M/Packages" | tee "$D/go-main.tsv" | sed 's/^/  /'
  echo "## Go, rétroportages ($SNAP_BPO)"
  if [ -s "$B/Packages" ]; then go_paquets "$B/Packages" | tee "$D/go-bpo.tsv" | sed 's/^/  /'; else echo "  non lus"; : > "$D/go-bpo.tsv"; fi
  # R6 : branche de golang-go dans main, et plus haute version des golang-X.Y-go de main
  dgo=$(awk -F'\t' '$1 == "golang-go" {print $3}' "$D/go-main.tsv" | grep -oE 'golang-[0-9][0-9.]*-go' | head -1)
  hm=$(awk -F'\t' '$1 != "golang-go" {print $2}' "$D/go-main.tsv" | while read -r x; do amont "$x"; done | sort -V | tail -1)
  echo "golang-go de main dépend de : ${dgo:-?} ; plus haute version de golang-X.Y-go dans main : ${hm:-aucune}"
  db=${dgo#golang-}; db=${db%-go}
  [ -n "$dgo" ] && ! ge "$db" 1.24 && { [ -z "$hm" ] || ! ge "$hm" 1.24; } && verdict R6 tenue || verdict R6 "non tenue (branche ${dgo:-?}, plus haute ${hm:-aucune})"
  hb=$(awk -F'\t' '$1 != "golang-go" {print $2}' "$D/go-bpo.tsv" | while read -r x; do amont "$x"; done | sort -V | tail -1)
  echo "plus haute version de golang-X.Y-go dans les rétroportages : ${hb:-aucune}"
  [ -s "$B/Packages" ] && { [ -z "$hb" ] || ! ge "$hb" 1.26.11; } && verdict R7 tenue || verdict R7 "non tenue (plus haute ${hb:-aucune} ; rétroportages lus : $BPO)"
  # Critère : ligne 3 si une version de la branche 1.26 >= 1.26.11 ; sinon 4 si >= 1.27 ; sinon 2 si >= 1.24 ; sinon 1
  toutes=$(cat "$D/go-main.tsv" "$D/go-bpo.tsv" | awk -F'\t' '$1 != "golang-go" {print $2}' | while read -r x; do amont "$x"; done | sort -V -u)
  ligne=1
  for x in $toutes; do ge "$x" 1.24 && [ "$ligne" -lt 2 ] && ligne=2; done
  for x in $toutes; do ge "$x" 1.27 && [ "$ligne" -lt 4 ] && ligne=4; done
  for x in $toutes; do ge "$x" 1.26.11 && ! ge "$x" 1.27 && ligne=3; done
  echo "versions amont de golang-X.Y-go lues : $(paste -sd' ' <<<"$toutes")"
  echo "CRITÈRE : ligne $ligne du tableau"
  { [ "$ligne" = 1 ] || [ "$ligne" = 2 ]; } && verdict R8 tenue || verdict R8 "non tenue (ligne $ligne)"
  echo "## outils de la chaîne, main ($SNAP_MAIN)"
  for p in nodejs debhelper apt gpgv; do echo "  $p : $(champ "$p" Version "$M/Packages" | paste -sd' ')"; done
  [ -n "$(champ nodejs Version "$M/Packages")" ] && verdict R9 tenue || verdict R9 "non tenue (nodejs absent)"
  dh=$(champ debhelper Version "$M/Packages" | while read -r x; do amont "$x"; done | sort -V | tail -1)
  [ -n "$dh" ] && ge "$dh" 13 && verdict R10 tenue || verdict R10 "non tenue (debhelper ${dh:-absent})"
  echo "## verrou de trixie ($V) face à main de bookworm ($SNAP_MAIN)"
  grep -v '^#' "$V" | grep . | awk '{print $1}' | sort -u > "$D/verrou-noms"
  awk 'BEGIN {RS = ""; FS = "\n"} {for (i = 1; i <= NF; i++) if ($i ~ /^Package: /) print substr($i, 10)}' "$M/Packages" | sort -u > "$D/main-noms"
  awk 'BEGIN {RS = ""; FS = "\n"} {f = ""; h = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Filename: /) f = substr($i, 11); if ($i ~ /^SHA256: /) h = substr($i, 9) } if (f != "") print f, h}' "$M/Packages" | sort -u > "$D/main-chemins"
  grep -v '^#' "$V" | grep . | awk '{print $6, $4}' | sort -u > "$D/verrou-chemins"
  nv=$(wc -l < "$D/verrou-noms"); np=$(comm -12 "$D/verrou-noms" "$D/main-noms" | wc -l); na=$(comm -23 "$D/verrou-noms" "$D/main-noms" | wc -l)
  ni=$(comm -12 "$D/verrou-chemins" "$D/main-chemins" | wc -l)
  echo "noms du verrou : $nv ; présents dans main : $np ; absents : $na ; lignes identiques (chemin et sha256) : $ni"
  echo "noms absents :"; comm -23 "$D/verrou-noms" "$D/main-noms" | sed 's/^/  /'
  echo "lignes identiques :"; comm -12 "$D/verrou-chemins" "$D/main-chemins" | awk '{print "  " $1}'
  [ "$na" -ge 1 ] && verdict R11 tenue || verdict R11 "non tenue (0 absent)"
  [ "$ni" -le 10 ] && verdict R12 tenue || verdict R12 "non tenue ($ni lignes identiques)"
fi
echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$D/brut.log" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$D/brut.log" > "$J"
c=0; grep -q '^KO   ' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
