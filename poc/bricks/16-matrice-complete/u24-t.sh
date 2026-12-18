#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T. Prédictions : resultats/u24-t-predictions.md (40379f33, retouché en 6125a766).
# Étape sonde (envoi 0) : deux GET en HTTP vers snapshot.ubuntu.com depuis l'hôte, prédictions H1 et H2. Accord : « Sonder HTTP
# (Reco.) », question 2026-12-14T16:16:04Z, réponse 2026-12-14T16:18:58Z (journal de la session) ; reprises NON comprises.
# curl -q, -4, --noproxy '*', --proto '=http', sans -L, entrée /dev/null, délai 120 s ; arrêt au premier écart (code, somme,
# taille, redirection ou code de sortie de curl) : aucune requête de plus. Retouché après relecture sur cd2f4976.
# Sommes attendues lues dans les fichiers (journal local de BE1, listes de L1), jamais recopiées. Corps gardés dans un sous-dossier
# neuf de ~/.cache/supply-chain-poc/16/u24-t (données de tiers, hors de git) ; seuls codes, tailles et sommes vont au journal.
# Ni kubectl, ni ssh, ni VM, ni Zot, ni sudo, ni signature. Les étapes sec et banc s'ajouteront après l'accord de l'envoi 1.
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

case $ETAPE in
  sonde) sonde ;;
  ca) ca ;;
  lot) lot ;;
  sonde443) sonde443 ;;
  *) echo "usage : ACCORD=… bash $R/u24-t.sh sonde|ca|lot|sonde443"; exit 2 ;;
esac
