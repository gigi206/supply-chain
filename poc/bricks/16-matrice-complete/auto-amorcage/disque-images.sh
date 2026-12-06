#!/usr/bin/env bash
# Chantier d'auto-amorçage : retrait des images amont/rook/ceph et amont/ceph/ceph laissées sur sc-stockage par K5 de la 15
# (prédictions R1 à R5 : disque-predictions.md, commitées avant la question ; accord « Lancer le retrait (Reco.) »,
# 2026-12-06T17:45:02Z). Sur la VM, rien d'autre que : sudo -n true, test -d, crictl images -o json, crictl ps -a -o json,
# df -B1 /, du -x -s -B1 de containerd, deux crictl rmi. Aucun fichier lu, rien sous /etc/rancher, aucun redémarrage,
# aucune action dans le cluster. Zot lu en anonyme depuis l'hôte avant et après.
# Retouché après la relecture du conseiller (après e500e57a) : retrait gardé par la mesure d'avant, un rmi par image avec son
# code, relevés dans un seul appel ; cinq appels ssh en tout (lectures, retrait, relevés, lectures après, taille de /).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/disque-images.sh   (journal : disque-images.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../../08-trust-plane
. "$here/commun.sh"   # SSH_OPTS, IP, REG_HOTE, P
CA=$P/ca-poc.crt
K3=$h/../../15-archive-worm/resultats/k3-relecture.log
T=$HOME/.cache/supply-chain-poc/16/disque-images
j=$h/disque-images.log
CTRD=/var/lib/rancher/rke2/agent/containerd
CRI='sudo -n env CRI_CONFIG_FILE=/var/lib/rancher/rke2/agent/etc/crictl.yaml /var/lib/rancher/rke2/bin/crictl'
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
mkdir -p "$T"
ECARTS=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
distant() { timeout 300 ssh "${SSH_OPTS[@]}" "poc@${IP[sc-stockage]}" "$1" < /dev/null; }   # forme de sur() (commun.sh, ligne 23), bornée
present() { # dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
lire_vm() { # images et conteneurs en JSON, sans troncature (appel ssh 1 ou 3)
  distant "sudo -n true 2> /dev/null || { echo SUDO-REFUSE; exit 3; }; sudo -n test -d $CTRD && echo CTRD-OK; echo ===IMAGES; $CRI images -o json; echo ===PS; $CRI ps -a -o json" > "$T/vm.out"
  attendu "sudo -n et dossier de containerd" "$(grep -c '^CTRD-OK$' "$T/vm.out")" 1
  sed -n '/^===IMAGES$/,/^===PS$/p' "$T/vm.out" | sed '1d;$d' > "$T/images.json"
  sed -n '/^===PS$/,$p' "$T/vm.out" | sed '1d' > "$T/ps.json"
  jq -e '.images | type == "array"' "$T/images.json" > /dev/null || { echo "KO   images illisibles" >&2; exit 1; }
  jq -e '.containers | type == "array"' "$T/ps.json" > /dev/null || { echo "KO   conteneurs illisibles" >&2; exit 1; }
}

releve() {
  local r d n id ids u av ap t0
  echo "# disque-images.sh, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"
  echo "accord du propriétaire, recopié : « Lancer le retrait (Reco.) », 2026-12-06T17:45:02Z"
  declare -A DG ID
  for r in amont/rook/ceph amont/ceph/ceph; do
    d=$(grep -o "OK   $r@sha256:[0-9a-f]\{64\}" "$K3" | sed 's/.*@//' | sort -u)
    attendu "$r : un digest dans k3-relecture.log (15)" "$(grep -c . <<< "$d")" 1
    DG[$r]=$d
    mesure "R1 (avant) Zot sert $r@${d:7:12}…" "$(present "$r@$d")" "$d"
  done
  [ "$ECARTS" = 0 ] || { echo "KO   une image n'est plus servie par Zot : rien n'est retiré" >&2; exit 1; }
  echo "## appel ssh 1 : images et conteneurs (JSON)"
  lire_vm
  n=$(jq '.images | length' "$T/images.json"); echo "images sur le nœud : $n"
  for r in amont/rook/ceph amont/ceph/ceph; do
    ids=$(jq -r --arg d "${DG[$r]}" '[.images[] | select(any(.repoDigests[]?; endswith("@" + $d))) | .id] | unique | .[]' "$T/images.json")
    attendu "$r : une seule image par digest sur le nœud" "$(grep -c . <<< "$ids")" 1
    ID[$r]=$ids
    echo "  $r : identifiant ${ids:0:19}…, taille $(jq -r --arg i "$ids" '.images[] | select(.id == $i) | .size' "$T/images.json") octets (crictl)"
  done
  u=$(jq '.containers | length' "$T/ps.json")
  attendu "R2 liste des conteneurs du nœud non vide" "$([ "$u" -gt 0 ] && echo oui || echo non)" oui
  echo "  conteneurs (en cours ou arrêtés) : $u"
  for r in amont/rook/ceph amont/ceph/ceph; do
    attendu "R2 $r : conteneurs qui l'emploient (identifiant ou digest)" "$(jq --arg i "${ID[$r]}" --arg d "${DG[$r]}" '[.containers[] | select((.imageRef // "" | contains($i[7:]) or contains($d[7:])) or (.image.image // "" | contains($i[7:]) or contains($d[7:])))] | length' "$T/ps.json")" 0
  done
  echo "## appel ssh 2 : place juste avant, puis retrait"
  distant "a=\$(df -B1 --output=used / | tail -1 | tr -d ' '); b=\$(sudo -n du -x -s -B1 $CTRD | cut -f1); echo \"avant \$a \$b\"
    case \"\$a\$b\" in ''|*[!0-9]*) echo 'avant illisible : rien retiré'; exit 4 ;; esac
    $CRI rmi ${ID[amont/rook/ceph]} > /dev/null 2>&1; echo rmi-rook=\$?
    $CRI rmi ${ID[amont/ceph/ceph]} > /dev/null 2>&1; echo rmi-ceph=\$?" > "$T/retrait.out" || { cat "$T/retrait.out"; echo "KO   appel du retrait" >&2; exit 1; }
  av=$(sed -n 's/^avant \([0-9]*\) \([0-9]*\)$/\1 \2/p' "$T/retrait.out")
  attendu "place juste avant lue (df utilisé, du containerd)" "$(grep -c . <<< "$av")" 1
  echo "avant : $av"
  mesure "R3 crictl rmi de amont/rook/ceph" "$(grep -o 'rmi-rook=[0-9]*' "$T/retrait.out")" rmi-rook=0
  mesure "R3 crictl rmi de amont/ceph/ceph" "$(grep -o 'rmi-ceph=[0-9]*' "$T/retrait.out")" rmi-ceph=0
  echo "## appel ssh 3 : relevés toutes les 15 s pendant 3 min, dans un seul appel"
  distant "for k in \$(seq 0 12); do echo \"\$(date -u +%H:%M:%SZ) \$(df -B1 --output=used / | tail -1 | tr -d ' ') \$(sudo -n du -x -s -B1 $CTRD | cut -f1)\"; [ \$k = 12 ] || sleep 15; done" > "$T/apres.out"
  sed 's/^/  /' "$T/apres.out"
  ap=$(tail -1 "$T/apres.out" | cut -d' ' -f2-)
  echo "## appel ssh 4 : images et conteneurs après (JSON ; sudo -n true et test -d rejoués)"
  lire_vm
  for r in amont/rook/ceph amont/ceph/ceph; do
    mesure "R3 $r absente du nœud" "$(jq --arg d "${DG[$r]}" '[.images[] | select(any(.repoDigests[]?; endswith("@" + $d)))] | length' "$T/images.json")" 0
  done
  mesure "R3 autres images restantes" "$(jq '.images | length' "$T/images.json")" "$((n - 2))"
  for r in amont/rook/ceph amont/ceph/ceph; do mesure "R1 (après) Zot sert $r@${DG[$r]:7:12}…" "$(present "$r@${DG[$r]}")" "${DG[$r]}"; done
  python3 -I - "$av" "$ap" "$(distant "df -B1 --output=size / | tail -1 | tr -d ' '")" <<'FIN'
import sys
a = list(map(int, sys.argv[1].split())); b = list(map(int, sys.argv[2].split()))
t = int(sys.argv[3])
print(f"R4 place rendue : df {(a[0] - b[0]) / 1e9:.3f} Go, du de containerd {(a[1] - b[1]) / 1e9:.3f} Go ; ratio {a[0] / t:.4f} → {b[0] / t:.4f}")
FIN
  find ~/.cache/supply-chain-poc/16/disque-images -delete
  echo "écarts : $ECARTS"
  echo "# fin : $(date -u +%FT%TZ)"
}
releve 2>&1 | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed "s#$HOME#~#g" | tee "$j"
