#!/usr/bin/env bash
# Brique 16, Debian 12, jalon L2 : verrou bookworm, résolu par l'apt 2.6.2 du chroot bâti par B, hors ligne, sur l'hôte.
# Prédictions L2-1 à L2-14 : resultats/d12-l2-predictions.md (14e877e2, 284834e2, retouches 7ab2b001). Accord : « Lancer L2
# (Reco.) », 2026-12-07T20:51:47Z (question 20:46:32Z). Script écrit après l'accord, commité, relu par le conseiller, puis lancé.
#   temoin  trixie, couches locales de la graine (racine 999a0ae4, chroot afb00709) ; index du 05/11 pris sous
#           06/rejeu-entrees/s1-06/hote (InRelease 0584fba3, celui que cite la provenance de B ; Packages.xz 7778d3e3, même
#           sha256 que le cache du 21/11 des prédictions) ; (i) ouverte et fermée, (ii) par le dpkg-genbuildinfo du chroot
#   tirage  crane blob anonyme de la couche du chroot bookworm dans le vrai Zot (lecture seule, digest lu dans le journal de B)
#   verrou  bookworm : étapes core, principale et fakeroot de sbuild rejouées par apt-get -s, clôture (ii), F, verrou
#           candidat, boucle fermée ; debian12/verrou-deb.txt écrit seulement si tout tient
# Tout tourne réseau coupé (unshare -n, sauf tirage), sans sudo ni pod. Appels de sbuild rejoués (couche 999a0ae4) :
#   ResolverBase.pm 171 et 1022 (Install-Recommends à false), 1431 (factice = Build-Depends), AptResolver.pm 82
#   (apt-get -yf install), Conf.pm 1246 (build-essential:native), Build.pm 2544 à 2564 (fakeroot si dpkg-dev < 1.22.12).
#   « apt-get satisfy » tient lieu du paquet factice (même résolution, sans archive factice).
# Écarts déclarés aux prédictions (relecture du conseiller après dab65481) : L2-5 est jugée sur la forme fermée (le build réel
#   ne voit que la fermeture) ; l'index trixie vient de 06/rejeu-entrees (InRelease du 05/11 lui-même), pas du cache du 21/11 ;
#   un écart seul sur L2-3 n'arrête pas le tirage, et le verrou s'écrit alors « candidat », avec question au propriétaire.
#   L'empreinte du chroot intérieur est lue dans d12-t-banc.log (ligne 80) : la ligne 136 du journal de B est coupée avant elle.
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/l2 (effacé à la fin, même en échec), du journal et du verrou.
# Passage 2 (« Lancer le passage 2 », 2026-12-07T21:06:16Z ; prédictions b1bc6bbf) : core et fakeroot demandent les chaînes que
#   sbuild passe à apt en build natif, sans le qualificatif :native (ResolverBase.pm, lignes 1384 à 1396). Le passage 1 a demandé
#   build-essential:native et fakeroot:native ; son journal et son verrou sont gardés en -passage1.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/d12-l2.sh
#   (journal : resultats/d12-l2.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
W=$HOME/.cache/supply-chain-poc/16/l2
J=$R/resultats/d12-l2.log
V=$R/debian12/verrou-deb.txt
LISTE=$R/debian12/chroot-bookworm.txt
JB=$R/resultats/d12-b-build.log
JT=$R/resultats/d12-t-banc.log
OUT="python3 -I $R/d12-l2-outils.py"
GR=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
TX=$HOME/.cache/supply-chain-poc/06/rejeu-entrees/s1-06/hote
BW=$HOME/.cache/supply-chain-poc/16/d12/bookworm
SEC=$HOME/.cache/supply-chain-poc/16/d12/bookworm-security
VT=poc/bricks/07d-deb-go126/packaging/verrou-deb.txt
PKG=poc/bricks/07d-deb-go126/packaging/debian
BI=$HOME/.cache/supply-chain-poc/07d/deb-go-4/lintian/sortie/sample-app_1.0.0-4_amd64.buildinfo
CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt
REG_HOTE=$(sed -n 's/^REG_HOTE=\([^ ]*\).*/\1/p' poc/bricks/08-trust-plane/commun.sh)
SRC_TX="deb [check-valid-until=no] file:///miroir-trixie trixie main"
SRC_BW="deb [check-valid-until=no] file:///miroir-bookworm bookworm main"
SRC_SEC="deb [check-valid-until=no] file:///miroir-bookworm-security bookworm-security main"
SRC_FERME="deb [trusted=yes] file:///depot-ferme ./"
EXCLUS='^(apt|libapt-pkg6\.0|gpgv|debian-archive-keyring|golang-.*)$'
for x in "$J" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$LISTE" "$JB" "$JT" "$VT" "$PKG/control" "$PKG/changelog" "$BI" "$CA" "$TX/InRelease" "$TX/Packages.xz" "$BW/InRelease" \
  "$BW/Packages.xz" "$SEC/InRelease" "$SEC/Packages.xz" "$GR/index.json"; do
  test -s "$x" || { echo "absent ou vide : $x"; exit 1; }
done
test ! -e "$V" || { echo "existe déjà : $V"; exit 1; }
[ -n "$REG_HOTE" ] || { echo "REG_HOTE illisible"; exit 1; }
N=0; KO=0; ECARTS=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
mesure() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu $3)"; ECARTS=$((ECARTS + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
xz_attendu() { awk '/^SHA256:/ {s = 1; next} /^[^ ]/ {s = 0} s && $3 == "main/binary-amd64/Packages.xz" {print $1, $2}' "$1"; }
ns() { unshare --map-auto --map-root-user "$@"; }
dans() { # racine commande… : dans le chroot, espace sans réseau ; première ligne : interfaces de l'espace
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; shift
    mkdir -p "$r/dev" "$r/proc"; mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp "$@"' _ "$@"
}
miroir() { # racine suite dossier : miroir file:// dans la racine, avec la copie by-hash (comme d12-l1b.sh)
  local r=$1 s=$2 d=$3 m l
  m=$r/miroir-$s/dists/$s
  l=$(xz_attendu "$d/InRelease")
  ns mkdir -p "$m/main/binary-amd64/by-hash/SHA256"
  ns cp "$d/InRelease" "$m/InRelease"
  ns cp "$d/Packages.xz" "$m/main/binary-amd64/Packages.xz"
  ns cp "$d/Packages.xz" "$m/main/binary-amd64/by-hash/SHA256/${l% *}"
  ns chmod -R a+rX "$r/miroir-$s"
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
uris() { # racine noms-versions : apt-get download --print-uris sur les sources bookworm, dans l'ordre du chroot
  local r=$1
  awk '{print $1 "=" $2}' "$2" | ns tee "$r/tmp/demandes" > /dev/null
  printf '%s\n' "$SRC_BW" "$SRC_SEC" | ns tee "$r/tmp/sources-uris" > /dev/null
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
  sed -n '/^== URI$/,$p' "$W/uris.out" | grep -oE "^'file:/+miroir-bookworm(-security)?/pool/[^']+'" \
    | python3 -I -c 'import sys, urllib.parse; [print(urllib.parse.unquote(l.strip())) for l in sys.stdin]' \
    | sed -E "s#^'file:/+miroir-bookworm(-security)?/(pool/[^']+\.deb)'\$#\2#" | sort -u > "$W/uris.txt"
}
genbuildinfo() { # racine statut-dans-le-chroot nom : Installed-Build-Depends par le dpkg-genbuildinfo du chroot (--admindir)
  local r=$1 st=$2 nom=$3
  ns mkdir -p "$r/tmp/src-$nom/debian" "$r/tmp/adm-$nom"
  ns cp "$PKG/control" "$PKG/changelog" "$r/tmp/src-$nom/debian/"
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
etapes() { # racine préfixe statut-réel sources… : core, principale, fakeroot si dpkg-dev < 1.22.12 ; statuts synthétiques
  local r=$1 p=$2 st=$3 ddev; shift 3
  local bd; bd=$(sed -n 's/^Build-Depends: //p' "$PKG/control")
  echo "$p core : chaîne lue build-essential:native (Conf.pm, ligne 1246) ; passée à apt : build-essential (ResolverBase.pm, lignes 1388 à 1396)"
  simuler "$r" "$p-core" "$st" "satisfy build-essential" "$@" || { arret "$p core : code $?"; tail -n 20 "$W/$p-core.out"; return 1; }
  $OUT inst "$W/$p-core.out" > "$W/$p-core.inst"
  echo "$p core : lignes Inst $(wc -l < "$W/$p-core.inst") ; Remv ou mise à niveau $(lignes_upgr "$W/$p-core.out")"
  simuler "$r" "$p-principale" "$st" "satisfy \"$bd\"" "$@" || { arret "$p principale : code $?"; tail -n 20 "$W/$p-principale.out"; return 1; }
  $OUT inst "$W/$p-principale.out" > "$W/$p-principale.inst"
  echo "$p principale ($bd) : lignes Inst $(wc -l < "$W/$p-principale.inst") ; Remv ou mise à niveau $(lignes_upgr "$W/$p-principale.out")"
  ns cat "$r$st" > "$W/$p-statut-0"
  $OUT statut "$W/$p-statut-0" "$W/$p-principale.inst" "${IDX[@]}" > "$W/$p-statut-1" || { arret "$p statut après la principale"; return 1; }
  ns tee "$r/tmp/$p-statut-1" > /dev/null < "$W/$p-statut-1"
  ddev=$($OUT installes "$W/$p-statut-0" | awk '$1 == "dpkg-dev" {print $2}')
  : > "$W/$p-fakeroot.inst"
  local cv=0
  dans "$r" dpkg --compare-versions "$ddev" lt 1.22.12 > /dev/null 2>&1 || cv=$?
  case $cv in 0 | 1) ;; *) arret "$p : comparaison de la version de dpkg-dev ($ddev) : code $cv"; return 1 ;; esac
  if [ "$cv" = 0 ]; then
    echo "$p : dpkg-dev $ddev antérieur à 1.22.12, étape fakeroot (Build.pm, lignes 2544 à 2564)"
    echo "$p fakeroot : chaîne lue fakeroot:native (Build.pm, ligne 2563) ; passée à apt : fakeroot (ResolverBase.pm, lignes 1388 à 1396)"
    simuler "$r" "$p-fakeroot" "/tmp/$p-statut-1" "satisfy fakeroot" "$@" || { arret "$p fakeroot : code $?"; tail -n 20 "$W/$p-fakeroot.out"; return 1; }
    $OUT inst "$W/$p-fakeroot.out" > "$W/$p-fakeroot.inst"
    echo "$p fakeroot : lignes Inst $(wc -l < "$W/$p-fakeroot.inst") ; Remv ou mise à niveau $(lignes_upgr "$W/$p-fakeroot.out")"
  else
    echo "$p : dpkg-dev $ddev, pas d'étape fakeroot"
  fi
  $OUT statut "$W/$p-statut-1" "$W/$p-fakeroot.inst" "${IDX[@]}" > "$W/$p-statut-2" || { arret "$p statut final"; return 1; }
  ns tee "$r/tmp/$p-statut-2" > /dev/null < "$W/$p-statut-2"
  attendu "$p : lignes Remv ou mise à niveau (trois étapes)" \
    "$(( $(lignes_upgr "$W/$p-core.out") + $(lignes_upgr "$W/$p-principale.out") + $( [ -s "$W/$p-fakeroot.out" ] && lignes_upgr "$W/$p-fakeroot.out" || echo 0) ))" 0
  genbuildinfo "$r" "/tmp/$p-statut-2" "$p" || return 1
  echo "$p : clôture $(wc -l < "$W/ibd-$p.txt") paquets"
}
nettoyer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/l2" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/l2" -delete || echo "  find : code $?"
  fi
  echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/l2" ] && echo non || echo oui)"
}

principal() {
  echo "# Brique 16, Debian 12, L2 : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD) ; $(unshare --version | head -1) ; crane $(crane version 2>&1 | head -1)"
  mkdir -p "$W"
  echo "## 0. entrées"
  attendu "arbre de travail propre hors 01-forgejo-sync (relevé avant le journal)" "$PROPRE" 0
  local pv_tx pv_bw pv_sec lr lc lb chi lbz lrz
  pv_tx=$(grep -m1 -oE 'debian/20261105T000000Z/dists/trixie/InRelease sha256:[0-9a-f]{64}' "$JB" | sed 's/.*sha256://')
  pv_bw=$(grep -m1 -oE '/dists/bookworm/InRelease sha256:[0-9a-f]{64}' "$JB" | sed 's/.*sha256://')
  pv_sec=$(grep -m1 -oE '/dists/bookworm-security/InRelease sha256:[0-9a-f]{64}' "$JB" | sed 's/.*sha256://')
  lb=$(sed -n '136p' "$JB" | grep -oE 'couche du chroot sha256:[0-9a-f]{64}' | sed 's/.*sha256://')
  lbz=$(sed -n '136p' "$JB" | grep -oE 'couche du chroot sha256:[0-9a-f]{64} \([0-9]+ octets\)' | grep -oE '\([0-9]+' | tr -d '(')
  lrz=$(sed -n '136p' "$JB" | grep -oE 'couche racine sha256:[0-9a-f]{64}' | sed 's/.*sha256://')
  attendu "couche du chroot : même empreinte dans le journal de B (ligne 136) et dans celui du banc (ligne 80)" \
    "$(sed -n '80p' "$JT" | grep -oE 'couche du chroot sha256:[0-9a-f]{64}' | sed 's/.*sha256://')" "$lb"
  chi=$(sed -n '80p' "$JT" | grep -oE 'chroot intérieur sha256 [0-9a-f]{64}' | grep -oE '[0-9a-f]{64}')
  for v in pv_tx pv_bw pv_sec lb lbz lrz chi; do [ -n "${!v}" ] || { arret "valeur vide dans le journal de B : $v"; return; }; done
  echo "lu dans le journal de B : trixie ${pv_tx:0:8}, bookworm ${pv_bw:0:8}, bookworm-security ${pv_sec:0:8}, couche ${lb:0:8}, chroot intérieur ${chi:0:8}"
  attendu "trixie : InRelease égal à celui de la provenance de B" "$(h256 "$TX/InRelease")" "$pv_tx"
  attendu "L2-2 trixie : Packages.xz (InRelease)" "$(h256 "$TX/Packages.xz") $(stat -c %s "$TX/Packages.xz")" "$(xz_attendu "$TX/InRelease")"
  attendu "L2-2 trixie : Packages.xz égal au journal de B (ligne 151)" "$(h256 "$TX/Packages.xz")" "$(sed -n '151p' "$JB" | grep -oE '[0-9a-f]{64}')"
  attendu "L2-7 bookworm : InRelease égal à celui de la provenance de B" "$(h256 "$BW/InRelease")" "$pv_bw"
  attendu "L2-7 bookworm-security : InRelease égal à celui de la provenance de B" "$(h256 "$SEC/InRelease")" "$pv_sec"
  attendu "L2-7 bookworm : Packages.xz (InRelease)" "$(h256 "$BW/Packages.xz") $(stat -c %s "$BW/Packages.xz")" "$(xz_attendu "$BW/InRelease")"
  attendu "L2-7 bookworm-security : Packages.xz (InRelease)" "$(h256 "$SEC/Packages.xz") $(stat -c %s "$SEC/Packages.xz")" "$(xz_attendu "$SEC/InRelease")"
  attendu "verrou trixie : lignes" "$(grep -v '^#' "$VT" | grep -c .)" 158
  $OUT ibd "$BI" | sort -u > "$W/ibd-vrai-trixie.txt" || arret "lecture du .buildinfo trixie"
  attendu "vérité trixie : clôture du .buildinfo 1.0.0-4 égale au verrou (noms et versions)" \
    "$(wc -l < "$W/ibd-vrai-trixie.txt") $(comm -3 "$W/ibd-vrai-trixie.txt" <(grep -v '^#' "$VT" | awk 'NF {print $1, $2}' | sort -u) | wc -l)" "158 0"
  [ "$KO" = 0 ] || { arret "entrées différentes : rien n'est extrait"; return; }

  echo "## 1. L2-1 témoin négatif du réseau"
  local rc=0
  ns -n curl -sS --max-time 10 -o /dev/null http://snapshot.debian.org/ > "$W/reseau.out" 2>&1 || rc=$?
  attendu "L2-1 curl vers snapshot.debian.org dans un espace sans réseau : échec" "$([ "$rc" != 0 ] && echo échec || echo réussite)" échec
  echo "  code $rc : $(head -1 "$W/reseau.out")"

  echo "## 2. témoin trixie (couches locales)"
  lr=$(sed -n '12p' poc/bricks/07d-deb-go126/deb/construire-deb.signee.yaml | grep -oE 'sha256:[0-9a-f]{64}')
  attendu "graine : manifeste servi par la disposition locale" "$(jq -r --arg d "$lr" '[.manifests[] | select(.digest == $d)] | length' "$GR/index.json")" 1
  local man; man=$GR/blobs/sha256/${lr#sha256:}
  attendu "graine : manifeste local" "$(h256 "$man")" "${lr#sha256:}"
  lr=$(jq -r '.layers[0].digest' "$man"); lc=$(jq -r '.layers[1].digest' "$man")
  attendu "L2-2 couche racine de la graine égale à celle du journal de B (nom, sha256)" "${lr#sha256:} $(h256 "$GR/blobs/sha256/${lr#sha256:}")" \
    "$lrz $lrz"
  attendu "L2-2 couche du chroot trixie : sha256 égal au nom" "$(h256 "$GR/blobs/sha256/${lc#sha256:}")" "${lc#sha256:}"
  [ "$KO" = 0 ] || return
  ns mkdir "$W/trixie"
  tar -xOf "$GR/blobs/sha256/${lc#sha256:}" opt/sbuild/trixie-amd64.tar | ns tar -xf - -C "$W/trixie" --exclude='./dev/*' \
    || { arret "extraction du chroot trixie"; return; }
  ns cat "$W/trixie/var/lib/dpkg/status" > "$W/status-trixie"
  attendu "L2-2 chroot trixie : paquets installés" "$($OUT installes "$W/status-trixie" | wc -l)" 122
  miroir "$W/trixie" trixie "$TX"
  IDX=("$TX/Packages.xz")
  etapes "$W/trixie" t-ouverte /var/lib/dpkg/status "$SRC_TX" || return
  attendu "L2-1 trixie : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/t-ouverte-principale.out" | sed 's/.*: //')" lo
  attendu "trixie : lignes NO_PUBKEY ou « not signed »" "$(cat "$W"/t-ouverte-*.out | grep -ciE 'NO_PUBKEY|not signed' || true)" 0
  # attendu de (i) : les lignes du verrou absentes du chroot (noms et versions)
  comm -23 <(grep -v '^#' "$VT" | awk 'NF {print $1, $2}' | sort -u) <($OUT installes "$W/status-trixie" | awk '{print $1, $2}' | sort -u) > "$W/t-attendu.txt"
  echo "verrou trixie hors chroot : $(wc -l < "$W/t-attendu.txt")"
  cat "$W/t-ouverte-core.inst" "$W/t-ouverte-principale.inst" "$W/t-ouverte-fakeroot.inst" | awk '{print $1, $2}' | sort -u > "$W/t-ouverte.inst"
  comm -3 "$W/t-ouverte.inst" "$W/t-attendu.txt" | sed 's/^/  diff | /'
  mesure "L2-3 (i) ouverte : lignes Inst égales au verrou hors chroot (Inst, attendu, différence)" \
    "$(wc -l < "$W/t-ouverte.inst") $(wc -l < "$W/t-attendu.txt") $(comm -3 "$W/t-ouverte.inst" "$W/t-attendu.txt" | wc -l)" "44 44 0"
  mesure "ouverte : clôture égale au .buildinfo (paquets, différence)" \
    "$(wc -l < "$W/ibd-t-ouverte.txt") $(comm -3 "$W/ibd-t-ouverte.txt" "$W/ibd-vrai-trixie.txt" | wc -l)" "158 0"
  depot_ferme "$W/trixie" "$VT" "$TX/Packages.xz" || return
  etapes "$W/trixie" t-fermee /var/lib/dpkg/status "$SRC_FERME" || return
  cat "$W/t-fermee-core.inst" "$W/t-fermee-principale.inst" "$W/t-fermee-fakeroot.inst" | awk '{print $1, $2}' | sort -u > "$W/t-fermee.inst"
  attendu "L2-4 (i) fermée : lignes Inst égales au verrou hors chroot (Inst, différence)" \
    "$(wc -l < "$W/t-fermee.inst") $(comm -3 "$W/t-fermee.inst" "$W/t-attendu.txt" | wc -l)" "44 0"
  comm -3 "$W/ibd-t-fermee.txt" "$W/ibd-vrai-trixie.txt" | sed 's/^/  diff | /'
  attendu "L2-5 (ii) fermée : clôture du dpkg-genbuildinfo du chroot égale au .buildinfo (paquets, différence)" \
    "$(wc -l < "$W/ibd-t-fermee.txt") $(comm -3 "$W/ibd-t-fermee.txt" "$W/ibd-vrai-trixie.txt" | wc -l)" "158 0"
  [ "$KO" = 0 ] || { arret "témoin trixie en échec : rien n'est tiré"; return; }
  ns find "$HOME/.cache/supply-chain-poc/16/l2/trixie" -delete

  echo "## 3. tirage (vrai Zot, lecture anonyme)"
  mkdir -p "$W/anonyme"
  echo "commande : DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=<CA du PoC> crane blob \$REG_HOTE/builds/builders/sbuild-debian12@sha256:${lb:0:12}…" | sed "s#$HOME#~#g"
  local t0; t0=$(date +%s)
  local rcc=0
  DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$CA crane blob "$REG_HOTE/builds/builders/sbuild-debian12@sha256:$lb" > "$W/couche-bw" 2> "$W/crane.err" < /dev/null || rcc=$?
  [ "$rcc" = 0 ] || { sed -e "s#$REG_HOTE#<registre>#g" -e 's/^/  | /' "$W/crane.err" | head -5; arret "tirage : code $rcc"; return; }
  echo "tiré en $(($(date +%s) - t0)) s, $(date -u +%FT%TZ)"
  attendu "L2-6 couche du chroot bookworm (sha256, octets)" "$(h256 "$W/couche-bw") $(stat -c %s "$W/couche-bw")" "$lb $lbz"
  tar -xOf "$W/couche-bw" opt/sbuild/bookworm-amd64.tar > "$W/bookworm-amd64.tar" || { arret "lecture du chroot intérieur"; return; }
  attendu "L2-6 chroot intérieur (sha256)" "$(h256 "$W/bookworm-amd64.tar")" "$chi"
  [ "$KO" = 0 ] || return
  find "$HOME/.cache/supply-chain-poc/16/l2/couche-bw" -delete

  echo "## 4. verrou bookworm"
  ns mkdir "$W/bookworm"
  ns tar -xf "$W/bookworm-amd64.tar" -C "$W/bookworm" --exclude='./dev/*' || { arret "extraction du chroot bookworm"; return; }
  find "$HOME/.cache/supply-chain-poc/16/l2/bookworm-amd64.tar" -delete
  ns cat "$W/bookworm/var/lib/dpkg/status" > "$W/status-bw"
  $OUT installes "$W/status-bw" > "$W/installes-bw.txt"
  attendu "L2-8 chroot bookworm : paquets installés" "$(wc -l < "$W/installes-bw.txt")" 141
  attendu "L2-8 chroot bookworm : (nom, version, arch) égaux à la liste (différence)" \
    "$(comm -3 "$W/installes-bw.txt" <(awk '{print $1, $2, $3}' "$LISTE" | sort -u) | wc -l)" 0
  attendu "L2-8 apt du chroot" "$(awk '$1 == "apt" {print $2}' "$W/installes-bw.txt")" 2.6.2
  attendu "L2-8 dpkg-dev du chroot" "$(awk '$1 == "dpkg-dev" {print $2}' "$W/installes-bw.txt")" 1.21.23
  attendu "L2-8 dpkg-genbuildinfo du chroot : option --admindir" "$(dans "$W/bookworm" dpkg-genbuildinfo --help 2>&1 | grep -c -- '--admindir=' || true)" 1
  ns cat "$W/bookworm/etc/apt/sources.list" > "$W/sources-bw"
  sed 's/^/  sources.list | /' "$W/sources-bw"
  attendu "L2-8 sources.list : deux lignes, main puis -security" \
    "$(grep -c . "$W/sources-bw") $(sed -n '1p' "$W/sources-bw" | grep -c '/archive/debian/.* bookworm main') $(sed -n '2p' "$W/sources-bw" | grep -c '/archive/debian-security/.* bookworm-security main')" "2 1 1"
  [ "$KO" = 0 ] || return
  miroir "$W/bookworm" bookworm "$BW"; miroir "$W/bookworm" bookworm-security "$SEC"
  IDX=("$BW/Packages.xz" "$SEC/Packages.xz")
  etapes "$W/bookworm" b-ouverte /var/lib/dpkg/status "$SRC_BW" "$SRC_SEC" || return
  attendu "L2-1 bookworm : interfaces de l'espace" "$(grep -m1 '^interfaces de l espace' "$W/b-ouverte-principale.out" | sed 's/.*: //')" lo
  attendu "bookworm : lignes NO_PUBKEY ou « not signed »" "$(cat "$W"/b-ouverte-*.out | grep -ciE 'NO_PUBKEY|not signed' || true)" 0
  attendu "bookworm : aucune source backports" "$(cat "$W"/bookworm/tmp/sources-b-ouverte-* | grep -c backports || true)" 0
  attendu "L2-9 core : lignes Inst" "$(wc -l < "$W/b-ouverte-core.inst")" 0
  attendu "L2-10 bookworm : étape fakeroot jouée" "$([ -s "$W/b-ouverte-fakeroot.out" ] && echo jouée || echo absente)" jouée
  echo "principale : lignes Inst"; sed 's/^/  | /' "$W/b-ouverte-principale.inst"
  mesure "L2-9 nodejs et libnode108 (versions)" "$(awk '$1 == "nodejs" || $1 == "libnode108" {print $1 "=" $2}' "$W/b-ouverte-principale.inst" | paste -sd' ')" \
    "libnode108=18.20.4+dfsg-1~deb12u3 nodejs=18.20.4+dfsg-1~deb12u3"
  awk '{print $1, $2}' "$W/b-ouverte-fakeroot.inst" | sort -u > "$W/b-fakeroot.nv"
  comm -23 "$W/b-fakeroot.nv" "$W/ibd-b-ouverte.txt" > "$W/F.txt"
  echo "F (fakeroot hors clôture) : $(paste -sd' ' "$W/F.txt")"
  mesure "L2-10b F" "$(awk '{print $1 "=" $2}' "$W/F.txt" | paste -sd' ')" "fakeroot=1.31-1.2 libfakeroot=1.31-1.2"
  mesure "L2-10 F hors de la clôture (paquets de l'étape fakeroot dans la clôture)" "$(comm -12 "$W/b-fakeroot.nv" "$W/ibd-b-ouverte.txt" | wc -l)" 0
  sort -u "$W/ibd-b-ouverte.txt" "$W/F.txt" > "$W/verrou.nv"
  uris "$W/bookworm" "$W/verrou.nv" || return
  $OUT lignes "$W/verrou.nv" "$W/uris.txt" "$BW/Packages.xz" "$SEC/Packages.xz" | sort > "$W/verrou-candidat.txt" \
    || { arret "lignes du verrou"; return; }
  attendu "verrou candidat : une ligne par paquet" "$(wc -l < "$W/verrou-candidat.txt")" "$(wc -l < "$W/verrou.nv")"
  attendu "L2-11 paquets exclus dans le verrou" "$(awk '{print $1}' "$W/verrou-candidat.txt" | grep -cE "$EXCLUS" || true)" 0
  local dch; dch=$(awk 'NR == FNR {c[$1]; next} ($1 in c)' "$LISTE" "$W/verrou-candidat.txt" | wc -l)
  attendu "L2-12 lignes du verrou déjà dans le chroot égales à l'octet à la liste (lignes, différentes)" \
    "$dch $(awk 'NR == FNR {c[$1] = $0; next} ($1 in c) && c[$1] != $0' "$LISTE" "$W/verrou-candidat.txt" | wc -l)" "$dch 0"
  echo "verrou candidat : $(wc -l < "$W/verrou-candidat.txt") lignes (IBD $(wc -l < "$W/ibd-b-ouverte.txt"), F $(wc -l < "$W/F.txt")), sous pool/updates/ $(grep -c ' pool/updates/' "$W/verrou-candidat.txt" || true), sha256 $(h256 "$W/verrou-candidat.txt")"
  mesure "L2-14 taille du verrou (extrapolation : de l'ordre de 160)" "$(awk -v n="$(wc -l < "$W/verrou-candidat.txt")" 'BEGIN {print (n >= 150 && n <= 175) ? "dans 150-175" : "hors 150-175"}')" "dans 150-175"

  echo "## 5. L2-13 boucle fermée bookworm"
  depot_ferme "$W/bookworm" "$W/verrou-candidat.txt" "$BW/Packages.xz" "$SEC/Packages.xz" || return
  etapes "$W/bookworm" b-fermee /var/lib/dpkg/status "$SRC_FERME" || return
  local x
  for x in core principale fakeroot; do
    attendu "L2-13 fermée, $x : lignes Inst égales à l'ouverte (différence)" \
      "$(comm -3 <(awk '{print $1, $2}' "$W/b-fermee-$x.inst" | sort -u) <(awk '{print $1, $2}' "$W/b-ouverte-$x.inst" | sort -u) | wc -l)" 0
  done
  attendu "L2-13 fermée : clôture égale à l'ouverte (différence)" "$(comm -3 "$W/ibd-b-fermee.txt" "$W/ibd-b-ouverte.txt" | wc -l)" 0
  attendu "L2-13 fermée : verrou = clôture ∪ F (différence)" "$(comm -3 "$W/verrou.nv" <(sort -u "$W/ibd-b-fermee.txt" "$W/F.txt") | wc -l)" 0

  local p1=$R/debian12/verrou-deb-passage1.txt
  if [ -s "$p1" ]; then
    echo "comparaison au verrou du passage 1 (retirées < , ajoutées >) :"
    diff "$p1" "$W/verrou-candidat.txt" | grep '^[<>]' | awk '{print "  " $1, $2, $3}' || true
    mesure "L2-13b verrou face au passage 1 (lignes retirées, ajoutées, retirées hors F du passage 1)" \
      "$(comm -23 <(sort "$p1") <(sort "$W/verrou-candidat.txt") | wc -l) $(comm -13 <(sort "$p1") <(sort "$W/verrou-candidat.txt") | wc -l) $(comm -23 <(sort "$p1") <(sort "$W/verrou-candidat.txt") | awk '{print $1}' | grep -cvE '^(pseudo|libpseudo|libsqlite3-0)$' || true)" "3 2 0"
  fi
  echo "## 6. écriture"
  if [ "$KO" = 0 ]; then
    cp "$W/verrou-candidat.txt" "$V"
    echo "écrit : $V, $(wc -l < "$V") lignes, sha256 $(h256 "$V")"
  else
    arret "verrou non écrit"
  fi
}

PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | tee "$J"
echo "# fin $(date -u +%FT%TZ) : $(grep -c '^OK ' "$J") OK, $(grep -c '^KO ' "$J") KO, $(grep -c '^ÉCART ' "$J") écart(s), $(grep -c '^ARRÊT ' "$J") arrêt(s)" | tee -a "$J"
! grep -qE '^(KO|ARRÊT) ' "$J"
