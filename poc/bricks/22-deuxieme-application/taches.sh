#!/usr/bin/env bash
# Brique 22, étape B : les deux tâches communes, leurs vrais scripts joués sur l'hôte, sans réseau. Prédictions : resultats/b-predictions.md
# (T-1 à T-7). Ni cluster, ni VM, ni Zot, ni clé, ni signature.
#   rendre            tâches et pipelines rendues ; les paramètres des essais suivants sont lus dans la pipeline rendue, comme Tekton
#   preparer          T-6, T-7 : deux étapes de preparer-entrees, sur un dépôt local à la place de Forgejo, et un faux oras qui copie
#                     depuis l'hôte ce que la plateforme tirerait de Zot
#   refus             T-2, T-3, T-4, T-7 : construire-image doit s'arrêter avant de construire
#   construire <cas>  caddy (T-1) | statique | dynamique | sans-glibc (T-5, T-5b) | une-etape (T-8) | valkey (étape C, C-3 à C-6), dans un tmpfs plafonné comme dans la tâche
# Écarts avec la plateforme : BuildKit 0.25.2 sans root (v0.34.1 en root), sh et outils de l'hôte, ni Kata, ni limite de mémoire, ni Tekton. Dans
# les scripts, seuls changent les chemins de Tekton, la racine /bk et les options --rootless et --oci-worker-binary.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/22-deuxieme-application/taches.sh <étape> [cas] ; PASSAGE=N, RACINE_MO=N ; DEUX=1 : deux processeurs
set -uo pipefail
export LC_ALL=C.UTF-8
umask 022
here=$PWD/poc/bricks/22-deuxieme-application
P8=$PWD/poc/bricks/08-trust-plane
C=$HOME/.cache/supply-chain-poc
E=$C/21/caddy
N=$C/22/rendu
REG=sc-stockage.poc.test:5000
etape=${1:-}; cas=${2:-}
case $etape:$cas in rendre:|preparer:|refus:|construire:caddy|construire:statique|construire:dynamique|construire:sans-glibc|construire:une-etape|construire:valkey) ;; *) echo "étape : rendre | preparer | refus | construire <cas>" >&2; exit 2 ;; esac
[[ ${PASSAGE:-1} =~ ^[1-9][0-9]*$ && ${RACINE_MO:-4096} =~ ^[0-9]+$ ]] || { echo "PASSAGE, RACINE_MO : nombres" >&2; exit 2; }
S=$etape${cas:+-$cas}${RACINE_MO:+-$RACINE_MO}${PASSAGE:+-passage$PASSAGE}
LOG=$here/resultats/b-taches-$S.log
W=$C/22/t-$S
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
[ "$etape" = rendre ] || [ ! -e "$W" ] || { echo "dossier déjà présent : $W" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# taches.sh $S, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
json() { ec opa eval -f json -d "$1" data | jq '.result[0].expressions[0].value'; }
sha() { sha256sum < "$1" | cut -c1-64; }
COMMIT=0d98caea58f794f88e709b1bef2880996a471bca
GO=$REG/plateforme/builder-go-voie-d@sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7
DEBIAN=$REG/builds/builders/sbuild-debian13@sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e
# image de build pour le C : image-c.py la tire de l'image signée ci-dessus ; jamais publiée à cette étape
BC=$REG/plateforme/builder-c@sha256:30e1283a5d7b8c5269e57d17a4812d00a8973d1a11d8f0de2c544c393eb1a08f
FERM=$REG/builds/fermetures/caddy@sha256:$(jq -r '.subject[0].digest.sha256' "$C/21/c1/prefetch-1/prov.json")
layout() { case $1 in *8c11e856*) echo "$C/08/travail/buildkit/layout/builder" ;; *627a3614*) echo "$C/08/telechargements/oci/graines/builds/builders/sbuild-debian13" ;; *30e1283a*) echo "$C/22/builder-c" ;; esac; }
param() { jq -j --arg t "$2" --arg p "$3" '.spec.tasks[] | select(.name == $t) | .params[] | select(.name == $p) | .value' "$N/$1.json"; }

etape_rendre() {
  local bk ou f c r b v fe
  mkdir -p "$N"
  bk=$(sed -n 's/^BUILDKIT=\$REG\/\([^ ]*\).*/\1/p' "$P8/construction.sh")
  ou=$(sed -n 's/^OUTILS=//p' "$P8/commun.sh")@$(sed -n 's/^OUTILS_DIGEST=\(sha256:[0-9a-f]*\).*/\1/p' "$P8/commun.sh")
  for f in preparer-entrees construire-image; do
    sed -e "s#@BUILDKIT@#$REG/$bk#g" -e "s#@OUTILS@#$REG/$ou#g" "$here/taches/$f.yaml" > "$N/$f.yaml"
    egal "$f : variables restantes" "$(sed -n '/^apiVersion/,$p' "$N/$f.yaml" | grep -cE '@[A-Z_]+@')" 0
    json "$N/$f.yaml" > "$N/$f.json"
    egal "$f : YAML lu, nom" "$(jq -r .metadata.name "$N/$f.json")" "$f"
    egal "$f : mêmes images que la tâche signée en service" "$(jq -c '[.spec.steps[].image]' "$N/$f.json")" "$(json "$P8/politique/taches/$f.signee.yaml" | jq -c '[.spec.steps[].image]')"
    egal "$f : rien qui nomme une application" "$(jq -r '.. | strings' "$N/$f.json" | grep -ciE 'caddy|valkey|sample-app')" 0
  done
  for c in caddy statique dynamique sans-glibc une-etape valkey; do
    if [ "$c" = caddy ]; then r=$PWD/poc/bricks/21-applications/recettes/caddy/Dockerfile b=$GO v=v2.11.9 fe=$FERM; elif [ "$c" = valkey ]; then r=$here/recettes/valkey/Dockerfile b=$BC v=9.2.2 fe=aucune; else r=$here/essais/$c/Dockerfile b=$BC v=9.2.2 fe=aucune; fi
    # bundles : aucun n'existe avant signature, empreintes factices
    python3 -I "$here/rendre.py" "$here/pipelines/application.yaml" "$r" "$N/$c.yaml" NOM="$c" "PREPARER=$REG/tekton/tasks/preparer-entrees@sha256:$(printf '0%.0s' {1..64})" \
      "CONSTRUIRE=$REG/tekton/tasks/construire-image@sha256:$(printf '0%.0s' {1..64})" "PUBLIER=$REG/tekton/tasks/publier-image@sha256:$(printf '0%.0s' {1..64})" \
      "FERMETURE=$fe" "BUILDER=$b" "IMAGE=$REG/builds/$c" "VERSION=$v" "RACINE_MO=${RACINE_MO:-4096}"
    egal "pipeline $c : code" "$?" 0
    json "$N/$c.yaml" > "$N/$c.json"
    egal "pipeline $c : recette relue dans le YAML, au bit près" "$(param "$c" construire recette | sha256sum | cut -c1-64)" "$(sha "$r")"
    egal "pipeline $c : empreinte annoncée" "$(param "$c" construire recette-sha256)" "sha256:$(sha "$r")"
    egal "pipeline $c : même image de build aux deux tâches" "$(param "$c" construire builder)" "$(param "$c" preparer builder | cut -d@ -f2)"
  done
}

entrees() { # cas dossier : ce que preparer-entrees pose dans le workspace, copié depuis l'hôte
  local b; b=$(param "$1" preparer builder)
  mkdir -p "$2/src"
  if [ "$1" = caddy ]; then tar -C "$2/src" -xf "$E/src.tar"; cp -a "$E/fermeture" "$2/deps"; elif [ "$1" = valkey ]; then tar -C "$2/src" -xf "$C/22/valkey/src.tar"; else cp "$here/essais/essai.c" "$2/src/"; fi
  oras cp --no-tty --from-oci-layout "$(layout "$b")@${b#*@}" --to-oci-layout "$2/builder:builder" > /dev/null
}

lancer() { # cas dossier [NOM=valeur…] : script de construire-image avec les paramètres de la pipeline, ou ceux donnés ; code de sortie
  local c=$1 d=$2 p v; shift 2
  mkdir -p "$d/sortie" "$d/bk" "$d/tmp" "$d/maison"
  jq -r '.spec.steps[0].script' "$N/construire-image.json" | sed -e "s#\$(workspaces.entrees.path)#$d/entrees#g" -e "s#\$(workspaces.sortie.path)#$d/sortie#g" \
    -e "s#\$(results.DIGEST_CONSTRUIT.path)#$d/digest#g" -e "s#--root /bk #--rootless --oci-worker-binary=$C/outils/runc-nix/bin/runc --root $d/bk #" -e "s#du -sm /bk#du -sm $d/bk#" \
    -e "s#m /bk\$#m $d/bk#" -e "s#df -m /bk#df -BM $d/bk | tr -d M#" -e "s#\"/bk\"#\"$d/bk\"#" > "$d/script"
  cat > "$d/lanceur" <<'L'
set -eu
W=$1
mount -t tmpfs -o size=1024m tmpfs "$W/bk"; mount --bind "$W/tmp" /tmp
mount --bind "$W/entrees" "$W/entrees"; mount -o remount,ro,bind "$W/entrees"
( m=0; while :; do u=$(df -BM --output=used "$W/bk" | tail -1 | tr -dc 0-9); [ "$u" -le "$m" ] || { m=$u; echo "$m" > "$W/tmpfs"; }; sleep 0.5; done ) & s=$!
c=0; sh "$W/script" || c=$?
kill $s
# en cas d'échec, le script s'arrête sans tuer buildkitd, qui garderait ce tmpfs en mémoire (sur la plateforme, il meurt avec le conteneur)
pkill -f -- "--root $W/bk " || pkill -f -- "--root $W/bk\$" || true
[ "$c" = 0 ] || { grep -hE 'no space|level=error' /tmp/bkd.log | tail -3 >&2; }
exit $c
L
  local -a env=()
  for p in version:VERSION recette:RECETTE recette-sha256:RECETTE_SHA256 builder:BUILDER racine-mo:RACINE_MO; do
    # la fin de ligne finale de la recette est gardée : la substitution de commande l'enlèverait
    v=$(param "$c" construire "${p%%:*}"; printf .); env+=("${p#*:}=${v%.}")
  done
  env -i PATH="$C/outils/buildkit-nix/bin:$C/outils/runc-nix/bin:/usr/bin:/bin" HOME="$d/maison" XDG_RUNTIME_DIR="$d/maison" USER=essai "${env[@]}" "$@" \
    ${DEUX:+taskset -c 0,1} "$(mise which rootlesskit)" --state-dir="$d/rk" --net=host bash "$d/lanceur" "$d" > "$d/journal" 2>&1
}

etape_construire() {
  local b i m c x v
  [ "$(df -BM --output=avail "$HOME" | tail -1 | tr -dc 0-9)" -ge 6000 ] || { echo "KO   moins de 6 000 Mo libres : rien lancé"; exit 1; }
  [ "$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)" -ge 12000 ] || { echo "KO   moins de 12 000 Mo de mémoire : rien lancé"; exit 1; }
  mkdir -p "$W/entrees"; entrees "$cas" "$W/entrees"
  lancer "$cas" "$W" ${RACINE_MO:+RACINE_MO=$RACINE_MO}; c=$?
  grep -E '^(invité|entrees|recette|construction)|ERROR|error:|No space|no space' "$W/journal" | tail -12 | cut -c1-300
  egal "construction : code" "$c" 0
  echo "tmpfs, plus grande taille vue (toutes les 0,5 s) : $(cat "$W/tmpfs" 2> /dev/null) Mo sur ${RACINE_MO:-4096}"
  [ "$c" = 0 ] || return
  mkdir -p "$W/oci" "$W/racine"; tar -C "$W/oci" -xf "$W/sortie/image.tar"
  i=$(cat "$W/digest"); m=$W/oci/blobs/sha256/${i#sha256:}
  for l in $(jq -r '.layers[].digest[7:]' "$m"); do tar -C "$W/racine" -xzf "$W/oci/blobs/sha256/$l"; done
  echo "IMAGE|$cas|$i ; contenu : $(cd "$W/racine" && find . -type f | sort | paste -sd' ' -)"
  x=$(jq -r '.config.Entrypoint[0]' "$W/oci/blobs/sha256/$(jq -r '.config.digest[7:]' "$m")"); v=$(param "$cas" construire version)
  [ "$cas" != valkey ] || x=$(jq -r '.config.Entrypoint[0]' "$W/oci/blobs/sha256/$(jq -r '.config.digest[7:]' "$m")")
  [ "$cas" != valkey ] || { r=$(unshare -rn chroot "$W/racine" "$x" --version 2>&1 | head -1); echo "dans la racine de l'image : $r"
    egal "C-4 version affichée" "$(sed -n 's/.* v=\([0-9.]*\) .*/\1/p' <<< "$r")" "$v"; return; }
  r=$(unshare -rn chroot "$W/racine" "$x" version 2>&1 | head -1); echo "dans la racine de l'image : $r"
  case $cas in
    caddy) egal "T-1 image de caddy, celle de la plateforme" "$i" sha256:df740531e3808c91a6e6314b4d8d386dff4ce0a205b5df25f3f57718ebd73c54; egal "T-1 version" "${r%% *}" "$v" ;;
    une-etape) egal "T-8 même image que statique" "$i" sha256:2c053c4e53d951b03a2113a2b8ecaa843c0d52039e39d67e9ac56e6bed37578e; egal "T-8 programme" "$r" "essai $v" ;;
    sans-glibc) egal "T-5b ne démarre pas" "$(grep -c "essai $v" <<< "$r")" 0 ;;
    *) egal "T-5 $cas : programme exécuté dans la racine de son image" "$r" "essai $v" ;;
  esac
}

etape_refus() {
  local c m
  mkdir -p "$W/entrees"; entrees statique "$W/entrees"
  jouer() { # libellé, motif attendu, NOM=valeur…
    local l=$1 a=$2 d; shift 2; d=$W/j$((n + k)); mkdir -p "$d"; ln -s "$W/entrees" "$d/entrees"
    lancer statique "$d" "$@"; c=$?
    m=$(grep -E 'invalide|attendu|au plus' "$d/journal" | head -1 | cut -c1-110)
    egal "$l" "$c $([[ $m == $a* ]] && echo "$a" || echo "${m:-$(tail -1 "$d/journal")}") $([ -e "$d/sortie/image.tar" ] && echo image)" "1 $a "
  }
  R="$(param statique construire recette; printf .)"; R=${R%.}
  jouer "T-2 texte de la recette changé" "recette reçue : sha256:" "RECETTE=$R# ajout"
  jouer "T-2 saut de ligne final perdu" "recette reçue : sha256:" "RECETTE=${R%?}"
  jouer "T-2 recette vide" "recette reçue : sha256:" "RECETTE="
  jouer "T-2 empreinte mal formée" "recette-sha256 invalide" "RECETTE_SHA256=${GO#*@sha256:}"
  jouer "T-3 autre image de build" "layout de l'image de build : sha256:" "BUILDER=${GO#*@}"
  jouer "T-3 image de build mal formée" "builder invalide" "BUILDER=$DEBIAN"
  jouer "T-4 racine-mo 8192" "racine-mo : 8192, 4096 au plus" RACINE_MO=8192
  jouer "T-4 racine-mo 99999" "racine-mo invalide" RACINE_MO=99999
  jouer "T-4 racine-mo avec une commande" "racine-mo invalide" "RACINE_MO=4096; id"
  for v in 9.2 '9.2.2 -X' "9.2.2
v1.0.0" '' v; do jouer "T-7 version « $(tr '\n' '/' <<< "$v") »" "version invalide" "VERSION=$v"; done
}

etape_preparer() {
  local s1 s2 r g=$W/depot
  mkdir -p "$g" "$W/bin"
  # dépôt local : tag sans « v » comme ceux de valkey, et caddy tel que tiré
  GIT() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_AUTHOR_NAME=essai GIT_AUTHOR_EMAIL=poc@supply-chain.invalid GIT_COMMITTER_NAME=essai GIT_COMMITTER_EMAIL=poc@supply-chain.invalid git -C "$g" "$@"; }
  GIT init -q -b main; cp "$here/essais/essai.c" "$g/"; GIT add essai.c; GIT commit -q -m essai; GIT tag 9.2.2; c0=$(GIT rev-parse HEAD)
  cat > "$W/bin/oras" <<O
#!/bin/sh
# faux oras du banc : sert depuis l'hôte ce que la plateforme tirerait de Zot, et note chaque appel
echo "\$*" >> "\$APPELS"
case \$1 in
  pull) while [ "\$1" != -o ]; do shift; done; mkdir -p "\$2"; cp -a "$E/fermeture/." "\$2/" ;;
  cp) case "\$*" in *8c11e856*) l="$(layout "$GO")@${GO#*@}" ;; *) l="$(layout "$DEBIAN")@${DEBIAN#*@}" ;; esac
    while [ "\$1" != --to-oci-layout ]; do shift; done; exec "$(mise which oras)" cp --no-tty --from-oci-layout "\$l" --to-oci-layout "\$2" ;;
esac
O
  chmod +x "$W/bin/oras"
  jouer() { # libellé dépôt(chemin local) commit version fermeture builder : codes des deux étapes
    local d=$W/$1 e c1 c2=-
    mkdir -p "$d/sortie" "$d/tmp"
    for e in sources entrees; do
      jq -r --arg e "$e" '.spec.steps[] | select(.name == $e) | .script' "$N/preparer-entrees.json" | sed -e '1s#.*#\#!/bin/sh#' -e "s#\$(workspaces.sortie.path)#$d/sortie#g" -e "s#\$(results.\([A-Z_-]*\).path)#$d/\1#g" > "$d/$e"
    done
    passer() { unshare -rnm sh -c 'mount --bind "$1" /tmp && shift && exec "$@"' sh "$d/tmp" env -i PATH="$W/bin:/usr/bin:/bin" APPELS="$d/appels" DEPOT=https://sc-stockage.poc.test:3000/workspace/essai.git \
      COMMIT="$3" VERSION="$4" FERMETURE="$5" BUILDER="$6" GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0="url.file://$2.insteadOf" GIT_CONFIG_VALUE_0=https://sc-stockage.poc.test:3000/workspace/essai.git \
      GIT_CONFIG_KEY_1=safe.directory GIT_CONFIG_VALUE_1='*' sh "$d/$7" > "$d/$7.journal" 2>&1; }
    passer "$@" sources; c1=$?
    [ "$c1" != 0 ] || { passer "$@" entrees; c2=$?; }
    echo "$c1 $c2"
  }
  resultats() { (cd "$W/$1" && find . -maxdepth 1 -type f -name '[A-Z]*' | sed 's#./##' | sort | paste -sd' ' -); }
  egal "T-6 sans fermeture : codes" "$(jouer sans "$g" "$c0" 9.2.2 aucune "$DEBIAN")" "0 0"
  egal "T-6 résultats rendus" "$(resultats sans)" "BUILDER_ARTIFACT_INPUTS CHAINS-GIT_COMMIT CHAINS-GIT_URL"
  egal "T-6 entrées posées" "$(cd "$W/sans/sortie/entrees" && find . -mindepth 1 -maxdepth 1 -printf '%P\n' | sort | paste -sd' ' -)" "builder src"
  egal "T-6 aucune fermeture tirée" "$(grep -c '^pull' "$W/sans/appels")" 0
  egal "caddy, avec sa fermeture : codes" "$(jouer caddy "$E/amont.git" "$COMMIT" v2.11.9 "$FERM" "$GO")" "0 0"
  egal "caddy : résultats rendus" "$(resultats caddy)" "BUILDER_ARTIFACT_INPUTS CHAINS-GIT_COMMIT CHAINS-GIT_URL FERMETURE_ARTIFACT_INPUTS"
  egal "caddy : fermeture annoncée" "$(jq -r '.uri + "@" + .digest' "$W/caddy/FERMETURE_ARTIFACT_INPUTS")" "oci://$FERM"
  egal "caddy : fichiers de la fermeture" "$(find "$W/caddy/sortie/entrees/deps" -type f | wc -l)" "$(find "$E/fermeture" -type f | wc -l)"
  egal "T-7 version « v9.2.2 », tag sans v" "$(jouer avec-v "$g" "$c0" v9.2.2 aucune "$DEBIAN") $(tail -1 "$W/avec-v/sources.journal")" "1 - tag v9.2.2 absent du dépôt"
  egal "T-7 version « 9.2 »" "$(jouer courte "$g" "$c0" 9.2 aucune "$DEBIAN")" "1 -"
  egal "image de build « aucune » refusée" "$(jouer builder "$g" "$c0" 9.2.2 aucune aucune)" "0 1"
  egal "fermeture vide refusée" "$(jouer vide "$g" "$c0" 9.2.2 '' "$DEBIAN")" "0 1"
  egal "fermeture « aucunes » refusée" "$(jouer autre "$g" "$c0" 9.2.2 aucunes "$DEBIAN")" "0 1"
}
[ -e "$C/22/builder-c" ] || python3 -I "$here/image-c.py" "$(layout "$DEBIAN")" "$C/22/builder-c" || exit 2
egal "image de build pour le C, digest" "$(jq -r '.manifests[0].digest' "$C/22/builder-c/index.json")" "${BC#*@}"
etape_"$etape"
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
