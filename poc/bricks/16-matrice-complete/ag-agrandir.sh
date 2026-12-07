#!/usr/bin/env bash
# Brique 16 : agrandissement à chaud du disque de sc-stockage, de 30G à 40G. Prédictions AG-1 à AG-10, gestes, conditions et
# tolérances : resultats/ag-predictions.md, commitées avant le lancement. Accord : « Lancer, 40G (Reco.) » et « vm.sh aussi
# (Reco.) » (question 2026-12-07T08:48:02Z, réponses 09:22:41Z). Script écrit après l'accord (76b28fbf), retouché après la
# relecture du conseiller, avant tout lancement.
# Hôte : virsh domstate, domblkinfo, blockresize sur qemu:///system (sans sudo de l'hôte) ; df et stat locaux ; tout filtrage
# (awk, sed, tail) se fait sur l'hôte. VM : ssh poc@ ; date, sudo -n true, cat (sysfs), lsblk, findmnt, df, command -v,
# systemctl ; sudo -n growpart (passage à sec puis réel) et resize2fs. crane catalog anonyme. Grafana (compte auditeur) :
# Prometheus (point et valeur seulement) et Loki (comptes par unité). Rien n'est arrêté ni redémarré. Pas d'étape retour.
# Tout écart arrête, sans reprise.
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
ssh_vm() { timeout "$1" ssh "${SSH_OPTS[@]}" "poc@${IP[$VM]}" "$2" < /dev/null; }
ECARTS=0
mesure() { # libellé valeur attendu(oui)
  if [ "$2" = "$3" ]; then echo "OK   $1"; else echo "KO   $1 : $2 (attendu $3)"; ECARTS=$((ECARTS + 1)); fi
}
val() { awk -v k="$1" '$1 == k {print $2; exit}' "$2"; }

# Commande distante : seulement les commandes listées dans l'accord ; les sorties brutes sont balisées et filtrées sur l'hôte
LIRE=$(cat <<'R'
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
echo "vm_date $(date -u +%FT%TZ)"
if sudo -n true 2> /dev/null; then echo "sudo ok"; else echo "sudo ko"; fi
for p in /sys/block/vda/vda*; do echo "part ${p##*/} $(cat "$p/start") $(cat "$p/size")"; done
echo "### lsblk"; lsblk -b -n -o NAME,SIZE,TYPE /dev/vda
echo "### fin"
echo "racine $(findmnt -no SOURCE,FSTYPE /)"
echo "### df"; df -B1 --output=size,used,avail /
echo "### fin"
for c in growpart resize2fs; do if command -v "$c" > /dev/null; then echo "outil $c present"; else echo "outil $c absent"; fi; done
echo "### services"; systemctl list-units --type=service --state=running --no-legend --plain
echo "### fin"
echo "minuteur $(systemctl is-active disque-metriques.timer)"
R
)

releve() { # lectures de l'hôte et de la VM, normalisées dans $T/releve-$1, recopiées au journal
  local f=$T/releve-$1 brut=$T/vm-$1
  ssh_vm 120 "$LIRE" > "$brut" || echo "ssh : code $?" >> "$brut"
  {
    echo "hote_date $(date -u +%FT%TZ)"
    echo "etat $(v domstate "$VM" | head -1)"
    echo "capacite $(v domblkinfo "$VM" vda | awk '/^(Capacity|Capacité)/ {print $2}')"
    echo "hote_libre $(df -B1 --output=avail "$POOL_DIR" | tail -1 | tr -d ' ')"
    echo "volume_alloue $(( $(stat -c %b "$POOL_DIR/$VM.qcow2") * 512 ))"
    awk '/^### fin/ {s = ""; next} /^### / {s = $2; next}
         s == "lsblk" {print "lsblk", $0; next}
         s == "df" {if ($1 ~ /^[0-9]+$/) print "df", $1, $2, $3; next}
         s == "services" {print "service", $1; next}
         {print}' "$brut"
    echo "zot_depots $(SSL_CERT_FILE=$P/ca-poc.crt DOCKER_CONFIG=/nonexistent mise exec -- crane catalog "$REG_HOTE" | wc -l)"
  } > "$f"
  cat "$f"
}

conditions() { # conditions de passage d'ag-predictions.md, sur $T/releve-avant ; rend 0 si toutes tiennent
  local f=$T/releve-avant derniere
  ECARTS=0
  mesure "VM en marche" "$(awk '/^etat / {print $2}' "$f")" "running"
  mesure "capacité de vda = $AVANT_OCTETS" "$(val capacite "$f")" "$AVANT_OCTETS"
  mesure "racine /dev/vda1 en ext4" "$(awk '/^racine / {print $2, $3}' "$f")" "/dev/vda1 ext4"
  derniere=$(awk '/^part / {print $3 + $4, $2}' "$f" | sort -n | tail -1 | awk '{print $2}')
  mesure "dernière partition (début + taille le plus grand) = vda1" "$derniere" "vda1"
  mesure "growpart présent" "$(awk '/^outil growpart / {print $3}' "$f")" "present"
  mesure "resize2fs présent" "$(awk '/^outil resize2fs / {print $3}' "$f")" "present"
  mesure "sudo -n accepté" "$(val sudo "$f")" "ok"
  mesure "hôte : au moins $SEUIL_HOTE octets libres" "$([ "$(val hote_libre "$f")" -ge "$SEUIL_HOTE" ] && echo oui || echo non)" "oui"
  echo "conditions en écart : $ECARTS"
  [ "$ECARTS" = 0 ]
}

agrandir() {
  local rc sortie cap
  conditions || { echo "ARRÊT : étape avant non conforme, rien n'est fait"; return 1; }
  echo "## blockresize ($(date -u +%FT%TZ))"
  if v blockresize "$VM" vda "$CIBLE"; then rc=0; else rc=$?; fi
  echo "blockresize : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : blockresize en échec, rien n'a changé"; return 1; }
  cap=$(v domblkinfo "$VM" vda | awk '/^(Capacity|Capacité)/ {print $2}')
  echo "capacité après : $cap"
  [ "$cap" = "$CIBLE_OCTETS" ] || { echo "ARRÊT : AG-1 en écart (attendu $CIBLE_OCTETS) ; partition non touchée"; return 1; }
  echo "OK   AG-1 capacité = $CIBLE_OCTETS"
  echo "## growpart à sec"
  if sortie=$(ssh_vm 120 "sudo -n growpart --dry-run /dev/vda 1" 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "growpart --dry-run : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : disque agrandi, passage à sec de growpart non conforme (code $rc) ; partition non touchée"; return 1; }
  echo "## growpart"
  if sortie=$(ssh_vm 120 "sudo -n growpart /dev/vda 1" 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "growpart : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : disque agrandi, growpart en échec"; return 1; }
  echo "## resize2fs"
  # shellcheck disable=SC2016  # r=$? et date s'évaluent sur la VM
  if sortie=$(ssh_vm 300 'sudo -n resize2fs /dev/vda1; r=$?; echo "vm_date $(date -u +%FT%TZ)"; exit $r' 2>&1); then rc=0; else rc=$?; fi
  printf '%s\n' "$sortie"; echo "resize2fs : rc $rc"
  [ "$rc" = 0 ] || { echo "ARRÊT : partition agrandie, resize2fs en échec"; return 1; }
  echo "## fin agrandir ($(date -u +%FT%TZ))"
}

verdicts_apres() { # AG-1, AG-4 à AG-7 sur les relevés avant et après
  local a=$T/releve-avant b=$T/releve-apres ta ua tb ub d
  ECARTS=0
  mesure "AG-1 capacité = $CIBLE_OCTETS" "$(val capacite "$b")" "$CIBLE_OCTETS"
  read -r ta ua < <(awk '$1 == "df" {print $2, $3}' "$a")
  read -r tb ub < <(awk '$1 == "df" {print $2, $3}' "$b")
  echo "taille de / : $ta → $tb octets ; utilisé : $ua → $ub"
  mesure "AG-4 taille de / entre 40 000 et 40 200 Mio ($((tb / 1048576)) Mio)" \
    "$(awk -v t="$tb" 'BEGIN {m = t / 1048576; print (m >= 40000 && m <= 40200) ? "oui" : "non"}')" oui
  mesure "AG-5 utilisé avant et après à moins de 0,5 Go" "$(awk -v a="$ua" -v b="$ub" 'BEGIN {d = b - a; if (d < 0) d = -d; print (d < 5e8) ? "oui" : "non"}')" oui
  echo "AG-5 ratio : utilisé d'avant / taille d'après = $(awk -v u="$ua" -v t="$tb" 'BEGIN {printf "%.4f", u / t}') ; utilisé d'après / taille d'après = $(awk -v u="$ub" -v t="$tb" 'BEGIN {printf "%.4f", u / t}')"
  mesure "AG-5 les deux ratios à 0,01 près" "$(awk -v a="$ua" -v b="$ub" -v t="$tb" 'BEGIN {d = (b - a) / t; if (d < 0) d = -d; print (d <= 0.01) ? "oui" : "non"}')" oui
  d=$(diff <(awk '$1 == "service" {print $2}' "$a") <(awk '$1 == "service" {print $2}' "$b") || true)
  [ -z "$d" ] || printf 'différences de services (< avant, > après) :\n%s\n' "$d"
  mesure "AG-6 services actifs égaux et non vides ($(grep -c '^service ' "$b") après)" \
    "$([ -z "$d" ] && [ "$(grep -c '^service ' "$a")" -gt 0 ] && echo oui || echo non)" oui
  mesure "AG-6 dépôts de Zot égaux et non nuls ($(val zot_depots "$a") → $(val zot_depots "$b"))" \
    "$([ "$(val zot_depots "$a")" = "$(val zot_depots "$b")" ] && [ "$(val zot_depots "$b")" -gt 0 ] && echo oui || echo non)" oui
  mesure "AG-7 allocation du volume : +$(( $(val volume_alloue "$b") - $(val volume_alloue "$a") )) octets, moins de 0,1 Go" \
    "$([ $(( $(val volume_alloue "$b") - $(val volume_alloue "$a") )) -lt 100000000 ] && echo oui || echo non)" oui
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

gq() { # corps JSON : réponse de /api/ds/query sur la sortie standard ; code non nul si HTTP n'est pas 200
  local c
  c=$(printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 60 --cacert "$P/ca-poc.crt" \
    -o "$T/r.json" -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d "$1" "$GRAF/api/ds/query" 2> /dev/null || true)
  [ "$c" = 200 ] || { echo "KO   réponse HTTP $c" >&2; return 1; }
  cat "$T/r.json"
}
prom() { # expression : valeur pour point="/" (seules l'étiquette point et la valeur sont lues)
  gq "$(jq -nc --arg e "$1" '{from: "now-5m", to: "now", queries: [{refId: "A", datasource: {uid: "prometheus"}, expr: $e, instant: true, range: false}]}')" |
    jq -r '.results.A.frames[]? | select(.schema.fields[1].labels.point == "/") | .data.values[1][-1]' | head -1
}
loki() { # motif : somme des lignes du journal de la VM qui le contiennent, sur 3 h, puis le détail par unité
  gq "$(jq -nc --arg e "sum by (unite) (count_over_time({noeud=\"$VM\", source=\"journal\"} |= \"$1\" [3h]))" '{from: "now-3h", to: "now", queries: [{refId: "A", datasource: {uid: "loki"}, expr: $e, queryType: "instant"}]}')" |
    jq -r '.results.A.frames[]? | "\(.schema.fields[1].labels.unite // "-") \(.data.values[1][-1])"'
}
grafana() { # AG-8 et AG-9
  local b=$T/releve-apres tb ub i mx attendu l n e
  ECARTS=0
  [ -s "$b" ] || { echo "ARRÊT : étape apres non jouée"; return 1; }
  read -r tb ub < <(awk '$1 == "df" {print $2, $3}' "$b")
  attendu=$(awk -v u="$ub" -v t="$tb" 'BEGIN {printf "%.4f", u / t}')
  i=$(prom 'disque_utilise_ratio{point="/"}'); mx=$(prom 'max_over_time(disque_utilise_ratio{point="/"}[3h])')
  echo "Prometheus : instantané $i ; maximum sur 3 h $mx ; attendu (utilisé / taille d'après) $attendu"
  mesure "AG-8 instantané à 0,01 près de l'attendu" "$(awk -v i="${i:-9}" -v a="$attendu" 'BEGIN {d = i - a; if (d < 0) d = -d; print (d <= 0.01) ? "oui" : "non"}')" oui
  mesure "AG-8 le maximum sur 3 h dépasse l'instantané d'au moins 0,1" "$(awk -v i="${i:-9}" -v m="${mx:-0}" 'BEGIN {print (m - i >= 0.1) ? "oui" : "non"}')" oui
  for e in growpart resize2fs; do
    l=$(loki "$e"); printf 'Loki, %s, par unité :\n%s\n' "$e" "$l"
    n=$(awk '{s += $2} END {print s + 0}' <<< "$l")
    mesure "AG-9 au moins une ligne contenant $e ($n)" "$([ "$n" -gt 0 ] && echo oui || echo non)" oui
  done
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

principal() {
  echo "# ag-agrandir.sh $etape, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD)"
  echo "accord recopié : « Lancer, 40G (Reco.) », « vm.sh aussi (Reco.) » (réponses 2026-12-07T09:22:41Z)"
  case $etape in
    avant) releve avant; echo "## conditions"; conditions ;;
    agrandir) [ -s "$T/releve-avant" ] || { echo "ARRÊT : étape avant non jouée"; return 1; }; agrandir ;;
    apres) releve apres; echo "## verdicts"; verdicts_apres ;;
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
