#!/usr/bin/env bash
# Brique 14, J4 sur l'hôte (lieu retenu sur « Hôte », 2026-12-03T11:57:27Z), sans accord : aucune requête réseau, rien d'installé sur
# l'hôte, ni le vrai Zot ni le cluster. Prédictions H1 à H4 écrites avant (resultats/j3-predictions.md).
#   1. H1 : j3-archive-banc.sh rejoué dans le dossier de J4 (archive assemblée, aller et retour dans un Zot jetable, racine de 222
#      paquets installée par dnf depuis l'archive restaurée, témoins R4 à R6).
#   2. H2 : dans cette racine, sous un espace de noms sans réseau (garde-fou lo seul), rpmbuild -bs puis --rebuild de sample-app, avec
#      les sources de ~/.cache/supply-chain-poc/packaging contrôlées par son SHA256SUMS et les quatre macros de mock de la 05
#      (s1.sh, lignes 467 à 470).
#   3. H3 : sha256 du src.rpm, du rpm et du binaire comparés à M3 (rpm de M3 : copie de banc-m4c-comparaison-copie/m3, 864d55f4…).
#   4. H4 : copie du spec avec « BuildRequires: protobuf-compiler » : dnf builddep contre l'archive (résolu, téléchargement refusé),
#      puis rpmbuild -bb (« Failed build dependencies »).
# Les racines appartiennent aux uid de l'espace de noms : à effacer par « unshare --map-auto --map-root-user find … -delete ».
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j4-hote.sh > poc/bricks/14-snapshots-distro/resultats/j4-hote.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/14/j4
P=$HOME/.cache/supply-chain-poc/packaging
M3=$HOME/.cache/supply-chain-poc/05/banc-m4c-comparaison-copie/m3/sample-app-1.0.0-2.el9.x86_64.rpm
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
O=$J/hote-$(date -u +%Y%m%dT%H%M%SZ)
court() { echo "~/${1#"$HOME"/}"; }
echo "# j4-hote.sh, début $(date -u +%FT%TZ)"
echo "sortie : $(court "$O")"
(cd "$P" && grep -E '  (sample-app-1\.0\.0\.tar\.gz|sample-app\.spec)$' SHA256SUMS | sha256sum -c -) | sed 's/^/sources : /'
echo "sources : $(cd "$P" && sha256sum sample-app-1.0.0.tar.gz sample-app.spec | cut -c1-16 | paste -sd' ') (tar.gz, spec)"
[ "$(sha256sum "$M3" | cut -c1-64)" = 864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f ] && echo "rpm de M3 : 864d55f4… (s1-m3_build1.log)" || { echo "KO   rpm de M3 différent de s1-m3_build1.log"; exit 1; }
mkdir -p "$J"

echo "## 1. H1 : chaîne de l'archive (j3-archive-banc.sh)"
ARCHIVE_O=$O bash "$here/j3-archive-banc.sh" | sed "s#$HOME#~#g" | grep -E '^(OK|KO)|transaction|^installe|^temoin|^inverse|^altere' | sed 's/^/  /'
[ -d "$O/ir-installe/usr" ] || { echo "KO   racine absente"; exit 1; }

echo "## 2. H2 : construction dans la racine installée depuis l'archive"
mkdir -p "$O/src" "$O/res"; cp "$P/sample-app-1.0.0.tar.gz" "$P/sample-app.spec" "$O/src/"
python3 -I - "$O/src/sample-app.spec" "$O/src/temoin.spec" <<'PY'
import sys
s = open(sys.argv[1]).read(); a = "BuildRequires:  nodejs\n"
assert s.count(a) == 1
open(sys.argv[2], 'w').write(s.replace(a, a + "BuildRequires:  protobuf-compiler\n"))
PY
cat > "$O/construire.sh" <<'EOF'
set -u
i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' '); [ "$i" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
R=$O/ir-installe
mount -t proc proc "$R/proc" || exit 1
for d in null zero urandom random; do touch "$R/dev/$d" && mount --bind "/dev/$d" "$R/dev/$d" || exit 1; done
mount -t tmpfs tmpfs "$R/tmp" || exit 1
mkdir -p "$R/builddir/build/SOURCES" "$R/builddir/build/SPECS" "$R/res"
cp "$O/src/sample-app-1.0.0.tar.gz" "$R/builddir/build/SOURCES/"; cp "$O/src/sample-app.spec" "$O/src/temoin.spec" "$R/builddir/build/SPECS/"
rb() { chroot "$R" env -i HOME=/builddir PATH=/usr/bin:/usr/sbin LC_ALL=C TZ=UTC rpmbuild --define '_topdir /builddir/build' \
  --define '_buildhost reproducible' --define 'source_date_epoch_from_changelog 1' --define 'use_source_date_epoch_as_buildtime 1' \
  --define 'clamp_mtime_to_source_date_epoch 1' "$@"; }
t=$(date +%s); rb -bs /builddir/build/SPECS/sample-app.spec > "$O/rpmbuild-bs.log" 2>&1; echo "--- bs $? $(($(date +%s) - t))"
t=$(date +%s); rb --rebuild /builddir/build/SRPMS/sample-app-1.0.0-2.el9.src.rpm > "$O/rpmbuild-rebuild.log" 2>&1; echo "--- rebuild $? $(($(date +%s) - t))"
chroot "$R" env -i HOME=/builddir PATH=/usr/bin:/usr/sbin LC_ALL=C rpm -i --define '_topdir /builddir/build2' /builddir/build/SRPMS/sample-app-1.0.0-2.el9.src.rpm > "$O/rpm-i.log" 2>&1; echo "--- rpm-i $?"
t=$(date +%s); rb --define '_topdir /builddir/build2' -bb /builddir/build2/SPECS/sample-app.spec > "$O/rpmbuild-bb.log" 2>&1; echo "--- bb $? $(($(date +%s) - t))"
mkdir -p "$O/res/bb" && cp "$R/builddir/build2/RPMS/x86_64/"*.rpm "$O/res/bb/"
cp "$O/src/sample-app-1.0.0.tar.gz" "$R/builddir/build/SOURCES/"
rb -bb /builddir/build/SPECS/temoin.spec > "$O/rpmbuild-temoin.log" 2>&1; echo "--- temoin $?"
cp "$R/builddir/build/SRPMS/"*.src.rpm "$R/builddir/build/RPMS/x86_64/"*.rpm "$O/res/" 2>/dev/null
for f in "$R/builddir/build/SRPMS/"*.rpm "$R/builddir/build/RPMS/x86_64/"*.rpm; do chroot "$R" rpm -qp --qf '--- entete %{NEVRA}.rpm %{BUILDHOST} %{BUILDTIME}\n' "${f#"$R"}"; done
mkdir -p "$R/tmp/a" "$R/tmp/b" && cp "$M3" "$R/tmp/m3.rpm"
chroot "$R" sh -c 'cd /tmp/a && rpm2cpio /builddir/build/RPMS/x86_64/sample-app-1.0.0-2.el9.x86_64.rpm | cpio -idm --quiet && cd /tmp/b && rpm2cpio /tmp/m3.rpm | cpio -idm --quiet && cd /tmp && for x in $(cd a && find . -type f | sort); do echo "--- fichier $x $(sha256sum < a/$x | cut -c1-16) $(sha256sum < b/$x 2>/dev/null | cut -c1-16)"; done; echo "--- fichiers m3 $(cd b && find . -type f | wc -l) ; nôtres $(cd a && find . -type f | wc -l)"'
for q in BUILDHOST BUILDTIME PAYLOADDIGEST SIGMD5 SHA256HEADER SIZE ARCHIVESIZE RPMVERSION OPTFLAGS PLATFORM; do
  echo "--- champ $q $(chroot "$R" rpm -qp --qf "%{$q}" /builddir/build/RPMS/x86_64/sample-app-1.0.0-2.el9.x86_64.rpm 2>/dev/null | cut -c1-40) | $(chroot "$R" rpm -qp --qf "%{$q}" /tmp/m3.rpm 2>/dev/null | cut -c1-40)"
done
EOF
O=$O M3=$M3 unshare --map-auto --map-root-user --mount --pid --fork --net sh "$O/construire.sh" > "$O/construire.out" 2>&1 || true
grep -q 'GARDE-FOU' "$O/construire.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
sed -n 's/^--- \(bs\|rebuild\) \([0-9]*\) \([0-9]*\)$/rpmbuild \1 : code \2 en \3 s/p' "$O/construire.out"
grep -h -E '^(error|erreur|E: )|Failed|No such' "$O/rpmbuild-bs.log" "$O/rpmbuild-rebuild.log" 2>/dev/null | head -5 | sed 's/^/  /' || true
grep '^--- entete' "$O/construire.out" | sed 's/^--- entete /en-tête : /'
for f in "$O/res/"*.rpm; do [ -e "$f" ] && echo "produit : ${f##*/} sha256 $(sha256sum "$f" | cut -c1-64)"; done
s=$(sha256sum "$O/res/sample-app-1.0.0-2.el9.src.rpm" 2>/dev/null | cut -c1-64 || true); r=$(sha256sum "$O/res/sample-app-1.0.0-2.el9.x86_64.rpm" 2>/dev/null | cut -c1-64 || true)
grep -q '^--- rebuild 0 ' "$O/construire.out" && [ -n "$r" ] && grep -q 'sample-app-1.0.0-2.el9.x86_64.rpm reproducible 1794787200' "$O/construire.out" && echo "OK   H2 : construit sans réseau depuis l'archive, BUILDHOST reproducible, BUILDTIME 1794787200" || echo "KO   H2"

echo "## 3. H3 : comparaison à M3"
echo "src.rpm : $( [ "$s" = c802e60a511c140e3a6761752b0c9966b2d8959a909d2a3b73d85f9b4bfd1128 ] && echo 'égal à M3' || echo "différent de M3 (c802e60a…), ${s:0:16}…")"
echo "rpm : $( [ "$r" = 864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f ] && echo 'égal à M3' || echo "différent de M3 (864d55f4…), ${r:0:16}…")"
grep '^--- fichier' "$O/construire.out" | sed 's/^--- fichier /fichier (nôtre | M3) : /'
grep '^--- fichiers' "$O/construire.out" | sed 's/^--- //'
grep '^--- champ' "$O/construire.out" | sed 's/^--- champ /champ (nôtre | M3) : /'

grep '^--- \(rpm-i\|bb\) ' "$O/construire.out" | sed 's/^--- /H3b, /'
r2=$(sha256sum "$O/res/bb/sample-app-1.0.0-2.el9.x86_64.rpm" 2>/dev/null | cut -c1-64 || true)
[ "$r2" = 864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f ] && echo "OK   H3b : rpm -i puis rpmbuild -bb, rpm égal à celui de M3 (864d55f4…)" || echo "KO   H3b : rpm ${r2:0:16}…, M3 864d55f4…"
echo "## 4. H4 : témoin négatif"
grep '^--- temoin' "$O/construire.out" | sed 's/^--- temoin /rpmbuild -bb du spec témoin : code /'
grep -h -E 'Failed build dependencies|protobuf' "$O/rpmbuild-temoin.log" | head -3 | sed 's/^/  /' || true
mkdir -p "$O/log-builddep"
cat > "$O/builddep.sh" <<'EOF'
set -u
i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' '); [ "$i" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
mount -t overlay overlay -o "lowerdir=$B,upperdir=$O/haut,workdir=$O/travail" "$O/racine" || exit 1
for d in null zero urandom random; do touch "$O/racine/dev/$d" && mount --bind "/dev/$d" "$O/racine/dev/$d"; done
mount -t proc proc "$O/racine/proc"
for d in baseos appstream crb extras; do mkdir -p "$O/racine/mnt/$d" && mount --bind -o ro "$O/restaure/$d" "$O/racine/mnt/$d"; done
mount --bind "$O" "$O/racine/srv"
for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs "$O/racine/$d"; done
chroot "$O/racine" /usr/bin/dnf-3 -c /srv/archive.conf --setopt=cachedir=/srv/cache-builddep --setopt=logdir=/srv/log-builddep \
  --installroot=/srv/ir-installe --releasever=9 -y builddep /srv/src/temoin.spec
echo "--- dnf code $?"
EOF
B=$B O=$O unshare --map-auto --map-root-user --mount --pid --fork --net sh "$O/builddep.sh" > "$O/builddep.out" 2>&1 || true
grep -q 'GARDE-FOU' "$O/builddep.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
echo "dnf builddep : $(grep '^--- dnf code' "$O/builddep.out" | sed 's/^--- //') ; $(grep -c -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/builddep.out" || true) paquets dans la transaction"
grep -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/builddep.out" | awk '{print "  " $1 "-" $3 " (" $4 ")"}' | head -5
grep -i -E 'Error opening|error' "$O/builddep.out" | sed "s#$HOME#~#g" | head -3 | cut -c1-200 | sed 's/^/  /' || true
e=$(grep -i 'Error opening' "$O/builddep.out" | grep -c protobuf || true)
grep -q '^--- temoin [1-9]' "$O/construire.out" && grep -q 'Failed build dependencies' "$O/rpmbuild-temoin.log" && [ "$e" -ge 1 ] && ! grep -q '^--- dnf code 0' "$O/builddep.out" && echo "OK   H4 : protobuf-compiler résolu contre l'archive, téléchargement refusé ; rpmbuild refusé sans lui" || echo "KO   H4 : erreurs d'ouverture citant protobuf $e"
echo "# fin $(date -u +%FT%TZ)"
