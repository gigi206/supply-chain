#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon D, envoi 1 : banc de la copie noble de construire-deb (prédictions UD-1 à UD-17 :
# resultats/u24-d-predictions.md). Dérivé de d12-d.sh.
#   sec   hôte seul : copie ubuntu2404/racine-debian13/taches/construire-deb.yaml écrite et jugée (UD-1), témoins des tâches en
#         service par un Zot jetable local (UD-2), témoins de lecture sur l'essai trixie de la 07d (UD-3), verrou et chroot (UD-4),
#         pods rendus sans appel au cluster (UD-5). Accord : celui du 18/11 (lancements locaux). Aucune requête hors de 127.0.0.1.
#   Les étapes retrait et banc seront ajoutées après l'accord du propriétaire.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-d.sh sec
#   (journal resultats/u24-d-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
# shellcheck disable=SC2034  # variables du banc (K, CA, GRAF, NS, PODS, DEB) : l'étape viendra après l'accord
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61), comme en T et en P
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG
B=$repo/poc/bricks
RES=$h/resultats
SRC_CD=$B/07d-deb-go126/deb/construire-deb.signee.yaml
SRC_PR=$B/06-deb-sbuild/deb/preparer-deb.signee.yaml
TACHES=$here/politique/porte/taches.yml
COP=$h/ubuntu2404/racine-debian13/taches/construire-deb.yaml
PKG=$h/ubuntu2404/packaging
VERROU=$PKG/verrou-deb.txt
CHROOT_L=$h/ubuntu2404/chroot-noble.txt
TAR_L=$HOME/.cache/supply-chain-poc/16/u24-be1b/tars/a1.tar   # chroot de l'image avant Go et Node : lu seulement
PIPE_P=$h/ubuntu2404/pipelines/prefetch-deb-sample-app.yaml
VERROU07=$B/07d-deb-go126/packaging/verrou-deb.txt
TEM=$HOME/.cache/supply-chain-poc/07d/deb-go-4/lintian/sortie   # essai trixie de la 07d : lu seulement
J_B=$RES/u24-r13-b-build.log
J_PS=$RES/u24-p-sec.log
J_L2=$RES/u24-p-predictions.md
J_RJ=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/deb.log
J_A4=$B/07d-deb-go126/resultats/deb-go-4-analyse.log
RB=$B/07d-deb-go126/rejeu-bloc.sh
CG4=$B/07d-deb-go126/construction-go-4.sh
T=$HOME/.cache/supply-chain-poc/16/u24-d/travail    # effacé à la sortie
K=$HOME/.cache/supply-chain-poc/16/u24-d/banc       # sorties rapatriées du banc, gardées pour l'envoi 2
CA=$P/ca-poc.crt
PUB=$P/taches.pub
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
PVC=essai-u24-d
POD_P=essai-u24-d-preparer
POD_C=essai-u24-d-construire
PODS="$POD_P $POD_C"
LIMITES='{"cpu": "2", "memory": "6Gi"}'
DEFAUTS=$(yq -o=json '.default' "$B/08c-durcissement/politiques/tekton-defauts.yaml")
ZJPID=""
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
accord() { : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
une() { # libellé fichier motif-sed : valeur unique (lignes identiques fusionnées), arrêt sinon
  local v; v=$(sed -n "$3" "$2" | sort -u)
  [ -n "$v" ] && [ "$(grep -c . <<< "$v")" = 1 ] || { echo "KO   $1 : $(grep -c . <<< "$v") valeur(s) dans ${2##*/}" >&2; exit 1; }
  printf '%s' "$v"
}
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
nettoyer() {
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-d/travail -delete
}

# --- valeurs, lues dans les fichiers, jamais recopiées ---
valeurs() {
  IMG=$(une "image de B" "$J_B" 's#^image publiée : \(sc-stockage\.poc\.test:5000/builds/builders/sbuild-ubuntu2404@sha256:[0-9a-f]\{64\}\)$#\1#p')
  # digests prédits par l'étape sec de P ; le banc exigera en plus les journaux de publier et de fermeture
  FERM=$(une "fermeture prédite" "$J_PS" 's#^FERMETURE PRÉDITE : \(sc-stockage\.poc\.test:5000/builds/fermetures/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\)$#\1#p')
  PKGREF=$(une "packaging prédit" "$J_PS" 's#^PACKAGING PRÉDIT : \(sc-stockage\.poc\.test:5000/entrees/sample-app/packaging-deb@sha256:[0-9a-f]\{64\}\)$#\1#p')
  NF=$(une "fichiers de la fermeture" "$J_PS" 's#^OK   couches, octets, octets distincts : \([0-9]*\) .*#\1#p')
  SOURCES=$REG/builds/fermetures/sample-app-sources@$(une "fermeture applicative" "$RB" 's#^SOURCES_ATTENDUES=\(sha256:[0-9a-f]\{64\}\) .*#\1#p')
  COMMIT=$(une "commit du rejeu" "$J_RJ" 's#^ *git version [^;]* ; commit \([0-9a-f]\{40\}\), arbre [0-9a-f]\{40\}$#\1#p')
  ARBRE=$(une "arbre du rejeu" "$J_RJ" 's#^ *git version [^;]* ; commit [0-9a-f]\{40\}, arbre \([0-9a-f]\{40\}\)$#\1#p')
  DEPOT_GIT=$(une "dépôt Forgejo" "$CG4" 's#^DEPOT_GIT=\(https://sc-stockage\.poc\.test:3000/[^ ]*\.git\)$#\1#p')
  # taches.yml liste aussi le construire-deb de Debian 12 (Q du 08/12) : le digest de Debian 13 vient de la 07d et doit y figurer
  BCD=$(une "construire-deb de la 07d" "$CG4" 's#^CDGO=$REG/tekton/tasks/construire-deb@\(sha256:[0-9a-f]\{64\}\) .*#\1#p')
  BPR=$(yq '.trusted_tasks."oci://sc-stockage.poc.test:5000/tekton/tasks/preparer-deb"[].ref' "$TACHES")
  VSHA=$(sha "$h/ubuntu2404/verrou-deb.txt")   # verrou de L2c ; son préfixe est cité dans les prédictions de P
  attendu "verrou de L2c : préfixe des prédictions de P" "$(grep -cF "\`${VSHA:0:8}…\`" "$J_L2")" 1
  BIN_TRIX=$(une "binaire trixie" "$J_A4" 's#^OK   A5 binaire égal à celui du deb go-1 du banc : \([0-9a-f]\{64\}\)$#\1#p')
  CONTENU_TRIX=$(une "contenu du deb trixie" "$J_A4" 's#^OK   A6 contenu du deb (fichiers) : \(.*\)$#\1#p')
  VER=$(dpkg-parsechangelog -l "$PKG/debian/changelog" -SVersion)
  SDE=$(dpkg-parsechangelog -l "$PKG/debian/changelog" -STimestamp)
  DEB=sample-app_${VER}_amd64.deb
  for v in IMG FERM NF PKGREF SOURCES COMMIT ARBRE DEPOT_GIT BCD BPR VSHA BIN_TRIX CONTENU_TRIX VER SDE; do
    [ -n "${!v}" ] && [ "${!v}" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }
  done
  attendu "taches.yml : construire-deb de la 07d listé, nombre de preparer-deb" "$(yq '.trusted_tasks."oci://sc-stockage.poc.test:5000/tekton/tasks/construire-deb"[].ref' "$TACHES" | grep -cxF "$BCD" || true) $(grep -c . <<< "$BPR")" "1 1"
  cat << FIN
valeurs lues :
  image       $IMG
  fermeture   $FERM ($NF fichiers, prédite)
  packaging   $PKGREF (prédit)
  sources     $SOURCES
  commit      $COMMIT (arbre $ARBRE), dépôt $DEPOT_GIT
  bundles     construire-deb $BCD ; preparer-deb $BPR (taches.yml)
  verrou      $VSHA
  version     $VER, SOURCE_DATE_EPOCH $SDE
  témoins     binaire trixie $BIN_TRIX
FIN
}

# --- lecture du .build et du .buildinfo ---
ibd_de() { awk '/^Installed-Build-Depends:/ {b = 1; next} b && /^[^ ]/ {b = 0} b' "$1" | sed -E 's/^ *([^ ]+) \(= ([^)]+)\),?$/\1=\2/' | sort; }
installes_de() { { grep -E '^Setting up ' "$1" || true; } | sed -E 's/^Setting up ([^ :]+)(:[a-z0-9]+)? \(([^)]+)\).*/\1=\3/' | { grep -v '^sbuild-build-depends-' || true; } | sort -u; }
factices_de() { grep -cE '^Setting up sbuild-build-depends-' "$1" || true; }
nv() { grep -v '^#' "$1" | awk 'NF {print $1 "=" $2}' | sort; }
bin_de() { dpkg-deb --fsys-tarfile "$1" | tar -xOf - ./usr/bin/sample-app | sha256sum | cut -c1-64; }
membres_de() { ar t "$1" | paste -sd' '; }
contenu_de() { dpkg-deb --fsys-tarfile "$1" | tar -tf - | grep -v '/$' | sort | paste -sd' '; }

# --- copie de construire-deb ---
copie() { # écrit la copie (ou la compare si elle existe) : signature retirée, lignes 12 et 68 changées
  python3 -I - "$SRC_CD" "$COP" "$IMG" << 'PY'
import os, re, sys
src, cop, img = sys.argv[1:4]
L = open(src, encoding='utf-8').read().split('\n')
assert L[3] == '  annotations:' and L[4].startswith('    tekton.dev/signature: '), 'lignes 4 et 5'
assert re.fullmatch(r'  - image: sc-stockage\.poc\.test:5000/builds/builders/sbuild-debian13@sha256:[0-9a-f]{64}', L[11]), 'ligne 12'
a, b = '--chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie', '--chroot=/opt/sbuild/noble-amd64.tar --dist=noble'
assert L[67].count(a) == 1 and sum(x.count(a) for x in L) == 1, 'ligne 68'
L[11] = '  - image: ' + img
L[67] = L[67].replace(a, b)
del L[3:5]
t = '\n'.join(L)
if os.path.exists(cop):
    assert open(cop, encoding='utf-8').read() == t, 'copie présente et différente du rendu'
    print('copie présente, égale au rendu')
else:
    open(cop, 'w', encoding='utf-8').write(t)
    print('copie écrite')
PY
}
chemins_json() { # a b : chemins JSON différents (annotations retirées)
  python3 -I - "$1" "$2" << 'PY'
import json, subprocess, sys
def charge(f):
    d = json.loads(subprocess.run(['yq', '-o=json', '.', f], capture_output=True, check=True, text=True).stdout)
    d.get('metadata', {}).pop('annotations', None)
    return d
def chemins(x, y, p=''):
    if isinstance(x, dict) and isinstance(y, dict):
        r = []
        for k in sorted(set(x) | set(y)):
            r += chemins(x.get(k), y.get(k), p + '.' + k) if k in x and k in y else [p + '.' + k]
        return r
    if isinstance(x, list) and isinstance(y, list) and len(x) == len(y):
        r = []
        for i in range(len(x)): r += chemins(x[i], y[i], p + '[%d]' % i)
        return r
    return [] if x == y else [p]
print(' '.join(chemins(charge(sys.argv[1]), charge(sys.argv[2]))) or 'aucun')
PY
}

# --- rendu des pods (sans appel au cluster) ---
rendre() {
  local i s c
  mkdir -p "$T/rendu"
  yq '.spec.steps[0].script' "$COP" | sed -e 's#\$(workspaces\.entrees\.path)#/workspace/entrees#g' -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
    -e 's#\$(results\.DIGEST_CONSTRUIT\.path)#/resultats/DIGEST_CONSTRUIT#g' > "$T/rendu/construire.sh"
  for i in 0 1 2; do
    yq ".spec.steps[$i].script" "$SRC_PR" | sed -e 's#\$(workspaces\.sortie\.path)#/workspace/sortie#g' \
      -e 's#\$(results\.\([A-Za-z_-]*\)\.path)#/resultats/\1#g' > "$T/rendu/preparer-$i.sh"
  done
  attendu "étapes de preparer-deb (noms)" "$(yq '.spec.steps[].name' "$SRC_PR" | paste -sd' ')" "sources entrees assemblage"
  for s in construire preparer-0 preparer-1 preparer-2; do
    attendu "$s.sh : variables de Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\|context\)\.' "$T/rendu/$s.sh" || true)" 0
  done
  attendu "syntaxes (bash, sh, sh, sh)" "$(bash -n "$T/rendu/construire.sh" && sh -n "$T/rendu/preparer-0.sh" && sh -n "$T/rendu/preparer-1.sh" && sh -n "$T/rendu/preparer-2.sh" && echo OK)" OK
  attendu "interpréteurs des étapes de preparer-deb" "$(for i in 0 1 2; do head -n 1 "$T/rendu/preparer-$i.sh"; done | paste -sd' ')" "#!/bin/sh #!/busybox/sh #!/bin/sh"
  attendu "env de preparer-deb (noms = valeurs)" "$(yq '.spec.steps[] | .name + ":" + ((.env // []) | map(.name + "=" + .value) | join(","))' "$SRC_PR" | paste -sd' ')" \
    'sources:DEPOT=$(params.depot),COMMIT=$(params.commit) entrees:FERMETURE_DEB=$(params.fermeture-deb),FERMETURE_SOURCES=$(params.fermeture-sources),PACKAGING=$(params.packaging) assemblage:'
  # pod de préparation : les trois étapes en conteneurs d'initialisation, stepTemplate de la tâche, podTemplate de pr_json
  jq -n --arg n "$POD_P" --arg i0 "$(yq '.spec.steps[0].image' "$SRC_PR")" --arg i1 "$(yq '.spec.steps[1].image' "$SRC_PR")" \
    --rawfile s0 "$T/rendu/preparer-0.sh" --rawfile s1 "$T/rendu/preparer-1.sh" --rawfile s2 "$T/rendu/preparer-2.sh" \
    --arg dg "$DEPOT_GIT" --arg cm "$COMMIT" --arg fd "$FERM" --arg fs "$SOURCES" --arg pk "$PKGREF" --arg c "$PVC" --argjson r "$DEFAUTS" '
    {runAsNonRoot: true, runAsUser: 65532, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "pvc", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "preparer-deb", "essai": "u24-d"}},
      spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
        tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
        volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}},
          {name: "pvc", persistentVolumeClaim: {claimName: $c}}, {name: "resultats", emptyDir: {}}],
        initContainers: [
          {name: "sources", image: $i0, command: ["/bin/sh", "-c", $s0], env: [{name: "DEPOT", value: $dg}, {name: "COMMIT", value: $cm}], securityContext: $sc, volumeMounts: $vm, resources: $r},
          {name: "entrees", image: $i1, command: ["/busybox/sh", "-c", $s1], env: [{name: "FERMETURE_DEB", value: $fd}, {name: "FERMETURE_SOURCES", value: $fs}, {name: "PACKAGING", value: $pk}], securityContext: $sc, volumeMounts: $vm, resources: $r},
          {name: "assemblage", image: $i0, command: ["/bin/sh", "-c", $s2], securityContext: $sc, volumeMounts: $vm, resources: $r}],
        containers: [{name: "resultat", image: $i0, securityContext: $sc, volumeMounts: $vm, resources: $r,
          command: ["/bin/sh", "-c", "set -eu; for f in /resultats/*; do echo \"résultat ${f##*/} : $(cat \"$f\")\"; done; e=/workspace/sortie/entrees; echo \"verrou des entrées : $(sha256sum < $e/verrou-deb.txt | cut -c1-64)\"; echo \"debian des entrées : $(cd $e/debian && find . -type f | sort | xargs sha256sum | sha256sum | cut -c1-64)\"; echo \"pool des entrées : $(find $e/fermeture/miroir/pool -type f | wc -l) fichiers\""]}]}}' > "$T/rendu/pod-preparer.json"
  # pod de construction : Kata, conteneur de la tâche (securityContext, limites, /w), podTemplate de pr_json
  jq -n --arg n "$POD_C" --arg i "$IMG" --arg c "$PVC" --argjson l "$LIMITES" '
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-deb", "essai": "u24-d"}},
      spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
        runtimeClassName: "kata",
        tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
        volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "pvc", persistentVolumeClaim: {claimName: $c}},
          {name: "resultats", emptyDir: {}}],
        containers: [{name: "essai", image: $i, command: ["sh", "-c", ": > /w/journal-essai; exec tail -F /w/journal-essai"],
          securityContext: {privileged: true, allowPrivilegeEscalation: true, runAsUser: 1000, runAsGroup: 1000, runAsNonRoot: true},
          resources: {requests: $l, limits: $l},
          volumeMounts: [{name: "w", mountPath: "/w"}, {name: "pvc", mountPath: "/workspace/entrees", subPath: "entrees", readOnly: true},
            {name: "pvc", mountPath: "/workspace/sortie", subPath: "image"}, {name: "resultats", mountPath: "/resultats"}]}]}}' > "$T/rendu/pod-construire.json"
  attendu "securityContext du conteneur = celui de la tâche" "$(jq -cS '.spec.containers[0].securityContext' "$T/rendu/pod-construire.json")" "$(yq -o=json '.spec.steps[0].securityContext' "$COP" | jq -cS .)"
  attendu "limites du conteneur = celles de la tâche" "$(jq -cS '.spec.containers[0].resources' "$T/rendu/pod-construire.json")" "$(yq -o=json '.spec.steps[0].resources' "$COP" | jq -cS .)"
  attendu "/w = volume de la tâche" "$(jq -cS '.spec.volumes[] | select(.name == "w") | .emptyDir' "$T/rendu/pod-construire.json")" "$(yq -o=json '.spec.volumes[] | select(.name == "w") | .emptyDir' "$COP" | jq -cS .)"
  attendu "image des pods = image de B" "$(jq -r '.spec.containers[0].image' "$T/rendu/pod-construire.json")" "$IMG"
  echo "pods rendus : $(sha "$T/rendu/pod-preparer.json" | cut -c1-16) (préparation), $(sha "$T/rendu/pod-construire.json" | cut -c1-16) (construction)"
}

# --- sec ---
zj_ouvrir() {
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_digest() { # fichier dépôt : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:temoin" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:temoin"
}
etape_sec() {
  local b bi d
  valeurs
  echo "## UD-1 copie de construire-deb"
  copie
  attendu "UD-1 diff textuel face au fichier signé de la 07d (en-têtes de diff)" "$(diff "$SRC_CD" "$COP" | grep -E '^[0-9]' | paste -sd' ' || true)" "4,5d3 12c10 68c66"
  diff "$SRC_CD" "$COP" | sed 's/^/  diff | /' | cut -c1-200 || true
  attendu "UD-1 chemins JSON différents (annotations retirées)" "$(chemins_json "$SRC_CD" "$COP")" ".spec.steps[0].image .spec.steps[0].script"
  attendu "UD-1 copie : ligne 66, chroot et suite" "$(sed -n '66p' "$COP" | grep -c -- '--chroot=/opt/sbuild/noble-amd64.tar --dist=noble' || true)" 1
  attendu "UD-1 copie : mentions de trixie ou bookworm" "$(grep -cE 'trixie|bookworm' "$COP" || true)" 0
  echo "copie : $(sha "$COP")"
  echo "## UD-2 tâches en service"
  attendu "UD-2 construire-deb (07d) : signature (clé des tâches)" "$(tkn task verify "$SRC_CD" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  attendu "UD-2 preparer-deb (06) : signature" "$(tkn task verify "$SRC_PR" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  zj_ouvrir
  attendu "UD-2 construire-deb : bundle dans le Zot jetable = taches.yml" "$(zj_digest "$SRC_CD" tekton/tasks/construire-deb)" "$BCD"
  attendu "UD-2 preparer-deb : bundle dans le Zot jetable = taches.yml" "$(zj_digest "$SRC_PR" tekton/tasks/preparer-deb)" "$BPR"
  kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""
  find ~/.cache/supply-chain-poc/16/u24-d/travail/zot -delete; echo "Zot jetable arrêté et effacé"
  echo "## UD-3 témoins de lecture sur l'essai trixie de la 07d (cache, lu seulement)"
  b=$TEM/sample-app_1.0.0-4_amd64.build; bi=$TEM/sample-app_1.0.0-4_amd64.buildinfo; d=$TEM/sample-app_1.0.0-4_amd64.deb
  ibd_de "$bi" > "$T/ibd-trix"; installes_de "$b" > "$T/inst-trix"; nv "$VERROU07" > "$T/v07"
  attendu "UD-3 Installed-Build-Depends trixie (nombre, différences avec le verrou de la 07d)" "$(wc -l < "$T/ibd-trix") $(comm -3 "$T/ibd-trix" "$T/v07" | wc -l)" "158 0"
  attendu "UD-3 paquets installés au build trixie (nombre, hors du verrou), paquets factices" "$(wc -l < "$T/inst-trix") $(comm -23 "$T/inst-trix" "$T/v07" | wc -l) $(factices_de "$b")" "44 0 1"
  attendu "UD-3 binaire du deb trixie (deb-go-4-analyse.log, A5)" "$(bin_de "$d")" "$BIN_TRIX"
  attendu "UD-3 membres du deb trixie" "$(membres_de "$d")" "debian-binary control.tar.xz data.tar.xz"
  attendu "UD-3 contenu du deb trixie (A6)" "$(contenu_de "$d")" "$CONTENU_TRIX"
  echo "deb trixie de l'essai : $(sha "$d")"
  echo "## UD-4 verrou noble et chroot"
  attendu "UD-4 verrou du packaging = verrou de L2c" "$(sha "$VERROU")" "$VSHA"
  attendu "UD-4 lignes, noms de fichier distincts, hors de pool/main" "$(nv "$VERROU" | wc -l) $(grep -v '^#' "$VERROU" | awk 'NF {n = $6; sub(/.*\//, "", n); print n}' | sort -u | wc -l) $(grep -v '^#' "$VERROU" | awk 'NF && $6 !~ /^pool\/main\// ' | wc -l)" "152 152 0"
  nv "$VERROU" > "$T/v"; awk 'NF && !/^#/ {print $1 "=" $2}' "$CHROOT_L" | sort > "$T/chroot"
  attendu "UD-4 verrou : dans le chroot, hors du chroot, chroot hors verrou" "$(comm -12 "$T/v" "$T/chroot" | wc -l) $(comm -23 "$T/v" "$T/chroot" | wc -l) $(comm -13 "$T/v" "$T/chroot" | wc -l)" "118 34 14"
  attendu "UD-4 fakeroot et libfakeroot hors du chroot" "$(comm -23 "$T/v" "$T/chroot" | grep -E '^(lib)?fakeroot=' | paste -sd' ')" "fakeroot=1.33-1 libfakeroot=1.33-1"
  attendu "UD-4 verrou hors {fakeroot, libfakeroot}" "$(grep -vcE '^(lib)?fakeroot=' "$T/v")" 150
  attendu "UD-4 chroot lu = « chroot sans Go amont » de B" "$(sha "$TAR_L")" "$(une "chroot sans Go" "$J_B" 's#^.*chroot sans Go amont : sha256 \([0-9a-f]\{64\}\).*#\1#p')"
  tar -tf "$TAR_L" | sed 's#^\./##' > "$T/tar.txt"
  attendu "UD-4 sources d'apt du chroot" "$(grep -E '^etc/apt/sources\.list(\.d/.+)?$|^etc/apt/.*\.sources$' "$T/tar.txt" | paste -sd' ')" etc/apt/sources.list
  attendu "UD-4 listes d'apt restantes dans le chroot" "$(grep -E '^var/lib/apt/lists/.+' "$T/tar.txt" | grep -vcE '^var/lib/apt/lists/(lock|partial/)$' || true)" 0
  attendu "UD-4 fichier vidé par la tâche" "$(grep -c -- '--chroot-setup-commands=truncate -s 0 /etc/apt/sources.list"' "$COP" || true)" 1
  attendu "UD-4 nom du chroot posé par construire-builder" "$(grep -c '/opt/sbuild/noble-amd64\.tar$' "$h/ubuntu2404/racine-debian13/taches/construire-builder.yaml" || true)" 2
  echo "## UD-5 pods rendus"
  rendre
  attendu "UD-5 nom de la pipeline de P = nom demandé par le résolveur de pr_json" "$(yq '.metadata.name' "$PIPE_P")" "$(une "résolveur" "$B/07d-deb-go126/fermeture-go.sh" 's#.*{name: "name", value: "\([a-z-]*\)"}, {name: "kind", value: "pipeline"}.*#\1#p')"
  attendu "UD-5 rendu des pods : lignes différentes de d12-d.sh" "$(diff <(sed -n '/^rendre() {/,/^}/p' "$h/d12-d.sh") <(sed -n '/^rendre() {/,/^}/p' "$h/u24-d.sh") | grep '^>' | grep -oE '"essai": "[a-z0-9-]*"' | paste -sd' ') $(diff <(sed -n '/^rendre() {/,/^}/p' "$h/d12-d.sh") <(sed -n '/^rendre() {/,/^}/p' "$h/u24-d.sh") | grep -c '^>')" '"essai": "u24-d" "essai": "u24-d" 2'
  echo "ni réseau hors de 127.0.0.1, ni clé privée, ni cluster, ni vrai Zot dans cette étape"
  fin sec
}

e=${1:?étape : sec}
case $e in sec) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
j=$RES/u24-d-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-d/travail -delete
mkdir -p "$T"
{ trap nettoyer EXIT
  echo "# u24-d.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$e"; } 2>&1 | sed -u '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
