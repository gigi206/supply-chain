#!/usr/bin/env bash
# Brique 17, J7 : complément du retrait (accord « Lance J7 (Recommandé) », 04/12/2026, 09:11:25Z, qui couvre le retrait).
# Le premier passage a retiré les deux noms de l'image (étiquette et digest), mais pas le troisième nom que l'import a
# ajouté, sha256:<configuration> : il retient encore les 14 contenus et les 12 instantanés ajoutés (j7-retrait.log).
# Ce complément retire ce seul nom par ctr images rm --sync, puis compare les ajouts de l'import (ensembles relevés par
# j7-tetragon.sh dans ~/.cache) à l'état présent. Aucun redémarrage, aucun pod.
#
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- poc/bricks/17-hermeticity-trace/j7-retrait-complement.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
H08=$here/../08-trust-plane
. "$H08/commun.sh"
[ "$DISTRO" = rke2 ] || { echo "KO   exige DISTRO=rke2 (DISTRO=$DISTRO)" >&2; exit 1; }
T=$HOME/.cache/supply-chain-poc/17/j7
NOM=sha256:189763672677480d714c762aeb693e129d186597e7d84319c66615c1725ec297   # configuration de l'image amd64 (J6)

principal() {
  local c r ko=0
  for c in images contenus instantanes; do [ -s "$T/ajouts.$c" ] || { echo "KO   $T/ajouts.$c absent"; return 1; }; done
  grep -qx "$NOM" "$T/ajouts.images" || { echo "KO   $NOM n'est pas un ajout de l'import : rien n'est retiré"; return 1; }
  echo "## avant : $(sur sc-build "sudo $D_CTR -n k8s.io images ls -q" | grep -cx "$NOM") nom $NOM"
  sur sc-build "sudo $D_CTR -n k8s.io images rm --sync $NOM" 2>&1 | sed 's/^/  ctr : /'
  sur sc-build "sudo $D_CTR -n k8s.io images ls -q" | sort > "$T/complement.images"
  sur sc-build "sudo $D_CTR -n k8s.io content ls -q" | sort > "$T/complement.contenus"
  sur sc-build "sudo $D_CTR -n k8s.io snapshots ls" | awk 'NR > 1 {print $1}' | sort > "$T/complement.instantanes"
  echo "après : $(wc -l < "$T/complement.images") noms, $(wc -l < "$T/complement.contenus") contenus, $(wc -l < "$T/complement.instantanes") instantanés"
  for c in images contenus instantanes; do
    r=$(comm -12 "$T/ajouts.$c" "$T/complement.$c" | wc -l)
    echo "ajouts de l'import encore présents ($c) : $r (0 attendu)"; [ "$r" = 0 ] || ko=1
  done
  echo "noms tetragon ou $NOM restants : $(grep -c -e tetragon -e "$NOM" "$T/complement.images" || true) (0 attendu)"
  return $ko
}

chrono "17 J7 complément du retrait"
{ echo "# j7-retrait-complement.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; principal; echo "code $?" > "$T/rc-complement"; } 2>&1 \
  | sed -e "s#$HOME#~#g" | tee "$R/j7-retrait-complement.log"
rc=$(sed 's/code //' "$T/rc-complement")
echo "# fin (code $rc), $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j7-retrait-complement.log"
chrono "17 J7 complément du retrait fait" "code $rc"
exit "$rc"
