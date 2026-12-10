#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : premier relevé de noble et de l'image d'amorce. Prédictions U1 à U15 et critère du Go :
# resultats/u24-releve-predictions.md (fac6f916, retouché en 48070ed3). Accord nommé : « Lancer le relevé (Reco.) »,
# question 2026-12-10T20:56:13Z, réponse 20:56:17Z (journal de la session).
#   Hôtes : snapshot.ubuntu.com (12 fichiers au plus, 24 requêtes au plus), auth.docker.io et index.docker.io (crane,
#   manifestes seulement, aucune couche ni config). Aucun .deb, aucun autre hôte, rien dans le cluster, Zot, les VM.
# Étapes (une par journal, resultats/u24-releve-<étape>.log, refusé s'il existe) :
#   cles     hors réseau : copie du trousseau d'Ubuntu de J2 dans un dossier gpg neuf, sha256 comparé au préfixe de
#            j2-predictions.md (ligne 34), gpgv sur les InRelease gardés par J1 (noble) et J2 (noble-updates), témoin altéré
#   reseau   ACCORD exigé ; cles, puis noble, noble-updates, noble-security, noble-backports au même horodatage T :
#            InRelease, puis main et universe binary-amd64/Packages.xz (sha256 et taille de l'InRelease vérifié)
#   image    ACCORD exigé, après reseau (dossier D) ; crane --verbose vers un fichier du cache : digest et manifeste de
#            l'étiquette 24.04, index du verdict (lu dans j1-images.log) par digest, manifeste amd64 de l'index proposé ;
#            hôtes tirés des seules lignes de requête (--> GET|HEAD)
#   lecture  hors réseau, sur le dossier gardé : Go et critère, outils, paquets du chroot, règle du digest ; rejouable
#   reprise  ajoutée après le relevé du 10/12 (5xx de snapshot.ubuntu.com), accord « Reprendre à T (Reco.) », question
#            2026-12-10T21:08:00Z, réponse 21:08:10Z : même hôte, même T, huit fichiers au plus (InRelease de noble-updates
#            d'abord, ses index, index de noble-security sur l'InRelease gardé et revérifié, puis noble-backports), seize
#            requêtes au plus et vingt-quatre en cumul (hotes.txt non remis à zéro), arrêt au premier 5xx ; corps des
#            réponses autres que 200 gardés dans le cache (<fichier>.corps-<code>), jamais dans git
# curl sans -L : une redirection suivie au plus, vers le même hôte seulement (geste de lire() de j1-releve.sh).
# Statuts de gpgv : VALIDSIG, NO_PUBKEY, ERRSIG, BADSIG, EXPKEYSIG, REVKEYSIG, EXPSIG et identifiants seulement.
# Usage (racine du dépôt) : ACCORD="Lancer le relevé (Reco.)" mise exec -- bash poc/bricks/16-matrice-complete/u24-releve.sh cles|reseau|image|lecture
#   reprise : ACCORD="Reprendre à T (Reco.)" bash poc/bricks/16-matrice-complete/u24-releve.sh reprise
set -uo pipefail
export LC_ALL=C
umask 077
E=${1:?étape : cles, reseau, image, lecture ou reprise}
R=poc/bricks/16-matrice-complete
HOTE=snapshot.ubuntu.com
T_SNAP=20261210T000000Z
T_EPOCH=$(date -u -d 2026-12-10T00:00:00Z +%s)
BASE=https://$HOTE/ubuntu/$T_SNAP/dists
SUITES="noble noble-updates noble-security noble-backports"
COMPOSANTS="main universe"
IMG=docker.io/library/ubuntu
D=${D:-$HOME/.cache/supply-chain-poc/16/u24}
G=${G:-$HOME/.cache/supply-chain-poc/16/j2/u24-gnupg}
J=${J:-$R/resultats/u24-releve-$E.log}
TROUSSEAU=$HOME/.cache/supply-chain-poc/16/j2/locale/ubuntu.gpg
J1_INRELEASE=$HOME/.cache/supply-chain-poc/16/j1/index/ubuntu2404-InRelease
J2_UPDATES=$HOME/.cache/supply-chain-poc/16/j2/reseau/noble-updates-20261105T000000Z
J2_PRED=$R/resultats/j2-predictions.md
J1_IMAGES=$R/resultats/j1-images.log
CHROOT_D12=$R/debian12/chroot-bookworm.txt
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
for x in "$TROUSSEAU" "$J1_INRELEASE" "$J2_UPDATES" "$J2_PRED" "$J1_IMAGES" "$CHROOT_D12"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
case $E in
  cles) test ! -e "$G" || { echo "existe déjà : $G"; exit 1; } ;;
  reseau) [ "${ACCORD:-}" = "Lancer le relevé (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
          for x in "$D" "$G"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done ;;
  image) [ "${ACCORD:-}" = "Lancer le relevé (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
         test -d "$D" || { echo "dossier absent (reseau d'abord) : $D"; exit 1; }
         test ! -e "$D/image" || { echo "existe déjà : $D/image"; exit 1; }
         command -v crane > /dev/null || { echo "crane absent (lancer sous mise exec)"; exit 1; } ;;
  lecture) test -s "$D/noble/integre" || { echo "index de noble absent ou non vérifié : $D/noble"; exit 1; } ;;
  reprise) [ "${ACCORD:-}" = "Reprendre à T (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
           test -s "$D/noble/integre" && test -s "$D/noble-security/InRelease" && test -s "$D/hotes.txt" && test -s "$G/cles.gpg" \
             || { echo "état du relevé incomplet (noble, InRelease de noble-security, hotes.txt, trousseau)"; exit 1; } ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
ge() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -1)" = "$2" ]; }   # $1 >= $2 (versions amont)
amont() { local v=${1#*:}; echo "${v%%-*}"; }                                # sans époque ni révision
ARRET=0; PLAFOND=24; CODE=
budget() { [ "$(wc -l < "$D/hotes.txt")" -lt "$PLAFOND" ]; }
lire() { # $1 = URL HTTPS, $2 = fichier, $3 = délai (s) ; une redirection suivie au plus, vers le même hôte seulement
  local u=$1 o=$2 t=$3 h c l lh
  if [ "$ARRET" = 1 ]; then echo "  $u : non tenté (arrêt après un 5xx)"; CODE=non-tente; return 1; fi
  if ! budget; then echo "  $u : non tenté (plafond de $PLAFOND requêtes atteint)"; ARRET=1; CODE=non-tente; return 1; fi
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$D/hotes.txt"
  read -r c l < <(curl -sS --proto '=https' --max-time "$t" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$D/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"
        if ! budget; then echo "  redirection non suivie : plafond de $PLAFOND requêtes atteint"; ARRET=1; CODE=plafond; return 1; fi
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
  CODE=$c
  if [ "$c" != 200 ] && [ -e "$o" ]; then mv -f "$o" "$o.corps-$c"; echo "  corps gardé dans le cache : $(stat -c %s "$o.corps-$c") octets"; fi
  case $c in 5??|000) ARRET=1 ;; esac
  [ "$c" = 200 ]
}
statuts() { # fichier InRelease : statuts de gpgv, identifiants seulement (jamais GOODSIG ni uid)
  gpgv --homedir "$G" --keyring "$G/cles.gpg" --status-fd 1 "$1" 2>/dev/null | awk '
    $2 == "VALIDSIG" {print "VALIDSIG", $3, $4, "clé principale", $NF; next}
    $2 == "NO_PUBKEY" || $2 == "ERRSIG" || $2 == "BADSIG" || $2 == "EXPKEYSIG" || $2 == "REVKEYSIG" || $2 == "EXPSIG" {print $2, $3}'
}
cles() { # copie et compare ; renvoie 1 si l'empreinte du trousseau diffère. Fixe A (clé principale attendue, lue dans J2)
  local k0=$KO p
  mkdir -m 700 "$G"
  cp "$TROUSSEAU" "$G/cles.gpg"
  p=$(sed -n 34p "$J2_PRED" | grep -oE 'sha256 `[0-9a-f]+' | grep -oE '[0-9a-f]+$')
  attendu "préfixe du sha256 du trousseau lu dans j2-predictions.md (ligne 34) : 16 caractères" "${#p}" 16
  attendu "sha256 du trousseau de J2, préfixe (U3)" "$(sha256sum < "$TROUSSEAU" | cut -c1-16)" "${p:-?}"
  attendu "copie identique au trousseau de J2" "$(sha256sum < "$G/cles.gpg" | cut -c1-64)" "$(sha256sum < "$TROUSSEAU" | cut -c1-64)"
  A=$(sed -n 117p "$J2_PRED" | grep -oE 'VALIDSIG [0-9A-F]{40}' | awk '{print $2}')
  attendu "clé principale attendue lue dans j2-predictions.md (ligne 117) : 40 caractères" "${#A}" 40
  [ "$KO" = "$k0" ]
}
signes() { # $1 = InRelease, $2 = libellé, $3 = fichier des statuts : un VALIDSIG par A seulement, aucun autre statut
  statuts "$1" | tee "$3" | sed 's/^/  /'
  attendu "$2 : signataires valides, clés principales (U3)" "$(awk '$1 == "VALIDSIG" {print $NF}' "$3" | sort -u | paste -sd' ')" "$A"
  attendu "$2 : statuts autres que VALIDSIG" "$(grep -vc '^VALIDSIG' "$3")" 0
}
index_xz() { # $1 = InRelease vérifié, $2 = base de l'URL de la suite, $3 = dossier de la suite, $4 = composant
  local l h s nom
  nom=$(basename "$3")/$4
  mkdir -p "$3/$4"
  l=$(awk -v f="$4/binary-amd64/Packages.xz" '/^SHA256:/ {g = 1; next} /^[A-Z]/ {g = 0} g && $3 == f {print $1, $2}' "$1")
  [ -n "$l" ] || { attendu "$nom : Packages.xz nommé dans l'InRelease" non oui; return; }
  h=${l% *}; s=${l#* }
  if lire "$2/$4/binary-amd64/Packages.xz" "$3/$4/Packages.xz" 300; then
    attendu "$nom : sha256 de Packages.xz (InRelease, U6)" "$(sha256sum < "$3/$4/Packages.xz" | cut -c1-64)" "$h"
    attendu "$nom : taille de Packages.xz (InRelease, U6)" "$(stat -c %s "$3/$4/Packages.xz")" "$s"
    [ "$(sha256sum < "$3/$4/Packages.xz" | cut -c1-64)" = "$h" ] && xz -dc "$3/$4/Packages.xz" > "$3/$4/Packages" \
      && echo "  $nom : $(stat -c %s "$3/$4/Packages") octets décompressés"
  else
    attendu "$nom : Packages.xz servi" non oui
  fi
}
go_paquets() { # fichier Packages : Package, Version, Depends des paquets golang-go et golang-X.Y-go
  awk 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; d = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10); if ($i ~ /^Depends: /) d = substr($i, 10) } if (n ~ /^golang-go$/ || n ~ /^golang-[0-9][0-9.]*-go$/) print n "\t" v "\t" d}' "$1" | sort -V
}
champ() { # paquet champ fichier-Packages : valeur du champ pour chaque strophe du paquet
  awk -v p="$1" -v c="$2" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; for (i = 1; i <= NF; i++) { if ($i ~ "^Package: ") n = substr($i, 10); if (index($i, c ": ") == 1) v = substr($i, length(c) + 3) } if (n == p) print v}' "$3"
}
index_lus() { # suite/composant des index vérifiés
  local s c
  for s in $SUITES; do [ -s "$D/$s/integre" ] || continue; for c in $COMPOSANTS; do [ -s "$D/$s/$c/Packages" ] && echo "$s/$c"; done; done
}
etape_cles() {
  echo "## trousseau d'Ubuntu (copie de J2, dossier gpg neuf), hors réseau"
  cles || echo "ARRÊT : trousseau non conforme"
  echo "## essai : gpgv sur l'InRelease de noble gardé par J1 et sur celui de noble-updates gardé par J2 (05/11)"
  signes "$J1_INRELEASE" "noble, J1" "$G/statuts-j1.txt"
  signes "$J2_UPDATES" "noble-updates, J2" "$G/statuts-j2.txt"
  echo "## témoin négatif : copie altérée (ligne Date) de l'InRelease de J1"
  sed '0,/^Date: /s/^Date: /Date: 0/' "$J1_INRELEASE" > "$G/inrelease-altere"
  statuts "$G/inrelease-altere" > "$G/statuts-altere.txt"; sed 's/^/  /' "$G/statuts-altere.txt"
  attendu "témoin négatif : VALIDSIG, au moins un BADSIG" "$(grep -c '^VALIDSIG' "$G/statuts-altere.txt"),$(grep -q '^BADSIG' "$G/statuts-altere.txt" && echo oui || echo non)" "0,oui"
}
suite() { # $1 = suite : InRelease, signature, puis les index ; écrit integre si tout est conforme
  local s=$1 k0=$KO dj dt
  mkdir -p "$D/$s"
  echo "## $s, $T_SNAP"
  if ! lire "$BASE/$s/InRelease" "$D/$s/InRelease" 30; then
    echo "  corps de la réponse : $(stat -c %s "$D/$s/InRelease" 2>/dev/null || echo 0) octets, vidé"
    : > "$D/$s/InRelease"
    case $s in
      noble|noble-updates) attendu "$s : InRelease servi" non oui ;;
      noble-security) verdict U5 "non tenue : InRelease non servi par $HOTE/ubuntu (résultat, pas un échec)" ;;
      noble-backports) verdict U5b "non tenue : InRelease non servi (résultat, pas un échec)" ;;
    esac
    return
  fi
  echo "  $(grep -E '^(Suite|Codename|Version|Date|Valid-Until|Components):' "$D/$s/InRelease" | paste -sd';')"
  echo "  sha256 de l'InRelease : $(sha256sum < "$D/$s/InRelease" | cut -c1-64)"
  signes "$D/$s/InRelease" "$s" "$D/$s/statuts.txt"
  case $s in
    noble) attendu "noble : sha256 de l'InRelease égal à celui de J1 (U2)" "$(sha256sum < "$D/$s/InRelease" | cut -c1-64)" "$(sha256sum < "$J1_INRELEASE" | cut -c1-64)" ;;
    noble-updates)
      dj=$(date -u -d "$(grep -m1 '^Date:' "$J2_UPDATES" | cut -d' ' -f2-)" +%s)
      dt=$(date -u -d "$(grep -m1 '^Date:' "$D/$s/InRelease" | cut -d' ' -f2-)" +%s 2>/dev/null || echo 0)
      # U4 est une prédiction, pas un contrôle d'intégrité : verdict seul, la poche est lue quoi qu'il en soit
      if [ "$dt" -gt "$dj" ] && [ "$dt" -le "$T_EPOCH" ] && [ "$(sha256sum < "$D/$s/InRelease" | cut -c1-64)" != "$(sha256sum < "$J2_UPDATES" | cut -c1-64)" ]; then
        verdict U4 tenue
      else
        verdict U4 "non tenue (Date entre J2 et T, sha256 différent de J2 : pas les deux)"
      fi ;;
  esac
  if [ "$KO" != "$k0" ]; then echo "ARRÊT de $s : InRelease non conforme, index non tirés"; return; fi
  for c in $COMPOSANTS; do index_xz "$D/$s/InRelease" "$BASE/$s" "$D/$s" "$c"; done
  [ "$KO" = "$k0" ] && date -u +%FT%TZ > "$D/$s/integre"
  case $s in
    noble-security) [ "$KO" = "$k0" ] && verdict U5 tenue || verdict U5 "non tenue (servi, non conforme)" ;;
    noble-backports) [ "$KO" = "$k0" ] && verdict U5b tenue || verdict U5b "non tenue (servi, non conforme)" ;;
  esac
}
etape_reseau() {
  local s
  mkdir -p "$D"; : > "$D/curl-err.txt"; : > "$D/hotes.txt"; : > "$D/non-suivies.txt"
  echo "## trousseau d'Ubuntu (copie de J2, dossier gpg neuf)"
  if ! cles; then echo "ARRÊT avant toute requête : trousseau non conforme"; return; fi
  for s in $SUITES; do suite "$s"; done
  echo "## Valid-Until (U7)"
  for s in $SUITES; do [ -s "$D/$s/InRelease" ] && echo "  $s : $(grep -c '^Valid-Until:' "$D/$s/InRelease")"; done
  [ "$(cat "$D"/*/InRelease 2>/dev/null | grep -c '^Valid-Until:')" = 0 ] && verdict U7 tenue || verdict U7 "non tenue (champ présent)"
  echo "## hôtes joints par curl (U1)"
  sort "$D/hotes.txt" | uniq -c | sed 's/^/  /'
  attendu "hôtes joints par curl : $HOTE seul" "$(sort -u "$D/hotes.txt" | paste -sd' ')" "$HOTE"
  echo "  requêtes : $(wc -l < "$D/hotes.txt") (accord : vingt-quatre au plus) ; redirections non suivies : $(wc -l < "$D/non-suivies.txt") ; lignes d'erreur de curl : $(wc -l < "$D/curl-err.txt")"
  attendu "requêtes de curl : vingt-quatre au plus" "$([ "$(wc -l < "$D/hotes.txt")" -le 24 ] && echo oui || echo non)" oui
  grep -oE 'https?://[A-Za-z0-9.-]+|host [A-Za-z0-9.-]+|resolve host: [A-Za-z0-9.-]+' "$D/curl-err.txt" | sort | uniq -c | sed 's/^/  /'
}
cr() { timeout 60 crane --verbose "$@" 2>>"$D/crane-verbeux.txt"; }
etape_image() {
  local I=$D/image dv dt di da cr_v cr_t hv
  mkdir -p "$I"; : > "$D/crane-verbeux.txt"
  dv=$(grep -A1 -x '### docker.io/library/ubuntu:24.04' "$J1_IMAGES" | grep -oE 'sha256:[0-9a-f]{64}' | head -1)
  attendu "digest du verdict lu dans j1-images.log : 71 caractères" "${#dv}" 71
  echo "## étiquette 24.04"
  dt=$(cr digest "$IMG:24.04"); echo "  digest servi : $dt"
  cr manifest "$IMG:24.04" > "$I/index-etiquette.json"; echo "  rc manifest : $?"
  attendu "manifeste de l'étiquette : sha256 égal au digest servi" "sha256:$(sha256sum < "$I/index-etiquette.json" | cut -c1-64)" "$dt"
  echo "## index du verdict, par digest"
  cr manifest "$IMG@$dv" > "$I/index-verdict.json"; cr_v=$?
  echo "  rc manifest : $cr_v"
  if [ "$cr_v" = 0 ] && [ "sha256:$(sha256sum < "$I/index-verdict.json" | cut -c1-64)" = "$dv" ]; then
    hv=oui; echo "  servi et intègre (sha256 du contenu égal au digest)"
  else
    hv=non; echo "  non servi ou non intègre"
  fi
  echo "  étiquette = verdict : $([ "$dt" = "$dv" ] && echo oui || echo non)"
  [ "$hv" = oui ] && [ "$dt" != "$dv" ] && verdict U14 tenue || verdict U14 "non tenue (servi par digest : $hv ; étiquette égale au verdict : $([ "$dt" = "$dv" ] && echo oui || echo non))"
  echo "## règle du digest"
  if [ "$hv" = oui ]; then di=$dv; cp "$I/index-verdict.json" "$I/index-propose.json"; echo "  proposé : index du verdict"
  else di=$dt; cp "$I/index-etiquette.json" "$I/index-propose.json"; echo "  proposé : index de l'étiquette"; fi
  echo "$di" > "$I/digest-propose"
  python3 -I - "$I/index-propose.json" > "$I/amd64.txt" <<'PY'
import json, sys
x = json.load(open(sys.argv[1]))
for m in x.get("manifests", []):
    p = m.get("platform", {})
    if p.get("os") == "linux" and p.get("architecture") == "amd64" and not p.get("variant"):
        a = m.get("annotations", {})
        print(m["digest"], a.get("org.opencontainers.image.created", "?"), a.get("org.opencontainers.image.revision", "?"))
PY
  echo "  descripteur amd64 de l'index proposé (digest, created, revision) : $(paste -sd' ' "$I/amd64.txt")"
  attendu "un seul descripteur linux/amd64" "$(wc -l < "$I/amd64.txt")" 1
  read -r da cr_t _ < "$I/amd64.txt"
  attendu "created antérieur ou égal à T (U15, indice)" "$([ "$(date -u -d "${cr_t:-x}" +%s 2>/dev/null || echo 99999999999)" -le "$T_EPOCH" ] && echo oui || echo non)" oui
  echo "## manifeste amd64 de l'index proposé, par digest"
  cr manifest "$IMG@$da" > "$I/amd64.json"; echo "  rc manifest : $?"
  attendu "manifeste amd64 : sha256 égal au digest du descripteur" "sha256:$(sha256sum < "$I/amd64.json" | cut -c1-64)" "$da"
  echo "  couches nommées (non tirées) : $(jq -r '.layers | length' "$I/amd64.json" 2>/dev/null)"
  [ "$di" = "$dv" ] && [ "$KO" = 0 ] && verdict U15 tenue || verdict U15 "non tenue (proposé : $([ "$di" = "$dv" ] && echo verdict || echo étiquette))"
  echo "## hôtes joints par crane (lignes de requête du mode verbeux seulement, U1)"
  grep -oE -- '--> [A-Z]+ https://[A-Za-z0-9.-]+' "$D/crane-verbeux.txt" | awk '{print $3}' | sed 's#https://##' | sort | uniq -c | sed 's/^/  /' | tee "$I/hotes-crane.txt"
  attendu "lignes de requête reconnues dans le mode verbeux" "$([ -s "$I/hotes-crane.txt" ] && echo oui || echo non)" oui
  attendu "hôtes joints par crane" "$(awk '{print $2}' "$I/hotes-crane.txt" | sort -u | paste -sd' ')" "auth.docker.io index.docker.io"
  echo "  fichier verbeux gardé jusqu'à la lecture du journal, puis vidé par l'étape lecture : $(wc -l < "$D/crane-verbeux.txt") lignes"
}
etape_lecture() {
  local l c x d toutes ligne mm v
  : > "$D/outils.txt"
  echo "## index lus : $(index_lus | paste -sd' ')"
  echo "## Go (U8)"
  : > "$D/go.tsv"
  for l in $(index_lus); do go_paquets "$D/$l/Packages" | sed "s#^#$l\t#"; done | tee "$D/go.tsv" | sed 's/^/  /'
  toutes=$(awk -F'\t' '$2 != "golang-go" {print $3}' "$D/go.tsv" | while read -r x; do amont "$x"; done | sort -V -u)
  echo "golang-go dépend de : $(awk -F'\t' '$2 == "golang-go" {print $1 "\t" $4}' "$D/go.tsv" | while IFS=$'\t' read -r l d; do echo "$l:$(grep -oE 'golang-[0-9][0-9.]*-go' <<<"$d" | head -1)"; done | paste -sd' ')"
  ligne=1
  for x in $toutes; do ge "$x" 1.24 && [ "$ligne" -lt 2 ] && ligne=2; done
  for x in $toutes; do ge "$x" 1.27 && [ "$ligne" -lt 4 ] && ligne=4; done
  for x in $toutes; do ge "$x" 1.26.11 && ! ge "$x" 1.27 && ligne=3; done
  echo "versions amont de golang-X.Y-go lues : $(paste -sd' ' <<<"$toutes")"
  echo "CRITÈRE : ligne $ligne du tableau (poches lues : $(index_lus | cut -d/ -f1 | sort -u | paste -sd' '))"
  if [ "$(index_lus | cut -d/ -f1 | sort -u | wc -l)" != 4 ]; then
    verdict U8 "non établie (poches lues : $(index_lus | cut -d/ -f1 | sort -u | paste -sd' ') ; ligne $ligne sur celles-ci)"
  elif [ "$ligne" = 1 ] || [ "$ligne" = 2 ]; then verdict U8 tenue
  else verdict U8 "non tenue (ligne $ligne)"; fi
  echo "## outils et paquets du chroot (poche/composant : version)"
  for x in nodejs debhelper apt dpkg mmdebstrap sbuild libsbuild-perl uidmap iproute2; do
    v=$(for l in $(index_lus); do champ "$x" Version "$D/$l/Packages" | sed "s#^#$l #"; done | paste -sd';')
    echo "  $x : ${v:-absent}"
    echo "$x ${v:-absent}" >> "$D/outils.txt"
  done
  grep -q '^nodejs absent' "$D/outils.txt" && verdict U9 "non tenue (nodejs absent)" || verdict U9 tenue
  v=$(grep '^debhelper ' "$D/outils.txt" | grep -oE ' [^ ;]+(;|$)' | tr -d ' ;' | while read -r x; do amont "$x"; done | sort -V | tail -1)
  [ -n "$v" ] && ge "$v" 13 && verdict U10 tenue || verdict U10 "non tenue (debhelper ${v:-absent})"
  mm=$(grep '^mmdebstrap ' "$D/outils.txt" | grep -oE ' [^ ;]+(;|$)' | tr -d ' ;' | while read -r x; do amont "$x"; done | sort -V | tail -1)
  echo "mmdebstrap amont le plus haut : ${mm:-absent} (VM de rejeu : 1.5.7, relevé sans critère)"
  c=0; for x in mmdebstrap sbuild libsbuild-perl uidmap iproute2; do grep -q "^$x absent" "$D/outils.txt" && c=$((c + 1)); done
  [ "$c" = 0 ] && [ -n "$mm" ] && [ "$mm" != 1.5.7 ] && verdict U11 tenue || verdict U11 "non tenue ($c absent(s) ; mmdebstrap ${mm:-absent})"
  verdict U12 "relevé (apt et dpkg ci-dessus)"
  echo "## noms de chroot-bookworm.txt face à noble (U13)"
  awk '{print $1}' "$CHROOT_D12" | sort -u > "$D/d12-noms"
  for l in $(index_lus); do awk 'BEGIN {RS = ""; FS = "\n"} {for (i = 1; i <= NF; i++) if ($i ~ /^Package: /) print substr($i, 10)}' "$D/$l/Packages"; done | sort -u > "$D/noble-noms"
  c=$(comm -23 "$D/d12-noms" "$D/noble-noms" | wc -l)
  echo "noms : $(wc -l < "$D/d12-noms") ; absents de noble : $c"
  comm -23 "$D/d12-noms" "$D/noble-noms" | sed 's/^/  /'
  [ "$c" -ge 1 ] && verdict U13 tenue || verdict U13 "non tenue (0 absent)"
  echo "## image (rappel de l'étape image)"
  if [ -s "$D/image/digest-propose" ]; then
    echo "  index proposé : $(cat "$D/image/digest-propose") ; amd64 (digest, created, revision) : $(cat "$D/image/amd64.txt")"
    if [ -s "$D/image/hotes-crane.txt" ]; then : > "$D/crane-verbeux.txt"; echo "  fichier verbeux de crane vidé"
    else echo "  fichier verbeux de crane GARDÉ : aucune ligne de requête reconnue (diagnostic)"; fi
  else echo "  étape image non faite"; fi
}
non_servi() { # $1 = libellé, $2 = prédiction : 404 = résultat ; 5xx, 000 ou non tenté = non établie
  case $CODE in
    404) verdict "$2" "non tenue : $1 non servi, 404 (résultat, pas un échec)" ;;
    *) verdict "$2" "non établie : $1 non servi ($CODE)" ;;
  esac
}
poche_r() { # $1 = suite ; $2 = oui si l'InRelease est à tirer ; index main et universe ; integre si tout est conforme
  local s=$1 k0=$KO dj dt c
  mkdir -p "$D/$s"
  echo "## $s, $T_SNAP"
  if [ "$2" = oui ]; then
    if ! lire "$BASE/$s/InRelease" "$D/$s/InRelease" 30; then
      [ "$s" = noble-updates ] && { non_servi "InRelease de $s" UR1; non_servi "InRelease de $s" U4; }
      [ "$s" = noble-backports ] && non_servi "InRelease de $s" U5b
      return
    fi
    [ "$s" = noble-updates ] && verdict UR1 tenue
    echo "  $(grep -E '^(Suite|Codename|Version|Date|Valid-Until):' "$D/$s/InRelease" | paste -sd';')"
    echo "  sha256 de l'InRelease : $(sha256sum < "$D/$s/InRelease" | cut -c1-64)"
    signes "$D/$s/InRelease" "$s" "$D/$s/statuts.txt"
    if [ "$s" = noble-updates ]; then
      dj=$(date -u -d "$(grep -m1 '^Date:' "$J2_UPDATES" | cut -d' ' -f2-)" +%s)
      dt=$(date -u -d "$(grep -m1 '^Date:' "$D/$s/InRelease" | cut -d' ' -f2-)" +%s 2>/dev/null || echo 0)
      if [ "$dt" -gt "$dj" ] && [ "$dt" -le "$T_EPOCH" ] && [ "$(sha256sum < "$D/$s/InRelease" | cut -c1-64)" != "$(sha256sum < "$J2_UPDATES" | cut -c1-64)" ]; then
        verdict U4 tenue
      else verdict U4 "non tenue (Date entre J2 et T, sha256 différent de J2 : pas les deux)"; fi
    fi
    [ "$s" = noble-backports ] && { [ "$KO" = "$k0" ] && verdict U5b tenue || verdict U5b "non tenue (signature non conforme)"; }
    if [ "$KO" != "$k0" ]; then echo "ARRÊT de $s : InRelease non conforme, index non tirés"; return; fi
  fi
  for c in $COMPOSANTS; do
    if [ "$ARRET" = 1 ]; then echo "  $s/$c : non tenté (arrêt après un 5xx ou plafond)"; continue; fi
    index_xz "$D/$s/InRelease" "$BASE/$s" "$D/$s" "$c"
  done
  if [ "$KO" = "$k0" ] && [ -s "$D/$s/main/Packages" ] && [ -s "$D/$s/universe/Packages" ]; then
    date -u +%FT%TZ > "$D/$s/integre"; echo "  $s : index vérifiés (U6)"
  else echo "  $s : index incomplets (U6 non établie pour cette poche)"; fi
}
etape_reprise() {
  local n0 sec c f
  n0=$(wc -l < "$D/hotes.txt")
  echo "## état repris : $n0 requêtes déjà faites (plafond cumulé : $PLAFOND)"
  A=$(sed -n 117p "$J2_PRED" | grep -oE 'VALIDSIG [0-9A-F]{40}' | awk '{print $2}')
  attendu "trousseau du relevé égal à celui de J2" "$(sha256sum < "$G/cles.gpg" | cut -c1-64)" "$(sha256sum < "$TROUSSEAU" | cut -c1-64)"
  echo "## noble-security : InRelease gardé, revérifié hors réseau"
  sec=$(awk '/^## noble-security/ {f = 1} f && /sha256 de l.InRelease : / {print $NF; exit}' "$R/resultats/u24-releve-reseau.log")
  attendu "noble-security : sha256 de l'InRelease gardé égal à celui du journal du relevé" "$(sha256sum < "$D/noble-security/InRelease" | cut -c1-64)" "${sec:-?}"
  signes "$D/noble-security/InRelease" "noble-security (gardé)" "$D/noble-security/statuts-reprise.txt"
  if [ "$KO" != 0 ]; then echo "ARRÊT avant toute requête : état repris non conforme"; return; fi
  echo "## corps des 5xx laissés par le relevé dans les index de noble-security : mis de côté avant toute requête"
  for c in $COMPOSANTS; do
    f=$D/noble-security/$c/Packages.xz
    if [ -e "$f" ]; then mv -f "$f" "$f.corps-releve"; echo "  $c : $(stat -c %s "$f.corps-releve") octets, gardé sous Packages.xz.corps-releve"; fi
  done
  poche_r noble-updates oui
  poche_r noble-security non
  poche_r noble-backports oui
  echo "## hôtes joints par curl, en cumul (UR3)"
  sort "$D/hotes.txt" | uniq -c | sed 's/^/  /'
  echo "  requêtes de la reprise : $(( $(wc -l < "$D/hotes.txt") - n0 )) (accord : seize au plus) ; en cumul : $(wc -l < "$D/hotes.txt") (vingt-quatre au plus)"
  attendu "hôtes joints par curl : $HOTE seul" "$(sort -u "$D/hotes.txt" | paste -sd' ')" "$HOTE"
  attendu "requêtes en cumul : vingt-quatre au plus" "$([ "$(wc -l < "$D/hotes.txt")" -le 24 ] && echo oui || echo non)" oui
  [ "$(sort -u "$D/hotes.txt" | paste -sd' ')" = "$HOTE" ] && [ "$(wc -l < "$D/hotes.txt")" -le 24 ] && verdict UR3 tenue || verdict UR3 "non tenue"
  echo "  arrêt après un 5xx : $([ "$ARRET" = 1 ] && echo oui || echo non) ; corps gardés : $(find "$D" -name '*.corps-*' | wc -l)"
  [ "$ARRET" = 0 ] || echo "ARRÊT : reprise interrompue (5xx ou plafond) ; ce qui suit l'arrêt n'est pas lu"
}
debut=$(date -u +%FT%TZ)
mkdir -p "$HOME/.cache/supply-chain-poc/16"
B=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" u24-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# u24-releve.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  [ -z "${ACCORD:-}" ] || echo "accord du propriétaire, recopié : « $ACCORD »"
  "etape_$E"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$B" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e '/jeton|token/I c\[ligne masquée : motif jeton|token]' "$B" > "$J"
find "$B" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# code $c" >> "$J"
cat "$J"
exit $c
