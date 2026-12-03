#!/usr/bin/env bash
# Brique 14, J4 : cumul de deux verrous dans l'archive et construction du spec témoin, hors ligne et sans accord (aucune requête réseau,
# rien d'installé sur l'hôte, ni le vrai Zot ni le cluster). Prédictions T2 à T5 écrites avant le passage réseau (resultats/j3-predictions.md).
# Entrées : sources de l'archive de J3 (222 rpm de la 05, métadonnées signées), et les 7 fichiers tirés par « j4-temoin-positif.sh reseau »
# (2 rpm de protobuf, 5 fichiers de métadonnées de BaseOS).
#   T2  BaseOS complet : les 9 fichiers cités par le repomd présents, makecache tenu.
#   T3  Zot jetable : verrou 1 (222 rpm) puis verrou 2 (224 rpm) poussés ; les deux restaurés dans le même arbre ; 224 rpm distincts au
#       sha256 du primary signé ; croissance du stockage au second verrou.
#   T4  dnf de b-all : racine des 222 NEVRA, puis builddep du spec témoin (protobuf, protobuf-compiler), gpgcheck=1, sans réseau ;
#       rpmbuild -bs puis rpm -i et rpmbuild -bb du spec témoin (forme de mock).
#   T5  rpm binaire du spec témoin comparé à celui de M3 (864d55f4…).
# Racines sous les uid de l'espace de noms : à effacer par « unshare --map-auto --map-root-user find … -delete ».
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j4-cumul.sh > poc/bricks/14-snapshots-distro/resultats/j4-cumul.log 2>&1
set -euo pipefail
export LC_ALL=C
ZOT=$HOME/.local/share/mise/installs/aqua-project-zot-zot/2.1.22/zot
ORAS=$HOME/.local/share/mise/installs/aqua-oras-project-oras/1.3.6/oras
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
court() { echo "~/${1#"$HOME"/}"; }
lo_seul() { [ "$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')" = 'lo ' ]; }

if [ "${1:-}" = zot ]; then # rejoué par le script dans « unshare --map-root-user --net »
  O=$2
  lo_seul || { echo "KO   partie Zot : réseau présent"; exit 1; }
  ip link set lo up
  mkdir -p "$O/zot/store"; echo '{}' > "$O/zot/identifiants.json"
  printf '{"distSpecVersion": "1.1.1", "storage": {"rootDirectory": "%s", "dedupe": true, "gc": false}, "http": {"address": "127.0.0.1", "port": "5099"}, "log": {"level": "warn", "output": "%s"}}\n' "$O/zot/store" "$O/zot/zot.log" > "$O/zot/zot.json"
  "$ZOT" serve "$O/zot/zot.json" > "$O/zot/zot.out" 2>&1 & zp=$!
  trap 'kill $zp 2>/dev/null || true' EXIT
  for n in $(seq 50); do curl -s -o /dev/null http://127.0.0.1:5099/v2/ && break; sleep 0.2; done
  op() { "$ORAS" "$1" --plain-http --registry-config "$O/zot/identifiants.json" "${@:2}"; }
  for d in baseos appstream crb extras; do
    mapfile -t F < <(cd "$O/source/$d" && find repodata -type f | sort)
    r=$(sha256sum "$O/source/$d/repodata/repomd.xml" | cut -c1-16)
    (cd "$O/source/$d" && op push "127.0.0.1:5099/banc/rocky-9.7/$d-meta:$r" "${F[@]}") > "$O/zot/push-$d.out" 2>&1 || { echo "KO   push $d"; exit 1; }
    op pull "127.0.0.1:5099/banc/rocky-9.7/$d-meta:$r" -o "$O/restaure/$d" > "$O/zot/pull-$d.out" 2>&1 || { echo "KO   pull $d"; exit 1; }
    echo "métadonnées $d : ${#F[@]} fichiers, étiquette $r"
  done
  for v in 1 2; do
    mapfile -t F < "$O/verrou$v.txt"; e=$(sha256sum "$O/verrou$v.txt" | cut -c1-16)
    (cd "$O/source" && op push "127.0.0.1:5099/banc/rocky-9.7/verrou:$e" "${F[@]}") > "$O/zot/push-v$v.out" 2>&1 || { echo "KO   push du verrou $v"; tail -3 "$O/zot/push-v$v.out"; exit 1; }
    echo "verrou $v : ${#F[@]} rpm, étiquette $e ; stockage de Zot après lui : $(du -sb "$O/zot/store" | cut -f1) octets"
    echo "$e" > "$O/etiquette$v"
  done
  for v in 1 2; do
    op pull "127.0.0.1:5099/banc/rocky-9.7/verrou:$(cat "$O/etiquette$v")" -o "$O/restaure" > "$O/zot/pull-v$v.out" 2>&1 || { echo "KO   pull du verrou $v dans l'arbre commun"; tail -3 "$O/zot/pull-v$v.out"; exit 1; }
    echo "verrou $v restauré dans l'arbre commun : $(find "$O/restaure" -name '*.rpm' | wc -l) rpm présents"
  done
  exit 0
fi

B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
BASEOS=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd
LOCAL=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
P=$HOME/.cache/supply-chain-poc/packaging
M3=$HOME/.cache/supply-chain-poc/05/banc-m4c-comparaison-copie/m3/sample-app-1.0.0-2.el9.x86_64.rpm
J3=$HOME/.cache/supply-chain-poc/14/j3
J=$HOME/.cache/supply-chain-poc/14/j4
T=$(find "$J" -maxdepth 1 -type d -name 'temoin-2*' | sort | tail -1)
META=$(find "$J3" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)
EXTRAS=$(find "$J3" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)/copie/extras
LISTE=$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt
O=$J/cumul-$(date -u +%Y%m%dT%H%M%SZ)
echo "# j4-cumul.sh, début $(date -u +%FT%TZ)"
echo "sortie : $(court "$O") ; fichiers du témoin : $(court "$T")"
[ "$(sha256sum "$M3" | cut -c1-64)" = 864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f ] || { echo "KO   rpm de M3"; exit 1; }
(cd "$P" && grep -E '  (sample-app-1\.0\.0\.tar\.gz|sample-app\.spec)$' SHA256SUMS | sha256sum -c --quiet -) && echo "sources : contrôlées par SHA256SUMS"
mkdir -p "$O/source/baseos" "$O/restaure"
cp -r "$BASEOS/repodata" "$O/source/baseos/"; cp "$T/baseos-repodata/"* "$O/source/baseos/repodata/"
for d in appstream crb; do mkdir -p "$O/source/$d"; cp -r "$META/$d/copie/$d/repodata" "$O/source/$d/"; done
mkdir -p "$O/source/extras"; cp -r "$EXTRAS/repodata" "$O/source/extras/"

echo "## T2 : BaseOS complet, et assemblage des deux verrous contrôlé contre les primary signés"
python3 -I - "$LISTE" "$LOCAL" "$T" "$O" <<'PY'
import gzip, hashlib, os, shutil, sys, xml.etree.ElementTree as E
liste, local, t, o = sys.argv[1:5]; src = os.path.join(o, 'source')
R = {'r': 'http://linux.duke.edu/metadata/repo'}; C = '{http://linux.duke.edu/metadata/common}'
rd = os.path.join(src, 'baseos', 'repodata')
cites = [x.find('r:location', R).get('href') for x in E.parse(os.path.join(rd, 'repomd.xml')).getroot().findall('r:data', R)]
absents = [h for h in cites if not os.path.exists(os.path.join(src, 'baseos', h))]
print(f"{'OK' if not absents else 'KO'}   BaseOS : {len(cites) - len(absents)} fichiers cités présents sur {len(cites)}")
prim = {}
for d in ('baseos', 'appstream', 'crb'):
    r = os.path.join(src, d, 'repodata')
    h = next(x.find('r:location', R).get('href') for x in E.parse(os.path.join(r, 'repomd.xml')).getroot().findall('r:data', R) if x.get('type') == 'primary')
    for p in E.parse(gzip.open(os.path.join(r, os.path.basename(h)))).getroot().findall(C + 'package'):
        prim[(d, p.find(C + 'location').get('href'))] = p.find(C + 'checksum').text
v1 = []
for l in open(liste):
    u = l.split()[0]; d = u.split('/9.7/')[1].split('/')[0].lower(); v1.append((d, u.split('/os/', 1)[1], os.path.join(local, os.path.basename(u))))
v2 = v1 + [('appstream', 'Packages/p/protobuf-3.14.0-17.el9_7.x86_64.rpm', os.path.join(t, 'appstream', 'protobuf-3.14.0-17.el9_7.x86_64.rpm')),
           ('crb', 'Packages/p/protobuf-compiler-3.14.0-17.el9_7.x86_64.rpm', os.path.join(t, 'crb', 'protobuf-compiler-3.14.0-17.el9_7.x86_64.rpm'))]
ko = 0
for d, h, f in v2:
    if hashlib.sha256(open(f, 'rb').read()).hexdigest() != prim.get((d, h)): print(f"KO   {d} {h} : sha256 différent du primary"); ko = 1; continue
    os.makedirs(os.path.join(src, d, os.path.dirname(h)), exist_ok=True); shutil.copyfile(f, os.path.join(src, d, h))
for n, v in (('1', v1), ('2', v2)):
    open(os.path.join(o, f'verrou{n}.txt'), 'w').write(''.join(f"{d}/{h}\n" for d, h, f in sorted(v)))
print(f"{'OK' if not ko else 'KO'}   verrou 1 : {len(v1)} rpm ; verrou 2 : {len(v2)} rpm ; tous au sha256 du primary signé")
sys.exit(ko or (1 if absents else 0))
PY

echo "## T3 : deux verrous dans un Zot jetable, restaurés dans le même arbre"
unshare --map-root-user --net bash "$0" zot "$O"
n=$(find "$O/restaure" -name '*.rpm' | wc -l)
(cd "$O/source" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum) > "$O/source.sha256"
(cd "$O/restaure" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum) > "$O/restaure.sha256"
cmp -s "$O/source.sha256" "$O/restaure.sha256" && [ "$n" = 224 ] && echo "OK   T3 : $n rpm distincts, arbre restauré égal à la source ($(wc -l < "$O/restaure.sha256") fichiers)" || { echo "KO   T3 : $n rpm"; diff "$O/source.sha256" "$O/restaure.sha256" | head -5; }

echo "## T4 : racine, builddep et construction du spec témoin, sans réseau"
mkdir -p "$O/src" "$O/haut" "$O/travail" "$O/racine" "$O/log"
cp "$P/sample-app-1.0.0.tar.gz" "$O/src/"
python3 -I - "$P/sample-app.spec" "$O/src/temoin.spec" <<'PY'
import sys
s = open(sys.argv[1]).read(); a = "BuildRequires:  nodejs\n"
assert s.count(a) == 1
open(sys.argv[2], 'w').write(s.replace(a, a + "BuildRequires:  protobuf-compiler\n"))
PY
{ printf '[main]\ngpgcheck=1\nrepo_gpgcheck=1\nreposdir=/srv/aucun\ninstall_weak_deps=0\n'
  for n in baseos appstream crb extras; do
    printf '[%s]\nname=%s\nbaseurl=file:///mnt/%s/\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\n' "$n" "$n" "$n"; done; } > "$O/archive.conf"
awk '{n = $1; sub(".*/", "", n); sub("\\.rpm$", "", n); print n}' "$LISTE" > "$O/nevra.txt"
cat > "$O/dnf.sh" <<'EOF'
set -u
i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' '); [ "$i" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
mount -t overlay overlay -o "lowerdir=$B,upperdir=$O/haut,workdir=$O/travail" "$O/racine" || exit 1
for d in null zero urandom random; do touch "$O/racine/dev/$d" && mount --bind "/dev/$d" "$O/racine/dev/$d"; done
mount -t proc proc "$O/racine/proc"
for d in baseos appstream crb extras; do mkdir -p "$O/racine/mnt/$d" && mount --bind -o ro "$O/restaure/$d" "$O/racine/mnt/$d"; done
mount --bind "$O" "$O/racine/srv"
for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs "$O/racine/$d"; done
d() { chroot "$O/racine" /usr/bin/dnf-3 -c /srv/archive.conf --setopt=cachedir=/srv/cache --setopt=logdir=/srv/log --installroot=/srv/ir --releasever=9 -y "$@"; }
d makecache; echo "--- makecache $?"
d install $(cat "$O/nevra.txt") > "$O/installe.out" 2>&1; echo "--- installe $?"
d builddep /srv/src/temoin.spec > "$O/builddep.out" 2>&1; echo "--- builddep $?"
echo "--- rpm $(chroot "$O/racine" rpm --root=/srv/ir -qa | wc -l) $(chroot "$O/racine" rpm --root=/srv/ir -q protobuf protobuf-compiler | grep -c -v 'not installed')"
EOF
B=$B O=$O unshare --map-auto --map-root-user --mount --pid --fork --net sh "$O/dnf.sh" > "$O/dnf.out" 2>&1 || true
grep -q 'GARDE-FOU' "$O/dnf.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
grep '^--- ' "$O/dnf.out" | sed 's/^--- /dnf : /'
echo "builddep : $(grep -c -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/builddep.out" || true) paquets dans la transaction"
grep -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/builddep.out" | awk '{print "  " $1 "-" $3 " (" $4 ")"}' || true
grep -i -E 'error|warning|signature' "$O/builddep.out" | head -3 | sed 's/^/  /' || true
cat > "$O/construire.sh" <<'EOF'
set -u
i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' '); [ "$i" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
R=$O/ir
mount -t proc proc "$R/proc" || exit 1
for d in null zero urandom random; do touch "$R/dev/$d" && mount --bind "/dev/$d" "$R/dev/$d" || exit 1; done
mount -t tmpfs tmpfs "$R/tmp" || exit 1
mkdir -p "$R/builddir/build/SOURCES" "$R/builddir/build/SPECS"
cp "$O/src/sample-app-1.0.0.tar.gz" "$R/builddir/build/SOURCES/"; cp "$O/src/temoin.spec" "$R/builddir/build/SPECS/sample-app.spec"
rb() { chroot "$R" env -i HOME=/builddir PATH=/usr/bin:/usr/sbin LC_ALL=C TZ=UTC rpmbuild --define '_buildhost reproducible' \
  --define 'source_date_epoch_from_changelog 1' --define 'use_source_date_epoch_as_buildtime 1' --define 'clamp_mtime_to_source_date_epoch 1' "$@"; }
rb --define '_topdir /builddir/build' -bs /builddir/build/SPECS/sample-app.spec > "$O/rpmbuild-bs.log" 2>&1; echo "--- bs $?"
chroot "$R" env -i HOME=/builddir PATH=/usr/bin:/usr/sbin LC_ALL=C rpm -i --define '_topdir /builddir/build2' /builddir/build/SRPMS/sample-app-1.0.0-2.el9.src.rpm > "$O/rpm-i.log" 2>&1; echo "--- rpm-i $?"
t=$(date +%s); rb --define '_topdir /builddir/build2' -bb /builddir/build2/SPECS/sample-app.spec > "$O/rpmbuild-bb.log" 2>&1; echo "--- bb $? $(($(date +%s) - t))"
mkdir -p "$O/res" && cp "$R/builddir/build2/RPMS/x86_64/"*.rpm "$R/builddir/build/SRPMS/"*.src.rpm "$O/res/"
chroot "$R" rpm -qp --qf '--- buildrequires %{NAME} : [%{REQUIRENAME} ]\n' /builddir/build/SRPMS/sample-app-1.0.0-2.el9.src.rpm
EOF
O=$O unshare --map-auto --map-root-user --mount --pid --fork --net sh "$O/construire.sh" > "$O/construire.out" 2>&1 || true
grep -q 'GARDE-FOU' "$O/construire.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
grep -E '^--- (bs|rpm-i|bb) ' "$O/construire.out" | sed 's/^--- /rpmbuild et rpm : /'
grep '^--- buildrequires' "$O/construire.out" | sed 's/^--- /src.rpm témoin, /' | cut -c1-200
grep -h -E '^error|Failed' "$O/rpmbuild-bs.log" "$O/rpmbuild-bb.log" 2>/dev/null | head -3 | sed 's/^/  /' || true
grep -q '^--- makecache 0' "$O/dnf.out" && grep -q '^--- builddep 0' "$O/dnf.out" && grep -q '^--- rpm 225 2' "$O/dnf.out" && grep -q '^--- bb 0 ' "$O/construire.out" \
  && echo "OK   T4 : builddep a installé protobuf et protobuf-compiler depuis l'archive (gpgcheck=1), spec témoin construit sans réseau" || echo "KO   T4"

echo "## T5 : empreinte du rpm binaire du spec témoin"
for f in "$O/res/"*.rpm; do echo "produit : ${f##*/} sha256 $(sha256sum "$f" | cut -c1-64)"; done
r=$(sha256sum "$O/res/sample-app-1.0.0-2.el9.x86_64.rpm" 2>/dev/null | cut -c1-64 || true)
[ "$r" = 864d55f486f423cec854cdeecd3458b13e83a5e4f4d70f77345b7e99b808c68f ] && echo "OK   T5 : rpm binaire du spec témoin égal à celui de M3 (864d55f4…)" || echo "KO   T5 : ${r:0:16}…, M3 864d55f4…"
echo "# fin $(date -u +%FT%TZ)"
