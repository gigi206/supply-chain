#!/usr/bin/env bash
# Brique 21, étape C à sec : tâches et pipelines de caddy rendues, et leurs vrais scripts joués sur l'hôte, sans réseau.
# Prédictions : resultats/caddy-taches-predictions.md. Ni cluster, ni VM, ni Zot, ni clé, ni signature.
#   rendre    modèles rendus dans ~/.cache/supply-chain-poc/21/c-rendu : aucune variable restante, YAML lisible, recette du script
#             égale à recettes/caddy/Dockerfile, écarts avec les tâches signées en service relevés
#   sources   étape « sources » de preparer-entrees, sur un dépôt local mis à la place de Forgejo (url.insteadOf de git) : cas
#             nominal, puis version fausse, absente, mal formée
#             BUSYBOX=1 : sh, grep, wc et tar de busybox avant ceux de l'hôte (l'image de BuildKit n'a que busybox) ; git de l'hôte
#   memoire   étape de construire-image, avec un tmpfs et une mémoire plafonnés (cgroup de systemd-run --user, sans échange) :
#             TMPFS et MEMOIRE en Mo, l'équivalent de 2 processeurs. L'invité Kata d'une limite de 6 Gio voit 6119664 kB en tout (journaux de la
#             08) : le plafond du banc est pris 176 Mo plus bas, pour le noyau et l'agent de l'invité
# Écarts du banc avec la plateforme : BuildKit 0.25.2 sans root (v0.34.1 en root), git de l'hôte, ni Kata ni virtio-fs ; dans le script,
# seuls changent les chemins de Tekton, la racine /bk et les options --rootless et --oci-worker-binary de buildkitd.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-taches.sh rendre|sources|memoire
#   journal : resultats/caddy-taches-<étape>[-<TMPFS>-<MEMOIRE>|-passage<N>].log, refusé s'il existe
set -uo pipefail
export LC_ALL=C
here=$PWD/poc/bricks/21-applications
P8=$PWD/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
E=$C/21/caddy
N=$C/21/c-rendu
etape=${1:-}; TMPFS=${TMPFS:-4096}; MEMOIRE=${MEMOIRE:-5800}
[[ ${PASSAGE:-1} =~ ^[0-9]+$ && $TMPFS =~ ^[0-9]+$ && $MEMOIRE =~ ^[0-9]+$ ]] || { echo "PASSAGE, TMPFS et MEMOIRE : nombres" >&2; exit 2; }
case $etape in rendre|sources) LOG=$here/resultats/caddy-taches-$etape${PASSAGE:+-passage$PASSAGE}.log ;; memoire) LOG=$here/resultats/caddy-taches-memoire-$TMPFS-$MEMOIRE${PASSAGE:+-passage$PASSAGE}.log ;; *) echo "étape : rendre|sources|memoire" >&2; exit 2 ;; esac
[ ! -e "$LOG" ] || { echo "journal déjà présent : $LOG" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# caddy-taches.sh $etape, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
json() { ec opa eval -f json -d "$1" data | jq '.result[0].expressions[0].value'; }
COMMIT=0d98caea58f794f88e709b1bef2880996a471bca
VERSION=v2.11.9
DEPOT=https://sc-stockage.poc.test:3000/workspace/caddy.git
RECETTE=$here/recettes/caddy/Dockerfile

etape_rendre() {
  local bk bl ou s f p
  mkdir -p "$N"
  bk=$(sed -n 's/^BUILDKIT=\$REG\/\([^ ]*\).*/\1/p' "$P8/construction.sh"); bl=$(sed -n 's/^BUILDER=\${BUILDER:-\$REG\/\([^}]*\)}.*/\1/p' "$P8/construction.sh")
  ou=$(sed -n 's/^OUTILS=//p' "$P8/commun.sh")@$(sed -n 's/^OUTILS_DIGEST=\(sha256:[0-9a-f]*\).*/\1/p' "$P8/commun.sh")
  s=$(sha256sum < "$RECETTE" | cut -c1-64); R=sc-stockage.poc.test:5000
  sed -e "s#@BUILDKIT@#$R/$bk#g" -e "s#@OUTILS@#$R/$ou#g" "$here/taches/preparer-entrees.yaml" > "$N/preparer-entrees.yaml"
  awk -v f="$RECETTE" '$1 == "@DOCKERFILE@" && NF == 1 { match($0, /^ */); i = substr($0, 1, RLENGTH); while ((getline l < f) > 0) print (l == "" ? "" : i l); next } {print}' "$here/taches/construire-image.yaml" \
    | sed -e "s#@BUILDKIT@#$R/$bk#g" -e "s#@BUILDER_DIGEST@#${bl#*@}#g" -e "s#@DOCKERFILE_SHA@#$s#g" > "$N/construire-image.yaml"
  for f in preparer-entrees construire-image; do
    egal "$f : variables restantes" "$(sed -n '/^apiVersion/,$p' "$N/$f.yaml" | grep -cE '@[A-Z_]+@')" 0
    json "$N/$f.yaml" > "$N/$f.json"
    egal "$f : YAML lu, nom de la tâche" "$(jq -r .metadata.name "$N/$f.json")" "$f"
    p=$(json "$P8/politique/taches/$f.signee.yaml" | jq -c '[.spec.steps[].image]')
    egal "$f : mêmes images que la tâche signée en service" "$(jq -c '[.spec.steps[].image]' "$N/$f.json")" "$p"
  done
  jq -r '.spec.steps[0].script' "$N/construire-image.json" | awk "/<<'FIN'/ {f = 1; next} /^FIN\$/ {f = 0} f" > "$N/Dockerfile"
  egal "recette recopiée dans le script" "$(sha256sum < "$N/Dockerfile" | cut -c1-64)" "$s"
  # digests inconnus avant signature et prefetch : valeurs factices, pour la seule lecture du YAML
  for f in caddy prefetch-caddy; do sed -E -e "s#@VERSION@#$VERSION#g" -e '/^#/!s#@[A-Z_]+@#factice#g' "$here/pipelines/$f.yaml" > "$N/$f-factice.yaml"; done
  for f in caddy prefetch-caddy; do egal "pipeline $f : YAML lu, nom" "$(json "$N/$f-factice.yaml" | jq -r .metadata.name)" "$f"; done
  egal "pipeline caddy : version donnée aux deux tâches" "$(jq -c '[.spec.tasks[] | select(any(.params[]?; .name == "version" and .value == "v2.11.9")) | .name]' <<< "$(json "$N/caddy-factice.yaml")")" '["preparer","construire"]'
  echo "tmpfs $(jq -r '.spec.volumes[0].emptyDir.sizeLimit' "$N/construire-image.json"), mémoire $(jq -r '.spec.steps[0].resources.limits.memory' "$N/construire-image.json")"
}

etape_sources() {
  local W=$C/21/c-sources${PASSAGE:+-$PASSAGE} s i
  [ ! -e "$W" ] || { echo "KO   dossier déjà présent : $W"; exit 2; }
  mkdir -p "$W/bin" "$W/res"
  GIT() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=essai GIT_AUTHOR_EMAIL=poc@supply-chain.invalid GIT_COMMITTER_NAME=essai GIT_COMMITTER_EMAIL=poc@supply-chain.invalid git -C "$W/depot.git" "$@"; }
  cp -a "$E/amont.git" "$W/depot.git"
  # tag v2.4.0 placé sur un autre commit (même arbre) ; branche v9.9.9 sans tag de ce nom
  i=$(GIT commit-tree -m "autre commit" "$COMMIT^{tree}"); GIT tag v2.4.0 "$i"; GIT update-ref refs/heads/v9.9.9 "$COMMIT"; GIT update-ref refs/heads/autre "$i"
  s=$(jq -r '.spec.steps[] | select(.name == "sources") | .script' "$N/preparer-entrees.json")
  jouer() { # cas, commit, version
    mkdir -p "$W/$1/sortie" "$W/$1/tmp"
    printf '%s\n' "$s" | sed -e "s#\$(workspaces.sortie.path)#$W/$1/sortie#g" -e "s#\$(results.\([A-Z_-]*\).path)#$W/$1/\1#g" > "$W/$1/script"
    unshare -rnm sh -c 'mount --bind "$1" /tmp && shift && exec "$@"' sh "$W/$1/tmp" env -i PATH="${BUSYBOX:+$C/outils/busybox/bin:}/usr/bin:/bin" DEPOT="$DEPOT" COMMIT="$2" VERSION="$3" \
      GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0="url.file://$W/depot.git.insteadOf" GIT_CONFIG_VALUE_0="$DEPOT" GIT_CONFIG_KEY_1=safe.directory GIT_CONFIG_VALUE_1='*' \
      sh "$W/$1/script" > "$W/$1/journal" 2>&1
    echo "$? $(tail -1 "$W/$1/journal" | cut -c1-120)"
  }
  echo "outils : $(env -i PATH="${BUSYBOX:+$C/outils/busybox/bin:}/usr/bin:/bin" sh -c 'command -v sh grep wc tar' | tr '\n' ' ')"
  r=$(jouer nominal "$COMMIT" "$VERSION"); egal "nominal : code" "${r%% *}" 0; sed 's/^/     /' "$W/nominal/journal"
  egal "nominal : arbre des sources égal à celui du tirage" "$(cd "$W/nominal/sortie/entrees/src" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)" "$(cd "$E/src" && find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum)"
  egal "nominal : commit déclaré à Chains" "$(cat "$W/nominal/CHAINS-GIT_COMMIT")" "$COMMIT"
  egal "version ancienne sur ce commit" "$(jouer ancienne "$COMMIT" v2.4.0)" "1 tag v2.4.0 sur un autre commit : $i"
  egal "version sans tag, branche du même nom" "$(jouer branche "$COMMIT" v9.9.9)" "1 tag v9.9.9 absent du dépôt"
  egal "version avec option ajoutée" "$(jouer option "$COMMIT" 'v2.11.9 -X main.x=1')" "1 version invalide : v2.11.9 -X main.x=1"
  egal "version sur deux lignes" "$(jouer lignes "$COMMIT" "$VERSION
v2.4.0" | cut -d' ' -f1)" 1
  egal "version vide" "$(jouer vide "$COMMIT" '')" "1 version invalide : "
  egal "cas refusés : aucune source écrite" "$(find "$W"/{ancienne,branche,option,lignes,vide}/sortie -type f | wc -l)" 0
}

etape_memoire() {
  local W=$C/21/c-memoire-$TMPFS-$MEMOIRE${PASSAGE:+-$PASSAGE} m
  [ ! -e "$W" ] || { echo "KO   dossier déjà présent : $W"; exit 2; }
  m=$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)
  echo "hôte : $m Mo disponibles ; banc : tmpfs $TMPFS Mo, plafond $MEMOIRE Mo, 2 processeurs en temps (CPUQuota)"
  [ "$m" -ge $((MEMOIRE + 6000)) ] || { echo "KO   mémoire de l'hôte insuffisante : rien lancé"; exit 1; }
  mkdir -p "$W/entrees/src" "$W/sortie" "$W/bk" "$W/tmp" "$W/maison"
  tar -C "$W/entrees/src" -xf "$E/src.tar"
  cp -a "$E/fermeture" "$W/entrees/deps"; cp -a "$C/08/travail/buildkit/layout/builder" "$W/entrees/builder"
  jq -r '.spec.steps[0].script' "$N/construire-image.json" | sed -e "s#\$(workspaces.entrees.path)#$W/entrees#g" -e "s#\$(workspaces.sortie.path)#$W/sortie#g" \
    -e "s#\$(results.DIGEST_CONSTRUIT.path)#$W/digest#g" -e "s#--root /bk #--rootless --oci-worker-binary=$C/outils/runc-nix/bin/runc --root $W/bk #" -e "s#du -sm /bk#du -sm $W/bk#" -e "s#size=4096m /bk#size=4096m $W/bk#" -e "s#df -m /bk#df -BM $W/bk | tr -d M#" -e "s#\"/bk\"#\"$W/bk\"#" > "$W/script"
  cat > "$W/lanceur" <<'L'
set -eu
W=$1 T=$2
mount -t tmpfs -o "size=${T}m" tmpfs "$W/bk"; mount --bind "$W/tmp" /tmp
mount --bind "$W/entrees" "$W/entrees"; mount -o remount,ro,bind "$W/entrees"
( m=0; while :; do u=$(df -BM --output=used "$W/bk" | tail -1 | tr -dc 0-9); [ "$u" -le "$m" ] || { m=$u; echo "$m" > "$W/tmpfs"; }; sleep 0.5; done ) & s=$!
c=0; sh "$W/script" || c=$?
kill $s
exit $c
L
  # runc place le conteneur de compilation dans un cgroup voisin de celui de buildkitd (vu au passage 2, dont la mesure ne vaut
  # rien) : le plafond est donc posé sur la tranche qui contient les deux ; réglage d'exécution seulement, retiré à la fin
  systemctl --user set-property --runtime poc21caddy.slice MemoryMax="${MEMOIRE}M" MemorySwapMax=0 CPUQuota=200%
  systemd-run --user --slice=poc21caddy.slice --scope --expand-environment=no -q bash -c '
    c=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup); c=${c%/*}; r=0; W=$1; shift
    ( while sleep 1; do p=$(pgrep -f "^go build -tags nobadger" | head -1); [ -z "$p" ] || cut -d: -f3 "/proc/$p/cgroup" > "$W/cgroup-go" 2> /dev/null; done ) & s=$!
    # mémoire non récupérable : programmes, tmpfs et noyau ; le cache de fichiers, que le noyau peut rendre, est exclu
    ( m=0; while sleep 0.5; do u=$(awk "\$1 ~ /^(anon|shmem|kernel)\$/ {t += \$2} END {print int(t / 1048576)}" "$c/memory.stat"); [ "$u" -le "$m" ] || { m=$u; echo "$m" > "$W/ferme"; }; done ) & s2=$!
    "$@" || r=$?
    kill $s $s2
    echo "cgroup ${c##*/} : pic $(($(cat "$c/memory.peak") / 1048576)) Mo sur $(($(cat "$c/memory.max") / 1048576)) ; arrêts faute de mémoire : $(sed -n "s/^oom_kill //p" "$c/memory.events") ; plafond touché : $(sed -n "s/^max //p" "$c/memory.events") fois"
    echo "$r" > "$W/code"' sh "$W" \
    env -i PATH="$C/outils/buildkit-nix/bin:$C/outils/runc-nix/bin:/usr/bin:/bin" HOME="$W/maison" XDG_RUNTIME_DIR="$W/maison" USER=essai VERSION="$VERSION" \
    "$(mise which rootlesskit)" --state-dir="$W/rk" --net=host bash "$W/lanceur" "$W" "$TMPFS" > "$W/journal" 2>&1
  grep -E '^(invité|entrees|construction|cgroup)|ERROR|error:|killed|No space' "$W/journal" | tail -12 | cut -c1-300
  echo "tmpfs, plus grande taille vue (toutes les 0,5 s) : $(cat "$W/tmpfs") Mo sur $TMPFS"
  echo "mémoire non récupérable, plus grande valeur vue (toutes les 0,5 s) : $(cat "$W/ferme") Mo sur $MEMOIRE"
  echo "RESULTAT|tmpfs $TMPFS|mémoire $MEMOIRE|code $(cat "$W/code")|$(cat "$W/digest" 2> /dev/null || echo "pas d'image")"
  systemctl --user revert poc21caddy.slice 2> /dev/null
  egal "compilation dans la tranche plafonnée" "$(grep -c '/poc21caddy.slice/' "$W/cgroup-go" 2> /dev/null)" 1
  if [ "$(cat "$W/code")" = 0 ]; then egal "image" "$(cat "$W/digest")" "$(sed -n 's/^IMAGE|//p' "$here/resultats/caddy-construire-passage3.log")"; fi
}
etape_"$etape"
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
