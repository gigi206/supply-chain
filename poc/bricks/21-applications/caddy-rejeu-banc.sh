#!/usr/bin/env bash
# Brique 21, étape D : les outils du rejeu de caddy (rejeu-caddy/), joués sur l'hôte, sans réseau, avant toute VM.
# Prédictions : resultats/d1-rejeu-dessin.md. Ni VM, ni Zot de la plateforme, ni Forgejo, ni clé, ni signature.
#   entrees     dossier r3 fait des caches de l'étape C, digests recalculés ; verifier_image.py, cas nominal puis refus
#   rebuild     rebuild.sh : image de build du domaine (Go officiel de go.dev, busybox), image de caddy, second moteur ; mémoire
#               plafonnée à 5600 Mo (la VM a 6 Gio) et 4 processeurs en temps ; place écrite sur le disque relevée
#   negatif     même chose, une chaîne de caractères changée dans une source : verdict FAILED attendu
# Simulé ici : cosign (les bundles horodatés ne sont vérifiés que dans la VM, avec de vraies signatures) ; bundles faits des énoncés
# de Chains vérifiés à l'étape C. Écarts : BuildKit sans root, busybox de l'hôte au lieu de celui de Debian, chemins réécrits.
# Le clone de caddy de l'étape B n'a qu'un commit (--depth 1) : son bundle git ne se clone pas. L'outil clone donc ici ce dépôt
# lui-même, sauf au cas « tag-deplace », dont le bundle est complet. Dans la VM, le bundle viendra du dépôt complet de Forgejo.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/caddy-rejeu-banc.sh entrees|rebuild|negatif  (PASSAGE=N)
set -uo pipefail
export LC_ALL=C
here=$PWD/poc/bricks/21-applications
C=$HOME/.cache/supply-chain-poc
W=$C/21/d-rejeu
etape=${1:-}
case $etape in entrees|rebuild|negatif) ;; *) echo "étape : entrees, rebuild ou negatif" >&2; exit 2 ;; esac
[[ ${PASSAGE:-1} =~ ^[0-9]+$ ]] || exit 2
LOG=$here/resultats/caddy-rejeu-banc-$etape${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] || { echo "journal déjà présent : $LOG" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# caddy-rejeu-banc.sh $etape, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
sha256sum "$here"/rejeu-caddy/{verifier_image.py,rebuild.sh,vsa.py} | sed "s#$PWD/##; s/^/  /"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
fin() { echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"; [ "$k" = 0 ]; }
garde() { cat "$C/21/c1/garde/$1"; }
IMAGE_D=$(sed -n 's/^IMAGE|//p' "$here/resultats/caddy-construire-passage3.log")
FERM_D=$(sed -n 's/^FERMETURE=.*@\(sha256:[0-9a-f]*\) .*/\1/p' "$here/caddy-plateforme.sh")
BUILDER_D=$(jq -r '.manifests[0].digest' "$C/08/travail/buildkit/layout/builder/index.json")
GO_ARCHIVE=$C/10/telechargements/go1.26.11.linux-amd64.tar.gz
GO_SHA=$(sed -n 's/^\${GO_SHA256:-\([0-9a-f]*\)}.*/\1/p' "$PWD/poc/bricks/10-independent-replay/replay.sh")
BUSYBOX=$C/outils/busybox/bin/busybox
INV=$(jq -r .predicate.runDetails.metadata.invocationId "$C/21/c1/construire-1/prov.json")
SUJET=builds/caddy@$IMAGE_D
PROVS=$C/21/c1/construire-${CONSTRUCTION:-1}/prov.jsonl   # CONSTRUCTION=2 : les quatre énoncés d'après c2-caddy-2 ; INV reste c2-caddy-1
[ "${CONSTRUCTION:-1}" = 1 ] || echo "énoncés : construire-$CONSTRUCTION, $(wc -l < "$PROVS")"
export DOCKER_CONFIG=$W/vide
ORAS=$(dirname "$(mise which oras)")   # lu ici : mise ne le trouve que depuis le dépôt

bundles() { # layout, fichier d'énoncés (une ligne chacun) : bundle-N, sans signature
  local i=0 l
  while read -r l; do
    i=$((i + 1))
    jq -nc --arg p "$(base64 -w0 <<< "$l")" '{dsseEnvelope: {payload: $p}, verificationMaterial: {timestampVerificationData: {rfc3161Timestamps: [{signedTimestamp: ""}]}}}' > "$W/b.json"
    (cd "$W" && oras push --no-tty --oci-layout --artifact-type application/vnd.dev.sigstore.bundle.v0.3+json "$1:bundle-$i" b.json:application/vnd.dev.sigstore.bundle.v0.3+json > /dev/null)
  done < "$2"
}
verifier() { # dossier r3 [bundle] : code et journal de verifier_image.py ; changent le chemin de Go et, sans « bundle », l'origine du clone
  sed -e "s#/usr/local/go/bin/go#$W/go/bin/go#" "$here/rejeu-caddy/verifier_image.py" > "$1/verifier_image.py"
  [ "${2:-}" = bundle ] || sed -i "s#\"--no-checkout\", BUNDLE_GIT, #\"--no-checkout\", \"file://$C/21/caddy/amont.git\", #" "$1/verifier_image.py"
  # une étiquette réécrite laisse dans l'index une entrée sans nom, que le transport ne produit jamais
  jq '.manifests |= map(select(.annotations["org.opencontainers.image.ref.name"]))' "$1/layout/index.json" > "$W/index.json" && cp "$W/index.json" "$1/layout/index.json"
  (cd "$1" && env -i PATH="$W/faux:$ORAS:/usr/bin:/bin" HOME="$W/maison" DOCKER_CONFIG="$W/vide" GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
    unshare -rn python3 -I verifier_image.py "$SUJET" "$INV" http://tsa.invalid) > "$1/verifier.log" 2>&1
  echo "$?"
}

etape_entrees() {
  local r=$W/vm/r3 z=$C/21/c1/signer-caddy-1/zot/data/tekton/tasks t d f v
  [ ! -e "$W" ] || { echo "KO   dossier déjà présent : $W"; exit 2; }
  mkdir -p "$r/layout" "$W/vide" "$W/maison" "$W/faux" "$W/f"
  echo '{}' > "$W/vide/config.json"
  printf '#!/bin/sh\n# simulé : aucune signature vérifiée par ce banc\nexit 0\n' > "$W/faux/cosign"; chmod +x "$W/faux/cosign"
  egal "archive de Go officielle : sha256 du domaine (replay.sh)" "$(sha256sum < "$GO_ARCHIVE" | cut -c1-64)" "$GO_SHA"
  tar -C "$W" -xzf "$GO_ARCHIVE"
  echo "## layout, comme le transport le ferait"
  mkdir "$W/image" && tar -C "$W/image" -xf "$C/21/c1/essai-3/image.tar"
  oras cp --no-tty --from-oci-layout "$W/image@$IMAGE_D" --to-oci-layout "$r/layout:sujet" > /dev/null
  oras cp --no-tty --from-oci-layout "$C/08/travail/buildkit/layout/builder@$BUILDER_D" --to-oci-layout "$r/layout:builder-go-voie-d" > /dev/null
  for t in construire-image preparer-entrees; do
    oras cp --no-tty --from-oci-layout "$z/$t@$(garde "predit-$t")" --to-oci-layout "$r/layout:$t" > /dev/null
  done
  # même commande que publier-fermeture
  d=$(cd "$C/21/caddy/fermeture" && set -- && for f in $(find . -type f ! -name bom.json | sed 's#^\./##' | sort); do set -- "$@" "$f:application/vnd.supply-chain.deps-closure.file.v1"; done
    oras push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type application/vnd.supply-chain.deps-closure.v1 \
      --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$r/layout:fermeture" "$@")
  egal "fermeture refaite de l'hôte = celle de la plateforme" "$d" "$FERM_D"
  bundles "$r/layout" "$PROVS"
  git -C "$C/21/caddy/amont.git" bundle create -q "$r/caddy.bundle" --all
  cp "$PWD/poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem" "$r/chains.pub"; cp "$PWD/poc/bricks/08-trust-plane/resultats/tsa-chaine.pem" "$r/"
  echo "## D1-2 cas nominal"
  egal "verifier_image.py : code" "$(verifier "$r")" 0
  grep -E '^(OK|KO|##|RUN|finished)' "$r/verifier.log" | cut -c1-240 | sed 's/^/  /'
  egal "version retenue" "$(cat "$r/recette/version" 2> /dev/null)" v2.11.9
  echo "## D1-2 refus : provenance ou dépôt modifiés"
  cat > "$W/modifier.py" <<'P'
import base64, json, sys
def f(cas, t, ps):
    q = [x for x in ps if x["name"] == "version"][0]
    if cas == "absente": ps.remove(q)
    elif cas == "mal-formee": q["value"] = "v2.11.9 --opt x"
    elif cas == "sans-tag": q["value"] = "v2.11.8"
    elif cas == "differentes" and t == "preparer": q["value"] = "v2.11.8"
for l in open(sys.argv[2], encoding="utf-8"):
    e = json.loads(l)
    for d in e["predicate"]["buildDefinition"]["resolvedDependencies"]:
        if d.get("content"):
            tr = json.loads(base64.b64decode(d["content"])); t = tr["metadata"]["labels"].get("tekton.dev/pipelineTask")
            if t in ("preparer", "construire"):
                f(sys.argv[1], t, tr["spec"]["params"]); d["content"] = base64.b64encode(json.dumps(tr).encode()).decode()
    print(json.dumps(e))
P
  motif() { case $1 in absente|mal-formee|differentes) echo "version donnée aux deux tâches" ;; sans-tag) echo "tag v2.11.8 : commit introuvable" ;;
    tag-deplace) echo "tag v2.11.9 : commit " ;; fermeture-alteree) echo "fermeture : transporté" ;; esac; }
  for v in absente mal-formee sans-tag differentes tag-deplace fermeture-alteree; do
    d=$W/refus-$v; mkdir "$d"; cp -a "$r/layout" "$r/caddy.bundle" "$r/chains.pub" "$r/tsa-chaine.pem" "$d/"
    case $v in
      tag-deplace) git clone -q --bare "$C/21/caddy/amont.git" "$W/deplace.git"
        t=$(git -C "$W/deplace.git" -c user.name=banc -c user.email=banc@supply-chain.invalid commit-tree -m banc "v2.11.9^{tree}")
        git -C "$W/deplace.git" update-ref refs/tags/v2.11.9 "$t"; git -C "$W/deplace.git" bundle create -q "$d/caddy.bundle.neuf" --all; mv -f "$d/caddy.bundle.neuf" "$d/caddy.bundle" ;;
      fermeture-alteree) echo altérée > "$W/f/x"; (cd "$W/f" && oras push --no-tty --oci-layout "$d/layout:fermeture" x:text/plain > /dev/null) ;;
      *) python3 -I "$W/modifier.py" "$v" "$PROVS" > "$W/$v.jsonl"; bundles "$d/layout" "$W/$v.jsonl" ;;
    esac
    egal "$v : code" "$(verifier "$d" "$([ "$v" != tag-deplace ] || echo bundle)")" 1
    egal "$v : premier refus, pour ce motif" "$(grep -m1 '^KO' "$d/verifier.log" | grep -cF "$(motif "$v")")" 1
    grep '^KO' "$d/verifier.log" | head -2 | cut -c1-220 | sed 's/^/     /'
  done
}

etape_rebuild() { # $1 : ligne ajoutée après l'extraction des sources (négatif)
  local R=$W/vm/r4$1 s=$W/rebuild$1.sh c u0
  [ -s "$W/vm/r3/recette/version" ] || { echo "KO   étape entrees d'abord"; exit 2; }
  [ ! -e "$R" ] || { echo "KO   dossier déjà présent : $R"; exit 2; }
  [ "$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo)" -ge 12000 ] || { echo "KO   mémoire de l'hôte insuffisante"; exit 1; }
  mkdir -p "$R" "$W/tmp$1"
  sed -e '/^sleep 20 /d' -e '/non coupé"; exit 1; }$/d' -e "s#/home/replay/caddyrv/r4#$R#g" -e "s#/home/replay/caddyrv#$W/vm#g" -e "s#/var/lib/caddyrv-buildkit#$W/bk$1#" \
    -e "s#runuser -u replay -- git#git#" -e "s#cp /bin/busybox#cp $BUSYBOX#g" -e "s#cp -a /usr/local/go #cp -a $W/go #" \
    -e "s#^buildkitd --oci-worker-snapshotter=native#buildkitd --rootless --oci-worker-binary=$C/outils/runc-nix/bin/runc --oci-worker-snapshotter=native#" "$here/rejeu-caddy/rebuild.sh" > "$s"
  # shellcheck disable=SC2016   # $E est une variable du script modifié
  [ -z "$1" ] || { sed -i '/^runuser\|^git -C .* archive /a sed -i "s/Caddy is an extensible server platform/Caddy is an extensible server platforM/" "$E/src/cmd/cobra.go"' "$s"; egal "source modifiée par le script" "$(grep -c 'platforM' "$s")" 1; }
  echo "lignes de rebuild.sh changées pour le banc : $(diff "$here/rejeu-caddy/rebuild.sh" "$s" | grep -c '^>')"; diff "$here/rejeu-caddy/rebuild.sh" "$s" | grep '^[<>]' | cut -c1-230 | sed 's/^/     /'
  u0=$(df -BM --output=used /home | tail -1 | tr -dc 0-9)
  systemctl --user set-property --runtime poc21rejeu.slice MemoryMax=5600M MemorySwapMax=0 CPUQuota=400%
  systemd-run --user --slice=poc21rejeu.slice --scope --expand-environment=no -q bash -c '
    c=/sys/fs/cgroup$(cut -d: -f3 /proc/self/cgroup); c=${c%/*}; r=0; W=$1 u0=$2 R=$3; shift 3
    ( m=0; f=0; while sleep 1; do u=$(($(df -BM --output=used /home | tail -1 | tr -dc 0-9) - u0)); [ "$u" -le "$m" ] || { m=$u; echo "$m" > "$R/disque"; }
      u=$(awk "\$1 ~ /^(anon|shmem|kernel)\$/ {t += \$2} END {print int(t / 1048576)}" "$c/memory.stat"); [ "$u" -le "$f" ] || { f=$u; echo "$f" > "$R/ferme"; }; done ) & s=$!
    "$@" || r=$?
    kill $s
    echo "cgroup ${c##*/} : pic $(($(cat "$c/memory.peak") / 1048576)) Mo sur $(($(cat "$c/memory.max") / 1048576)) ; arrêts faute de mémoire : $(sed -n "s/^oom_kill //p" "$c/memory.events")"
    echo "$r" > "$R/code"' sh "$W" "$u0" "$R" \
    env -i PATH="$C/outils/buildkit-nix/bin:$C/outils/runc-nix/bin:$ORAS:/usr/bin:/bin" HOME="$W/maison" XDG_RUNTIME_DIR="$W/maison" USER=essai DOCKER_CONFIG="$W/vide" \
    GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null "$(mise which rootlesskit)" --state-dir="$W/rk$1" --net=none sh -c 'mount --bind "$1" /tmp && exec bash "$2"' sh "$W/tmp$1" "$s" > "$R/journal" 2>&1
  c=$(cat "$R/code"); systemctl --user revert poc21rejeu.slice 2> /dev/null
  grep -E '^cgroup' "$R/journal"; sed -e '/^porteuse_\|^sortie_invite/d' -e 's/^/  /' "$R/resultat.txt" | cut -c1-260   # interfaces de l'hôte : sans objet ici, non journalisées
  [ "$c" = 0 ] || { echo "code $c ; fin des journaux :"; tail -5 "$R/journal" | cut -c1-300; tail -15 "$R/rebuild.log" | cut -c1-300; }
  echo "place écrite sur /home, plus grande valeur vue (chaque seconde, autres programmes compris) : $(cat "$R/disque") Mo ; mémoire non récupérable : $(cat "$R/ferme") Mo"
}
val() { sed -n "s/^$1=//p" "$W/vm/r4$2/resultat.txt" | cut -d' ' -f1; }

case $etape in
  entrees) etape_entrees ;;
  rebuild) etape_rebuild ""
    egal "recette de preparer-entrees : lignes trouvées" "$(grep -c '^recette_.*=OK' "$W/vm/r4/resultat.txt")" 3
    egal "témoin : l'image de build du domaine n'est pas celle de la plateforme" "$([ -n "$(val image_de_build_domaine "")" ] && [ "$(val image_de_build_domaine "")" != "$BUILDER_D" ] && echo oui || echo non)" oui
    egal "D1-3 image reconstruite" "$(val image_reconstruite "")" "$IMAGE_D"
    egal "D1-3 verdict" "$(val verdict "")" PASSED
    egal "D1-4 second moteur : binaire" "$(val binaire_go_build "")" "$(val binaire_image "")"
    egal "D1-4 binaire connu de l'étape B" "$(val binaire_image "" | cut -c1-8)" dbc6eaec
    egal "D1-4 options relues dans la recette signée" "$(sed -n 's/^options_go_build=//p' "$W/vm/r4/resultat.txt" | cut -d' ' -f1)" identiques ;;
  negatif) etape_rebuild -negatif
    egal "D1-5 verdict" "$(val verdict -negatif)" FAILED
    egal "D1-5 image différente" "$([ -n "$(val image_reconstruite -negatif)" ] && [ "$(val image_reconstruite -negatif)" != "$IMAGE_D" ] && echo oui || echo non)" oui ;;
esac
fin
