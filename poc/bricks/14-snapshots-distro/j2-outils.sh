#!/usr/bin/env bash
# Brique 14, J2 : lecture locale, hors ligne, de ce que sait faire dnf reposync (greffon de dnf-plugins-core, déjà au chemin critique,
# « À surveiller » au doc 04), candidat face à Pulp pour l'instantané complet de vault 9.7 (périmètre « 1 : complet »).
# Le paquet lu est le python3-dnf-plugins-core 4.3.0-24.el9_7 de l'image de bootstrap dérivée de la 05 (sha256 de bootstrap-liste.txt),
# extrait par le rpm2cpio de la racine du troisième banc de M1b, sans réseau (même montage que dnfpc-changelog.sh) ; sortie sous
# ~/.cache/supply-chain-poc/14/j2/dnfpc.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j2-outils.sh > poc/bricks/14-snapshots-distro/resultats/j2-outils.log 2>&1
set -euo pipefail
export LC_ALL=C
R=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine
D=$HOME/.cache/supply-chain-poc/05/m1b-boot-20261118T214226Z/outils/m/rpms
F=python3-dnf-plugins-core-4.3.0-24.el9_7.noarch.rpm
S=3da2880ea5da6191bebb5f5fcdb66a807b04a58237011046d91c84db456d58bf
X=$HOME/.cache/supply-chain-poc/14/j2/dnfpc
echo "# j2-outils.sh, début $(date -u +%FT%TZ)"
[ "$(sha256sum "$D/$F" | cut -c1-64)" = "$S" ] && echo "OK   $F : sha256 conforme à bootstrap-liste.txt de la 05" || { echo "KO   empreinte différente"; exit 1; }
mkdir -p "$X"
unshare --map-auto --map-root-user --mount -n sh -c "mount --bind -o ro '$D' '$R/mnt' && chroot '$R' rpm2cpio /mnt/$F" > "$X/dnfpc.cpio" 2>/dev/null
(cd "$X" && cpio -idmu --quiet '*reposync.py' < dnfpc.cpio)
P=$X/usr/lib/python3.9/site-packages/dnf-plugins/reposync.py
echo "reposync.py : sha256 $(sha256sum "$P" | cut -c1-64)"
echo "## options"
grep -n -E "add_argument\('-" "$P" | grep -o -E "'--[a-z-]+'" | tr '\n' ' '; echo
grep -n -A1 -E "'--(download-metadata|gpgcheck|newest-only|delete)'" "$P" | grep -o -E "help=_\('[^']*" | sed "s/help=_('/  aide : /"
echo "## métadonnées : copie confiée à libdnf"
grep -n -A3 'def download_metadata' "$P" | sed 's/^/  /'
echo "## --newest-only et modules"
grep -n -A8 'def _get_latest' "$P" | sed 's/^/  /'
echo "## racine b-all de la 05 (banc m1b-boot-langue) : reposync jouable sans installation ?"
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
unshare --map-auto --map-root-user -n chroot "$B" rpm -q dnf python3-dnf-plugins-core rocky-release 2>&1 | sed 's/^/  /'
echo "  reposync.py de b-all : sha256 $(sha256sum "$B/usr/lib/python3.9/site-packages/dnf-plugins/reposync.py" | cut -c1-64)"
echo "  dnf-3 reposync --help sans réseau : $(unshare --map-auto --map-root-user -n chroot "$B" /usr/bin/dnf-3 reposync --help 2>/dev/null | grep -c '^usage: dnf reposync') ligne d'usage"
for f in /etc/pki/tls/certs/ca-bundle.crt /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9 /etc/resolv.conf /etc/dnf/dnf.conf; do
  echo "  $f : $( [ -e "$B$f" ] && echo présent || echo absent)"
done
echo "## types de métadonnées des quatre dépôts de vault 9.7 (lecture du 03/12)"
W=$(find "$HOME/.cache/supply-chain-poc/14" -maxdepth 1 -type d -name 'meta97-*' | sort | tail -1)
for n in baseos97 appstream97 crb97 extras97; do
  echo "  $n : $(grep -o 'data type="[a-z_]*"' "$W/$n/repomd.xml" | sed 's/data type=//; s/"//g' | tr '\n' ' ')"
done
echo "# fin $(date -u +%FT%TZ)"
