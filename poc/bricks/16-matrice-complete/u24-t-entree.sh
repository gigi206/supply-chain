#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T : essai C, avant la reprise du banc. Le segment réel de la copie de construire-builder (fonction
# mm, mm chroot buildd, contrôle de ./dev), avec le vrai mmdebstrap 1.4.3, joué hors réseau avec l'entrée sur un tube tenu ouvert,
# comme sous kubectl exec sans -i. Racine neuve de la couche 245c91b0 ; amorce installée par la commande préfixée de la copie
# (.deb de L1 revérifiés) ; miroir de BE1 (16/u24-be1/miroir, celui de T-0a) en lecture seule sous /workspace/entrees.
# L'appel « mm racine » est retiré du segment : les 73 .deb propres à la racine ne sont pas dans le cache local.
# Attendu : amorce 0, mm chroot 0, une ligne « skipping output/dev », ./dev vide, chroot égal à a1 de BE1b (835c2f4a).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/u24-t-entree.sh   (journal : resultats/u24-t-entree.log)
set -uo pipefail
export LC_ALL=C
R=$(cd "$(dirname "$0")" && pwd)
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-t/entree
COUCHE_ID=245c91b0e5fdf53496508e0512203aedfb2d8e88a84e17c78745832cfec9fa71
COUCHE=$C16/u24-i/oci/blobs/sha256/$COUCHE_ID
P=$C16/u24-l1/paquets
M=$C16/u24-be1/miroir
LAM=$R/ubuntu2404/amorce-noble.txt
COP_CB=$R/ubuntu2404/taches/construire-builder.yaml
J=$R/resultats/u24-t-entree.log
KO=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); }; }
une() { [ "$(printf '%s\n' "$2" | grep -c .)" = 1 ] && [ -n "$2" ] || { echo "KO   valeur introuvable ou multiple : $1"; exit 1; }; }

{
  echo "# u24-t-entree.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$R" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), copie $(sha256sum < "$COP_CB" | cut -c1-16)"
  [ ! -e "$W" ] || { echo "existe déjà : $W"; exit 1; }
  mkdir -p "$W"
  attendu "couche : sha256 égal à son nom" "$(sha256sum < "$COUCHE" | cut -c1-64)" "$COUCHE_ID"
  ok=0; f=()
  while read -r _ _ _ h _ c; do [ "$(sha256sum < "$P/${c##*/}" | cut -c1-64)" = "$h" ] && ok=$((ok + 1)); f+=("/paquets/${c##*/}"); done < "$LAM"
  attendu ".deb de l'amorce revérifiés" "$ok" "$(wc -l < "$LAM")"
  INSTANTANE=$(sed -n 's/^SNAP=\(https:.*\)$/\1/p' "$R/u24-be1b.sh"); une instantané "$INSTANTANE"
  SDE=$(sed -n 's/^SDE=\([0-9]*\)$/\1/p' "$R/u24-be1b.sh"); une SDE "$SDE"
  INCLURE=$(sed -n 's/^INCLURE_ATTENDU="\(.*\)"$/\1/p' "$R/u24-l1.sh"); une inclure "$INCLURE"
  A1=$(sed -nE 's/^  a1\.tar : [0-9]+ octets, sha256 ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1b.log" | sort -u); une "témoin a1" "$A1"
  [ "$KO" = 0 ] || { echo "arrêt : entrées non conformes"; exit 1; }
  # segment de la copie : de « export SOURCE_DATE_EPOCH » au message de ./dev, sans l'appel « mm racine » (4 lignes)
  yq '.spec.steps[0].script' "$COP_CB" | sed -n '/^export SOURCE_DATE_EPOCH=/,/^echo "\.\/dev du chroot : dossier présent/p' \
    | awk '/^mm racine minbase/ {saute = 1} saute && /subgid"'"'"'$/ {saute = 0; next} !saute' > "$W/segment.sh"
  inst=$(yq '.spec.steps[0].script' "$COP_CB" | grep -c '^DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "\${a\[@\]}"' || true)
  attendu "commande préfixée de la copie (une ligne)" "$inst" 1
  echo "segment : $(wc -l < "$W/segment.sh") lignes ; appels mm : $(grep -c '^mm ' "$W/segment.sh") ($(grep '^mm ' "$W/segment.sh" | cut -d' ' -f1-3 | paste -sd',' -))"
  { echo 'set -euo pipefail'; echo "e=/workspace/entrees INSTANTANE='$INSTANTANE' SDE='$SDE' INCLURE='$INCLURE'"
    echo 'pic() { :; }'
    echo 'a=(); for p in /paquets/*.deb; do a+=("$p"); done; t=$(date +%s)'
    echo 'DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${a[@]}" > /w/apt-amorce.log 2>&1 || { tail -n 40 /w/apt-amorce.log; echo "amorce : échec"; exit 1; }'
    echo 'echo "amorce : rc 0 en $(($(date +%s) - t)) s, $(grep -E "^[0-9]+ upgraded" /w/apt-amorce.log) ; $(mmdebstrap --version)"'
    cat "$W/segment.sh"
    echo 'echo "chroot : $(stat -c %s /w/chroot.tar) octets, sha256 $(sha256sum < /w/chroot.tar | cut -c1-64)"'
  } > "$W/essai.sh"
  bash -n "$W/essai.sh" || { echo "KO   syntaxe de l'essai"; exit 1; }
  RAC=$W/racine
  mkdir "$RAC"
  unshare --map-auto --map-root-user tar -xf "$COUCHE" -C "$RAC" --exclude='./dev/*' --exclude='dev/*' || { echo "KO   extraction"; exit 1; }
  chmod 755 "$RAC"
  cp "$W/essai.sh" "$W/essai-copie.sh"
  # shellcheck disable=SC2016
  unshare --map-auto --map-root-user -n -m -p --fork bash -c 'r=$1; m=$2; p=$3; s=$4
    mkdir -p "$r/dev" "$r/proc" "$r/workspace/entrees" "$r/paquets" "$r/w"
    mount --rbind /dev "$r/dev"; mount -t proc proc "$r/proc"
    mount --bind "$m" "$r/workspace/entrees"; mount -o remount,bind,ro "$r/workspace/entrees"
    mount --bind "$p" "$r/paquets"; mount -o remount,bind,ro "$r/paquets"
    cp "$s" "$r/tmp/essai.sh"
    echo "interfaces de l espace : $(awk -F: "NR > 2 {gsub(/ /, \"\", \$1); print \$1}" /proc/net/dev | paste -sd" ")"
    mkfifo /tmp/entree-$$; exec 3<> /tmp/entree-$$
    t=$(date +%s)
    timeout 1200 chroot "$r" /usr/bin/env -i PATH=/usr/sbin:/usr/bin:/sbin:/bin LC_ALL=C HOME=/root TMPDIR=/tmp bash -c "echo \"entrée dans le chroot : \$(readlink /proc/self/fd/0)\"; bash /tmp/essai.sh" <&3
    rc=$?
    echo
    echo "code de l essai : $rc en $(($(date +%s) - t)) s ; entrée : tube tenu ouvert"
    rm -f /tmp/entree-$$
    exit $rc' _ "$RAC" "$M" "$P" "$W/essai-copie.sh" > "$W/essai.out" 2>&1
  grep -vE '^(Get|Hit|Ign|Err):' "$W/essai.out" | grep -E '^(interfaces|entrée|amorce|mmdebstrap|lignes|\./dev|chroot|code de l essai|W:|E:|KO)' | head -n 40 | sed 's/^/  | /'
  attendu "C interfaces de l'espace" "$(sed -n 's/^interfaces de l espace : //p' "$W/essai.out")" lo
  attendu "C lignes Get, Hit, Ign ou Err en http(s)" "$(grep -cE '^(Get|Hit|Ign|Err):[0-9]+ https?://' "$W/essai.out" || true)" 0
  attendu "C entrée ouverte (tube)" "$(sed -n 's/^entrée dans le chroot : \(pipe\):.*/\1/p' "$W/essai.out")" pipe
  attendu "C amorce : code 0" "$(grep -c '^amorce : rc 0 ' "$W/essai.out" || true)" 1
  attendu "C mmdebstrap chroot : code 0" "$(grep -c '^mmdebstrap chroot : rc 0 ' "$W/essai.out" || true)" 1
  attendu "C lignes « skipping output/dev as requested »" "$(sed -n 's/^lignes « skipping output\/dev as requested » : //p' "$W/essai.out")" 1
  attendu "C ./dev du chroot vide" "$(grep -c '^\./dev du chroot : dossier présent, 0 entrée dessous$' "$W/essai.out" || true)" 1
  attendu "C chroot égal à a1 de BE1b" "$(sed -n 's/^chroot : [0-9]* octets, sha256 \([0-9a-f]*\)$/\1/p' "$W/essai.out")" "$A1"
  attendu "C code de l'essai" "$(sed -n 's/^code de l essai : \([0-9]*\) .*/\1/p' "$W/essai.out")" 0
  echo "## effacement de la racine de l'essai ($W/racine)"
  unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-t/entree/racine" -delete
  attendu "racine effacée" "$(test -e "$W/racine" && echo présente || echo absente)" absente
  echo "écarts : $KO"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$J"
