#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : premier essai de sbuild 0.89.3 (Debian 13) sur le chroot noble, hors ligne, sur l'hôte.
# Prédictions SB-1 à SB-10 : resultats/u24-sb089-predictions.md. Avant toute signature, sans téléchargement.
# Racine : copie neuve de 06/lintian/chroot (substitut de la racine Debian 13 : sbuild 0.89.3+deb13u4), jamais ce dossier lui-même.
# Chroot : tar de BE1b (835c2f4a). Paquet d'essai écrit ici : natif, sans dépendance de construction, un programme C, sans debhelper.
# fakeroot n'est pas en cache : DOUBLURE locale (fakeroot 0~essai, dont le binaire échoue s'il est appelé). Elle ne juge que
#   l'étape de sbuild, pas le vrai fakeroot de noble. Contre-épreuve : le même essai sans la doublure doit échouer à cette étape.
# Identités : l'espace de l'hôte n'a que 65 537 uid (0 à 65536) ; la copie déclare donc constructeur:1:65536 au lieu de
#   constructeur:100000:65536 (seul écart au montage du pod).
# Accord : celui du 18/11 (lancements locaux sans réseau, sudo ni cluster).
# Rien n'est écrit hors de ~/.cache/supply-chain-poc/16/u24-sb089 (effacé à la fin, même en échec) et du journal.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/u24-sb089.sh
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C=$HOME/.cache/supply-chain-poc
W=$C/16/u24-sb089
J=$R/resultats/u24-sb089.log
LINTIAN=$C/06/lintian/chroot
TAR=$C/16/u24-be1b/tars/a1.tar
LISTE=$R/ubuntu2404/chroot-noble.txt
CLE=$C/16/u24-be1/paquets/ubuntu-keyring_2023.11.28.1_all.deb
TROUSSEAU=$C/16/u24-be1b/trousseau
command -v pivot_root > /dev/null || { echo "pivot_root absent"; exit 1; }
SEUIL_MO=6000
DISQUE_MO=10000
for x in "$J" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
for x in "$LINTIAN/usr/bin/sbuild" "$TAR" "$LISTE" "$CLE"; do test -s "$x" || { echo "absent ou vide : $x"; exit 1; }; done
KO=0; ECARTS=0
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
mesure() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu $3)"; ECARTS=$((ECARTS + 1)); fi; }
arret() { echo "ARRÊT $*"; KO=$((KO + 1)); }
h256() { sha256sum < "$1" | cut -c1-64; }
ns() { unshare --map-auto --map-root-user "$@"; }
dans() { # commande… : dans la racine, espace sans réseau, sous l'uid 1000 (constructeur) ; /w = $W/w
  # pivot_root et non chroot : sous chroot, le noyau refuse à sbuild de créer son espace d'utilisateurs (user_namespaces(7))
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'set -e; r=$1; w=$2; shift 2
    mkdir -p "$r/dev" "$r/proc" "$r/sys" "$r/w"; mount --rbind "$r" "$r"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"; mount --rbind /sys "$r/sys"; mount --bind "$w" "$r/w"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    cd "$r"; pivot_root . mnt; cd /; umount -l /mnt
    exec chroot --userspec=1000:1000 / /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/w/home TMPDIR=/w "$@"' _ "$RAC" "$W/w" "$@"
}
sources() { # paquet source natif et doublure de fakeroot, sous $W/w
  local s=$W/w/src/essai-u24-1.0 f=$W/w/doublure
  mkdir -p "$s/debian/source" "$f/DEBIAN" "$f/usr/bin" "$W/w/home" "$W/w/sortie" "$W/w/sortie-ce" "$W/w/extra" "$W/w/vide"
  printf '%s\n' '#include <stdio.h>' 'int main(void) { puts("essai noble"); return 0; }' > "$s/essai.c"
  printf '%s\n' 'essai-u24 (1.0) noble; urgency=low' '' '  * Essai local.' '' ' -- Essai <essai@example.invalid>  Thu, 10 Dec 2026 00:00:00 +0000' > "$s/debian/changelog"
  printf '%s\n' 'Source: essai-u24' 'Section: misc' 'Priority: optional' 'Maintainer: Essai <essai@example.invalid>' \
    'Standards-Version: 4.6.2' 'Rules-Requires-Root: no' '' 'Package: essai-u24' 'Architecture: amd64' 'Description: essai local' ' Essai.' > "$s/debian/control"
  echo '3.0 (native)' > "$s/debian/source/format"
  printf '%s\n' '#!/usr/bin/make -f' 'build build-arch build-indep:' \
    '	@echo "RELEVE pid1 $$(cat /proc/1/comm) ; uid $$(id -u) ; $$(. /etc/os-release; echo $$ID $$VERSION_ID) ; $$(gcc -dumpfullversion)"' \
    '	@echo "RELEVE dumb-init $$(test -e /usr/bin/dumb-init && echo present || echo absent)"' \
    '	@echo "RELEVE interfaces $$(awk -F: "NR > 2 {print \$$1}" /proc/net/dev | tr -d " " | tr "\n" " ")"' \
    '	gcc -O2 -o essai essai.c && ./essai' \
    'binary: binary-arch' 'binary-indep:' 'binary-arch: build' \
    '	install -D -m 755 essai debian/tmp/usr/bin/essai-u24' '	mkdir -p debian/tmp/DEBIAN' \
    '	dpkg-gencontrol -pessai-u24' '	dpkg-deb --root-owner-group --build debian/tmp ..' \
    'clean:' '	rm -rf essai debian/tmp debian/files' '.PHONY: build build-arch build-indep binary binary-arch binary-indep clean' > "$s/debian/rules"
  chmod 755 "$s/debian/rules"
  printf '%s\n' 'Package: fakeroot' 'Version: 0~essai' 'Architecture: amd64' 'Maintainer: Essai <essai@example.invalid>' \
    'Description: doublure locale' ' Echoue si elle est appelee.' > "$f/DEBIAN/control"
  printf '%s\n' '#!/bin/sh' 'echo "DOUBLURE fakeroot appelee" >&2' 'exit 99' > "$f/usr/bin/fakeroot"
  chmod 755 "$f/usr/bin/fakeroot"
}
construire() { # nom dossier-de-sortie dossier-des-paquets : sbuild, options de construire-deb (16, Debian 12), noble au lieu de bookworm
  local r=0 t; t=$(date +%s)
  dans sbuild --chroot-mode=unshare --chroot=/w/noble-amd64.tar --dist=noble --arch=amd64 --no-apt-update --no-apt-upgrade \
    --no-apt-distupgrade --no-run-lintian --no-run-autopkgtest --no-run-piuparts --no-source-only-changes "--build-dir=$2" \
    "--extra-package=$3" "--chroot-setup-commands=truncate -s 0 /etc/apt/sources.list" /w/src/essai-u24_1.0.dsc > "$W/$1.court" 2>&1 || r=$?
  # hors terminal, sbuild n'écrit que son bilan sur la sortie ; le journal complet est le .build du dossier de sortie (passage 1)
  local n; n=$(ns find "$W$2" -type f -name '*.build' | wc -l)
  ns find "$W$2" -type f -name '*.build' -exec cat {} + > "$W/$1.out"
  attendu "journaux .build ($1)" "$n" 1
  echo "sbuild ($1) : rc $r en $(($(date +%s) - t)) s ; $(wc -l < "$W/$1.out") lignes"
  RC=$r
}
extrait() { sed 's/^/  | /' | cut -c1-200; }
nettoyer() {
  if [ -e "$HOME/.cache/supply-chain-poc/16/u24-sb089" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-sb089" -delete || echo "  find : code $?"
  fi
  echo "dossier de travail effacé : $([ -e "$HOME/.cache/supply-chain-poc/16/u24-sb089" ] && echo non || echo oui)"
}
principal() {
  echo "# Brique 16, Ubuntu 24.04, essai de sbuild 0.89.3 : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  local mem disque; mem=$(awk '/^MemAvailable/ {print int($2 / 1024)}' /proc/meminfo); disque=$(($(stat -f -c '%a * %S' /home) / 1048576))
  echo "## 0. entrées"
  attendu "arbre de travail propre hors 01-forgejo-sync" "$PROPRE" 0
  attendu "mémoire ($mem Mo) et place de /home ($disque Mo) suffisantes" "$([ "$mem" -ge "$SEUIL_MO" ] && [ "$disque" -ge "$DISQUE_MO" ] && echo oui || echo non)" oui
  attendu "SB-1 chroot de BE1b" "$(h256 "$TAR")" 835c2f4a641250b1bc82fdde844bc1258c7e51dde1be1c41c160879cdcaeaa67
  attendu "SB-1 sbuild du substitut" "$(awk '/^Package: /{p = $2} /^Version: / && (p == "sbuild" || p == "libsbuild-perl") {print p "=" $2}' "$LINTIAN/var/lib/dpkg/status" | sort | paste -sd' ')" \
    "libsbuild-perl=0.89.3+deb13u4 sbuild=0.89.3+deb13u4"
  [ "$KO" = 0 ] || return
  mkdir -p "$W/w" "$W/cle"
  touch "$W/repere"
  echo "## 1. trousseau d'Ubuntu (voie de la tâche fusionnée)"
  attendu "SB-2 ubuntu-keyring : sha256 de la liste du chroot" "$(h256 "$CLE")" "$(awk '$1 == "ubuntu-keyring" {print $4}' "$LISTE")"
  dpkg-deb -x "$CLE" "$W/cle" || { arret "extraction d'ubuntu-keyring"; return; }
  attendu "SB-2 trousseau extrait égal à celui de BE1b (fichiers, différences)" \
    "$(find "$W/cle/etc/apt/trusted.gpg.d" -type f | wc -l) $(diff -r "$W/cle/etc/apt/trusted.gpg.d" "$TROUSSEAU" | wc -l)" "2 0"
  echo "## 2. racine et sources"
  RAC=$W/racine
  ns mkdir "$RAC" && ns cp -a "$LINTIAN/." "$RAC/" || { arret "copie du substitut"; return; }
  ns chmod 755 "$RAC"
  printf 'constructeur:1:65536\n' | ns tee "$RAC/etc/subuid" "$RAC/etc/subgid" > /dev/null
  cp "$TAR" "$W/w/noble-amd64.tar"
  sources
  ns chown -R 1000:1000 "$W/w" || { arret "chown de /w"; return; }
  # shellcheck disable=SC2016
  dans sh -c 'cd /w/src && dpkg-source -q -b essai-u24-1.0 && dpkg-deb --root-owner-group -b /w/doublure /w/extra/fakeroot_0~essai_amd64.deb && ls /w/src /w/extra && id -u && sbuild --version | head -1' \
    > "$W/prep.out" 2>&1 || { arret "paquet source ou doublure"; extrait < "$W/prep.out"; return; }
  extrait < "$W/prep.out"
  attendu "SB-3 interfaces de l'espace" "$(sed -n 's/^interfaces de l espace : //p' "$W/prep.out")" lo
  local ru=0; dans unshare --user --map-root-user true > "$W/ns.out" 2>&1 || ru=$?
  attendu "SB-3 espace d'utilisateurs imbriqué possible (sinon : cause propre à l'hôte)" "$ru" 0
  [ "$KO" = 0 ] || { extrait < "$W/ns.out"; return; }
  echo "## 3. essai"
  construire essai /w/sortie /w/extra
  attendu "SB-4 sbuild : code et statut" "$RC $(sed -n 's/^Status: //p' "$W/essai.out" | tail -1)" "0 successful"
  if [ "$RC" != 0 ]; then tail -n 80 "$W/essai.out" | extrait; return; fi
  grep '^RELEVE' "$W/essai.out" | extrait
  attendu "SB-5 lignes du journal qui citent dumb-init, hors relevé du paquet" "$(grep -v '^RELEVE' "$W/essai.out" | grep -c dumb-init || true)" 0
  attendu "SB-5 dumb-init dans le chroot de construction" "$(sed -n 's/^RELEVE dumb-init //p' "$W/essai.out" | sort -u)" absent
  attendu "SB-6 étape « Install fakeroot » jouée" "$(grep -c 'Install fakeroot' "$W/essai.out" || true)" 1
  attendu "SB-6 doublure appelée" "$(grep -c 'DOUBLURE' "$W/essai.out" || true)" 0
  mesure "SB-6 paquets installés par sbuild" "$(sed -n 's/^Setting up \([^ :]*\).*/\1/p' "$W/essai.out" | sort -u | paste -sd' ')" \
    "fakeroot sbuild-build-depends-fakeroot-dummy sbuild-build-depends-main-dummy"
  attendu "SB-7 lignes apt en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/essai.out" || true)" 0
  mesure "SB-7 interfaces pendant la compilation" "$(sed -n 's/^RELEVE interfaces *//p' "$W/essai.out" | sort -u | sed 's/ *$//')" lo
  mesure "SB-8 système et compilateur" "$(sed -nE 's/^RELEVE pid1 .* ; uid [0-9]+ ; (.*)$/\1/p' "$W/essai.out" | sort -u)" "ubuntu 24.04 ; 13.3.0"
  attendu "SB-9 fichiers .deb et .buildinfo produits" "$(find "$W/w/sortie" -name '*.deb' -type f | wc -l) $(find "$W/w/sortie" -name '*.buildinfo' -type f | wc -l)" "1 1"
  ns cat "$W/w/sortie/essai-u24_1.0_amd64.buildinfo" > "$W/bi" 2>&1
  mesure "SB-9 .buildinfo : Build-Origin et dpkg" "$(sed -n 's/^Build-Origin: //p' "$W/bi") $(sed -nE 's/^ dpkg \(= ([^)]*)\).*/\1/p' "$W/bi")" "Ubuntu 1.22.6ubuntu6.6"
  echo "## 4. contre-épreuve, sans la doublure"
  construire contre /w/sortie-ce /w/vide
  mesure "SB-10 échec attendu : code non nul, étape" "$([ "$RC" != 0 ] && echo échec || echo réussite) $(sed -n 's/^Fail-Stage: //p' "$W/contre.out" | tail -1)" "échec install-deps"
  grep -E '^(E:|Unable to|The following packages have unmet)| Depends: ' "$W/contre.out" | head -5 | extrait
  echo "## 5. effets"
  attendu "06/lintian/chroot : chemins plus récents que le repère" "$(ns find "$LINTIAN" -xdev -newer "$W/repere" | wc -l)" 0
}
PROPRE=$(git status --porcelain | grep -v ' poc/bricks/01-forgejo-sync/README.md$' | grep -c . || true)
RAC=; RC=0
trap 'nettoyer | tee -a "$J"' EXIT
principal 2>&1 | sed -u -e "s#$HOME#~#g" -e 's/@/(at)/g' | tee "$J"
echo "# fin $(date -u +%FT%TZ) : $(grep -c '^OK ' "$J") OK, $(grep -c '^KO ' "$J") KO, $(grep -c '^ÉCART ' "$J") écart(s), $(grep -c '^ARRÊT ' "$J") arrêt(s)" | tee -a "$J"
! grep -qE '^(KO|ARRÊT) ' "$J"
