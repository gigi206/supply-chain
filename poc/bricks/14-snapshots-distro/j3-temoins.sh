#!/usr/bin/env bash
# Brique 14, J3 (« reposync d'abord », 2026-12-03T09:17:54Z) : conditions 2 et 4 de retour de Pulp, mesurées hors ligne, sans accord
# (aucune requête réseau, rien d'installé, rien écrit dans les arbres de la 05).
#   Condition 2 : un rpm non signé, puis un rpm signé dont un octet est altéré, doivent être écartés par reposync --gpgcheck.
#     Dépôts témoins construits sous ~/.cache/supply-chain-poc/14/j3/temoins-<horodatage>/ : trois rpm de Rocky de la fermeture
#     (dépôt local du troisième banc de M1b) plus le rpm témoin ; repodata par le createrepo_c de la racine de ce banc (montage
#     en écriture du seul dossier témoin, sous unshare -n). reposync dans la racine b-all (comme j2-reposync-banc.sh).
#   Condition 4 : la copie de j2-reposync-banc.sh est figée par un manifeste sha256 de tous ses fichiers ; le manifeste est
#     vérifié, puis une copie altérée d'un fichier doit être détectée.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-temoins.sh > poc/bricks/14-snapshots-distro/resultats/j3-temoins.log 2>&1
set -euo pipefail
export LC_ALL=C
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
R=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine
S=$R/m/depot
SA=$HOME/.cache/supply-chain-poc/05/banc-m4c-comparaison-copie/m3/sample-app-1.0.0-2.el9.x86_64.rpm   # sha256 864d55f4… (m4c-comparaison.log de la 05)
T=$HOME/.cache/supply-chain-poc/14/j3/temoins-$(date -u +%Y%m%dT%H%M%SZ)
court() { echo "~/${1#"$HOME"/}"; }
ok=0
echo "# j3-temoins.sh, début $(date -u +%FT%TZ)"
echo "sortie : $(court "$T")"

signature() { # $1 = rpm sur l'hôte ; rpm -Kv dans b-all, clé de Rocky importée dans une base rpm temporaire
  unshare --map-auto --map-root-user --mount -n sh -c "
    mount --bind -o ro '$(dirname "$1")' '$B/mnt' && mount -t tmpfs tmpfs '$B/tmp' &&
    chroot '$B' sh -c 'rpm --dbpath /tmp/db --initdb && rpm --dbpath /tmp/db --import /etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9 && rpm --dbpath /tmp/db -Kv /mnt/$(basename "$1")'
  " 2>&1 | grep -v '^/mnt/' | sed 's/^ *//' | tr '\n' ';' | sed 's/;$//'
}

depot_temoin() { # $1 = nom, $2 = rpm témoin à ajouter
  local D=$T/$1/depot
  mkdir -p "$D"
  for f in bash-5.1.8-9.el9.x86_64.rpm zlib-1.2.11-40.el9.x86_64.rpm xz-libs-5.2.5-8.el9_0.x86_64.rpm; do cp "$S/$f" "$D/"; done
  cp "$2" "$D/"
  unshare --map-auto --map-root-user --mount -n sh -c "mount --bind '$D' '$R/mnt' && chroot '$R' /usr/bin/createrepo_c --quiet /mnt" > "$T/$1/createrepo.out" 2>&1 \
    || { echo "KO   createrepo_c en échec pour $1 :"; sed 's/^/  /' "$T/$1/createrepo.out"; exit 1; }
  echo "$1 : dépôt de $(find "$D" -maxdepth 1 -name '*.rpm' | wc -l) rpm, repodata $( [ -s "$D/repodata/repomd.xml" ] && echo écrit || echo ABSENT)"
}

synchro() { # $1 = nom ; reposync --gpgcheck du dépôt témoin, sortie dans $T/$1/copie
  local D=$T/$1/depot O=$T/$1 rc=0
  printf '[src]\nname=temoin\nbaseurl=file:///mnt/\nenabled=1\ngpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\n' > "$O/src.repo"
  unshare --map-auto --map-root-user --mount -n sh -c "
    mount --bind -o ro '$D' '$B/mnt' && mount --bind '$O' '$B/srv' &&
    for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$B/'\$d; done &&
    chroot '$B' /usr/bin/dnf-3 -y --setopt=reposdir=/srv --setopt=cachedir=/srv/cache --setopt=logdir=/srv/log \
      --disablerepo='*' --enablerepo=src reposync --gpgcheck -p /srv/copie
  " > "$O/reposync.out" 2>&1 || rc=$?
  echo "$1 : reposync --gpgcheck code $rc ; rpm restés dans la copie : $(find "$O/copie" -name '*.rpm' 2>/dev/null | wc -l) ; témoin présent : $(find "$O/copie" -name "$(basename "$2")" 2>/dev/null | wc -l)"
  grep -i -E 'gpg|signature|removing|supprim|error|erreur' "$O/reposync.out" | head -4 | sed 's/^/  /' || true
  RC=$rc
}

echo "## condition 2a : rpm non signé (sample-app construit par la 05)"
echo "$(basename "$SA") : sha256 $(sha256sum "$SA" | cut -c1-64)"
echo "rpm -Kv : $(signature "$SA")"
depot_temoin non-signe "$SA"
synchro non-signe "$SA"
[ "$RC" != 0 ] && [ "$(find "$T/non-signe/copie" -name "$(basename "$SA")" | wc -l)" = 0 ] && echo "OK   rpm non signé écarté, code non nul" || { echo "KO   rpm non signé non écarté"; ok=1; }

echo "## condition 2b : rpm de Rocky altéré d'un octet (en fin de fichier)"
mkdir -p "$T/altere-src"
cp "$S/sed-4.8-9.el9.x86_64.rpm" "$T/altere-src/"
python3 -I -c 'import sys; p = sys.argv[1]; b = bytearray(open(p, "rb").read()); b[-100] ^= 0xFF; open(p, "wb").write(b)' "$T/altere-src/sed-4.8-9.el9.x86_64.rpm"
echo "rpm -Kv de la copie altérée : $(signature "$T/altere-src/sed-4.8-9.el9.x86_64.rpm")"
depot_temoin altere "$T/altere-src/sed-4.8-9.el9.x86_64.rpm"
synchro altere "$T/altere-src/sed-4.8-9.el9.x86_64.rpm"
[ "$RC" != 0 ] && [ "$(find "$T/altere/copie" -name sed-4.8-9.el9.x86_64.rpm | wc -l)" = 0 ] && echo "OK   rpm altéré écarté, code non nul" || { echo "KO   rpm altéré non écarté"; ok=1; }

echo "## condition 4 : manifeste sha256 de la copie de j2-reposync-banc.sh"
C=$(find "$HOME/.cache/supply-chain-poc/14/j2" -maxdepth 1 -type d -name 'reposync-banc-*' | sort | tail -1)/copie/src
(cd "$C" && find . -type f ! -path './.*' | sort | xargs sha256sum) > "$T/manifeste.sha256"
echo "manifeste : $(wc -l < "$T/manifeste.sha256") fichiers, sha256 du manifeste $(sha256sum "$T/manifeste.sha256" | cut -c1-64)"
(cd "$C" && sha256sum --quiet -c "$T/manifeste.sha256") && echo "OK   copie conforme au manifeste" || { echo "KO   copie non conforme"; ok=1; }
mkdir -p "$T/copie-alteree"
cp -r "$C/." "$T/copie-alteree/"
f=$(find "$T/copie-alteree" -name '*.rpm' | sort | head -1)
python3 -I -c 'import sys; p = sys.argv[1]; b = bytearray(open(p, "rb").read()); b[-100] ^= 0xFF; open(p, "wb").write(b)' "$f"
if (cd "$T/copie-alteree" && sha256sum --quiet -c "$T/manifeste.sha256") > "$T/manifeste-altere.out" 2>&1; then echo "KO   altération non détectée"; ok=1
else echo "OK   altération détectée : $(grep -c 'FAILED' "$T/manifeste-altere.out") fichier(s) en échec"; fi

[ "$ok" = 0 ] && echo "OK   conditions 2 et 4 tenues hors ligne" || echo "KO   au moins une condition non tenue"
echo "# fin $(date -u +%FT%TZ)"
