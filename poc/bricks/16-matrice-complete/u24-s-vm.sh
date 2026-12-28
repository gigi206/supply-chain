#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, REG, REG_HOTE, S, P : définis par commun.sh
# Brique 16, Ubuntu 24.04, S : VM et OpenBao. Dérivé de u24-q-vm.sh ; une étape de plus, reprise (OpenBao descellé et contrôlé).
#   vm-demarrer, alloy, reprise, puis u24-s.sh, puis vm-arreter.
#   Écarts avec u24-d2.sh : la TSA et Chains ne sont pas recréées (S ne crée aucun TaskRun et n'horodate rien) ; les Jobs du CronJob
#   horodatage, qui échouent sans TSA, ne sont pas attendus à l'extinction.
# Usage (racine du dépôt) : ACCORD='…' DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-s-vm.sh <étape>
#   (journal resultats/u24-s-<étape>.log, jamais réécrit : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"
RES=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/u24-s/vm
TV=$HOME/.cache/supply-chain-poc/16/u24-s-vm   # marqueur des VM démarrées
CA=$P/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
REDEM=$here/redemarrer.sh
IMG=$REG/$(sed -n "s#^image publiée : $REG/\(builds/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$RES/u24-d2-build.log")
NET=supply-chain-poc
VMS="sc-stockage sc-confiance sc-build"
MEM_AUTRES=5500 MEM_MIN=3000   # Mo : autres charges de l'hôte, marge (u24-p.sh)
DISQUE_SEUIL=15360             # Mo libres sur /home
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) mesuré(s) avant $1 : arrêt fermé, décision du propriétaire" >&2; exit 1; }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
accord() { : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt:étiquette ou dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $s == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
v() { virsh -c qemu:///system "$@" < /dev/null; }
vm_active() { # lecture de virsh en échec : arrêt, jamais « éteinte »
  local l; l=$(v list --name) || { echo "KO   virsh list illisible" >&2; exit 1; }
  grep -xF "$1" <<< "$l" > /dev/null
}
net_actif() { v net-list --name | grep -xF "$NET" > /dev/null; }
mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
home_libre() { stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}'; }
etat_vm() { # les trois VM du cluster et le réseau seulement ; aucune autre VM n'est nommée
  local x
  for x in $VMS; do printf '%s %s ; ' "$x" "$(vm_active "$x" && echo allumée || echo éteinte)"; done
  echo "réseau $NET $(net_actif && echo actif || echo inactif) ; mémoire disponible $(mem_dispo) Mo ; /home $(home_libre) Mo libres"
}
mem_vm() { # Mo que les VM en marche peuvent encore prendre : somme des (alloué - RSS) des qemu (u24-t-banc.sh)
  local p a u t=0
  for p in $(pgrep -f '^/usr/bin/qemu-system'); do
    a=$(tr '\0' ' ' < "/proc/$p/cmdline" | sed -nE 's/.* -m size=([0-9]+)k .*/\1/p'); u=$(awk '/^VmRSS:/ {print $2}' "/proc/$p/status")
    [ -n "$a" ] && [ -n "$u" ] || { echo illisible; return; }
    [ "$a" -gt "$u" ] && t=$((t + (a - u) / 1024))
  done
  echo "$t"
}
seuils() { # Mo des VM à démarrer : mémoire et disque de l'hôte ; arrêt fermé, retentable, seuil jamais abaissé
  local g s m d
  g=$(mem_vm); case $g in ''|*[!0-9]*) echo "KO   mémoire des VM en marche illisible" >&2; exit 1 ;; esac
  s=$(($1 + g + MEM_AUTRES + MEM_MIN)); m=$(mem_dispo); d=$(home_libre)
  echo "mémoire : $m Mo disponibles ; seuil $s = VM à démarrer $1 + croissance possible des VM en marche $g + autres charges $MEM_AUTRES + marge $MEM_MIN ; /home : $d Mo libres (seuil $DISQUE_SEUIL)"
  [ "$m" -ge "$s" ] || { echo "KO   mémoire disponible sous le seuil : rien n'est touché" >&2; exit 1; }
  [ "$d" -ge "$DISQUE_SEUIL" ] || { echo "KO   place libre sous le seuil : rien n'est touché" >&2; exit 1; }
  echo "OK   seuils de l'hôte"
}
pod_pret() { # espace préfixe depuis(époque) : « oui » si un pod du préfixe est prêt et a démarré après cette heure
  kc --request-timeout=10s get pods -n "$1" -o json 2> /dev/null | jq -r --arg p "$2" --argjson d "$3" '
    [.items[] | select(.metadata.name | startswith($p)) | select(.metadata.deletionTimestamp == null)
      | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))
      | select(all(.status.containerStatuses[]; (.state.running.startedAt // "1970-01-01T00:00:00Z" | fromdateiso8601) >= $d))] | if length > 0 then "oui" else "non" end' 2> /dev/null || echo non
}
manque() { # depuis(époque) : ce qui ne répond pas encore ; vide si tout répond. Bail de nœud d'il y a 60 s au plus, et d'après l'allumage.
  local d=$1 n r x
  [ "$(kc --request-timeout=10s get --raw=/readyz 2> /dev/null || true)" = ok ] || { echo "API"; return; }
  for n in $VMS; do
    r=$(kc --request-timeout=10s get lease -n kube-node-lease "$n" -o jsonpath='{.spec.renewTime}' 2> /dev/null || true)
    [ -n "$r" ] && r=$(date -d "$r" +%s) && [ "$r" -ge "$d" ] && [ "$r" -ge $(($(date +%s) - 60)) ] || { printf 'bail-%s ' "$n"; continue; }
    [ "$(kc --request-timeout=10s get node "$n" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2> /dev/null || true)" = True ] || printf 'nœud-%s ' "$n"
  done
  [ "$(pod_pret tekton-pipelines tekton-pipelines-webhook "$d")" = oui ] || printf 'webhook-tekton '
  [ "$(pod_pret kyverno kyverno-admission-controller "$d")" = oui ] || printf 'webhook-kyverno '
  x=$(present "${IMG#"$REG"/}" 2> /dev/null || true); [ "$x" = "${IMG#*@}" ] || printf 'zot '   # image de B, servie au banc (UD-7)
  x=$(ratio); case $x in illisible|0) printf 'disque ' ;; esac
  x=$(nombre loki 'sum(count_over_time({noeud="sc-stockage", source="audit-zot"}[5m]))'); [ "$x" != illisible ] || printf 'loki '
}
en_cours() { # Jobs et PipelineRuns non terminés, « espace/genre/nom », joints ; « illisible » si un get échoue
  local a b
  a=$(kc --request-timeout=10s get jobs -A -o json 2> /dev/null) && b=$(kc --request-timeout=10s get pipelineruns -A -o json 2> /dev/null) || { echo illisible; return; }
  { jq -r '.items[] | select((.status.active // 0) > 0) | "\(.metadata.namespace)/job/\(.metadata.name)"' <<< "$a"
    jq -r '.items[] | select(.status.completionTime == null) | "\(.metadata.namespace)/pipelinerun/\(.metadata.name)"' <<< "$b"; } | paste -sd' '
}
hors_horodatage() { [ "$1" = illisible ] && echo illisible || { tr ' ' '\n' <<< "$1" | grep -v '^horodatage/job/' || true; } | paste -sd' '; }

etape_vm_demarrer() {
  local x d t0 m="" ok2=0 a="" s=0
  accord
  [ ! -e "$TV" ] || { echo "KO   16/u24-s-vm existe déjà : VM déjà démarrées une fois par ce script (une reprise est une nouvelle question)" >&2; exit 1; }
  echo "avant : $(etat_vm)"
  for x in $VMS; do
    attendu "VM $x définie" "$(v list --all --name | grep -cxF "$x" || true)" 1
    m=$(v dominfo "$x" | awk '/^Max memory:/ {print int($3 / 1024)}'); echo "  $x : $m Mo définis"
    vm_active "$x" || { a="$a $x"; s=$((s + m)); }
  done
  seuils "$s"
  mkdir -p "$TV"; : > "$TV/vm-demarrees"
  d=$(date -u +%s); t0=$SECONDS
  net_actif || { v net-start "$NET" > /dev/null; echo "réseau $NET démarré à $(date -u +%FT%TZ)"; }
  for x in $VMS; do
    if [[ " $a " == *" $x "* ]]; then
      ! vm_active "$x" || { echo "KO   $x allumée depuis la première lecture, pas par ce script : arrêt" >&2; exit 1; }
      echo "$x" >> "$TV/vm-demarrees"   # avant le démarrage : une coupure ici laisse la VM à arrêter
      v start "$x" > /dev/null || {
        ! vm_active "$x" || { grep -vxF "$x" "$TV/vm-demarrees" > "$TV/marque" || true; mv "$TV/marque" "$TV/vm-demarrees"; echo "$x : active malgré l'échec du démarrage, retirée des VM à arrêter" >&2; }
        echo "KO   virsh start $x" >&2; exit 1; }
      echo "$x : démarrée à $(date -u +%FT%TZ)"
    else echo "$x : déjà allumée, laissée telle quelle (ne sera pas arrêtée)"; fi
  done
  [ "$(grep -c . "$TV/vm-demarrees" || true)" = 3 ] || d=0   # VM trouvée allumée : l'heure de démarrage de ses pods ne se juge pas
  while [ $((SECONDS - t0)) -lt 600 ]; do   # deux lectures complètes de suite, à 15 s d'intervalle
    m=$(manque "$d")
    if [ -z "$m" ]; then ok2=$((ok2 + 1)); [ "$ok2" -lt 2 ] || break; else ok2=0; fi
    echo "  $((SECONDS - t0)) s : ${m:-tout répond}"
    sleep 15
  done
  [ "$ok2" -ge 2 ] || { echo "KO   après $((SECONDS - t0)) s, ne répond pas : $m ; rien n'est lancé (étape vm-arreter à jouer)" >&2; exit 1; }
  echo "OK   API, trois nœuds, webhooks de Tekton et de Kyverno, Zot, disque et Loki répondent : $((SECONDS - t0)) s"
  echo "après : $(etat_vm)"
}

etape_alloy() {
  local d n
  accord; [ -s "$TV/vm-demarrees" ] || { echo "KO   aucune VM démarrée par ce script" >&2; exit 1; }
  sed -n '/^# debut-b1$/,/^# fin-b1$/p' "$REDEM" > "$T/alloy.sh"
  attendu "redemarrer.sh" "$(suivi_git "$REDEM")" "suivi et égal à HEAD"
  attendu "fonctions extraites de redemarrer.sh" "$(grep -c -E '^alloy_(debut|evenements)\(\) ' "$T/alloy.sh")" 2
  . "$T/alloy.sh"
  d=$(date -u +%s)
  if alloy_evenements; then n=oui; else n=non; fi
  attendu "Alloy relancé, événements transmis, observateur sans erreur" "$n" oui
  for _ in $(seq 18); do n=$(nombre loki "sum(count_over_time({source=\"evenements-k8s\"}[$(( $(date -u +%s) - d + 5 ))s]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] && break; sleep 10; done
  attendu "lignes d'événements lues dans Loki par Grafana ($n)" "$([ "$n" != illisible ] && [ "$n" -gt 0 ] && echo oui || echo non)" oui
  sans_ecart "la fin"
}

etape_vm_arreter() {
  local x t0 l
  accord
  [ -e "$TV/vm-demarrees" ] || { echo "KO   16/u24-s-vm/vm-demarrees absent : aucune VM démarrée par ce script" >&2; exit 1; }
  l=$(paste -sd' ' "$TV/vm-demarrees")
  echo "## US-15 rien en cours dans le cluster (300 s d'attente au plus)"
  for _ in $(seq 60); do x=$(hors_horodatage "$(en_cours)"); { [ -z "$x" ] || [ "$x" = illisible ]; } && break; sleep 5; done
  if [ "$x" = illisible ]; then echo "relevé (non compté) API illisible : arrêt sans ce contrôle"
  else attendu "US-15 Jobs et PipelineRuns en cours" "$x" ""; fi
  echo "avant : $(etat_vm)"
  echo "VM démarrées par vm-demarrer, seules arrêtées : ${l:-aucune}"
  t0=$SECONDS
  for x in $l; do if vm_active "$x"; then v shutdown "$x" > /dev/null && echo "$x : arrêt demandé à $(date -u +%FT%TZ)" || echo "W: $x : demande d'arrêt refusée"; else echo "$x : déjà éteinte"; fi; done
  for x in $l; do
    while vm_active "$x" && [ $((SECONDS - t0)) -lt 600 ]; do sleep 3; done
    mesure "$x" "$(vm_active "$x" && echo "encore allumée après $((SECONDS - t0)) s (rien de forcé)" || echo éteinte)" éteinte
  done
  echo "après : $(etat_vm) ; $((SECONDS - t0)) s"
  sans_ecart "la fin"
  mv "$TV/vm-demarrees" "$TV/vm-arretees-$(date -u +%Y%m%dT%H%M%SZ)"   # consommée : rejouer l'étape n'arrête plus rien
}

pret_bao() { kc get pod -n openbao openbao-0 -o json | jq -r '[.status.conditions[]? | select(.type == "Ready") | .status] | join("")'; }
etape_reprise() { # OpenBao descellé par openbao.sh (sonde du pod : prêt = descellé), clé chains relue
  local o
  accord; [ -s "$TV/vm-demarrees" ] || { echo "KO   aucune VM démarrée par ce script" >&2; exit 1; }
  export RESULTATS=$RES/u24-s-reprise
  [ ! -e "$RESULTATS" ] || { echo "KO   $RESULTATS existe déjà : rien n'est écrasé" >&2; exit 1; }
  mkdir -p "$RESULTATS"
  echo "avant : openbao-0 Ready=$(pret_bao)"
  mise run confiance:openbao -- deverrouiller controle
  for _ in $(seq 15); do o=$(pret_bao); [ "$o" = True ] && break; sleep 2; done
  attendu "openbao-0 prêt" "$o" True
  attendu "empreinte de la clé chains relue" "$(grep -c 'clé publique identique (empreinte 815d0fbe' "$RESULTATS/openbao-controle.log" || true)" 1
}

IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
[ "$#" = 1 ] || { echo "usage : $0 vm-demarrer|alloy|reprise|vm-arreter" >&2; exit 2; }
case $1 in vm-demarrer|alloy|reprise|vm-arreter) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
[ "${#IMG}" -gt 100 ] || { echo "KO   deb noble non lu dans u24-d2-build.log" >&2; exit 1; }
j=$RES/u24-s-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j" >&2; exit 1; }
exec 9> "$HOME/.cache/supply-chain-poc/16/u24-p-d.verrou"
flock -n 9 || { echo "une étape de P, de D ou de Q tourne déjà" >&2; exit 1; }
mkdir -p "$T"
{ set -e
  echo "# u24-s-vm.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${1//-/_}"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#192\.168\.[0-9]+\.[0-9]+#[adresse privée]#g' | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
