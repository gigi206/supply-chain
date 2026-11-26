#!/usr/bin/env bash
# Brique 07d : lintian 2.122.0 (racine de la 06, étape lintian, déjà installée sous ~/.cache/supply-chain-poc/06/lintian/chroot)
# sur les paquets source T et G et sur les deux deb du banc (témoin, go-1). Hôte seul, hors réseau, root projeté (unshare),
# sans espace de noms imbriqué. Paquets source refaits sur l'hôte avec les commandes du script de construire-deb (tar de
# l'arbre amont, dpkg-source -b) ; le .dsc doit égaler celui des pods (b284bd60 pour T, b44a39ea pour G). Les fichiers copiés
# dans la racine (sous /tmp/07d) en sont retirés à la fin. Prédictions : resultats/lintian-go-predictions.md. Un passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
C=$HOME/.cache/supply-chain-poc/06/lintian/chroot
B=$HOME/.cache/supply-chain-poc/07d/banc-pod
X=$HOME/.cache/supply-chain-poc/07d/lintian
TAG=missing-static-built-using-field-for-golang-package
NS=(/usr/bin/unshare --map-auto --map-root-user --mount --pid --fork --net)
dans() {
  "${NS[@]}" --mount-proc="$C/proc" /bin/sh -c 'c=$1; shift; /usr/bin/mount --rbind /dev "$c/dev" && exec /usr/bin/chroot "$c" \
    /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"' sh "$C" "$@" </dev/null
}
{
echo "# lintian sur les sources et les deb du banc, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "lintian dans la racine : $(dans dpkg-query -W -f '${Version}' lintian)"
[ ! -e ~/.cache/supply-chain-poc/07d/lintian ] || "${NS[@]}" find ~/.cache/supply-chain-poc/07d/lintian -delete
[ ! -e ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d ] || "${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d -delete
mkdir -p "$X"
for v in T G; do
  s=$X/src-$v; mkdir -p "$s"
  c=$B/$v/debian/changelog
  src=$(dpkg-parsechangelog -l "$c" -SSource); ver=$(dpkg-parsechangelog -l "$c" -SVersion); sde=$(dpkg-parsechangelog -l "$c" -STimestamp)
  amont=${ver%-*}
  cp -a "$B/$v/src" "$s/$src-$amont"
  tar -C "$s" --sort=name --mtime="@$sde" --owner=0 --group=0 --numeric-owner --mode=go-w,a+rX \
    --format=gnu -cf - "$src-$amont" | gzip -n -9 > "$s/${src}_$amont.orig.tar.gz"
  cp -a "$B/$v/debian" "$s/$src-$amont/debian"
  (cd "$s" && SOURCE_DATE_EPOCH=$sde dpkg-source -q -b "$src-$amont" > /dev/null 2>&1)
  echo "source $v : ${src}_$ver.dsc sha256 $(sha256sum < "$s/${src}_$ver.dsc" | cut -c1-64)"
done
"${NS[@]}" /bin/sh -c "mkdir -p '$C/tmp/07d' && cp '$X'/src-T/*.dsc '$X'/src-T/*.tar.* '$C/tmp/07d/' 2>/dev/null; mkdir -p '$C/tmp/07d/G' && cp '$X'/src-G/*.dsc '$X'/src-G/*.tar.* '$C/tmp/07d/G/' && cp '$B'/temoin/deb/*.deb '$C/tmp/07d/temoin.deb' && cp '$B'/go-1/deb/*.deb '$C/tmp/07d/go-1.deb'"
for f in "source-T /tmp/07d/sample-app_1.0.0-2.dsc" "source-G /tmp/07d/G/sample-app_1.0.0-2.dsc" "deb-temoin /tmp/07d/temoin.deb" "deb-go-1 /tmp/07d/go-1.deb"; do
  set -- $f
  r=0; dans lintian -I "$2" > "$X/$1.out" 2> "$X/$1.err" || r=$?
  echo "## lintian -I $1 : code $r, $(wc -l < "$X/$1.out") ligne(s), $(wc -l < "$X/$1.err") ligne(s) d'erreur"
  sed 's/^/  /' "$X/$1.out"; sed 's/^/  err : /' "$X/$1.err" | head -5
  echo "  tag $TAG : $(grep -c "$TAG" "$X/$1.out")"
done
"${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d -delete
echo "copies retirées de la racine : $(test -e "$C/tmp/07d" && echo non || echo oui)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
