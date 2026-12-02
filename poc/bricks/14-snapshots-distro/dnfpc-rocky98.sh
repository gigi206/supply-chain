#!/usr/bin/env bash
# Brique 14, suite de J1 : dnf-plugins-core côté Rocky, hors ligne, sans aucune requête réseau.
#   1. Fichiers du rpm python3-dnf-plugins-core de l'image de bootstrap dérivée de la 05 (même montage que dnfpc-changelog.sh) :
#      le greffon builddep en fait-il partie ?
#   2. Primary de vault/rocky/9.8/BaseOS relevé par la 05 le 18/11/2026 (m1b-sources.sh) et resté dans le cache : sha256 du repomd
#      comparé à celui que m1b-sources.log donne pour vault98-baseos98 (repomd signé par la clé de Rocky), sha256 du primary
#      comparé à l'open-checksum de ce repomd, puis versions et dates de construction de dnf-plugins-core et python3-dnf-plugins-core.
#   3. Présence d'un other.xml (changelogs) de vault 9.8 dans le même dossier.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/14-snapshots-distro/dnfpc-rocky98.sh > poc/bricks/14-snapshots-distro/resultats/dnfpc-rocky98.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
R=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine
D=$HOME/.cache/supply-chain-poc/05/m1b-boot-20261118T214226Z/outils/m/rpms
F=python3-dnf-plugins-core-4.3.0-24.el9_7.noarch.rpm
S=3da2880ea5da6191bebb5f5fcdb66a807b04a58237011046d91c84db456d58bf
M=$HOME/.cache/supply-chain-poc/05/m1b-sources-20261118T195832Z
L=$here/../05-rpm-mock/resultats/m1b-sources.log
echo "# dnfpc-rocky98.sh, début $(date -u +%FT%TZ)"
echo "## 1. fichiers du rpm $F"
[ "$(sha256sum "$D/$F" | cut -d' ' -f1)" = "$S" ] && echo "sha256 conforme à bootstrap-liste.txt de la 05" || { echo "KO   empreinte différente, arrêt"; exit 1; }
liste=$(unshare --map-auto --map-root-user --mount -n sh -c "mount --bind -o ro '$D' '$R/mnt' && chroot '$R' /usr/bin/rpm -qlp /mnt/$F 2>/dev/null")
echo "fichiers : $(printf '%s\n' "$liste" | wc -l) ; citant builddep : $(printf '%s\n' "$liste" | grep -c builddep || true)"
printf '%s\n' "$liste" | grep builddep | sed 's/^/  /' || true
echo "## 2. primary de vault/rocky/9.8/BaseOS (cache de la 05, 18/11/2026)"
a=$(grep -E '^vault98-baseos98 : repomd.xml sha256 ' "$L" | awk '{print $NF}')
b=$(sha256sum "$M/vault98-baseos98.repomd.xml" | cut -d' ' -f1)
echo "repomd : sha256 attendu (m1b-sources.log) $a ; lu $b ; $( [ "$a" = "$b" ] && echo conforme || echo ÉCART )"
grep -E '^vault98-baseos98 : (repomd.xml.asc|primary)' "$L" | sed 's/^/  m1b-sources.log : /'
python3 -I - "$M/vault98-baseos98.repomd.xml" "$M/vault98-baseos98.primary.xml" <<'PY'
import datetime, hashlib, sys, xml.etree.ElementTree as ET
nr = {'r': 'http://linux.duke.edu/metadata/repo'}
oc = [d.find('r:open-checksum', nr).text for d in ET.parse(sys.argv[1]).getroot().findall('r:data', nr) if d.attrib['type'] == 'primary'][0]
h = hashlib.sha256(open(sys.argv[2], 'rb').read()).hexdigest()
print(f"primary : open-checksum du repomd {oc} ; sha256 lu {h} ; {'conforme' if oc == h else 'ÉCART'}")
nc = {'c': 'http://linux.duke.edu/metadata/common'}
for p in ET.parse(sys.argv[2]).getroot().findall('c:package', nc):
    n = p.find('c:name', nc).text
    if n in ('dnf-plugins-core', 'python3-dnf-plugins-core'):
        v = p.find('c:version', nc).attrib
        t = int(p.find('c:time', nc).attrib['build'])
        print(f"  {n} {v['ver']}-{v['rel']} {p.find('c:arch', nc).text} ; construit le {datetime.datetime.fromtimestamp(t, datetime.timezone.utc):%Y-%m-%d} ; sha256 {p.find('c:checksum', nc).text}")
PY
echo "## 3. changelogs de vault 9.8 dans le cache"
n=$(find "$M" -maxdepth 1 -name 'vault98-baseos98*other*' | wc -l)
echo "fichiers other de vault98-baseos98 : $n$( [ "$n" = 0 ] && echo ' ; contenu des mises à jour 4.3.0-25 et 4.3.0-26 non lu')"
echo "# fin $(date -u +%FT%TZ)"
