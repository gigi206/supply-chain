#!/usr/bin/env bash
# Brique 16, Debian 12, jalon D, envoi 1 : banc de la copie bookworm de construire-deb (prédictions D-1 à D-17 :
# resultats/d12-d-predictions.md, 5cba274e et a7df9936 ; accord « Lancer le banc (Reco.) », 2026-12-08T08:30:06Z, question
# posée à 2026-12-07T22:09:16Z). Script écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé.
#   sec   hôte seul : copie debian12/taches/construire-deb.yaml écrite et jugée (D-1), témoins des tâches en service par un Zot
#         jetable (D-2), témoins de lecture sur l'essai trixie de la 07d (D-3, et binaire, contenu du deb), verrou (D-4), pods
#         rendus sans appel au cluster (D-5). Aucune requête.
#   banc  ACCORD='…' : lectures anonymes du vrai Zot (D-6), politiques réseau lues, dry-run serveur, PVC essai-d12-d, pods nus
#         essai-d12-d-preparer (runc, trois étapes de preparer-deb@588617b8) et essai-d12-d-construire (Kata, privilégié,
#         copie de construire-deb), exec, rapatriement sous ~/.cache/supply-chain-poc/16/d/banc (gardé pour l'envoi 2),
#         critères D-7 à D-15, Grafana (D-17), retrait des deux pods et du PVC par nom, même en échec (D-16).
# Rien n'est signé ; rien n'est écrit dans Zot ; aucune VM n'est touchée ; taches.yml n'est pas modifié.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-d.sh sec|banc
#   (journal resultats/d12-d-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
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
COP=$h/debian12/taches/construire-deb.yaml
PKG=$h/debian12/packaging
VERROU=$PKG/verrou-deb.txt
CHROOT_L=$h/debian12/chroot-bookworm.txt
VERROU07=$B/07d-deb-go126/packaging/verrou-deb.txt
TEM=$HOME/.cache/supply-chain-poc/07d/deb-go-4/lintian/sortie   # essai trixie de la 07d : lu seulement
J_B=$RES/d12-b-build.log
J_PF=$RES/d12-p-fermeture.log
J_PP=$RES/d12-p-publier.log
J_L2=$RES/d12-l2.log
J_RJ=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/deb.log
J_A4=$B/07d-deb-go126/resultats/deb-go-4-analyse.log
RB=$B/07d-deb-go126/rejeu-bloc.sh
CG4=$B/07d-deb-go126/construction-go-4.sh
T=$HOME/.cache/supply-chain-poc/16/d/travail    # effacé à la sortie
K=$HOME/.cache/supply-chain-poc/16/d/banc       # sorties rapatriées du banc, gardées pour l'envoi 2
CA=$P/ca-poc.crt
PUB=$P/taches.pub
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
PVC=essai-d12-d
POD_P=essai-d12-d-preparer
POD_C=essai-d12-d-construire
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
  [ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/d/travail -delete
}

# --- valeurs, lues dans les fichiers, jamais recopiées ---
valeurs() {
  IMG=$(une "image de B" "$J_B" 's#^image publiée : \(sc-stockage\.poc\.test:5000/builds/builders/sbuild-debian12@sha256:[0-9a-f]\{64\}\)$#\1#p')
  FERM=$(une "fermeture de P" "$J_PF" 's#^ *publiée : \(sc-stockage\.poc\.test:5000/builds/fermetures/sample-app-deb12@sha256:[0-9a-f]\{64\}\) (177 couches.*#\1#p')
  PKGREF=$REG/entrees/sample-app/packaging-deb@$(une "packaging de P" "$J_PP" 's#^OK   P-11 packaging : première poussée = digest prédit (arrêt fermé sinon) : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  SOURCES=$REG/builds/fermetures/sample-app-sources@$(une "fermeture applicative" "$RB" 's#^SOURCES_ATTENDUES=\(sha256:[0-9a-f]\{64\}\) .*#\1#p')
  COMMIT=$(une "commit du rejeu" "$J_RJ" 's#^ *git version [^;]* ; commit \([0-9a-f]\{40\}\), arbre [0-9a-f]\{40\}$#\1#p')
  ARBRE=$(une "arbre du rejeu" "$J_RJ" 's#^ *git version [^;]* ; commit [0-9a-f]\{40\}, arbre \([0-9a-f]\{40\}\)$#\1#p')
  DEPOT_GIT=$(une "dépôt Forgejo" "$CG4" 's#^DEPOT_GIT=\(https://sc-stockage\.poc\.test:3000/[^ ]*\.git\)$#\1#p')
  BCD=$(yq '.trusted_tasks."oci://sc-stockage.poc.test:5000/tekton/tasks/construire-deb"[].ref' "$TACHES")
  BPR=$(yq '.trusted_tasks."oci://sc-stockage.poc.test:5000/tekton/tasks/preparer-deb"[].ref' "$TACHES")
  VSHA=$(une "verrou de L2" "$J_L2" 's#.*\(ca4c668d[0-9a-f]\{56\}\).*#\1#p')
  BIN_TRIX=$(une "binaire trixie" "$J_A4" 's#^OK   A5 binaire égal à celui du deb go-1 du banc : \([0-9a-f]\{64\}\)$#\1#p')
  CONTENU_TRIX=$(une "contenu du deb trixie" "$J_A4" 's#^OK   A6 contenu du deb (fichiers) : \(.*\)$#\1#p')
  VER=$(dpkg-parsechangelog -l "$PKG/debian/changelog" -SVersion)
  SDE=$(dpkg-parsechangelog -l "$PKG/debian/changelog" -STimestamp)
  DEB=sample-app_${VER}_amd64.deb
  for v in IMG FERM PKGREF SOURCES COMMIT ARBRE DEPOT_GIT BCD BPR VSHA BIN_TRIX CONTENU_TRIX VER SDE; do
    [ -n "${!v}" ] && [ "${!v}" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }
  done
  attendu "un seul digest listé pour construire-deb et preparer-deb (taches.yml)" "$(grep -c . <<< "$BCD") $(grep -c . <<< "$BPR")" "1 1"
  cat << FIN
valeurs lues :
  image       $IMG
  fermeture   $FERM
  packaging   $PKGREF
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
contenu_de() { dpkg-deb --fsys-tarfile "$1" | tar -tf - | grep -v '/$' | sort | paste -sd' '; }

# --- copie de construire-deb ---
copie() { # écrit la copie (ou la compare si elle existe) : signature retirée, lignes 12 et 68 changées
  python3 -I - "$SRC_CD" "$COP" "$IMG" << 'PY'
import os, re, sys
src, cop, img = sys.argv[1:4]
L = open(src, encoding='utf-8').read().split('\n')
assert L[3] == '  annotations:' and L[4].startswith('    tekton.dev/signature: '), 'lignes 4 et 5'
assert re.fullmatch(r'  - image: sc-stockage\.poc\.test:5000/builds/builders/sbuild-debian13@sha256:[0-9a-f]{64}', L[11]), 'ligne 12'
a, b = '--chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie', '--chroot=/opt/sbuild/bookworm-amd64.tar --dist=bookworm'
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
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "preparer-deb", "essai": "d12-d"}},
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
    {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-deb", "essai": "d12-d"}},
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
  echo "## D-1 copie de construire-deb"
  copie
  attendu "D-1 diff textuel face au fichier signé de la 07d (en-têtes de diff)" "$(diff "$SRC_CD" "$COP" | grep -E '^[0-9]' | paste -sd' ' || true)" "4,5d3 12c10 68c66"
  diff "$SRC_CD" "$COP" | sed 's/^/  diff | /' | cut -c1-200 || true
  attendu "D-1 chemins JSON différents (annotations retirées)" "$(chemins_json "$SRC_CD" "$COP")" ".spec.steps[0].image .spec.steps[0].script"
  attendu "D-1 copie : ligne 66, chroot et suite" "$(sed -n '66p' "$COP" | grep -c -- '--chroot=/opt/sbuild/bookworm-amd64.tar --dist=bookworm' || true)" 1
  attendu "D-1 copie : mentions de trixie" "$(grep -c trixie "$COP" || true)" 0
  echo "copie : $(sha "$COP")"
  echo "## D-2 tâches en service"
  attendu "D-2 construire-deb (07d) : signature (clé des tâches)" "$(tkn task verify "$SRC_CD" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  attendu "D-2 preparer-deb (06) : signature" "$(tkn task verify "$SRC_PR" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo refusée)" acceptée
  zj_ouvrir
  attendu "D-2 construire-deb : bundle dans le Zot jetable = taches.yml" "$(zj_digest "$SRC_CD" tekton/tasks/construire-deb)" "$BCD"
  attendu "D-2 preparer-deb : bundle dans le Zot jetable = taches.yml" "$(zj_digest "$SRC_PR" tekton/tasks/preparer-deb)" "$BPR"
  kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""
  find ~/.cache/supply-chain-poc/16/d/travail/zot -delete; echo "Zot jetable arrêté et effacé"
  echo "## D-3 témoins de lecture sur l'essai trixie de la 07d (cache, lu seulement)"
  b=$TEM/sample-app_1.0.0-4_amd64.build; bi=$TEM/sample-app_1.0.0-4_amd64.buildinfo; d=$TEM/sample-app_1.0.0-4_amd64.deb
  ibd_de "$bi" > "$T/ibd-trix"; installes_de "$b" > "$T/inst-trix"; nv "$VERROU07" > "$T/v07"
  attendu "D-3 Installed-Build-Depends trixie (nombre, différences avec le verrou de la 07d)" "$(wc -l < "$T/ibd-trix") $(comm -3 "$T/ibd-trix" "$T/v07" | wc -l)" "158 0"
  attendu "D-3 paquets installés au build trixie (nombre, hors du verrou), paquets factices" "$(wc -l < "$T/inst-trix") $(comm -23 "$T/inst-trix" "$T/v07" | wc -l) $(factices_de "$b")" "44 0 1"
  attendu "D-3 binaire du deb trixie (deb-go-4-analyse.log, A5)" "$(bin_de "$d")" "$BIN_TRIX"
  attendu "D-3 contenu du deb trixie (A6)" "$(contenu_de "$d")" "$CONTENU_TRIX"
  echo "deb trixie de l'essai : $(sha "$d")"
  echo "## D-4 verrou bookworm"
  attendu "D-4 verrou du packaging = verrou de L2 (sha256)" "$(sha "$VERROU") $(sha "$h/debian12/verrou-deb.txt")" "$VSHA $VSHA"
  attendu "D-4 lignes, noms de fichier distincts, sous pool/updates/" "$(nv "$VERROU" | wc -l) $(grep -v '^#' "$VERROU" | awk 'NF {n = $6; sub(/.*\//, "", n); print n}' | sort -u | wc -l) $(grep -v '^#' "$VERROU" | awk 'NF && $6 ~ /^pool\/updates\// ' | wc -l)" "167 167 19"
  nv "$VERROU" > "$T/v"; awk 'NF && !/^#/ {print $1 "=" $2}' "$CHROOT_L" | sort > "$T/chroot"
  attendu "D-4 verrou : dans le chroot, hors du chroot, chroot hors verrou" "$(comm -12 "$T/v" "$T/chroot" | wc -l) $(comm -23 "$T/v" "$T/chroot" | wc -l) $(comm -13 "$T/v" "$T/chroot" | wc -l)" "124 43 17"
  attendu "D-4 fakeroot et libfakeroot hors du chroot" "$(comm -23 "$T/v" "$T/chroot" | grep -E '^(lib)?fakeroot=' | paste -sd' ')" "fakeroot=1.31-1.2 libfakeroot=1.31-1.2"
  attendu "D-4 verrou hors {fakeroot, libfakeroot}" "$(grep -vcE '^(lib)?fakeroot=' "$T/v")" 165
  echo "## D-5 pods rendus"
  rendre
  fin sec
}

# --- banc ---
present() { # dépôt@digest : digest si présent (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA crane digest "$REG_HOTE/$1" < /dev/null 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
loki_pod() { local n=0; for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do n=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$1\"}[2h]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && break; sleep 15; done; echo "$n"; }
pod_existe() { [ -n "$(kubectl get pod -n "$NS" "$1" --ignore-not-found -o name < /dev/null)" ]; }
retirer() {
  local p
  for p in $PODS; do kubectl delete pod -n "$NS" "$p" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du pod $p non confirmé"; done
  kubectl delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé"
  echo "retrait à $(date -u +%TZ) : pods restants du banc $(for p in $PODS; do pod_existe "$p" && printf '%s ' "$p"; done; true); PVC $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)"
}
attendre_fin() { local r=""; for _ in $(seq "$2"); do r=$(kubectl get pod -n "$NS" "$1" -o jsonpath='{.status.phase}' < /dev/null); case $r in Succeeded|Failed) echo "$r"; return ;; esac; sleep 2; done; echo "délai ($r)"; }
journaux() {
  local p=$1 c k; shift
  for c in "$@"; do
    k=$(kubectl get pod -n "$NS" "$p" -o json < /dev/null 2> /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"' 2> /dev/null || echo "?")
    echo "### $p/$c (code $k)"
    { kubectl logs -n "$NS" "$p" -c "$c" < /dev/null 2>&1 || true; } | sed 's/^/     /'
  done
}
rapatrier() { # pod chemin-dans-le-pod fichier-hôte : copie, taille et sha256 comparés
  local sp np
  sp=$(kubectl exec -n "$NS" "$1" -- sha256sum "$2" < /dev/null 2> /dev/null | cut -c1-64 || true)
  np=$(kubectl exec -n "$NS" "$1" -- stat -c %s "$2" < /dev/null 2> /dev/null || true)
  [ -n "$sp" ] || { echo "ÉCART $2 : absent du pod"; ECARTS=$((ECARTS + 1)); return 0; }
  kubectl exec -n "$NS" "$1" -- cat "$2" < /dev/null > "$3" 2> /dev/null || true
  mesure "transfert de $2 (octets, sha256)" "$(stat -c %s "$3") $(sha "$3")" "$np $sp"
}
compte() { grep -c -- "$2" "$1" || true; }   # fichier motif (fixe, grep de base)
etape_banc() {
  local f x l rc=0 m t0 r0 r1 np nc d deb bld bi tb
  attendu "étape sec : journal" "$(suivi_git "$RES/d12-d-sec.log")" "suivi et égal à HEAD"
  attendu "étape sec : ligne de fin" "$(grep -c "^# fin de l'étape sec : " "$RES/d12-d-sec.log" || true)" 1
  attendu "copie de construire-deb" "$(suivi_git "$COP")" "suivi et égal à HEAD"
  [ ! -e "$K" ] || { echo "KO   $K existe (banc déjà joué ?) : le renommer avant de repasser ; rien n'est créé" >&2; exit 1; }
  accord
  valeurs
  rendre > "$T/rendre.log"; echo "rendu : $(grep -c '^OK' "$T/rendre.log") contrôles OK"
  echo "## D-6 avant"
  for f in "${IMG#*/}" "${FERM#*/}" "${PKGREF#*/}" "${SOURCES#*/}"; do
    attendu "D-6 servi en lecture anonyme : ${f%@*}" "$(present "$f")" "${f#*@}"
  done
  for f in $PODS; do ! pod_existe "$f" || { echo "KO   pod $f déjà présent : rien n'est créé" >&2; exit 1; }; done
  [ -z "$(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null)" ] || { echo "KO   PVC $PVC déjà présent : rien n'est créé" >&2; exit 1; }
  echo "OK   D-6 pods et PVC du banc absents"
  echo "politiques réseau en service (lecture seule) :"
  echo "  construction-deb-sans-sortie : $(kubectl get networkpolicy -n "$NS" construction-deb-sans-sortie -o json < /dev/null | jq -c '{selecteur: .spec.podSelector, types: .spec.policyTypes, entrees: (.spec.ingress // [] | length), sorties: (.spec.egress // [] | length)}')"
  echo "  builds-sans-internet : $(kubectl get ciliumnetworkpolicy -n "$NS" builds-sans-internet -o json < /dev/null | jq -c '{selecteur: .spec.endpointSelector, refus: [.spec.egressDeny[]?.toCIDRSet[]? | {cidr, sauf: .except}], defaut: .spec.enableDefaultDeny}')"
  for f in pod-preparer pod-construire; do
    kubectl create --dry-run=server -f "$T/rendu/$f.json" < /dev/null > "$T/dry.out" 2>&1 \
      && echo "OK   D-6 admission (dry-run serveur) : $(jq -r .metadata.name "$T/rendu/$f.json")" \
      || { echo "KO   D-6 admission refusée (rien n'est créé) : $(jq -r .metadata.name "$T/rendu/$f.json") : $(head -c 400 "$T/dry.out")" >&2; exit 1; }
  done
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-avant.txt"
  r0=$(ratio); echo "disque_utilise_ratio avant : $r0"
  mkdir -p "$K"
  t0=$(date +%s)
  trap 'retirer; nettoyer' EXIT
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "d12-d"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}' | kubectl create -f - > /dev/null
  echo "PVC $PVC créé à $(date -u +%TZ) (2Gi, classe par défaut)"
  echo "## D-7 préparation"
  kubectl create -f "$T/rendu/pod-preparer.json" < /dev/null > /dev/null
  echo "pod $POD_P créé à $(date -u +%TZ)"
  f=$(attendre_fin "$POD_P" 600)
  echo "pod $POD_P : $f à $(date -u +%TZ), sur $(kubectl get pod -n "$NS" "$POD_P" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  journaux "$POD_P" sources entrees assemblage resultat | tee "$T/preparer.log"
  attendu "D-7 préparation : phase" "$f" Succeeded
  l=$T/preparer.log
  mesure "D-7 commit et arbre" "$(compte "$l" "; commit $COMMIT, arbre $ARBRE\$")" 1
  mesure "D-7 fichiers tirés" "$(compte "$l" '^ *fermeture deb : 177 fichiers ; fermeture applicative : 8 fichiers ; packaging : 7 fichiers$')" 1
  mesure "D-7 fermeture confrontée au verrou" "$(compte "$l" '^ *fermeture deb confrontée au verrou : 167 paquets, sha256, taille et chemin identiques, aucun autre fichier dans le pool$')" 1
  mesure "D-7 vendor/" "$(compte "$l" '^ *go version go1.26.10 linux/amd64 : vendor/ reconstitué, 17 fichiers$')" 1
  mesure "D-7 marked" "$(compte "$l" '^ *marked 16.4.1 : integrity conforme au lockfile, 12 membres extraits$')" 1
  mesure "D-7 entrées prêtes" "$(compte "$l" '^ *entrées prêtes : src (41 fichiers), debian (6 fichiers), fermeture deb, verrou$')" 1
  mesure "D-7 verrou des entrées" "$(sed -n 's/^ *verrou des entrées : \([0-9a-f]*\)$/\1/p' "$l")" "$VSHA"
  mesure "D-7 debian/ des entrées = packaging du dépôt" "$(sed -n 's/^ *debian des entrées : \([0-9a-f]*\)$/\1/p' "$l")" "$(cd "$PKG/debian" && find . -type f | sort | xargs sha256sum | sha256sum | cut -c1-64)"
  mesure "D-7 pool des entrées" "$(sed -n 's/^ *pool des entrées : \([0-9]*\) fichiers$/\1/p' "$l")" 167
  mesure "D-7 résultat FERMETURE_DEB_ARTIFACT_INPUTS" "$(sed -n 's/^ *résultat FERMETURE_DEB_ARTIFACT_INPUTS : //p' "$l")" "{\"uri\":\"oci://${FERM%@*}\",\"digest\":\"${FERM#*@}\"}"
  np=$(loki_pod "$POD_P")
  echo "## D-8 construction sous Kata"
  x=$K/construire.log
  kubectl create -f "$T/rendu/pod-construire.json" < /dev/null > /dev/null
  echo "pod $POD_C créé à $(date -u +%TZ)"
  kubectl wait -n "$NS" "pod/$POD_C" --for=condition=Ready --timeout=900s < /dev/null > /dev/null || { echo "KO   pod $POD_C non prêt" >&2; exit 1; }
  echo "images du conteneur (tirage sur le nœud, relevé) : $(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.status.containerStatuses[0].imageID}' < /dev/null)"
  echo "pod prêt à $(date -u +%TZ) sur $(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  mesure "D-8 nœud et runtime" "$(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.spec.nodeName} {.spec.runtimeClassName}' < /dev/null)" "sc-build kata"
  kubectl exec -i -n "$NS" "$POD_C" -- sh -c 'cat > /w/essai-construire.sh' < "$T/rendu/construire.sh"
  attendu "script copié (sha256)" "$(kubectl exec -n "$NS" "$POD_C" -- sha256sum /w/essai-construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/rendu/construire.sh")"
  attendu "écriture de l'UID 1000 dans /workspace/sortie (PVC, sous-chemin image) et /resultats" \
    "$(kubectl exec -n "$NS" "$POD_C" -- sh -c 'echo "uid $(id -u)"; test -w /workspace/sortie && test -w /resultats && echo permise || echo refusée' < /dev/null | paste -sd' ')" "uid 1000 permise"
  echo "### copie de construire-deb dans le pod, de $(date -u +%TZ)"
  # sortie recopiée dans /w/journal-essai, que le PID 1 (tail -F) écrit sur la sortie du conteneur, recueillie par Loki
  timeout 2400 kubectl exec -n "$NS" "$POD_C" -- bash -c 'bash /w/essai-construire.sh 2>&1 | tee -a /w/journal-essai; exit ${PIPESTATUS[0]}' < /dev/null > "$x" 2>&1 || rc=$?
  echo "à $(date -u +%TZ), code $rc"
  sed 's/^/     /' "$x"
  mesure "D-8 témoins réseau en échec" "$(compte "$x" '^témoin .* : échec, code [0-9]* (attendu)$')" 4
  mesure "D-8 fermeture revérifiée" "$(compte "$x" '^fermeture revérifiée contre le verrou : 167 paquets, copiés dans /w/fermeture$')" 1
  mesure "D-8 paquet source" "$(compte "$x" "^paquet source sample-app $VER (SOURCE_DATE_EPOCH $SDE) : sample-app_1.0.0.orig.tar.gz ")" 1
  mesure "D-8 sbuild : code et lignes apt en http(s)" "$(sed -n 's/^sbuild : rc \([0-9]*\) en [0-9]* s ; lignes apt Get, Hit, Ign ou Err en http(s) : \([0-9]*\)$/\1 \2/p' "$x")" "0 0"
  d=$(sed -n 's/^sbuild : rc [0-9]* en \([0-9]*\) s ; .*/\1/p' "$x")
  mesure "D-8 sbuild sous 1800 s (${d:-?} s)" "$([ -n "$d" ] && [ "$d" -lt 1800 ] && echo oui || echo non)" oui
  mesure "D-8 deb produit (nom)" "$(sed -n 's/^deb produit : \([^ ]*\) [0-9a-f]\{64\} ([0-9]* octets)$/\1/p' "$x")" "$DEB"
  m=$(kubectl exec -n "$NS" "$POD_C" -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null || true)
  echo "DIGEST_CONSTRUIT : ${m:-aucun}"
  echo "## D-9 rapatriement sous ${K/#$HOME/~}"
  kubectl exec -n "$NS" "$POD_C" -- bash -c 'cd /w && shopt -s nullglob && tar -cf /w/rapatrie.tar sbuild.out sortie src/*.dsc src/*.orig.tar.gz src/*.debian.tar.xz' < /dev/null 2> "$T/tar.err" \
    || echo "W: archive de rapatriement : $(head -c 300 "$T/tar.err")"
  rapatrier "$POD_C" /w/rapatrie.tar "$K/rapatrie.tar"
  rapatrier "$POD_C" /workspace/sortie/image.tar "$K/image.tar"
  mkdir -p "$K/w"; tar -xf "$K/rapatrie.tar" -C "$K/w" 2> /dev/null || echo "W: extraction de rapatrie.tar incomplète"
  echo "fichiers rapatriés : $(cd "$K/w" && find . -maxdepth 2 \( -type f -o -type l \) | sort | paste -sd' ')"
  deb=$K/w/sortie/$DEB; bld=$K/w/sortie/sample-app_${VER}_amd64.build; bi=$K/w/sortie/sample-app_${VER}_amd64.buildinfo
  echo "## D-10 à D-12 critères du verrou"
  if [ -s "$bi" ] && [ -s "$bld" ]; then
    nv "$VERROU" | grep -vE '^(lib)?fakeroot=' > "$T/ibd-attendu"; ibd_de "$bi" > "$K/ibd.txt"
    comm -3 "$K/ibd.txt" "$T/ibd-attendu" | sed 's/^/  diff ibd | /'
    mesure "D-10 Installed-Build-Depends (nombre, différences avec le verrou hors fakeroot)" "$(wc -l < "$K/ibd.txt") $(comm -3 "$K/ibd.txt" "$T/ibd-attendu" | wc -l)" "165 0"
    nv "$VERROU" > "$T/v"; awk 'NF && !/^#/ {print $1 "=" $2}' "$CHROOT_L" | sort > "$T/chroot"; comm -23 "$T/v" "$T/chroot" > "$T/hors-chroot"
    installes_de "$bld" > "$K/installes.txt"
    comm -3 "$K/installes.txt" "$T/hors-chroot" | sed 's/^/  diff installés | /'
    mesure "D-11 paquets installés au build (nombre, différences avec le verrou hors chroot)" "$(wc -l < "$K/installes.txt") $(comm -3 "$K/installes.txt" "$T/hors-chroot" | wc -l)" "43 0"
    echo "D-11 paquets factices de sbuild (relevé) : $(factices_de "$bld") ; $(grep -E '^Setting up sbuild-build-depends-' "$bld" | sed -E 's/^Setting up ([^ ]+) .*/\1/' | paste -sd' ')"
    mesure "D-12 fakeroot et libfakeroot installés" "$(grep -E '^(lib)?fakeroot=' "$K/installes.txt" | paste -sd' ')" "fakeroot=1.31-1.2 libfakeroot=1.31-1.2"
    mesure "D-12 pseudo, libpseudo installés" "$(grep -cE '^Setting up (lib)?pseudo[ :]' "$bld" || true)" 0
    echo "sections du .build : $(grep -A1 -E '^\+-{78}\+$' "$bld" | grep -E '^\| ' | sed -E 's/^\| ([^|]*[^ |]) +[A-Z][a-z]{2}, .*/\1/' | paste -sd'|')"
  else
    echo "ÉCART D-10 à D-12 : .build ou .buildinfo absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## D-13 et D-14 deb"
  if [ -s "$deb" ]; then
    mesure "D-13 binaire = binaire trixie" "$(bin_de "$deb")" "$BIN_TRIX"
    mesure "D-14 contenu (fichiers) = contenu trixie" "$(contenu_de "$deb")" "$CONTENU_TRIX"
    mesure "D-14 champ Version" "$(dpkg-deb -f "$deb" Version)" "$VER"
    mesure "D-14 deb différent du deb trixie" "$([ "$(sha "$deb")" != "$(sha "$TEM/sample-app_1.0.0-4_amd64.deb")" ] && echo oui || echo non)" oui
    echo "D-14 deb (relevé) : $(sha "$deb") ($(stat -c %s "$deb") octets)"
  else
    echo "ÉCART D-13 et D-14 : deb absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## D-15 artefact"
  if [ -s "$K/image.tar" ]; then
    mkdir -p "$K/image"; tar -xf "$K/image.tar" -C "$K/image"
    f=$(jq -r '.manifests[0].digest' "$K/image/index.json")
    mesure "D-15 manifeste de index.json = DIGEST_CONSTRUIT" "$f" "${m:-aucun}"
    mesure "D-15 blob du manifeste (sha256)" "sha256:$(sha "$K/image/blobs/sha256/${f#sha256:}")" "$f"
    tb=$K/image/blobs/sha256/$(jq -r '.layers[0].digest' "$K/image/blobs/sha256/${f#sha256:}" | cut -d: -f2)
    mesure "D-15 une couche, le deb seul" "$(jq '.layers | length' "$K/image/blobs/sha256/${f#sha256:}") $(tar -tf "$tb")" "1 $DEB"
    mesure "D-15 deb de la couche = deb de sortie" "$(tar -xOf "$tb" "$DEB" | sha256sum | cut -c1-64)" "$( [ -s "$deb" ] && sha "$deb" || echo absent)"
    echo "D_ATTENDU : $f"
  else
    echo "ÉCART D-15 : image.tar absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## D-17 Grafana (comptes)"
  nc=$(loki_pod "$POD_C")
  mesure "D-17 lignes de $POD_P dans Loki (au moins une)" "$([ "$np" != illisible ] && [ "$np" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$np")" "au moins une"
  mesure "D-17 lignes de $POD_C dans Loki (au moins une)" "$([ "$nc" != illisible ] && [ "$nc" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$nc")" "au moins une"
  echo "## D-16 retrait"
  kubectl get taskruns,pipelineruns -n "$NS" -o name < /dev/null | sort > "$T/runs-apres.txt"
  comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | sed 's/^/  apparu pendant le banc : /'
  mesure "D-16 TaskRuns et PipelineRuns apparus pendant le banc" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c . || true)" 0
  retirer; trap nettoyer EXIT
  mesure "D-16 pods et PVC du banc restants" "$(for f in $PODS; do pod_existe "$f" && echo "$f"; done | grep -c . || true) $(kubectl get pvc -n "$NS" "$PVC" --ignore-not-found -o name < /dev/null | grep -c . || true)" "0 0"
  r1=$(ratio); echo "D-17 disque_utilise_ratio (relevé, non jugé) : $r0 → $r1"
  echo "durée du banc : $(( $(date +%s) - t0 )) s"
  mesure "script de construction : code" "$rc" 0
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
  fin banc
}

e=${1:?étape : sec ou banc}
case $e in sec|banc) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
j=$RES/d12-d-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/d/travail -delete
mkdir -p "$T"
{ trap nettoyer EXIT
  echo "# d12-d.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$e"; } 2>&1 | sed -u '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" \
  | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
