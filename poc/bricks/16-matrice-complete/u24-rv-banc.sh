#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV : banc local des corps exécutés dans la VM (u24-rv-chroot-vm.sh, u24-rv-racine-vm.sh), sans VM ni réseau.
# Espace de noms utilisateur et de montage : /home et /var/tmp y sont des dossiers du banc. Réels : dpkg-deb, tar, xz, archives de Go et
# de Node, signatures, sqv 1.3.0 de trixie (chroot de lintian monté en lecture seule). Doublures : mmdebstrap (rend le chroot mesuré en
# BE1b, u24-be1b/tars/b.tar), apt-get, chown. Écarts : tout tourne en root de l'espace de noms (dans la VM, racine tourne en compte
# replay), d'où --owner=0 dans l'archive transportée ; GOROOT de l'hôte retiré. Cas : nominal ; .deb hors liste ; chroot différent ; signature de Node altérée.
# Usage : bash poc/bricks/16-matrice-complete/u24-rv-banc.sh   (journal resultats/u24-rv-banc.log, refusé s'il existe)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
R=$h/resultats O=$HOME/.cache/supply-chain-poc
W=$O/16/u24-rv-banc/essai
J=$R/u24-rv-banc.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
P=$h/ubuntu2404/racine-debian13/pipelines/builder-sbuild.signee.yaml
B=$R/u24-r13-b-build.log
p() { awk -v n="$1" '$0 ~ "- name: " n "$" {getline; sub(/.*value: /, ""); gsub(/"/, ""); print}' "$P" | sort -u; }
lu() { sed -n "s/.*$1 : sha256 \([0-9a-f]\{64\}\), \([0-9]*\) octets.*/\\$2/p" "$B"; }
SANS=$(lu "chroot sans Go amont" 1) TAILLE=$(lu "chroot sans Go amont" 2) GO=$(lu "chroot avec Go amont" 1) NODE=$(lu "chroot avec Go et Node amont" 1)
COUCHE=$(sed -n 's/.*couche du chroot sha256:\([0-9a-f]\{64\}\).*/\1/p' "$B")
KSHA=$(awk '$1 == "ubuntu-keyring" {print $4}' "$h/ubuntu2404/chroot-noble.txt")
EMP=$(sed -n 's/^EMPREINTES_GOOGLE="\([0-9A-F ]*\)".*/\1/p' "$h/../07d-deb-go126/rejeu-go-4.sh")
FPR=$(sed -n 's/^EMPREINTE_NODE=\([0-9A-F]*\).*/\1/p' "$h/u24-rv-racine.sh")
KO=0
preparer() { # dossier du banc neuf ; aucun effacement hors de ce chemin littéral
  if [ -e "$W" ]; then unshare --map-auto --map-root-user find ~/.cache/supply-chain-poc/16/u24-rv-banc/essai -delete; fi
  mkdir -p "$W/home/replay/u24rv/racine" "$W/vartmp" "$W/bin"
  cp "$h/ubuntu2404/chroot-noble.txt" "$W/home/replay/u24rv/liste.txt"
  cp "$O/16/u24-be1/miroir/pool/main/u/ubuntu-keyring/ubuntu-keyring_2023.11.28.1_all.deb" "$W/home/replay/u24rv/ubuntu-keyring.deb"
  cp "$h/u24-rv-chroot-vm.sh" "$h/u24-rv-racine-vm.sh" "$W/bin/"
  ln "$O/16/u24-be1b/tars/b.tar" "$W/bin/b.tar"
  cat > "$W/bin/mmdebstrap" <<'M'
#!/bin/bash
[ "$1" = --version ] && { echo "mmdebstrap 1.5.7 (doublure)"; exit 0; }
printf '%s\n' "$@" >> /home/arguments.txt; echo "SOURCE_DATE_EPOCH=$SOURCE_DATE_EPOCH" >> /home/arguments.txt
case "$*" in *debian-archive-keyring*) echo "E: Missing key (doublure)"; exit 1 ;; esac
awk 'NR <= 3 {n = split($6, a, "/"); print "deb-cache", a[n], $4}' /home/replay/u24rv/liste.txt
[ "${CAS:-}" != horsliste ] || echo "deb-cache intrus.deb 0000000000000000000000000000000000000000000000000000000000000000"
for a in "$@"; do case $a in /home/replay/u24rv/*.tar) cp /home/outils/b.tar "$a"; [ "${CAS:-}" != different ] || printf 'x' >> "$a" ;; esac; done
M
  printf '#!/bin/bash\necho "apt (doublure)"\n' > "$W/bin/apt-get"
  printf '#!/bin/bash\nexit 0\n' > "$W/bin/chown"
  printf '#!/bin/bash\nexec /mnt/lib64/ld-linux-x86-64.so.2 --library-path /mnt/usr/lib/x86_64-linux-gnu /mnt/usr/bin/sqv "$@"\n' > "$W/bin/sqv"
  chmod 0755 "$W"/bin/{mmdebstrap,apt-get,chown,sqv}
}
dans() { # cas corps arguments… : exécute un corps comme le ferait ssh (bash -s), /home et /var/tmp du banc
  local corps=$2; shift 2   # $1 (cas) est passé à la doublure par CAS
  unshare --map-auto --map-root-user -m -n bash -c '
    set -e; w=$1; ch=$2; corps=$3; shift 3
    mount --bind "$ch" /mnt; mount -o remount,bind,ro /mnt
    mkdir -p "$w/home/outils"; mount --bind "$w/bin" "$w/home/outils"
    mount --bind "$w/vartmp" /var/tmp; mount --rbind "$w/home" /home
    cd /; unset GOROOT GOTOOLDIR; PATH=/home/outils:/usr/sbin:/usr/bin:/sbin:/bin HOME=/home/replay bash -s "$@" < "/home/outils/$corps"' _ "$W" "$O/06/lintian/chroot" "$corps" "$@"
}
chroot_() { CAS=$1 dans "$1" u24-rv-chroot-vm.sh "$(p instantane-chroot)" "$(p sde-chroot)" "$SANS" "$TAILLE" "$KSHA"; }
racine_() { # cas : transport identique à etape_racine
  local x=$W/home/replay/u24rv/racine
  mkdir -p "$x"
  cp "$O/10/telechargements/go1.26.11.linux-amd64.tar.gz" "$O/07d/asc/go1.26.11.linux-amd64.tar.gz.asc" "$O/16/u24-node-n3/node-v26.15.0-linux-x64.tar.xz" \
    "$O/16/u24-node/v26.15.0/SHASUMS256.txt.asc" "$x/"
  cp "$O/07d/asc-cle/google.asc" "$x/google.asc"; cp "$O/16/u24-node/cles/${FPR:24}.asc" "$x/node.asc"
  [ "$1" != signature ] || sed -i '0,/linux-x64.tar.xz/s/linux-x64.tar.xz/linux-x64.tar.xy/' "$x/SHASUMS256.txt.asc"
  ( cd "$x" && tar --owner=0 --group=0 -cf racine.tar -- * && find . -type f ! -name racine.tar -delete )
  dans "$1" u24-rv-racine-vm.sh go1.26.11.linux-amd64.tar.gz "$(p go-sha256)" "${EMP// /,}" node-v26.15.0-linux-x64.tar.xz "$(p node-sha256)" "$(p node-bin-sha256)" "$FPR" \
    "$SANS" "$GO" "$NODE" "sha256:$COUCHE"
}
cas() { # libellé code_attendu motif_exigé commande…
  local l=$1 c=$2 m=$3 o r=0; shift 3
  o=$("$@" 2>&1) || r=$?
  printf '%s\n' "$o" | sed 's/^/    /'
  if [ "$r" = "$c" ] && grep -qE "$m" <<< "$o"; then echo "BANC OK   $l : code $r, « $m » vu"; else echo "BANC KO   $l : code $r (attendu $c), motif « $m »"; KO=1; fi
}
{
  echo "# u24-rv-banc.sh, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), chroot-vm $(sha256sum < "$h/u24-rv-chroot-vm.sh" | cut -c1-16), racine-vm $(sha256sum < "$h/u24-rv-racine-vm.sh" | cut -c1-16)"
  preparer
  echo "## 1 chroot, nominal"; cas "chroot nominal" 0 '^bilan : tout OK' chroot_ nominal
  echo "  arguments reçus par la doublure :"; sed 's/^/    | /' "$W/home/arguments.txt"
  echo "## 2 racine, nominale"; cas "racine nominale" 0 '^bilan : tout OK' racine_ nominal
  echo "## 3 racine, signature de Node altérée"
  find ~/.cache/supply-chain-poc/16/u24-rv-banc/essai/home/replay/u24rv/noble-amd64-go-node.tar -delete
  cas "signature de Node altérée" 1 '^KO   Node : signature des sommes' racine_ signature
  [ ! -e "$W/home/replay/u24rv/noble-amd64-go-node.tar" ] && echo "BANC OK   aucune racine écrite" || { echo "BANC KO   racine écrite malgré le refus"; KO=1; }
  echo "## 4 chroot, .deb hors de la liste"; preparer; cas ".deb hors liste" 1 '^KO   1? ?[0-9]* ?.deb, 1 hors de la liste|^KO   hors de la liste' chroot_ horsliste
  echo "## 5 chroot différent, puis racine refusée"; preparer; cas "chroot différent" 1 '^KO   DIFFÉRENT' chroot_ different
  cas "racine sur chroot différent" 1 'racine non construite' racine_ nominal
  unshare --map-auto --map-root-user find ~/.cache/supply-chain-poc/16/u24-rv-banc/essai -delete
  [ $KO = 0 ] && echo "bilan du banc : tout OK" || echo "bilan du banc : au moins un KO"
  echo "# fin $(date -u +%FT%TZ)"
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
grep -q '^bilan du banc : tout OK' "$J"
