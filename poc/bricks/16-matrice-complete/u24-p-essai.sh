#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon P : essai local du packaging noble avant sa publication, sur l'hôte et sans réseau.
# Prédictions EP-1 à EP-10 : resultats/u24-p-predictions.md. Accord : celui du 18/11 (lancements locaux sans réseau, sudo ni cluster).
# Chroot : tar de BE1b, puis Go et Node amont ajoutés par les commandes de la tâche construire-builder ; le tar obtenu doit être
#   celui du journal de B, donc le chroot de l'image publiée c04cb4ae.
# Paquet source : arbre du banc de la 07d et debian/ de ubuntu2404/packaging, commandes de construire-deb, dans une copie de
#   06/lintian/chroot (substitut de la racine Debian 13), jamais ce dossier lui-même.
# Construction : make -f debian/rules override_dh_auto_build, dans le chroot noble. Ce n'est ni sbuild ni dh : debhelper de noble et
#   ses 33 compagnons ne sont pas en cache. Le build entier est jugé au banc de D.
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-p-essai (effacé à la fin, même en échec) et du journal.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-p-essai.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C=$HOME/.cache/supply-chain-poc
W=$C/16/u24-p-essai
J=$R/resultats/u24-p-essai.log
PKG=$R/ubuntu2404/packaging
PI=$R/ubuntu2404/racine-debian13/pipelines/builder-sbuild.yaml
JB=$R/resultats/u24-r13-b-build.log
JD=$R/resultats/d12-d-banc.log
LINTIAN=$C/06/lintian/chroot
TAR=$C/16/u24-be1b/tars/a1.tar
GO=$C/10/telechargements/go1.26.11.linux-amd64.tar.gz
NODE=$C/16/u24-node-n3/node-v26.15.0-linux-x64.tar.xz
SRC=$C/07d/banc-pod/G/src
BINAIRE=ce1a65029261632b1c816b467159e3a11a9f313f0373ef82133cb0f3f271ed24
CHEMIN=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/games   # PATH par défaut de sbuild 0.89.3 (ConfBase.pm, ligne 117)
SEUIL_MO=6000
DISQUE_MO=10000
for x in "$J" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$LINTIAN/usr/bin/lintian" "$TAR" "$GO" "$NODE" "$SRC/main.go" "$PKG/debian/rules" "$JB" "$JD"; do test -s "$x" || { echo "absent ou vide : $x"; exit 1; }; done
KO=0; ECARTS=0
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
mesure() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu $3)"; ECARTS=$((ECARTS + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
extrait() { sed 's/^/  | /' | cut -c1-220; }
param() { N=$1 yq '.spec.tasks[] | select(.name == "construire") | .params[] | select(.name == strenv(N)) | .value' "$PI"; }
dans() { # racine commande… : espace sans réseau, uid 1000 ; /w = $W/w ; chroot simple : aucun espace imbriqué ici, et noble n'a pas umount
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; w=$2; c=$3; shift 3
    mkdir -p "$r/dev" "$r/proc" "$r/sys" "$r/w"; mount --rbind "$r" "$r"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"; mount --rbind /sys "$r/sys"; mount --bind "$w" "$r/w"
    exec chroot --userspec=1000:1000 "$r" /usr/bin/env -i PATH="$c" LC_ALL=C HOME=/w/home TMPDIR=/w "$@"' _ "$1" "$W/w" "$CHEMIN" "${@:2}"
}
regle() { # nom cible : make -f debian/rules, avec un complément de makefile sous /w ; code dans RC
  RC=0
  # shellcheck disable=SC2016
  dans "$W/noble" sh -c 'cd /w/noble/sample-app-1.0.0 && SOURCE_DATE_EPOCH=$2 make -f debian/rules -f /w/complement.mk "$1"' _ "$2" "$SDE" > "$W/$1.out" 2>&1 || RC=$?
}
nettoyer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/u24-p-essai" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-p-essai" -delete || echo "  find : code $?"
  fi
  echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/u24-p-essai" ] && echo non || echo oui)"
}
principal() {
  echo "# Brique 16, Ubuntu 24.04, essai local du packaging de P : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  local mem disque c src ver sde amont a l t
  mem=$(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo); disque=$(($(stat -f -c '%a * %S' /home) / 1048576))
  echo "## 0. entrées"
  attendu "arbre de travail propre hors 01-forgejo-sync" "$PROPRE" 0
  attendu "mémoire ($mem Mo) et place de /home ($disque Mo) suffisantes" "$([ "$mem" -ge "$SEUIL_MO" ] && [ "$disque" -ge "$DISQUE_MO" ] && echo oui || echo non)" oui
  attendu "EP-1 archive de Go = go-sha256 de la pipeline" "$(h256 "$GO")" "$(param go-sha256)"
  attendu "EP-1 archive de Node = node-sha256 de la pipeline" "$(h256 "$NODE")" "$(param node-sha256)"
  attendu "EP-1 chroot de BE1b = « chroot sans Go amont » de B" "$(h256 "$TAR")" "$(sed -n 's/^.*chroot sans Go amont : sha256 \([0-9a-f]\{64\}\).*/\1/p' "$JB" | sort -u)"
  [ "$KO" = 0 ] || return
  mkdir -p "$W/w/home" "$W/w/src" "$W/w/noble" "$W/go/usr/local" "$W/node-x" "$W/node/usr/local/bin"
  touch "$W/repere"
  echo "## 1. chroot de l'image : Go et Node ajoutés (commandes de construire-builder)"
  cp "$TAR" "$W/chroot.tar"
  tar -xzf "$GO" -C "$W/go/usr/local"
  tar -C "$W/go" --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf "$W/chroot.tar" ./usr/local/go
  mesure "EP-2 tar avec Go = « chroot avec Go amont » de B" "$(h256 "$W/chroot.tar")" "$(sed -n 's/^.*chroot avec Go amont : sha256 \([0-9a-f]\{64\}\).*/\1/p' "$JB" | sort -u)"
  tar -xJf "$NODE" -C "$W/node-x" --wildcards 'node-v*-linux-x64/bin/node'
  cp "$(find "$W/node-x" -type f -path '*/bin/node')" "$W/node/usr/local/bin/node"; chmod 0755 "$W/node/usr/local/bin/node"
  attendu "EP-1 bin/node = node-bin-sha256 de la pipeline" "$(h256 "$W/node/usr/local/bin/node")" "$(param node-bin-sha256)"
  tar -C "$W/node" --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf "$W/chroot.tar" ./usr/local/bin/node
  mesure "EP-2 tar avec Go et Node = « chroot avec Go et Node amont » de B" "$(h256 "$W/chroot.tar")" "$(sed -n 's/^.*chroot avec Go et Node amont : sha256 \([0-9a-f]\{64\}\).*/\1/p' "$JB" | sort -u)"
  ns mkdir "$W/noble" "$W/trixie" && ns tar -C "$W/noble" --numeric-owner -xpf "$W/chroot.tar" && ns cp -a "$LINTIAN/." "$W/trixie/" || { arret "racines"; return; }
  ns chmod 755 "$W/noble" "$W/trixie"
  echo "## 2. paquet source (commandes de construire-deb)"
  cp -R "$PKG/debian" "$W/w/debian"
  find "$W/w/debian" -type d -exec chmod 0755 {} +; find "$W/w/debian" -type f -exec chmod 0644 {} +; chmod 0755 "$W/w/debian/rules"
  find "$W/w/debian" -exec touch {} +
  c=$W/w/debian/changelog
  src=$(dpkg-parsechangelog -l "$c" -SSource); ver=$(dpkg-parsechangelog -l "$c" -SVersion); sde=$(dpkg-parsechangelog -l "$c" -STimestamp); amont=${ver%-*}
  SDE=$sde
  attendu "EP-3 source, version, suite, amont" "$src $ver $(dpkg-parsechangelog -l "$c" -SDistribution) $amont" "sample-app 1.0.0-4~ubuntu2404u1 noble 1.0.0"
  cp -a "$SRC" "$W/w/src/$src-$amont"
  # témoin de l'arbre : archive amont refaite à la date de Debian 12, comparée au journal de son banc
  a=$(sed -n 's/^.*(SOURCE_DATE_EPOCH \([0-9]*\)) : sample-app_1.0.0.orig.tar.gz \([0-9a-f]\{64\}\).*/\1 \2/p' "$JD" | sort -u)
  archive() { tar -C "$W/w/src" --sort=name --mtime="@$1" --owner=0 --group=0 --numeric-owner --mode=go-w,a+rX --format=gnu -cf - "$src-$amont" | gzip -n -9; }
  mesure "EP-3 témoin : archive amont à la date de Debian 12" "$(archive "${a% *}" | sha256sum | cut -c1-64)" "${a#* }"
  archive "$sde" > "$W/w/src/${src}_$amont.orig.tar.gz"
  cp -a "$W/w/debian" "$W/w/src/$src-$amont/debian"
  ns chown -R 1000:1000 "$W/w" || { arret "chown de /w"; return; }
  # shellcheck disable=SC2016
  dans "$W/trixie" sh -c 'cd /w/src && SOURCE_DATE_EPOCH=$1 dpkg-source -q -b "$2"' _ "$sde" "$src-$amont" > "$W/source.out" 2>&1 || { arret "dpkg-source -b"; extrait < "$W/source.out"; return; }
  extrait < "$W/source.out"
  attendu "EP-4 dpkg-source -b (racine Debian 13) : lignes écrites" "$(grep -c . "$W/source.out" || true)" 0
  l=0; dans "$W/trixie" lintian -I --show-overrides "/w/src/${src}_$ver.dsc" > "$W/lintian.out" 2> "$W/lintian.err" || l=$?
  extrait < "$W/lintian.out"
  mesure "EP-4 lintian du paquet source : code et étiquettes" "$l $(sort "$W/lintian.out" | paste -sd'|')" \
    "0 I: sample-app source: debian-rules-parses-dpkg-parsechangelog [debian/rules:16]|I: sample-app source: debian-watch-file-is-missing"
  echo "## 3. règles dans le chroot noble"
  # shellcheck disable=SC2016
  dans "$W/noble" sh -c 'cd /w/noble && dpkg-source -x "$1" && . /etc/os-release && echo "RELEVE $ID $VERSION_ID, uid $(id -u), interfaces $(awk -F: "NR > 2 {print \$1}" /proc/net/dev | tr -d " " | paste -sd" "), node $(/usr/local/bin/node --version), /usr/bin/node $(test -e /usr/bin/node && echo present || echo absent)"' _ \
    "/w/src/${src}_$ver.dsc" > "$W/x.out" 2>&1 || { arret "dpkg-source -x ou Node dans noble"; extrait < "$W/x.out"; return; }
  extrait < "$W/x.out"
  attendu "EP-5 relevé du chroot" "$(sed -n 's/^RELEVE //p' "$W/x.out")" "ubuntu 24.04, uid 1000, interfaces lo, node v26.15.0, /usr/bin/node absent"
  # complément : cible qui empaquette un arbre témoin, pour lire la compression sous l'environnement exporté par debian/rules
  # shellcheck disable=SC2016
  printf '%s\n' 'essai-deb:' '	mkdir -p /w/t/DEBIAN' "	printf 'Package: t\\nVersion: 1\\nArchitecture: all\\nMaintainer: E <e@example.invalid>\\nDescription: t\\n' > /w/t/DEBIAN/control" \
    '	cp sample-app /w/t/' '	dpkg-deb --root-owner-group -b /w/t /w/t.deb' '	env -u DPKG_DEB_COMPRESSOR_TYPE dpkg-deb --root-owner-group -b /w/t /w/t-defaut.deb' '	taskset -c 0 dpkg-deb --root-owner-group -b /w/t /w/t-un.deb' \
    'essai-strip:' '	strip --remove-section=.comment --remove-section=.note -o /w/allege sample-app' | ns tee "$W/w/complement.mk" > /dev/null
  t=$(date +%s); regle build override_dh_auto_build
  extrait < "$W/build.out" | tail -n 12
  echo "override_dh_auto_build : code $RC en $(($(date +%s) - t)) s"
  attendu "EP-6 override_dh_auto_build" "$RC" 0
  [ "$RC" = 0 ] || return
  attendu "EP-6 Node appelé par son chemin complet" "$(grep -c '^cd web && /usr/local/bin/node build.mjs$' "$W/build.out" || true)" 1
  attendu "EP-6 main.Version" "$(grep -o 'X main.Version=[^"]*' "$W/build.out" | sort -u)" "X main.Version=1.0.0"
  echo "binaire brut : sha256 $(ns cat "$W/w/noble/sample-app-1.0.0/sample-app" | sha256sum | cut -c1-64)"
  # le binaire de référence sort d'un deb : dh_strip l'a allégé (ses options pour un exécutable, lues dans debhelper 13.24.2)
  regle strip essai-strip
  mesure "EP-7 binaire allégé par le strip de noble = celui de Debian 13 et de Debian 12" "$(ns cat "$W/w/allege" 2> /dev/null | sha256sum | cut -c1-64)" "$BINAIRE"
  regle install override_dh_auto_install
  attendu "EP-8 override_dh_auto_install : code, mode du binaire" "$RC $(ns stat -c %a "$W/w/noble/sample-app-1.0.0/debian/sample-app/usr/bin/sample-app" 2> /dev/null)" "0 755"
  echo "## 4. compression du deb"
  regle deb essai-deb; [ "$RC" = 0 ] || extrait < "$W/deb.out"
  attendu "EP-9 sous l'environnement de debian/rules" "$(ns ar t "$W/w/t.deb" | paste -sd' ')" "debian-binary control.tar.xz data.tar.xz"
  mesure "EP-9 témoin : défaut de dpkg-deb dans noble" "$(ns ar t "$W/w/t-defaut.deb" | paste -sd' ')" "debian-binary control.tar.zst data.tar.zst"
  mesure "EP-9 un processeur ou tous : même deb" "$(ns cmp -s "$W/w/t.deb" "$W/w/t-un.deb" && echo égal || echo différent)" égal
  echo "## 5. contre-épreuve : Node retiré du chroot"
  regle clean override_dh_auto_clean
  ns mv "$W/noble/usr/local/bin/node" "$W/node-retire"
  regle contre override_dh_auto_build
  grep -E 'node|Error' "$W/contre.out" | head -4 | extrait
  attendu "EP-10 échec sans Node, aucun binaire" "$([ "$RC" != 0 ] && echo échec || echo réussite) $(ns test -e "$W/w/noble/sample-app-1.0.0/sample-app" && echo binaire || echo aucun)" "échec aucun"
  echo "## 6. effets"
  attendu "06/lintian/chroot : chemins plus récents que le repère" "$(ns find "$LINTIAN" -xdev -newer "$W/repere" | wc -l)" 0
}
PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
RC=0; SDE=
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | sed -u -e "s#$HOME#~#g" -e 's/@/(at)/g' | tee "$J"
echo "# fin $(date -u +%FT%TZ) : $(grep -c '^OK ' "$J") OK, $(grep -c '^KO ' "$J") KO, $(grep -c '^ÉCART ' "$J") écart(s), $(grep -c '^ARRÊT ' "$J") arrêt(s)" | tee -a "$J"
! grep -qE '^(KO|ARRÊT) ' "$J"
