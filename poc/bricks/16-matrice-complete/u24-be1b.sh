#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon BE1b : levier --skip=output/dev des deux côtés, sur le banc de BE1. Prédictions V1 à V8 :
# resultats/u24-voies-question.md (4155b699, retouché en d7693894 ; V2 et V7 de a819c8c9). Accord : « Levier ./dev (Reco.) », question
# 2026-12-11T20:07:47Z, réponse 2026-12-14T15:27:52Z (journal de la session) ; reprises après erreur NON comprises.
# Une seule étape, hors réseau : mêmes entrées et même méthode que l'étape local de u24-be1.sh (miroir de BE1 monté en
# lecture seule, amorce de L1, racine neuve de la couche 245c91b0 pour 1.4.3, copie neuve de 06/lintian/chroot pour 1.5.7) ;
# seul ajout aux commandes de mmdebstrap : --skip=output/dev. Côté 1.4.3 deux fois, côté 1.5.7 une fois.
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-be1b, du journal brut (effacé après le filtrage) et du journal.
# Le cache de BE1 (16/u24-be1) et 06/lintian/chroot ne sont que lus. Le status de dpkg n'est jamais écrit au journal
# (lignes Maintainer). Ni kubectl, ni ssh, ni VM, ni Zot, ni sudo, ni réseau.
# Usage (racine du dépôt) : ACCORD="Levier ./dev (Reco.)" bash poc/bricks/16-matrice-complete/u24-be1b.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-be1b
B1=$C16/u24-be1
L1W=$C16/u24-l1
U24=$C16/u24
LINTIAN=$HOME/.cache/supply-chain-poc/06/lintian/chroot
COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
MD5_MM157=b702f80beb6005a3f2b88a43e4080dce
SHA_BE1_A1=bf53d4f0777bf449be3e9d5e85c9bc5b0f88ee4ec3140d9bdcad26407325c4de
LISTE=$R/ubuntu2404/chroot-noble.txt
AMORCE=$R/ubuntu2404/amorce-noble.txt
OUTILS=$R/u24-be1-outils.py
J=$R/resultats/u24-be1b.log
SNAP=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
SDE=1796860800
SUITES="noble noble-security"
I6="790BC7277767219C42C86F933B4FE6ACC0B21F32 843938DF228D22F7B3742BC0D94AA3F0EFE21092 F6ECB3762474EDA9D21B7022871920D1991BC93C"
SIGNATAIRE=F6ECB3762474EDA9D21B7022871920D1991BC93C
[ "${ACCORD:-}" = "Levier ./dev (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
grep -qx 'bilan : banc complet (X1 à X4 atteints)' "$R/resultats/u24-be1-local.log" 2>/dev/null || { echo "BE1 local non complet"; exit 1; }
for x in "$COUCHE" "$LISTE" "$AMORCE" "$OUTILS" "$LINTIAN/usr/bin/mmdebstrap" "$U24/noble/InRelease" "$U24/noble-security/InRelease" "$B1/tars/a1.tar"; do
  test -s "$x" || { echo "entrée absente : $x"; exit 1; }
done
test -d "$B1/miroir/dists" || { echo "miroir de BE1 absent"; exit 1; }
N=0; KO=0; RAC=; RACINES=()
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
outil() { python3 -I "$OUTILS" "$@"; }
triples_liste() { awk '{print $1, $2, $3}' "$LISTE" | sort -u; }
reseau_vu() {
  attendu "$3 $2 : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$1" | sed 's/.*: //')" lo
  attendu "$3 $2 : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$1")" 0
}
nouvelle_racine() { RAC=$(mktemp -d -p "$W" "racine-$1.XXXXXX"); RACINES+=("$RAC"); }
racine_image() {
  nouvelle_racine image
  ns tar -xf "$COUCHE" -C "$RAC" --exclude='./dev/*' --exclude='dev/*' || { arret "extraction de la racine de l'image"; return 1; }
  chmod 755 "$RAC"
  echo "racine de l'image extraite : ${RAC##*/}, $(ns find "$RAC" -xdev | wc -l) entrées, mode $(stat -c %a "$RAC")"
}
racine_157() {
  nouvelle_racine 157
  ns cp -a "$LINTIAN/." "$RAC/" || { arret "copie de 06/lintian/chroot"; return 1; }
  chmod 755 "$RAC"
  echo "copie de 06/lintian/chroot : ${RAC##*/}, $(ns find "$RAC" -xdev | wc -l) entrées, mode $(stat -c %a "$RAC")"
  attendu "E0 mmdebstrap de la copie : md5 égal à mmdebstrap.md5sums" "$(md5sum < "$RAC/usr/bin/mmdebstrap" | cut -c1-32)" "$MD5_MM157"
  ns mkdir -p "$RAC/trousseau-be1" && ns cp "$W/trousseau/"*.gpg "$RAC/trousseau-be1/" || { arret "copie du trousseau dans la racine 1.5.7"; return 1; }
  echo "  trousseau dans la racine 1.5.7 : $(ns find "$RAC/trousseau-be1" -type f | wc -l) fichier(s)"
}
trousseau() { # copie de etc/apt/trusted.gpg.d de la couche de l'image dans $W/trousseau, empreintes (E1)
  local d f fp
  mkdir -p "$W/trousseau"
  python3 -I - "$COUCHE" "$W/trousseau" <<'PY'
import os, sys, tarfile
with tarfile.open(sys.argv[1]) as t:
    for m in t.getmembers():
        n = m.name[2:] if m.name.startswith('./') else m.name
        if n.startswith('etc/apt/trusted.gpg.d/') and m.isfile() and '/' not in n[len('etc/apt/trusted.gpg.d/'):]:
            with open(os.path.join(sys.argv[2], os.path.basename(n)), 'wb') as f:
                f.write(t.extractfile(m).read())
PY
  echo "trousseau copié : $(find "$W/trousseau" -type f -printf '%f ' )"
  d=$(mktemp -d -p "$W" gpg.XXXXXX)
  for f in "$W/trousseau"/*.gpg; do
    gpg --homedir "$d" --no-default-keyring --with-colons --show-keys "$f" 2>/dev/null | awk -F: '$1 == "pub" {p = 1; next} $1 == "fpr" && p {print $10; p = 0}'
  done | sort -u > "$W/trousseau-empreintes.txt"
  find "$d" -delete
  fp=$(comm -23 "$W/trousseau-empreintes.txt" <(printf '%s\n' $I6 | sort) | wc -l)
  attendu "E1 empreintes hors de I6" "$fp" 0
  attendu "E1 signataire des InRelease présent" "$(grep -cx "$SIGNATAIRE" "$W/trousseau-empreintes.txt")" 1
}
dans_racine() { # sortie, délai (s), miroir, paquets (ou -), commande ; espace sans réseau, miroir et paquets en lecture seule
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
SOURCES=("deb [check-valid-until=no] file:///miroir noble main universe" "deb [check-valid-until=no] file:///miroir noble-security main universe")
# shellcheck disable=SC2016  # les $1 des crochets sont ceux de mmdebstrap (racine du chroot)
CROCHETS=(--hook-dir=/usr/share/mmdebstrap/hooks/file-mirror-automount
  --customize-hook='echo sbuild > "$1/etc/hostname"'
  --customize-hook=': > "$1/etc/resolv.conf"'
  --customize-hook="printf '%s\n' 'deb [check-valid-until=no] $SNAP noble main universe' 'deb [check-valid-until=no] $SNAP noble-security main universe' > \"\$1/etc/apt/sources.list\""
  --customize-hook="cd \"\$1\" && { rmdir -p 'miroir' 2> /dev/null || echo 'W: points de montage du miroir non retirés'; }")

construire() { # côté nom : mmdebstrap réel avec le levier, tar dans $W/tars/<nom>.tar ; code dans CODE
  local nom=$1; shift
  dans_racine "$W/mm-$nom.out" 1800 "$B1/miroir" - env SOURCE_DATE_EPOCH=$SDE mmdebstrap --mode=root --variant=buildd --format=tar \
    --skip=output/dev "$@" "${CROCHETS[@]}" noble "/tmp/$nom.tar" "${SOURCES[@]}"; CODE=$?
  reseau_vu "$W/mm-$nom.out" "$nom" A1
  attendu "V2 $nom : ligne « skipping output/dev as requested »" "$(grep -c 'skipping output/dev as requested' "$W/mm-$nom.out")" 1
  echo "  avertissements « unsandboxed » : $(grep -c 'unsandboxed' "$W/mm-$nom.out")"
  grep -E '^(W:|E:)|bind-mounting|unmounting|points de montage|havemknod|mknod|cannot unlink|failed to unlink|umount|output/dev|background' "$W/mm-$nom.out" | sort | uniq -c | head -n 30 | sed 's/^/  | /'
  if [ "$CODE" = 0 ] && ns test -s "$RAC/tmp/$nom.tar"; then
    ns mv "$RAC/tmp/$nom.tar" "$W/tars/$nom.tar"
    echo "  $nom.tar : $(stat -c %s "$W/tars/$nom.tar") octets, sha256 $(h256 "$W/tars/$nom.tar")"
  else
    tail -n 40 "$W/mm-$nom.out" | sed 's/^/  | /'
  fi
}
dev_tar() { # tar : champ magique du premier bloc, entrée ./dev et entrées sous ./dev/ (V2, V3)
  python3 -I - "$1" <<'PY'
import sys, tarfile
with open(sys.argv[1], 'rb') as f:
    b = f.read(512)
print('magique du premier bloc :', repr(b[257:265]))
with tarfile.open(sys.argv[1]) as t:
    ms = t.getmembers()
nom = lambda m: m.name.rstrip('/')
print('première entrée :', ms[0].name)
d = [m for m in ms if nom(m) in ('./dev', 'dev')]
print('entrées ./dev :', len(d))
for m in d:
    print('./dev : type', 'dossier' if m.isdir() else m.type, '; mode', oct(m.mode), '; uid', m.uid, '; gid', m.gid, '; mtime', m.mtime)
s = [nom(m) for m in ms if nom(m).startswith('./dev/') or nom(m).startswith('dev/')]
print('entrées sous ./dev/ :', len(s))
for n in s[:20]:
    print('  sous ./dev/ :', n)
PY
}

etape() {
  echo "## E1 entrées (cache de BE1 relu, non écrit)"
  local ok=0 h f fichiers=() n s cote ha hb
  for s in $SUITES; do
    attendu "E1 $s : InRelease du miroir de BE1 égal au relevé" "$(h256 "$B1/miroir/dists/$s/InRelease")" "$(h256 "$U24/$s/InRelease")"
  done
  while read -r _ _ _ h _ f; do
    [ "$(h256 "$B1/miroir/$f")" = "$h" ] && ok=$((ok + 1))
  done < "$LISTE"
  attendu "E1 .deb du miroir de BE1 revérifiés (sha256 de la liste)" "$ok" "$(wc -l < "$LISTE")"
  attendu "E1 sha256 de a1 de BE1 (référence de V7)" "$(h256 "$B1/tars/a1.tar")" "$SHA_BE1_A1"
  attendu "E1 sha256 de la couche de l'image" "$(h256 "$COUCHE")" "$COUCHE_ID"
  trousseau
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est bâti"; return; }
  mkdir -p "$W/tars"
  n=0
  while read -r _ _ _ h _ f; do
    [ "$(h256 "$L1W/paquets/${f##*/}")" = "$h" ] && n=$((n + 1)); fichiers+=("/paquets/${f##*/}")
  done < "$AMORCE"
  attendu "E1 .deb de l'amorce revérifiés" "$n" "$(wc -l < "$AMORCE")"
  for cote in a1 a2; do
    echo "## côté 1.4.3 : $cote"
    racine_image || return
    dans_racine "$W/amorce-$cote.out" 180 "$B1/miroir" "$L1W/paquets" apt-get install -y --no-install-recommends "${fichiers[@]}"
    attendu "V1 $cote : code de l'installation de l'amorce" "$(grep -m1 '^code de la commande' "$W/amorce-$cote.out" | sed 's/.*: //')" 0
    # shellcheck disable=SC2016
    dans_racine "$W/version-$cote.out" 60 "$B1/miroir" - bash -c 'mmdebstrap --version; tar --version | head -n 1; dpkg-query -W -f "\${Package} \${Version}\n" tar apt dpkg; echo "_apt : $(getent passwd _apt | cut -d: -f3)"'
    sed 's/^/  | /' "$W/version-$cote.out"
    attendu "E2 $cote : outils égaux à ceux de BE1 (version-a1.out)" "$(cmp -s "$W/version-$cote.out" "$B1/version-a1.out" && echo oui || echo non)" oui
    attendu "V1 $cote : mmdebstrap" "$(grep -m1 '^mmdebstrap ' "$W/version-$cote.out")" "mmdebstrap 1.4.3"
    construire "$cote"
    attendu "V1 $cote : code de mmdebstrap" "$CODE" 0
  done
  echo "## côté 1.5.7 : b (--keyring en plus, comme en BE1)"
  racine_157 || return
  # shellcheck disable=SC2016
  dans_racine "$W/version-b.out" 60 "$B1/miroir" - bash -c 'mmdebstrap --version; tar --version | head -n 1; dpkg-query -W -f "\${Package} \${Version}\n" tar apt dpkg sqv; echo "_apt : $(getent passwd _apt | cut -d: -f3)"'
  sed 's/^/  | /' "$W/version-b.out"
  attendu "E2 b : outils égaux à ceux de BE1 (version-b.out)" "$(cmp -s "$W/version-b.out" "$B1/version-b.out" && echo oui || echo non)" oui
  attendu "V1 b : mmdebstrap" "$(grep -m1 '^mmdebstrap ' "$W/version-b.out")" "mmdebstrap 1.5.7"
  construire b --keyring=/trousseau-be1
  attendu "V1 b : code de mmdebstrap" "$CODE" 0
  for cote in a1 a2 b; do test -s "$W/tars/$cote.tar" || { arret "tar absent : $cote"; return; }; done
  echo "## V2 et V3 : en-têtes écrits à la main, ./dev"
  for cote in a1 a2 b; do
    dev_tar "$W/tars/$cote.tar" > "$W/dev-$cote.txt"; sed "s/^/  $cote | /" "$W/dev-$cote.txt"
    attendu "V2 $cote : première entrée (« . » pour ./ ; « ./dev » en BE1)" "$(grep -m1 '^première entrée' "$W/dev-$cote.txt" | sed 's/.*: //')" .
    attendu "V3 $cote : entrée ./dev en dossier" "$(grep -c '^./dev : type dossier' "$W/dev-$cote.txt")" 1
    attendu "V3 $cote : entrées sous ./dev/" "$(grep -m1 '^entrées sous ./dev/' "$W/dev-$cote.txt" | sed 's/.*: //')" 0
  done
  echo "## V6 status de dpkg et /usr"
  for cote in a1 a2 b; do
    outil statut "$W/tars/$cote.tar" > "$W/statut-$cote.txt"
    comm -3 <(triples_liste) "$W/statut-$cote.txt" | sed "s/^/  écart $cote : /" | head -n 20
    attendu "V6 $cote : status = chroot-noble.txt (différence symétrique)" "$(comm -3 <(triples_liste) "$W/statut-$cote.txt" | wc -l)" 0
    outil usr "$W/tars/$cote.tar" > "$W/usr-$cote.txt"; echo "  $cote : $(paste -sd' ' "$W/usr-$cote.txt")"
  done
  attendu "V6 même état de /usr (a1, a2, b)" "$(cat "$W/usr-a1.txt" "$W/usr-a2.txt" "$W/usr-b.txt" | sort | uniq -c | awk '$1 != 3' | wc -l)" 0
  echo "## V4 témoin et V5 levier"
  for cote in a1 a2 b; do echo "  $cote.tar : $(stat -c %s "$W/tars/$cote.tar") octets, sha256 $(h256 "$W/tars/$cote.tar")"; done
  attendu "V4 sha256 a1 = sha256 a2" "$(h256 "$W/tars/a1.tar")" "$(h256 "$W/tars/a2.tar")"
  ha=$(h256 "$W/tars/a1.tar"); hb=$(h256 "$W/tars/b.tar")
  attendu "V5 sha256 a1 = sha256 b (levier)" "$([ "$ha" = "$hb" ] && echo égaux || echo différents)" égaux
  if [ "$ha" != "$hb" ]; then
    echo "  premier octet différent (a1, b) : $(cmp "$W/tars/a1.tar" "$W/tars/b.tar" 2>&1 | head -n 1 | sed 's/^[^ ]* [^ ]* //')"
    outil diff "$W/tars/a1.tar" "$W/tars/b.tar" > "$W/diff-a1-b.txt"; sed 's/^/  /' "$W/diff-a1-b.txt"
  fi
  if [ "$(h256 "$W/tars/a1.tar")" != "$(h256 "$W/tars/a2.tar")" ]; then
    echo "## témoin en écart : diff par entrée (a1, a2)"
    outil diff "$W/tars/a1.tar" "$W/tars/a2.tar" | sed 's/^/  /'
  fi
  echo "## V7 diff par entrée : a1 de BE1 (a) contre a1 de BE1b (b)"
  outil diff "$B1/tars/a1.tar" "$W/tars/a1.tar" > "$W/diff-be1-be1b.txt"; sed 's/^/  /' "$W/diff-be1-be1b.txt"
  attendu "V7 entrées seulement dans a, seulement dans b ou différentes, hors de ./dev" "$(grep -E '^  (seulement a|seulement b|différente) : ' "$W/diff-be1-be1b.txt" | grep -cvE ' : \./dev( |/|$)')" 0
  attendu "V7 liste non tronquée" "$(grep -c '^  … ' "$W/diff-be1-be1b.txt")" 0
  echo "bilan : banc complet (V1 à V7 atteints)"
}

effacer() { # racines de l'étape, à toute sortie
  local r
  for r in "${RACINES[@]}"; do
    [ -e "$r" ] || continue
    case $r in "$HOME"/.cache/supply-chain-poc/16/u24-be1b/racine-*) unshare --map-auto --map-root-user find "$r" -delete || echo "  find : code $?" ;; esac
  done
}

debut=$(date -u +%FT%TZ)
avant=$(git status --porcelain | sort)
mkdir -p "$W"
REP=$C16/u24-be1b-repere
touch "$REP"
T=$(mktemp -p "$C16" u24-be1b-brut.XXXXXX)
trap 'effacer' EXIT
{
  echo "# u24-be1b.sh, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum "$0" | cut -c1-16), outils $(sha256sum "$OUTILS" | cut -c1-16)"
  echo "  place libre de /home au début : $(df -B1 --output=avail "$HOME" | tail -n 1) octets"
  etape
  if [ "${#RACINES[@]}" -gt 0 ]; then
    echo "## V8 racines de l'étape : effacement"
    effacer
    restantes=0; for r in "${RACINES[@]}"; do [ ! -e "$r" ] || restantes=$((restantes + 1)); done
    attendu "V8 racines de l'étape effacées" "$restantes" 0
  fi
  echo "## traces (V8)"
  autres=$(find "$C16" -type f -newer "$REP" -not -path "$W/*" -not -path "$T" 2> /dev/null | wc -l)
  attendu "V8 fichiers écrits sous 16/, hors de 16/u24-be1b et du journal brut" "$autres" 0
  attendu "V8 chemins de 06/lintian/chroot plus récents que le repère" "$(ns find "$LINTIAN" -newer "$REP" 2> /dev/null | wc -l)" 0
  nouveaux=$(comm -13 <(printf '%s\n' "$avant") <(git status --porcelain | sort) | awk '{print $2}' | paste -sd' ')
  echo "dépôt, nouveaux chemins : ${nouveaux:-aucun}"
  echo "  place occupée par 16/u24-be1b : $(du -sb "$W" | cut -f1) octets ; place libre de /home à la fin : $(df -B1 --output=avail "$HOME" | tail -n 1) octets"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
find "$REP" -delete
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# fin $(date -u +%FT%TZ), code $c" >> "$J"
cat "$J"
exit $c
