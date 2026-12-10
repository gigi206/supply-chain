#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon SA : santé de noble, de son nodejs et des outils de A. Prédictions SA1 à SA4 :
# resultats/u24-sante-predictions.md (92c2e14a, retouché en 0452ccd5). Accord nommé : « Relevé SA (Reco.) », question
# 2026-12-10T22:20:18Z, réponse 22:20:31Z (journal de la session).
#   reseau   ACCORD exigé ; index de noble-security/main revérifié hors réseau (InRelease signé par la clé de J2, sha256 de
#            Packages égal à l'InRelease) ; puis un seul fichier, distro-info-data_<version>_all.deb, lu dans cet index
#            (chemin, sha256, taille), tiré de snapshot.ubuntu.com à T, deux requêtes au plus ; arrêt sur 5xx et 000 ;
#            extraction (dpkg-deb -c puis -x) seulement après un sha256 et une taille conformes
#   lecture  hors réseau, rejouable : comptes de noble-security (main, universe), source nodejs dans les huit index,
#            outils de A, ligne noble de ubuntu.csv de l'hôte et du .deb (si tiré), comparaison des deux fichiers
#   reprise  ajoutée après le 503 de 22:23:30Z ; accord « Reprendre S1 (Reco.) », question 2026-12-10T22:25:54Z, réponse
#            22:26:20Z : même hôte, même T, même fichier, deux requêtes au plus comptées à part, une seule tentative ;
#            corps du 503 mis de côté avant toute requête ; index revérifié hors réseau ; journal u24-sante-reprise.log
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-sante et du journal. Aucun autre hôte, ni kubectl, ni VM, ni Zot.
# Usage (racine du dépôt) : ACCORD="Relevé SA (Reco.)" bash poc/bricks/16-matrice-complete/u24-sante.sh reseau|lecture
#   reprise : ACCORD="Reprendre S1 (Reco.)" bash poc/bricks/16-matrice-complete/u24-sante.sh reprise
set -uo pipefail
export LC_ALL=C
umask 077
E=${1:?étape : reseau, lecture ou reprise}
R=poc/bricks/16-matrice-complete
HOTE=snapshot.ubuntu.com
T_SNAP=20261210T000000Z
U=${U:-$HOME/.cache/supply-chain-poc/16/u24}
G=${G:-$HOME/.cache/supply-chain-poc/16/j2/u24-gnupg}
W=${W:-$HOME/.cache/supply-chain-poc/16/u24-sante}
J=${J:-$R/resultats/u24-sante-$E.log}
CSV_HOTE=/usr/share/distro-info/ubuntu.csv
J2_PRED=$R/resultats/j2-predictions.md
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
for x in "$U/noble-security/InRelease" "$U/noble-security/main/Packages" "$G/cles.gpg" "$J2_PRED"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
case $E in
  reseau) [ "${ACCORD:-}" = "Relevé SA (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
          test ! -e "$W" || { echo "existe déjà : $W"; exit 1; } ;;
  lecture) ;;
  reprise) [ "${ACCORD:-}" = "Reprendre S1 (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
           test -s "$W/hotes.txt" && ! test -e "$W/x" || { echo "état du relevé inattendu (hotes.txt absent ou .deb déjà extrait) : $W"; exit 1; } ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
N=0; KO=0; ARRET=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
verdict() { echo "VERDICT $1 : $2"; }
lire() { # $1 = URL HTTPS, $2 = fichier, $3 = délai (s) ; une redirection suivie au plus, vers le même hôte ; arrêt sur 5xx et 000
  local u=$1 o=$2 t=$3 h c l lh
  if [ "$ARRET" = 1 ]; then echo "  $u : non tenté (arrêt)"; return 1; fi
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  read -r c l < <(curl -sS --proto '=https' --max-time "$t" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" || echo "000 -")
  case "$c" in
    3??)
      lh=${l#https://}; lh=${lh%%/*}
      if [ "${l#https://}" != "$l" ] && [ "$lh" = "$h" ]; then
        echo "  $u : $c vers le même hôte, suivie une fois : ${l#https://$h}"
        echo "$lh" >> "$W/hotes.txt"
        read -r c l < <(curl -sS --proto '=https' --max-time "$t" -o "$o" -w '%{http_code} %{redirect_url}\n' "$l" 2>>"$W/curl-err.txt" || echo "000 -")
        echo "  code après la redirection : $c"
      else
        echo "  $u : $c vers l'hôte ${lh:-?}, non suivie"; echo "${lh:-?}" >> "$W/non-suivies.txt"
      fi ;;
    *) echo "  $u : $c" ;;
  esac
  if [ "$c" != 200 ] && [ -e "$o" ]; then mv -f "$o" "$o.corps-$c"; echo "  corps gardé dans le cache : $(stat -c %s "$o.corps-$c") octets"; fi
  case $c in 5??|000) ARRET=1 ;; esac
  [ "$c" = 200 ]
}
strophe() { # paquet fichier-Packages : « Version SHA256 Size Filename » de chaque strophe du paquet
  awk -v p="$1" 'BEGIN {RS = ""; FS = "\n"} {n = ""; v = ""; s = ""; z = ""; f = ""; for (i = 1; i <= NF; i++) { if ($i ~ /^Package: /) n = substr($i, 10); if ($i ~ /^Version: /) v = substr($i, 10); if ($i ~ /^SHA256: /) s = substr($i, 9); if ($i ~ /^Size: /) z = substr($i, 7); if ($i ~ /^Filename: /) f = substr($i, 11) } if (n == p) print v, s, z, f}' "$2"
}
etape_reseau() {
  mkdir -p "$W"; : > "$W/hotes.txt"; : > "$W/curl-err.txt"; : > "$W/non-suivies.txt"
  s1 0
}
etape_reprise() {
  local n0 c
  n0=$(wc -l < "$W/hotes.txt")
  echo "## état repris : $n0 requête(s) déjà faite(s) par le relevé"
  for c in "$W"/*.corps-*; do
    [ -e "$c" ] || continue
    case $c in *.corps-*-releve) continue ;; esac
    mv -f "$c" "$c-releve"; echo "  corps du relevé mis de côté : ${c##*/}-releve, $(stat -c %s "$c-releve") octets"
  done
  s1 "$n0"
  [ "$ARRET" = 0 ] || echo "ARRÊT : reprise en échec (5xx ou 000) ; les dates de l'hôte font foi, sans troisième essai"
}
s1() { # $1 = requêtes déjà faites (comptées à part)
  local A l v s z f deb n0=$1
  echo "## index de noble-security/main, revérifié hors réseau"
  A=$(sed -n 117p "$J2_PRED" | grep -oE 'VALIDSIG [0-9A-F]{40}' | awk '{print $2}')
  attendu "clé principale attendue lue dans j2-predictions.md (ligne 117) : 40 caractères" "${#A}" 40
  attendu "InRelease de noble-security : signataires valides (clé de J2)" "$(gpgv --homedir "$G" --keyring "$G/cles.gpg" --status-fd 1 "$U/noble-security/InRelease" 2>/dev/null | awk '$2 == "VALIDSIG" {print $NF}' | sort -u | paste -sd' ')" "$A"
  l=$(awk '/^SHA256:/ {g = 1; next} /^[A-Z]/ {g = 0} g && $3 == "main/binary-amd64/Packages" {print $1, $2}' "$U/noble-security/InRelease")
  attendu "sha256 de Packages (main) égal à l'InRelease" "$(sha256sum < "$U/noble-security/main/Packages" | cut -c1-64)" "${l% *}"
  attendu "taille de Packages (main) égale à l'InRelease" "$(stat -c %s "$U/noble-security/main/Packages")" "${l#* }"
  if [ "$KO" != 0 ]; then echo "ARRÊT avant toute requête : index non conforme"; return; fi
  read -r v s z f < <(strophe distro-info-data "$U/noble-security/main/Packages")
  attendu "une seule strophe de distro-info-data dans noble-security/main" "$(strophe distro-info-data "$U/noble-security/main/Packages" | wc -l)" 1
  if [ "$KO" != 0 ]; then echo "ARRÊT avant toute requête : strophe ambiguë"; return; fi
  echo "  distro-info-data $v, $z octets, $f"
  case $f in pool/main/d/distro-info-data/*_all.deb) ;; *) attendu "chemin du .deb sous pool/main/d/distro-info-data/" non oui; return ;; esac
  case $f in *..*) attendu "chemin sans « .. »" non oui; return ;; esac
  deb=$W/${f##*/}
  echo "## S1 : $f, $T_SNAP"
  if lire "https://$HOTE/ubuntu/$T_SNAP/$f" "$deb" 60; then
    attendu "sha256 du .deb (index vérifié, SA1)" "$(sha256sum < "$deb" | cut -c1-64)" "$s"
    attendu "taille du .deb (index vérifié, SA1)" "$(stat -c %s "$deb")" "$z"
    if [ "$(sha256sum < "$deb" | cut -c1-64)" = "$s" ] && [ "$(stat -c %s "$deb")" = "$z" ]; then
      echo "  contenu (dpkg-deb -c) :"; dpkg-deb -c "$deb" | awk '{print "    " $NF}'
      mkdir "$W/x" && dpkg-deb -x "$deb" "$W/x" && echo "  extrait sous u24-sante/x"
    else echo "  extraction refusée : sha256 ou taille non conformes"; fi
  else
    attendu "S1 : .deb servi" non oui
  fi
  echo "## hôtes joints (SA2)"
  sort "$W/hotes.txt" | uniq -c | sed 's/^/  /'
  echo "  redirections non suivies : $(wc -l < "$W/non-suivies.txt") $(sort -u "$W/non-suivies.txt" | paste -sd' ')"
  attendu "hôtes joints : $HOTE seul" "$(sort -u "$W/hotes.txt" | paste -sd' ')" "$HOTE"
  echo "  requêtes de cette étape : $(( $(wc -l < "$W/hotes.txt") - n0 )) ; en tout : $(wc -l < "$W/hotes.txt")"
  attendu "requêtes de cette étape : deux au plus" "$([ $(( $(wc -l < "$W/hotes.txt") - n0 )) -le 2 ] && echo oui || echo non)" oui
  attendu "lignes d'erreur de curl" "$(wc -l < "$W/curl-err.txt")" 0
}
etape_lecture() {
  local ligne_h ligne_d csv_d
  echo "## corrections de noble-security face à noble (binaires ; sources)"
  python3 -I - "$U" <<'PY'
import sys
D = sys.argv[1]
CACHE = {}
def lire(l):
    if l in CACHE:
        return CACHE[l]
    r = CACHE[l] = {}
    for st in open(f"{D}/{l}/Packages", encoding="utf-8", errors="replace").read().split("\n\n"):
        f = {}
        for ln in st.split("\n"):
            if ": " in ln and not ln.startswith(" "):
                k, v = ln.split(": ", 1); f[k] = v
        if "Package" in f:
            r.setdefault(f["Package"], []).append((f.get("Version"), f.get("Source", f["Package"]).split(" ")[0]))
    return r
for c in ("main", "universe"):
    n = lire(f"noble/{c}"); s = lire(f"noble-security/{c}")
    absent = sum(1 for p in s if p not in n)
    diff = sum(1 for p in s if p in n and set(v for v, _ in s[p]) != set(v for v, _ in n[p]))
    print(f"  {c} : noble-security {len(s)} binaires, {len({src for p in s for _, src in s[p]})} sources ; absents de noble {absent} ; version différente {diff}")
print("## source nodejs, huit index")
for l in ["noble/main", "noble/universe", "noble-updates/main", "noble-updates/universe", "noble-security/main",
          "noble-security/universe", "noble-backports/main", "noble-backports/universe"]:
    r = lire(l); x = sorted((p, v) for p in r for v, src in r[p] if src == "nodejs")
    print(f"  {l} : {' '.join(f'{p}={v}' for p, v in x) if x else 'aucun'}")
print("## outils de A, quatre index (noble, noble-security ; main, universe) et noble-updates")
for t in ("mmdebstrap", "sbuild", "apt", "dpkg"):
    o = [f"{l}={lire(l)[t][0][0]}" for l in ["noble/main", "noble/universe", "noble-updates/main", "noble-updates/universe",
         "noble-security/main", "noble-security/universe"] if t in lire(l)]
    print(f"  {t} : {' '.join(o)}")
PY
  echo "## ubuntu.csv de l'hôte"
  if [ -s "$CSV_HOTE" ]; then
    echo "  paquet : $(dpkg-query -W -f='${Package} ${Version}' distro-info-data 2>/dev/null) ; sha256 $(sha256sum < "$CSV_HOTE" | cut -c1-16)"
    echo "  en-tête : $(head -1 "$CSV_HOTE")"
    ligne_h=$(grep -E '^[^,]*,[^,]*,noble,' "$CSV_HOTE"); echo "  noble : $ligne_h"
  else echo "  absent"; fi
  echo "## ubuntu.csv du .deb (S1)"
  csv_d=$(find "$W/x" -path '*/usr/share/distro-info/ubuntu.csv' 2>/dev/null | head -1)
  if [ -n "$csv_d" ] && [ -s "$csv_d" ]; then
    echo "  en-tête : $(head -1 "$csv_d")"
    ligne_d=$(grep -E '^[^,]*,[^,]*,noble,' "$csv_d"); echo "  noble : $ligne_d"
    [ "$(sha256sum < "$csv_d")" = "$(sha256sum < "$CSV_HOTE")" ] && verdict SA3 "tenue (fichiers identiques)" || verdict SA3 "non tenue (fichiers différents ; ligne noble identique : $([ "$ligne_d" = "${ligne_h:-}" ] && echo oui || echo non))"
    python3 -I - "$csv_d" <<'PY'
import csv, sys, datetime
for r in csv.DictReader(open(sys.argv[1], encoding="utf-8")):
    if r.get("series") == "noble":
        e = r.get("eol", "")
        print(f"  eol {e} ; postérieur au 2026-12-10 : {'oui' if e > '2026-12-10' else 'non'}")
        print(f"VERDICT SA4 : {'tenue' if e > '2026-12-10' else 'non tenue'}")
PY
  else
    echo "  non tiré : dates de l'hôte seules (limite)"; verdict SA3 "non établie"; verdict SA4 "non établie (dates de l'hôte seules)"
  fi
}
debut=$(date -u +%FT%TZ)
mkdir -p "$HOME/.cache/supply-chain-poc/16"
B=$(mktemp -p "$HOME/.cache/supply-chain-poc/16" u24-sante-brut.XXXXXX)   # journal brut, effacé après le filtrage
{
  echo "# u24-sante.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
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
