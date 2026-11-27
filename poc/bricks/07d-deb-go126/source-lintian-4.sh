#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (2026-11-27), pas R2, partie hôte (sur avis du conseiller) : paquet source refait sur l'hôte avec les
# commandes de lintian-go.sh (tar de l'arbre amont, dpkg-source -b), pour un témoin et pour la 1.0.0-4, puis lintian 2.122.0 de la
# racine de la 06 sur les deux sources (hors réseau, root projeté par unshare).
#   témoin  : debian/ du commit bf5ad049 (packaging 1.0.0-3) et src du banc G (égal aux entrées de l'essai, P4 de deb-go.sh) ; le .dsc
#             doit égaler celui du pod de l'essai de la 1.0.0-3 (793d29fd, deb-go-lintian.log), ce qui valide la méthode ;
#   1.0.0-4 : debian/ de packaging/ (copyright validé d8a1747f), même src ; son .dsc est la prédiction de L0 de deb-go-4.sh.
# Lecture seule hors du dossier de travail ci-dessous et de /tmp/07d-src4 dans la racine de lintian (retiré à la fin).
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
C=$HOME/.cache/supply-chain-poc/06/lintian/chroot
B=$HOME/.cache/supply-chain-poc/07d/banc-pod
X=$HOME/.cache/supply-chain-poc/07d/source-lintian-4
PKGV=poc/bricks/07d-deb-go126/packaging
NS=(/usr/bin/unshare --map-auto --map-root-user --mount --pid --fork --net)
dans() {
  "${NS[@]}" --mount-proc="$C/proc" /bin/sh -c 'c=$1; shift; /usr/bin/mount --rbind /dev "$c/dev" && exec /usr/bin/chroot "$c" \
    /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin HOME=/root LC_ALL=C.UTF-8 DEBIAN_FRONTEND=noninteractive "$@"' sh "$C" "$@" </dev/null
}
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else KO=$((KO + 1)); echo "KO   $1 : $2 (attendu $3)"; fi; }
sha() { sha256sum < "$1" | cut -c1-64; }
{
echo "# paquets source témoin et 1.0.0-4 refaits sur l'hôte, lintian, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "lintian dans la racine : $(dans dpkg-query -W -f '${Version}' lintian)"
[ ! -e ~/.cache/supply-chain-poc/07d/source-lintian-4 ] || find ~/.cache/supply-chain-poc/07d/source-lintian-4 -delete
[ ! -e ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-src4 ] || "${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-src4 -delete
mkdir -p "$X/deb-temoin" "$X/deb-4"
git archive bf5ad049 "$PKGV/debian" | tar -x -C "$X/deb-temoin" --strip-components=5
cp -a "$PKGV/debian/." "$X/deb-4/"
attendu "packaging/ sans modification hors commit" "$(git status --porcelain -- "$PKGV" | wc -l)" 0
attendu "copyright de la 1.0.0-4 (validé)" "$(sha "$X/deb-4/copyright")" d8a1747ffc5499ca91c50744f331c679a0c42aa9db7c7b969e7e7fec2282310f
attendu "src du banc G (lu)" "$(test -d "$B/G/src" && echo présent)" présent
# Modes de preparer-deb (comme P4 de deb-go.sh) : sans eux, le debian.tar.xz garde les modes g+w de l'umask de l'hôte et le .dsc
# diffère de celui du pod, à contenu égal (passage 1, journal source-lintian-4.log, correction du 27/11/2026)
for v in temoin 4; do
  find "$X/deb-$v" -type d -exec chmod 0755 {} \; ; find "$X/deb-$v" -type f -exec chmod 0644 {} \; ; chmod 0755 "$X/deb-$v/rules"
  attendu "modes de debian/ $v (comme preparer-deb)" "$(find "$X/deb-$v" -mindepth 1 -printf '%P %m\n' | sort | paste -sd',')" \
    "changelog 644,control 644,copyright 644,rules 755,sample-app.lintian-overrides 644,source 755,source/format 644"
done
# Dates : dpkg-source ramène à SOURCE_DATE_EPOCH les seules dates plus récentes que lui ; dans le pod, tous les fichiers de debian/
# sont créés au build, donc tous ramenés. Ici, tous datés de maintenant, pour la même raison (passage -2 : control, rules… du
# 26/11, antérieurs au changelog 1.0.0-4, gardaient leur date ; .dsc 37cb3aac au lieu de celui du pod ; correction du 27/11/2026)
for v in temoin 4; do find "$X/deb-$v" -exec touch {} +; done
attendu "dates de debian/ postérieures au changelog 1.0.0-4" "$(find "$X/deb-temoin" "$X/deb-4" ! -newermt @1795784193 | wc -l)" 0
for v in temoin 4; do
  s=$X/src-$v; mkdir -p "$s"
  c=$X/deb-$v/changelog
  src=$(dpkg-parsechangelog -l "$c" -SSource); ver=$(dpkg-parsechangelog -l "$c" -SVersion); sde=$(dpkg-parsechangelog -l "$c" -STimestamp)
  amont=${ver%-*}
  echo "$v : $src $ver, SOURCE_DATE_EPOCH $sde"
  cp -a "$B/G/src" "$s/$src-$amont"
  tar -C "$s" --sort=name --mtime="@$sde" --owner=0 --group=0 --numeric-owner --mode=go-w,a+rX \
    --format=gnu -cf - "$src-$amont" | gzip -n -9 > "$s/${src}_$amont.orig.tar.gz"
  cp -a "$X/deb-$v" "$s/$src-$amont/debian"
  (cd "$s" && SOURCE_DATE_EPOCH=$sde dpkg-source -q -b "$src-$amont" > /dev/null 2>&1)
  echo "source $v : ${src}_$ver.dsc sha256 $(sha "$s/${src}_$ver.dsc") ; $(cd "$s" && ls ${src}_$ver.* ${src}_$amont.* | while read -r f; do echo "$f $(sha "$f" | cut -c1-16)"; done | paste -sd' ')"
done
attendu "témoin : .dsc égal à celui du pod de la 1.0.0-3" "$(sha "$X/src-temoin/sample-app_1.0.0-3.dsc")" 793d29fdf0c1a7e2db52949c1010cd178d66ee917abd14daf645d9251d012bee
echo "orig.tar.gz de la 1.0.0-4 et du témoin : $(cmp -s "$X/src-4/sample-app_1.0.0.orig.tar.gz" "$X/src-temoin/sample-app_1.0.0.orig.tar.gz" && echo égaux || echo différents) (mtime = SOURCE_DATE_EPOCH du changelog)"
echo "PREDICTION_DSC_4=$(sha "$X/src-4/sample-app_1.0.0-4.dsc")"
"${NS[@]}" /bin/sh -c "mkdir -p '$C/tmp/07d-src4/temoin' '$C/tmp/07d-src4/4' && cp '$X'/src-temoin/*.dsc '$X'/src-temoin/*.tar.* '$C/tmp/07d-src4/temoin/' && cp '$X'/src-4/*.dsc '$X'/src-4/*.tar.* '$C/tmp/07d-src4/4/'"
for f in "temoin /tmp/07d-src4/temoin/sample-app_1.0.0-3.dsc" "4 /tmp/07d-src4/4/sample-app_1.0.0-4.dsc"; do
  set -- $f
  r=0; dans lintian -I --show-overrides "$2" > "$X/lintian-$1.out" 2> "$X/lintian-$1.err" || r=$?
  echo "## lintian -I --show-overrides source $1 : code $r"
  sed 's/^/  /' "$X/lintian-$1.out"; sed 's/^/  err : /' "$X/lintian-$1.err" | head -5
  attendu "lintian source $1 : code" "$r" 0
  attendu "lintian source $1 : étiquettes" "$(sort "$X/lintian-$1.out" | paste -sd'|')" \
    "I: sample-app source: debian-rules-parses-dpkg-parsechangelog [debian/rules:12]|I: sample-app source: debian-watch-file-is-missing"
done
"${NS[@]}" find ~/.cache/supply-chain-poc/06/lintian/chroot/tmp/07d-src4 -delete
attendu "copies retirées de la racine" "$(test -e "$C/tmp/07d-src4" && echo non || echo oui)" oui
echo "## bilan : $N cas, $KO écart(s)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"
cat "$J"
