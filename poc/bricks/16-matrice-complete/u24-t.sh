#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T. Prédictions : resultats/u24-t-predictions.md (40379f33, retouché en 6125a766).
# Étape sonde (envoi 0) : deux GET en HTTP vers snapshot.ubuntu.com depuis l'hôte, prédictions H1 et H2. Accord : « Sonder HTTP
# (Reco.) », question 2026-12-14T16:16:04Z, réponse 2026-12-14T16:18:58Z (journal de la session) ; reprises NON comprises.
# curl -q, -4, --noproxy '*', --proto '=http', sans -L, entrée /dev/null, délai 120 s ; arrêt au premier écart (code, somme,
# taille, redirection ou code de sortie de curl) : aucune requête de plus. Retouché après relecture sur cd2f4976.
# Sommes attendues lues dans les fichiers (journal local de BE1, listes de L1), jamais recopiées. Corps gardés dans un sous-dossier
# neuf de ~/.cache/supply-chain-poc/16/u24-t (données de tiers, hors de git) ; seuls codes, tailles et sommes vont au journal.
# Ni kubectl, ni ssh, ni VM, ni Zot, ni sudo, ni signature. L'étape banc s'ajoutera après l'accord de l'envoi 1.
# Usage (racine du dépôt) : ACCORD="Sonder HTTP (Reco.)" bash poc/bricks/16-matrice-complete/u24-t.sh sonde
# Étape ca (voie « 443 avec certificats ») : prédictions CA-1 à CA-10 (u24-t-predictions.md, 6928702c retouché en d1e27feb).
# Accord : « Télécharger le .deb (Reco.) », question 2026-12-18T10:39:36Z, réponse 2026-12-18T13:07:52Z ; reprises NON comprises.
# Relu sur a2b9d40e ; retouché ensuite (affichage gpgv sans uid, curl et Filename contrôlés avant la requête), retouches non relues.
# Chaîne de l'InRelease de noble-security revérifiée hors réseau (gpgv, sommes), puis UNE requête HTTPS vers snapshot.ubuntu.com
# pour le .deb de ca-certificates, puis lecture par dpkg-deb (-f, -c, -e, -x) sans rien exécuter. Journal : comptes, tailles et
# sommes seulement ; ni nom de certificat, ni contenu, ni champ du contrôle hors Package, Version, Architecture.
# Usage : ACCORD="Télécharger le .deb (Reco.)" bash poc/bricks/16-matrice-complete/u24-t.sh ca
# Étape lot (hôte seul, hors réseau ; accord du 18/11 pour les lancements locaux) : prédictions LOT-1 à LOT-6 (dessin du lot,
# u24-t-predictions.md, 4c89bdb1 corrigé ensuite). Revérifie le .deb du cache, l'extrait dans un dossier neuf, bâtit le lot
# (.crt triés par octets, concaténés, fin de ligne garantie), le compare au sha256 calculé à sec (lu dans les prédictions),
# lit chaque bloc par openssl x509 -noout, et rejoue l'algorithme sur le chroot trixie de la 06 en lecture seule (octets
# comparés au lot installé). Journal : comptes, tailles et sommes seulement.
# Usage : bash poc/bricks/16-matrice-complete/u24-t.sh lot
# Étape sonde443 : prédictions SO-0 à SO-3 (u24-t-predictions.md, 52f60de7 retouché en e9ac592c). Accord : « Lancer la sonde
# (Reco.) », question 2026-12-18T13:45:25Z, réponse 2026-12-18T13:46:51Z ; reprises NON comprises. Racine neuve de la couche
# 245c91b0 sous unshare --map-root-user (sans sudo), espace SANS -n, chroot --userspec=65532:65532, lot et témoin étranger
# (ca-poc.crt) et resolv.conf de l'hôte montés en lecture seule ; apt-helper de l'image : trois connexions HTTPS vers
# snapshot.ubuntu.com, arrêt au premier écart. Relu sur f70da7d7 ; retouché ensuite (Acquire::Retries=0 ajouté après l'accord,
# contrôle des hôtes renommé « URL demandée », une seule ligne Get/Ign/Err par cas), retouches non relues. Messages d'apt gardés dans le cache ; au journal, codes, sommes et comptes.
# Usage : ACCORD="Lancer la sonde (Reco.)" bash poc/bricks/16-matrice-complete/u24-t.sh sonde443
# Étape sec (hôte seul, hors réseau ; accord du 18/11 pour les lancements locaux ; additif 40789d8d) : T-0a (recette de BE1b sur
# le miroir de BE1, contrôle de l'hôte), T-0b (même recette sur un arbre de la forme de la copie : Packages.xz seul), T-1 (signatures
# des sources, Zot jetable local sous TZ=Europe/Paris), T-2 (diff normalisé, blocs nommés), T-3 (segment de mm, faux mmdebstrap),
# T-4 (paramètres lus), T-5 (nettoyage), T-6 (chaînes). Ni kubectl, ni vrai Zot, ni VM, ni sudo, ni réseau, ni signature.
# Usage : mise exec -- bash poc/bricks/16-matrice-complete/u24-t.sh sec
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-t
BASE=http://snapshot.ubuntu.com/ubuntu/20261210T000000Z
BASES=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
HOTE=snapshot.ubuntu.com
DEB=pool/main/g/gcc-defaults/gcc-x86-64-linux-gnu_13.2.0-7ubuntu1_amd64.deb
ETAPE=${1:-}
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
h256() { sha256sum < "$1" | cut -c1-64; }

sonde() {
  local J=$R/resultats/u24-t-sonde.log S ir_h deb_l deb_h deb_z
  [ "${ACCORD:-}" = "Sonder HTTP (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  ir_h=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  [ ${#ir_h} = 64 ] || { echo "sha256 de l'InRelease de noble introuvable dans u24-be1-local.log"; exit 1; }
  deb_l=$(awk -v p="$DEB" '$6 == p {print $4, $5}' "$R/ubuntu2404/racine-noble.txt" "$R/ubuntu2404/chroot-noble.txt" "$R/ubuntu2404/amorce-noble.txt" | sort -u)
  [ "$(printf '%s\n' "$deb_l" | grep -c .)" = 1 ] || { echo "ligne du .deb introuvable ou ambiguë dans les listes"; exit 1; }
  deb_h=${deb_l% *}; deb_z=${deb_l#* }
  mkdir -p "$W"
  S=$(mktemp -d -p "$W" sonde.XXXXXX)
  exec > >(tee "$J") 2>&1
  echo "# u24-t.sh sonde, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  echo "dossier : ${S##*/} ; base $BASE ; InRelease attendu $ir_h ; .deb attendu $deb_h, $deb_z octets"
  # requete n° chemin fichier sha256 taille(ou vide) : code, redirection, taille, somme, code de sortie de curl ;
  # retour 1 au moindre écart de cette requête
  requete() {
    local c r z k=$KO rc=0
    # redirect_url en dernier : vide s'il n'y a pas de redirection
    curl -q -sS -4 --noproxy '*' --proto '=http' --max-time 120 -H 'User-Agent: releve-sante-poc' -o "$S/$3" \
      -w '%{http_code} %{size_download} %{redirect_url}\n' "$BASE/$2" < /dev/null > "$S/$3.w" 2>> "$S/curl-err.txt" || rc=$?
    read -r c z r < "$S/$3.w" || true
    [ -n "${c:-}" ] || c=000; [ -n "${z:-}" ] || z=0; [ -n "${r:-}" ] || r=-
    echo "  $BASE/$2 : code $c, redirection $r, $z octets reçus, code de sortie de curl $rc"
    attendu "$1 code" "$c" 200
    attendu "$1 code de sortie de curl" "$rc" 0
    [ "$c" = 200 ] || { echo "  corps gardé dans le cache (${S##*/}/$3), non lu ici"; return 1; }
    attendu "$1 sans redirection" "$r" -
    attendu "$1 sha256" "$(h256 "$S/$3")" "$4"
    [ -z "$5" ] || attendu "$1 taille" "$(stat -c %s "$S/$3")" "$5"
    [ "$KO" = "$k" ]
  }
  echo "## H1 InRelease de noble"
  if requete H1 dists/noble/InRelease InRelease "$ir_h" ""; then
    echo "## H2 .deb sous pool/"
    requete H2 "$DEB" "${DEB##*/}" "$deb_h" "$deb_z" || true
  else
    echo "ARRÊT : H2 non lancée (écart sur H1)"
  fi
  echo "  erreurs de curl : $(if [ -s "$S/curl-err.txt" ]; then grep -c . "$S/curl-err.txt"; else echo 0; fi) ligne(s)"
  echo "  hôte visé : $HOTE seul, par construction (sans -L : aucune redirection n'est suivie)"
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)"
  [ "$KO" = 0 ]
}

ca() {
  local J=$R/resultats/u24-t-ca.log WCA=$C16/u24-ca MIR=$C16/u24-be1/miroir TR=$C16/u24-be1/trousseau
  local ir ir_h xz_l xz_h xz_z ent n v_sec a_sec f_sec z_sec h_sec v_main pm_h c z r rc=0 deb ncrt nupd nlot npost nfic nblocs nmono
  [ "${ACCORD:-}" = "Télécharger le .deb (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  test ! -e "$WCA" || { echo "existe déjà : $WCA"; exit 1; }
  mkdir -p "$WCA/gnupg" "$WCA/deb"; chmod 700 "$WCA/gnupg"
  exec > >(tee "$J") 2>&1
  echo "# u24-t.sh ca, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  ir=$MIR/dists/noble-security/InRelease
  echo "## CA-1 InRelease de noble-security (miroir de BE1)"
  ir_h=$(sed -nE 's/^OK   E1 noble-security : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  attendu "CA-1 sha256 attendu lu" "${#ir_h}" 64
  attendu "CA-1 sha256" "$(h256 "$ir")" "$ir_h"
  echo "## CA-2 gpgv (lignes d'état filtrées)"
  gpgv --homedir "$WCA/gnupg" --status-fd 1 --keyring "$TR/ubuntu-keyring-2012-cdimage.gpg" --keyring "$TR/ubuntu-keyring-2018-archive.gpg" \
    "$ir" 2>/dev/null | grep -E '^\[GNUPG:\] (VALIDSIG|NO_PUBKEY|ERRSIG|BADSIG|EXPKEYSIG|REVKEYSIG|EXPSIG) ' > "$WCA/gpgv.txt"
  # ligne entière pour VALIDSIG seulement ; trois premiers champs pour les autres (l'uid et son adresse n'en sortent pas)
  awk '$2 == "VALIDSIG" {print "  " $0; next} {print "  " $1, $2, $3}' "$WCA/gpgv.txt"
  attendu "CA-2 VALIDSIG" "$(grep -c '^\[GNUPG:\] VALIDSIG ' "$WCA/gpgv.txt")" 1
  attendu "CA-2 autres états" "$(grep -vc '^\[GNUPG:\] VALIDSIG ' "$WCA/gpgv.txt")" 0
  n=$(awk '$2 == "VALIDSIG" {print $NF}' "$WCA/gpgv.txt" | head -1)
  attendu "CA-2 empreinte primaire dans trousseau-empreintes.txt" "$(grep -cFx "${n:-absente}" "$C16/u24-be1/trousseau-empreintes.txt")" 1
  echo "## CA-3 Packages.xz de noble-security/main"
  xz_l=$(awk '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$ir")
  xz_h=${xz_l% *}; xz_z=${xz_l#* }
  attendu "CA-3 ligne de l'InRelease" "${#xz_h}" 64
  attendu "CA-3 sha256" "$(h256 "$MIR/dists/noble-security/main/binary-amd64/Packages.xz")" "$xz_h"
  attendu "CA-3 taille" "$(stat -c %s "$MIR/dists/noble-security/main/binary-amd64/Packages.xz")" "$xz_z"
  echo "## CA-4 entrée ca-certificates"
  ent=$(xz -dc "$MIR/dists/noble-security/main/binary-amd64/Packages.xz" | awk 'BEGIN {RS = ""; FS = "\n"}
    $1 == "Package: ca-certificates" {v = a = f = z = h = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^Version: /) v = substr($i, 10); if ($i ~ /^Architecture: /) a = substr($i, 15)
        if ($i ~ /^Filename: /) f = substr($i, 11); if ($i ~ /^Size: /) z = substr($i, 7); if ($i ~ /^SHA256: /) h = substr($i, 9)
      }
      print v, a, f, z, h}')
  attendu "CA-4 entrées" "$(printf '%s\n' "$ent" | grep -c .)" 1
  read -r v_sec a_sec f_sec z_sec h_sec <<< "$ent"
  attendu "CA-4 version" "${v_sec:-}" 20261130ubuntu0.24.04.1
  attendu "CA-4 architecture" "${a_sec:-}" all
  attendu "CA-4 taille" "${z_sec:-}" 131432
  attendu "CA-4 sha256 (8 premiers)" "$(printf '%s' "${h_sec:-}" | cut -c1-8)" 6feae112
  attendu "CA-4 sha256 complet lu" "${#h_sec}" 64
  echo "  Filename : ${f_sec:-}"
  echo "## CA-4b version de noble/main"
  pm_h=$(sed -nE 's#^OK   E1 noble/main/Packages\.xz \(InRelease\) : ([0-9a-f]{64}) [0-9]+$#\1#p' "$R/resultats/u24-be1-local.log")
  attendu "CA-4b Packages.xz de noble/main" "$(h256 "$MIR/dists/noble/main/binary-amd64/Packages.xz")" "${pm_h:-absent}"
  v_main=$(xz -dc "$MIR/dists/noble/main/binary-amd64/Packages.xz" | awk 'BEGIN {RS = ""; FS = "\n"}
    $1 == "Package: ca-certificates" {for (i = 1; i <= NF; i++) if ($i ~ /^Version: /) print substr($i, 10)}')
  echo "  version de noble/main : ${v_main:-absente}"
  attendu "CA-4b noble/main plus basse" "$(dpkg --compare-versions "${v_main:-0}" lt "${v_sec:-0}" && echo oui || echo non)" oui
  echo "## avant la requête : fichier et curl nommés par l'accord"
  attendu "Filename" "${f_sec:-}" "pool/main/c/ca-certificates/ca-certificates_${v_sec:-}_all.deb"
  attendu "curl de linuxbrew" "$(command -v curl)" /home/linuxbrew/.linuxbrew/bin/curl
  echo "  $(curl -V | head -1 | cut -d' ' -f1-3)"
  if [ "$KO" != 0 ]; then
    echo "ARRÊT : $KO écart(s) avant la requête, rien n'est téléchargé"
    echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"; echo "# fin $(date -u +%FT%TZ), code 1"; return 1
  fi
  echo "## CA-5 une requête HTTPS vers $HOTE"
  deb=$WCA/deb/${f_sec##*/}
  curl -q -sS -4 --noproxy '*' --proto '=https' --max-time 120 -H 'User-Agent: releve-sante-poc' -o "$deb" \
    -w '%{http_code} %{size_download} %{redirect_url}\n' "$BASES/$f_sec" < /dev/null > "$WCA/deb.w" 2>> "$WCA/curl-err.txt" || rc=$?
  read -r c z r < "$WCA/deb.w" || true
  [ -n "${c:-}" ] || c=000; [ -n "${z:-}" ] || z=0; [ -n "${r:-}" ] || r=-
  echo "  $BASES/$f_sec : code $c, redirection $r, $z octets reçus, code de sortie de curl $rc"
  attendu "CA-5 code" "$c" 200
  attendu "CA-5 code de sortie de curl" "$rc" 0
  attendu "CA-5 sans redirection" "$r" -
  if [ "$c" = 200 ]; then
    attendu "CA-5 taille" "$(stat -c %s "$deb")" "$z_sec"
    attendu "CA-5 sha256" "$(h256 "$deb")" "$h_sec"
  fi
  echo "  erreurs de curl : $(if [ -s "$WCA/curl-err.txt" ]; then grep -c . "$WCA/curl-err.txt"; else echo 0; fi) ligne(s)"
  if [ "$KO" != 0 ]; then
    echo "ARRÊT : écart sur la requête, fichier gardé dans le cache (u24-ca/deb), non lu"
    echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"; echo "# fin $(date -u +%FT%TZ), code 1"; return 1
  fi
  echo "## CA-6 contrôle (trois champs)"
  attendu "CA-6 Package" "$(dpkg-deb -f "$deb" Package)" ca-certificates
  attendu "CA-6 Version" "$(dpkg-deb -f "$deb" Version)" "$v_sec"
  attendu "CA-6 Architecture" "$(dpkg-deb -f "$deb" Architecture)" all
  echo "## CA-7 et CA-8 liste (dans le cache, comptes seuls)"
  dpkg-deb -c "$deb" > "$WCA/liste.txt"
  ncrt=$(awk '$NF ~ /^\.\/usr\/share\/ca-certificates\/mozilla\/[^\/]+\.crt$/' "$WCA/liste.txt" | grep -c .)
  nupd=$(awk '$NF == "./usr/sbin/update-ca-certificates"' "$WCA/liste.txt" | grep -c .)
  nlot=$(awk '$NF == "./etc/ssl/certs/ca-certificates.crt"' "$WCA/liste.txt" | grep -c .)
  echo "  entrées de la liste : $(grep -c . "$WCA/liste.txt") ; .crt sous mozilla/ : $ncrt"
  attendu "CA-7 au moins 100 .crt sous mozilla/" "$([ "$ncrt" -ge 100 ] && echo oui || echo non)" oui
  attendu "CA-7 update-ca-certificates livré" "$nupd" 1
  attendu "CA-8 lot ./etc/ssl/certs/ca-certificates.crt livré" "$nlot" 0
  echo "## CA-9 postinst (recherche de chaîne, jamais exécuté)"
  dpkg-deb -e "$deb" "$WCA/controle"
  attendu "CA-9 postinst présent" "$(test -f "$WCA/controle/postinst" && echo oui || echo non)" oui
  npost=$(grep -c 'update-ca-certificates' "$WCA/controle/postinst" 2> /dev/null || true)
  attendu "CA-9 postinst appelle update-ca-certificates" "$([ "${npost:-0}" -ge 1 ] && echo oui || echo non)" oui
  echo "## CA-10 extraction et blocs (comptes seuls)"
  dpkg-deb -x "$deb" "$WCA/ext"
  read -r nfic nblocs nmono < <(python3 -I - "$WCA/ext/usr/share/ca-certificates/mozilla" << 'EOF'
import os, sys
d = sys.argv[1]
f = sorted(x for x in os.listdir(d) if x.endswith('.crt') and os.path.isfile(os.path.join(d, x)))
b = [open(os.path.join(d, x), 'rb').read().count(b'-----BEGIN CERTIFICATE-----') for x in f]
print(len(f), sum(b), sum(1 for k in b if k == 1))
EOF
)
  echo "  fichiers .crt : ${nfic:-?} ; blocs : ${nblocs:-?} ; fichiers à un bloc : ${nmono:-?}"
  attendu "CA-10 fichiers extraits = liste" "${nfic:-?}" "$ncrt"
  attendu "CA-10 un bloc par fichier" "${nmono:-?}" "${nfic:-x}"
  attendu "CA-10 blocs = fichiers" "${nblocs:-?}" "${nfic:-x}"
  echo "  hôte visé : $HOTE seul, une requête, sans -L ; rien exécuté du .deb"
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)"
  [ "$KO" = 0 ]
}

lot() {
  local J=$R/resultats/u24-t-lot.log WCA=$C16/u24-ca MIR=$C16/u24-be1/miroir L ent f_sec h_sec deb lot_h res ok ko
  L=$WCA/lot
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  test ! -e "$L" || { echo "existe déjà : $L"; exit 1; }
  test -d "$C16/../06/lintian/chroot/etc" || { echo "chroot trixie de la 06 absent"; exit 1; }
  mkdir -p "$L/blocs"
  exec > >(tee "$J") 2>&1
  echo "# u24-t.sh lot, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  echo "## LOT-1 .deb du cache revérifié"
  attendu "LOT-1 InRelease de noble-security" "$(h256 "$MIR/dists/noble-security/InRelease")" \
    "$(sed -nE 's/^OK   E1 noble-security : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")"
  attendu "LOT-1 Packages.xz" "$(h256 "$MIR/dists/noble-security/main/binary-amd64/Packages.xz")" \
    "$(awk '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == "main/binary-amd64/Packages.xz" {print $1}' "$MIR/dists/noble-security/InRelease")"
  ent=$(xz -dc "$MIR/dists/noble-security/main/binary-amd64/Packages.xz" | awk 'BEGIN {RS = ""; FS = "\n"}
    $1 == "Package: ca-certificates" {f = h = ""; for (i = 1; i <= NF; i++) {
      if ($i ~ /^Filename: /) f = substr($i, 11); if ($i ~ /^SHA256: /) h = substr($i, 9)}; print f, h}')
  read -r f_sec h_sec <<< "$ent"
  deb=$WCA/deb/${f_sec##*/}
  attendu "LOT-1 sha256 du .deb" "$(h256 "$deb")" "${h_sec:-absent}"
  [ "$KO" = 0 ] || { echo "ARRÊT : .deb non conforme"; echo "# fin $(date -u +%FT%TZ), code 1"; return 1; }
  dpkg-deb -x "$deb" "$L/ext"
  dpkg-deb -e "$deb" "$L/controle"
  lot_h=$(sed -nE 's/^- Lot de \*\*167 431 octets\*\*, sha256 `([0-9a-f]{64})`\.$/\1/p' "$R/resultats/u24-t-predictions.md")
  attendu "sha256 calculé à sec lu dans les prédictions" "${#lot_h}" 64
  echo "## LOT-2 à LOT-4 et LOT-6 (python, comptes seuls)"
  res=$(python3 -I - "$L/ext/usr/share/ca-certificates" "$L/controle/config" "$L/ca-certificates.crt" "$C16/../06/lintian/chroot" "$L/blocs" << 'EOF'
import glob, hashlib, os, re, sys
d, cfg, out, tx, blocs = sys.argv[1:6]
def lot(base, noms):
    b = b''
    for e in noms:
        x = open(os.path.join(base, e.decode()), 'rb').read()
        if x and not x.endswith(b'\n'):
            x += b'\n'
        b += x
    return b
f = sorted(os.path.relpath(p, d).encode() for p in glob.glob(d + '/*/*.crt'))
m = re.search(rb'CERTS_LIST="([^"]*)"', open(cfg, 'rb').read())
lst = set(x.strip() for x in m.group(1).split(b',') if x.strip()) if m else set()
b = lot(d, f)
open(out, 'wb').write(b)
pem = re.findall(rb'-----BEGIN CERTIFICATE-----\n.*?-----END CERTIFICATE-----\n', b, re.S)
for i, p in enumerate(pem):
    open(os.path.join(blocs, '%03d.pem' % i), 'wb').write(p)
conf = open(tx + '/etc/ca-certificates.conf', 'rb').read().split(b'\n')
ent = [l for l in conf if l and not l.startswith((b'#', b'!'))]
tb = lot(tx + '/usr/share/ca-certificates', ent)
ti = open(tx + '/etc/ssl/certs/ca-certificates.crt', 'rb').read()
tf = sorted(os.path.relpath(p, tx + '/usr/share/ca-certificates').encode() for p in glob.glob(tx + '/usr/share/ca-certificates/*/*.crt'))
print(len(f), 'oui' if set(f) == lst else 'non', len(b), hashlib.sha256(b).hexdigest(), b.count(b'-----BEGIN CERTIFICATE-----'), len(pem),
      'oui' if tb == ti else 'non', 'oui' if ent == tf else 'non', len(ent))
EOF
)
  read -r n_f n_lst n_z n_h n_b n_pem t_eq t_ord t_n <<< "$res"
  attendu "LOT-2 .crt extraits" "${n_f:-?}" 112
  attendu "LOT-2 même ensemble que CERTS_LIST" "${n_lst:-?}" oui
  attendu "LOT-3 taille du lot" "${n_z:-?}" 167431
  attendu "LOT-3 sha256 du lot" "${n_h:-?}" "$lot_h"
  attendu "LOT-3 sha256 du fichier écrit" "$(h256 "$L/ca-certificates.crt")" "$lot_h"
  attendu "LOT-4 blocs BEGIN CERTIFICATE" "${n_b:-?}" 112
  attendu "LOT-4 blocs complets découpés" "${n_pem:-?}" 112
  echo "  témoin trixie : ${t_n:-?} entrées de la configuration"
  attendu "LOT-6 configuration trixie = fichiers triés par octets" "${t_ord:-?}" oui
  attendu "LOT-6 lot trixie reconstruit = lot installé (octets)" "${t_eq:-?}" oui
  echo "## LOT-5 openssl x509 -noout, un bloc à la fois"
  echo "  $(command -v openssl | sed "s#$HOME#~#") ; $(openssl version | cut -d' ' -f1-2)"
  ok=0; ko=0
  for b in "$L"/blocs/*.pem; do
    if openssl x509 -noout -in "$b" 2>> "$L/openssl-err.txt"; then ok=$((ok + 1)); else ko=$((ko + 1)); fi
  done
  attendu "LOT-5 blocs lus" "$ok" 112
  attendu "LOT-5 blocs en erreur" "$ko" 0
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)"
  [ "$KO" = 0 ]
}

sonde443() {
  local J=$R/resultats/u24-t-sonde443.log S=$W/sonde443 COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
  local COUCHE LOT ETR ir_h deb_l deb_h deb_z lot_h rh
  COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID; LOT=$C16/u24-ca/lot/ca-certificates.crt; ETR=$C16/../08/pki/ca-poc.crt
  [ "${ACCORD:-}" = "Lancer la sonde (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  test ! -e "$S" || { echo "existe déjà : $S"; exit 1; }
  ir_h=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  deb_l=$(awk -v p="$DEB" '$6 == p {print $4, $5}' "$R/ubuntu2404/racine-noble.txt" "$R/ubuntu2404/chroot-noble.txt" "$R/ubuntu2404/amorce-noble.txt" | sort -u)
  [ "$(printf '%s\n' "$deb_l" | grep -c .)" = 1 ] || { echo "ligne du .deb introuvable ou ambiguë dans les listes"; exit 1; }
  deb_h=${deb_l% *}; deb_z=${deb_l#* }
  lot_h=$(sed -nE 's/^OK   LOT-3 sha256 du fichier écrit : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-t-lot.log")
  rh=$(h256 /etc/resolv.conf)
  mkdir -p "$S/racine"
  exec > >(tee "$J") 2>&1
  echo "# u24-t.sh sonde443, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  echo "## SO-0 préparation (hors réseau)"
  attendu "SO-0 sommes lues (InRelease, .deb, lot)" "${#ir_h} ${#deb_h} ${#lot_h}" "64 64 64"
  attendu "SO-0 couche" "$(h256 "$COUCHE")" "$COUCHE_ID"
  attendu "SO-0 lot" "$(h256 "$LOT")" "$lot_h"
  attendu "SO-0 témoin étranger : blocs, clés" "$(grep -c 'BEGIN CERTIFICATE' "$ETR") $(grep -c 'PRIVATE KEY' "$ETR")" "1 0"
  if ! unshare --map-auto --map-root-user tar -xf "$COUCHE" -C "$S/racine" --exclude='./dev/*' --exclude='dev/*'; then
    echo "ARRÊT : extraction de la racine refusée"; echo "# fin $(date -u +%FT%TZ), code 1"; return 1
  fi
  chmod 755 "$S/racine"
  [ "$KO" = 0 ] || { echo "ARRÊT : $KO écart(s) avant toute connexion"; echo "# fin $(date -u +%FT%TZ), code 1"; return 1; }
  # cas : n° (SO-1…), URL, fichier, sha256, lot (/ca/lot.crt ou /ca/etranger.crt) ; sortie dans $S/<n>.out, message d'apt dans
  # la racine (tmp/sonde/<n>.msg), jamais au journal
  cas() {
    # shellcheck disable=SC2016
    unshare --map-auto --map-root-user -m -p --fork bash -c 'set -e; r=$1; lot=$2; etr=$3; n=$4; url=$5; f=$6; h=$7; ca=$8
      mkdir -p "$r/ca" "$r/dev" "$r/proc"; : > "$r/ca/lot.crt"; : > "$r/ca/etranger.crt"
      mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
      for x in "$lot:$r/ca/lot.crt" "$etr:$r/ca/etranger.crt" "/etc/resolv.conf:$r/etc/resolv.conf"; do
        s=${x%%:*}; c=${x#*:}; mount --bind "$s" "$c"; mount -o remount,bind,ro "$c"
      done
      echo "interfaces : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
      set +e
      E() { chroot --userspec=65532:65532 "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/tmp "$@" < /dev/null; }
      echo "id : $(E id -u) $(E id -g)"
      echo "resolv : $(E sha256sum /etc/resolv.conf | cut -c1-64)"
      E mkdir -p "/tmp/sonde/$n"
      E /usr/lib/apt/apt-helper -o Debug::NoLocking=1 -o "Acquire::https::CaInfo=$ca" -o Acquire::https::AllowRedirect=false -o Acquire::Retries=0 \
        download-file "$url" "/tmp/sonde/$n/$f" "SHA256:$h" > "$r/tmp/sonde/$n.msg" 2>&1
      echo "code : $?"' _ "$S/racine" "$LOT" "$ETR" "$@" > "$S/$1.out" 2>&1
  }
  lire() { sed -nE "s/^$2 : (.*)$/\1/p" "$S/$1.out" | head -1; }
  fichiers() { unshare --map-auto --map-root-user find "$S/racine/tmp/sonde/$1" -type f | grep -c .; }
  hotes() { grep -oE '^(Get|Hit|Ign|Err):[0-9]+ https?://[^/ ]+' "$S/racine/tmp/sonde/$1.msg" | sed -E 's#.*://##' | sort -u | paste -sd' '; }
  commun() { # n° : contrôles de l'espace
    local ni
    ni=$(lire "$1" interfaces | tr ' ' '\n' | grep -vcx lo)
    echo "  interfaces de l'espace autres que lo : $ni"
    attendu "$1 réseau de l'hôte (au moins une interface autre que lo)" "$([ "${ni:-0}" -ge 1 ] && echo oui || echo non)" oui
    attendu "$1 id sous --userspec" "$(lire "$1" id)" "65532 65532"
    attendu "$1 resolv.conf de l'hôte" "$(lire "$1" resolv)" "$rh"
    # lignes Get/Ign/Err : URL DEMANDÉE ; une redirection suivie n'y paraîtrait pas (AllowRedirect non éprouvée)
    attendu "$1 URL demandée sur" "$(hotes "$1")" "$HOTE"
    attendu "$1 lignes Get, Ign ou Err" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ ' "$S/racine/tmp/sonde/$1.msg" 2> /dev/null)" 1
  }
  echo "## SO-1 InRelease de noble, avec le lot"
  cas SO-1 "$BASES/dists/noble/InRelease" InRelease "$ir_h" /ca/lot.crt
  commun SO-1
  attendu "SO-1 code d'apt-helper" "$(lire SO-1 code)" 0
  attendu "SO-1 sha256" "$(unshare --map-auto --map-root-user sha256sum "$S/racine/tmp/sonde/SO-1/InRelease" 2> /dev/null | cut -c1-64)" "$ir_h"
  if [ "$KO" = 0 ]; then
    echo "## SO-2 même URL, avec le lot étranger"
    cas SO-2 "$BASES/dists/noble/InRelease" InRelease "$ir_h" /ca/etranger.crt
    commun SO-2
    attendu "SO-2 code d'apt-helper non nul" "$([ "$(lire SO-2 code)" != 0 ] && echo oui || echo non)" oui
    attendu "SO-2 fichiers écrits" "$(fichiers SO-2)" 0
    attendu "SO-2 « Certificate verification failed » présent" \
      "$([ "$(grep -c 'Certificate verification failed' "$S/racine/tmp/sonde/SO-2.msg")" -ge 1 ] && echo oui || echo non)" oui
  fi
  if [ "$KO" = 0 ]; then
    echo "## SO-3 .deb de H, avec le lot"
    cas SO-3 "$BASES/$DEB" "${DEB##*/}" "$deb_h" /ca/lot.crt
    commun SO-3
    attendu "SO-3 code d'apt-helper" "$(lire SO-3 code)" 0
    attendu "SO-3 sha256" "$(unshare --map-auto --map-root-user sha256sum "$S/racine/tmp/sonde/SO-3/${DEB##*/}" 2> /dev/null | cut -c1-64)" "$deb_h"
    attendu "SO-3 taille" "$(unshare --map-auto --map-root-user stat -c %s "$S/racine/tmp/sonde/SO-3/${DEB##*/}" 2> /dev/null)" "$deb_z"
  fi
  [ "$KO" = 0 ] || echo "ARRÊT au premier écart ; messages d'apt gardés dans le cache (sonde443/racine/tmp/sonde), non lus ici"
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)"
  [ "$KO" = 0 ]
}

# ---------------------------------------------------------------- sec (hôte seul, hors réseau ; T-0 à T-6)
# Prédictions : u24-t-predictions.md, T-0 à T-6, et l'additif du 18/12 (40789d8d : T-0a contrôle, T-0b forme neuve, T-2 repris).
# Recette de T-0 et arrays SNAP, SDE, SOURCES, CROCHETS lus dans u24-be1b.sh (jamais recopiés). Écrit sous 16/u24-t/sec ; racines,
# tars et Zot jetable effacés à la fin ; marqueur 16/u24-t/sec-ok (sha256 des trois copies) si aucun écart.
SW=$W/sec
RACINES=()
RAC=
ZJPID=
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
ns() { unshare --map-auto --map-root-user "$@"; }
s_racine() { # nom : racine neuve extraite de la couche de l'image (RAC)
  RAC=$(mktemp -d -p "$SW" "racine-$1.XXXXXX"); RACINES+=("$RAC")
  ns tar -xf "$COUCHE" -C "$RAC" --exclude='./dev/*' --exclude='dev/*' || { arret "extraction de la racine ($1)"; return 1; }
  chmod 755 "$RAC"
}
s_dans() { # sortie délai miroir paquets(ou -) commande… : comme dans_racine de u24-be1b.sh (sans réseau, miroir en lecture seule)
  local out=$1 delai=$2 m=$3 p=$4; shift 4
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; m=$2; p=$3; d=$4; shift 4
    mkdir -p "$r/dev" "$r/proc" "$r/miroir" "$r/tmp"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    mount --bind "$m" "$r/miroir"; mount -o remount,bind,ro "$r/miroir"
    if [ "$p" != - ]; then mkdir -p "$r/paquets"; mount --bind "$p" "$r/paquets"; mount -o remount,bind,ro "$r/paquets"; fi
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    set +e
    timeout "$d" chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp "$@" < /dev/null
    rc=$?
    echo "code de la commande : $rc"
    exit $rc' _ "$RAC" "$m" "$p" "$delai" "$@" > "$out" 2>&1
}
s_effacer() { # racines de l'étape
  local r
  for r in "${RACINES[@]}"; do
    [ -e "$r" ] || continue
    case $r in "$HOME"/.cache/supply-chain-poc/16/u24-t/sec/racine-*) ns find "$r" -delete || echo "  find : code $?" ;; esac
  done
}
zj_arreter() {
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=; }
  [ ! -e "$SW/zot" ] || find ~/.cache/supply-chain-poc/16/u24-t/sec/zot -delete
}
s_nettoyer() { zj_arreter; s_effacer; }
code_de() { grep -m1 '^code de la commande' "$1" | sed 's/.*: //'; }

t0_bati() { # nom miroir : amorce de L1 installée hors ligne, puis la recette de a1 de BE1b (lignes 104-105 de u24-be1b.sh)
  local nom=$1 m=$2 f fichiers=()
  echo "## T-0 bâti $nom"
  s_racine "$nom" || return 1
  while read -r _ _ _ _ _ f; do fichiers+=("/paquets/${f##*/}"); done < "$LAM"
  s_dans "$SW/amorce-$nom.out" 180 "$m" "$L1W/paquets" apt-get install -y --no-install-recommends "${fichiers[@]}"
  attendu "T-0 $nom : code de l'installation de l'amorce" "$(code_de "$SW/amorce-$nom.out")" 0
  s_dans "$SW/version-$nom.out" 60 "$m" - mmdebstrap --version
  attendu "T-0 $nom : mmdebstrap de l'amorce" "$(grep -m1 '^mmdebstrap ' "$SW/version-$nom.out")" "mmdebstrap 1.4.3"
  s_dans "$SW/mm-$nom.out" 1800 "$m" - env SOURCE_DATE_EPOCH="$SDE" mmdebstrap --mode=root --variant=buildd --format=tar \
    --skip=output/dev "${CROCHETS[@]}" noble "/tmp/$nom.tar" "${SOURCES[@]}"
  attendu "T-0 $nom : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$SW/mm-$nom.out" | sed 's/.*: //')" lo
  attendu "T-0 $nom : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$SW/mm-$nom.out" || true)" 0
  attendu "T-0 $nom : code de mmdebstrap" "$(code_de "$SW/mm-$nom.out")" 0
  attendu "T-0 $nom : ligne « skipping output/dev as requested »" "$(grep -c 'skipping output/dev as requested' "$SW/mm-$nom.out" || true)" 1
  grep -E '^(W:|E:)' "$SW/mm-$nom.out" | sort | uniq -c | head -n 20 | sed 's/^/  | /'
  if ns test -s "$RAC/tmp/$nom.tar"; then
    ns mv "$RAC/tmp/$nom.tar" "$SW/$nom.tar"
    echo "  $nom.tar : $(stat -c %s "$SW/$nom.tar") octets"
    attendu "T-0 $nom : sha256 du chroot égal à a1 de BE1b" "$(h256 "$SW/$nom.tar")" "$A1"
  else
    arret "tar absent : $nom"; tail -n 30 "$SW/mm-$nom.out" | sed 's/^/  | /'
  fi
  s_effacer
}
t0_arbre() { # arbre neuf de la forme qu'écrit la copie de prefetch-deb (Packages.xz seul), depuis le miroir de BE1
  local a=$SW/arbre s c l h f ok=0
  echo "## T-0b arbre neuf (2 InRelease, 4 Packages.xz et leurs copies by-hash, .deb du chroot)"
  for s in noble noble-security; do
    mkdir -p "$a/dists/$s"
    cp "$B1/miroir/dists/$s/InRelease" "$a/dists/$s/InRelease"
    for c in main universe; do
      l=$(awk -v f="$c/binary-amd64/Packages.xz" '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == f {print $1, $2}' "$a/dists/$s/InRelease")
      mkdir -p "$a/dists/$s/$c/binary-amd64/by-hash/SHA256"
      cp "$B1/miroir/dists/$s/$c/binary-amd64/Packages.xz" "$a/dists/$s/$c/binary-amd64/Packages.xz"
      cp "$a/dists/$s/$c/binary-amd64/Packages.xz" "$a/dists/$s/$c/binary-amd64/by-hash/SHA256/${l% *}"
      attendu "T-0b $s/$c : Packages.xz (sha256 et taille de l'InRelease)" "$(h256 "$a/dists/$s/$c/binary-amd64/Packages.xz") $(stat -c %s "$a/dists/$s/$c/binary-amd64/Packages.xz")" "$l"
    done
  done
  while read -r _ _ _ h _ f; do
    mkdir -p "$a/${f%/*}"; cp "$B1/miroir/$f" "$a/$f"
    [ "$(h256 "$a/$f")" = "$h" ] && ok=$((ok + 1))
  done < "$LCH"
  attendu "T-0b .deb du chroot copiés et revérifiés" "$ok" "$(wc -l < "$LCH")"
  attendu "T-0b fichiers de l'arbre (2 InRelease, 8 index, .deb)" "$(find "$a" -type f | wc -l)" "$((10 + $(wc -l < "$LCH")))"
  attendu "T-0b index non compressés ou Translation" "$(find "$a" -type f \( -name Packages -o -name 'Packages.gz' -o -name 'Translation*' \) | wc -l)" 0
}

zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$SW/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$SW/tkn.out" 2>&1 || { sed 's/^/  | /' "$SW/tkn.out"; echo "échec"; return; }
  DOCKER_CONFIG=$SW/vide crane digest --insecure "$ZJ/$2:temoin"
}
t1() {
  echo "## T-1 sources ancrées hors d'elles-mêmes"
  local a b c f
  for f in "$SRC_PF" "$SRC_CB"; do
    attendu "T-1 ${f##*/} : signature (clé des tâches)" "$(tkn task verify "$f" -K "$PUB" > "$SW/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  done
  attendu "T-1 preparer-builder (07d) : signature" "$(tkn task verify "$SRC_PR" -K "$PUB" > "$SW/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  a=$(sed -nE 's/^OK   T2-18 prefetch-deb : égal au digest prédit \(journal de signer-taches\) : (sha256:[0-9a-f]{64})$/\1/p' "$R/resultats/d12-t2-bundles-pipeline.log")
  b=$(sed -nE 's/^OK   T2-18 construire-builder : égal au digest prédit \(journal de signer-taches\) : (sha256:[0-9a-f]{64})$/\1/p' "$R/resultats/d12-t2-bundles-pipeline.log")
  c=$(sed -nE 's/^OK   preparer-builder : deux poussées dans Zot, même digest : (sha256:[0-9a-f]{64})$/\1/p' poc/bricks/07d-deb-go126/resultats/builder-go-bundles.log)
  attendu "T-1 digests de référence lus (une valeur chacun)" "${#a} ${#b} ${#c}" "71 71 71"
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { arret "port de $ZJ déjà pris"; return; }
  mkdir -p "$SW/zot/data" "$SW/vide"
  jq --arg d "$SW/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' poc/bricks/03-deps-closure/zot-config.json > "$SW/zot/config.json"
  zot serve "$SW/zot/config.json" > "$SW/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
  attendu "T-1 prefetch-deb : digest dans le Zot jetable (16-d12)" "$(zj_digest "$SRC_PF" tekton/tasks/prefetch-deb)" "$a"
  attendu "T-1 construire-builder : digest (16-d12)" "$(zj_digest "$SRC_CB" tekton/tasks/construire-builder)" "$b"
  attendu "T-1 preparer-builder : digest (07d)" "$(zj_digest "$SRC_PR" tekton/tasks/preparer-builder)" "$c"
  zj_arreter
  echo "Zot jetable arrêté et effacé"
}
t2() { # source copie chemins-attendus : chemins JSON différents (annotation de signature retirée), blocs nommés du script
  local n=${2##*/}; n=${n%.yaml}
  echo "## T-2 $n"
  python3 -I - "$1" "$2" > "$SW/t2-$n.out" <<'PY'
import json, subprocess, sys, difflib
def charge(f):
    d = json.loads(subprocess.run(['yq', '-o=json', '.', f], capture_output=True, check=True, text=True).stdout)
    d.get('metadata', {}).pop('annotations', None)
    return d
a, b = charge(sys.argv[1]), charge(sys.argv[2])
def chemins(x, y, p=''):
    if isinstance(x, dict) and isinstance(y, dict):
        r = []
        for k in sorted(set(x) | set(y)):
            r += chemins(x.get(k), y.get(k), p + '.' + k) if k in x and k in y else [p + '.' + k]
        return r
    if isinstance(x, list) and isinstance(y, list) and len(x) == len(y) and p.endswith('.steps'):
        r = []
        for i in range(len(x)): r += chemins(x[i], y[i], p + '[%d]' % i)
        return r
    return [] if x == y else [p]
print('chemins JSON différents :', ' '.join(chemins(a, b)) or 'aucun')
sa = a['spec']['steps'][0]['script'].splitlines(); sb = b['spec']['steps'][0]['script'].splitlines()
t = j = 0
for op, i1, i2, j1, j2 in difflib.SequenceMatcher(None, sa, sb, autojunk=False).get_opcodes():
    if op != 'equal': t += i2 - i1; j += j2 - j1
print('script : %d lignes source, %d lignes copie ; %d ligne(s) source touchée(s), %d ligne(s) de copie' % (len(sa), len(sb), t, j))
def bloc(l, debut, fin):
    try: i = next(k for k, x in enumerate(l) if x.startswith(debut))
    except StopIteration: return None
    if fin is None: return l[i:]
    k = next((k for k in range(i, len(l)) if l[k].startswith(fin)), None)
    return None if k is None else l[i:k + 1]
blocs = [('fonction mm', 'mm() {', 'mm racine minbase'), ('installation de l amorce', 'a=()', 'echo "apt-get install hors ligne'),
         ('contrôle de Go', '# --- 07d, contrôle de l\'archive Go amont : début', '# --- 07d, contrôle de l\'archive Go amont : fin'),
         ('ajout de Go', '# --- 07d, ajout de Go amont au chroot : début', '# --- 07d, ajout de Go amont au chroot : fin'),
         ('témoins TCP', 'for c in 192.168.', '  echo "témoin TCP'), ('layout OCI', '# Layout OCI à la main', None)]
if 'construire' in a['metadata']['name']:
    for nom, d, f in blocs:
        x, y = bloc(sa, d, f), bloc(sb, d, f)
        ecart = ''
        if nom == 'installation de l amorce' and y is not None:  # seule différence admise (18/12, passage 1 du banc) : le préfixe
            z = [l.replace('DEBIAN_FRONTEND=noninteractive apt-get install', 'apt-get install', 1) for l in y]
            ecart = ' hors DEBIAN_FRONTEND (%d ligne)' % sum(u != v for u, v in zip(y, z)); y = z
        print('bloc %s : %s' % (nom, 'absent' if x is None or y is None else ('égal (%d lignes)%s' % (len(x), ecart) if x == y else 'DIFFÉRENT')))
PY
  sed 's/^/  /' "$SW/t2-$n.out"
  attendu "T-2 $n : chemins JSON différents" "$(sed -n 's/^chemins JSON différents : //p' "$SW/t2-$n.out")" "$3"
  if [ "$n" = construire-builder ]; then
    attendu "T-2 $n : blocs nommés égaux à la source (mm, amorce, Go, témoins TCP, layout)" "$(grep -c '^bloc .* : égal' "$SW/t2-$n.out" || true)" 6
  fi
}
t3() { # segment de la copie (de « export SOURCE_DATE_EPOCH » à « mm chroot buildd ») joué avec un faux mmdebstrap
  echo "## T-3 segment de mm joué hors réseau (faux mmdebstrap, racine de la couche, unshare -n -m)"
  local inclure x
  inclure=$(sed -n 's/^INCLURE_ATTENDU="\(.*\)"$/\1/p' "$R/u24-l1.sh")
  attendu "T-3 --include de L1 lu (une ligne)" "$(printf '%s\n' "$inclure" | grep -c '^sbuild=')" 1
  yq '.spec.steps[0].script' "$COP_CB" | sed -n '/^export SOURCE_DATE_EPOCH=/,/^mm chroot buildd/p' > "$SW/segment.sh"
  echo "segment : $(wc -l < "$SW/segment.sh") lignes, dernière : $(tail -n 1 "$SW/segment.sh")"
  s_racine t3 || return
  printf '%s\n' '#!/bin/sh' 'n=x; for a in "$@"; do case $a in /w/*.tar) n=${a#/w/}; n=${n%.tar} ;; esac; done' \
    'printf "%s\0" "SDE=$SOURCE_DATE_EPOCH" "$@" > "/tmp/args-$n"' 'echo "W: faux mmdebstrap"; exit 0' > "$SW/faux-mmdebstrap"
  ns mkdir -p "$RAC/usr/local/bin"
  ns cp "$SW/faux-mmdebstrap" "$RAC/usr/local/bin/mmdebstrap"; ns chmod 0755 "$RAC/usr/local/bin/mmdebstrap"
  ns cp "$SW/segment.sh" "$RAC/tmp/segment.sh"
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; shift
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    chroot "$r" /usr/bin/env -i PATH=/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root "$@" \
      bash -c "set -euo pipefail; mkdir -p /w; e=/workspace/entrees; pic() { :; }; . /tmp/segment.sh"' _ "$RAC" \
      SDE="$SDE" INCLURE="$inclure" INSTANTANE="$SNAP" > "$SW/segment.out" 2>&1 || { sed 's/^/  | /' "$SW/segment.out"; arret "segment en échec"; return; }
  for x in racine chroot; do ns cat "$RAC/tmp/args-$x" > "$SW/args-copie-$x" || { arret "arguments absents : $x"; return; }; done
  # arguments de BE1b (recette des lignes 104-105 de u24-be1b.sh, arrays lus dans le script)
  printf '%s\0' "SDE=$SDE" --mode=root --variant=buildd --format=tar --skip=output/dev "${CROCHETS[@]}" noble /tmp/a1.tar "${SOURCES[@]}" > "$SW/args-be1b"
  python3 -I - "$SW/args-be1b" "$SW/args-copie-chroot" "$SW/args-copie-racine" "$inclure" > "$SW/t3.out" <<'PY'
import sys
lis = lambda f: open(f, 'rb').read().decode().split('\0')[:-1]
be, ch, ra, inc = lis(sys.argv[1]), lis(sys.argv[2]), lis(sys.argv[3]), sys.argv[4]
def norme(l):
    return [x.replace('file:///workspace/entrees', 'file:///miroir').replace("rmdir -p 'workspace/entrees'", "rmdir -p 'miroir'").replace('/w/chroot.tar', '/tmp/a1.tar') for x in l]
sk = '--skip=output/dev'
print('chroot : --skip=output/dev, une fois de chaque côté :', 'oui' if be.count(sk) == 1 and ch.count(sk) == 1 else 'non')
a, b = [x for x in be if x != sk], [x for x in norme(ch) if x != sk]
print('chroot : arguments de BE1b et de la copie (miroir et cible ramenés, --skip retiré) :', 'égaux' if a == b else 'différents')
if a != b:
    import difflib
    for l in difflib.unified_diff(a, b, lineterm='', n=0): print('  |', l)
print('chroot : position de --skip (BE1b, copie) :', be.index(sk) if sk in be else '-', ch.index(sk) if sk in ch else '-')
print('racine : --variant=minbase :', ra.count('--variant=minbase'))
print('racine : --include de L1 :', ra.count('--include=' + inc))
print('racine : crochets --customize-hook :', sum(x.startswith('--customize-hook=') for x in ra))
print('racine : SDE :', ra[0])
PY
  sed 's/^/  /' "$SW/t3.out"
  attendu "T-3 chroot : --skip=output/dev une fois de chaque côté" "$(sed -n 's/^chroot : --skip=output\/dev, une fois de chaque côté : //p' "$SW/t3.out")" oui
  attendu "T-3 chroot : arguments égaux à ceux de BE1b (miroir, cible et place de --skip près)" "$(sed -n 's/^chroot : arguments.* : //p' "$SW/t3.out")" égaux
  attendu "T-3 racine : --variant=minbase, --include de L1, 7 crochets" "$(sed -n 's/^racine : \(--variant=minbase\|--include de L1\|crochets --customize-hook\) : //p' "$SW/t3.out" | paste -sd' ')" "1 1 7"
  attendu "T-3 racine : SOURCE_DATE_EPOCH" "$(sed -n 's/^racine : SDE : //p' "$SW/t3.out")" "SDE=$SDE"
  s_effacer
}
t4() { # paramètres lus dans les fichiers
  echo "## T-4 paramètres lus dans les fichiers"
  local go gom nar nam nb lot ir irs x
  python3 -I - "$LRA" "$LCH" "$LAM" > "$SW/union.out" <<'PY'
import sys
u = {}
for f in sys.argv[1:4]:
    for l in open(f):
        c = l.split()
        if len(c) == 6: u.setdefault(c[5], (c[3], int(c[4])))
am = {l.split()[5] for l in open(sys.argv[3]) if l.strip()}
print('union : %d chemins, %d octets' % (len(u), sum(z for _, z in u.values())))
print('hors de pool/main et pool/universe :', sum(not (p.startswith('pool/main/') or p.startswith('pool/universe/')) or not p.endswith('.deb') for p in u))
print('amorce hors de l union :', len(am - set(u)))
PY
  sed 's/^/  /' "$SW/union.out"
  attendu "T-4 union des trois listes" "$(sed -n 's/^union : //p' "$SW/union.out")" "205 chemins, 121106378 octets"
  attendu "T-4 chemins hors de pool/main et pool/universe" "$(sed -n 's/^hors de pool.* : //p' "$SW/union.out")" 0
  attendu "T-4 amorce incluse dans l'union" "$(sed -n 's/^amorce hors de l union : //p' "$SW/union.out")" 0
  ir=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  irs=$(sed -nE 's/^OK   E1 noble-security : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  go=$(sed -nE 's/^ +archive Go revérifiée : go1\.26\.11\.linux-amd64\.tar\.gz, [0-9]+ octets, sha256 ([0-9a-f]{64})$/\1/p' "$R/resultats/d12-t-banc.log")
  gom=$(sed -nE 's/^ +archive Go tirée par digest : .* manifeste (sha256:[0-9a-f]{64})$/\1/p' "$R/resultats/d12-t-banc.log")
  nar=$(sed -nE 's/^OK   Q2 sha256 de la copie = ligne vérifiée : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-node-n4-publier.log")
  nam=$(sed -nE 's/^OK   Q7 deux poussées dans Zot, même digest : (sha256:[0-9a-f]{64})$/\1/p' "$R/resultats/u24-node-n4-publier.log")
  nb=$(sed -nE 's/^- Le binaire extrait `bin\/node` : [0-9 ]+ octets, sha256 `([0-9a-f]{64})`.*/\1/p' "$R/resultats/u24-node-forme-question.md")
  lot=$(sed -nE 's/^OK   LOT-3 sha256 du lot : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-t-lot.log")
  for x in "InRelease noble:$ir" "InRelease noble-security:$irs" "archive Go:$go" "manifeste Go:${gom#sha256:}" "archive Node:$nar" \
    "manifeste Node:${nam#sha256:}" "bin/node:$nb" "lot de certificats:$lot"; do
    attendu "T-4 ${x%%:*} : une somme lue" "$(printf '%s\n' "${x#*:}" | grep -cxE '[0-9a-f]{64}')" 1
    echo "  ${x%%:*} : ${x#*:}"
  done
  attendu "T-4 lot du cache égal au journal de lot" "$(h256 "$C16/u24-ca/lot/ca-certificates.crt")" "$lot"
  attendu "T-4 archive Node du cache (N3) égale à N4" "$(h256 "$C16/u24-node-n3/node-v26.15.0-linux-x64.tar.xz")" "$nar"
  # extraction de bin/node par la commande de la copie (tar de l'hôte), dans un dossier neuf
  mkdir "$SW/node-x"
  tar -xJf "$C16/u24-node-n3/node-v26.15.0-linux-x64.tar.xz" -C "$SW/node-x" --wildcards 'node-v*-linux-x64/bin/node'
  attendu "T-4 extraction de la copie : un seul fichier" "$(find "$SW/node-x" -type f | wc -l)" 1
  attendu "T-4 bin/node extrait égal au témoin" "$(h256 "$(find "$SW/node-x" -type f -path '*/bin/node')")" "$nb"
  find ~/.cache/supply-chain-poc/16/u24-t/sec/node-x -delete
}
t6() { # chaînes des copies, lignes neuves (yq des deux côtés, annotation retirée)
  echo "## T-6 chaînes des copies"
  local f s c
  for f in "$COP_PF" "$COP_PR" "$COP_CB"; do
    attendu "T-6 ${f##*/} : trixie, bookworm, snapshot.debian.org" "$(grep -cE 'trixie|bookworm|snapshot\.debian\.org' "$f" || true)" 0
  done
  attendu "T-6 prefetch-deb : URL en http://" "$(grep -c 'http://' "$COP_PF" || true)" 0
  attendu "T-6 construire-builder : témoin DNS vers snapshot.ubuntu.com" "$(grep -c 'getent hosts snapshot\.ubuntu\.com' "$COP_CB" || true)" 1
  for s in "$SRC_PF:$COP_PF" "$SRC_PR:$COP_PR" "$SRC_CB:$COP_CB"; do
    c=${s#*:}
    yq 'del(.metadata.annotations)' "${s%%:*}" > "$SW/src.yaml"; yq '.' "$c" > "$SW/cop.yaml"
    python3 -I - "$SW/src.yaml" "$SW/cop.yaml" > "$SW/neuves.txt" <<'PY'
import sys
s = set(open(sys.argv[1]).read().splitlines())
for l in open(sys.argv[2]).read().splitlines():
    if l not in s: print(l)
PY
    echo "  ${c##*/} : $(grep -c . "$SW/neuves.txt" || true) lignes neuves"
    attendu "T-6 ${c##*/} : lignes neuves avec une adresse IPv4" "$(grep -cE '[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+' "$SW/neuves.txt" || true)" 0
    attendu "T-6 ${c##*/} : lignes neuves avec sc-, hors du nom du registre Zot (sc-stockage.poc.test:5000/, déjà dans la source)" "$(sed 's#sc-stockage\.poc\.test:5000/##g' "$SW/neuves.txt" | grep -c 'sc-' || true)" 0
  done
}
sec_corps() {
  local x
  echo "# u24-t.sh sec, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  echo "  place libre de /home au début : $(df -B1 --output=avail "$HOME" | tail -n 1) octets"
  echo "## E entrées"
  for x in "$COUCHE" "$LCH" "$LRA" "$LAM" "$PUB" "$SRC_PF" "$SRC_PR" "$SRC_CB" "$COP_PF" "$COP_PR" "$COP_CB" "$U24/noble/InRelease" "$U24/noble-security/InRelease"; do
    test -s "$x" || arret "entrée absente : ${x#"$HOME"/}"
  done
  attendu "E sha256 de la couche de l'image" "$(h256 "$COUCHE")" "$COUCHE_ID"
  attendu "E témoin a1 de BE1b lu (une valeur)" "$(printf '%s\n' "$A1" | grep -cxE '[0-9a-f]{64}')" 1
  attendu "E recette de BE1b lue (SNAP, SDE, 2 sources, 5 crochets)" "${SNAP##*/} $SDE ${#SOURCES[@]} ${#CROCHETS[@]}" "20261210T000000Z 1796860800 2 5"
  for x in noble noble-security; do
    attendu "E $x : InRelease du miroir de BE1 égal au relevé" "$(h256 "$B1/miroir/dists/$x/InRelease")" "$(h256 "$U24/$x/InRelease")"
  done
  local ok=0 n=0 h f
  while read -r _ _ _ h _ f; do [ "$(h256 "$B1/miroir/$f")" = "$h" ] && ok=$((ok + 1)); done < "$LCH"
  attendu "E .deb du chroot dans le miroir de BE1 (sha256 de la liste)" "$ok" "$(wc -l < "$LCH")"
  while read -r _ _ _ h _ f; do [ "$(h256 "$L1W/paquets/${f##*/}")" = "$h" ] && n=$((n + 1)); done < "$LAM"
  attendu "E .deb de l'amorce (cache de L1)" "$n" "$(wc -l < "$LAM")"
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est bâti"; return; }
  t0_bati t0a "$B1/miroir"
  if [ "$KO" = 0 ]; then
    t0_arbre
    [ "$KO" = 0 ] && t0_bati t0b "$SW/arbre"
    if [ "$KO" = 0 ]; then echo "lecture : T-0a et T-0b tenues, la forme Packages.xz seule est établie"
    else echo "lecture : T-0a tenue, T-0b non : la forme est en cause, arrêt avant le banc"; fi
  else
    echo "lecture : T-0a tombe : l'hôte est en cause (mise à niveau du 15/12) ; T-0b n'est pas bâti ; arrêt et question"
  fi
  t1
  t2 "$SRC_PF" "$COP_PF" ".spec.params .spec.stepTemplate.volumeMounts .spec.steps[0].env .spec.steps[0].image .spec.steps[0].script .spec.volumes"
  t2 "$SRC_PR" "$COP_PR" ".spec.params .spec.results .spec.steps[0].env .spec.steps[0].script"
  t2 "$SRC_CB" "$COP_CB" ".spec.params .spec.steps[0].env .spec.steps[0].image .spec.steps[0].script .spec.workspaces"
  t3
  t4
  t6
  echo "## T-5 nettoyage"
  s_nettoyer
  [ ! -e "$SW/t0a.tar" ] || find ~/.cache/supply-chain-poc/16/u24-t/sec/t0a.tar -delete
  [ ! -e "$SW/t0b.tar" ] || find ~/.cache/supply-chain-poc/16/u24-t/sec/t0b.tar -delete
  [ ! -e "$SW/arbre" ] || find ~/.cache/supply-chain-poc/16/u24-t/sec/arbre -delete
  attendu "T-5 racines, tars, arbre et Zot jetable effacés" "$(find "$SW" -mindepth 1 \( -name 'racine-*' -o -name '*.tar' -o -name arbre -o -name zot \) | wc -l)" 0
  attendu "T-5 fichiers écrits sous 16/, hors de 16/u24-t/sec et du journal brut" "$(find "$C16" -newer "$REP" -type f -not -path "$SW/*" -not -path "$BRUT" 2> /dev/null | wc -l)" 0
  attendu "T-5 dépôt : chemins nouveaux ou modifiés" "$(comm -13 <(printf '%s\n' "$AVANT") <(git status --porcelain | sort) | wc -l)" 0
  echo "  place occupée par 16/u24-t/sec : $(du -sb "$SW" | cut -f1) octets ; place libre de /home à la fin : $(df -B1 --output=avail "$HOME" | tail -n 1) octets"
  if [ "$KO" = 0 ]; then
    printf '%s %s %s %s\n' "$(date -u +%FT%TZ)" "$(h256 "$COP_PF")" "$(h256 "$COP_PR")" "$(h256 "$COP_CB")" > "$W/sec-ok"
    echo "marqueur sec-ok écrit : sha256 des trois copies"
  fi
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
}
sec() {
  local J=$R/resultats/u24-t-sec.log BE1B=$R/u24-be1b.sh
  B1=$C16/u24-be1; L1W=$C16/u24-l1; U24=$C16/u24
  PUB=$HOME/.cache/supply-chain-poc/08/pki/taches.pub; ZJ=127.0.0.1:5078
  SRC_PF=$R/debian12/taches/prefetch-deb.signee.yaml; SRC_CB=$R/debian12/taches/construire-builder.signee.yaml
  SRC_PR=poc/bricks/07d-deb-go126/builder/preparer-builder.signee.yaml
  COP_PF=$R/ubuntu2404/taches/prefetch-deb.yaml; COP_PR=$R/ubuntu2404/taches/preparer-builder.yaml; COP_CB=$R/ubuntu2404/taches/construire-builder.yaml
  LCH=$R/ubuntu2404/chroot-noble.txt; LRA=$R/ubuntu2404/racine-noble.txt; LAM=$R/ubuntu2404/amorce-noble.txt
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  test ! -e "$SW" || { echo "existe déjà : $SW"; exit 1; }
  test ! -e "$W/sec-ok" || { echo "existe déjà : $W/sec-ok"; exit 1; }
  export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61)
  COUCHE_ID=$(sed -n 's/^COUCHE_ID=\([0-9a-f]\{64\}\)$/\1/p' "$BE1B")
  COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
  eval "$(grep -E '^(SNAP|SDE)=' "$BE1B")"
  eval "$(grep -E '^SOURCES=\(' "$BE1B")"
  eval "$(sed -n '/^CROCHETS=(/,/)$/p' "$BE1B")"
  A1=$(sed -nE 's/^  a1\.tar : [0-9]+ octets, sha256 ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1b.log" | sort -u)
  AVANT=$(git status --porcelain | sort)
  mkdir -p "$SW"
  REP=$SW/repere; touch "$REP"
  BRUT=$(mktemp -p "$C16" u24-t-sec-brut.XXXXXX)
  trap 's_nettoyer' EXIT
  sec_corps > "$BRUT" 2>&1
  s_nettoyer; trap - EXIT
  find "$REP" -delete
  sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$BRUT" > "$J"
  find "$BRUT" -delete
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)" >> "$J"
  cat "$J"
  [ "$KO" = 0 ]
}

case $ETAPE in
  sonde) sonde ;;
  ca) ca ;;
  lot) lot ;;
  sonde443) sonde443 ;;
  sec) sec ;;
  *) echo "usage : ACCORD=… bash $R/u24-t.sh sonde|ca|lot|sonde443 ; mise exec -- bash $R/u24-t.sh sec"; exit 2 ;;
esac
