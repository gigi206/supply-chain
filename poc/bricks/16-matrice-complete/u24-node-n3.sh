#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon N3 : archive de Node v26.15.0, bibliothèques de noble et build.mjs. Plan et prédictions
# P1 à P10 : resultats/u24-node-n3-predictions.md (7e1e9f29, retouché en 118d0802). Accord nommé : « Lancer N3 (Reco.) »,
# question 2026-12-11T09:38:53Z, réponse 09:41:20Z (journal de la session). Complément : « Ajouter libatomic1 (Reco.) »,
# question 2026-12-11T09:58:46Z, réponse 09:59:39Z, après l'arrêt du passage 1 en P5 (libatomic.so.1 non fourni).
#   reseau   ACCORD exigé ; une seule fois ; deux hôtes (nodejs.org, snapshot.ubuntu.com), 4 requêtes de premier rang, une
#            redirection par requête vers le même hôte ; curl -q, sans -L ; arrêt sur 5xx, 000 ou taille fausse
#   complement  ACCORD propre ; une seule fois ; une requête (libatomic1 de noble-security, snapshot.ubuntu.com), mêmes
#            règles que reseau
#   lecture  hors réseau, rejouable (chaque passage dans un sous-dossier neuf lecture.XXXXXX) : vérifications, contenu,
#            readelf, paquets de noble extraits par dpkg-deb -x, exécutions sous bwrap, build.mjs, verdicts P1 à P10
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-node-n3, du journal brut 16/u24-node-n3-brut-<étape>-<pid>.txt
# (gardé hors git : chemins personnels non filtrés) et du journal. Ni kubectl, ni VM, ni Zot, ni gh.
# Les exécutions (node v26 copié seul, chargeur de noble, node 22.22.0 de mise) passent par bwrap : système en lecture
# seule, $HOME masqué par un tmpfs, seul le dossier du passage en écriture, --unshare-all (aucun réseau).
# Le journal ne porte que des comptes, des noms de bibliothèques, des versions de symboles, des sommes et des empreintes.
# Usage (racine du dépôt) : ACCORD="Lancer N3 (Reco.)" bash poc/bricks/16-matrice-complete/u24-node-n3.sh reseau
#                           ACCORD="Ajouter libatomic1 (Reco.)" bash poc/bricks/16-matrice-complete/u24-node-n3.sh complement
#                           bash poc/bricks/16-matrice-complete/u24-node-n3.sh lecture
set -uo pipefail
export LC_ALL=C
umask 077
E=${1:?étape : reseau, complement ou lecture}
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=${W:-$C16/u24-node-n3}
N1=${N1:-$C16/u24-node}
U24=${U24:-$C16/u24}
UBU_KR=${UBU_KR:-$C16/j2/u24-gnupg/cles.gpg}
SRC=${SRC:-$HOME/.cache/supply-chain-poc/07d/deb-go-4/lintian/src/sample-app_1.0.0.orig.tar.gz}
SRC2=${SRC2:-$HOME/.cache/supply-chain-poc/07d/source-lintian-4/src-4/sample-app_1.0.0.orig.tar.gz}
NODE22=${NODE22:-$HOME/.local/share/mise/installs/node/22.22.0}
PRED=$R/resultats/u24-node-n3-predictions.md
N1_LOG=$R/resultats/u24-node-n1-reseau.log
J=${J:-$R/resultats/u24-node-n3-$E.log}
V=v26.15.0
ARCH=node-$V-linux-x64.tar.xz
NODE_FPR=5BE8A3F6C8A5C01D106C0AD820B1A390B168D356   # empreinte publique, P4 de N1 (relue dans signataires.tsv ci-dessous)
UBU_FPR=F6ECB3762474EDA9D21B7022871920D1991BC93C    # empreinte publique, relevé d'Ubuntu (relue dans statuts.txt ci-dessous)
SNAP=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
PAQUETS_RESEAU="libc6 libstdc++6 libgcc-s1"       # passage 1 (reseau)
PAQUETS="libc6 libstdc++6 libgcc-s1 libatomic1"   # lecture (passage 2 et suivants) ; libatomic1 vient de complement
UA='User-Agent: releve-sante-poc'
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
case $E in
  reseau) [ "${ACCORD:-}" = "Lancer N3 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
          test ! -e "$W" || { echo "existe déjà : $W"; exit 1; } ;;
  complement) [ "${ACCORD:-}" = "Ajouter libatomic1 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
          test -s "$W/codes.tsv" || { echo "reseau non fait : $W/codes.tsv"; exit 1; }
          test ! -e "$W/complement-index" || { echo "complement déjà fait : $W/complement-index"; exit 1; } ;;
  lecture) test -s "$W/codes.tsv" || { echo "téléchargements absents : $W/codes.tsv"; exit 1; } ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
for x in "$N1/v26.15.0/SHASUMS256.txt.asc" "$N1/gnupg/node.gpg" "$N1/signataires.tsv" "$U24/noble-security/InRelease" \
         "$U24/noble-security/main/Packages.xz" "$U24/noble-security/main/Packages" "$UBU_KR" "$SRC" "$SRC2" "$NODE22/bin/node" "$PRED" "$N1_LOG"; do
  test -s "$x" || { echo "entrée absente : $x"; exit 1; }
done
grep -q "$NODE_FPR" "$N1/signataires.tsv" || { echo "empreinte de Node absente de signataires.tsv de N1"; exit 1; }
grep -q "$UBU_FPR" "$U24/noble-security/statuts.txt" || { echo "empreinte d'Ubuntu absente de statuts.txt du relevé"; exit 1; }
N=0; KO=0; ARRET=0; REQ=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
s64() { sha256sum < "$1" | cut -c1-64; }
lire() { # repris de N1 (u24-node-n1.sh) : sans mode HEAD, sans en-tête Accept (propre à GitHub), --max-time 300 (archives)
  local nom=$1 u=$2 o=$3 h c l lh
  if [ "$ARRET" = 1 ]; then echo "  $nom $u : non tentée (arrêt)"; printf '%s\t%s\tnon tentée\n' "$nom" "$u" >> "$W/codes.tsv"; return 1; fi
  REQ=$((REQ + 1))
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  c=000
  for essai in 1 2; do
    read -r c l < <(curl -q -sS --proto '=https' --max-time 300 -H "$UA" -D "$o.entetes" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
    case "$c" in
      3??)
        [ "$essai" = 1 ] || { echo "  $nom : seconde redirection, non suivie"; echo "${l:-?}" >> "$W/non-suivies.txt"; break; }
        lh=${l#https://}; lh=${lh%%/*}
        if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
          echo "  $nom $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"; echo "$lh" >> "$W/hotes.txt"; u=$l
        else
          echo "  $nom $u : $c vers l'hôte ${lh:-?}, non suivie"; echo "${lh:-?}" >> "$W/non-suivies.txt"; break
        fi ;;
      *) break ;;
    esac
  done
  echo "  $nom $u : $c"
  printf '%s\t%s\t%s\n' "$nom" "$u" "$c" >> "$W/codes.tsv"
  if [ "$c" != 200 ] && [ -e "$o" ]; then mv -f "$o" "$o.corps-$c"; echo "    corps gardé dans le cache : $(stat -c %s "$o.corps-$c") octets"; fi
  case $c in 5??|000) ARRET=1; echo "ARRÊT : $nom a rendu $c ; aucune reprise sans nouvel accord" ;; esac
  [ "$c" = 200 ]
}
champ() { # $1 = fichier Packages, $2 = paquet, $3 = champ : valeur pour l'entrée amd64 du paquet (une seule attendue)
  awk -v p="$2" -v f="$3" 'BEGIN {RS = ""; FS = "\n"} {n = ""; a = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Architecture: /) a = substr($i, 15); if (index($i, f ": ") == 1) v = substr($i, length(f) + 3) } if (n == p && a == "amd64") print v}' "$1"
}
index_noble() { # rejoue la chaîne de l'index de noble-security dans $1 (dossier neuf), pour les paquets $2 ;
  # écrit $1/paquets.tsv (nom, fichier, taille, sha256)
  local d=$1 liste=$2 st h s l nb p f t x
  mkdir -m 700 "$d/gnupg-ubuntu"; cp "$UBU_KR" "$d/gnupg-ubuntu/cles.gpg"
  gpgv --homedir "$d/gnupg-ubuntu" --keyring "$d/gnupg-ubuntu/cles.gpg" --output - --status-fd 3 "$U24/noble-security/InRelease" \
    3> "$d/statut-inrelease.txt" > "$d/InRelease.verifie" 2>/dev/null
  st=$(awk '$2 == "VALIDSIG" {print "VALIDSIG", $NF} $2 ~ /^(NO_PUBKEY|ERRSIG|BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG)$/ {print $2, $3}' "$d/statut-inrelease.txt")
  echo "  InRelease de noble-security : $(echo "$st" | paste -sd';')"
  attendu "InRelease de noble-security : statut unique VALIDSIG de la clé d'Ubuntu" "$st" "VALIDSIG $UBU_FPR"
  l=$(awk -v f="main/binary-amd64/Packages.xz" '/^SHA256:/ {g = 1; next} /^[A-Z]/ {g = 0} g && $3 == f {print $1, $2}' "$d/InRelease.verifie")   # texte vérifié, pas le fichier brut
  h=${l% *}; s=${l#* }
  attendu "Packages.xz de main : sha256 face à l'InRelease" "$(s64 "$U24/noble-security/main/Packages.xz")" "${h:-absent}"
  attendu "Packages.xz de main : taille face à l'InRelease" "$(stat -c %s "$U24/noble-security/main/Packages.xz")" "${s:-absent}"
  attendu "Packages décompressé égal à celui du cache" "$(xz -dc "$U24/noble-security/main/Packages.xz" | sha256sum | cut -c1-64)" "$(s64 "$U24/noble-security/main/Packages")"
  : > "$d/paquets.tsv"
  for p in $liste; do
    nb=$(champ "$U24/noble-security/main/Packages" "$p" Filename | grep -c .)
    attendu "$p : une seule entrée amd64 dans l'index" "$nb" 1
    f=$(champ "$U24/noble-security/main/Packages" "$p" Filename | head -1)
    t=$(champ "$U24/noble-security/main/Packages" "$p" Size | head -1)
    x=$(champ "$U24/noble-security/main/Packages" "$p" SHA256 | head -1)
    echo "  $p : $(champ "$U24/noble-security/main/Packages" "$p" Version | head -1), $t octets, sha256 ${x:0:16}…"
    printf '%s\t%s\t%s\t%s\n' "$p" "$f" "$t" "$x" >> "$d/paquets.tsv"
  done
}
conforme() { # $1 = fichier, $2 = sha256 attendu, $3 = taille attendue, $4 = libellé ; 0 si conforme
  local h t
  h=$(s64 "$1"); t=$(stat -c %s "$1")
  if [ "$h" = "$2" ] && [ "$t" = "$3" ]; then echo "  $4 : conforme (sha256 ${h:0:16}…, $t octets)"; return 0; fi
  echo "  $4 : REFUSÉ (sha256 ${h:0:16}… contre ${2:0:16}… ; $t octets contre $3)"; return 1
}
etape_reseau() {
  local p f t x i=1 cl
  mkdir -m 700 "$W"; : > "$W/hotes.txt"; : > "$W/curl-err.txt"; : > "$W/non-suivies.txt"; : > "$W/codes.tsv"
  mkdir -m 700 "$W/reseau-index" "$W/paquets"
  echo "## index de noble-security (local, avant toute requête)"
  index_noble "$W/reseau-index" "$PAQUETS_RESEAU"
  [ "$KO" = 0 ] || { echo "ARRÊT : chaîne de l'index non conforme ; aucune requête"; return; }
  cl=$(awk '$1 == "Content-Length" {print $3}' "$N1_LOG" | head -1)
  attendu "taille de l'archive lue dans le journal de N1 (R4)" "${cl:-absente}" 34798980
  echo "## R1 : archive $ARCH"
  if lire R1 "https://nodejs.org/dist/$V/$ARCH" "$W/$ARCH"; then
    attendu "R1 : taille" "$(stat -c %s "$W/$ARCH")" "${cl:-?}"
  fi
  [ "$(stat -c %s "$W/$ARCH" 2>/dev/null)" = "${cl:-?}" ] || { echo "ARRÊT : archive absente ou de taille fausse"; ARRET=1; }
  while IFS=$'\t' read -r p f t x; do
    i=$((i + 1))
    echo "## R$i : $p"
    if lire "R$i" "$SNAP/$f" "$W/paquets/${f##*/}"; then
      attendu "R$i : taille" "$(stat -c %s "$W/paquets/${f##*/}")" "$t"
      [ "$(stat -c %s "$W/paquets/${f##*/}")" = "$t" ] || { echo "ARRÊT : $p de taille fausse"; ARRET=1; }
    fi
  done < "$W/reseau-index/paquets.tsv"
  echo "## requêtes : $REQ de premier rang (4 au plus), $(grep -c . "$W/hotes.txt") lignes d'hôtes avec les redirections"
  attendu "requêtes de premier rang dans le plafond de l'accord (4)" "$([ "$REQ" -le 4 ] && echo oui || echo non)" oui
  echo "hôtes joints : $(sort -u "$W/hotes.txt" | paste -sd' ')"
  attendu "hôtes joints dans l'accord" "$(sort -u "$W/hotes.txt" | grep -vcxE 'nodejs\.org|snapshot\.ubuntu\.com')" 0
  echo "redirections non suivies : $(grep -c . "$W/non-suivies.txt")"
  echo "erreurs de curl : $(grep -c . "$W/curl-err.txt") ligne(s)"
}
etape_complement() {
  local p f t x n=0
  mkdir -m 700 "$W/complement-index"
  echo "## index de noble-security (local, avant toute requête)"
  index_noble "$W/complement-index" libatomic1
  [ "$KO" = 0 ] || { echo "ARRÊT : chaîne de l'index non conforme ; aucune requête"; return; }
  while IFS=$'\t' read -r p f t x; do
    n=$((n + 1))
    echo "## R5 : $p"
    if lire R5 "$SNAP/$f" "$W/paquets/${f##*/}"; then
      attendu "R5 : taille" "$(stat -c %s "$W/paquets/${f##*/}")" "$t"
      [ "$(stat -c %s "$W/paquets/${f##*/}")" = "$t" ] || { echo "ARRÊT : $p de taille fausse"; ARRET=1; }
    fi
  done < "$W/complement-index/paquets.tsv"
  attendu "une seule entrée à télécharger" "$n" 1
  echo "## requêtes de cette étape : $REQ (1 au plus)"
  attendu "requêtes dans le plafond de l'accord (1)" "$([ "$REQ" -le 1 ] && echo oui || echo non)" oui
  echo "hôtes joints (toutes étapes) : $(sort -u "$W/hotes.txt" | paste -sd' ')"
  attendu "hôtes joints dans les accords" "$(sort -u "$W/hotes.txt" | grep -vcxE 'nodejs\.org|snapshot\.ubuntu\.com')" 0
}
bw() { # $1 = dossier courant ; le reste : commande. Lecture seule, $HOME et /run masqués, seul $L en écriture, aucun réseau
  local d=$1; shift
  bwrap --ro-bind / / --tmpfs /tmp --tmpfs /run --tmpfs "$HOME" --bind "$L" "$L" --ro-bind "$NODE22" "$NODE22" --dev /dev --proc /proc \
    --unshare-all --die-with-parent --new-session --clearenv --setenv PATH /usr/bin:/bin --setenv HOME "$L/home" \
    --setenv LC_ALL C --chdir "$d" "$@"
}
versions_requises() { # readelf -V de $1 : lignes « bibliothèque version » de la section des versions requises
  readelf -V -W "$1" | awk '/Version needs section/ {g = 1; next} /Version (definition|symbols) section/ {g = 0} g && /File: / {for (i = 1; i <= NF; i++) if ($i == "File:") f = $(i + 1)} g && /Name: / {for (i = 1; i <= NF; i++) if ($i == "Name:") print f, $(i + 1)}' | sort -u
}
versions_definies() { # readelf -V de $1 : versions définies (hors la première entrée, qui nomme la bibliothèque)
  readelf -V -W "$1" | awk '/Version definition section/ {g = 1; next} /Version (needs|symbols) section/ {g = 0} g && /Name: / && !/BASE/ {for (i = 1; i <= NF; i++) if ($i == "Name:") print $(i + 1)}' | sort -u
}
dist_somme() { # $1 = dossier dist : « nom sha256 » de chaque fichier, triés
  (cd "$1" && find . -type f -printf '%P\n' | sort | while read -r f; do echo "$f $(sha256sum < "$f" | cut -c1-64)"; done)
}
etape_lecture() {
  local L st ligne attendu_sha cl p f t x nok ld lp so trouve n4 n6 n7 ok9 ver r e d a b c pre p2 p3 cible o pos rc rc_a rc_b rc_c
  mkdir -p "$W"
  L=$(mktemp -d -p "$W" lecture.XXXXXX); mkdir -m 700 "$L/home"
  echo "passage : ${L#"$W"/}"
  echo "## P1 : requêtes"
  awk -F'\t' '{print "  " $1 " : " $3}' "$W/codes.tsv"
  n4=$(awk -F'\t' '$3 == 200' "$W/codes.tsv" | grep -c .)
  if [ "$n4" = 5 ] && [ "$(sort -u "$W/hotes.txt" | grep -vcxE 'nodejs\.org|snapshot\.ubuntu\.com')" = 0 ] && [ ! -s "$W/non-suivies.txt" ]; then
    verdict P1 "tenue (5 en 200 : R1 à R4 de reseau, R5 de complement ; hôtes : $(sort -u "$W/hotes.txt" | paste -sd' '))"
  else verdict P1 "non tenue ($n4 en 200 ; voir codes)"; fi
  echo "## P2 : signature des sommes, archive, témoin négatif"
  mkdir -m 700 "$L/gnupg-node"; cp "$N1/gnupg/node.gpg" "$L/gnupg-node/node.gpg"
  gpgv --homedir "$L/gnupg-node" --keyring "$L/gnupg-node/node.gpg" --output - --status-fd 3 "$N1/v26.15.0/SHASUMS256.txt.asc" \
    3> "$L/statut-node.txt" > "$L/SHASUMS256.verifie" 2>/dev/null
  st=$(awk '$2 == "VALIDSIG" {print "VALIDSIG", $NF} $2 ~ /^(NO_PUBKEY|ERRSIG|BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG)$/ {print $2, $3}' "$L/statut-node.txt")
  attendu "gpgv rejoué : statut unique" "$st" "VALIDSIG $NODE_FPR"
  ligne=$(grep -cE "^[0-9a-f]{64}  $ARCH\$" "$L/SHASUMS256.verifie")
  attendu "ligne de l'archive dans le texte vérifié" "$ligne" 1
  attendu_sha=$(awk -v a="$ARCH" '$2 == a {print $1}' "$L/SHASUMS256.verifie")
  cl=$(awk '$1 == "Content-Length" {print $3}' "$N1_LOG" | head -1)
  if [ ! -s "$W/$ARCH" ]; then echo "  archive absente"; verdict P2 "non établie"; return; fi
  if conforme "$W/$ARCH" "${attendu_sha:-absent}" "${cl:-?}" "archive $ARCH"; then nok=0; else nok=1; fi
  mkdir "$L/temoin"; cp "$W/$ARCH" "$L/temoin/$ARCH"
  pos=$(( $(stat -c %s "$L/temoin/$ARCH") / 2 ))   # milieu du fichier : jamais au-delà de la fin
  o=$(dd if="$L/temoin/$ARCH" bs=1 skip="$pos" count=1 status=none | od -An -tu1 | tr -d ' ')   # octet lu, puis inversé
  printf "\\$(printf '%03o' $((255 - o)))" | dd of="$L/temoin/$ARCH" bs=1 seek="$pos" conv=notrunc status=none
  attendu "témoin négatif : octet changé (position $pos)" "$(dd if="$L/temoin/$ARCH" bs=1 skip="$pos" count=1 status=none | od -An -tu1 | tr -d ' ')" "$((255 - o))"
  attendu "témoin négatif : taille inchangée" "$(stat -c %s "$L/temoin/$ARCH")" "$(stat -c %s "$W/$ARCH")"
  if conforme "$L/temoin/$ARCH" "${attendu_sha:-absent}" "${cl:-?}" "témoin négatif (un octet changé)"; then t=accepte; else t=refuse; fi
  attendu "témoin négatif refusé par la même fonction" "$t" refuse
  if [ "$st" = "VALIDSIG $NODE_FPR" ] && [ "$ligne" = 1 ] && [ "$nok" = 0 ] && [ "$t" = refuse ]; then verdict P2 tenue; p2=1; else verdict P2 "non tenue"; p2=0; fi
  echo "## P3 : chaîne de l'index de noble-security et paquets"
  mkdir -m 700 "$L/index"
  p=$KO; index_noble "$L/index" "$PAQUETS"; nok=$((KO - p))
  while IFS=$'\t' read -r p f t x; do
    if [ -s "$W/paquets/${f##*/}" ]; then conforme "$W/paquets/${f##*/}" "$x" "$t" "$p" || nok=$((nok + 1))
    else echo "  $p : absent"; nok=$((nok + 1)); fi
  done < "$L/index/paquets.tsv"
  if [ "$nok" = 0 ]; then verdict P3 tenue; p3=1; else verdict P3 "non tenue ($nok écart(s))"; p3=0; fi
  if [ "$p2" != 1 ] || [ "$p3" != 1 ]; then echo "ARRÊT : P2 ou P3 en écart, rien n'est extrait ni exécuté"; return; fi
  echo "## P4 : contenu de l'archive (comptes)"
  tar -tJf "$W/$ARCH" > "$L/liste.txt"
  echo "  entrées : $(grep -c . "$L/liste.txt")"
  awk -F/ '{k = $2; if (NF > 2 && $3 != "") k = $2 "/" $3; c[k]++} END {for (k in c) print "    " k " : " c[k]}' "$L/liste.txt" | sort
  a=$(grep -cxF "node-$V-linux-x64/bin/node" "$L/liste.txt"); b=$(grep -c "^node-$V-linux-x64/lib/node_modules/npm/" "$L/liste.txt")
  c=$(grep -c "^node-$V-linux-x64/lib/node_modules/corepack/" "$L/liste.txt")
  echo "  bin/node : $a ; entrées sous lib/node_modules/npm : $b ; sous lib/node_modules/corepack : $c"
  if [ "$a" = 1 ] && [ "$b" -gt 0 ]; then verdict P4 "tenue (corepack : $c entrée(s))"; else verdict P4 "non tenue (bin/node $a, npm $b)"; fi
  mkdir "$L/x" "$L/node-seul"
  tar -xJf "$W/$ARCH" -C "$L/x" "node-$V-linux-x64/bin/node"
  cp "$L/x/node-$V-linux-x64/bin/node" "$L/node-seul/node"; chmod 0700 "$L/node-seul/node"
  echo "## P5 : liaison de bin/node"
  readelf -h -W "$L/node-seul/node" | awk -F: '$1 ~ /Class|Machine|Type/ {gsub(/^ +/, "", $2); print "  " $1 ":" $2}' | sed 's/^  */  /'
  attendu "classe ELF" "$(readelf -h -W "$L/node-seul/node" | awk -F: '$1 ~ /Class/ {gsub(/ /, "", $2); print $2}')" ELF64
  attendu "interpréteur" "$(readelf -l -W "$L/node-seul/node" | grep -oE 'interpreter: [^]]+' | cut -d' ' -f2)" /lib64/ld-linux-x86-64.so.2
  readelf -d -W "$L/node-seul/node" | grep -oE 'Shared library: \[[^]]+\]' | grep -oE '\[[^]]+\]' | tr -d '[]' > "$L/needed.txt"
  echo "  NEEDED : $(paste -sd' ' "$L/needed.txt")"
  mkdir "$L/noble"
  while IFS=$'\t' read -r p f _ _; do dpkg-deb -x "$W/paquets/${f##*/}" "$L/noble"; done < "$L/index/paquets.tsv"
  nok=0; : > "$L/trouves.tsv"
  while read -r so; do
    trouve=$(find "$L/noble" -type f -name "$so" -printf '%P\n' | sort | head -1)   # fichier ordinaire d'abord, puis lien
    [ -n "$trouve" ] || trouve=$(find "$L/noble" -type l -name "$so" -printf '%P\n' | sort | head -1)
    cible=""; [ -z "$trouve" ] || [ ! -L "$L/noble/$trouve" ] || cible=$(readlink "$L/noble/$trouve")
    if [ -n "$trouve" ] && [ "${cible#/}" != "$cible" ]; then echo "  $so : $trouve, lien ABSOLU (vers l'hôte), refusé"; nok=$((nok + 1))
    elif [ -n "$trouve" ]; then echo "  $so : $trouve${cible:+ (lien relatif)}"; printf '%s\t%s\n' "$so" "$trouve" >> "$L/trouves.tsv"
    else echo "  $so : NON FOURNI par les trois paquets"; nok=$((nok + 1)); fi
  done < "$L/needed.txt"
  if [ -s "$L/needed.txt" ] && [ "$nok" = 0 ]; then verdict P5 "tenue ($(grep -c . "$L/needed.txt") NEEDED fournis)"
  else verdict P5 "non tenue ($nok NEEDED non fourni(s))"; echo "ARRÊT : NEEDED non fourni ; nouvelle question"; return; fi
  echo "## P6 : versions de symboles requises face aux versions définies par noble"
  versions_requises "$L/node-seul/node" > "$L/requises.txt"
  echo "  couples (bibliothèque, version) requis : $(grep -c . "$L/requises.txt")"
  nok=0
  while IFS=$'\t' read -r so trouve; do
    versions_definies "$L/noble/$trouve" > "$L/def-$so.txt"
    r=$(awk -v s="$so" '$1 == s {print $2}' "$L/requises.txt" | sort -V | tail -1)
    e=$(awk -v s="$so" '$1 == s {print $2}' "$L/requises.txt" | grep -c .)
    d=$(awk -v s="$so" '$1 == s {print $2}' "$L/requises.txt" | grep -cvxFf "$L/def-$so.txt")
    echo "  $so : $e version(s) requise(s), la plus haute ${r:-aucune} ; plus haute définie : $(grep -E '^(GLIBC|GLIBCXX|CXXABI|GCC)_[0-9]' "$L/def-$so.txt" | sort -V | tail -1) ; manquantes : $d"
    [ "$d" = 0 ] || awk -v s="$so" '$1 == s {print $2}' "$L/requises.txt" | grep -vxFf "$L/def-$so.txt" | sed 's/^/    manquante : /'
    nok=$((nok + d))
  done < "$L/trouves.tsv"
  n6=$(awk '{print $1}' "$L/requises.txt" | sort -u | grep -cvxFf <(cut -f1 "$L/trouves.tsv"))
  echo "  bibliothèques de versions requises hors des NEEDED trouvés : $n6"
  if [ ! -s "$L/requises.txt" ]; then verdict P6 "non établie (aucun couple requis lu)"
  elif [ "$nok" = 0 ] && [ "$n6" = 0 ]; then verdict P6 tenue; else verdict P6 "non tenue ($nok version(s) manquante(s), $n6 bibliothèque(s) hors liste)"; fi
  echo "## P7, P8 : exécutions sous bwrap"
  ld=$(find "$L/noble" -type f -name ld-linux-x86-64.so.2 | head -1)
  lp=$(cut -f2 "$L/trouves.tsv" | while read -r f; do dirname "$L/noble/$f"; done | sort -u | paste -sd:)
  echo "  chargeur de noble : ${ld#"$L"/} ; chemins de bibliothèques : $(echo "$lp" | tr ':' '\n' | sed "s#^$L/##" | paste -sd' ')"
  echo "  témoin de confinement : $(bw "$L" /bin/sh -c 'touch "$1" 2>&1 | head -1; test -e "$1" && echo vu || echo absent' _ "$W/temoin-hors")"
  attendu "fichier témoin hors du passage, absent sur l'hôte" "$(test -e "$W/temoin-hors" && echo présent || echo absent)" absent
  ver=$(bw "$L" "$L/node-seul/node" --version 2>&1 | head -1)
  attendu "node --version, bibliothèques de l'hôte" "$ver" "$V"
  [ "$ver" = "$V" ] && verdict P8 tenue || verdict P8 "non tenue ($ver)"
  bw "$L" "$ld" --library-path "$lp" --list "$L/node-seul/node" > "$L/list.txt" 2>&1
  awk '{for (i = 1; i <= NF; i++) if ($i == "=>") print $(i + 1); if (NF == 2 && $1 ~ /^\//) print $1}' "$L/list.txt" | sed "s#^$L/##" | sed 's/^/    résolue : /'
  n7=$(awk '{for (i = 1; i <= NF; i++) if ($i == "=>") print $(i + 1)}' "$L/list.txt" | grep -vc "^$L/noble/")
  echo "  bibliothèques résolues hors des paquets de noble : $n7 ; lignes « not found » : $(grep -c 'not found' "$L/list.txt")"
  ver=$(bw "$L" "$ld" --library-path "$lp" "$L/node-seul/node" --version 2>&1 | head -1)
  attendu "node --version sous le chargeur de noble" "$ver" "$V"
  r=$(awk '{for (i = 1; i <= NF; i++) if ($i == "=>") print $(i + 1)}' "$L/list.txt" | grep -c .)
  echo "  lignes résolues : $r ; NEEDED : $(grep -c . "$L/needed.txt")"
  if [ "$r" -lt "$(grep -c . "$L/needed.txt")" ]; then verdict P7 "non établie ($r ligne(s) résolue(s) pour $(grep -c . "$L/needed.txt") NEEDED)"
  elif [ "$n7" = 0 ] && [ "$(grep -c 'not found' "$L/list.txt")" = 0 ] && [ "$ver" = "$V" ]; then verdict P7 tenue; else verdict P7 "non tenue ($n7 hors noble, version $ver)"; fi
  echo "## P9 : build.mjs, trois passages sur trois extractions neuves de la même source"
  attendu "source : deux copies identiques" "$(s64 "$SRC")" "$(s64 "$SRC2")"
  pre=$(grep -oE 'sha256 `[0-9a-f]{8}' "$PRED" | head -1 | grep -oE '[0-9a-f]{8}$')
  attendu "source : préfixe du sha256 lu dans les prédictions" "$(s64 "$SRC" | cut -c1-8)" "${pre:-absent}"
  ok9=1
  for x in a c b; do
    mkdir "$L/src-$x"; tar -xzf "$SRC" -C "$L/src-$x"
    d=$L/src-$x/sample-app-1.0.0/web
    [ ! -e "$d/dist" ] || { echo "  dist présent avant le build ($x)"; ok9=0; }
    case $x in
      a) bw "$d" "$L/node-seul/node" build.mjs > "$L/build-$x.txt" 2>&1 ;;
      c) bw "$d" "$ld" --library-path "$lp" "$L/node-seul/node" build.mjs > "$L/build-$x.txt" 2>&1 ;;
      b) bw "$d" "$NODE22/bin/node" build.mjs > "$L/build-$x.txt" 2>&1 ;;
    esac
    rc=$?; eval "rc_$x=$rc"
    echo "  passage $x : code $rc ; sortie $(grep -c . "$L/build-$x.txt") ligne(s)"
    dist_somme "$d/dist" > "$L/dist-$x.txt"
    sed "s/^/    $x : /" "$L/dist-$x.txt" | awk '{print $1, $2, $3, substr($4, 1, 16) "…"}'
  done
  attendu "version du témoin (node de mise)" "$(bw "$L" "$NODE22/bin/node" --version 2>&1 | head -1)" v22.22.0
  attendu "dist : v26 seule (hôte) = v26 seule (noble)" "$(s64 "$L/dist-a.txt")" "$(s64 "$L/dist-c.txt")"
  attendu "dist : v26 seule (hôte) = node 22.22.0 de l'hôte" "$(s64 "$L/dist-a.txt")" "$(s64 "$L/dist-b.txt")"
  attendu "dist : deux fichiers" "$(grep -c . "$L/dist-a.txt")" 2
  if [ "$rc_a" != 0 ] || [ "$rc_b" != 0 ]; then
    verdict P9 "non tenue (build.mjs en échec : v26 avec l'hôte, code $rc_a ; témoin 22.22.0, code $rc_b)"
  elif [ "$rc_c" != 0 ] && [ "$ver" = "$V" ]; then
    verdict P9 "non établie (build.mjs échoue sous le chargeur explicite de noble alors que --version y passe : la méthode peut être en cause)"
  elif [ "$ok9" = 1 ] && [ "$(s64 "$L/dist-a.txt")" = "$(s64 "$L/dist-c.txt")" ] && [ "$(s64 "$L/dist-a.txt")" = "$(s64 "$L/dist-b.txt")" ] && [ "$(grep -c . "$L/dist-a.txt")" = 2 ]; then
    verdict P9 tenue; else verdict P9 "non tenue"; fi
  echo "## P10"
  if [ "$(test -e "$W/temoin-hors" && echo 1 || echo 0)" = 0 ]; then verdict P10 "tenue pour les exécutions (bwrap, témoin absent) ; journal filtré"; else verdict P10 "non tenue"; fi
}
debut=$(date -u +%FT%TZ)
mkdir -p "$C16"
B=${BRUT:-$C16/u24-node-n3-brut-$E-$$.txt}   # journal brut, gardé hors git (chemins personnels non filtrés) ; BRUT : banc
{
  echo "# u24-node-n3.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  [ -z "${ACCORD:-}" ] || echo "accord du propriétaire, recopié : « $ACCORD »"
  "etape_$E"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$B" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e '/jeton|token/I c\[ligne masquée : motif jeton|token]' "$B" > "$J"
c=0; [ "$(grep -c '^KO   \|^ARRÊT' "$J")" = 0 ] || c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
