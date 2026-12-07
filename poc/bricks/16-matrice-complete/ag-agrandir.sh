#!/usr/bin/env bash
# Brique 16 : agrandissement à chaud du disque de sc-stockage, de 30G à 40G. Prédictions AG-1 à AG-10, gestes et conditions :
# resultats/ag-predictions.md, commitées avant la question. Accord : « Lancer, 40G (Reco.) » et « vm.sh aussi (Reco.) »
# (question 2026-12-07T08:48:02Z, réponses 09:22:41Z). Script écrit après l'accord, commité et relu avant de tourner.
# Hôte : virsh domstate, domblkinfo, blockresize sur qemu:///system (sans sudo de l'hôte) ; df et stat locaux.
# VM : ssh poc@ ; lectures (date, sudo -n true, sysfs, lsblk, findmnt, df, command -v, systemctl) ; sudo -n growpart
# (passage à sec puis réel) et resize2fs. crane catalog anonyme. Grafana (compte auditeur) : Prometheus et Loki, comptes.
# Rien n'est arrêté ni redémarré. Pas d'étape retour (ext4 ne se réduit pas à chaud). Tout écart arrête, sans reprise.
# Usage (racine du dépôt) : env -u SSH_AUTH_SOCK DISTRO=rke2 bash poc/bricks/16-matrice-complete/ag-agrandir.sh avant|agrandir|apres|grafana
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh" > /dev/null   # sur, SSH_OPTS, IP, P, S, REG_HOTE
VM=sc-stockage
CIBLE=40G
CIBLE_OCTETS=42949672960
AVANT_OCTETS=32212254720
POOL_DIR=/var/lib/libvirt/supply-chain-poc   # déclaré par vm.sh, ligne 22 ; confirmé par df le 07/12
SEUIL_HOTE=13300000000                       # ce que sc-stockage peut allouer d'ici son alerte, à 40G (ag-predictions.md)
T=$HOME/.cache/supply-chain-poc/16/ag
GRAF=https://${IP[$VM]}:3001
etape=${1:-}
case $etape in avant|agrandir|apres|grafana) ;; *) echo "usage : $0 avant|agrandir|apres|grafana" >&2; exit 2 ;; esac
j=$h/resultats/ag-$etape.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
mkdir -p "$T"
v() { virsh -c qemu:///system "$@"; }

LIRE=$(cat <<'R'
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo "vm_date $(date -u +%FT%TZ)"
if sudo -n true 2> /dev/null; then echo "sudo ok"; else echo "sudo ko"; fi
for p in /sys/block/vda/vda*; do echo "part ${p##*/} $(cat "$p/start") $(cat "$p/size")"; done
lsblk -b -n -o NAME,SIZE,TYPE /dev/vda | sed 's/^/lsblk /'
echo "racine $(findmnt -no SOURCE,FSTYPE /)"
df -B1 --output=size,used,avail / | tail -1 | awk '{print "df", $1, $2, $3}'
for c in growpart resize2fs; do if command -v "$c" > /dev/null; then echo "outil $c present"; else echo "outil $c absent"; fi; done
systemctl list-units --type=service --state=running --no-legend --plain | awk '{print "service", $1}'
echo "minuteur $(systemctl is-active disque-metriques.timer)"
R
)

releve() { # écrit les lectures de l'hôte et de la VM dans $T/releve-$1 et au journal
  local f=$T/releve-$1
  {
    echo "hote_date $(date -u +%FT%TZ)"
    echo "etat $(v domstate "$VM" | head -1)"
    echo "capacite $(v domblkinfo "$VM" vda | awk '/^(Capacity|Capacité)/ {print $2}')"
    echo "hote_libre $(df -B1 --output=avail "$POOL_DIR" | tail -1 | tr -d ' ')"
    echo "volume_alloue $(( $(stat -c %b "$POOL_DIR/$VM.qcow2") * 512 ))"
    timeout 120 ssh "${SSH_OPTS[@]}" "poc@${IP[$VM]}" "$LIRE" < /dev/null
    echo "zot_depots $(SSL_CERT_FILE=$P/ca-poc.crt DOCKER_CONFIG=/nonexistent mise exec -- crane catalog "$REG_HOTE" | wc -l)"
  } > "$f"
  cat "$f"
}

conditions() { # conditions de passage d'ag-predictions.md, sur $T/releve-avant ; rend 0 si toutes tiennent
  local f=$T/releve-avant k=0 derniere
  c() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; k=$((k + 1)); fi; }
  c "VM en marche" "$(awk '/^etat / {print $2}' "$f")" "running"
  c "capacité de vda" "$(awk '/^capacite / {print $2}' "$f")" "$AVANT_OCTETS"
  c "racine" "$(awk '/^racine / {print $2, $3}' "$f")" "/dev/vda1 ext4"
  derniere=$(awk '/^part / {print $3 + $4, $2}' "$f" | sort -n | tail -1 | awk '{print $2}')
  c "dernière partition (début + taille le plus grand)" "$derniere" "vda1"
  c "growpart" "$(awk '/^outil growpart / {print $3}' "$f")" "present"
  c "resize2fs" "$(awk '/^outil resize2fs / {print $3}' "$f")" "present"
  c "sudo -n" "$(awk '/^sudo / {print $2}' "$f")" "ok"
  c "hôte : au moins $SEUIL_HOTE octets libres" "$([ "$(awk '/^hote_libre / {print $2}' "$f")" -ge "$SEUIL_HOTE" ] && echo oui || echo non)" "oui"
  echo "conditions en écart : $k"
  [ "$k" = 0 ]
}

agrandir() {
  local rc sortie
  conditions || { echo "ARRÊT : étape avant non conforme, rien n'est fait"; return 1; }
  echo "## blockresize ($(date -u +%FT%TZ))"
  if v blockresize "$VM" vda "$CIBLE"; then rc=0; else rc=$?; fi
  echo "blockresize : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : blockresize en échec, rien n'a changé"; return 1; }
  echo "capacité après : $(v domblkinfo "$VM" vda | awk '/^(Capacity|Capacité)/ {print $2}') (attendu $CIBLE_OCTETS)"
  echo "## growpart à sec"
  if sortie=$(timeout 120 ssh "${SSH_OPTS[@]}" "poc@${IP[$VM]}" "sudo -n growpart --dry-run /dev/vda 1" < /dev/null 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "growpart --dry-run : rc $rc"
  if [ "$rc" != 0 ] || ! grep -q '^CHANGE' <<< "$sortie"; then echo "ARRÊT : disque agrandi, passage à sec de growpart non conforme ; partition non touchée"; return 1; fi
  echo "## growpart"
  if sortie=$(timeout 120 ssh "${SSH_OPTS[@]}" "poc@${IP[$VM]}" "sudo -n growpart /dev/vda 1" < /dev/null 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "growpart : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : disque agrandi, growpart en échec"; return 1; }
  echo "## resize2fs"
  if sortie=$(timeout 300 ssh "${SSH_OPTS[@]}" "poc@${IP[$VM]}" "sudo -n resize2fs /dev/vda1; date -u +%FT%TZ" < /dev/null 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "resize2fs : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : partition agrandie, resize2fs en échec"; return 1; }
  echo "## fin agrandir ($(date -u +%FT%TZ))"
}

gq() { # corps JSON : réponse de /api/ds/query sur la sortie standard ; arrêt si le code HTTP n'est pas 200
  local c
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 60 --cacert "$P/ca-poc.crt" \
    -o "$T/r.json" -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d "$1" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo "KO   réponse HTTP $c"; return 1; }
  cat "$T/r.json"
}
grafana() {
  local e
  for e in 'disque_utilise_ratio{point="/"}' 'max_over_time(disque_utilise_ratio{point="/"}[3h])' 'min_over_time(disque_utilise_ratio{point="/"}[3h])'; do
    echo "## Prometheus : $e"
    gq "$(jq -nc --arg e "$e" '{from: "now-5m", to: "now", queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: $e, instant: true, range: false}]}')" |
      jq -r '.results.A.frames[]? | "\((.schema.fields[1].labels // {}) | to_entries | map(.key + "=" + .value) | join(",")) \(.data.values[1][-1])"'
  done
  for e in growpart resize2fs; do
    echo "## Loki : lignes du journal de $VM contenant $e (3 h), par unité"
    gq "$(jq -nc --arg e "sum by (unite) (count_over_time({noeud=\"$VM\", source=\"journal\"} |= \"$e\" [3h]))" '{from: "now-3h", to: "now", queries: [{refId: "A", datasource: {uid: "loki"}, expr: $e, queryType: "instant"}]}')" |
      jq -r '.results.A.frames[]? | "\((.schema.fields[1].labels // {}) | to_entries | map(.key + "=" + .value) | join(",")) \(.data.values[1][-1])"'
  done
}

principal() {
  echo "# ag-agrandir.sh $etape, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD)"
  echo "accord recopié : « Lancer, 40G (Reco.) », « vm.sh aussi (Reco.) » (réponses 2026-12-07T09:22:41Z)"
  case $etape in
    avant) releve avant; echo "## conditions"; conditions ;;
    agrandir) [ -s "$T/releve-avant" ] || { echo "ARRÊT : étape avant non jouée"; return 1; }; agrandir ;;
    apres) releve apres ;;
    grafana) grafana ;;
  esac
}
set +e
principal > "$T/brut-$etape.log" 2>&1
rc=$?
set -e
sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' "$T/brut-$etape.log" | sed "s#$HOME#~#g" > "$j"
echo "# code $rc" >> "$j"
cat "$j"
exit "$rc"
