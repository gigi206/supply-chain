#!/usr/bin/env bash
# Brique 16, Debian 12 : relevé de santé de bookworm et de nodejs 18 (S1 à S4). Plan et prédictions P1 à P7 :
# resultats/d12-sante-predictions.md (8543c219, retouché en 484241e1). Accord nommé : « Relevé S1-S4 (Reco.) »,
# 2026-12-07T11:05:37Z. Deux hôtes : snapshot.debian.org et nodejs.org ; six requêtes au plus (une redirection chacune,
# vers le même hôte) :
#   S1  archive/debian-security au 20261207T000000Z : dists/bookworm-security/InRelease, main/binary-amd64/Packages.xz
#   S2  debian-security-support : depuis -security s'il y est plus récent que main (sha256 du Packages signé de S1),
#       sinon depuis archive/debian au 20261105T000000Z (sha256 de l'index de main, vérifié par d12-releve.sh)
#   S3  distro-info-data : même règle
#   S4  nodejs.org/dist/index.json (non signé : dates seulement)
# Clés : les trois *-security-automatic.asc de la racine de la graine 627a3614 (couche 999a0ae4), sha256 comparés à
# auto-amorcage/v-lectures.log (lignes 42, 45, 48), importées dans un dossier gpg neuf. Arrêt par requête : un écart de
# S1 n'annule ni S2 ni S3 (alors pris dans main, notés « peut-être périmés »), ni S4.
# curl sans -L ; statuts de gpgv : identifiants seulement. Rien n'est écrit dans le cluster, Zot, Forgejo ni les VM.
# Le dossier ~/.cache/supply-chain-poc/16/sante est gardé jusqu'aux questions de verdict, puis effacé (P7 jugée alors).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-sante.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
SNAP_MAIN=20261105T000000Z
SNAP_SEC=20261207T000000Z
BASE_MAIN=https://snapshot.debian.org/archive/debian/$SNAP_MAIN
BASE_SEC=https://snapshot.debian.org/archive/debian-security/$SNAP_SEC
NODE=https://nodejs.org/dist/index.json
S=$HOME/.cache/supply-chain-poc/16/sante
D=$S                                   # lire() écrit hotes.txt, curl-err.txt et non-suivies.txt sous $D
G=$S/gnupg
M=$HOME/.cache/supply-chain-poc/16/d12/bookworm
GR=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
TACHE=poc/bricks/07d-deb-go126/deb/construire-deb.signee.yaml
VLEC=$R/auto-amorcage/v-lectures.log
J=$R/resultats/d12-sante.log
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
test ! -e "$S" || { echo "existe déjà : $S"; exit 1; }
for x in "$M/Packages" "$M/integre" "$TACHE" "$VLEC"; do test -s "$x" || { echo "absent ou vide : $x"; exit 1; }; done
for x in curl gpg gpgv dpkg-deb dpkg xz python3 sha256sum; do command -v "$x" > /dev/null || { echo "outil absent : $x"; exit 1; }; done
N=0; KO=0; REQ=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
h256() { sha256sum < "$1" | cut -c1-64; }
champ() { # paquet champ fichier-Packages : valeur du champ pour chaque strophe du paquet
  awk -v p="$1" -v c="$2" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ "^Package: ") n = substr($i, 10); if (index($i, c ": ") == 1) v = substr($i, length(c) + 3) } if (n == p) print v}' "$3"
}
lire() { # $1 = URL HTTPS, $2 = fichier, $3 = délai (s) ; une redirection suivie au plus, vers le même hôte seulement
  local u=$1 o=$2 t=$3 h c l lh
  REQ=$((REQ + 1))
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
        case "$c" in
          3??) echo "  code après la redirection : $c, vers l'hôte ${lh:-?}, non suivie"; echo "${lh:-?}" >> "$D/non-suivies.txt" ;;
          *) echo "  code après la redirection : $c" ;;
        esac
      else
        echo "  $u : $c vers l'hôte ${lh:-?}, non suivie"; echo "${lh:-?}" >> "$D/non-suivies.txt"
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
plus_recent() { dpkg --compare-versions "$1" gt "$2"; }   # $1 > $2 (versions Debian)
S1_OK=non; SEC_P=$S/sec/Packages
etape_cles() {
  echo "## clés : *-security-automatic.asc de la racine de la graine"
  local cg man lr n v k0=$KO
  cg=$(grep -oE 'sbuild-debian13@sha256:[0-9a-f]{64}' "$TACHE" | head -1); cg=${cg#*sha256:}
  attendu "digest de la graine lu dans $TACHE" "${cg:0:12}" 627a3614d734
  man=$GR/blobs/sha256/$cg
  attendu "manifeste de la graine : sha256 égal à son nom" "$(h256 "$man")" "$cg"
  lr=$(python3 -I -c 'import json, sys; m = json.load(open(sys.argv[1])); print(m["layers"][0]["digest"][7:])' "$man")
  attendu "couche racine attendue" "${lr:0:8}" 999a0ae4
  attendu "couche racine : sha256 égal à son nom" "$(h256 "$GR/blobs/sha256/$lr")" "$lr"
  mkdir -p "$S/cles"; mkdir -m 700 "$G"
  for n in bullseye bookworm trixie; do
    tar -xOf "$GR/blobs/sha256/$lr" "./etc/apt/trusted.gpg.d/debian-archive-$n-security-automatic.asc" > "$S/cles/$n.asc"
    v=$(grep -m1 "trusted.gpg.d/debian-archive-$n-security-automatic.asc " "$VLEC" | awk '{print $NF}')
    attendu "$n-security : sha256 égal à v-lectures.log" "$(h256 "$S/cles/$n.asc")" "${v:-absent}"
    gpg --homedir "$G" --no-default-keyring --keyring "$G/cles.gpg" --batch --quiet --import "$S/cles/$n.asc" 2>/dev/null || echo "KO   import $n.asc"
  done
  SECK=$(gpg --homedir "$G" --no-default-keyring --keyring "$G/cles.gpg" --with-colons --fingerprint 2>/dev/null | awk -F: '$1 == "pub" {p = 1; next} p && $1 == "fpr" {print $10; p = 0}' | sort -u | paste -sd' ')
  echo "  empreintes primaires importées : $SECK"
  attendu "nombre de clés primaires importées (au moins une par fichier)" "$([ "$(wc -w <<<"$SECK")" -ge 3 ] && echo oui || echo non)" oui
  [ "$KO" = "$k0" ]
}
etape_s1() {
  echo "## S1 : bookworm-security, $SNAP_SEC"
  local k0=$KO s hors=0 k l h t
  mkdir -p "$S/sec"
  if ! lire "$BASE_SEC/dists/bookworm-security/InRelease" "$S/sec/InRelease" 30; then attendu "S1 : InRelease servi" non oui; return; fi
  statuts "$S/sec/InRelease" | tee "$S/sec/statuts.txt" | sed 's/^/  /'
  s=$(awk '$1 == "VALIDSIG" {print $NF}' "$S/sec/statuts.txt" | sort -u | paste -sd' ')
  for k in $s; do grep -qw "$k" <<<"$SECK" || hors=$((hors + 1)); done
  attendu "S1 : au moins un signataire valide, aucun hors des clés *-security" "$([ -n "$s" ] && echo oui || echo non),$hors" "oui,0"
  attendu "S1 : statuts autres que VALIDSIG" "$(grep -vc '^VALIDSIG' "$S/sec/statuts.txt")" 0
  echo "  $(grep -E '^(Suite|Codename|Version|Date|Valid-Until):' "$S/sec/InRelease" | paste -sd';')"
  echo "  sha256 de l'InRelease : $(h256 "$S/sec/InRelease")"
  [ "$KO" = "$k0" ] || { echo "ARRÊT de S1 : signature non conforme, Packages.xz non tiré"; return; }
  l=$(awk '/^SHA256:/ {f = 1; next} /^[A-Z]/ {f = 0} f && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$S/sec/InRelease")
  h=${l% *}; t=${l#* }
  if lire "$BASE_SEC/dists/bookworm-security/main/binary-amd64/Packages.xz" "$S/sec/Packages.xz" 120; then
    attendu "S1 : sha256 de Packages.xz (InRelease)" "$(h256 "$S/sec/Packages.xz")" "${h:-absent}"
    attendu "S1 : taille de Packages.xz (InRelease)" "$(stat -c %s "$S/sec/Packages.xz")" "${t:-absent}"
  else
    attendu "S1 : Packages.xz servi" non oui
  fi
  [ "$KO" = "$k0" ] || { echo "ARRÊT de S1 : Packages.xz non conforme"; return; }
  xz -dc "$S/sec/Packages.xz" > "$SEC_P" && S1_OK=oui
}
lecture_s1() {
  echo "## S1, lecture"
  local x vm vs n=0 a=0 t=0
  for x in nodejs libnode108 debian-security-support distro-info-data; do
    echo "  $x : main $(champ "$x" Version "$M/Packages" | paste -sd' ') ; -security $(champ "$x" Version "$SEC_P" | paste -sd' ')"
  done
  # une seule passe par index : « nom version » de -security, puis la version de main en troisième colonne (ou « - »)
  awk 'BEGIN {RS = ""; FS = "\n"} {p = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) p = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10) } if (p != "") print p, v}' "$SEC_P" | sort -u > "$S/sec/noms-versions"
  awk 'BEGIN {RS = ""; FS = "\n"} {p = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) p = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10) } if (p != "" && !(p in m)) m[p] = v} END {RS = "\n"; while ((getline l < f) > 0) { split(l, a, " "); print a[1], a[2], (a[1] in m ? m[a[1]] : "-") }}' f="$S/sec/noms-versions" "$M/Packages" > "$S/sec/comparaison"
  while read -r x vs vm; do
    t=$((t + 1))
    if [ "$vm" = - ]; then a=$((a + 1)); elif plus_recent "$vs" "$vm"; then n=$((n + 1)); fi
  done < "$S/sec/comparaison"
  echo "  paquets binaires de -security : $t ; plus récents que main : $n ; absents de main : $a"
  vm=$(champ nodejs Version "$M/Packages" | head -1); vs=$(champ nodejs Version "$SEC_P" | sort -V | tail -1)
  [ -n "$vs" ] && plus_recent "$vs" "$vm" && verdict P2 "tenue (-security $vs, main $vm)" || verdict P2 "non tenue (-security ${vs:-absent}, main $vm)"
  [ "$n" -ge 1 ] && verdict P3 "tenue ($n plus récents que main)" || verdict P3 "non tenue (0 plus récent)"
}
tirer_deb() { # $1 = paquet, $2 = dossier ; S2/S3 : -security si plus récent que main, sinon main
  local p=$1 o=$2 vm vs f h src
  mkdir -p "$o"
  vm=$(champ "$p" Version "$M/Packages" | head -1)
  vs=""; [ "$S1_OK" = oui ] && vs=$(champ "$p" Version "$SEC_P" | sort -V | tail -1)
  if [ -n "$vs" ] && plus_recent "$vs" "$vm"; then
    src=-security; f=$(champ "$p" Filename "$SEC_P" | tail -1); h=$(champ "$p" SHA256 "$SEC_P" | tail -1); f="$BASE_SEC/$f"
    [ "$(champ "$p" Filename "$SEC_P" | wc -l)" = 1 ] || echo "  note : plusieurs strophes de $p dans -security, dernière prise"
  else
    src=main; f="$BASE_MAIN/$(champ "$p" Filename "$M/Packages" | head -1)"; h=$(champ "$p" SHA256 "$M/Packages" | head -1)
    [ "$S1_OK" = oui ] || echo "  note : S1 non lu, $p pris dans main (peut-être périmé)"
  fi
  echo "  $p : source $src (main ${vm:-absent}, -security ${vs:-absent})"
  if lire "$f" "$o/paquet.deb" 60; then
    attendu "$p : sha256 du .deb égal à l'index signé ($src)" "$(h256 "$o/paquet.deb")" "${h:-absent}"
    if [ "$(h256 "$o/paquet.deb")" = "$h" ]; then
      echo "  contenu (dpkg-deb -c, fichiers ordinaires) :"
      dpkg-deb -c "$o/paquet.deb" | awk '$1 ~ /^-/ {print "    " $NF}'
      dpkg-deb -x "$o/paquet.deb" "$o/x" && return 0
    fi
  else
    attendu "$p : .deb servi" non oui
  fi
  return 1
}
etape_s2() {
  echo "## S2 : debian-security-support"
  local o=$S/dss f n l
  if ! tirer_deb debian-security-support "$o"; then echo "ARRÊT de S2"; verdict P5 "non établie (S2 non lu)"; return; fi
  echo "  lignes de début « nodejs » par fichier de usr/share/debian-security-support (numéros seulement) :"
  n=0
  while read -r f; do
    l=$(grep -nE '^nodejs([[:space:]]|$)' "$f" | cut -d: -f1 | paste -sd,)
    echo "    ${f#"$o"/x/} : ${l:-aucune}"
    case "${f##*/}" in *limited*) [ -n "$l" ] && n=$((n + 1)) ;; esac
    case "${f##*/}" in *ended*deb12*) [ -n "$l" ] && echo "    nodejs dans une liste de fin de support pour deb12 : ${f##*/}" ;; esac
  done < <(find "$o/x/usr/share/debian-security-support" -type f 2>/dev/null | sort)
  [ "$n" -ge 1 ] && verdict P5 "tenue (nodejs dans une liste de support restreint)" || verdict P5 "non tenue (nodejs absent des listes de support restreint)"
}
etape_s3() {
  echo "## S3 : distro-info-data"
  local o=$S/did c j e el
  if ! tirer_deb distro-info-data "$o"; then echo "ARRÊT de S3"; verdict P4 "non établie (S3 non lu)"; return; fi
  c=$o/x/usr/share/distro-info/debian.csv
  test -s "$c" || { attendu "S3 : debian.csv présent" non oui; verdict P4 "non établie"; return; }
  echo "  en-tête : $(head -1 "$c")"
  echo "  bookworm : $(grep -m1 ',bookworm,' "$c")"
  j=$(date -u +%F)
  read -r e el < <(python3 -I -c '
import csv, sys
r = list(csv.DictReader(open(sys.argv[1])))
b = [x for x in r if x.get("series") == "bookworm"]
print((b[0].get("eol") or "-") if b else "-", (b[0].get("eol-lts") or "-") if b else "-")' "$c")
  echo "  eol : $e ; eol-lts : $el ; aujourd'hui : $j"
  [ "$e" != - ] && [ "$el" != - ] && [[ "$e" < "$j" ]] && [[ "$el" > "$j" ]] && verdict P4 "tenue" || verdict P4 "non tenue (eol $e, eol-lts $el)"
}
etape_s4() {
  echo "## S4 : $NODE (non signé)"
  mkdir -p "$S/node"
  if ! lire "$NODE" "$S/node/index.json" 60; then attendu "S4 : index.json servi" non oui; verdict P6 "non établie"; return; fi
  echo "  sha256 : $(h256 "$S/node/index.json") ; taille : $(stat -c %s "$S/node/index.json")"
  python3 -I -c '
import datetime, json, sys
r = json.load(open(sys.argv[1]))
auj = datetime.date.fromisoformat(sys.argv[2])
for maj in ("v18.", "v20."):
    l = [x for x in r if x["version"].startswith(maj)]
    if not l:
        print("  " + maj + "x : absente"); continue
    d = max(l, key=lambda x: x["date"])
    print("  dernière " + maj + "x : " + d["version"] + " du " + d["date"] + " (" + str((auj - datetime.date.fromisoformat(d["date"])).days) + " jours)" + ("" if d.get("lts") in (None, False) else " ; lts : " + str(d["lts"])))
l = [x for x in r if x["version"].startswith("v18.")]
if l:
    d = max(l, key=lambda x: x["date"])
    j = (auj - datetime.date.fromisoformat(d["date"])).days
    print("VERDICT P6 : " + ("tenue" if j > 365 else "non tenue") + " (" + str(j) + " jours)")
else:
    print("VERDICT P6 : non établie (aucune 18.x)")' "$S/node/index.json" "$(date -u +%F)"
}
etape() {
  mkdir -p "$S"; : > "$D/curl-err.txt"; : > "$D/hotes.txt"; : > "$D/non-suivies.txt"
  if etape_cles; then etape_s1; else echo "ARRÊT de S1 avant toute requête : clés non conformes"; fi
  if [ "$S1_OK" = oui ]; then lecture_s1; verdict P1-S1 tenue; else verdict P2 "non établie (S1 non lu)"; verdict P3 "non établie (S1 non lu)"; verdict P1-S1 "non tenue"; fi
  etape_s2
  etape_s3
  etape_s4
  echo "## hôtes joints (P7, partie réseau)"
  sort "$D/hotes.txt" | uniq -c | sed 's/^/  /'
  attendu "hôtes joints : les deux de l'accord" "$(sort -u "$D/hotes.txt" | paste -sd' ')" "nodejs.org snapshot.debian.org"
  attendu "requêtes de premier rang : six au plus" "$([ "$REQ" -le 6 ] && echo oui || echo non)" oui
  echo "  requêtes de premier rang : $REQ ; lignes de hotes.txt (redirections comprises) : $(wc -l < "$D/hotes.txt") ; redirections non suivies : $(wc -l < "$D/non-suivies.txt") ; lignes d'erreur de curl : $(wc -l < "$D/curl-err.txt")"
  grep -oE 'https?://[A-Za-z0-9.-]+|host [A-Za-z0-9.-]+|resolve host: [A-Za-z0-9.-]+' "$D/curl-err.txt" | sort | uniq -c | sed 's/^/  /'
}
debut=$(date -u +%FT%TZ)
T=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" d12-sante-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# d12-sante.sh, $debut, $(git rev-parse --short=8 HEAD)"
  etape
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
