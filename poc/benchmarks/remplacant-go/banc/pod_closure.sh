#!/usr/bin/env bash
# Pod d'essai de prefetch-gomod par closure (cadrage-pod-closure.md), avant toute signature.
#   rendu        pod.json, pvc.json et script, dans ~/.cache/supply-chain-argo-l3/remplacant-go/pod (rien d'autre)
#   politiques   Kyverno hors cluster : politiques du dépôt (08, 08c) sur le pod rendu et sur cinq témoins à refuser
#   hote         le pod rendu, joué par podman : mêmes commandes, env, montages, limites (512 Mio, 1 CPU, sans swap) ; forge imitée en
#                https (miroir du 26/11/2026, AC jetable) ; deux passages, l'hôte, et les témoins de refus
#   aval         l'assemblage de preparer-deb (06), script inchangé, sans réseau, sur la fermeture du dernier passage et sur celle
#                de Hermeto (faite sur l'hôte, brique 03 ; publiée puis relue de Zot par construction.sh, 01/12/2026) ; deps/ comparé à celui de Hermeto et à celui de fermer.py
#   publier_sec  moitié de publier qui n'écrit rien : archive extraite, digest résolu, présence du compte et de l'autorité
#   --- CLUSTER ALLUMÉ (toutes ces étapes ont été jouées le 23/12/2026) ---
#   releve       lecture seule : état en service face au dépôt
#   releve_zot   lecture seule : droits de Zot en service, politiques réseau du cluster, étiquettes du vrai pod, horodatage
#   admission    kubectl create --dry-run=server des deux objets : rien n'est écrit
#   publier      ÉCRIT DANS ZOT (définitif), ACCORD='…' : l'image, par digest
#   essai        ÉCRIT DANS LE CLUSTER, ACCORD='…' : PVC et pod, journaux et flux, puis suppression du pod
#   nettoyer     ACCORD='…' : supprime le PVC
#   audit        lecture seule : l'image dans l'audit de Zot, par Loki
# Dossier : ~/.cache/…/remplacant-go/pod garde l'essai du 23/12/2026 (image 92150d07), lu par signature_tache.sh ; l'image 6f9359b1 a
# pod-da50a7cc par défaut. Un nouvel essai se joue avec DOSSIER_POD=<autre dossier>.
# Usage (racine du worktree) : bash pod_closure.sh <étape>…
set -euo pipefail
export LC_ALL=C
W=$(pwd); RG=$W/poc/benchmarks/remplacant-go; BANC=$RG/banc; H=$W/poc/bricks/08-trust-plane; B=$W/poc/bricks
R=$HOME/.cache/supply-chain-argo-l3/remplacant-go; O=${DOSSIER_POD:-$R/pod-da50a7cc}; T=$R/image-prefetch-da50a7cc; P=$HOME/.cache/supply-chain-poc/08/pki
SECRET=$HOME/.cache/supply-chain-poc/08/secrets/zot-poc-ecriture.password
MIROIR=$HOME/.cache/supply-chain-argo-l3/tache/forgejo/sample-app.git
GO5=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.5.linux-amd64
DIGEST=sha256:6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265   # cadrage-image-prefetch.md, ID-3 ; 92150d07… avant
DEPOT_IMAGE=plateforme/outils-prefetch-closure
IMAGE=sc-stockage.poc.test:5000/$DEPOT_IMAGE@$DIGEST
LOCALE=localhost/essai-pod-closure:banc
DEPOT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f                     # celui de prefetch.sh (TETE_J2) et du pod du 26/11
PAQUETS='[{"type": "gomod"}, {"type": "npm", "path": "web"}]'          # s4b.sh
export KUBECONFIG=${KUBECONFIG:-$HOME/.kube/supply-chain-poc.yaml}
k() { kubectl --request-timeout=20s "$@"; }
ok() { echo "OK   $*"; }
ko() { echo "KO   $*"; }
egal() { [ "$2" = "$3" ] && ok "$1 : $2" || ko "$1 : $2 (attendu : $3)"; }
accord() { [ -n "${ACCORD:-}" ] || { echo "KO   ACCORD absent : cette étape écrit" >&2; exit 2; }; echo "accord du propriétaire : $ACCORD"; }

etape_rendu() { mkdir -p "$O"; /usr/bin/python3 -I "$BANC/pod_closure.py" "$RG/pod/prefetch-gomod.closure.yaml" "$IMAGE" "$DEPOT" "$COMMIT" "$PAQUETS" "$O"; }

etape_politiques() {
  local d=$O/politiques n f c
  rm -r -f -- "${d:?}"; mkdir -p "$d"
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$d/ns.yaml"
  cp "$O/pod.json" "$d/pod.json"
  jq '.metadata.name = "temoin-hostpath" | .spec.volumes += [{"name": "h", "hostPath": {"path": "/"}}]' "$O/pod.json" > "$d/temoin-hostpath.json"
  jq '.metadata.name = "temoin-privilegie" | .spec.containers[0].securityContext.privileged = true' "$O/pod.json" > "$d/temoin-privilegie.json"
  jq '.metadata.name = "temoin-zone" | del(.spec.nodeSelector)' "$O/pod.json" > "$d/temoin-zone.json"
  jq '.metadata.name = "temoin-sans-digest" | .spec.containers[0].image |= sub("@.*"; ":banc")' "$O/pod.json" > "$d/temoin-sans-digest.json"
  jq '.metadata.name = "temoin-sans-limites" | del(.spec.containers[0].resources)' "$O/pod.json" > "$d/temoin-sans-limites.json"
  for n in pod temoin-hostpath temoin-privilegie temoin-zone temoin-sans-digest temoin-sans-limites; do
    c=0; mise exec -- kyverno apply "$H/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml" --resource "$d/$n.json" \
      --resource "$d/ns.yaml" -n builds --detailed-results > "$d/$n.txt" 2>&1 || c=$?
    echo "$n : code $c ; $(grep -E '^pass:' "$d/$n.txt" || tail -1 "$d/$n.txt")"
    grep -E 'test 4|zone build|durcissement :' "$d/$n.txt" | sed 's/^/     /' | sort -u | cut -c1-200 || true
  done
}

forge() { # dossier : AC jetable, miroir servi en https sur 127.0.0.1:3000 sous le nom de la forge
  local d=$1
  mkdir -p "$d/www/workspace" "$d/pki" "$d/autre"
  cp -r "$MIROIR" "$d/www/workspace/sample-app.git"; git -C "$d/www/workspace/sample-app.git" update-server-info
  cp -r "$d/www/workspace/sample-app.git" "$d/www/workspace/Autre Nom.git"
  for a in pki autre; do
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj "/CN=ac jetable $a" -keyout "$d/$a/ac.key" -out "$d/$a/ca.crt" 2> /dev/null
  done
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj "/CN=sc-stockage.poc.test" -keyout "$d/pki/srv.key" -out "$d/pki/srv.csr" 2> /dev/null
  openssl x509 -req -in "$d/pki/srv.csr" -CA "$d/pki/ca.crt" -CAkey "$d/pki/ac.key" -days 2 -extfile <(echo subjectAltName=DNS:sc-stockage.poc.test) -out "$d/pki/srv.crt" 2> /dev/null
  cat > "$d/forge.py" <<'FIN'
import functools, http.server, ssl, sys
d = sys.argv[1]
s = http.server.ThreadingHTTPServer(("127.0.0.1", 3000), functools.partial(http.server.SimpleHTTPRequestHandler, directory=d + "/www"))
c = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); c.load_cert_chain(d + "/pki/srv.crt", d + "/pki/srv.key")
s.socket = c.wrap_socket(s.socket, server_side=True)
s.serve_forever()
FIN
  /usr/bin/python3 -I "$d/forge.py" "$d" 2> "$d/forge.log" & FORGE=$!
  for _ in $(seq 50); do curl -sf --noproxy '*' --cacert "$d/pki/ca.crt" --resolve sc-stockage.poc.test:3000:127.0.0.1 "$DEPOT/HEAD" > /dev/null && return; sleep 0.1; done
  echo "KO   forge imitée muette" >&2; exit 1
}

passage() { # nom ac [VAR=valeur…] : conteneur placer, puis conteneur de l'étape, lus dans pod.json ; journal dans $E/<nom>.txt
  local n=$1 ac=$2 d=$E/$1 c=0; shift 2
  mkdir -p "$d/scripts" "$d/tmp" "$d/resultats" "$d/sortie"
  [ "$n" != rempli ] || mkdir "$d/sortie/fermeture"
  /usr/bin/python3 -I - "$O/pod.json" "$d" "$ac" "$LOCALE" "$@" > "$d/cmd.json" <<'FIN'
import json, sys
pod, d, ac, image, *var = sys.argv[1:]
s = json.load(open(pod))["spec"]; sc0 = s["securityContext"]; surcharge = dict(v.split("=", 1) for v in var)
hote = {"ca-poc": ac, "tmp": d + "/tmp", "sortie": d + "/sortie", "resultats": d + "/resultats", "scripts": d + "/scripts"}
def cmd(c):
    u = c["securityContext"]; l = c["resources"]["limits"]
    assert l == {"cpu": "1", "memory": "512Mi"} and u["capabilities"]["drop"] == ["ALL"] and u["allowPrivilegeEscalation"] is False
    r = ["podman", "run", "--rm", "--network=host", "--add-host=sc-stockage.poc.test:127.0.0.1", "--cpus=1", "--memory=512m", "--memory-swap=512m", "--cap-drop=ALL",
         "--security-opt=no-new-privileges", f"--userns=keep-id:uid={u['runAsUser']},gid={u['runAsUser']}", f"--user={u['runAsUser']}"]
    for e in c.get("env", []):
        r += ["-e", f"{e['name']}={surcharge.get(e['name'], e['value'])}"]
    for m in c["volumeMounts"]:
        r += ["-v", f"{hote[m['name']]}:{m['mountPath']}:{'ro' if m.get('readOnly') else 'rw'}"]
    return r + ["--entrypoint", c["command"][0], image] + c["command"][1:]
json.dump([cmd(s["initContainers"][0]), cmd(s["containers"][0])], sys.stdout)
FIN
  /usr/bin/python3 -I - "$d/cmd.json" > "$d.txt" 2>&1 <<'FIN' || c=$?
import json, subprocess, sys
for c in json.load(open(sys.argv[1])):
    r = subprocess.run(c, stdout=sys.stdout, stderr=subprocess.STDOUT).returncode
    if r: sys.exit(r)
FIN
  echo "code $c" >> "$d.txt"
}

etape_hote() {
  local n f ac autre a b
  E=$O/hote-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$E/forge"
  podman load -q -i "$T/outils-a.tar" > "$E/load"; podman tag "$(sed 's/^Loaded image: //' "$E/load")" "$LOCALE"
  egal "digest de l'image chargée" "$(podman image inspect --format '{{.Digest}}' "$LOCALE")" "$DIGEST"
  forge "$E/forge"; trap 'kill "$FORGE" 2>/dev/null || true' EXIT
  mkdir "$E/ac" "$E/ac-autre"; cp "$E/forge/pki/ca.crt" "$E/ac/"; cp "$E/forge/autre/ca.crt" "$E/ac-autre/"; ac=$E/ac autre=$E/ac-autre
  # deux par deux : chaque conteneur a 1 CPU et 512 Mio
  passage un "$ac" & a=$!; passage deux "$ac" & b=$!; wait "$a" || true; wait "$b" || true
  passage commit-forme "$ac" COMMIT=6391fd4 &
  passage commit-absent "$ac" COMMIT=0000000000000000000000000000000000000001 &
  passage hors-forge "$ac" DEPOT=https://github.com/workspace/sample-app.git &
  passage nom "$ac" "DEPOT=https://sc-stockage.poc.test:3000/workspace/Autre Nom.git" &
  passage type "$ac" 'PAQUETS=[{"type": "pip"}]' &
  passage rempli "$ac" &
  passage autorite "$autre" &
  for f in $(jobs -p); do [ "$f" = "$FORGE" ] || wait "$f" || true; done
  # le même appel sur l'hôte, avec les outils de l'image : dossier des sources de même nom, même date
  . "$T/chemins.env"
  mkdir "$E/hote-src"; git clone -q "$MIROIR" "$E/hote-src/sample-app"; git -C "$E/hote-src/sample-app" checkout -q --detach "$COMMIT"
  env -u GOROOT CLOSURE_GIT="$gi/bin/git" CLOSURE_NPM_CLI="$no/lib/node_modules/npm/bin/npm-cli.js" SOURCE_DATE_EPOCH="$(git -C "$E/hote-src/sample-app" log -1 --format=%ct)" \
    PATH="$GO5/bin:$no/bin:/usr/bin:/bin" "$R/en-vigueur/closure-da50a7cc" fetch "$E/hote-src/sample-app" "$E/hote" "$PAQUETS" > "$E/hote.txt" 2>&1
  for n in un deux; do echo "== passage $n"; sed 's/^/     /' "$E/$n.txt"; done
  diff -r "$E/un/sortie/fermeture" "$E/deux/sortie/fermeture" > /dev/null && ok "PC-3 deux passages égaux, à l'octet" || ko "PC-3 deux passages différents"
  diff -r "$E/un/sortie/fermeture" "$E/hote" > /dev/null && ok "PC-3 passage et hôte égaux, à l'octet" || { ko "PC-3 passage et hôte différents"; diff -rq "$E/un/sortie/fermeture" "$E/hote" || true; }
  echo "racine : $(jq -c '[.metadata.component.name]' "$E/hote/bom.json") ; SPDX $(jq -r '.name' "$E/hote/bom.spdx.json") ; date $(jq -r '.creationInfo.created' "$E/hote/bom.spdx.json")"
  echo "== témoins de refus (code différent de 0 attendu)"
  for n in commit-forme commit-absent hors-forge nom type rempli autorite; do
    echo "$n : $(tail -1 "$E/$n.txt") ; $(grep -vE '^(bilan|code|[0-9a-f]{64} )' "$E/$n.txt" | tail -1 | cut -c1-200) ; résultats $(ls "$E/$n/resultats" | wc -l) ; fermeture $(find "$E/$n/sortie/fermeture" -type f 2>/dev/null | wc -l) fichiers"
  done
  kill "$FORGE"; trap - EXIT
  echo "dossier : ${E/#$HOME/\~}"
}

etape_aval() {
  local e n d f=$HOME/.cache/supply-chain-poc/08/travail/construction/relu-fermeture
  e=$(ls -d "$O"/hote-* | tail -1); d=$e/aval; mkdir "$d"
  echo "== deps/ de closure face à fermer.py, même demande (passage s4b)"
  diff -rq "$HOME/.cache/supply-chain-argo-l3/tache/passage-s4b-1/v/sortie/fermeture/deps" "$e/un/sortie/fermeture/deps" | sed "s#$HOME#~#g; s/^/     /" || true
  echo "== deps/ de closure face à celle de Hermeto (brique 03, relue de Zot le 01/12)"
  diff -rq "$f/deps" "$e/un/sortie/fermeture/deps" | sed "s#$HOME#~#g; s/^/     /" || true
  /usr/bin/python3 -I - "$B/06-deb-sbuild/deb/preparer-deb.yaml" "$d/assemblage" <<'FIN'
import sys, yaml
t = open(sys.argv[1], encoding="utf-8").read()
for x in ("@PREFETCH@", "@OUTILS@"): t = t.replace(x, "sans-objet")
s, = [p["script"] for p in yaml.safe_load(t)["spec"]["steps"] if p["name"] == "assemblage"]
s = s.replace("$(workspaces.sortie.path)", "/workspace/sortie")
assert not any(x in s for x in ("$(params.", "$(results.", "$(workspaces."))
open(sys.argv[2], "w", encoding="utf-8").write(s)
FIN
  chmod 555 "$d/assemblage"
  for n in closure hermeto ziphash; do   # ziphash : fermeture de closure, plus le seul .ziphash de Hermeto
    mkdir -p "$d/$n/entrees/src" "$d/$n-tmp"
    git --git-dir="$MIROIR" archive "$COMMIT" | tar -x -C "$d/$n/entrees/src"
    [ "$n" = hermeto ] && cp -r "$f" "$d/$n/entrees/sources" || cp -r "$e/un/sortie/fermeture" "$d/$n/entrees/sources"
    [ "$n" != ziphash ] || cp "$f/deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.ziphash" "$d/$n/entrees/sources/deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/"
    mkdir "$d/$n/entrees/packaging"; cp -r "$W/poc/packaging/debian" "$W/poc/packaging/verrou-deb.txt" "$d/$n/entrees/packaging/"
    podman run --rm --network=none --cpus=1 --memory=512m --memory-swap=512m --cap-drop=ALL --security-opt=no-new-privileges --userns=keep-id:uid=65532,gid=65532 \
      --user=65532 -v "$d/$n:/workspace/sortie" -v "$d/$n-tmp:/tmp" -v "$d/assemblage:/assemblage:ro" --entrypoint /assemblage "$LOCALE" > "$d/$n.txt" 2>&1 \
      && echo "code 0" >> "$d/$n.txt" || echo "code $?" >> "$d/$n.txt"
    echo "== assemblage, fermeture de $n"; sed 's/^/     /' "$d/$n.txt"
  done
  diff -r "$d/closure/entrees" "$d/hermeto/entrees" > /dev/null && ok "PC-7 entrées de construction égales, à l'octet : $(find "$d/closure/entrees" -type f | wc -l) fichiers" || ko "PC-7 entrées différentes"
}

agent() { k -n kube-system get pods -l k8s-app=cilium --field-selector "spec.nodeName=$1" -o jsonpath='{.items[0].metadata.name}'; }
selection() { { k get networkpolicy -n builds -o json; k get ciliumnetworkpolicy -n builds -o json; } \
  | jq -r -L "$H" --argjson l "$1" 'include "selecteurs"; .items[] | .kind //= "" | select(selectionne($l)) | nom' | sort | paste -sd' ' -; }

etape_releve() {
  k get nodes -o json | jq -r '.items[] | "\(.metadata.name) zone=\(.metadata.labels.zone // "-") prêt=\(.status.conditions[] | select(.type == "Ready") | .status)"'
  k get ns builds -o json | jq -r '.metadata.labels | to_entries[] | select(.key | startswith("pod-security")) | "\(.key)=\(.value)"'
  k get sa -n builds build -o json | jq -r '"compte build : automount=\(.automountServiceAccountToken | tojson)"'
  cmp -s <(k get cm -n builds ca-poc -o jsonpath='{.data.ca\.crt}') "$P/ca-poc.crt" && ok "ca-poc/ca.crt = pki de l'hôte" || ko "ca-poc/ca.crt différent de la pki de l'hôte"
  local n f
  for n in prefetch-sortie:$H/politique/prefetch-sortie.yaml builds-sans-internet:$B/08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml; do
    f=${n#*:}; cmp -s <(k get ciliumnetworkpolicy -n builds "${n%%:*}" -o json | jq -S .spec) <(k create --dry-run=client -f "$f" -o json | jq -S .spec) \
      && ok "${n%%:*} : déployée comme au dépôt" || ko "${n%%:*} : différente du dépôt"
  done
  echo "politiques qui sélectionnent le pod : $(selection "$(jq .metadata.labels "$O/pod.json")")"
  k get validatingpolicies.policies.kyverno.io -o json | jq -r '.items[] | "\(.metadata.name) \(.spec.validationActions | join(","))"'
  k get cm -n tekton-pipelines config-defaults -o json | jq -r '.data["default-container-resource-requirements"] // "ressources par défaut absentes"'
  # politiques Kyverno en service face au dépôt : kubectl diff simule l'application côté serveur, sans rien écrire
  for f in "$H/politique/admission.yaml" "$B/08c-durcissement/politiques/kyverno/durcissement.yaml"; do
    k diff -f "$f" > "$O/diff.txt" 2> "$O/diff.err" && ok "${f##*/} : déployé comme au dépôt" \
      || { ko "${f##*/} : différent du dépôt, ou illisible"; head -20 "$O/diff.txt" "$O/diff.err" | sed 's/^/     /'; }
  done
  k get imagevalidatingpolicies.policies.kyverno.io -o json | jq -r '.items[] | "signature d\u0027images : \(.metadata.name) \(.spec.validationActions | join(",")) espaces \(.spec.matchConstraints.namespaceSelector // "TOUS" | tojson)"'
  k get resourcequota,limitrange -n builds -o name | sed 's/^/quota ou limite : /'
  k get sc -o json | jq -r '.items[] | "classe de stockage \(.metadata.name) défaut=\(.metadata.annotations["storageclass.kubernetes.io/is-default-class"] // "non") \(.volumeBindingMode)"'
  k get pods -n builds --no-headers 2>/dev/null | awk '{print $3}' | sort | uniq -c | sed 's/^/pods de builds :/'
  echo "image dans Zot (lecture anonyme) : $(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --cacert "$P/ca-poc.crt" "https://192.168.161.13:5000/v2/$DEPOT_IMAGE/manifests/$DIGEST") ; image en service : $(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --cacert "$P/ca-poc.crt" https://192.168.161.13:5000/v2/plateforme/outils-prefetch/manifests/sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc)"
  curl -sf --noproxy '*' --cacert "$P/ca-poc.crt" "https://192.168.161.13:3000/workspace/sample-app.git/info/refs?service=git-upload-pack" | tr -d '\0' | grep -a refs/heads/ | cut -c5-60 | sed 's/^/forge : /' || ko "forge illisible"
  echo "objets de l'essai : $(k get pod,pvc -n builds -o name | grep -c essai-prefetch-closure || true) présent(s)"
}

etape_releve_zot() { # lecture seule : droits de Zot en service, politiques réseau du cluster, étiquettes du vrai pod, horodatage
  local s=(ssh -i "$HOME/.cache/supply-chain-poc/08/ssh/id_ed25519" -o UserKnownHostsFile="$HOME/.cache/supply-chain-poc/08/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
  "${s[@]}" poc@192.168.161.13 sudo cat /etc/zot/config.json | jq -S '.http.accessControl.repositories' > "$O/zot-acl.json"   # seule cette partie est gardée
  diff "$O/zot-acl.json" <(jq -S '.http.accessControl.repositories' "$H/stockage/zot.json") > /dev/null && ok "droits de Zot : comme au dépôt" || ko "droits de Zot : différents du dépôt"
  echo "règle ** : $(jq -c '."**"' "$O/zot-acl.json") ; règles qui couvrent plateforme/ : $(jq -c '[keys[] | select(startswith("plateforme"))]' "$O/zot-acl.json")"
  "${s[@]}" poc@192.168.161.13 df -h / | tail -1
  k get ciliumclusterwidenetworkpolicies -o json | jq -r '.items[] | "réseau du cluster : \(.metadata.name) pods=\(.spec.endpointSelector // "-" | tojson) nœuds=\(.spec.nodeSelector // "-" | tojson)"'
  echo "étiquettes du dernier vrai pod : $(k get pods -n builds -l tekton.dev/task=prefetch-gomod -o json | jq -c '.items | sort_by(.metadata.creationTimestamp) | last | .metadata.labels')"
  k get jobs -n horodatage -o json | jq -r '.items | sort_by(.metadata.creationTimestamp) | .[-6:][] | "horodatage : \(.metadata.name) \(.metadata.creationTimestamp) réussis=\(.status.succeeded // 0) échecs=\(.status.failed // 0) actifs=\(.status.active // 0)"'
}

etape_admission() {
  local f c n
  for f in pvc pod; do
    c=0; k create --dry-run=server -f "$O/$f.json" -o json > "$O/$f.dry.json" 2> "$O/$f.dry.err" || c=$?
    echo "$f : --dry-run=server, code $c ; $(wc -l < "$O/$f.dry.err") ligne(s) d'avertissement"; sed 's/^/     /' "$O/$f.dry.err"
  done
  echo "champs du pod changés ou ajoutés par le serveur, hors valeurs par défaut connues :"
  diff <(jq -S '.spec' "$O/pod.json") <(jq -S '.spec | del(.dnsPolicy, .enableServiceLinks, .preemptionPolicy, .priority, .schedulerName, .serviceAccount, .terminationGracePeriodSeconds)' "$O/pod.dry.json") | grep '^[<>]' | sort | uniq -c || true
  for n in hostpath privilegie zone sans-digest sans-limites; do
    c=0; k create --dry-run=server -f "$O/politiques/temoin-$n.json" -o json > "$O/temoin.dry" 2>&1 || c=$?
    echo "témoin $n : code $c ; $(grep -vE '^ *$' "$O/temoin.dry" | tr '\n' ' ' | cut -c1-420)"
  done
  echo "objets de l'essai après coup : $(k get pod,pvc -n builds -o name | grep -cE 'essai-prefetch-closure|temoin-' || true)"
}

etape_publier_sec() {
  local l=$O/layout f
  rm -r -f -- "${l:?}"; mkdir -p "$l"; tar -xf "$T/outils-a.tar" -C "$l"
  egal "digest résolu dans l'archive" "$(mise exec -- oras manifest fetch --oci-layout --descriptor "$l@$DIGEST" | jq -r .digest)" "$DIGEST"
  for f in "$SECRET" "$P/ca-poc.crt"; do [ -s "$f" ] && ok "présent : ${f/#$HOME/\~}" || ko "absent : ${f/#$HOME/\~}"; done
}

etape_publier() {
  accord
  etape_publier_sec
  local a=$O/zot.json l=$O/layout z=192.168.161.13:5000   # adresse IP : le nom n'est pas résolu depuis l'hôte (commun.sh, REG_HOTE)
  trap 'rm -f -- "$O/zot.json"' EXIT
  (umask 077; printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$z" "$(printf 'poc-ecriture:%s' "$(cat "$SECRET")" | base64 -w0)" > "$a")   # forme de auth_zot
  mise exec -- oras cp --no-tty --from-oci-layout "$l@$DIGEST" "$z/$DEPOT_IMAGE@$DIGEST" --to-ca-file "$P/ca-poc.crt" --to-registry-config "$a" > /dev/null
  rm -f -- "$a"; trap - EXIT
  egal "relue en lecture anonyme" "$(mise exec -- oras manifest fetch --descriptor --ca-file "$P/ca-poc.crt" "$z/$DEPOT_IMAGE@$DIGEST" | jq -r .digest)" "$DIGEST"
  local x b
  x=https://$z/v2/$DEPOT_IMAGE
  curl -sf --noproxy '*' --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "$x/manifests/$DIGEST" > "$O/manifeste.json" || ko "manifeste illisible"
  egal "sha256 du manifeste relu" "sha256:$(sha256sum < "$O/manifeste.json" | cut -c1-64)" "$DIGEST"
  for b in $(jq -r '.config.digest, .layers[].digest' "$O/manifeste.json"); do
    egal "blob ${b:7:12}" "sha256:$(curl -sf --noproxy '*' --cacert "$P/ca-poc.crt" "$x/blobs/$b" | sha256sum | cut -c1-64)" "$b"
  done
  echo "tags du dépôt neuf : $(curl -s --noproxy '*' --cacert "$P/ca-poc.crt" "$x/tags/list")"
  echo "image en service : $(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' --cacert "$P/ca-poc.crt" https://$z/v2/plateforme/outils-prefetch/manifests/sha256:68e0ae705de5a8f993f168d8252b3218d7d3ed76e704cf24d4414006aea7b8cc)"
}

etape_essai() {
  accord
  [ ! -e "$O/pod-fin.json" ] || { echo "KO   $O porte déjà un essai : DOSSIER_POD=<autre dossier>" >&2; exit 1; }
  local ip="" ph="" t0 x
  [ -s "$O/pod.dry.json" ] || { echo "KO   admission non jouée" >&2; exit 1; }
  for x in pod/essai-prefetch-closure pvc/essai-prefetch-closure-sortie; do ! k get -n builds "$x" > /dev/null 2>&1 || { echo "KO   $x existe déjà" >&2; exit 1; }; done
  k create -f "$O/pvc.json"; t0=$(date -u +%Y-%m-%dT%H:%M:%SZ); k create -f "$O/pod.json"
  set +e +o pipefail   # aucune erreur de collecte n'empêche la suppression du pod
  for _ in $(seq 465); do   # au-delà de activeDeadlineSeconds (900) : le pod est toujours terminé quand on le supprime
    x=$(k get pod -n builds essai-prefetch-closure -o jsonpath='{.status.podIP}'); [ -z "$x" ] || ip=$x
    ph=$(k get pod -n builds essai-prefetch-closure -o jsonpath='{.status.phase}'); case $ph in Succeeded|Failed) break ;; esac; sleep 2
  done
  k get pod -n builds essai-prefetch-closure -o json > "$O/pod-fin.json"
  echo "phase ${ph:--} ; nœud $(jq -r .spec.nodeName "$O/pod-fin.json")"
  k get events -n builds --field-selector involvedObject.name=essai-prefetch-closure -o json | jq -r '.items | sort_by(.lastTimestamp // .eventTime) | .[] | "  \(.type) \(.reason) : \(.message | .[0:200])"'
  for x in placer step-prefetch; do echo "## $x"; k logs -n builds essai-prefetch-closure -c "$x" 2>&1 | sed 's/^/  | /'; done
  echo "## flux Hubble émis par ${ip:--}"
  [ -z "$ip" ] || k -n kube-system exec "$(agent "$(jq -r .spec.nodeName "$O/pod-fin.json")")" -c cilium-agent -- hubble observe --since "$t0" --from-ip "$ip" -o json 2>/dev/null \
    | jq -r '.flow | "\(.verdict) \(.IP.destination // "-"):\((.l4.TCP.destination_port // .l4.UDP.destination_port // "-") | tostring) \(.drop_reason_desc // "")"' | sort | uniq -c | sort -rn
  kubectl delete pod -n builds essai-prefetch-closure --wait=true --timeout=60s
  set -e -o pipefail
  [ "$ph" = Succeeded ]
}

etape_nettoyer() {
  accord
  kubectl delete pvc -n builds essai-prefetch-closure-sortie --wait=true --timeout=60s
  echo "objets de l'essai restants : $(k get pod,pvc -n builds -o name | grep -c essai-prefetch-closure || true) ; volumes : $(k get pv -o json | jq '[.items[] | select(.spec.claimRef.name == "essai-prefetch-closure-sortie")] | length')"
}

etape_audit() { # lecture seule : écriture et lectures de l'image dans l'audit de Zot, par Loki (certificat controle, comme essais-h4-relecture.sh)
  local q
  for q in 'sum(count_over_time({noeud="sc-stockage", source="audit-zot"} |= "outils-prefetch-closure" [12h]))' 'topk(8, sum by (source) (count_over_time({noeud=~".+"} |= "outils-prefetch-closure" [12h])))'; do
    echo "$q"
    curl -sS --max-time 20 --noproxy '*' --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$HOME/.cache/supply-chain-poc/08/secrets/controle.key" -G \
      "https://192.168.161.13:3100/loki/api/v1/query" --data-urlencode "query=$q" | jq -c '.data.result[]? | [.metric, .value[1]]'
  done
}

for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ)"; done
