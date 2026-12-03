#!/usr/bin/env bash
# Brique 14, J2 : premier passage réel de dnf reposync, hors ligne, sans accord (aucune requête réseau, rien d'installé).
# Racine : b-all du banc m1b-boot-langue de la 05 (Rocky 9.7, dnf 4.14.0, python3-dnf-plugins-core 4.3.0-24.el9_7, reposync.py
# c0aa7f77…, j2-outils.log), sous unshare -n, sans aucune écriture dans son arbre : la source est montée en lecture seule sur /mnt,
# la sortie sur /srv, et des tmpfs couvrent /tmp, /var/cache/dnf, /var/log et /var/lib/dnf.
# Source : le dépôt local du troisième banc de M1b (05), 222 rpm de la fermeture, repodata de createrepo_c (pas de repomd signé
# par Rocky), monté en lecture seule et lu par file://.
# Mesures : reposync --download-metadata --gpgcheck (clé de Rocky de b-all) ; repomd.xml de la copie égal ou non à la source ;
# rpm copiés, sha256 égaux ou non ; fichiers de métadonnées copiés.
# Sortie : ~/.cache/supply-chain-poc/14/j2/reposync-banc-<horodatage>/.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j2-reposync-banc.sh > poc/bricks/14-snapshots-distro/resultats/j2-reposync-banc.log 2>&1
set -euo pipefail
export LC_ALL=C
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
S=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
O=$HOME/.cache/supply-chain-poc/14/j2/reposync-banc-$(date -u +%Y%m%dT%H%M%SZ)
court() { echo "~/${1#"$HOME"/}"; }
echo "# j2-reposync-banc.sh, début $(date -u +%FT%TZ)"
[ "$(sha256sum "$B/usr/lib/python3.9/site-packages/dnf-plugins/reposync.py" | cut -c1-64)" = c0aa7f77dc3ee28eb086bb28a9a0ad7fc6983addb4f72e26fda6945d11fd3a6e ] \
  && echo "OK   reposync.py de b-all : c0aa7f77…" || { echo "KO   reposync.py différent"; exit 1; }
mkdir -p "$O"
echo "sortie : $(court "$O")"
echo "source : $(court "$S") ; $(find "$S" -maxdepth 1 -name '*.rpm' | wc -l) rpm ; repomd.xml sha256 $(sha256sum "$S/repodata/repomd.xml" | cut -c1-64)"
cat > "$O/src.repo" <<'FIN'
[src]
name=source locale (banc)
baseurl=file:///mnt/
enabled=1
gpgcheck=1
gpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9
FIN
t0=$(date +%s)
rc=0
unshare --map-auto --map-root-user --mount -n sh -c "
  mount --bind -o ro '$S' '$B/mnt' && mount --bind '$O' '$B/srv' &&
  for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$B/'\$d; done &&
  chroot '$B' /usr/bin/dnf-3 -y --setopt=reposdir=/srv --setopt=cachedir=/srv/cache --setopt=logdir=/srv/log \
    --disablerepo='*' --enablerepo=src reposync --download-metadata --gpgcheck -p /srv/copie
" > "$O/reposync.out" 2>&1 || rc=$?
echo "dnf reposync : code $rc en $(( $(date +%s) - t0 )) s ; $(wc -l < "$O/reposync.out") lignes de sortie"
grep -i -E 'error|erreur|fail|échec|removing|signature' "$O/reposync.out" | head -5 | sed 's/^/  /' || true
C=$O/copie/src
if [ -d "$C" ]; then
  echo "copie : $(find "$C" -name '*.rpm' | wc -l) rpm ; métadonnées : $(ls "$C/repodata" 2>/dev/null | tr '\n' ' ')"
  echo "repomd.xml de la copie : sha256 $(sha256sum "$C/repodata/repomd.xml" | cut -c1-64) ; $(cmp -s "$S/repodata/repomd.xml" "$C/repodata/repomd.xml" && echo égal à la source || echo DIFFÉRENT de la source)"
  n=0; k=0
  while read -r f; do
    n=$((n + 1)); c=$(find "$C" -name "$(basename "$f")" | head -1)
    [ -n "$c" ] && cmp -s "$f" "$c" && k=$((k + 1))
  done < <(find "$S" -maxdepth 1 -name '*.rpm')
  echo "rpm de la source retrouvés identiques dans la copie : $k sur $n"
else
  echo "copie : absente"
fi
echo "arbre de b-all intact : $(find "$B/mnt" "$B/srv" "$B/tmp" -mindepth 1 | wc -l) entrée(s) dans /mnt, /srv et /tmp hors espace de noms"
echo "# fin $(date -u +%FT%TZ)"
