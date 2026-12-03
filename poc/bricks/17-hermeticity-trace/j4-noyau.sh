#!/usr/bin/env bash
# Brique 17, jalon J4 : noyau -debug de l'archive Kata 4.3.1 sous un handler d'essai (kata-essai), puis retrait.
# Accord du propriétaire : « Lance J4 (Recommandé) », 03/12/2026 (22:21:50Z). Prédictions : resultats/j4-predictions.md.
#   avant    pod 1 restreint sous kata (état de départ, tirage de l'image) ; RuntimeClass kata-essai ; pod d'essai en
#            dry-run serveur. Aucun ssh. Refus : RuntimeClass supprimée, arrêt
#   pose     rattrapage suspendu d'abord ; noyau -debug et configuration du shim d'essai (seule la ligne kernel change)
#            copiés dans /var/lib/kata-essai de sc-build ; fichier d'appoint essai/kata-essai.toml ; rke2-agent redémarré
#   mesure   pods 2 (kata) et 3 (kata-essai) : uname -r, BTF, vCPU, mémoire ; argument -kernel de QEMU lu sur sc-build ;
#            lignes comptées dans Loki par Grafana (compte auditeur, corps jamais affichés)
#   retrait  toujours lancé une fois la pose commencée : rattrapage suspendu, fichier d'appoint et dossier d'essai
#            supprimés, rke2-agent redémarré, RuntimeClass supprimée ; pod 4 restreint sous kata ; état comparé à avant
# Aucun hôte extérieur : noyau tiré de l'archive du cache de la 08 (empreinte revérifiée). Exige DISTRO=rke2.
#
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- poc/bricks/17-hermeticity-trace/j4-noyau.sh
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
H08=$here/../08-trust-plane
. "$H08/commun.sh"
[ "$DISTRO" = rke2 ] || { echo "KO   J4 exige DISTRO=rke2 (DISTRO=$DISTRO)" >&2; exit 1; }
T=$HOME/.cache/supply-chain-poc/17/j4
mkdir -p "$T"

ARCHIVE=$O/telechargements/kata/kata-static-4.3.1-amd64.tar.zst
ARCHIVE_SHA=1463a2b86845f4d3d8e87f2f764ec59856fc0fee3520967a79ade32762be2e97   # KATA_STATIC_SHA de kata.sh
NOYAU=vmlinux-6.18.56-208-debug
CONF_ARCHIVE=opt/kata/share/defaults/kata-containers/runtime-rs/configuration-qemu-runtime-rs.toml
CONF_SHA=915b45824b6e13c28944b7a0ee9f923398debbd136507303ec09c3d3af0eed3c       # kata-manifeste.txt, ligne 5
BUSYBOX=$REG/amont/rancher/mirrored-library-busybox@sha256:ad9fa4d07136a83e69a54ef00102f579d04eba431932de3b0f098cc5d5948f9f   # comme kata.sh
GRAF=https://192.168.161.13:3001
MESURE='echo "noyau : $(uname -r)"; echo "vCPU : $(nproc)"; grep MemTotal /proc/meminfo
if [ -e /sys/kernel/btf/vmlinux ]; then echo "btf : présent, $(wc -c < /sys/kernel/btf/vmlinux) octets"; else echo "btf : absent"; fi
sleep 25'

masque() { sed -u -e "s#$HOME#~#g" -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }

runtime() { # handler : section du runtime CRI chargé par containerd sur sc-build, vide si absente
  sur sc-build "sudo $D_CRICTL info" 2>/dev/null | jq -c --arg h "$1" '.config.containerd.runtimes[$h] // empty | {runtimeType, runtimePath,
    privileged_without_host_devices, PodAnnotations, ContainerAnnotations, ConfigPath: .options.ConfigPath}' 2>/dev/null || true
}

conforme_vm() { # /opt/kata de sc-build égal au manifeste de la 08 : sha256 des fichiers, liens, aucun fichier en trop
  grep -vF ' -> ' "$H08/resultats/kata-manifeste.txt" > "$T/manifeste.sha256"
  sur sc-build "cd / && sha256sum -c --quiet" < "$T/manifeste.sha256" > "$T/vm.out" 2>&1 || return 1
  [ "$(sur sc-build 'cd / && find opt/kata -type l -printf "%p -> %l\n" | sort')" = "$(grep -F ' -> ' "$H08/resultats/kata-manifeste.txt")" ] \
    && [ "$(sur sc-build 'find /opt/kata -type f | wc -l')" = "$(wc -l < "$T/manifeste.sha256")" ]
}

suspendre() { # CronJob rattrapage suspendu ; attend jusqu'à $1 essais (30 s) qu'aucun PipelineRun ni pod hors DaemonSet ne
  # tourne sur sc-build ; code 1 sinon (rattrapage repris)
  local i n r
  kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":true}}' >/dev/null
  for i in $(seq "$1"); do
    n=$(kubectl get pipelineruns -n builds -o json | jq '[.items[] | select(.status.completionTime == null)] | length')
    r=$(kubectl get pods -A --field-selector spec.nodeName=sc-build,status.phase=Running -o json \
      | jq '[.items[] | select(([.metadata.ownerReferences[]?.kind] | index("DaemonSet")) == null)] | length')
    [ "$n" = 0 ] && [ "$r" = 0 ] && { echo "rattrapage suspendu ; aucun PipelineRun actif, aucun pod hors DaemonSet sur sc-build"; return 0; }
    echo "attente $i : $n PipelineRun(s) actif(s), $r pod(s) hors DaemonSet sur sc-build"
    [ "$i" = "$1" ] || sleep 30
  done
  reprendre; return 1
}
reprendre() { kubectl patch cronjob -n declencheurs rattrapage --type merge -p '{"spec":{"suspend":false}}' >/dev/null; echo "rattrapage repris"; }

redemarrer_agent() { # attendu-présent (oui|non) : rke2-agent redémarré, attend kata chargé et kata-essai présent ou absent, nœud Ready
  local d=$(date +%s) k e i ok
  sur sc-build "sudo systemctl restart $D_AGENT"
  for i in $(seq 90); do
    k=$(runtime kata); e=$(runtime kata-essai); ok=0
    if [ "$1" = oui ]; then [ -n "$e" ] && ok=1; else [ -z "$e" ] && ok=1; fi
    [ -n "$k" ] && [ "$ok" = 1 ] && break
    sleep 2
  done
  kubectl wait --for=condition=Ready node/sc-build --timeout=180s >/dev/null || { echo "KO   sc-build non Ready"; return 1; }
  echo "$D_AGENT : $(sur sc-build "systemctl is-active $D_AGENT") ; kata chargé : $([ -n "$k" ] && echo oui || echo non) ; kata-essai chargé : $([ -n "$e" ] && echo oui || echo non) ; sc-build Ready $(( $(date +%s) - d )) s après le redémarrage"
}

pod_json() { # nom runtimeClass : pod restreint de builds (comme pod_spec de kata.sh, avec limites), dans $T/<nom>.json
  jq -n --arg n "$1" --arg rc "$2" --arg i "$BUSYBOX" --arg s "$MESURE" '{apiVersion: "v1", kind: "Pod",
    metadata: {name: $n, namespace: "builds"},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}], runtimeClassName: $rc,
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      containers: [{name: "mesure", image: $i, command: ["sh", "-c", $s],
        securityContext: {allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}},
        resources: {requests: {cpu: "10m", memory: "32Mi"}, limits: {cpu: "500m", memory: "256Mi"}}}]}}' > "$T/$1.json"
}

pod_mesure() { # nom runtimeClass : pod lancé, argument -kernel de son QEMU lu pendant qu'il dort, journal ; code 1 si non terminé
  local p=$1 id k ph
  pod_json "$p" "$2"
  kubectl delete pod -n builds "$p" --ignore-not-found --wait=true >/dev/null
  kubectl create -f "$T/$p.json" >/dev/null
  if ! kubectl wait -n builds "pod/$p" --for=condition=Ready --timeout=240s >/dev/null 2>&1; then
    ph=$(kubectl get pod -n builds "$p" -o json | jq -r '"phase \(.status.phase // "-") ; conteneur \((.status.containerStatuses[0].state // {}) | to_entries | map("\(.key) \(.value.reason // "-")") | join(", "))"')
    echo "KO   pod $p ($2) non prêt en 240 s : $ph"
    kubectl delete pod -n builds "$p" --ignore-not-found --wait=false >/dev/null
    return 1
  fi
  id=$(sur sc-build "sudo $D_CRICTL pods --name $p -q" | head -1)
  k=$(sur sc-build 'pgrep -a qemu-system' | grep -F -- "${id:-sans-id}" | tr ' ' '\n' | grep -A1 -x -m1 -- -kernel | tail -1)
  echo "### $p (runtimeClassName $2) : nœud $(kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}') ; QEMU du bac à sable ${id:0:12} : $(sur sc-build 'pgrep -a qemu-system' | grep -cF -- "${id:-sans-id}") processus ; -kernel ${k:-non trouvé}"
  [ -n "$k" ] || sur sc-build 'pgrep -a qemu-system' | while read -r l; do echo "$l" | tr ' ' '\n' | grep -A1 -x -m1 -- -kernel | tail -1; done \
    | sort | uniq -c | sed 's/^/     -kernel de tous les QEMU de sc-build : /'
  kubectl wait -n builds "pod/$p" --for=jsonpath='{.status.phase}'=Succeeded --timeout=120s >/dev/null \
    || { echo "KO   pod $p non terminé"; return 1; }
  kubectl logs -n builds "$p" | sed 's/^/     /'
}

loki_compte() { # pod : nombre de lignes de journal du pod dans Loki sur une heure (requête de Grafana, compte auditeur)
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "sum(count_over_time({espace=\"builds\", pod=\"$1\"}[1h]))" --arg t "$t" \
    '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

etape_avant() {
  echo "## noyau de l'hôte sc-build : non lu (aucun ssh avant la pose)"
  echo "## section kata de containerd (crictl info) : lue à la pose"
  echo "## pod 1 sous kata"
  pod_mesure j4-1-kata-avant kata || return 1
  echo "## RuntimeClass kata-essai"
  kubectl apply --server-side -f "$here/essai/runtimeclass-essai.yaml" >/dev/null
  kubectl get runtimeclass kata-essai -o json | jq -c '{handler, overhead, scheduling}'
  echo "## pod d'essai sous kata-essai, dry-run serveur"
  pod_json j4-3-kata-essai kata-essai
  if kubectl create --dry-run=server -f "$T/j4-3-kata-essai.json" > "$T/dry.out" 2>&1; then echo "OK   admis : $(head -1 "$T/dry.out")"
  else echo "KO   refusé : $(head -3 "$T/dry.out" | paste -sd' ')"; kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null; echo "RuntimeClass kata-essai supprimée"; return 1; fi
}

etape_pose() {
  local l c
  echo "## section kata avant la pose"
  runtime kata | tee "$T/kata-avant.json"
  [ -s "$T/kata-avant.json" ] || { echo "KO   runtime kata absent de crictl info"; return 1; }
  echo "## /opt/kata conforme au manifeste avant la pose : $(conforme_vm && echo oui || echo NON)"
  echo "## rattrapage"
  suspendre 1 || { echo "KO   suspension refusée : rien n'est copié"; return 1; }
  echo oui > "$T/pose-commencee"
  echo "## archive : $(echo "$ARCHIVE_SHA  $ARCHIVE" | sha256sum -c --quiet && echo "sha256 $ARCHIVE_SHA revérifié" || echo KO)"
  echo "$ARCHIVE_SHA  $ARCHIVE" | sha256sum -c --quiet || return 1
  mkdir -p "$T/charge" "$T/essai"
  zstd -dc "$ARCHIVE" | tar -x -C "$T/charge" "./opt/kata/share/kata-containers/$NOYAU" "./$CONF_ARCHIVE"
  echo "$CONF_SHA  $T/charge/$CONF_ARCHIVE" | sha256sum -c --quiet && echo "OK   configuration de l'archive = celle du manifeste (sha256 ${CONF_SHA:0:12}…)" || return 1
  cp "$T/charge/opt/kata/share/kata-containers/$NOYAU" "$T/essai/$NOYAU" || return 1
  c=$(grep -c '^kernel = ' "$T/charge/$CONF_ARCHIVE")
  [ "$c" = 1 ] || { echo "KO   $c lignes kernel dans la configuration"; return 1; }
  sed "s#^kernel = .*#kernel = \"/var/lib/kata-essai/$NOYAU\"#" "$T/charge/$CONF_ARCHIVE" > "$T/essai/configuration-essai.toml"
  echo "diff de la configuration d'essai :"; diff "$T/charge/$CONF_ARCHIVE" "$T/essai/configuration-essai.toml" | sed 's/^/  /'
  (cd "$T/essai" && sha256sum "$NOYAU" configuration-essai.toml) > "$T/essai.sha256"
  sed 's/^/  sha256 /' "$T/essai.sha256"
  echo "## sc-build : place libre sous /var/lib : $(sur sc-build 'df -B1M --output=avail /var/lib | tail -1' | tr -d ' ') Mo"
  [ "$(sur sc-build 'df -B1M --output=avail /var/lib | tail -1' | tr -d ' ')" -gt 1024 ] || { echo "KO   moins de 1024 Mo libres"; return 1; }
  tar -C "$T/essai" -cf - "$NOYAU" configuration-essai.toml \
    | sur sc-build 'sudo install -d -m 0755 /var/lib/kata-essai && sudo tar -C /var/lib/kata-essai --no-same-owner -xf -'
  sur sc-build 'cd /var/lib/kata-essai && sha256sum -c --quiet' < "$T/essai.sha256" && echo "OK   /var/lib/kata-essai de sc-build : 2 fichiers, sha256 conformes" || return 1
  echo "## fichier d'appoint"
  sur sc-build 'sudo tee /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml >/dev/null && sudo chmod 0644 /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml' < "$here/essai/kata-essai.toml"
  sur sc-build 'sudo cat /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml' | cmp -s - "$here/essai/kata-essai.toml" \
    && echo "OK   kata-essai.toml posé, identique au fichier versionné" || return 1
  echo "## redémarrage de $D_AGENT"
  redemarrer_agent oui || return 1
  reprendre
  echo "## sections après la pose"
  echo "kata-essai : $(runtime kata-essai)"
  runtime kata > "$T/kata-apres.json"
  cmp -s "$T/kata-avant.json" "$T/kata-apres.json" && echo "OK   section kata identique avant et après la pose" || { echo "ÉCART section kata changée :"; cat "$T/kata-apres.json"; }
  echo "## /opt/kata conforme au manifeste après la pose : $(conforme_vm && echo oui || echo NON)"
}

etape_mesure() {
  local ko=0 p
  echo "## pod 2 sous kata"
  pod_mesure j4-2-kata kata || ko=1
  echo "## pod 3 sous kata-essai"
  pod_mesure j4-3-kata-essai kata-essai || ko=1
  echo "## Loki (après 30 s)"; sleep 30
  for p in j4-1-kata-avant j4-2-kata j4-3-kata-essai; do echo "lignes de $p dans Loki (1 h) : $(loki_compte "$p")"; done
  return $ko
}

etape_retrait() {
  echo "## rattrapage"
  suspendre 20 || { echo "KO   suspension refusée après 20 essais : retrait à faire (handler kata-essai déclaré, RuntimeClass supprimée)"; kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null; return 1; }
  echo "## fichier d'appoint et dossier d'essai supprimés"
  sur sc-build 'sudo rm -f /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/kata-essai.toml && if [ -d /var/lib/kata-essai ]; then sudo find /var/lib/kata-essai -delete; fi; ls -d /var/lib/kata-essai 2>/dev/null | wc -l; ls /var/lib/rancher/rke2/agent/etc/containerd/config-v3.toml.d/' \
    | paste -sd' ' | sed 's/^/dossier d essai restant (0 attendu) puis fichiers d appoint : /'
  echo "## redémarrage de $D_AGENT"
  redemarrer_agent non || { reprendre; return 1; }
  reprendre
  echo "## RuntimeClass kata-essai"
  kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null
  echo "RuntimeClass kata-essai : $(kubectl get runtimeclass kata-essai -o name 2>/dev/null | wc -l) (0 attendu)"
  echo "## état après le retrait"
  echo "kata-essai dans crictl info : $([ -n "$(runtime kata-essai)" ] && echo présent || echo absent)"
  runtime kata > "$T/kata-retrait.json"
  [ -s "$T/kata-avant.json" ] && { cmp -s "$T/kata-avant.json" "$T/kata-retrait.json" && echo "OK   section kata identique à celle d'avant la pose" || echo "ÉCART section kata différente d'avant la pose"; }
  echo "/opt/kata conforme au manifeste : $(conforme_vm && echo oui || echo NON)"
  for p in j4-1-kata-avant j4-2-kata j4-3-kata-essai; do kubectl delete pod -n builds "$p" --ignore-not-found --wait=false >/dev/null; done
  echo "## pod 4 sous kata"
  pod_mesure j4-4-kata-apres kata
  kubectl delete pod -n builds j4-4-kata-apres --ignore-not-found --wait=false >/dev/null
}

lance() { # étape : journal resultats/j4-<étape>.log ; code de l'étape
  local rc
  chrono "17 J4 $1"
  { echo "# j4-noyau.sh $1, $(date -u +%Y-%m-%dT%H:%M:%SZ)"; ( "etape_$1" ); echo "code $?" > "$T/rc"; } 2>&1 | masque | tee "$R/j4-$1.log"
  rc=$(sed 's/code //' "$T/rc")
  echo "# fin $1 (code $rc), $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j4-$1.log"
  chrono "17 J4 $1 fait" "code $rc"
  return "$rc"
}

echo non > "$T/pose-commencee"
lance avant || exit 1
lance pose; rp=$?
if ! grep -qx oui "$T/pose-commencee"; then
  echo "pose arrêtée avant toute copie : RuntimeClass kata-essai supprimée"
  kubectl delete runtimeclass kata-essai --ignore-not-found >/dev/null
  reprendre
  exit 1
fi
[ "$rp" = 0 ] && lance mesure
lance retrait
