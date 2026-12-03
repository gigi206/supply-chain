#!/usr/bin/env bash
# Brique 14, J3 : banc hors ligne de l'« archive de l'utilisé » (périmètre retenu sur « Archive de l'utilisé », 2026-12-03T10:59:18Z),
# sans accord : aucune requête réseau, rien d'installé sur l'hôte, ni le vrai Zot ni le cluster. Prédictions R1 à R6 écrites avant
# (resultats/j3-predictions.md). Sources déjà sur l'hôte :
#   - les 222 rpm de sample-app, copie à plat de la 05 (m1b-repro3, mêmes sha256 que m4b-liste.txt) ;
#   - les métadonnées signées de vault 9.7 : BaseOS (cache dnf de la 05, repomd fa6d5054…, 4 fichiers cités sur 9), AppStream et
#     CRB (copies « métadonnées seules » du banc réseau), extras (copie complète du banc réseau), chacune avec repomd.xml.asc.
#   1. Assemblage : chaque rpm replacé sous son dépôt au chemin de son URL ; contrôle contre le primary signé (location href et sha256).
#   2. Zot jetable (127.0.0.1:5099, dedupe, gc coupé) dans un espace de noms sans réseau : un artefact de métadonnées par dépôt et un
#      artefact pour le verrou (un fichier par couche) ; pull dans un dossier neuf, arborescence et sha256 comparés.
#   3. dnf de b-all (surcouche, --net, garde-fou lo seul), repo_gpgcheck=1 et gpgcheck=1, contre l'archive restaurée :
#      R3 installation des 222 NEVRA dans une racine vide ; R4 témoin protobuf-compiler (résolu, téléchargement refusé) ;
#      R5 témoin inverse contre le repodata recalculé de la 05 (non résolu) ; R6 repomd.xml d'AppStream altéré (signature refusée).
# Les racines installées appartiennent aux uid de l'espace de noms : à effacer par « unshare --map-auto --map-root-user find … -delete ».
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-archive-banc.sh > poc/bricks/14-snapshots-distro/resultats/j3-archive-banc.log 2>&1
set -euo pipefail
export LC_ALL=C
ZOT=$HOME/.local/share/mise/installs/aqua-project-zot-zot/2.1.22/zot
ORAS=$HOME/.local/share/mise/installs/aqua-oras-project-oras/1.3.6/oras
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
court() { echo "~/${1#"$HOME"/}"; }
lo_seul() { [ "$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')" = 'lo ' ]; }

# --- Partie Zot, rejouée par le script lui-même dans « unshare --map-root-user --net » ---
if [ "${1:-}" = zot ]; then
  O=$2
  lo_seul || { echo "KO   partie Zot : réseau présent"; exit 1; }
  ip link set lo up
  mkdir -p "$O/zot/store"; echo '{}' > "$O/zot/identifiants.json"
  printf '{"distSpecVersion": "1.1.1", "storage": {"rootDirectory": "%s", "dedupe": true, "gc": false}, "http": {"address": "127.0.0.1", "port": "5099"}, "log": {"level": "warn", "output": "%s"}}\n' "$O/zot/store" "$O/zot/zot.log" > "$O/zot/zot.json"
  "$ZOT" serve "$O/zot/zot.json" > "$O/zot/zot.out" 2>&1 & zp=$!
  trap 'kill $zp 2>/dev/null || true' EXIT
  for n in $(seq 50); do curl -s -o /dev/null http://127.0.0.1:5099/v2/ && break; sleep 0.2; done
  echo "zot : HTTP $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:5099/v2/) sur /v2/ (lo seul)"
  op() { "$ORAS" "$1" --plain-http --registry-config "$O/zot/identifiants.json" "${@:2}"; }
  t0=$(date +%s)
  for d in baseos appstream crb extras; do
    mapfile -t F < <(cd "$O/source/$d" && find repodata -type f | sort)
    r=$(sha256sum "$O/source/$d/repodata/repomd.xml" | cut -c1-16)
    (cd "$O/source/$d" && op push "127.0.0.1:5099/banc/rocky-9.7/$d-meta:$r" --artifact-type application/vnd.supply-chain-poc.rpm-meta "${F[@]}") > "$O/zot/push-$d.out" 2>&1 || { echo "KO   push des métadonnées de $d"; tail -3 "$O/zot/push-$d.out"; exit 1; }
    op pull "127.0.0.1:5099/banc/rocky-9.7/$d-meta:$r" -o "$O/restaure/$d" > "$O/zot/pull-$d.out" 2>&1 || { echo "KO   pull des métadonnées de $d"; exit 1; }
    echo "métadonnées $d : ${#F[@]} fichiers, étiquette $r"
  done
  v=$(sha256sum "$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt" | cut -c1-16)
  mapfile -t F < <(cd "$O/source" && find . -path './*/repodata' -prune -o -type f -name '*.rpm' -printf '%P\n' | sort)
  (cd "$O/source" && op push "127.0.0.1:5099/banc/rocky-9.7/verrou:$v" --artifact-type application/vnd.supply-chain-poc.rpm-verrou \
    --export-manifest "$O/zot/manifeste-verrou.json" "${F[@]}") > "$O/zot/push-verrou.out" 2>&1 || { echo "KO   push du verrou"; tail -3 "$O/zot/push-verrou.out"; exit 1; }
  op pull "127.0.0.1:5099/banc/rocky-9.7/verrou:$v" -o "$O/restaure" > "$O/zot/pull-verrou.out" 2>&1 || { echo "KO   pull du verrou"; tail -3 "$O/zot/pull-verrou.out"; exit 1; }
  echo "verrou : ${#F[@]} rpm, étiquette $v (sha256 de m4b-liste.txt), manifeste $(stat -c %s "$O/zot/manifeste-verrou.json") octets"
  echo "aller et retour : $(( $(date +%s) - t0 )) s ; stockage de Zot : $(du -sb "$O/zot/store" | cut -f1) octets"
  exit 0
fi

B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
BASEOS=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd
LOCAL=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
J=$HOME/.cache/supply-chain-poc/14/j3
META=$(find "$J" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)
EXTRAS=$(find "$J" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)/copie/extras
LISTE=$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt
O=${ARCHIVE_O:-$J/archive-banc-$(date -u +%Y%m%dT%H%M%SZ)}
echo "# j3-archive-banc.sh, début $(date -u +%FT%TZ)"
echo "sortie : $(court "$O")"
echo "zot : $(sha256sum "$ZOT" | cut -c1-16)… ; oras : $(sha256sum "$ORAS" | cut -c1-16)… ; liste : $(sha256sum "$LISTE" | cut -c1-16)…"
[ "$(sha256sum "$BASEOS/repodata/repomd.xml" | cut -c1-64)" = fa6d50542ea30eff797235527b46f0d21b7ec4159980f64580b4797589055258 ] || { echo "KO   BaseOS : repomd différent du relevé du 17/11"; exit 1; }
mkdir -p "$O/source" "$O/restaure"
mkdir -p "$O/source/baseos"; cp -r "$BASEOS/repodata" "$O/source/baseos/"
for d in appstream crb; do mkdir -p "$O/source/$d"; cp -r "$META/$d/copie/$d/repodata" "$O/source/$d/"; done
mkdir -p "$O/source/extras"; cp -r "$EXTRAS/repodata" "$O/source/extras/"

echo "## 1. assemblage, contrôlé contre le primary signé"
python3 -I - "$LISTE" "$LOCAL" "$O/source" <<'PY'
import gzip, hashlib, os, shutil, sys, xml.etree.ElementTree as E
liste, local, src = sys.argv[1:4]
R = {'r': 'http://linux.duke.edu/metadata/repo'}; C = '{http://linux.duke.edu/metadata/common}'
prim = {}
for d in ('baseos', 'appstream'):
    rd = os.path.join(src, d, 'repodata')
    h = next(x.find('r:location', R).get('href') for x in E.parse(os.path.join(rd, 'repomd.xml')).getroot().findall('r:data', R) if x.get('type') == 'primary')
    for p in E.parse(gzip.open(os.path.join(rd, os.path.basename(h)))).getroot().findall(C + 'package'):
        prim[(d, p.find(C + 'location').get('href'))] = p.find(C + 'checksum').text
ok = ko = 0; par = {}
for l in open(liste):
    u, s, t = l.split()
    d = u.split('/9.7/')[1].split('/')[0].lower(); href = u.split('/os/', 1)[1]
    f = os.path.join(local, os.path.basename(href))
    v = hashlib.sha256(open(f, 'rb').read()).hexdigest()
    if prim.get((d, href)) != s or v != s:
        print(f"KO   {d} {href} : primary {prim.get((d, href), 'absent')[:16]} liste {s[:16]} fichier {v[:16]}"); ko += 1; continue
    os.makedirs(os.path.join(src, d, os.path.dirname(href)), exist_ok=True)
    shutil.copyfile(f, os.path.join(src, d, href)); ok += 1; par[d] = par.get(d, 0) + 1
print(f"{'OK' if not ko else 'KO'}   R1 : {ok} rpm sur {ok + ko} replacés au location href du primary signé, sha256 du primary = liste = fichier ; " + ", ".join(f"{d} {n}" for d, n in sorted(par.items())))
sys.exit(1 if ko else 0)
PY

echo "## 2. aller et retour dans un Zot jetable"
unshare --map-root-user --net bash "$0" zot "$O"
(cd "$O/source" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum) > "$O/source.sha256"
(cd "$O/restaure" && find . -type f -printf '%P\n' | sort | xargs -d '\n' sha256sum) > "$O/restaure.sha256"
cmp -s "$O/source.sha256" "$O/restaure.sha256" && echo "OK   R2 : $(wc -l < "$O/restaure.sha256") fichiers restaurés, mêmes chemins et mêmes sha256 (liste $(sha256sum "$O/restaure.sha256" | cut -c1-16)…)" || { echo "KO   R2 : restauration différente"; diff "$O/source.sha256" "$O/restaure.sha256" | head -5; exit 1; }

echo "## 3. dnf de b-all contre l'archive restaurée"
mkdir -p "$O/altere"; cp -r "$O/restaure/appstream/repodata" "$O/altere/"
python3 -I - "$O/altere/repodata/repomd.xml" <<'PY'
import re, sys
p = sys.argv[1]; s = open(p).read()
m = re.search(r'<revision>(\d)', s); c = '1' if m.group(1) != '1' else '2'
open(p, 'w').write(s[:m.start(1)] + c + s[m.end(1):])
PY
echo "repomd.xml d'AppStream altéré : $(cmp "$O/restaure/appstream/repodata/repomd.xml" "$O/altere/repodata/repomd.xml" | head -1 | sed "s#$HOME#~#g")"
conf() { # $1 = fichier, $2… = dépôts (nom:dossier sous /mnt:repo_gpgcheck)
  local f=$1; shift
  { printf '[main]\ngpgcheck=1\nrepo_gpgcheck=1\nreposdir=/srv/aucun\ninstall_weak_deps=0\n'
    for x in "$@"; do IFS=: read -r n m g <<< "$x"
      printf '[%s]\nname=%s\nbaseurl=file:///mnt/%s/\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=%s\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\n' "$n" "$n" "$m" "$g"; done; } > "$O/$f"
}
conf archive.conf baseos:baseos:1 appstream:appstream:1 crb:crb:1 extras:extras:1
conf f05.conf fermeture05:f05:0
conf altere.conf appstream:altere:1
mkdir -p "$O/haut" "$O/travail" "$O/racine"
dnf_ns() { # $1 = libellé, $2 = conf, $3… = arguments de dnf après makecache
  local l=$1 c=$2; shift 2
  mkdir -p "$O/log-$l"
  unshare --map-auto --map-root-user --mount --pid --fork --net sh -c "
    i=\$(awk 'NR > 2 {sub(\":\", \"\", \$1); print \$1}' /proc/self/net/dev | tr '\n' ' '); [ \"\$i\" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
    mount -t overlay overlay -o 'lowerdir=$B,upperdir=$O/haut,workdir=$O/travail' '$O/racine' &&
    for d in null zero urandom random; do touch '$O/racine/dev/'\$d && mount --bind /dev/\$d '$O/racine/dev/'\$d; done &&
    mount -t proc proc '$O/racine/proc' &&
    for d in baseos appstream crb extras; do mkdir -p '$O/racine/mnt/'\$d && mount --bind -o ro '$O/restaure/'\$d '$O/racine/mnt/'\$d; done &&
    mkdir -p '$O/racine/mnt/f05' '$O/racine/mnt/altere' &&
    mount --bind -o ro '$LOCAL' '$O/racine/mnt/f05' && mount --bind -o ro '$O/altere' '$O/racine/mnt/altere' &&
    mount --bind '$O' '$O/racine/srv' &&
    for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$O/racine/'\$d; done &&
    chroot '$O/racine' /usr/bin/dnf-3 -c /srv/$c --setopt=cachedir=/srv/cache-$l --setopt=logdir=/srv/log-$l \
      --installroot=/srv/ir-$l --releasever=9 -y makecache &&
    echo '--- makecache tenu' &&
    chroot '$O/racine' /usr/bin/dnf-3 -c /srv/$c --setopt=cachedir=/srv/cache-$l --setopt=logdir=/srv/log-$l \
      --installroot=/srv/ir-$l --releasever=9 $*
    echo \"--- dnf code \$?\"
    echo \"--- rpm \$(chroot '$O/racine' rpm --root=/srv/ir-$l -qa 2>/dev/null | wc -l) \$(chroot '$O/racine' rpm --root=/srv/ir-$l -qa gpg-pubkey 2>/dev/null | wc -l)\"
  " > "$O/$l.out" 2>&1 || true
  grep -q 'GARDE-FOU' "$O/$l.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
  echo "$l : makecache $(grep -q '^--- makecache tenu' "$O/$l.out" && echo tenu || echo 'EN ÉCHEC') ; $(grep '^--- dnf code' "$O/$l.out" | sed 's/^--- //' || echo 'dnf non lancé') ; $(grep -c -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/$l.out" || true) paquets dans la transaction"
}
mapfile -t NEVRA < <(awk '{n = $1; sub(".*/", "", n); sub("\\.rpm$", "", n); print n}' "$LISTE")
t0=$(date +%s)
dnf_ns installe archive.conf -y install "${NEVRA[@]}"
echo "installe : $(( $(date +%s) - t0 )) s"
python3 -I - "$O/installe.out" <<'PY'
import re, sys
pk = [m.groups() for m in (re.match(r'^ (\S+)\s+(x86_64|noarch|i686)\s+(\S+)\s+(\S+)\s', l) for l in open(sys.argv[1], errors='replace')) if m]
par = {}
for n, a, v, r in pk: par[r] = par.get(r, 0) + 1
print("  par dépôt : " + ", ".join(f"{r} {k}" for r, k in sorted(par.items())))
PY
n=$(sed -n 's/^--- rpm \([0-9]*\) .*/\1/p' "$O/installe.out"); k=$(sed -n 's/^--- rpm [0-9]* \([0-9]*\)$/\1/p' "$O/installe.out")
grep -i -E 'scriptlet|error|erreur|warning' "$O/installe.out" | sort | uniq -c | sort -rn | head -5 | sed 's/^/  /' || true
[ "$n" = 223 ] && [ "$k" = 1 ] && grep -q '^--- dnf code 0' "$O/installe.out" && echo "OK   R3 : racine de 222 paquets et la clé gpg-pubkey, signatures vérifiées (gpgcheck=1), tirés de l'archive" || echo "KO   R3 : $n paquets dans la racine, dont gpg-pubkey $k"

dnf_ns temoin archive.conf -y install --downloadonly protobuf-compiler
p=$(grep -c -E '^ protobuf(-compiler)? +x86_64 ' "$O/temoin.out" || true)
e=$(grep -i -E 'protobuf' "$O/temoin.out" | grep -c -i -E 'error|curl|could not|impossible|failed|échec' || true)
grep -i -E 'error|curl' "$O/temoin.out" | sed "s#$HOME#~#g" | head -3 | cut -c1-200 | sed 's/^/  /' || true
[ "$(grep -c -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/temoin.out" || true)" = 19 ] && [ "$p" = 2 ] && [ "$e" -ge 1 ] && ! grep -q '^--- dnf code 0' "$O/temoin.out" && echo "OK   R4 : protobuf-compiler résolu en 19 paquets, téléchargement refusé sur les rpm hors de l'archive" || echo "KO   R4 : protobuf $p ligne(s), erreurs citant protobuf $e"

dnf_ns inverse f05.conf --assumeno install protobuf-compiler
grep -q -i -E 'no match|aucune correspondance' "$O/inverse.out" && echo "OK   R5 : contre le repodata recalculé de la 05, protobuf-compiler non résolu ($(grep -i -m1 -E 'no match|aucune correspondance' "$O/inverse.out" | cut -c1-80))" || echo "KO   R5 : $(grep '^--- dnf code' "$O/inverse.out" || echo 'pas de code')"

dnf_ns altere altere.conf --assumeno install bash
grep -i -E 'signature|gpg' "$O/altere.out" | sed "s#$HOME#~#g" | head -2 | cut -c1-200 | sed 's/^/  /' || true
! grep -q '^--- makecache tenu' "$O/altere.out" && grep -q -i -E 'signature' "$O/altere.out" && echo "OK   R6 : repomd.xml altéré, signature refusée par dnf" || echo "KO   R6 : makecache $(grep -q '^--- makecache tenu' "$O/altere.out" && echo tenu || echo 'en échec sans motif de signature')"
echo "place : source $(du -sb "$O/source" | cut -f1) octets ; restaure $(du -sb "$O/restaure" | cut -f1) octets"
echo "# fin $(date -u +%FT%TZ)"
