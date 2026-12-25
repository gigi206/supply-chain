#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon L2 : verrou noble, résolu par l'apt 2.8.4 du chroot de noble, hors ligne, sur l'hôte.
# Prédictions LU-1 à LU-13 : resultats/u24-l2-predictions.md. Écrit d'après d12-l2.sh, avec le même outil (d12-l2-outils.py).
# Accord du 18/11 (lancements locaux sans réseau, sudo ni cluster) : rien n'est tiré du vrai Zot, le chroot vient de BE1b
#   (835c2f4a, « chroot sans Go amont » du journal de B). Écrit après les prédictions, commité, relu, puis lancé.
# Ce que sbuild 0.85.7 passe à apt, en une seule étape (16/u24-sb085) : Conf.pm 968 (build-essential:native, fakeroot:native),
#   Build.pm 828 à 831 (dumb-init en mode unshare) et 847 à 868 (un seul install_deps), ResolverBase.pm 1157 à 1174 (:native
#   retiré en build natif), 851 à 868 (Install-Recommends à false). « apt-get satisfy » tient lieu du paquet factice.
# Pas de témoin trixie : la graine n'est plus en cache (dit dans les prédictions).
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-l2 (effacé à la fin, même en échec), du journal et du verrou.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-l2.sh
#   (journal : resultats/u24-l2.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C=$HOME/.cache/supply-chain-poc/16
W=$C/u24-l2
J=$R/resultats/u24-l2.log
V=$R/ubuntu2404/verrou-deb.txt
LISTE=$R/ubuntu2404/chroot-noble.txt
JB=$R/resultats/u24-b-build.log
OUT="python3 -I $R/d12-l2-outils.py"
TAR=$C/u24-be1b/tars/a1.tar
CTRL=$R/ubuntu2404/packaging/debian/control
CHLOG=$R/debian12/packaging/debian/changelog
NO=$C/u24/noble
SE=$C/u24/noble-security
SRC_N="deb [check-valid-until=no] file:///miroir noble main universe"
SRC_S="deb [check-valid-until=no] file:///miroir noble-security main universe"
SRC_FERME="deb [trusted=yes] file:///depot-ferme ./"
BASE="build-essential, fakeroot, dumb-init"
EXCLUS='^(apt|libapt-pkg6\.0t64|gpgv|ubuntu-keyring|golang-.*|nodejs|libnode.*)$'
SEUIL_MO=4000
for x in "$J" "$W" "$V"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
IDX=("$NO/main/Packages.xz" "$NO/universe/Packages.xz" "$SE/main/Packages.xz" "$SE/universe/Packages.xz")
for x in "$LISTE" "$JB" "$TAR" "$CTRL" "$CHLOG" "$NO/InRelease" "$SE/InRelease" "${IDX[@]}"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
N=0; KO=0; ECARTS=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
mesure() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu $3)"; ECARTS=$((ECARTS + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
xz_attendu() { awk -v f="$2/binary-amd64/Packages.xz" '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == f {print $1, $2}' "$1"; }
ns() { unshare --map-auto --map-root-user "$@"; }
dans() { # racine commande… : dans le chroot, espace sans réseau ; première ligne : interfaces de l'espace
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; shift
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp "$@"' _ "$@"
}
miroir() { # racine suite dossier : la suite dans l'arbre unique /miroir, main et universe, avec les copies by-hash
  local r=$1 s=$2 d=$3 c m l
  ns mkdir -p "$r/miroir/dists/$s"
  ns cp "$d/InRelease" "$r/miroir/dists/$s/InRelease"
  for c in main universe; do
    m=$r/miroir/dists/$s/$c/binary-amd64
    l=$(xz_attendu "$d/InRelease" "$c")
    ns mkdir -p "$m/by-hash/SHA256"
    ns cp "$d/$c/Packages.xz" "$m/Packages.xz"
    ns cp "$d/$c/Packages.xz" "$m/by-hash/SHA256/${l% *}"
  done
  ns chmod -R a+rX "$r/miroir"
}
depot_ferme() { # racine liste index… : dépôt plat (Packages, Release) des seules strophes de la liste
  local r=$1 l=$2; shift 2
  $OUT depot "$l" "$@" > "$W/depot-Packages" || { arret "dépôt fermé : strophes"; return 1; }
  { echo "Origin: l2"; echo "Label: l2"; echo "Suite: l2"; echo "Codename: l2"; echo "Date: Sun, 01 Nov 2026 00:00:00 UTC"
    echo "Architectures: amd64 all"; echo "SHA256:"; echo " $(h256 "$W/depot-Packages") $(stat -c %s "$W/depot-Packages") Packages"; } \
    > "$W/depot-Release"
  ns mkdir -p "$r/depot-ferme"
  ns cp "$W/depot-Packages" "$r/depot-ferme/Packages"
  ns cp "$W/depot-Release" "$r/depot-ferme/Release"
  ns chmod -R a+rX "$r/depot-ferme"
}
simuler() { # racine nom statut-dans-le-chroot apt-args sources… : apt-get update puis apt-get -s ; sortie $W/<nom>.out
  local r=$1 nom=$2 st=$3 args=$4; shift 4
  ns tee "$r/tmp/sources-$nom" > /dev/null < <(printf '%s\n' "$@")
  # shellcheck disable=SC2016
  dans "$r" sh -c 'set -e; a=/tmp/apt-$1; st=$2; args=$3
    mkdir -p $a/sources.list.d $a/preferences.d $a/state/lists/partial $a/cache/archives/partial
    : > $a/preferences; cp /tmp/sources-$1 $a/sources.list
    set -- -o Dir::Etc::SourceList=$a/sources.list -o Dir::Etc::SourceParts=$a/sources.list.d \
      -o Dir::Etc::Preferences=$a/preferences -o Dir::Etc::PreferencesParts=$a/preferences.d \
      -o Dir::State=$a/state -o Dir::State::status=$st -o Dir::Cache=$a/cache \
      -o APT::Architecture=amd64 -o Acquire::Languages=none -o APT::Sandbox::User=root -o Debug::NoLocking=1 \
      -o APT::Install-Recommends=false -q
    apt-get "$@" update
    echo "== SIMULATION"
    eval "apt-get \"\$@\" -s -y $args"' _ "$nom" "$st" "$args" > "$W/$nom.out" 2>&1
}
uris() { # racine noms-versions : apt-get download --print-uris sur les deux poches de noble, dans l'ordre du chroot
  local r=$1
  awk '{print $1 "=" $2}' "$2" | ns tee "$r/tmp/demandes" > /dev/null
  printf '%s\n' "$SRC_N" "$SRC_S" | ns tee "$r/tmp/sources-uris" > /dev/null
  # shellcheck disable=SC2016
  dans "$r" sh -c 'set -e; cd /tmp; a=/tmp/apt-uris
    mkdir -p $a/sources.list.d $a/preferences.d $a/state/lists/partial $a/cache/archives/partial
    : > $a/status; : > $a/preferences; cp /tmp/sources-uris $a/sources.list
    set -- -o Dir::Etc::SourceList=$a/sources.list -o Dir::Etc::SourceParts=$a/sources.list.d \
      -o Dir::Etc::Preferences=$a/preferences -o Dir::Etc::PreferencesParts=$a/preferences.d \
      -o Dir::State=$a/state -o Dir::State::status=$a/status -o Dir::Cache=$a/cache \
      -o APT::Architecture=amd64 -o Acquire::Languages=none -o APT::Sandbox::User=root -o Debug::NoLocking=1
    apt-get "$@" update
    echo == URI
    apt-get "$@" download --print-uris $(cat /tmp/demandes)' > "$W/uris.out" 2>&1 || { arret "--print-uris : code $?"; return 1; }
  sed -n '/^== URI$/,$p' "$W/uris.out" | grep -oE "^'file:/+miroir/pool/[^']+'" \
    | python3 -I -c 'import sys, urllib.parse; [print(urllib.parse.unquote(l.strip())) for l in sys.stdin]' \
    | sed -E "s#^'file:/+miroir/(pool/[^']+\.deb)'\$#\1#" | sort -u > "$W/uris.txt"
}
genbuildinfo() { # racine statut-dans-le-chroot nom : Installed-Build-Depends par le dpkg-genbuildinfo du chroot (--admindir)
  local r=$1 st=$2 nom=$3
  ns mkdir -p "$r/tmp/src-$nom/debian" "$r/tmp/adm-$nom"
  ns cp "$CTRL" "$CHLOG" "$r/tmp/src-$nom/debian/"
  ns cp "$r$st" "$r/tmp/adm-$nom/status"
  # debian/files factice : un .deb vide, pour que la construction binaire ait un artefact (dpkg-genbuildinfo, ligne 457)
  printf '%s\n' "sample-app_1.0.0-4_amd64.deb web optional" | ns tee "$r/tmp/src-$nom/debian/files" > /dev/null
  ns touch "$r/tmp/sample-app_1.0.0-4_amd64.deb"
  # shellcheck disable=SC2016
  dans "$r" sh -c 'cd /tmp/src-$1 && dpkg-genbuildinfo --build=any --admindir=/tmp/adm-$1 -O' _ "$nom" > "$W/gbi-$nom.out" 2> "$W/gbi-$nom.err" \
    || { tail -n 20 "$W/gbi-$nom.err"; arret "dpkg-genbuildinfo ($nom)"; return 1; }
  echo "dpkg-genbuildinfo ($nom) : lignes sur la sortie d'erreur $(grep -c . "$W/gbi-$nom.err" || true)"
  sed '1d' "$W/gbi-$nom.out" > "$W/gbi-$nom.buildinfo"
  $OUT ibd "$W/gbi-$nom.buildinfo" | sort -u > "$W/ibd-$nom.txt" || { arret "lecture de la clôture ($nom)"; return 1; }
}
lignes_upgr() { grep -cE '^(Remv |Inst [^ ]+ \[)' "$1" || true; }   # Remv, ou Inst d'un paquet déjà installé (« [ancienne version] »)
etape() { # racine nom statut-dans-le-chroot chaîne sources… : une résolution ; $W/<nom>.out et $W/<nom>.inst
  local r=$1 nom=$2 st=$3 ch=$4; shift 4
  simuler "$r" "$nom" "$st" "satisfy \"$ch\"" "$@" || { arret "$nom : code $?"; tail -n 20 "$W/$nom.out"; return 1; }
  $OUT inst "$W/$nom.out" > "$W/$nom.inst" || { arret "$nom : lecture des lignes Inst"; return 1; }
  echo "$nom ($ch) : lignes Inst $(wc -l < "$W/$nom.inst") ; Remv ou mise à niveau $(lignes_upgr "$W/$nom.out")"
}
statut_apres() { # racine statut-hôte nom-inst nom-statut : statut synthétique, copié dans le chroot sous /tmp/<nom-statut>
  $OUT statut "$2" "$W/$3.inst" "${IDX[@]}" > "$W/$4" || { arret "statut après $3"; return 1; }
  ns tee "$1/tmp/$4" > /dev/null < "$W/$4"
}
unique() { # racine préfixe sources… : l'étape unique de sbuild 0.85.7, puis la clôture sur le statut qui contient tout
  local r=$1 p=$2; shift 2
  etape "$r" "$p" /var/lib/dpkg/status "$BD, $BASE" "$@" || return 1
  attendu "LU-4 $p : lignes Remv ou mise à niveau" "$(lignes_upgr "$W/$p.out")" 0
  statut_apres "$r" "$W/statut-0" "$p" "$p-statut" || return 1
  genbuildinfo "$r" "/tmp/$p-statut" "$p" || return 1
  echo "$p : clôture $(wc -l < "$W/ibd-$p.txt") paquets"
}
nv() { awk '{print $1, $2}' "$@" | sort -u; }
separees() { # racine : build-essential, puis Build-Depends, puis fakeroot et dumb-init ; paquets installés dans $W/sep.nv
  local r=$1 n=0 st=/var/lib/dpkg/status ch
  cp "$W/statut-0" "$W/sep-statut-0"
  for ch in "build-essential" "$BD" "fakeroot, dumb-init"; do
    simuler "$r" "sep-$n" "$st" "satisfy \"$ch\"" "$SRC_N" "$SRC_S" || { tail -n 20 "$W/sep-$n.out"; return 1; }
    $OUT inst "$W/sep-$n.out" > "$W/sep-$n.inst" || return 1
    echo "séparée $n ($ch) : lignes Inst $(wc -l < "$W/sep-$n.inst") ; Remv ou mise à niveau $(lignes_upgr "$W/sep-$n.out")"
    $OUT statut "$W/sep-statut-$n" "$W/sep-$n.inst" "${IDX[@]}" > "$W/sep-statut-$((n + 1))" || return 1
    n=$((n + 1)); st=/tmp/sep-statut-$n
    ns tee "$r$st" > /dev/null < "$W/sep-statut-$n" || return 1
  done
  nv "$W/sep-0.inst" "$W/sep-1.inst" "$W/sep-2.inst" > "$W/sep.nv"
}
nettoyer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/u24-l2" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-l2" -delete || echo "  find : code $?"
  fi
  echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/u24-l2" ] && echo non || echo oui)"
}

principal() {
  echo "# Brique 16, Ubuntu 24.04, L2 : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD) ; $(unshare --version | head -1)"
  mkdir -p "$W"
  echo "## 0. entrées"
  attendu "arbre de travail propre hors 01-forgejo-sync (relevé avant le journal)" "$PROPRE" 0
  local mem; mem=$(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo)
  echo "mémoire disponible : $mem Mo ; /home : $(($(stat -f -c '%a * %S' /home) / 1048576)) Mo libres"
  attendu "mémoire disponible d'au moins $SEUIL_MO Mo" "$([ "$mem" -ge "$SEUIL_MO" ] && echo oui || echo non)" oui
  local inb cb d s c
  inb=$(grep -m1 -oE 'miroir revérifié : InRelease [0-9a-f]{64} et [0-9a-f]{64}' "$JB" | grep -oE '[0-9a-f]{64}' | paste -sd' ')
  cb=$(grep -m1 -oE 'chroot sans Go amont : sha256 [0-9a-f]{64}, [0-9]+' "$JB" | sed -E 's/.*sha256 ([0-9a-f]{64}), ([0-9]+)/\1 \2/')
  [ -n "$inb" ] && [ -n "$cb" ] || { arret "valeur vide dans le journal de B"; return; }
  attendu "LU-2 InRelease de noble et noble-security égaux au journal de B" "$(h256 "$NO/InRelease") $(h256 "$SE/InRelease")" "$inb"
  for d in "$NO" "$SE"; do
    for c in main universe; do
      attendu "LU-2 ${d##*/} $c : Packages.xz (InRelease)" "$(h256 "$d/$c/Packages.xz") $(stat -c %s "$d/$c/Packages.xz")" "$(xz_attendu "$d/InRelease" "$c")"
    done
  done
  attendu "LU-2 chroot de BE1b égal au « chroot sans Go amont » de B (sha256, octets)" "$(h256 "$TAR") $(stat -c %s "$TAR")" "$cb"
  attendu "liste du chroot : lignes" "$(wc -l < "$LISTE")" 132
  attendu "LU-8 le motif des exclus reconnaît, dans la liste du chroot" "$(awk '{print $1}' "$LISTE" | grep -E "$EXCLUS" | sort | paste -sd' ')" \
    "apt gpgv libapt-pkg6.0t64 ubuntu-keyring"
  attendu "sbuild de la racine noble (l'étape unique n'est lue que pour 0.85.7)" \
    "$(awk '$1 == "sbuild" || $1 == "libsbuild-perl" {print $1 "=" $2}' "$R/ubuntu2404/racine-noble.txt" | paste -sd' ')" "libsbuild-perl=0.85.7 sbuild=0.85.7"
  BD=$(sed -n 's/^Build-Depends: //p' "$CTRL")
  attendu "Build-Depends de noble" "$BD" "debhelper-compat (= 13)"
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est extrait"; return; }

  echo "## 1. LU-1 témoin négatif du réseau"
  local rc=0
  ns -n curl -q -sS --max-time 10 -o /dev/null https://snapshot.ubuntu.com/ > "$W/reseau.out" 2>&1 || rc=$?
  attendu "LU-1 curl vers snapshot.ubuntu.com dans un espace sans réseau : échec" "$([ "$rc" != 0 ] && echo échec || echo réussite)" échec
  echo "  code $rc : $(head -1 "$W/reseau.out")"

  echo "## 2. chroot de noble"
  s=$W/noble
  ns mkdir "$s"
  ns tar -xf "$TAR" -C "$s" --exclude='./dev/*' || { arret "extraction du chroot"; return; }
  ns cat "$s/var/lib/dpkg/status" > "$W/statut-0"
  $OUT installes "$W/statut-0" > "$W/installes.txt"
  attendu "LU-3 paquets installés" "$(wc -l < "$W/installes.txt")" 132
  attendu "LU-3 (nom, version, arch) égaux à la liste (différence)" "$(comm -3 "$W/installes.txt" <(awk '{print $1, $2, $3}' "$LISTE" | sort -u) | wc -l)" 0
  attendu "LU-3 apt et dpkg-dev" "$(awk '$1 == "apt" || $1 == "dpkg-dev" {print $1 "=" $2}' "$W/installes.txt" | paste -sd' ')" \
    "apt=2.8.4ubuntu0.1 dpkg-dev=1.22.6ubuntu6.6"
  attendu "LU-3 dpkg-genbuildinfo : option --admindir" "$(dans "$s" dpkg-genbuildinfo --help 2>&1 | grep -c -- '--admindir=' || true)" 1
  ns cat "$s/etc/apt/sources.list" > "$W/sources"
  sed 's/^/  sources.list | /' "$W/sources"
  attendu "LU-3 sources.list : deux lignes, noble puis noble-security, main universe" \
    "$(grep -c . "$W/sources") $(sed -n '1p' "$W/sources" | grep -cE ' noble main universe$') $(sed -n '2p' "$W/sources" | grep -cE ' noble-security main universe$')" "2 1 1"
  [ "$KO" = 0 ] || return

  echo "## 3. étape unique de sbuild 0.85.7, forme ouverte"
  miroir "$s" noble "$NO"; miroir "$s" noble-security "$SE"
  echo "chaîne lue : $BD, build-essential:native, fakeroot:native, dumb-init (Conf.pm 968, Build.pm 828 à 848) ; passée à apt sans :native (ResolverBase.pm 1157 à 1174)"
  unique "$s" ouverte "$SRC_N" "$SRC_S" || return
  attendu "LU-1 interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/ouverte.out" | sed 's/.*: //')" lo
  attendu "LU-4 lignes NO_PUBKEY ou « not signed »" "$(grep -ciE 'NO_PUBKEY|not signed' "$W/ouverte.out" || true)" 0
  echo "lignes Inst :"; sed 's/^/  | /' "$W/ouverte.inst"
  attendu "LU-5 nodejs ou libnode* installés" "$(awk '{print $1}' "$W/ouverte.inst" | grep -cE '^(nodejs|libnode.*)$' || true)" 0
  mesure "LU-6 nombre de lignes Inst ($(wc -l < "$W/ouverte.inst"))" "$(awk 'END {print (NR >= 28 && NR <= 42) ? "dans 28-42" : "hors 28-42"}' "$W/ouverte.inst")" "dans 28-42"
  nv "$W/ouverte.inst" > "$W/ouverte.nv"
  comm -23 "$W/ouverte.nv" "$W/ibd-ouverte.txt" > "$W/F.txt"
  mesure "LU-7 F (installés hors de la clôture)" "$(awk '{print $1 "=" $2}' "$W/F.txt" | paste -sd' ')" "dumb-init=1.2.5-3 fakeroot=1.33-1 libfakeroot=1.33-1"

  echo "## 4. verrou candidat"
  sort -u "$W/ibd-ouverte.txt" "$W/F.txt" > "$W/verrou.nv"
  uris "$s" "$W/verrou.nv" || return
  $OUT lignes "$W/verrou.nv" "$W/uris.txt" "${IDX[@]}" | sort > "$W/verrou.txt" || { arret "lignes du verrou"; return; }
  attendu "verrou : une ligne par paquet" "$(wc -l < "$W/verrou.txt")" "$(wc -l < "$W/verrou.nv")"
  attendu "LU-8 paquets exclus dans le verrou" "$(awk '{print $1}' "$W/verrou.txt" | grep -cE "$EXCLUS" || true)" 0
  local dch; dch=$(awk 'NR == FNR {c[$1]; next} ($1 in c)' "$LISTE" "$W/verrou.txt" | wc -l)
  attendu "LU-9 lignes déjà dans le chroot égales à l'octet à la liste (lignes, différentes)" \
    "$dch $(awk 'NR == FNR {c[$1] = $0; next} ($1 in c) && c[$1] != $0' "$LISTE" "$W/verrou.txt" | wc -l)" "$dch 0"
  attendu "chemins admis (pool/main ou pool/universe, .deb)" "$(awk '{print $6}' "$W/verrou.txt" | grep -cvE '^pool/(main|universe)/[^ ]+\.deb$' || true)" 0
  mesure "LU-10 paquets de universe" "$(awk '$6 ~ /^pool\/universe\// {print $1}' "$W/verrou.txt" | paste -sd' ')" dumb-init
  echo "verrou : $(wc -l < "$W/verrou.txt") lignes (clôture $(wc -l < "$W/ibd-ouverte.txt"), F $(wc -l < "$W/F.txt"), déjà dans le chroot $dch), $(awk '{s += $5} END {print s}' "$W/verrou.txt") octets, sha256 $(h256 "$W/verrou.txt")"
  mesure "LU-11 taille du verrou" "$(awk 'END {print (NR >= 145 && NR <= 170) ? "dans 145-170" : "hors 145-170"}' "$W/verrou.txt")" "dans 145-170"

  echo "## 5. LU-12 boucle fermée"
  depot_ferme "$s" "$W/verrou.txt" "${IDX[@]}" || return
  unique "$s" fermee "$SRC_FERME" || return
  attendu "LU-12 lignes Inst égales à l'ouverte (différence)" "$(comm -3 <(nv "$W/fermee.inst") "$W/ouverte.nv" | wc -l)" 0
  attendu "LU-12 clôture égale à l'ouverte (différence)" "$(comm -3 "$W/ibd-fermee.txt" "$W/ibd-ouverte.txt" | wc -l)" 0
  attendu "LU-12 verrou = clôture ∪ installés (différence)" "$(comm -3 "$W/verrou.nv" <(sort -u "$W/ibd-fermee.txt" <(nv "$W/fermee.inst")) | wc -l)" 0

  echo "## 6. écriture"
  if [ "$KO" = 0 ]; then
    cp "$W/verrou.txt" "$V"
    echo "écrit : $V, $(wc -l < "$V") lignes, sha256 $(h256 "$V") ; candidat tant que dumb-init n'a pas de verdict au doc 04"
  else
    arret "verrou non écrit"; return
  fi
  echo "## 7. LU-13 étapes séparées (contrôle joué après l'écriture : une panne est un écart, pas un arrêt)"
  if separees "$s"; then
    comm -3 "$W/sep.nv" "$W/ouverte.nv" | sed 's/^/  diff | /'
    mesure "LU-13 mêmes paquets qu'en une étape (paquets, différence)" "$(wc -l < "$W/sep.nv") $(comm -3 "$W/sep.nv" "$W/ouverte.nv" | wc -l)" "$(wc -l < "$W/ouverte.nv") 0"
  else
    mesure "LU-13 étapes séparées" "panne" "jouées"
  fi
}

PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
BD=
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
echo "# fin $(date -u +%FT%TZ) : $(grep -c '^OK ' "$J") OK, $(grep -c '^KO ' "$J") KO, $(grep -c '^ÉCART ' "$J") écart(s), $(grep -c '^ARRÊT ' "$J") arrêt(s)" | tee -a "$J"
! grep -qE '^(KO|ARRÊT) ' "$J"
