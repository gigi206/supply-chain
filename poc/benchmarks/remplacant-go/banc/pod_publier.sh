#!/usr/bin/env bash
# Pods d'essai de publier-fermeture version 3 (cadrage-publier-fermeture.md). Reprend les fonctions et les droits de pod_closure.sh.
#   --- SUR L'HÔTE ---
#   rendu        deux sorties de closure (saine, avec refus), puis les deux pods
#   politiques   règles Kyverno du dépôt, sur les deux pods et cinq témoins
#   hote         les pods rendus joués par podman, vraie image outils-horodatage (copie locale du 26/11), Zot jetable en TLS avec les
#                droits de stockage/zot.json et le compte poc-fermetures (mot de passe jetable)
#   --- CLUSTER ALLUMÉ, jamais joué ---
#   releve       lecture seule : compte et image de publication, dépôt d'essai, digest prévu absent, bundle de la version 2 dans Zot
#   image_relue  lecture seule : l'image de closure publiée le 23/12, manifeste et couches relus sans compte
#   admission    kubectl create --dry-run=server des deux pods : rien n'est écrit
#   garde        ÉCRIT DANS LE CLUSTER, ACCORD='…' : pod de la garde ; Zot ne doit rien recevoir
#   publier      ÉCRIT DANS ZOT, DÉFINITIVEMENT, ACCORD='…' : après « pod_closure.sh essai », dont le volume est lu
# Usage (racine du worktree) : bash pod_publier.sh <étape>…
etapes=("$@"); set --
. "$(dirname "$0")/pod_closure.sh"
OP=$R/pod-publier; PREVU=sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
OUTILS=sc-stockage.poc.test:5000/plateforme/outils-horodatage@sha256:c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0
COPIE=$HOME/.cache/supply-chain-argo-l3/tache/pod2/image-etape/l; ESSAI=builds/fermetures/essai; Z=192.168.161.13:5000
IMG2=localhost/essai-pod-publier:banc
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; KO=$((KO + 1)); fi; }
ko() { echo "KO   $*"; KO=$((KO + 1)); }
KO=0
# objet de l'accord : pods rendus et joués sur l'hôte le 24/12/2026 (09:19:56Z)
declare -A EMPREINTE=([essai-publier-garde]=07d41d7537f497c840bc0656c932b626435cf72163d796cf190738a2f78a9bea [essai-publier-closure]=7b4f41161dd8da96977b2bb8bb711abaa02b54f1a534e5b4f7182b5eb24edc92)

etape_rendu() {
  rm -r -f -- "${OP:?}"; mkdir -p "$OP"
  . "$BANC/fermetures_essai.sh"; fermetures_essai "$OP/f"
  egal "image de la version en service" "$(grep -oE 'sc-stockage[^ ]*outils-horodatage@sha256:[0-9a-f]{64}' "$H/politique/taches/publier-fermeture.signee.yaml")" "$OUTILS"
  /usr/bin/python3 -I "$BANC/pod_publier.py" "$RG/pod/publier-fermeture.closure.yaml" "$OUTILS" "sc-stockage.poc.test:5000/$ESSAI" "$OP/f/refusee" essai-prefetch-closure-sortie "$OP"
}

etape_politiques() {
  local d=$OP/politiques n c; rm -r -f -- "${d:?}"; mkdir -p "$d"
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$d/ns.yaml"
  cp "$OP"/essai-publier-*.json "$d/"
  local s=$OP/essai-publier-closure.json
  jq '.metadata.name = "temoin-hostpath" | .spec.volumes += [{"name": "h", "hostPath": {"path": "/"}}]' "$s" > "$d/temoin-hostpath.json"
  jq '.metadata.name = "temoin-privilegie" | .spec.containers[0].securityContext.privileged = true' "$s" > "$d/temoin-privilegie.json"
  jq '.metadata.name = "temoin-zone" | del(.spec.nodeSelector)' "$s" > "$d/temoin-zone.json"
  jq '.metadata.name = "temoin-sans-digest" | .spec.containers[0].image |= sub("@.*"; ":banc")' "$s" > "$d/temoin-sans-digest.json"
  jq '.metadata.name = "temoin-sans-limites" | del(.spec.containers[0].resources)' "$s" > "$d/temoin-sans-limites.json"
  for n in essai-publier-garde essai-publier-closure temoin-hostpath temoin-privilegie temoin-zone temoin-sans-digest temoin-sans-limites; do
    c=0; mise exec -- kyverno apply "$H/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml" --resource "$d/$n.json" \
      --resource "$d/ns.yaml" -n builds --detailed-results > "$d/$n.txt" 2>&1 || c=$?
    egal "$n" "$([ "$c" = 0 ] && echo admis || echo refusé)" "$(case $n in temoin-*) echo refusé ;; *) echo admis ;; esac)"
    echo "     $(grep -E '^pass:' "$d/$n.txt" || tail -1 "$d/$n.txt")"
  done
}

joue() { # <pod> <dossier> [montage de sortie] : placer puis pas, lus dans le pod rendu, avec ses limites et son utilisateur
  mkdir -p "$2"/{scripts,resultats,layout,sortie}
  /usr/bin/python3 -I - "$OP/$1.json" "$2" "${3:-$2/sortie}" "$T2/ac" "$T2/zot-compte" "$IMG2" <<'P'
import json, subprocess, sys
pod, d, sortie, ac, compte, image = sys.argv[1:]
s = json.load(open(pod))["spec"]
hote = {"ca-poc": ac, "zot": compte, "layout": d + "/layout", "sortie": sortie, "resultats": d + "/resultats", "scripts": d + "/scripts"}
for c in s["initContainers"] + s["containers"]:
    u = c["securityContext"]; assert u["capabilities"]["drop"] == ["ALL"] and u["allowPrivilegeEscalation"] is False
    i = s["securityContext"]["runAsUser"]
    r = ["podman", "run", "--rm", "--network=host", "--add-host=sc-stockage.poc.test:127.0.0.1", "--cpus=1", "--memory=512m", "--memory-swap=512m", "--cap-drop=ALL",
         "--security-opt=no-new-privileges", f"--userns=keep-id:uid={i},gid={i}", f"--user={i}"]
    for e in c.get("env", []): r += ["-e", f"{e['name']}={e['value']}"]
    for m in c["volumeMounts"]: r += ["-v", f"{hote[m['name']]}:{m['mountPath']}:{'ro' if m.get('readOnly') else 'rw'}"]
    k = subprocess.run(r + ["--entrypoint", c["command"][0], image] + c["command"][1:], stdout=sys.stdout, stderr=subprocess.STDOUT).returncode
    if k: sys.exit(k)
P
}

etape_hote() {
  local c mdp n0 n1 u x zot; zot=$(mise which zot)
  [ "$(ss -ltn | grep -cE '127.0.0.1:5000 |\*:5000 ')" = 0 ] || { echo "KO   port 5000 occupé" >&2; exit 1; }
  T2=$(mktemp -d "$R/pod-publier-hote.XXXXXX"); PZ=
  trap '[ -z "$PZ" ] || kill "$PZ" 2>/dev/null; podman rmi -f "$IMG2" > /dev/null 2>&1; chmod -R u+w "${T2:?}"; rm -r -f --one-file-system -- "${T2:?}"' EXIT
  mkdir "$T2"/{ac,pki,depot,zot-compte}
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=ac jetable" -keyout "$T2/pki/ac.key" -out "$T2/ac/ca.crt" 2> /dev/null
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=sc-stockage.poc.test" -keyout "$T2/pki/srv.key" -out "$T2/pki/srv.csr" 2> /dev/null
  openssl x509 -req -in "$T2/pki/srv.csr" -CA "$T2/ac/ca.crt" -CAkey "$T2/pki/ac.key" -days 2 -extfile <(echo subjectAltName=DNS:sc-stockage.poc.test) -out "$T2/pki/srv.crt" 2> /dev/null
  mdp=$(openssl rand -hex 16)
  MDP=$mdp SEL=$(openssl rand -hex 11) perl -e 'print "poc-fermetures:", crypt($ENV{MDP}, "\$2b\$05\$$ENV{SEL}"), "\n"' > "$T2/htpasswd"
  printf '{"auths":{"sc-stockage.poc.test:5000":{"auth":"%s"}}}\n' "$(printf 'poc-fermetures:%s' "$mdp" | base64 -w0)" > "$T2/zot-compte/config.json"; chmod 644 "$T2/zot-compte/config.json"
  jq --arg d "$T2" '.http.address = "127.0.0.1" | .http.tls = {cert: ($d + "/pki/srv.crt"), key: ($d + "/pki/srv.key")} | .http.auth.htpasswd.path = ($d + "/htpasswd")
    | .storage.rootDirectory = ($d + "/depot") | .log = {level: "info"}' "$H/stockage/zot.json" > "$T2/zot.json"
  "$zot" serve "$T2/zot.json" > "$T2/zot.log" 2>&1 & PZ=$!
  x="curl -s --noproxy * --cacert $T2/ac/ca.crt --resolve sc-stockage.poc.test:5000:127.0.0.1"; set -f
  for _ in {1..50}; do $x -f -o /dev/null https://sc-stockage.poc.test:5000/v2/ && break; sleep 0.2; done
  podman pull -q "oci:$COPIE:i" > "$T2/id"; podman tag "$(cat "$T2/id")" "$IMG2"
  egal "image jouée" "$(podman image inspect --format '{{.Digest}}' "$IMG2")" "${OUTILS#*@}"
  req() { grep -c '"HTTP API"' "$T2/zot.log" || true; }
  echo "== PG-4 garde"; n0=$(req)
  c=0; joue essai-publier-garde "$T2/garde" > "$T2/garde.txt" 2>&1 || c=$?; sleep 0.5; n1=$(req); sed 's/^/     /' "$T2/garde.txt" | cut -c1-260
  egal "code" "$c" 1; egal "raison de la garde" "$(grep -c '^closure.json : refus ou fichier illisible, fermeture non publiée$' "$T2/garde.txt")" 1
  egal "requêtes reçues par Zot" "$((n1 - n0))" 0; egal "résultats écrits" "$(ls "$T2/garde/resultats" | wc -l)" 0
  echo "== PG-4 publier"
  mkdir "$T2/pvc"; cp -r "$OP/f/saine" "$T2/pvc/fermeture"
  c=0; joue essai-publier-closure "$T2/publier" "$T2/pvc" > "$T2/publier.txt" 2>&1 || c=$?; sleep 0.5; sed 's/^/     /' "$T2/publier.txt" | cut -c1-260
  egal "code" "$c" 0; egal "digest" "$(cat "$T2/publier/resultats/IMAGE_DIGEST")" "$PREVU"
  egal "témoin du compteur : requêtes reçues par Zot" "$([ "$(req)" -gt "$n1" ] && echo oui || echo non)" oui
  egal "relu en lecture anonyme" "sha256:$($x "https://sc-stockage.poc.test:5000/v2/$ESSAI/manifests/$PREVU" | sha256sum | cut -c1-64)" "$PREVU"
  echo "== PG-3 fichier illisible par l'utilisateur 65532"
  mkdir "$T2/illisible"; cp -r "$OP/f/saine" "$T2/illisible/fermeture"; chmod 000 "$T2/illisible/fermeture/closure.json"
  c=0; joue essai-publier-closure "$T2/ill" "$T2/illisible" > "$T2/ill.txt" 2>&1 || c=$?
  egal "code et raison" "$c $(grep -c '^closure.json : refus ou fichier illisible' "$T2/ill.txt")" "1 1"
  echo "== PG-5 droits du compte poc-fermetures"
  put() { $x -o /dev/null -w '%{http_code}' -u "poc-fermetures:$mdp" -X PUT -H 'Content-Type: application/vnd.oci.image.manifest.v1+json' --data-binary "@$T2/m.json" "https://sc-stockage.poc.test:5000/v2/$1/manifests/$2"; }
  $x "https://sc-stockage.poc.test:5000/v2/$ESSAI/manifests/$PREVU" > "$T2/m.json"
  egal "même manifeste par digest (témoin)" "$(put "$ESSAI" "$PREVU")" 201
  egal "tag" "$(put "$ESSAI" essai)" 403
  egal "hors de builds/fermetures/" "$(put builds/images/essai "$PREVU")" 403
  egal "sans compte" "$($x -o /dev/null -w '%{http_code}' -X PUT -H 'Content-Type: application/vnd.oci.image.manifest.v1+json' --data-binary "@$T2/m.json" "https://sc-stockage.poc.test:5000/v2/$ESSAI/manifests/$PREVU")" 401
  set +f
}

lit() { curl -s --noproxy '*' --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$Z/v2/$1"; }
code_http() { curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$Z/v2/$1"; }

etape_releve() {
  echo "secret zot-fermetures (noms de clés seulement) : $(k get secret -n builds zot-fermetures -o json | jq -c '[.type, (.data | keys)]')"
  egal "image outils-horodatage dans Zot" "$(code_http "plateforme/outils-horodatage/manifests/${OUTILS#*@}")" 200
  egal "digest prévu, pas encore écrit" "$(code_http "$ESSAI/manifests/$PREVU")" 404
  echo "tags du dépôt d'essai : $(lit "$ESSAI/tags/list" | jq -c '.tags // .errors[0].code')"
  echo "bundles : prefetch-gomod en service $(code_http tekton/tasks/prefetch-gomod/manifests/sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f) ; publier-fermeture en service $(code_http tekton/tasks/publier-fermeture/manifests/sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135) ; version 2 $(code_http tekton/tasks/publier-fermeture/manifests/sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e)"
  echo "politiques qui sélectionnent les pods : $(selection "$(jq .metadata.labels "$OP/essai-publier-closure.json")")"
  echo "pods d'essai présents : $(k get pod -n builds -o name | grep -c essai-publier || true)"
}

etape_image_relue() {
  local b; lit "$DEPOT_IMAGE/manifests/$DIGEST" > "$OP/image.json"; egal "manifeste de l'image de closure" "sha256:$(sha256sum < "$OP/image.json" | cut -c1-64)" "$DIGEST"
  for b in $(jq -r '.config.digest, .layers[].digest' "$OP/image.json"); do egal "blob ${b:7:12}" "sha256:$(lit "$DEPOT_IMAGE/blobs/$b" | sha256sum | cut -c1-64)" "$b"; done
}

etape_admission() {
  local n c
  for n in essai-publier-garde essai-publier-closure; do
    c=0; k create --dry-run=server -f "$OP/$n.json" -o json > "$OP/$n.dry.json" 2> "$OP/$n.dry.err" || c=$?
    egal "$n, --dry-run=server" "$c" 0; sed 's/^/     /' "$OP/$n.dry.err"
  done
}

lance() { # <pod> <phase attendue> : crée, attend, garde journaux et flux, supprime
  local ip="" ph="" x t0
  egal "pod $1, empreinte de l'accord" "$(sha256sum < "$OP/$1.json" | cut -c1-64)" "${EMPREINTE[$1]}"; [ "$KO" = 0 ] || exit 1
  [ -s "$OP/$1.dry.json" ] || { echo "KO   admission non jouée" >&2; exit 1; }
  ! k get -n builds "pod/$1" > /dev/null 2>&1 || { echo "KO   $1 existe déjà" >&2; exit 1; }
  t0=$(date -u +%Y-%m-%dT%H:%M:%SZ); k create -f "$OP/$1.json"
  set +e +o pipefail
  for _ in $(seq 465); do
    x=$(k get pod -n builds "$1" -o jsonpath='{.status.podIP}'); [ -z "$x" ] || ip=$x
    ph=$(k get pod -n builds "$1" -o jsonpath='{.status.phase}'); case $ph in Succeeded|Failed) break ;; esac; sleep 2
  done
  k get pod -n builds "$1" -o json > "$OP/$1.fin.json"
  for x in placer step-publier; do echo "## $x"; k logs -n builds "$1" -c "$x" > "$OP/$1.$x.log" 2>&1; sed 's/^/  | /' "$OP/$1.$x.log"; done
  echo "## flux Hubble émis par ${ip:--}"
  [ -z "$ip" ] || k -n kube-system exec "$(agent "$(jq -r .spec.nodeName "$OP/$1.fin.json")")" -c cilium-agent -- hubble observe --since "$t0" --from-ip "$ip" -o json 2>/dev/null \
    | jq -r '.flow | "\(.verdict) \(.IP.destination // "-"):\((.l4.TCP.destination_port // .l4.UDP.destination_port // "-") | tostring) \(.drop_reason_desc // "")"' | sort | uniq -c | sort -rn | tee "$OP/$1.flux"
  k delete pod -n builds "$1" --wait=true --timeout=60s
  set -e -o pipefail
  egal "phase de $1" "$ph" "$2"
}

etape_garde() {
  accord; lance essai-publier-garde Failed
  egal "raison de la garde" "$(grep -c '^closure.json : refus ou fichier illisible, fermeture non publiée$' "$OP/essai-publier-garde.step-publier.log")" 1
  egal "code du script" "$(sed -n 's/^après : code du script //p' "$OP/essai-publier-garde.step-publier.log")" 1
  egal "flux vers Zot" "$(grep -c '192.168.161.13:5000' "$OP/essai-publier-garde.flux" || true)" 0
}

etape_publier() {
  accord; egal "digest prévu, pas encore écrit" "$(code_http "$ESSAI/manifests/$PREVU")" 404; [ "$KO" = 0 ] || exit 1
  local avant b; avant=$(lit "$ESSAI/tags/list" | jq -c '.tags // []')
  lance essai-publier-closure Succeeded
  egal "digest rendu par la tâche" "$(sed -n 's/^après : résultat IMAGE_DIGEST : //p' "$OP/essai-publier-closure.step-publier.log")" "$PREVU"
  lit "$ESSAI/manifests/$PREVU" > "$OP/manifeste.json"; egal "relu dans Zot" "sha256:$(sha256sum < "$OP/manifeste.json" | cut -c1-64)" "$PREVU"
  for b in $(jq -r '.layers[].digest' "$OP/manifeste.json"); do egal "couche ${b:7:12}" "sha256:$(lit "$ESSAI/blobs/$b" | sha256sum | cut -c1-64)" "$b"; done
  egal "tags du dépôt inchangés" "$(lit "$ESSAI/tags/list" | jq -c '.tags // []')" "$avant"
}

for e in "${etapes[@]}"; do echo "## $e, début $(date -u +%FT%TZ)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ)"; done
echo "## bilan : $KO écart(s)"; [ "$KO" = 0 ]
