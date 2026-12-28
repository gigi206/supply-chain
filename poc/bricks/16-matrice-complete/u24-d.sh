#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon D, envoi 1 : banc de la copie noble de construire-deb (prédictions UD-1 à UD-17 :
# resultats/u24-d-predictions.md). Dérivé de d12-d.sh.
#   sec   hôte seul : copie ubuntu2404/racine-debian13/taches/construire-deb.yaml écrite et jugée (UD-1), témoins des tâches en
#         service par un Zot jetable local (UD-2), témoins de lecture sur l'essai trixie de la 07d (UD-3), verrou et chroot (UD-4),
#         pods rendus sans appel au cluster (UD-5). Accord : celui du 18/11 (lancements locaux). Aucune requête hors de 127.0.0.1.
#   retrait  ACCORD : après P à 0 écart ; archives sur l'hôte (16/u24-r13-b-archives), suppression définitive du seul PipelineRun
#         b-16-u24-r13-builder-1 (uid du journal de B), de ses cinq TaskRuns, de leurs pods et de son volume ; place relue (UD-6).
#   banc  ACCORD : digests relus dans les journaux de P ; garde de place (UD-7) ; volume essai-u24-d (2 Gi), pods nus
#         essai-u24-d-preparer (runc) et essai-u24-d-construire (Kata, privilégié), exec, empreinte du chroot avant le build,
#         rapatriement sous 16/u24-d/banc (gardé pour l'envoi 2), critères UD-8 à UD-17, retrait des trois même en échec.
#   Accord « P et banc de D » : réponse « 1 », 2026-12-28T16:23:26Z (section « Accord demandé » de u24-p-predictions.md).
#   Rien n'est signé ni écrit dans Zot ; aucune VM n'est touchée (u24-p.sh les allume et les éteint). Aucune relance du banc.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-d.sh sec|retrait|banc
#   (journal resultats/u24-d-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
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
J_PP=$RES/u24-p-publier.log
J_PF=$RES/u24-p-fermeture.log
J_L2=$RES/u24-p-predictions.md
J_RJ=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/deb.log
J_A4=$B/07d-deb-go126/resultats/deb-go-4-analyse.log
RB=$B/07d-deb-go126/rejeu-bloc.sh
CG4=$B/07d-deb-go126/construction-go-4.sh
T=$HOME/.cache/supply-chain-poc/16/u24-d/travail    # effacé à la sortie
K=$HOME/.cache/supply-chain-poc/16/u24-d/banc       # sorties rapatriées du banc, gardées pour l'envoi 2
AR=$HOME/.cache/supply-chain-poc/16/u24-r13-b-archives   # archives du retrait, jamais dans git
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
PR_B='b-16-u24-r13-builder-1'
MEM_AUTRES=5500 MEM_MIN=3000   # Mo : autres charges de l'hôte, marge (u24-r13-b.sh)
DISQUE_SEUIL=15360             # Mo libres sur /home
BESOIN_MO=200                  # Mio sur sc-build : volume du banc (u24-d-predictions.md) ; l'image est ajoutée par disque_build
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

# --- lectures communes au retrait et au banc ---
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
precedent() { # fichier étape : journal suivi, égal à HEAD et terminé (la ligne de fin n'est écrite que sans écart)
  attendu "${1##*/} : journal" "$(suivi_git "$1")" "suivi et égal à HEAD"
  attendu "${1##*/} : ligne de fin" "$(grep -c "^# fin de l'étape $2 : " "$1" || true)" 1
}
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) avant $1 : arrêt fermé" >&2; exit 1; }; }
p_terminee() { # P publiée et sans écart ; ses digests, lus dans ses journaux, sont ceux que « sec » a prédits
  local x
  for x in vm-demarrer alloy reprise publier fermeture; do precedent "$RES/u24-p-$x.log" "$x"; done
  attendu "P : écarts de la fermeture" "$(une "écarts" "$J_PF" 's/^écarts : \([0-9]*\)$/\1/p')" 0
  attendu "P : packaging poussé = prédit" "$(une "packaging poussé" "$J_PP" 's/^PACKAGING POUSSÉ : //p')" "$PKGREF"
  attendu "P : fermeture publiée = prédite" "$(une "fermeture publiée" "$J_PF" 's/^OK   UP-12 IMAGE_DIGEST = FERMETURE PRÉDITE : \(sha256:[0-9a-f]\{64\}\)$/\1/p')" "${FERM#*@}"
}
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt:étiquette ou dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
couches() { # dépôt digest étiquette(att|sig) : couches du manifeste sha256-<h>.<étiquette>, 0 si absent
  local m
  if m=$(anon crane manifest "$REG_HOTE/$1:sha256-${2#sha256:}.$3" 2> "$T/crane.err"); then jq '.layers | length' <<< "$m"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo 0
  else echo "KO   $1 .$3 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé dépôt digest fichier : énoncés vérifiés (un JSON par ligne) ; nombre en sortie, « refusée » sinon
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$2@$3" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$4"; grep -c . "$4"
  else : > "$4"; echo refusée; fi
}
graf() { # source expression [instant] : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "${3:-$(date -u +%s)}000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $s == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -q -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression [instant] : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2" "${3:-}")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
prets() { # espace sélecteur : « prêts/total nés-le-plus-tôt » des pods non terminés du sélecteur
  kc get pods -n "$1" -l "$2" -o json | jq -r '[.items[] | select(.metadata.deletionTimestamp == null)] | "\([.[] | select(any(.status.conditions[]?; .type == "Ready" and .status == "True"))] | length)/\(length) \(([.[].metadata.creationTimestamp] | min) // "-")"'
}
SEL_TSA=app=timestamp-authority
SEL_CHAINS=app.kubernetes.io/part-of=tekton-chains,app.kubernetes.io/component=controller
mem_dispo() { awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo; }
home_libre() { stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}'; }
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
jeunesse() { # secondes depuis le dernier démarrage de ce dont dépend le DNS du pod : nœud sc-build Ready, son agent Cilium, CoreDNS ; « non prêt » sinon
  local n p
  n=$(kc get node sc-build -o json | jq -r '[.status.conditions[] | select(.type == "Ready" and .status == "True") | .lastTransitionTime] | join("")')
  p=$(kc get pods -n kube-system -o json | jq -r '
    ([.items[] | select(.metadata.labels["k8s-app"] == "kube-dns" and .metadata.deletionTimestamp == null)]) as $c
    | ([.items[] | select(.metadata.labels["k8s-app"] == "cilium" and .spec.nodeName == "sc-build" and .metadata.deletionTimestamp == null)]) as $a
    | if ($c | length) >= 1 and ($a | length) == 1 and all($c[], $a[]; any(.status.conditions[]?; .type == "Ready" and .status == "True"))
      then [($c[], $a[]) | .status.containerStatuses[].state.running.startedAt // "9999-01-01T00:00:00Z"] | max else "" end')
  [ -n "$n" ] && [ -n "$p" ] || { echo "non prêt"; return; }
  [[ $n > $p ]] && p=$n
  echo $(( $(date -u +%s) - $(date -u -d "$p" +%s) ))
}
disque_build() { # place libre de sc-build, seuil de purge lu dans la configuration du kubelet, images manquantes
  local r cap lib haut maxi nb petite besoin=$BESOIN_MO i m z o reste flou=non
  r=$(kc get --raw /api/v1/nodes/sc-build/proxy/stats/summary < /dev/null | jq -r '[.node.fs, .node.runtime.imageFs] | map(select(. != null)) | min_by(.availableBytes) | "\(.capacityBytes) \(.availableBytes)"')
  r="$r $(kc get --raw /api/v1/nodes/sc-build/proxy/configz < /dev/null | jq -r '.kubeletconfig | "\(.imageGCHighThresholdPercent) \(.nodeStatusMaxImages)"')"
  read -r cap lib haut maxi <<< "$r"
  [[ "$cap $lib $haut $maxi" =~ ^[0-9]+\ [0-9]+\ [0-9]+\ -?[0-9]+$ ]] || { echo "KO   disque ou réglages du kubelet de sc-build illisibles : $r" >&2; exit 1; }
  kc get node sc-build -o json < /dev/null > "$T/noeud.json"
  jq -r '.status.images[].names[]?' "$T/noeud.json" > "$T/images.txt"
  read -r nb petite <<< "$(jq -r '.status.images | "\(length) \(map(.sizeBytes) | min // 0)"' "$T/noeud.json")"
  echo "  images annoncées par le nœud : $nb (borne $maxi) ; la plus petite : $petite octets"
  for i in $IMAGES_BANC; do
    if grep -qF "${i#*@}" "$T/images.txt"; then echo "  image ${i#*/} : présente sur sc-build"; continue; fi
    m=$(anon crane manifest --platform linux/amd64 "$REG_HOTE/${i#*/}")
    # archive et arbre extrait : 2 fois la taille d'une couche non compressée, 4 fois celle d'une couche compressée (majorant choisi)
    z=$(jq '[.layers[] | .size * (if (.mediaType | test("gzip|zstd")) then 4 else 2 end)] | add / 1048576 | ceil' <<< "$m" 2> /dev/null || true)
    o=$(jq '[.layers[].size] | add' <<< "$m" 2> /dev/null || true)
    [[ "$z $o" =~ ^[0-9]+\ [0-9]+$ ]] || { echo "KO   taille de ${i#*/} illisible : rien n'est créé" >&2; exit 1; }
    # liste pleine : le kubelet garde les plus grosses images (à lire comme une hypothèse) ; plus petite que la dernière = présence inconnue
    if [ "$nb" -ge "$maxi" ] && [ "$maxi" -ge 0 ] && [ "$o" -le "$petite" ]; then flou=oui; echo "  image ${i#*/} : liste pleine, présence inconnue, $z Mio ajoutés au besoin"
    else echo "  image ${i#*/} : absente de la liste du nœud, $z Mio ajoutés au besoin"; fi
    besoin=$((besoin + z))
  done
  reste=$(((lib - besoin * 1048576) * 100 / cap))
  echo "sc-build : $((lib / 1048576)) Mio libres sur $((cap / 1048576)) ; besoin $besoin Mio ; resterait $reste % ; purge d'images sous $((100 - haut)) %"
  [ $(((lib - besoin * 1048576) * 100)) -gt $((cap * (100 - haut))) ] || { echo "KO   place de sc-build sous le seuil : rien n'est créé$([ "$flou" = non ] || echo " ; NON CONCLUANT, la présence d'une image n'a pas pu être lue")" >&2; exit 1; }
  echo "OK   place de sc-build"
}

# --- retrait (accord) : b-16-u24-r13-builder-1 seul ---
SIENS='((.metadata.name == $p) or (.metadata.labels["tekton.dev/pipelineRun"] == $p) or any(.metadata.ownerReferences[]?; .uid == $u))'
objets() { # siens|autres (PipelineRuns, TaskRuns, volumes)|pods (étrangers) : « Genre/nom uid », triés ; lecture en échec : arrêt
  local f=$SIENS; case $1 in autres) f="($SIENS | not) and .kind != \"Pod\"" ;; pods) f="($SIENS | not) and .kind == \"Pod\"" ;; esac
  kc get pipelinerun,taskrun,pvc,pod -n "$NS" -o json > "$T/objets.json" || return 1
  jq -r --arg p "$PR_B" --arg u "$UID_B" ".items[] | select($f) | \"\(.kind)/\(.metadata.name) \(.metadata.uid)\"" "$T/objets.json" | sort
}
place_build() { kc get --raw /api/v1/nodes/sc-build/proxy/stats/summary | jq -r '.node.fs.availableBytes / 1048576 | floor'; }
etape_retrait() {
  local x p n a0 a1 pv
  accord
  precedent "$RES/u24-d-sec.log" sec
  valeurs
  UID_B=$(une "uid de $PR_B" "$J_B" 's/^uid du PipelineRun : \([0-9a-f-]\{36\}\)$/\1/p')
  DEPOT_N=${IMG%@*}; DEPOT_N=${DEPOT_N#*/}; MANIF_B=${IMG#*@}
  echo "à retirer : $PR_B, uid $UID_B ; image gardée dans Zot : $DEPOT_N@$MANIF_B"
  p_terminee
  [ ! -e "$AR" ] || { echo "KO   16/u24-r13-b-archives existe déjà : rien n'est écrasé ni retiré" >&2; exit 1; }
  echo "## avant (lectures)"
  attendu "UD-6 TSA et Chains prêtes" "$(prets tsa "$SEL_TSA" | cut -d' ' -f1) $(prets tekton-chains "$SEL_CHAINS" | cut -d' ' -f1)" "1/1 1/1"
  mkdir -p "$AR"
  kc get pipelinerun -n "$NS" "$PR_B" -o json > "$AR/pipelinerun.json"
  attendu "UD-6 $PR_B : uid, signé, terminé" "$(jq -r '"\(.metadata.uid) \(.metadata.annotations["chains.tekton.dev/signed"]) \([.status.conditions[]? | select(.type == "Succeeded") | .status] | join(""))"' "$AR/pipelinerun.json")" "$UID_B true True"
  objets siens > "$T/siens"; objets autres > "$T/autres-avant"; objets pods > "$T/pods-avant"
  sed 's/^/     à retirer : /' "$T/siens"
  attendu "UD-6 objets de $PR_B (genre, nombre)" "$(cut -d/ -f1 "$T/siens" | uniq -c | awk '{print $2 "=" $1}' | paste -sd' ')" "PersistentVolumeClaim=1 PipelineRun=1 Pod=5 TaskRun=5"
  attendu "autres objets de builds lus" "$([ -s "$T/autres-avant" ] && echo oui || echo non)" oui
  echo "autres PipelineRuns, TaskRuns et volumes : $(grep -c . "$T/autres-avant") ; autres pods : $(grep -c . "$T/pods-avant" || true)"
  pv=$(jq -r --arg u "$UID_B" '.items[] | select(.kind == "PersistentVolumeClaim") | select(any(.metadata.ownerReferences[]?; .uid == $u)) | .spec.volumeName' "$T/objets.json")
  echo "volume : $pv, politique de récupération $(kc get pv "$pv" -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')"
  attendu "UD-6 politique de récupération du volume" "$(kc get pv "$pv" -o jsonpath='{.spec.persistentVolumeReclaimPolicy}')" Delete
  echo "## archives sur l'hôte (16/u24-r13-b-archives, jamais dans git)"
  jq -c --arg p "$PR_B" --arg u "$UID_B" "[.items[] | select($SIENS)]" "$T/objets.json" > "$AR/objets.json"
  attendu "archive : objets" "$(jq length "$AR/objets.json")" 12
  for p in $(sed -n 's#^Pod/\([^ ]*\) .*#\1#p' "$T/siens"); do
    kc logs -n "$NS" "$p" --all-containers > "$AR/$p.log" 2> /dev/null
    attendu "archive : journal de $p" "$([ -s "$AR/$p.log" ] && echo "non vide" || echo vide)" "non vide"
  done
  attendu "UD-6 image servie avant" "$(present "$DEPOT_N@$MANIF_B")" "$MANIF_B"
  a0=$(place_build); echo "sc-build : $a0 Mio libres avant"
  [[ "$a0" =~ ^[0-9]+$ ]] || { echo "KO   place de sc-build illisible : rien n'est retiré" >&2; exit 1; }
  attendu "UD-6 uid relu juste avant la suppression" "$(kc get pipelinerun -n "$NS" "$PR_B" -o jsonpath='{.metadata.uid}')" "$UID_B"
  echo "## suppression, à $(date -u +%FT%TZ)"
  kc delete pipelinerun -n "$NS" "$PR_B" --wait=true --timeout=300s || echo "W: suppression non confirmée par la commande ; jugée sur les objets restants"
  for _ in $(seq 60); do objets siens > "$T/siens" || echo illisible > "$T/siens"; x=$(kc get pv "$pv" --ignore-not-found -o name) || x=illisible; [ ! -s "$T/siens" ] && [ -z "$x" ] && break; sleep 5; done
  attendu "UD-6 objets restants de $PR_B et volume" "$(paste -sd' ' "$T/siens")$x" ""
  objets autres > "$T/autres-apres"; objets pods > "$T/pods-apres"
  echo "autres pods de builds disparus (relevé, non jugé) : $(comm -23 "$T/pods-avant" "$T/pods-apres" | paste -sd' ')"
  attendu "UD-6 autres PipelineRuns, TaskRuns et volumes de builds disparus" "$(comm -23 "$T/autres-avant" "$T/autres-apres" | paste -sd' ')" ""
  attendu "UD-6 image toujours servie" "$(present "$DEPOT_N@$MANIF_B")" "$MANIF_B"
  attendu "UD-6 enveloppes de l'image, vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$MANIF_B" "$T/image.json")" 2
  for _ in $(seq 20); do a1=$(place_build) || a1=illisible; [[ "$a1" =~ ^[0-9]+$ ]] && [ $((a1 - a0)) -ge 1250 ] && break; sleep 15; done
  attendu "place de sc-build relue après le retrait" "$([[ "$a1" =~ ^[0-9]+$ ]] && echo oui || echo non)" oui
  n=$((a1 - a0)); echo "sc-build : $a0 puis $a1 Mio libres, soit $n rendus"
  if [ "$n" -ge 1250 ] && [ "$n" -le 1600 ]; then echo "UD-6 place rendue : tenue (entre 1250 et 1600)"; else echo "UD-6 place rendue : NON TENUE (sans arrêt : la garde du banc décide)"; fi
  sans_ecart "la fin"
  fin retrait
}

# --- banc (accord) ---
loki_pod() { local n=0; for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do n=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$1\"}[2h]))"); [ "$n" != illisible ] && [ "$n" -gt 0 ] 2> /dev/null && break; sleep 15; done; echo "$n"; }
etat() { # genre nom : absent | présent | illisible (une lecture en échec ne vaut jamais « absent »)
  local r; r=$(kubectl get "$1" -n "$NS" "$2" --ignore-not-found -o name < /dev/null 2> /dev/null) || { echo illisible; return; }
  [ -n "$r" ] && echo présent || echo absent
}
etats() { printf '%s %s %s' "$(etat pod "$POD_P")" "$(etat pod "$POD_C")" "$(etat pvc "$PVC")"; }
retirer() {
  local p
  for p in $PODS; do kubectl delete pod -n "$NS" "$p" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du pod $p non confirmé"; done
  kubectl delete pvc -n "$NS" "$PVC" --ignore-not-found --wait=true --timeout=300s < /dev/null > /dev/null 2>&1 || echo "W: retrait du PVC non confirmé"
  echo "retrait à $(date -u +%TZ) : $POD_P, $POD_C, volume $PVC : $(etats)"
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
runs() { # « Genre/nom sorte » : un run né de Tekton Triggers porte ses labels, un run lancé à la main n'en porte pas
  kc get taskrun,pipelinerun -n "$NS" -o json | jq -r '.items[] | "\(.kind)/\(.metadata.name) \(if any((.metadata.labels // {}) | keys[]; startswith("triggers.tekton.dev/")) then "déclencheur" else "sans-déclencheur" end)"' | sort
}
compte() { grep -c -- "$2" "$1" || true; }   # fichier motif (fixe, grep de base)
etape_banc() {
  local f x l j rc=0 m t0 r0 r1 np nc d deb bld bi tb
  precedent "$RES/u24-d-sec.log" sec
  precedent "$RES/u24-d-retrait.log" retrait
  attendu "copie de construire-deb" "$(suivi_git "$COP")" "suivi et égal à HEAD"
  [ ! -e "$K" ] || { echo "KO   $K existe (banc déjà joué ?) : le renommer avant de repasser ; rien n'est créé" >&2; exit 1; }
  accord
  valeurs
  p_terminee
  CHROOT_SHA=$(une "chroot avec Go et Node" "$J_B" 's#^ *chroot avec Go et Node amont : sha256 \([0-9a-f]\{64\}\), .*#\1#p')
  IMAGES_BANC="$IMG $(yq '.spec.steps[].image' "$SRC_PR" | sort -u | paste -sd' ')"
  echo "chroot attendu dans l'image : $CHROOT_SHA ; images du banc : $IMAGES_BANC"
  rendre > "$T/rendre.log"; echo "rendu : $(grep -c '^OK' "$T/rendre.log") contrôles OK"
  echo "## UD-7 avant"
  for f in "${IMG#*/}" "${FERM#*/}" "${PKGREF#*/}" "${SOURCES#*/}"; do
    attendu "UD-7 servi en lecture anonyme : ${f%@*}" "$(present "$f")" "${f#*@}"
  done
  attendu "UD-7 deux pods et volume du banc (rien n'est créé sinon)" "$(etats)" "absent absent absent"
  jq -n --arg n "$PVC" '{apiVersion: "v1", kind: "PersistentVolumeClaim", metadata: {name: $n, namespace: "builds", labels: {"essai": "u24-d"}},
    spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}' > "$T/rendu/volume.json"
  echo "politiques réseau en service (lecture seule) :"
  echo "  construction-deb-sans-sortie : $(kubectl get networkpolicy -n "$NS" construction-deb-sans-sortie -o json < /dev/null | jq -c '{selecteur: .spec.podSelector, types: .spec.policyTypes, entrees: (.spec.ingress // [] | length), sorties: (.spec.egress // [] | length)}')"
  echo "  builds-sans-internet : $(kubectl get ciliumnetworkpolicy -n "$NS" builds-sans-internet -o json < /dev/null | jq -c '{selecteur: .spec.endpointSelector, refus: [.spec.egressDeny[]?.toCIDRSet[]? | {cidr, sauf: .except}], defaut: .spec.enableDefaultDeny}')"
  for f in volume pod-preparer pod-construire; do
    kubectl create --dry-run=server -f "$T/rendu/$f.json" < /dev/null > "$T/dry.out" 2>&1 \
      && echo "OK   UD-7 admission (dry-run serveur) : $(jq -r .metadata.name "$T/rendu/$f.json")" \
      || { echo "KO   UD-7 admission refusée (rien n'est créé) : $(jq -r .metadata.name "$T/rendu/$f.json") : $(head -c 400 "$T/dry.out")" >&2; exit 1; }
  done
  runs > "$T/runs-avant.txt"
  r0=$(ratio); echo "disque_utilise_ratio avant : $r0"
  echo "## UD-7 gardes, juste avant la création"
  disque_build
  for _ in $(seq 60); do j=$(jeunesse); [ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && break; sleep 10; done
  attendu "sc-build, son agent Cilium et CoreDNS prêts depuis 300 s au moins ($j s)" "$([ "$j" != "non prêt" ] && [ "$j" -ge 300 ] && echo oui || echo non)" oui
  seuils 0
  mkdir -p "$K"
  t0=$(date +%s)
  trap 'retirer; nettoyer' EXIT
  kubectl create -f "$T/rendu/volume.json" < /dev/null > /dev/null
  echo "PVC $PVC créé à $(date -u +%TZ) (2Gi, classe par défaut)"
  echo "## UD-8 préparation"
  kubectl create -f "$T/rendu/pod-preparer.json" < /dev/null > /dev/null
  echo "pod $POD_P créé à $(date -u +%TZ)"
  f=$(attendre_fin "$POD_P" 600)
  echo "pod $POD_P : $f à $(date -u +%TZ), sur $(kubectl get pod -n "$NS" "$POD_P" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  journaux "$POD_P" sources entrees assemblage resultat | tee "$T/preparer.log"
  attendu "UD-8 préparation : phase" "$f" Succeeded
  l=$T/preparer.log
  mesure "UD-8 commit et arbre" "$(compte "$l" "; commit $COMMIT, arbre $ARBRE\$")" 1
  mesure "UD-8 fichiers tirés" "$(compte "$l" "^ *fermeture deb : $NF fichiers ; fermeture applicative : 8 fichiers ; packaging : 7 fichiers\$")" 1
  mesure "UD-8 fermeture confrontée au verrou" "$(compte "$l" '^ *fermeture deb confrontée au verrou : 152 paquets, sha256, taille et chemin identiques, aucun autre fichier dans le pool$')" 1
  mesure "UD-8 vendor/" "$(compte "$l" '^ *go version go1.26.10 linux/amd64 : vendor/ reconstitué, 17 fichiers$')" 1
  mesure "UD-8 marked" "$(compte "$l" '^ *marked 16.4.1 : integrity conforme au lockfile, 12 membres extraits$')" 1
  mesure "UD-8 entrées prêtes" "$(compte "$l" '^ *entrées prêtes : src (41 fichiers), debian (6 fichiers), fermeture deb, verrou$')" 1
  mesure "UD-8 verrou des entrées" "$(sed -n 's/^ *verrou des entrées : \([0-9a-f]*\)$/\1/p' "$l")" "$VSHA"
  mesure "UD-8 debian/ des entrées = packaging du dépôt" "$(sed -n 's/^ *debian des entrées : \([0-9a-f]*\)$/\1/p' "$l")" "$(cd "$PKG/debian" && find . -type f | sort | xargs sha256sum | sha256sum | cut -c1-64)"
  mesure "UD-8 pool des entrées" "$(sed -n 's/^ *pool des entrées : \([0-9]*\) fichiers$/\1/p' "$l")" 152
  mesure "UD-8 résultat FERMETURE_DEB_ARTIFACT_INPUTS" "$(sed -n 's/^ *résultat FERMETURE_DEB_ARTIFACT_INPUTS : //p' "$l")" "{\"uri\":\"oci://${FERM%@*}\",\"digest\":\"${FERM#*@}\"}"
  np=$(loki_pod "$POD_P")
  echo "## UD-9 construction sous Kata"
  x=$K/construire.log
  kubectl create -f "$T/rendu/pod-construire.json" < /dev/null > /dev/null
  echo "pod $POD_C créé à $(date -u +%TZ)"
  kubectl wait -n "$NS" "pod/$POD_C" --for=condition=Ready --timeout=900s < /dev/null > /dev/null || { echo "KO   pod $POD_C non prêt" >&2; exit 1; }
  echo "images du conteneur (tirage sur le nœud, relevé) : $(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.status.containerStatuses[0].imageID}' < /dev/null)"
  echo "pod prêt à $(date -u +%TZ) sur $(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  mesure "UD-9 nœud et runtime" "$(kubectl get pod -n "$NS" "$POD_C" -o jsonpath='{.spec.nodeName} {.spec.runtimeClassName}' < /dev/null)" "sc-build kata"
  kubectl exec -i -n "$NS" "$POD_C" -- sh -c 'cat > /w/essai-construire.sh' < "$T/rendu/construire.sh"
  attendu "script copié (sha256)" "$(kubectl exec -n "$NS" "$POD_C" -- sha256sum /w/essai-construire.sh < /dev/null | cut -c1-64)" "$(sha "$T/rendu/construire.sh")"
  attendu "écriture de l'UID 1000 dans /workspace/sortie (PVC, sous-chemin image) et /resultats" \
    "$(kubectl exec -n "$NS" "$POD_C" -- sh -c 'echo "uid $(id -u)"; test -w /workspace/sortie && test -w /resultats && echo permise || echo refusée' < /dev/null | paste -sd' ')" "uid 1000 permise"
  attendu "UD-9 chroot noble dans l'image du pod = essai local et B (arrêt fermé)" "$(kubectl exec -n "$NS" "$POD_C" -- sha256sum /opt/sbuild/noble-amd64.tar < /dev/null | cut -c1-64)" "$CHROOT_SHA"
  echo "### copie de construire-deb dans le pod, de $(date -u +%TZ)"
  # sortie recopiée dans /w/journal-essai, que le PID 1 (tail -F) écrit sur la sortie du conteneur, recueillie par Loki
  timeout 2400 kubectl exec -n "$NS" "$POD_C" -- bash -c 'bash /w/essai-construire.sh 2>&1 | tee -a /w/journal-essai; exit ${PIPESTATUS[0]}' < /dev/null > "$x" 2>&1 || rc=$?
  echo "à $(date -u +%TZ), code $rc"
  sed 's/^/     /' "$x"
  mesure "UD-9 témoins réseau en échec" "$(compte "$x" '^témoin .* : échec, code [0-9]* (attendu)$')" 4
  mesure "UD-9 fermeture revérifiée" "$(compte "$x" '^fermeture revérifiée contre le verrou : 152 paquets, copiés dans /w/fermeture$')" 1
  mesure "UD-9 paquet source" "$(compte "$x" "^paquet source sample-app $VER (SOURCE_DATE_EPOCH $SDE) : sample-app_1.0.0.orig.tar.gz ")" 1
  mesure "UD-9 sbuild : code et lignes apt en http(s)" "$(sed -n 's/^sbuild : rc \([0-9]*\) en [0-9]* s ; lignes apt Get, Hit, Ign ou Err en http(s) : \([0-9]*\)$/\1 \2/p' "$x")" "0 0"
  d=$(sed -n 's/^sbuild : rc [0-9]* en \([0-9]*\) s ; .*/\1/p' "$x")
  mesure "UD-9 sbuild sous 1800 s (${d:-?} s)" "$([ -n "$d" ] && [ "$d" -lt 1800 ] && echo oui || echo non)" oui
  mesure "UD-9 deb produit (nom)" "$(sed -n 's/^deb produit : \([^ ]*\) [0-9a-f]\{64\} ([0-9]* octets)$/\1/p' "$x")" "$DEB"
  m=$(kubectl exec -n "$NS" "$POD_C" -- cat /resultats/DIGEST_CONSTRUIT < /dev/null 2> /dev/null || true)
  echo "DIGEST_CONSTRUIT : ${m:-aucun}"
  echo "## UD-9 rapatriement sous ${K/#$HOME/~}"
  kubectl exec -n "$NS" "$POD_C" -- bash -c 'cd /w && shopt -s nullglob && tar -cf /w/rapatrie.tar sbuild.out sortie src/*.dsc src/*.orig.tar.gz src/*.debian.tar.xz' < /dev/null 2> "$T/tar.err" \
    || echo "W: archive de rapatriement : $(head -c 300 "$T/tar.err")"
  rapatrier "$POD_C" /w/rapatrie.tar "$K/rapatrie.tar"
  rapatrier "$POD_C" /workspace/sortie/image.tar "$K/image.tar"
  mkdir -p "$K/w"; tar -xf "$K/rapatrie.tar" -C "$K/w" 2> /dev/null || echo "W: extraction de rapatrie.tar incomplète"
  echo "fichiers rapatriés : $(cd "$K/w" && find . -maxdepth 2 \( -type f -o -type l \) | sort | paste -sd' ')"
  deb=$K/w/sortie/$DEB; bld=$K/w/sortie/sample-app_${VER}_amd64.build; bi=$K/w/sortie/sample-app_${VER}_amd64.buildinfo
  echo "## UD-10 à UD-11 critères du verrou"
  if [ -s "$bi" ] && [ -s "$bld" ]; then
    nv "$VERROU" | grep -vE '^(lib)?fakeroot=' > "$T/ibd-attendu"; ibd_de "$bi" > "$K/ibd.txt"
    comm -3 "$K/ibd.txt" "$T/ibd-attendu" | sed 's/^/  diff ibd | /'
    mesure "UD-10 Installed-Build-Depends (nombre, différences avec le verrou hors fakeroot)" "$(wc -l < "$K/ibd.txt") $(comm -3 "$K/ibd.txt" "$T/ibd-attendu" | wc -l)" "150 0"
    nv "$VERROU" > "$T/v"; awk 'NF && !/^#/ {print $1 "=" $2}' "$CHROOT_L" | sort > "$T/chroot"; comm -23 "$T/v" "$T/chroot" > "$T/hors-chroot"
    installes_de "$bld" > "$K/installes.txt"
    comm -3 "$K/installes.txt" "$T/hors-chroot" | sed 's/^/  diff installés | /'
    mesure "UD-11 paquets installés au build (nombre, différences avec le verrou hors chroot)" "$(wc -l < "$K/installes.txt") $(comm -3 "$K/installes.txt" "$T/hors-chroot" | wc -l)" "34 0"
    echo "UD-11 paquets factices de sbuild (relevé) : $(factices_de "$bld") ; $(grep -E '^Setting up sbuild-build-depends-' "$bld" | sed -E 's/^Setting up ([^ ]+) .*/\1/' | paste -sd' ')"
    mesure "UD-11 fakeroot et libfakeroot installés" "$(grep -E '^(lib)?fakeroot=' "$K/installes.txt" | paste -sd' ')" "fakeroot=1.33-1 libfakeroot=1.33-1"
    mesure "UD-11 pseudo, libpseudo installés" "$(grep -cE '^Setting up (lib)?pseudo[ :]' "$bld" || true)" 0
    echo "sections du .build : $(grep -A1 -E '^\+-{78}\+$' "$bld" | grep -E '^\| ' | sed -E 's/^\| ([^|]*[^ |]) +[A-Z][a-z]{2}, .*/\1/' | paste -sd'|')"
    echo "relevé (non jugé) : Build-Origin $(sed -n 's/^Build-Origin: //p' "$bi") ; Build-Tainted-By $(awk '/^Build-Tainted-By:/ {b = 1; next} b && /^[^ ]/ {b = 0} b {print $1}' "$bi" | paste -sd' ')"
  else
    echo "ÉCART UD-10 à UD-11 : .build ou .buildinfo absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## UD-13 et UD-14 deb"
  if [ -s "$deb" ]; then
    mesure "UD-13 binaire = binaire trixie" "$(bin_de "$deb")" "$BIN_TRIX"
    mesure "UD-12 membres du deb" "$(membres_de "$deb")" "debian-binary control.tar.xz data.tar.xz"
    mesure "UD-14 contenu (fichiers) = contenu trixie" "$(contenu_de "$deb")" "$CONTENU_TRIX"
    mesure "UD-14 champ Version" "$(dpkg-deb -f "$deb" Version)" "$VER"
    mesure "UD-14 deb différent du deb trixie" "$([ "$(sha "$deb")" != "$(sha "$TEM/sample-app_1.0.0-4_amd64.deb")" ] && echo oui || echo non)" oui
    echo "UD-14 deb (relevé) : $(sha "$deb") ($(stat -c %s "$deb") octets)"
  else
    echo "ÉCART UD-13 et UD-14 : deb absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## UD-15 artefact"
  if [ -s "$K/image.tar" ]; then
    mkdir -p "$K/image"; tar -xf "$K/image.tar" -C "$K/image"
    f=$(jq -r '.manifests[0].digest' "$K/image/index.json")
    mesure "UD-15 manifeste de index.json = DIGEST_CONSTRUIT" "$f" "${m:-aucun}"
    mesure "UD-15 blob du manifeste (sha256)" "sha256:$(sha "$K/image/blobs/sha256/${f#sha256:}")" "$f"
    tb=$K/image/blobs/sha256/$(jq -r '.layers[0].digest' "$K/image/blobs/sha256/${f#sha256:}" | cut -d: -f2)
    mesure "UD-15 une couche, le deb seul" "$(jq '.layers | length' "$K/image/blobs/sha256/${f#sha256:}") $(tar -tf "$tb")" "1 $DEB"
    mesure "UD-15 deb de la couche = deb de sortie" "$(tar -xOf "$tb" "$DEB" | sha256sum | cut -c1-64)" "$( [ -s "$deb" ] && sha "$deb" || echo absent)"
    echo "D_ATTENDU : $f"
  else
    echo "ÉCART UD-15 : image.tar absent"; ECARTS=$((ECARTS + 1))
  fi
  echo "## UD-17 Grafana (comptes)"
  nc=$(loki_pod "$POD_C")
  mesure "UD-17 lignes de $POD_P dans Loki (au moins une)" "$([ "$np" != illisible ] && [ "$np" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$np")" "au moins une"
  mesure "UD-17 lignes de $POD_C dans Loki (au moins une)" "$([ "$nc" != illisible ] && [ "$nc" -gt 0 ] 2> /dev/null && echo "au moins une" || echo "$nc")" "au moins une"
  echo "## UD-16 retrait"
  runs > "$T/runs-apres.txt" || echo "illisible sans-déclencheur" > "$T/runs-apres.txt"
  comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | sed 's/^/  apparu pendant le banc : /'
  mesure "UD-16 TaskRuns et PipelineRuns apparus, hors déclencheur (rattrapage des CronJobs)" "$(comm -13 "$T/runs-avant.txt" "$T/runs-apres.txt" | grep -c ' sans-déclencheur$' || true)" 0
  retirer; trap nettoyer EXIT
  mesure "UD-16 deux pods et volume du banc" "$(etats)" "absent absent absent"
  r1=$(ratio); echo "UD-17 disque_utilise_ratio (relevé, non jugé) : $r0 → $r1"
  echo "durée du banc : $(( $(date +%s) - t0 )) s"
  mesure "script de construction : code" "$rc" 0
  echo "écarts : $ECARTS"
  sans_ecart "la fin"
  fin banc
}

e=${1:?étape : sec, retrait ou banc}
case $e in sec|retrait|banc) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac
j=$RES/u24-d-$e.log
[ ! -e "$j" ] || { echo "journal de premier passage présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
exec 9> "$HOME/.cache/supply-chain-poc/16/u24-p-d.verrou"   # une seule étape à la fois, P et D confondus
flock -n 9 || { echo "KO   une autre étape de u24-p.sh ou de u24-d.sh tourne : rien n'est touché" >&2; exit 1; }
[ ! -e "$T" ] || find ~/.cache/supply-chain-poc/16/u24-d/travail -delete
mkdir -p "$T/anonyme"; echo '{}' > "$T/anonyme/config.json"
{ trap nettoyer EXIT
  echo "# u24-d.sh $e, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$e"; } 2>&1 | sed -u '/jeton\|token/I c\[ligne masquée : motif jeton|token]' | sed -u "s#$HOME#~#g" | sed -u "s#${REG_HOTE%:*}#[adresse du registre]#g" \
  | sed -u -E 's#192\.168\.[0-9]+\.[0-9]+#[adresse privée]#g' | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
