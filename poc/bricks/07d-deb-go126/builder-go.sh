#!/usr/bin/env bash
# Brique 07d, étape 4 de la carte : tâches de la variante Go amont de builder-sbuild (dossier builder/), essayées avant toute
# signature (processus allégé : pod d'essai avant signature de toute tâche neuve). Gabarits de la 06 inchangés.
#   prealables       hôte seul : gabarits rendus, sans variable restante ; construire-builder 07d = gabarit de la 06 plus des
#                    lignes ajoutées seulement (aucune retirée ni modifiée) ; syntaxe des scripts ; variables Tekton attendues
#   essai-tirer      cluster, deux pods runc restreints (étiquette tekton.dev/task=preparer-builder, donc builds-sans-internet) :
#                    script de preparer-builder, archive tirée de Zot par digest (lecture anonyme), résultat et fichier relus ;
#                    témoin négatif : même script avec un sha256 faux, échec attendu
#   essai-construire cluster, un pod Kata privilégié root (étiquette tekton.dev/task=construire-builder, image amorce, comme la
#                    tâche) : chroot de l'image de builder en service (749d746c) copié par un initContainer, archive Go copiée
#                    de l'hôte ; contrôle de l'archive, ajout de Go et couche du chroot pris dans le gabarit rendu ; mmdebstrap
#                    n'est pas rejoué (miroir absent de l'hôte ; inchangé depuis la 06, reproduit deux fois en S4a)
#   signer           hôte seul, ACCORD NOMMÉ (ACCORD='<réponse>' recopiée au journal) : les deux tâches rendues signées par la clé
#                    des tâches (lue par tkn, jamais affichée), comme signer-publier-essai.sh (07c) ; signature vérifiée par la clé
#                    publique, témoin négatif (copie altérée) ; contenu signé = gabarit rendu ; digest des bundles prédit dans un
#                    Zot JETABLE (127.0.0.1:5077), méthode validée par le témoin construire-builder de la 06 (746c2e11, liste
#                    revue) ; signatures versionnées (builder/<tâche>.signee.yaml) écrites seulement sans écart, jamais refaites
#   repetition       hôte seul, sans la clé privée : contrôles de signer (sauf tkn task sign) sur la paire de la 06 (gabarit rendu
#                    et signature versionnée), Zot jetable compris
#   bundles          ÉCRITURE dans le vrai Zot (compte poc-ecriture), ACCORD NOMMÉ : bundles des signatures versionnées sous
#                    tekton/tasks/<tâche>:07d, deux poussées, digest égal au digest prédit ; références à ajouter à la main à la
#                    liste revue (politique/porte/taches.yml, 08) après revue du propriétaire
# essai-tirer et essai-construire n'écrivent rien dans Zot ; aucun objet du cluster ne reste (pods supprimés, même en cas d'échec).
# Prédictions : resultats/builder-go-predictions.md.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/builder-go.sh <étape>   (journal : resultats/builder-go-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, W, OUTILS, OUTILS_DIGEST, KUBECONFIG
R=$h/resultats
G=$h/builder
B06=$h/../06-deb-sbuild/builder
T=$HOME/.cache/supply-chain-poc/07d/builder-go
AMORCE=$REG/amont/library/debian@sha256:7378260c0a098d27ac206225db5e7d92b8c7c84ea7afccc86eeb513756bbd392   # s4a.sh
OUTILS_IMAGE=$REG/$OUTILS@$OUTILS_DIGEST   # s4d.sh (étape entrees de preparer-deb)
BUILDER=$REG/builds/builders/sbuild-debian13@sha256:749d746cc9e1a9cfa8c80feac8ff68eae96bd6752c73ae9e46b304c38ad0c590   # S4a, en service
GO=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec   # go.dev (07c) ; .asc vérifié (07d)
GO_ARCHIVE=$REG/entrees/builders/go@sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399   # entree-go-publier.log
L1=999a0ae4593639e7a46e9290911151704588b9086a625d1659f0d35c397bd242; S1=287874560   # couche racine de 749d746c (s4a-pipeline.log)
LIMITES='{"cpu": "2", "memory": "6Gi"}'
MORCEAU_MIO=64
ECARTS=0
mkdir -p "$T" "$R"
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
pod_retirer() { kubectl delete pod -n builds "$1" --ignore-not-found --wait=false < /dev/null > /dev/null; echo "pod $1 supprimé"; }
copier_pod() { # pod fichier-hôte chemin-pod : morceaux de 64 Mio (s3.sh, s4d.sh), taille après chaque morceau, sha256 final
  local n i k e m=$((MORCEAU_MIO * 1048576)) nb
  n=$(stat -c %s "$2"); nb=$(( (n + m - 1) / m )); [ "$nb" -gt 0 ] || nb=1
  kubectl exec -n builds "$1" -- sh -c ": > $3" < /dev/null
  for ((i = 0; i < nb; i++)); do
    k=$(( n - i * m < m ? n - i * m : m ))
    dd if="$2" bs=1M skip=$((i * MORCEAU_MIO)) count=$MORCEAU_MIO status=none \
      | timeout 120 kubectl exec -i -n builds "$1" -- sh -c "head -c $k >> $3" \
      || { pod_retirer "$1"; echo "KO   copie de ${2##*/}, morceau $((i + 1)) sur $nb" >&2; exit 1; }
    e=$(kubectl exec -n builds "$1" -- stat -c %s "$3" < /dev/null)
    [ "$e" = "$(( i * m + k ))" ] || { pod_retirer "$1"; echo "KO   copie de ${2##*/} : $e octets" >&2; exit 1; }
  done
  e=$(kubectl exec -n builds "$1" -- sha256sum "$3" < /dev/null | cut -c1-64)
  [ "$e" = "$(sha "$2")" ] && echo "OK   copie de ${2##*/} : $n octets en $nb morceau(x), sha256 conforme" \
    || { pod_retirer "$1"; echo "KO   copie de ${2##*/} : sha256 $e" >&2; exit 1; }
}
rendre() { # gabarits rendus dans $T
  sed -e "s#@AMORCE@#$AMORCE#g" "$G/construire-builder.yaml" > "$T/construire-builder.yaml"
  sed -e "s#@AMORCE@#$AMORCE#g" "$B06/construire-builder.yaml" > "$T/construire-builder-06.yaml"
  sed -e "s#@OUTILS@#$OUTILS_IMAGE#g" "$G/preparer-builder.yaml" > "$T/preparer-builder.yaml"
}
CLE=$S/taches.key   # jamais lue ni affichée : passée à tkn
PUB=$P/taches.pub
ZJ=127.0.0.1:5077
TACHES="preparer-builder construire-builder"
script_etape() { yq ".spec.steps[] | select(.name == \"$2\") | .script" "$1"; }
vars_tekton() { grep -o '\$(\(params\|workspaces\|results\)\.[^)]*)' "$1" | sort -u | paste -sd' '; }

etape_prealables() {
  local f d
  rendre
  for f in construire-builder preparer-builder; do
    attendu "$f : aucune variable @…@ restante hors commentaires" "$(grep -n '@[A-Z_]*@' "$T/$f.yaml" | grep -vc '^[0-9]*:#' || true)" 0
    attendu "$f : YAML lisible" "$(yq '.kind + " " + .metadata.name' "$T/$f.yaml")" "Task $f"
  done
  d=$(diff "$T/construire-builder-06.yaml" "$T/construire-builder.yaml" || true)
  attendu "construire-builder 07d : lignes de la 06 retirées ou modifiées" "$(grep -c '^<' <<< "$d" || true)" 0
  echo "construire-builder 07d : $(grep -c '^>' <<< "$d") lignes ajoutées en $(grep -c '^[0-9]' <<< "$d") blocs"
  grep '^[0-9]' <<< "$d" | sed 's/^/     bloc /'
  attendu "construire-builder : paramètres" "$(yq '[.spec.params[].name] | join(" ")' "$T/construire-builder.yaml")" "instantane inrelease liste amorce sde inclure go-sha256"
  attendu "construire-builder : workspaces (lecture seule)" "$(yq '[.spec.workspaces[] | .name + "=" + ((.readOnly // false) | tostring)] | join(" ")' "$T/construire-builder.yaml")" "entrees=true go=true sortie=false"
  attendu "construire-builder : nom inchangé (sélection de builder-sans-sortie)" "$(yq '.metadata.name' "$T/construire-builder.yaml")" construire-builder
  script_etape "$T/construire-builder.yaml" construire > "$T/construire.sh"
  script_etape "$T/preparer-builder.yaml" tirer > "$T/tirer.sh"
  attendu "construire-builder : syntaxe bash du script" "$(bash -n "$T/construire.sh" 2>&1 && echo OK)" OK
  attendu "preparer-builder : syntaxe sh du script" "$(sh -n "$T/tirer.sh" 2>&1 && echo OK)" OK
  attendu "construire-builder : variables Tekton du script" "$(vars_tekton "$T/construire.sh")" \
    '$(results.DIGEST_CONSTRUIT.path) $(workspaces.entrees.path) $(workspaces.go.path) $(workspaces.sortie.path)'
  attendu "preparer-builder : variables Tekton du script" "$(vars_tekton "$T/tirer.sh")" '$(results.GO_ARCHIVE_ARTIFACT_INPUTS.path) $(workspaces.sortie.path)'
  attendu "construire-builder : GO_SHA256 lu du paramètre go-sha256" "$(yq '.spec.steps[0].env[] | select(.name == "GO_SHA256") | .value' "$T/construire-builder.yaml")" '$(params.go-sha256)'
  attendu "preparer-builder : image de l'étape" "$(yq '.spec.steps[0].image' "$T/preparer-builder.yaml")" "$OUTILS_IMAGE"
  # corrigé le 26/11/2026 après le premier passage (builder-go-prealables-1.log : attendu de 13 caractères contre une coupe à 12,
  # gabarit non en cause) : la ligne du sha256 du chroot suit immédiatement la marque de fin de l'ajout
  local fin csha
  fin=$(grep -n '^# --- 07d, ajout de Go amont au chroot : fin' "$T/construire.sh" | cut -d: -f1)
  csha=$(grep -n '^c=\$(sha256sum < /w/chroot.tar' "$T/construire.sh" | cut -d: -f1)
  attendu "construire-builder : ajout de Go juste avant le sha256 du chroot (lignes)" "$fin+1" "$((csha - 1))+1"
  attendu "construire-builder : options de tar -r égales au banc" \
    "$(grep -c -- "--owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf" "$T/construire.sh")" \
    "$(grep -c -- "--owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf" "$h/banc-pod.sh")"
  echo "gabarits rendus : construire-builder $(sha "$T/construire-builder.yaml"), preparer-builder $(sha "$T/preparer-builder.yaml")"
}

pod_tirer() { # nom sha256-passé : pod runc avec le script de preparer-builder ; phase finale dans $T/<nom>/phase
  local p=$1 x=$T/$1 r=""
  rm -rf "$x"; mkdir -p "$x"
  sed -e 's#\$(workspaces.sortie.path)#/workspace/sortie#g' -e 's#\$(results\.\([A-Z_-]*\)\.path)#/resultats/\1#g' "$T/tirer.sh" > "$x/tirer.sh"
  attendu "$p : variables Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\)\.' "$x/tirer.sh" || true)" 0
  jq -n --arg n "$p" --arg oi "$OUTILS_IMAGE" --arg ga "$GO_ARCHIVE" --arg gs "$2" --rawfile s "$x/tirer.sh" '
    {runAsUser: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | [{name: "ca-poc", mountPath: "/etc/ca-poc", readOnly: true}, {name: "tmp", mountPath: "/tmp"},
       {name: "sortie", mountPath: "/workspace/sortie"}, {name: "resultats", mountPath: "/resultats"}] as $vm
    | {requests: {cpu: "100m", memory: "128Mi"}, limits: {cpu: "1", memory: "1Gi"}} as $res
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "preparer-builder"}},
      spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
        tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
        securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
        volumes: [{name: "ca-poc", configMap: {name: "ca-poc"}}, {name: "tmp", emptyDir: {}}, {name: "sortie", emptyDir: {}}, {name: "resultats", emptyDir: {}}],
        initContainers: [{name: "tirer", image: $oi, command: ["/busybox/sh", "-c", $s],
          env: [{name: "GO_ARCHIVE", value: $ga}, {name: "GO_SHA256", value: $gs}], securityContext: $sc, volumeMounts: $vm, resources: $res}],
        containers: [{name: "liste", image: $oi, securityContext: $sc, volumeMounts: $vm, resources: $res,
          command: ["/busybox/sh", "-c", "set -eu; for f in /resultats/*; do echo \"résultat ${f##*/} : $(cat \"$f\")\"; done; cd /workspace/sortie; find . | sort; find . -type f | xargs sha256sum; find . -type f | xargs stat -c \"%s %a %n\""]}]}}' > "$x/pod.json"
  kubectl delete pod -n builds "$p" --ignore-not-found --wait=true < /dev/null > /dev/null
  kubectl create -f "$x/pod.json" < /dev/null > /dev/null
  echo "pod $p créé à $(date -u +%H:%M:%S)"
  for _ in $(seq 150); do
    r=$(kubectl get pod -n builds "$p" -o jsonpath='{.status.phase}' < /dev/null)
    case $r in Succeeded|Failed) break ;; esac; sleep 2
  done
  echo "pod $p : $r à $(date -u +%H:%M:%S), sur $(kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null)"
  for c in tirer liste; do
    kubectl logs -n builds "$p" -c "$c" < /dev/null 2>&1 | grep -viE 'jeton|token' > "$x/$c.log" || true
    echo "### $c (code $(kubectl get pod -n builds "$p" -o json < /dev/null | jq -r --arg c "$c" '[.status.initContainerStatuses[]?, .status.containerStatuses[]?] | map(select(.name == $c)) | .[0].state.terminated.exitCode // "-"'))"
    sed 's/^/     /' "$x/$c.log"
  done
  pod_retirer "$p"
  echo "$r" > "$x/phase"
}

etape_essai_tirer() {
  local r x
  [ -s "$T/tirer.sh" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  trap 'kubectl delete pod -n builds essai-07d-tirer essai-07d-tirer-faux --ignore-not-found --wait=false < /dev/null > /dev/null 2>&1 || true' EXIT
  pod_tirer essai-07d-tirer "$GO_SHA"
  x=$T/essai-07d-tirer
  attendu "pod d'essai de preparer-builder" "$(cat "$x/phase")" Succeeded
  attendu "résultat GO_ARCHIVE_ARTIFACT_INPUTS" "$(sed -n 's/^résultat GO_ARCHIVE_ARTIFACT_INPUTS : //p' "$x/liste.log")" \
    "{\"uri\":\"oci://${GO_ARCHIVE%@*}\",\"digest\":\"${GO_ARCHIVE#*@}\"}"
  attendu "workspace : objets écrits" "$(grep -c '^\./' "$x/liste.log")" 2
  attendu "workspace : archive et son sha256" "$(grep '^[0-9a-f]\{64\} ' "$x/liste.log" | tr -s ' ')" "$GO_SHA ./go/go1.26.11.linux-amd64.tar.gz"
  attendu "workspace : taille de l'archive" "$(awk '$3 == "./go/go1.26.11.linux-amd64.tar.gz" {print $1}' "$x/liste.log")" "$(stat -c %s "$GO")"
  echo "workspace : mode de l'archive $(awk '$3 == "./go/go1.26.11.linux-amd64.tar.gz" {print $2}' "$x/liste.log")"
  # Témoin négatif : sha256 faux (le premier chiffre changé), refus attendu avant tout résultat
  pod_tirer essai-07d-tirer-faux "0${GO_SHA:1}"
  x=$T/essai-07d-tirer-faux
  attendu "témoin négatif (sha256 faux) : pod en échec" "$(cat "$x/phase")" Failed
  attendu "témoin négatif : message de refus" "$(grep -c "^archive différente du sha256 fixé par la pipeline$" "$x/tirer.log")" 1
  attendu "témoin négatif : aucun résultat écrit" "$(grep -c '^résultat ' "$x/liste.log" || true)" 0
}

etape_essai_construire() {
  local p=essai-07d-construire x=$T/essai-construire rc=0 l2 s2 cfg man
  [ -s "$T/construire.sh" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  rm -rf "$x"; mkdir -p "$x"
  # Script d'essai : morceaux du script de la tâche (gabarit rendu), entre les marques de la 07d, puis la couche du chroot ; le
  # workspace go est un emptyDir écrit par la copie : sa lecture seule n'est pas testée ici (elle l'est dans la pipeline)
  { echo '#!/bin/bash'; echo 'set -euo pipefail'; echo 'export LC_ALL=C'; echo 'umask 022'
    echo "GO_SHA256=$GO_SHA"
    echo 'pic() { echo "tmpfs /w : $(du -sm /w | cut -f1) Mo ($1)"; }'
    sed -n '/^# --- 07d, contrôle de l.archive Go amont : début/,/^# --- 07d, contrôle de l.archive Go amont : fin/p' "$T/construire.sh"
    sed -n '/^# --- 07d, ajout de Go amont au chroot : début/,/^# --- 07d, ajout de Go amont au chroot : fin/p' "$T/construire.sh"
    sed -n '/^c=\$(sha256sum < \/w\/chroot.tar/,/^rm -rf \/w\/cc$/p' "$T/construire.sh"
    echo 'echo "couche du chroot : sha256 $(sha256sum < /w/couche-chroot.tar | cut -c1-64), $(stat -c %s /w/couche-chroot.tar) octets ; chroot intérieur $c"'
    echo 'echo "arbre Go retiré : $(test -e /w/arbre-go && echo non || echo oui) ; contenu de /w : $(ls /w | paste -sd" ")"'
    echo 'echo "memory.peak du cgroup : $(cat /sys/fs/cgroup/memory.peak 2> /dev/null || echo absent)"'
  } | sed -e 's#^! touch "\$g/.ecriture".*#echo "(essai : lecture seule du workspace go non testée)"#' -e 's#\$(workspaces.go.path)#/g#g' > "$x/essai.sh"
  attendu "script d'essai : variables Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\)\.' "$x/essai.sh" || true)" 0
  attendu "script d'essai : syntaxe bash" "$(bash -n "$x/essai.sh" 2>&1 && echo OK)" OK
  attendu "script d'essai : marques et couche présentes" "$(grep -c -e '^# --- 07d' -e '^c=\$(sha256sum < /w/chroot.tar' -e '^rm -rf /w/cc$' "$x/essai.sh")" 6
  echo "script d'essai : $(wc -l < "$x/essai.sh") lignes, sha256 $(sha "$x/essai.sh")"
  jq -n --arg n "$p" --arg a "$AMORCE" --arg b "$BUILDER" --argjson l "$LIMITES" '
    {privileged: true, allowPrivilegeEscalation: true, runAsUser: 0, runAsNonRoot: false} as $sc
    | {apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-builder"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      runtimeClassName: "kata",
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "g", emptyDir: {}}],
      initContainers: [{name: "chroot", image: $b, command: ["cp", "/opt/sbuild/trixie-amd64.tar", "/w/chroot.tar"],
        securityContext: $sc, resources: {requests: $l, limits: $l}, volumeMounts: [{name: "w", mountPath: "/w"}]}],
      containers: [{name: "essai", image: $a, command: ["sleep", "3600"], securityContext: $sc,
        resources: {requests: $l, limits: $l}, volumeMounts: [{name: "w", mountPath: "/w"}, {name: "g", mountPath: "/g"}]}]}}' > "$x/pod.json"
  kubectl delete pod -n builds "$p" --ignore-not-found --wait=true < /dev/null > /dev/null
  trap 'kubectl delete pod -n builds essai-07d-construire --ignore-not-found --wait=false < /dev/null > /dev/null 2>&1 || true' EXIT
  kubectl create -f "$x/pod.json" < /dev/null > /dev/null
  echo "pod $p créé à $(date -u +%H:%M:%S) (image $AMORCE ; initContainer $BUILDER)"
  kubectl wait -n builds "pod/$p" --for=condition=Ready --timeout=600s < /dev/null > /dev/null \
    || { kubectl get pod -n builds "$p" -o json < /dev/null | jq -r '.status | [.phase, (.initContainerStatuses[]?.state | keys[0])] | join(" ")' >&2; pod_retirer "$p"; echo "KO   pod $p non prêt" >&2; exit 1; }
  echo "pod prêt à $(date -u +%H:%M:%S) sur $(kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}, runtimeClassName {.spec.runtimeClassName}' < /dev/null)"
  attendu "initContainer chroot : code" "$(kubectl get pod -n builds "$p" -o jsonpath='{.status.initContainerStatuses[0].state.terminated.exitCode}' < /dev/null)" 0
  copier_pod "$p" "$GO" /g/go1.26.11.linux-amd64.tar.gz
  copier_pod "$p" "$x/essai.sh" /w/essai.sh
  echo "## script d'essai dans le pod ($(date -u +%H:%M:%S))"
  timeout 1200 kubectl exec -n builds "$p" -- bash -c 'mv /w/essai.sh /tmp/essai.sh && bash /tmp/essai.sh' < /dev/null > "$x/essai.log" 2>&1 || rc=$?
  echo "fin à $(date -u +%H:%M:%S), code $rc"
  pod_retirer "$p"
  grep -viE 'jeton|token' "$x/essai.log" | sed 's/^/     /'
  [ $rc = 0 ] || { echo "KO   script d'essai : code $rc" >&2; exit 1; }
  mesure "chroot sans Go (= racine de sbuild de 749d746c)" "$(sed -n 's/^chroot sans Go amont : sha256 \([0-9a-f]*\),.*/\1/p' "$x/essai.log")" aec1c7a98b80772e032da0d54a622f6b42728069bf4cc36292c346a1e078d086
  mesure "chroot avec Go (= banc, racine-go.tar)" "$(sed -n 's/^chroot avec Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\1 \2/p' "$x/essai.log")" "6e91a3c72bcf2c633231215b68d94799f104403db15e4e0e5a83ae8a711e7ff8 696913920"
  mesure "go version" "$(grep -o 'go version go[0-9.]* linux/amd64' "$x/essai.log")" "go version go1.26.11 linux/amd64"
  mesure "arbre Go retiré avant la couche" "$(sed -n 's/^arbre Go retiré : \([a-z]*\) ;.*/\1/p' "$x/essai.log")" oui
  # Image prédite pour l'étape 5 : couche racine de 749d746c inchangée, couche du chroot mesurée ici ; configuration et manifeste
  # écrits comme la fonction blob de la tâche
  l2=$(sed -n 's/^couche du chroot : sha256 \([0-9a-f]*\),.*/\1/p' "$x/essai.log"); s2=$(sed -n 's/^couche du chroot : sha256 [0-9a-f]*, \([0-9]*\) octets.*/\1/p' "$x/essai.log")
  [ -n "$l2" ] && [ -n "$s2" ] || { echo "KO   couche du chroot non relevée" >&2; exit 1; }
  printf '%s' '{"architecture":"amd64","config":{"Env":["PATH=/usr/sbin:/usr/bin:/sbin:/bin","HOME=/w/home"]},"os":"linux","rootfs":{"type":"layers","diff_ids":["sha256:'"$L1"'","sha256:'"$l2"'"]}}' > "$x/config.json"
  cfg="$(sha "$x/config.json") $(stat -c %s "$x/config.json")"
  printf '%s' '{"schemaVersion":2,"mediaType":"application/vnd.oci.image.manifest.v1+json","config":{"mediaType":"application/vnd.oci.image.config.v1+json","digest":"sha256:'"${cfg% *}"'","size":'"${cfg#* }"'},"layers":[{"mediaType":"application/vnd.oci.image.layer.v1.tar","digest":"sha256:'"$L1"'","size":'"$S1"'},{"mediaType":"application/vnd.oci.image.layer.v1.tar","digest":"sha256:'"$l2"'","size":'"$s2"'}]}' > "$x/manifeste.json"
  echo "prédiction pour l'étape 5 : couche racine sha256:$L1 ($S1 octets, inchangée) ; couche du chroot sha256:$l2 ($s2 octets) ; configuration sha256:${cfg% *} ; manifeste sha256:$(sha "$x/manifeste.json")"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

verifie() { tkn task verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# Comparaison sémantique (corrigée à sec le 26/11/2026, avis du conseiller : tkn task sign réécrit le YAML, champs réordonnés et
# commentaires perdus ; la signature de la 06 a 169 lignes contre 188 pour son gabarit) : JSON trié, annotation de signature exceptée
# Corrigée le 26/11/2026 après le premier passage de signer (builder-go-signer.log : tkn ajoute « resources: {} » au stepTemplate
# et à l'étape qui n'en déclarent pas ; risque R2 réalisé) : les seules clés « resources » valant exactement {} sont retirées des deux
# côtés, rien d'autre (emptyDir: {} garde son sens). norme_brute est la comparaison du premier passage, gardée pour la répétition.
norme_brute() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end'; }
norme() { norme_brute "$1" | jq -S 'walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)'; }
vides() { yq -o=json '.' "$1" | jq '[.. | objects | select(has("resources") and .resources == {})] | length'; }
egal() { if cmp -s <(norme "$1") <(norme "$2"); then echo égal; else diff <(norme "$1") <(norme "$2") | head -n 10 | sed 's/^/     /' >&2; echo différent; fi; }
egal_brut() { cmp -s <(norme_brute "$1") <(norme_brute "$2") && echo égal || echo différent; }
alterer() { sed '0,/set -eu/s//set -e/' "$1" > "$2"; }
negatif() { # nom fichier-signé : copie altérée, qui doit différer et être refusée
  alterer "$2" "$T/alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  case $(verifie "$T/alteree.yaml") in refusée*) attendu "$1 : négatif, copie altérée (set -eu → set -e)" refusée refusée ;;
    *) attendu "$1 : négatif, copie altérée (set -eu → set -e)" acceptée refusée ;; esac
}
ZJPID=""
zj_demarrer() { # Zot jetable (méthode de signer-publier-essai.sh, 07c), arrêté et effacé par zj_arreter
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/07d/builder-go/zot -delete
  mkdir -p "$T/zot/data"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$repo/poc/bricks/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  trap 'kill $ZJPID 2> /dev/null || true' EXIT
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_arreter() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; find ~/.cache/supply-chain-poc/07d/builder-go/zot -delete; }
zj_temoin() {
  tkn bundle push "$ZJ/tekton/tasks/construire-builder:temoin" -f "$B06/construire-builder.signee.yaml" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out"
  attendu "témoin : bundle de la signature versionnée de la 06 (liste revue)" "$(crane digest --insecure "$ZJ/tekton/tasks/construire-builder:temoin")" \
    sha256:746c2e11858d37ae9a449e22dbd085986ddcdba7c01f3b2708d9b6d70d1198ce
}

etape_repetition() { # hôte seul, sans la clé privée : tous les contrôles de signer, sauf tkn task sign, sur la paire de la 06
  rendre
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  echo "construire-builder 06 : gabarit rendu $(wc -l < "$T/construire-builder-06.yaml") lignes, signature versionnée $(wc -l < "$B06/construire-builder.signee.yaml") lignes"
  attendu "06 : signature versionnée vérifiée par la clé publique" "$(verifie "$B06/construire-builder.signee.yaml")" acceptée
  attendu "06 : contenu signé = gabarit rendu (comparaison sémantique)" "$(egal "$B06/construire-builder.signee.yaml" "$T/construire-builder-06.yaml")" égal
  attendu "06 : comparaison octet pour octet (pour mémoire : différente)" "$(cmp -s "$B06/construire-builder.signee.yaml" "$T/construire-builder-06.yaml" && echo égal || echo différent)" différent
  negatif 06 "$B06/construire-builder.signee.yaml"
  # Paire prefetch-deb de la 06 (ajoutée après le premier passage de signer, avis du conseiller) : stepTemplate et aucune ressource
  # déclarée, comme preparer-builder ; la signature de la 06 doit porter les « resources: {} » de tkn
  sed -e "s#@AMORCE@#$AMORCE#g" "$B06/prefetch-deb.yaml" > "$T/prefetch-deb-06.yaml"
  attendu "prefetch-deb 06 : resources vides (signature, gabarit rendu)" "$(vides "$B06/prefetch-deb.signee.yaml") $(vides "$T/prefetch-deb-06.yaml")" "2 0"
  attendu "prefetch-deb 06 : signature versionnée vérifiée" "$(verifie "$B06/prefetch-deb.signee.yaml")" acceptée
  attendu "prefetch-deb 06 : comparaison du premier passage" "$(egal_brut "$B06/prefetch-deb.signee.yaml" "$T/prefetch-deb-06.yaml")" différent
  attendu "prefetch-deb 06 : comparaison corrigée" "$(egal "$B06/prefetch-deb.signee.yaml" "$T/prefetch-deb-06.yaml")" égal
  attendu "construire-builder 06 : resources vides (signature, gabarit rendu)" "$(vides "$B06/construire-builder.signee.yaml") $(vides "$T/construire-builder-06.yaml")" "0 0"
  zj_demarrer; zj_temoin; zj_arreter
}

etape_signer() {
  local n s a b
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  for n in $TACHES; do [ ! -e "$G/$n.signee.yaml" ] || { echo "KO   signature versionnée déjà présente : builder/$n.signee.yaml (jamais refaite)" >&2; exit 1; }; done
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  rendre
  attendu "témoin : signature versionnée de la 06 (construire-builder) vérifiée" "$(verifie "$B06/construire-builder.signee.yaml")" acceptée
  for n in $TACHES; do
    s=$T/$n-signee.yaml
    # Une tâche n'est signée que si sa signature n'existe pas déjà dans le cache (corrigé après le premier passage : jamais de
    # re-signature sous le même accord) ; sinon elle est reprise telle quelle, sha256 et date journalisés
    if [ -s "$s" ]; then
      echo "$n : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    else
      tkn task sign "$T/$n.yaml" -K "$CLE" -f "$s" > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn task sign $n" >&2; exit 1; }
      echo "$n : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
    fi
    echo "$n : resources vides (signature, gabarit rendu) : $(vides "$s") $(vides "$T/$n.yaml")"
    attendu "$n : signature vérifiée par la clé publique" "$(verifie "$s")" acceptée
    attendu "$n : contenu signé = gabarit rendu (comparaison sémantique)" "$(egal "$s" "$T/$n.yaml")" égal
    negatif "$n" "$s"
  done
  # Digest des bundles prédit dans un Zot jetable
  zj_demarrer; zj_temoin
  for n in $TACHES; do
    for x in a b; do tkn bundle push "$ZJ/tekton/tasks/$n:$x" -f "$T/$n-signee.yaml" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out"; done
    a=$(crane digest --insecure "$ZJ/tekton/tasks/$n:a"); b=$(crane digest --insecure "$ZJ/tekton/tasks/$n:b")
    attendu "$n : bundle, deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
    echo "$a" > "$T/$n.bundle-predit"
    echo "BUNDLE PRÉDIT $n : $REG/tekton/tasks/$n@$a"
  done
  zj_arreter
  for n in $TACHES; do cp "$T/$n-signee.yaml" "$G/$n.signee.yaml"; attendu "$n : signature versionnée écrite" "$(cmp -s "$T/$n-signee.yaml" "$G/$n.signee.yaml" && echo oui)" oui; done
}

etape_bundles() {
  local n d1 d2 p
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  for n in $TACHES; do [ -s "$G/$n.signee.yaml" ] && [ -s "$T/$n.bundle-predit" ] || { echo "KO   lancer d'abord signer" >&2; exit 1; }; done
  rendre
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/builder-go/auth -mindepth 1 -delete 2> /dev/null || true' EXIT
  auth_zot "$T/auth/docker/config.json"
  for n in $TACHES; do
    attendu "$n : signature versionnée = gabarit rendu (comparaison sémantique)" "$(egal "$G/$n.signee.yaml" "$T/$n.yaml")" égal
    attendu "$n : signature versionnée vérifiée" "$(verifie "$G/$n.signee.yaml")" acceptée
    d1=$(bundle "$G/$n.signee.yaml" "tekton/tasks/$n" 07d); d2=$(bundle "$G/$n.signee.yaml" "tekton/tasks/$n" 07d)
    attendu "$n : deux poussées dans Zot, même digest" "$d2" "$d1"
    attendu "$n : digest égal au digest prédit" "$d1" "$(cat "$T/$n.bundle-predit")"
    p=$REG/tekton/tasks/$n@$d1
    echo "$p" > "$T/$n.ref"
    if listee "$p"; then echo "OK   $n déjà dans la liste revue : $p"; else echo "À AJOUTER à politique/porte/taches.yml (08), après revue du propriétaire : $p"; fi
  done
}

for e in "$@"; do
  # Journaux jamais écrasés (corrigé après le premier passage de signer) : passage suivant en -2, -3…
  j=$R/builder-go-$e.log; k=2
  while [ -e "$j" ]; do j=$R/builder-go-$e-$k.log; k=$((k + 1)); done
  case $e in
    prealables|essai-tirer|essai-construire|repetition|signer|bundles) { echo "# builder-go.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_${e/-/_}"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
