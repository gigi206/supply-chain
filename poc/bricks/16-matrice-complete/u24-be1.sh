#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon BE1 : moitié chroot du banc d'égalité, forme A. Prédictions S1, S2, R1, E1, F1, F2, A1, L1,
# U1, W1, X1 à X4, N1 : resultats/u24-be1-predictions.md (a43f0ba0, retouché en 1d924d6e). Accord nommé : « Autoriser A
# (Reco.) », question 2026-12-11T18:26:24Z, réponse 18:58:07Z (journal de la session) ; reprises locales incluses, aucune
# reprise réseau.
#   simulation  hors réseau : copie neuve de 06/lintian/chroot (mmdebstrap 1.5.7, apt 3.0.3, sqv), trousseau de l'image copié
#               (empreintes contre I6), mmdebstrap --simulate --variant=buildd --keyring sur les index de L1 (miroir de
#               16/u24-l1, sans .deb) ; liste simulée contre ubuntu2404/chroot-noble.txt (S1, S2) ; téléchargement admis
#               seulement si S1 et S2 tiennent
#   reseau      snapshot.ubuntu.com seul, une seule fois : .deb de chroot-noble.txt absents des caches 16/u24-l1/paquets et
#               16/u24-node-n3 (sha256) ; plafond (130 fichiers, 100 000 000 octets) vérifié avant toute requête ; règles de
#               L1 (curl -q, HTTPS, sans -L, une redirection vers le même hôte, arrêt sur 5xx, 000 ou taille fausse) (R1)
#   local       hors réseau : miroir file:// d'un seul arbre (dists de L1, 132 .deb sous pool/main) ; côté 1.4.3 deux fois
#               (racine neuve de la couche 245c91b0, amorce installée par la commande de construire-builder, mmdebstrap réel
#               --mode=root --variant=buildd --format=tar, crochet file-mirror-automount et crochets de la tâche bookworm) ;
#               côté 1.5.7 une fois (copie neuve de 06/lintian/chroot, même commande et --keyring) ; SOURCE_DATE_EPOCH fixe ;
#               mesures : codes, status de dpkg de chaque tar, /usr, sha256, préfixe ./dev, reste, diff par entrée
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-be1, du journal brut (effacé après le filtrage) et du journal.
# 06/lintian/chroot n'est que lu (copié). Le status de dpkg n'est jamais écrit au journal (lignes Maintainer). Ni kubectl, ni
# ssh, ni VM, ni Zot, ni sudo.
# Usage (racine du dépôt) : ACCORD="Autoriser A (Reco.)" bash poc/bricks/16-matrice-complete/u24-be1.sh simulation|reseau|local
set -uo pipefail
export LC_ALL=C
umask 022
E=${1:-}
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-be1
L1W=$C16/u24-l1
U24=$C16/u24
N3P=$C16/u24-node-n3/paquets
LINTIAN=$HOME/.cache/supply-chain-poc/06/lintian/chroot
COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
MD5_MM157=b702f80beb6005a3f2b88a43e4080dce
LISTE=$R/ubuntu2404/chroot-noble.txt
AMORCE=$R/ubuntu2404/amorce-noble.txt
OUTILS=$R/u24-be1-outils.py
J=$R/resultats/u24-be1-$E.log
SNAP=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
UA='User-Agent: releve-sante-poc'
SDE=1796860800
SUITES="noble noble-security"
COMPOSANTS="main universe"
I6="790BC7277767219C42C86F933B4FE6ACC0B21F32 843938DF228D22F7B3742BC0D94AA3F0EFE21092 F6ECB3762474EDA9D21B7022871920D1991BC93C"
SIGNATAIRE=F6ECB3762474EDA9D21B7022871920D1991BC93C
MAX_FICHIERS=130
MAX_OCTETS=100000000
[ "${ACCORD:-}" = "Autoriser A (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
case $E in
  simulation) test ! -e "$W/paquets" || { echo "téléchargement déjà fait : $W/paquets"; exit 1; }
              test -d "$L1W/miroir/dists" || { echo "miroir de L1 absent"; exit 1; } ;;
  reseau) grep -qx 'bilan : téléchargement admis' "$R/resultats/u24-be1-simulation.log" 2>/dev/null || { echo "simulation non admise"; exit 1; }
          test ! -e "$W/paquets" || { echo "existe déjà : $W/paquets"; exit 1; } ;;
  local) grep -qx 'bilan : paquets complets' "$R/resultats/u24-be1-reseau.log" 2>/dev/null || { echo "paquets incomplets"; exit 1; }
         test ! -e "$W/tars" || { echo "existe déjà : $W/tars"; exit 1; }
         test ! -e "$W/miroir" || { echo "existe déjà : $W/miroir"; exit 1; } ;;
  *) echo "étape inconnue : $E"; exit 1 ;;
esac
for x in "$COUCHE" "$LISTE" "$AMORCE" "$OUTILS" "$LINTIAN/usr/bin/mmdebstrap" "$U24/noble/InRelease" "$U24/noble-security/InRelease"; do
  test -s "$x" || { echo "entrée absente : $x"; exit 1; }
done
N=0; KO=0; ARRET=0; RAC=; RACINES=()
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); ARRET=1; }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
outil() { python3 -I "$OUTILS" "$@"; }
inrel() { awk -v f="$2" '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == f {print $1, $2}' "$1"; }
inst() { # sortie d'apt : « nom version architecture » des lignes Inst, triée, sans doublon
  awk '$1 == "Inst" {n = $2; sub(/:.*/, "", n); v = ""; a = ""
         for (i = 3; i <= NF; i++) if (substr($i, 1, 1) == "(") { v = substr($i, 2); break }
         if (match($0, /\[[a-z0-9]+\]\)/)) a = substr($0, RSTART + 1, RLENGTH - 3)
         print n, v, a}' "$1" | sort -u
}
triples_liste() { awk '{print $1, $2, $3}' "$LISTE" | sort -u; }
reseau_vu() { # fichier de sortie, libellé : interfaces et lignes http(s) (A1, S1)
  attendu "$3 $2 : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$1" | sed 's/.*: //')" lo
  attendu "$3 $2 : lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$1")" 0
}
nouvelle_racine() { # nom : dossier neuf dans RAC, noté pour l'effacement
  RAC=$(mktemp -d -p "$W" "racine-$E-$1.XXXXXX"); RACINES+=("$RAC")
}
racine_image() { # racine neuve de la couche de l'image
  nouvelle_racine image
  ns tar -xf "$COUCHE" -C "$RAC" --exclude='./dev/*' --exclude='dev/*' || { arret "extraction de la racine de l'image"; return 1; }
  # La couche n'a pas d'entrée ./ : sans ce chmod, la racine garderait le 0700 de mktemp (apt hors bac à sable, lu en L1)
  chmod 755 "$RAC"
  echo "racine de l'image extraite : ${RAC##*/}, $(ns find "$RAC" -xdev | wc -l) entrées, mode $(stat -c %a "$RAC")"
}
racine_157() { # copie neuve du chroot lintian, contrôles de version, trousseau copié dedans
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
  [ ! -e "$W/trousseau" ] || find "$W/trousseau" -delete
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
  sed 's/^/  empreinte : /' "$W/trousseau-empreintes.txt"
  fp=$(comm -23 "$W/trousseau-empreintes.txt" <(printf '%s\n' $I6 | sort) | wc -l)
  attendu "E1 empreintes hors de I6" "$fp" 0
  attendu "E1 signataire des InRelease présent" "$(grep -cx "$SIGNATAIRE" "$W/trousseau-empreintes.txt")" 1
}
# Espace de noms sans réseau : /dev, /proc, miroir et paquets en lecture seule, puis commande dans le chroot. $1 = sortie,
# $2 = délai (s), $3 = miroir, $4 = paquets (ou -), le reste = commande. L'entrée standard est /dev/null.
dans_racine() {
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
# Crochets de la tâche bookworm (debian12/taches/construire-builder.yaml, fonction mm, lignes 159 à 165), suite et sources de
# noble ; sources.list final sur l'instantané de T
# shellcheck disable=SC2016  # les $1 des crochets sont ceux de mmdebstrap (racine du chroot)
CROCHETS=(--hook-dir=/usr/share/mmdebstrap/hooks/file-mirror-automount
  --customize-hook='echo sbuild > "$1/etc/hostname"'
  --customize-hook=': > "$1/etc/resolv.conf"'
  --customize-hook="printf '%s\n' 'deb [check-valid-until=no] $SNAP noble main universe' 'deb [check-valid-until=no] $SNAP noble-security main universe' > \"\$1/etc/apt/sources.list\""
  --customize-hook="cd \"\$1\" && { rmdir -p 'miroir' 2> /dev/null || echo 'W: points de montage du miroir non retirés'; }")

etape_simulation() {
  echo "## E1 trousseau de l'image"
  trousseau
  [ "$KO" = 0 ] || { arret "trousseau différent de I6 : rien n'est simulé"; return; }
  echo "## E0 copie du 1.5.7"
  racine_157 || return
  dans_racine "$W/outils-157.out" 60 "$L1W/miroir" - bash -c 'mmdebstrap --version; apt-get --version | head -n 1; dpkg-query -W -f "\${Package} \${Version}\n" sqv tar dpkg apt; echo "_apt : $(getent passwd _apt | cut -d: -f3)"'
  sed 's/^/  | /' "$W/outils-157.out"
  attendu "E0 mmdebstrap" "$(grep -m1 '^mmdebstrap ' "$W/outils-157.out")" "mmdebstrap 1.5.7"
  attendu "E0 sqv" "$(awk '$1 == "sqv" {print $2}' "$W/outils-157.out")" 1.3.0-3+b2
  echo "## S1 et S2 : mmdebstrap --simulate 1.5.7, --variant=buildd, --keyring, index de L1"
  local rs
  dans_racine "$W/sim-157.out" 1200 "$L1W/miroir" - mmdebstrap --simulate --mode=root --variant=buildd --keyring=/trousseau-be1 --debug noble /tmp/cible-chroot "${SOURCES[@]}"; rs=$?
  reseau_vu "$W/sim-157.out" simulation S1
  grep -E '^(W:|E:)' "$W/sim-157.out" | head -n 20 | sed 's/^/  | /'
  attendu "S1 lignes NO_PUBKEY ou refus de signature" "$(grep -ciE 'NO_PUBKEY|not signed|signatures couldn.t be verified|is not signed' "$W/sim-157.out")" 0
  attendu "S1 code de la simulation" "$rs" 0
  [ "$rs" = 0 ] || { tail -n 30 "$W/sim-157.out"; arret "simulation 1.5.7"; return; }
  echo "  lignes Inst : $(grep -c '^Inst ' "$W/sim-157.out")"
  inst "$W/sim-157.out" > "$W/sim-157-triples.txt"
  attendu "S2 noms uniques dans la liste simulée" "$(awk '{print $1}' "$W/sim-157-triples.txt" | sort | uniq -d | wc -l)" 0
  comm -3 <(triples_liste) "$W/sim-157-triples.txt" | sed 's/^/  écart : /' | head -n 40
  attendu "S2 liste simulée par 1.5.7 = chroot-noble.txt (différence symétrique)" "$(comm -3 <(triples_liste) "$W/sim-157-triples.txt" | wc -l)" 0
  attendu "S2 paquets simulés" "$(wc -l < "$W/sim-157-triples.txt")" "$(wc -l < "$LISTE")"
  echo "## compte des .deb à télécharger (hors ligne)"
  manquants > "$W/manquants-simulation.txt"
  attendu "S3 .deb absents des caches (fichiers)" "$(wc -l < "$W/manquants-simulation.txt")" 122
  attendu "S3 .deb absents des caches (octets)" "$(awk '{s += $5} END {print s + 0}' "$W/manquants-simulation.txt")" 91857784
  if [ "$KO" = 0 ]; then echo "bilan : téléchargement admis"; else echo "bilan : téléchargement NON admis"; fi
}

manquants() { # lignes de la liste dont le .deb n'est pas dans les caches (par sha256) ; « sha256 chemin » des présents dans $W/caches.txt
  local f
  : > "$W/caches.txt"
  for f in "$L1W"/paquets/*.deb "$N3P"/*.deb; do [ -s "$f" ] && echo "$(h256 "$f") $f" >> "$W/caches.txt"; done
  awk 'NR == FNR {k[$1]; next} !($4 in k)' "$W/caches.txt" "$LISTE"
}

etape_reseau() {
  local n o h z p f c l lh u
  manquants > "$W/manquants.txt"
  n=$(wc -l < "$W/manquants.txt"); o=$(awk '{s += $5} END {print s + 0}' "$W/manquants.txt")
  echo "  en cache : $(( $(wc -l < "$LISTE") - n )) paquets de la liste"
  echo "## plafond : $n fichiers, $o octets (au plus $MAX_FICHIERS et $MAX_OCTETS)"
  { [ "$n" -le "$MAX_FICHIERS" ] && [ "$o" -le "$MAX_OCTETS" ]; } || { arret "plafond dépassé : aucune requête"; return; }
  mkdir "$W/paquets"
  : > "$W/hotes.txt"; : > "$W/codes.tsv"; : > "$W/curl-err.txt"
  echo "## requêtes"
  while read -r p _ _ h z f; do
    [ "$ARRET" = 0 ] || { printf '%s\tnon tentée\n' "$p" >> "$W/codes.tsv"; continue; }
    u=$SNAP/$f; o=$W/paquets/${f##*/}
    echo "${u#https://}" | cut -d/ -f1 >> "$W/hotes.txt"
    c=000
    for essai in 1 2; do
      read -r c l < <(curl -q -sS --proto '=https' --max-time 300 -H "$UA" -o "$o" -w '%{http_code} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt" < /dev/null || echo "000 -")
      case $c in
        3??) [ "$essai" = 1 ] || { echo "  $p : seconde redirection, non suivie"; break; }
             lh=${l#https://}; lh=${lh%%/*}
             if [ "${l#https://}" != "$l" ] && [ "$lh" = snapshot.ubuntu.com ]; then echo "$lh" >> "$W/hotes.txt"; u=$l; echo "  $p : $c vers le même hôte, suivie une fois"
             else echo "  $p : $c vers ${lh:-?}, non suivie"; break; fi ;;
        *) break ;;
      esac
    done
    printf '%s\t%s\n' "$p" "$c" >> "$W/codes.tsv"
    if [ "$c" != 200 ]; then
      [ ! -e "$o" ] || mv -f "$o" "$o.corps-$c"
      arret "$p a rendu $c : aucune reprise réseau"
      continue
    fi
    [ "$(stat -c %s "$o")" = "$z" ] || { arret "$p de taille fausse"; continue; }
    [ "$(h256 "$o")" = "$h" ] || { arret "$p : sha256 différent de la liste"; continue; }
  done < "$W/manquants.txt"
  echo "## R1"
  attendu "R1 requêtes en 200" "$(awk -F'\t' '$2 == 200' "$W/codes.tsv" | wc -l)" "$n"
  attendu "R1 .deb conformes à la liste (taille et sha256)" "$(while read -r _ _ _ h z f; do [ -s "$W/paquets/${f##*/}" ] && [ "$(stat -c %s "$W/paquets/${f##*/}")" = "$z" ] && [ "$(h256 "$W/paquets/${f##*/}")" = "$h" ] && echo x; done < "$W/manquants.txt" | wc -l)" "$n"
  attendu "R1 hôtes vus (noms, pas connexions prouvées)" "$(sort -u "$W/hotes.txt" | paste -sd' ')" snapshot.ubuntu.com
  echo "  erreurs de curl : $(grep -c . "$W/curl-err.txt") ligne(s)"
  echo "  octets reçus : $(find "$W/paquets" -name '*.deb' -printf '%s\n' | awk '{s += $1} END {print s + 0}')"
  if [ "$KO" = 0 ]; then echo "bilan : paquets complets"; else echo "bilan : paquets INCOMPLETS"; fi
}

construire() { # côté nom : mmdebstrap réel dans RAC, tar dans $W/tars/<nom>.tar ; code dans CODE
  local nom=$1; shift
  dans_racine "$W/mm-$nom.out" 1800 "$W/miroir" - env SOURCE_DATE_EPOCH=$SDE mmdebstrap --mode=root --variant=buildd --format=tar \
    "$@" "${CROCHETS[@]}" noble "/tmp/$nom.tar" "${SOURCES[@]}"; CODE=$?
  reseau_vu "$W/mm-$nom.out" "$nom" A1
  echo "  avertissements « unsandboxed » : $(grep -c 'unsandboxed' "$W/mm-$nom.out")"
  grep -E '^(W:|E:)|bind-mounting|unmounting|points de montage|havemknod|mknod' "$W/mm-$nom.out" | sort | uniq -c | head -n 20 | sed 's/^/  | /'
  if [ "$CODE" = 0 ] && ns test -s "$RAC/tmp/$nom.tar"; then
    ns mv "$RAC/tmp/$nom.tar" "$W/tars/$nom.tar"
    echo "  $nom.tar : $(stat -c %s "$W/tars/$nom.tar") octets, sha256 $(h256 "$W/tars/$nom.tar")"
  else
    tail -n 40 "$W/mm-$nom.out" | sed 's/^/  | /'
  fi
}

etape_local() {
  echo "## E1 entrées"
  local ok=0 h f fichiers=() n s c ip l x
  manquants > "$W/manquants-local.txt"
  attendu "E1 .deb téléchargés : manquants des caches égaux à ceux de reseau" "$(cmp -s "$W/manquants.txt" "$W/manquants-local.txt" && echo oui || echo non)" oui
  mkdir -p "$W/miroir"
  cp -a "$L1W/miroir/dists" "$W/miroir/dists"
  for s in $SUITES; do
    attendu "E1 $s : InRelease du miroir égal au relevé" "$(h256 "$W/miroir/dists/$s/InRelease")" "$(h256 "$U24/$s/InRelease")"
    for c in $COMPOSANTS; do for f in Packages Packages.xz; do
      ip=$W/miroir/dists/$s/$c/binary-amd64; l=$(inrel "$U24/$s/InRelease" "$c/binary-amd64/$f")
      attendu "E1 $s/$c/$f (InRelease)" "$(h256 "$ip/$f") $(stat -c %s "$ip/$f")" "$l"
      attendu "E1 $s/$c/$f by-hash" "$(h256 "$ip/by-hash/SHA256/${l% *}")" "${l% *}"
    done; done
  done
  while read -r _ _ _ h _ f; do
    mkdir -p "$W/miroir/${f%/*}"
    x=$(awk -v h="$h" '$1 == h {print $2; exit}' "$W/caches.txt")
    [ -n "$x" ] || x=$W/paquets/${f##*/}
    cp "$x" "$W/miroir/$f"
    [ "$(h256 "$W/miroir/$f")" = "$h" ] && ok=$((ok + 1))
  done < "$LISTE"
  chmod -R a+rX "$W/miroir"
  attendu "E1 .deb du miroir revérifiés (sha256 de la liste)" "$ok" "$(wc -l < "$LISTE")"
  trousseau
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est bâti"; return; }
  mkdir -p "$W/tars"
  n=0
  while read -r _ _ _ h _ f; do
    [ "$(h256 "$L1W/paquets/${f##*/}")" = "$h" ] && n=$((n + 1)); fichiers+=("/paquets/${f##*/}")
  done < "$AMORCE"
  attendu "E1 .deb de l'amorce revérifiés" "$n" "$(wc -l < "$AMORCE")"
  local cote
  for cote in a1 a2; do
    echo "## côté 1.4.3 : $cote"
    racine_image || return
    dans_racine "$W/amorce-$cote.out" 180 "$W/miroir" "$L1W/paquets" apt-get install -y --no-install-recommends "${fichiers[@]}"
    attendu "F1 $cote : code de l'installation de l'amorce" "$(grep -m1 '^code de la commande' "$W/amorce-$cote.out" | sed 's/.*: //')" 0
    # shellcheck disable=SC2016
    dans_racine "$W/version-$cote.out" 60 "$W/miroir" - bash -c 'mmdebstrap --version; tar --version | head -n 1; dpkg-query -W -f "\${Package} \${Version}\n" tar apt dpkg; echo "_apt : $(getent passwd _apt | cut -d: -f3)"'
    sed 's/^/  | /' "$W/version-$cote.out"
    attendu "F1 $cote : mmdebstrap" "$(grep -m1 '^mmdebstrap ' "$W/version-$cote.out")" "mmdebstrap 1.4.3"
    construire "$cote"
    attendu "F1 $cote : code de mmdebstrap" "$CODE" 0
  done
  echo "## côté 1.5.7 : b (--keyring en plus, seul écart de commande)"
  racine_157 || return
  # shellcheck disable=SC2016
  dans_racine "$W/version-b.out" 60 "$W/miroir" - bash -c 'mmdebstrap --version; tar --version | head -n 1; dpkg-query -W -f "\${Package} \${Version}\n" tar apt dpkg sqv; echo "_apt : $(getent passwd _apt | cut -d: -f3)"'
  sed 's/^/  | /' "$W/version-b.out"
  construire b --keyring=/trousseau-be1
  attendu "F2 b : code de mmdebstrap" "$CODE" 0
  for cote in a1 a2 b; do test -s "$W/tars/$cote.tar" || { arret "tar absent : $cote"; return; }; done
  echo "## L1 status de dpkg de chaque tar"
  for cote in a1 a2 b; do
    outil statut "$W/tars/$cote.tar" > "$W/statut-$cote.txt"
    comm -3 <(triples_liste) "$W/statut-$cote.txt" | sed "s/^/  écart $cote : /" | head -n 20
    attendu "L1 $cote : status = chroot-noble.txt (différence symétrique)" "$(comm -3 <(triples_liste) "$W/statut-$cote.txt" | wc -l)" 0
  done
  echo "## U1 /usr"
  for cote in a1 a2 b; do outil usr "$W/tars/$cote.tar" > "$W/usr-$cote.txt"; echo "  $cote : $(paste -sd' ' "$W/usr-$cote.txt")"; done
  attendu "U1 même état de /usr (a1, a2, b)" "$(cat "$W/usr-a1.txt" "$W/usr-a2.txt" "$W/usr-b.txt" | sort | uniq -c | awk '$1 != 3' | wc -l)" 0
  echo "## W1 témoin"
  attendu "W1 sha256 a1 = sha256 a2" "$(h256 "$W/tars/a1.tar")" "$(h256 "$W/tars/a2.tar")"
  echo "## X1 à X4"
  local ha hb
  ha=$(h256 "$W/tars/a1.tar"); hb=$(h256 "$W/tars/b.tar")
  attendu "X1 sha256 de a1 et de b différents (lu)" "$([ "$ha" != "$hb" ] && echo différents || echo égaux)" différents
  outil prefixe "$W/tars/a1.tar" "$W/tars/b.tar" > "$W/prefixe.txt"; sed 's/^/  | /' "$W/prefixe.txt"
  attendu "X2 entrées ./dev dans le préfixe" "$(grep -m1 '^entrées ./dev' "$W/prefixe.txt")" "entrées ./dev (a) : 15 ; (b) : 15"
  attendu "X2 noms égaux" "$(grep -m1 '^noms égaux' "$W/prefixe.txt" | sed 's/.*: //')" oui
  attendu "X2 octets différents hors somme, magique et version" "$(grep -m1 '^octets différents ailleurs' "$W/prefixe.txt" | sed 's/.*: //')" 0
  attendu "X2 bloc 16 hors de ./dev" "$(grep -m1 '^bloc 16' "$W/prefixe.txt" | sed 's/.*: //')" "oui oui"
  local ra rb
  ra=$(outil reste "$W/tars/a1.tar"); rb=$(outil reste "$W/tars/b.tar")
  echo "  reste a1 : $ra ; reste b : $rb"
  attendu "X3 reste sans le préfixe : a1 = b" "$([ "$ra" = "$rb" ] && echo égaux || echo différents)" égaux
  echo "  premier octet différent des restes : $(cmp <(tail -c +7681 "$W/tars/a1.tar") <(tail -c +7681 "$W/tars/b.tar") 2>&1 | head -n 1 | sed 's/^[^ ]* [^ ]* //')"
  echo "## X4 diff par entrée (a1, b)"
  outil diff "$W/tars/a1.tar" "$W/tars/b.tar" > "$W/diff-a1-b.txt"; sed 's/^/  /' "$W/diff-a1-b.txt"
  attendu "X4 entrées sous usr/ différentes" "$(awk '$1 == "famille" && $2 == "usr" {print $4}' "$W/diff-a1-b.txt")" ""
  if ! [ "$(h256 "$W/tars/a1.tar")" = "$(h256 "$W/tars/a2.tar")" ]; then
    echo "## témoin en écart : diff par entrée (a1, a2)"
    outil diff "$W/tars/a1.tar" "$W/tars/a2.tar" | sed 's/^/  /'
  fi
  echo "bilan : banc complet (X1 à X4 atteints)"
}

effacer() { # racines de l'étape, à toute sortie
  local r
  for r in "${RACINES[@]}"; do
    [ -e "$r" ] || continue
    case $r in "$HOME"/.cache/supply-chain-poc/16/u24-be1/racine-*) unshare --map-auto --map-root-user find "$r" -delete || echo "  find : code $?" ;; esac
  done
}

debut=$(date -u +%FT%TZ)
avant=$(git status --porcelain | sort)
mkdir -p "$W"
REP=$C16/u24-be1-repere-$E
touch "$REP"
T=$(mktemp -p "$C16" u24-be1-brut.XXXXXX)   # journal brut, effacé après le filtrage
trap 'effacer' EXIT
{
  echo "# u24-be1.sh $E, $debut, $(git rev-parse --short=8 HEAD), script $(sha256sum "$0" | cut -c1-16), outils $(sha256sum "$OUTILS" | cut -c1-16)"
  case $E in simulation) etape_simulation ;; reseau) etape_reseau ;; local) etape_local ;; esac
  if [ "${#RACINES[@]}" -gt 0 ]; then
    echo "## N1 racines de l'étape : effacement"
    effacer
    restantes=0; for r in "${RACINES[@]}"; do [ ! -e "$r" ] || restantes=$((restantes + 1)); done
    attendu "N1 racines de l'étape effacées" "$restantes" 0
  fi
  echo "## traces (N1)"
  autres=$(find "$C16" -type f -newer "$REP" -not -path "$W/*" -not -path "$T" 2> /dev/null | wc -l)
  attendu "N1 fichiers écrits sous 16/, hors de 16/u24-be1 et du journal brut" "$autres" 0
  nouveaux=$(comm -13 <(printf '%s\n' "$avant") <(git status --porcelain | sort) | awk '{print $2}' | paste -sd' ')
  echo "dépôt, nouveaux chemins : ${nouveaux:-aucun}"
  echo "## bilan : $N cas, $KO écart(s) ; début $debut, fin $(date -u +%FT%TZ)"
} > "$T" 2>&1
find "$REP" -delete
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' "$T" > "$J"
find "$T" -delete
c=0; grep -q '^KO   \|^ARRÊT' "$J" && c=1
echo "# fin $(date -u +%FT%TZ), code $c" >> "$J"
cat "$J"
exit $c
