#!/usr/bin/env bash
# Brique 16, Debian 12 : relevé de santé de bookworm et de nodejs 18 (S1 à S4). Plan et prédictions P1 à P7 :
# resultats/d12-sante-predictions.md (8543c219, retouché en 484241e1). Accord nommé : « Relevé S1-S4 (Reco.) »,
# 2026-12-07T11:05:37Z. Deux hôtes : snapshot.debian.org et nodejs.org ; six requêtes au plus (une redirection chacune,
# vers le même hôte) :
#   S1  archive/debian-security au 20261207T000000Z : dists/bookworm-security/InRelease, main/binary-amd64/Packages.xz
#   S2  debian-security-support : depuis -security s'il y est plus récent que main (version, Filename et SHA256 de la
#       même strophe du Packages signé de S1), sinon depuis archive/debian au 20261105T000000Z (index de main, vérifié
#       par d12-releve.sh)
#   S3  distro-info-data : même règle
#   S4  nodejs.org/dist/index.json (non signé : dates seulement)
# Retouché après la relecture du conseiller (après f4fad29d) : deux étapes, seule « reseau » fait des requêtes.
#   reseau   clés (*-security-automatic.asc de la racine de la graine 627a3614, couche 999a0ae4, sha256 comparés à
#            auto-amorcage/v-lectures.log lignes 42, 45, 48, dossier gpg neuf), puis S1 à S4 : sha256, tailles,
#            signatures, marqueurs « integre ». Un seul passage. Arrêt par requête : un écart de S1 n'annule ni S2 ni
#            S3 (alors pris dans main, notés « peut-être périmés »), ni S4.
#   lecture  hors réseau, sur le dossier gardé : P2 à P6 ; rejouable (journal surchargeable par J).
# Second passage de la lecture (après 8300ecae, sur la relecture du conseiller après 1c12096f) : paquets du chroot
# bookworm (debian12/chroot-bookworm.txt, L1) dont -security porte une version plus récente que main ; motifs des
# listes de S2 essayés aussi comme expressions régulières ancrées.
# curl sans -L ; statuts de gpgv : identifiants seulement (jamais GOODSIG ni uid). Rien n'est écrit dans le cluster,
# Zot, Forgejo ni les VM. Le dossier ~/.cache/supply-chain-poc/16/sante est gardé jusqu'aux questions de verdict, puis
# effacé (P7 jugée alors).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/d12-sante.sh reseau|lecture
set -uo pipefail
export LC_ALL=C
umask 022
E=${1:?étape : reseau ou lecture}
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
J=${J:-$R/resultats/d12-sante-$E.log}
SEC_P=$S/sec/Packages
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
for x in "$M/Packages" "$M/integre" "$TACHE" "$VLEC"; do test -s "$x" || { echo "absent ou vide : $x"; exit 1; }; done
for x in curl gpg gpgv dpkg-deb dpkg xz python3 sha256sum; do command -v "$x" > /dev/null || { echo "outil absent : $x"; exit 1; }; done
case $E in
  reseau) test ! -e "$S" || { echo "existe déjà : $S"; exit 1; } ;;
  lecture) test -d "$S" || { echo "dossier absent : $S"; exit 1; } ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
N=0; KO=0; REQ=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
h256() { sha256sum < "$1" | cut -c1-64; }
champ() { # paquet champ fichier-Packages : valeur du champ pour chaque strophe du paquet
  awk -v p="$1" -v c="$2" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ "^Package: ") n = substr($i, 10); if (index($i, c ": ") == 1) v = substr($i, length(c) + 3) } if (n == p) print v}' "$3"
}
strophe() { # paquet fichier-Packages : « version filename sha256 » de la strophe de plus haute version (même strophe)
  awk -v p="$1" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; f = ""; h = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10); if ($i ~ /^Filename: /) f = substr($i, 11); if ($i ~ /^SHA256: /) h = substr($i, 9) } if (n == p) print v, f, h}' "$2" \
    | sort -V -k1,1 | tail -1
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
    $2 == "NO_PUBKEY" || $2 == "ERRSIG" || $2 == "BADSIG" || $2 == "EXPKEYSIG" || $2 == "REVKEYSIG" || $2 == "EXPSIG" {print $2, $3}'
}
plus_recent() { dpkg --compare-versions "$1" gt "$2"; }   # $1 > $2 (versions Debian)

# ---------- étape reseau ----------
cles() {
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
  attendu "clés primaires importées : au moins trois" "$([ "$(wc -w <<<"$SECK")" -ge 3 ] && echo oui || echo non)" oui
  [ "$KO" = "$k0" ]
}
reseau_s1() {
  echo "## S1 : bookworm-security, $SNAP_SEC"
  local k0=$KO s hors=0 k l h t
  mkdir -p "$S/sec"
  if ! lire "$BASE_SEC/dists/bookworm-security/InRelease" "$S/sec/InRelease" 30; then attendu "S1 : InRelease servi" non oui; return; fi
  statuts "$S/sec/InRelease" | tee "$S/sec/statuts.txt" | sed 's/^/  /'
  s=$(awk '$1 == "VALIDSIG" {print $NF}' "$S/sec/statuts.txt" | sort -u | paste -sd' ')
  for k in $s; do grep -qw "$k" <<<"$SECK" || hors=$((hors + 1)); done
  attendu "S1 : au moins un signataire valide, aucun hors des clés *-security" "$([ -n "$s" ] && echo oui || echo non),$hors" "oui,0"
  attendu "S1 : statuts autres que VALIDSIG (dont EXPKEYSIG, REVKEYSIG, EXPSIG)" "$(grep -vc '^VALIDSIG' "$S/sec/statuts.txt")" 0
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
  xz -dc "$S/sec/Packages.xz" > "$SEC_P" && date -u +%FT%TZ > "$S/sec/integre" && verdict P1-S1 tenue
}
reseau_deb() { # $1 = paquet, $2 = dossier ; -security si plus récent que main (même strophe), sinon main
  local p=$1 o=$2 vm="" vs="" fs="" hs="" fm="" hm="" src f h k0=$KO
  mkdir -p "$o"
  read -r vm fm hm < <(strophe "$p" "$M/Packages")
  [ -s "$S/sec/integre" ] && read -r vs fs hs < <(strophe "$p" "$SEC_P")
  if [ -n "$vs" ] && plus_recent "$vs" "$vm"; then src=-security; f=$BASE_SEC/$fs; h=$hs
  else src=main; f=$BASE_MAIN/$fm; h=$hm; [ -s "$S/sec/integre" ] || echo "  note : S1 non lu, $p pris dans main (peut-être périmé)"; fi
  echo "  $p : source $src (main ${vm:-absent}, -security ${vs:-absent})"
  echo "$src ${vm:-absent} ${vs:-absent}" > "$o/source"
  if lire "$f" "$o/paquet.deb" 60; then
    attendu "$p : sha256 du .deb égal à l'index signé ($src)" "$(h256 "$o/paquet.deb")" "${h:-absent}"
  else
    attendu "$p : .deb servi" non oui
  fi
  [ "$KO" = "$k0" ] && date -u +%FT%TZ > "$o/integre"
}
reseau_s4() {
  echo "## S4 : $NODE (non signé)"
  mkdir -p "$S/node"
  if lire "$NODE" "$S/node/index.json" 60; then
    echo "  sha256 : $(h256 "$S/node/index.json") ; taille : $(stat -c %s "$S/node/index.json")"
    if python3 -I -c 'import json, sys; json.load(open(sys.argv[1]))' "$S/node/index.json" 2>/dev/null; then
      date -u +%FT%TZ > "$S/node/integre"
    else
      attendu "S4 : JSON lisible" non oui
    fi
  else
    attendu "S4 : index.json servi" non oui
  fi
}
etape_reseau() {
  mkdir -p "$S"; : > "$D/curl-err.txt"; : > "$D/hotes.txt"; : > "$D/non-suivies.txt"
  if cles; then reseau_s1; else echo "ARRÊT de S1 avant toute requête : clés non conformes"; fi
  [ -s "$S/sec/integre" ] || verdict P1-S1 "non tenue"
  echo "## S2 : debian-security-support"; reseau_deb debian-security-support "$S/dss" || echo "ARRÊT de S2"
  echo "## S3 : distro-info-data"; reseau_deb distro-info-data "$S/did" || echo "ARRÊT de S3"
  reseau_s4
  echo "## hôtes joints (P7, partie réseau)"
  sort "$D/hotes.txt" | uniq -c | sed 's/^/  /'
  attendu "hôtes joints : les deux de l'accord" "$(sort -u "$D/hotes.txt" | paste -sd' ')" "nodejs.org snapshot.debian.org"
  attendu "requêtes de premier rang : six au plus" "$([ "$REQ" -le 6 ] && echo oui || echo non)" oui
  echo "  requêtes de premier rang : $REQ ; lignes de hotes.txt (redirections comprises) : $(wc -l < "$D/hotes.txt") ; redirections non suivies : $(wc -l < "$D/non-suivies.txt") ; lignes d'erreur de curl : $(wc -l < "$D/curl-err.txt")"
  grep -oE 'https?://[A-Za-z0-9.-]+|host [A-Za-z0-9.-]+|resolve host: [A-Za-z0-9.-]+' "$D/curl-err.txt" | sort | uniq -c | sed 's/^/  /'
}

# ---------- étape lecture (hors réseau, rejouable) ----------
lecture_s1() {
  echo "## S1, lecture"
  if [ ! -s "$S/sec/integre" ]; then verdict P2 "non établie (S1 non lu)"; verdict P3 "non établie (S1 non lu)"; return; fi
  local x vm vs n=0 a=0 t=0
  echo "  $(grep -E '^(Suite|Codename|Date|Valid-Until):' "$S/sec/InRelease" | paste -sd';')"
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
  echo "  couples (paquet, version) de -security : $t ; plus récents que main : $n ; absents de main : $a"
  echo "  (corrections publiées après le gel de main ; aucune date par paquet n'est lue)"
  vm=$(champ nodejs Version "$M/Packages" | head -1); vs=$(champ nodejs Version "$SEC_P" | sort -V | tail -1)
  if [ -n "$vs" ] && plus_recent "$vs" "$vm"; then verdict P2 "tenue (-security $vs, main $vm)"; else verdict P2 "non tenue (-security ${vs:-absent}, main $vm)"; fi
  if [ "$n" -ge 1 ]; then verdict P3 "tenue ($n plus récents que main)"; else verdict P3 "non tenue (0 plus récent)"; fi
  echo "## S1, lecture : paquets du chroot bookworm (L1) corrigés dans -security"
  local ch=$R/debian12/chroot-bookworm.txt nc=0 ns=0
  awk '{print $1}' "$ch" | sort -u > "$S/sec/chroot-noms"
  awk 'NR == FNR {c[$1] = 1; next} ($1 in c)' "$S/sec/chroot-noms" "$S/sec/comparaison" > "$S/sec/chroot-comparaison"
  while read -r x vs vm; do
    ns=$((ns + 1))
    if [ "$vm" != - ] && plus_recent "$vs" "$vm"; then nc=$((nc + 1)); echo "  $x : main $vm, -security $vs"; fi
  done < "$S/sec/chroot-comparaison"
  echo "  paquets du chroot : $(wc -l < "$S/sec/chroot-noms") ; présents dans -security : $ns ; plus récents dans -security : $nc"
  echo "  (dépendances de build hors chroot non couvertes : jalon L2)"
}
deb_x() { # $1 = dossier : extrait paquet.deb dans x/ (neuf) si integre ; liste les fichiers ordinaires
  local o=$1
  [ -s "$o/integre" ] || return 1
  echo "  source : $(cat "$o/source")"
  echo "  contenu (dpkg-deb -c, fichiers ordinaires) :"
  dpkg-deb -c "$o/paquet.deb" | awk '$1 ~ /^-/ {print "    " $NF}'
  test ! -e "$o/x" || find "$o/x" -delete
  dpkg-deb -x "$o/paquet.deb" "$o/x"
}
lecture_s2() {
  echo "## S2, lecture : debian-security-support"
  local o=$S/dss f nf=0 nl=0 lim=0 fin=0 b ln num reste f1 f2 f3 g r
  if ! deb_x "$o"; then verdict P5 "non établie (S2 non tiré ou non conforme)"; return; fi
  while read -r f; do
    nf=$((nf + 1)); b=${f##*/}
    echo "  fichier $b : $(wc -l < "$f") lignes, $(grep -c '^[[:space:]]*#' "$f") de commentaire"
    case "$b" in *limited*) nl=$((nl + 1)) ;; esac
    # premier champ lu comme motif glob et comme expression régulière ancrée ; numéros de ligne seulement, et pour les listes de fin de support les champs 2 et 3
    while IFS= read -r ln; do
      num=${ln%%:*}; reste=${ln#*:}
      read -r f1 f2 f3 _ <<<"$reste"
      g=non; r=non
      # shellcheck disable=SC2053
      if [[ nodejs == $f1 ]] || [[ libnode108 == $f1 ]]; then g=oui; fi
      if [[ nodejs =~ ^${f1}$ ]] || [[ libnode108 =~ ^${f1}$ ]]; then r=oui; fi
      if [ "$g" = oui ] || [ "$r" = oui ]; then
        echo "    ligne $num : motif glob $g, expression régulière ancrée $r"
        case "$b" in
          *ended*) echo "    ligne $num : champ 1 « $f1 », champ 2 « ${f2:-} », champ 3 « ${f3:-} »"
                   case "$b" in *12*) fin=$((fin + 1)) ;; esac ;;
          *) echo "    ligne $num : champ 1 « $f1 »" ;;
        esac
        case "$b" in *limited*) lim=$((lim + 1)) ;; esac
      fi
    done < <(grep -nv '^[[:space:]]*\(#\|$\)' "$f")
  done < <(find "$o/x/usr/share/debian-security-support" -type f 2>/dev/null | sort)
  echo "  fichiers lus : $nf (dont $nl « limited ») ; entrées couvrant nodejs : limited $lim, fin de support deb12 $fin"
  if [ "$nl" = 0 ]; then verdict P5 "non établie (aucune liste « limited » lue, $nf fichier(s))"
  elif [ "$lim" -ge 1 ]; then verdict P5 "tenue (nodejs couvert par une liste de support restreint)"
  else verdict P5 "non tenue (nodejs absent des $nl liste(s) de support restreint)"; fi
}
lecture_s3() {
  echo "## S3, lecture : distro-info-data"
  local o=$S/did c j e el
  if ! deb_x "$o"; then verdict P4 "non établie (S3 non tiré ou non conforme)"; return; fi
  c=$o/x/usr/share/distro-info/debian.csv
  test -s "$c" || { verdict P4 "non établie (debian.csv absent)"; return; }
  echo "  en-tête : $(head -1 "$c")"
  echo "  bookworm : $(grep -m1 ',bookworm,' "$c")"
  j=$(date -u +%F)
  read -r e el < <(python3 -I -c '
import csv, sys
r = list(csv.DictReader(open(sys.argv[1])))
b = [x for x in r if x.get("series") == "bookworm"]
print((b[0].get("eol") or "-") if b else "-", (b[0].get("eol-lts") or "-") if b else "-")' "$c")
  echo "  eol : $e ; eol-lts : $el ; aujourd'hui : $j"
  if [ "$e" = - ] || [ "$el" = - ]; then verdict P4 "non établie (eol $e, eol-lts $el)"
  elif [[ "$e" < "$j" ]] && [[ "$el" > "$j" ]]; then verdict P4 "tenue"
  else verdict P4 "non tenue (eol $e, eol-lts $el)"; fi
}
lecture_s4() {
  echo "## S4, lecture : index.json de nodejs.org (non signé)"
  [ -s "$S/node/integre" ] || { verdict P6 "non établie (S4 non tiré)"; return; }
  python3 -I -c '
import datetime, json, sys
r = json.load(open(sys.argv[1]))
auj = datetime.date.fromisoformat(sys.argv[2])
for maj in ("v18.", "v20."):
    l = [x for x in r if x["version"].startswith(maj)]
    if not l:
        print("  " + maj + "x : absente"); continue
    d = max(l, key=lambda x: x["date"])
    print("  dernière " + maj + "x : " + d["version"] + " du " + d["date"] + " (" + str((auj - datetime.date.fromisoformat(d["date"])).days) + " jours)")
l = [x for x in r if x["version"].startswith("v18.")]
if l:
    d = max(l, key=lambda x: x["date"])
    j = (auj - datetime.date.fromisoformat(d["date"])).days
    print("VERDICT P6 : " + ("tenue" if j > 365 else "non tenue") + " (" + str(j) + " jours)")
else:
    print("VERDICT P6 : non établie (aucune 18.x)")' "$S/node/index.json" "$(date -u +%F)"
}
etape_lecture() { lecture_s1; lecture_s2; lecture_s3; lecture_s4; }

debut=$(date -u +%FT%TZ)
T=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" d12-sante-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# d12-sante.sh $E, $debut, $(git rev-parse --short=8 HEAD)"
  "etape_$E"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
