#!/usr/bin/env bash
# Brique 07d, condition 1 de la direction Go amont : banc de faisabilité « sbuild hors réseau avec Go amont dans la racine de
# sbuild » (voie a), forme choisie par le propriétaire : « Pod, modèle S3 ». Modèle exact : étape essai de s4d.sh (06) : pod Kata
# privilégié, label tekton.dev/task=construire-deb (politique Cilium de la construction deb), image de builder en service
# (749d746c, S4a), script de construire-deb tiré du gabarit rendu du rejeu du 23/11, entrées gardées de ce rejeu (entrees.tar,
# qui a produit le deb en service f66bbeb2). Rien n'est écrit dans Zot ni signé ; les pods sont supprimés à la fin de chaque build.
# Prédictions : resultats/banc-go-amont-predictions.md, commitées avant tout lancement.
#   prealables  hôte seul, hors ligne : entrées gardées, archive Go (sha256 de la 07c), variante G des entrées (debian/ sans
#               golang ni Static-Built-Using, PATH vers /usr/local/go/bin ; verrou et pool sans les 4 paquets Go), scripts T et G
#   builds      CLUSTER, accord nommé : quatre pods l'un après l'autre : temoin (entrées et script inchangés), go-1 et go-2
#               (variante G, Go amont ajouté à la racine de sbuild dans le pod), negatif (variante G, racine inchangée)
#   comparaison hôte seul, hors ligne : sha256 des deb, .buildinfo, version de Go du binaire, champ Static-Built-Using
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/banc-pod.sh <étape>   (journal : resultats/banc-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # REG, W, KUBECONFIG
R=$h/resultats
T=$HOME/.cache/supply-chain-poc/07d/banc-pod
S4D=$W/s4d-06
ENTREES=$S4D/entrees.tar
GABARIT=$S4D/construire-deb.yaml
GO=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec   # go-domaine.log de la 07c
BUILDER=$REG/builds/builders/sbuild-debian13@sha256:749d746cc9e1a9cfa8c80feac8ff68eae96bd6752c73ae9e46b304c38ad0c590   # S4a, gabarit du 23/11
DEB_SHA=f66bbeb2aba31e5220b332ff3941697dce7660259aa182047a58e77f4f51892b   # deb en service (s4d-pipeline.log, rejeu du 23/11)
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

etape_prealables() {
  rm -rf "$T/T" "$T/G" "$T/scripts"; mkdir -p "$T/T" "$T/G" "$T/scripts"
  echo "entrees.tar gardé du rejeu du 23/11 : $(stat -c %s "$ENTREES") octets, sha256 $(sha "$ENTREES")"
  tar -xf "$ENTREES" -C "$T/T"
  attendu "verrou des entrées égal à celui du dépôt" "$(sha "$T/T/verrou-deb.txt")" "$(sha "$repo/poc/packaging/verrou-deb.txt")"
  attendu "debian/ des entrées égal à poc/packaging/debian" "$(diff -r "$T/T/debian" "$repo/poc/packaging/debian" > /dev/null && echo égal || echo différent)" égal
  attendu "paquets du pool" "$(find "$T/T/fermeture/miroir/pool" -type f | wc -l)" 162
  attendu "archive Go (sha256 de la 07c)" "$(sha "$GO")" "$GO_SHA"
  attendu "image de builder du gabarit rendu" "$(grep -c "image: $BUILDER" "$GABARIT")" 1
  # Variante G : copie des entrées, 4 paquets Go retirés du verrou et du pool, debian/ sans golang
  cp -a "$T/T/." "$T/G/"
  grep -v '^#' "$T/G/verrou-deb.txt" | awk '$1 ~ /^golang-/ {print $6}' > "$T/go-retires"
  attendu "lignes Go du verrou" "$(wc -l < "$T/go-retires")" 4
  while read -r p; do rm -- "$T/G/fermeture/miroir/$p"; done < "$T/go-retires"
  awk '$1 !~ /^golang-/' "$T/T/verrou-deb.txt" > "$T/G/verrou-deb.txt"
  attendu "variante G : lignes du verrou" "$(grep -v '^#' "$T/G/verrou-deb.txt" | grep -c .)" 158
  attendu "variante G : paquets du pool" "$(find "$T/G/fermeture/miroir/pool" -type f | wc -l)" 158
  sed -i 's/^Build-Depends: debhelper-compat (= 13), golang-go (>= 2:1.24~), nodejs$/Build-Depends: debhelper-compat (= 13), nodejs/' "$T/G/debian/control"
  attendu "variante G : Build-Depends sans golang" "$(grep -c '^Build-Depends: debhelper-compat (= 13), nodejs$' "$T/G/debian/control")" 1
  python3 -I - "$T/G/debian/rules" <<'PY'
import sys, re
p = sys.argv[1]; t = open(p).read()
a = "export GOTOOLCHAIN := local\n"
assert t.count(a) == 1
t = t.replace(a, "# Banc 07d (voie a) : Go amont dans la racine de sbuild, hors dpkg\nexport PATH := /usr/local/go/bin:$(PATH)\n" + a)
i = t.index("# Axe 1 (13a)")
t = t[:i].rstrip("\n") + "\n# Banc 07d : override_dh_gencontrol (Static-Built-Using tiré de golang-1.24-src) retiré, Go amont n'a pas de paquet source Debian\n"
open(p, "w").write(t)
PY
  attendu "variante G : PATH vers Go amont dans rules" "$(grep -c '^export PATH := /usr/local/go/bin:\$(PATH)$' "$T/G/debian/rules")" 1
  attendu "variante G : override_dh_gencontrol absent" "$(grep -c '^override_dh_gencontrol' "$T/G/debian/rules" || true)" 0
  echo "variante G : différences de debian/ avec l'original :"
  diff -r "$T/T/debian" "$T/G/debian" | sed 's/^/  /' || true
  for v in T G; do tar -C "$T/$v" --sort=name -cf "$T/entrees-$v.tar" debian fermeture src verrou-deb.txt; echo "entrees-$v.tar : $(stat -c %s "$T/entrees-$v.tar") octets, sha256 $(sha "$T/entrees-$v.tar")"; done
  # Script T : celui de l'essai de s4d.sh (gabarit rendu, lecture seule non testée) ; script G : prélude qui ajoute Go amont à une
  # copie de la racine de sbuild, puis le même script avec --chroot vers cette copie
  yq '.spec.steps[] | select(.name == "construire") | .script' "$GABARIT" \
    | sed -e 's#^! touch "\$e/.ecriture".*#echo "(banc : lecture seule des entrées non testée)"#' \
          -e 's#\$(workspaces.entrees.path)#/e#g' -e 's#\$(workspaces.sortie.path)#/o#g' -e 's#\$(results.DIGEST_CONSTRUIT.path)#/w/digest#g' > "$T/scripts/T.sh"
  attendu "script T : variables Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\)\.' "$T/scripts/T.sh" || true)" 0
  attendu "script T : appel de sbuild sur la racine de l'image" "$(grep -c -- '--chroot=/opt/sbuild/trixie-amd64.tar' "$T/scripts/T.sh")" 1
  { echo '#!/bin/bash'; echo 'set -euo pipefail'
    echo "[ \"\$(sha256sum < /c/go.tar.gz | cut -c1-64)\" = $GO_SHA ] || { echo 'archive Go différente' >&2; exit 1; }"
    echo 'mkdir -p /c/arbre/usr/local && tar -xzf /c/go.tar.gz -C /c/arbre/usr/local'
    echo 'cp /opt/sbuild/trixie-amd64.tar /c/racine-go.tar'
    echo 'tar -C /c/arbre --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf /c/racine-go.tar ./usr/local/go'
    echo 'echo "racine de sbuild : $(sha256sum < /opt/sbuild/trixie-amd64.tar | cut -c1-64) ; avec Go amont : $(sha256sum < /c/racine-go.tar | cut -c1-64) ($(stat -c %s /c/racine-go.tar) octets) ; $(/c/arbre/usr/local/go/bin/go version)"'
    echo 'rm -rf /c/arbre /c/go.tar.gz'
    sed -e '1{/^#!/d}' -e 's#--chroot=/opt/sbuild/trixie-amd64.tar#--chroot=/c/racine-go.tar#' "$T/scripts/T.sh"
  } > "$T/scripts/G.sh"
  attendu "script G : appel de sbuild sur la racine avec Go" "$(grep -c -- '--chroot=/c/racine-go.tar' "$T/scripts/G.sh")" 1
  echo "scripts : T $(sha "$T/scripts/T.sh"), G $(sha "$T/scripts/G.sh")"
}

build() { # nom entrées(T|G) script(T|G)
  local n=$1 p=banc-07d-$1 x=$T/$1 rc=0
  [ -s "$T/entrees-$2.tar" ] && [ -s "$T/scripts/$3.sh" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  rm -rf "$x"; mkdir -p "$x"
  jq -n --arg n "$p" --arg i "$BUILDER" --argjson l "$LIMITES" '{
    apiVersion: "v1", kind: "Pod", metadata: {name: $n, namespace: "builds", labels: {"tekton.dev/task": "construire-deb"}},
    spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
      runtimeClassName: "kata",
      tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
      volumes: [{name: "w", emptyDir: {medium: "Memory", sizeLimit: "4Gi"}}, {name: "e", emptyDir: {}}, {name: "o", emptyDir: {}}, {name: "c", emptyDir: {}}],
      containers: [{name: "banc", image: $i, command: ["sleep", "7200"],
        securityContext: {privileged: true, allowPrivilegeEscalation: true, runAsUser: 1000, runAsGroup: 1000, runAsNonRoot: true},
        resources: {requests: $l, limits: $l},
        volumeMounts: [{name: "w", mountPath: "/w"}, {name: "e", mountPath: "/e"}, {name: "o", mountPath: "/o"}, {name: "c", mountPath: "/c"}]}]}}' > "$x/pod.json"
  kubectl delete pod -n builds "$p" --ignore-not-found --wait=true < /dev/null > /dev/null
  trap "kubectl delete pod -n builds $p --ignore-not-found --wait=false < /dev/null > /dev/null 2>&1 || true" EXIT
  kubectl create -f "$x/pod.json" < /dev/null > /dev/null
  echo "### $n : pod créé à $(date -u +%H:%M:%S) (entrées $2, script $3)"
  kubectl wait -n builds "pod/$p" --for=condition=Ready --timeout=300s < /dev/null > /dev/null \
    || { pod_retirer "$p"; echo "KO   pod $p non prêt" >&2; exit 1; }
  copier_pod "$p" "$T/entrees-$2.tar" /e/entrees.tar
  kubectl exec -n builds "$p" -- sh -c 'tar -xf /e/entrees.tar -C /e && rm /e/entrees.tar' < /dev/null || { pod_retirer "$p"; echo "KO   déballage" >&2; exit 1; }
  [ "$3" = T ] || copier_pod "$p" "$GO" /c/go.tar.gz
  copier_pod "$p" "$T/scripts/$3.sh" /w/construire.sh
  timeout 1800 kubectl exec -n builds "$p" -- bash /w/construire.sh < /dev/null > "$x/construire.log" 2>&1 || rc=$?
  echo "fin à $(date -u +%H:%M:%S), code $rc"
  grep -viE 'jeton|token' "$x/construire.log" > "$R/banc-$n-construire.log" || true
  grep -E '^(racine de sbuild|paquet source|sbuild :|deb produit|fermeture revérifiée)' "$R/banc-$n-construire.log" | cut -c1-220 | sed 's/^/  /' || true
  if [ $rc = 0 ]; then
    kubectl exec -n builds "$p" -- cat /o/image.tar < /dev/null > "$x/image.tar"
    attendu "$n : image.tar rapatrié" "$(sha "$x/image.tar")" "$(kubectl exec -n builds "$p" -- sha256sum /o/image.tar < /dev/null | cut -c1-64)"
  else
    grep -iE 'go: not found|go: command not found|not found|error' "$x/construire.log" | head -5 | cut -c1-200 | sed 's/^/  erreur : /' || true
  fi
  echo "$rc" > "$x/code"
  pod_retirer "$p"
}

etape_builds() {
  build temoin T T
  build go-1 G G
  build go-2 G G
  build negatif G T
}

deb_de() { # répertoire : extrait le .deb de image.tar dans ce répertoire, imprime son chemin
  local x=$1 d
  mkdir -p "$x/lu"; tar -xf "$x/image.tar" -C "$x/lu"
  d=$(jq -r '.manifests[0].digest' "$x/lu/index.json" | cut -d: -f2)
  mkdir -p "$x/deb"; tar -xf "$x/lu/blobs/sha256/$(jq -r '.layers[0].digest' "$x/lu/blobs/sha256/$d" | cut -d: -f2)" -C "$x/deb"
  ls "$x"/deb/*.deb
}

etape_comparaison() {
  local t g1 g2 b
  for n in temoin go-1 go-2 negatif; do echo "$n : code $(cat "$T/$n/code")"; done
  mesure "témoin : build réussi" "$(cat "$T/temoin/code")" 0
  t=$(deb_de "$T/temoin"); mesure "témoin : deb égal au deb en service" "$(sha "$t")" "$DEB_SHA"
  mesure "go-1 : build réussi" "$(cat "$T/go-1/code")" 0
  mesure "go-2 : build réussi" "$(cat "$T/go-2/code")" 0
  g1=$(deb_de "$T/go-1"); g2=$(deb_de "$T/go-2")
  mesure "go-1 et go-2 : même deb" "$(sha "$g1")" "$(sha "$g2")"
  echo "deb Go amont : $(sha "$g1") ($(stat -c %s "$g1") octets) ; témoin : $(sha "$t")"
  mesure "négatif : build en échec (racine sans Go)" "$([ "$(cat "$T/negatif/code")" != 0 ] && echo échec || echo réussi)" échec
  mesure "négatif : échec dû à l'absence de go" "$(grep -cE 'go: (command )?not found' "$R/banc-negatif-construire.log" | awk '{print ($1 > 0) ? "oui" : "non"}')" oui
  mkdir -p "$T/go-amont-hote"; [ -x "$T/go-amont-hote/go/bin/go" ] || tar -xzf "$GO" -C "$T/go-amont-hote"
  for v in temoin go-1; do
    rm -rf "$T/$v/x"; dpkg-deb -x "$(ls "$T/$v"/deb/*.deb)" "$T/$v/x"
    echo "$v : $("$T/go-amont-hote/go/bin/go" version "$T/$v/x/usr/bin/sample-app" | cut -d' ' -f2-)"
    echo "$v : Static-Built-Using = $(dpkg-deb -f "$(ls "$T/$v"/deb/*.deb)" Static-Built-Using || echo '-')"
  done
  mesure "go-1 : binaire compilé par go1.26.11" "$("$T/go-amont-hote/go/bin/go" version "$T/go-1/x/usr/bin/sample-app" | awk '{print $2}')" go1.26.11
  b=$(sed -n '/^----- .*buildinfo -----$/,/^----- fin du .buildinfo -----$/p' "$R/banc-go-1-construire.log")
  echo "go-1 : paquets golang dans Installed-Build-Depends du .buildinfo : $(grep -c ' golang-' <<< "$b" || true)"
  echo "go-1 : lignes du .buildinfo qui nomment go ou golang : $(grep -ciE 'golang|/usr/local/go' <<< "$b" || true)"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  case $e in
    prealables|builds|comparaison) { echo "# banc-pod.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD)"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$R/banc-$e.log"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$R/banc-$e.log"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
