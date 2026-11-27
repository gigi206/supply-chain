#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 27/11/2026) : poussée dans le vrai Zot du bundle de la pipeline
# prefetch-sample-app signée le 27/11 (pipeline.sh signer, accord « J'autorise (Recommandé) ») :
# tache/prefetch-sample-app.sans-hermeto.signee.yaml, au tag neuf TAG du dépôt tekton/pipelines/prefetch-sample-app (jamais f2,
# qui reste sur son digest). Script frère de bundles.sh et de pipeline.sh (non touchés), dont il reprend les fonctions.
# Rien n'est signé ici et aucune clé de signature n'est lue. Ni la liste revue (taches.yml), ni le cluster ne sont touchés : seul
# Zot reçoit un manifeste, par le compte poc-ecriture (stockage/zot.json : read, create, update sur **, aucun delete ; rétention
# de ** : deleteUntagged false). Une écriture dans Zot est définitive.
#   releve      lecture seule : environnement de tkn, version et ses vérifications, références du contenu signé dans Zot, tags
#               en service, tag et digest prévus absents, liste revue déployée, droits de Zot du dépôt, mot de passe présent
#               (test -s, jamais lu), place sur sc-stockage, qui cite le dépôt de la pipeline, lecteurs de tags, lanceurs du
#               service et PipelineRuns de builds, audit de Zot dans Loki
#   repetition  le relevé utile, puis un Zot JETABLE (127.0.0.1:5077, compat docker2s2) : témoin f2, poussée de la version
#               versionnée au tag TAG égale au digest prévu, couche relue égale à la version, témoin du fuseau, refus rejoués
#               (tag déjà poussé, tag occupé, digest prévu altéré) ; aucun accès en écriture au vrai Zot, mot de passe non lu
#   pousser     SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal) : la répétition entière dans le même passage, puis,
#               si elle tient (0 écart), garde juste avant la poussée (lecture anonyme), poussée, digest relu face au prévu ;
#               après : tags en service inchangés, couche relue, liste revue inchangée, PipelineRuns nommés, audit de Zot dans Loki
# Environnement imposé (bundles.sh, m5b-republier.sh) : tkn 0.46.2 écrit l'époque 0 en heure locale, et le digest en dépend ;
# TZ=Europe/Paris (décalage +01:00) et SOURCE_DATE_EPOCH absente sont des cas contrôlés.
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash bundle-pipeline.sh releve|repetition|pousser   (journal : lanceur du brouillon)
set -uo pipefail
export LC_ALL=C
export TZ=Europe/Paris
unset SOURCE_DATE_EPOCH
cd "$(dirname "$0")" || exit 1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
B=../../bricks
O=$HOME/.cache/supply-chain-poc/08
P=$O/pki
PUB_TACHES=$P/taches.pub
MDP=$O/secrets/zot-poc-ecriture.password      # lu seulement par pousser, sous ACCORD (auth_zot de commun.sh l. 49 à 53)
REG_HOTE=192.168.161.13:5000                  # Zot depuis le poste (commun.sh l. 11)
REG=sc-stockage.poc.test:5000                 # Zot depuis les nœuds et les pods
R=127.0.0.1:5077                              # Zot jetable
SSH_OPTS=(-i "$O/ssh/id_ed25519" -o UserKnownHostsFile="$O/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes)
M=claude/focused-fermi-ul5y20
TAG=sans-hermeto
TKN_VERSION=0.46.2
DECALAGE=+01:00
LIBRE_MIN=1073741824                          # m5b-republier.sh, bundles.sh
NOM=prefetch-sample-app
DEPOT_PIPELINE=tekton/pipelines/prefetch-sample-app
# objet de l'accord : la version signée (pipeline-signer-1), son empreinte hors ligne de signature, le digest prévu de son bundle
# (Zot jetable de pipeline-signer-1, depuis la copie de travail de la signée, égale à la version)
VERSION=tache/prefetch-sample-app.sans-hermeto.signee.yaml
VERSION_SHA=983f20801b81e7113294a58cfba856e65b7eacd87f0acc460cf3c62ca4417675
SANS_SIG_SHA=c87ecbd79a3bd2d54931b5e106da789c9acc8f6a1a57b596220b36c4eb019496
PREVU=sha256:5820e5e7db551158a41b22cc39c32fd7924a9bdbe6724b5f0ef78aee621e4597
# pipeline f2 en service : son bundle et le fichier signé du 23/11 (cache de la brique 03, lu seulement), témoins de la méthode
BUNDLE_F2=sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e
CACHE_F2=$HOME/.cache/supply-chain-poc/03/f2/prefetch-sample-app-signee.yaml
CACHE_F2_SHA=6295996df3aa33573b183366a353df765911d585cf30c0e441c2bf3fe5812e26
ANNOTATIONS='{"dev.tekton.image.apiVersion":"v1beta1","dev.tekton.image.kind":"pipeline","dev.tekton.image.name":"prefetch-sample-app"}'
# tags en service dans le vrai Zot (pipeline-releve-3, bundles-pousser-1) : jamais déplacés ici
TAGS_AVANT="tekton/tasks/prefetch-gomod:f2|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
tekton/tasks/prefetch-gomod:s4b|sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
tekton/tasks/prefetch-gomod:sans-hermeto|sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550
tekton/tasks/publier-fermeture:f2|sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
tekton/tasks/publier-fermeture:sans-hermeto|sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e
tekton/pipelines/prefetch-sample-app:f2|sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e"
# huit scripts de brique qui citent tekton/ et une lecture de tags (bundles-lecteurs-tags-1), relus sur leurs lignes tekton/pipelines
LECTEURS="bricks/05-rpm-mock/m1b-pipeline.sh bricks/05-rpm-mock/m4b.sh bricks/05-rpm-mock/m4c.sh bricks/06-deb-sbuild/s5.sh
bricks/06-deb-sbuild/s6b.sh bricks/08-trust-plane/politique.sh bricks/08-trust-plane/preuves.sh bricks/10-independent-replay/replay.sh"
DEPUIS=2026-11-27T08:00:00Z                   # activité du cluster relevée depuis (avant la signature de la pipeline, 08:40 UTC)

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
empreinte_pub() { openssl pkey -pubin -in "$1" -outform DER 2>/dev/null | sha256sum | cut -c1-16; }
verifie() { tkn pipeline verify "$1" -K "$2" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
raison() { echo "     raison (tkn) : $(grep -m1 -i 'error' "$W/verif.out" | cut -c1-200)"; }   # du dernier refus (bundles.sh)
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }   # entrée vide : les boucles lisent des chaînes
digest_de() { # registre référence : digest ; « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls ; sinon « non concluant : … »
  local rc=0
  if [ "$1" = "$R" ]; then crane digest --insecure "$1/$2" < /dev/null > "$W/crane.out" 2> "$W/crane.err" || rc=$?
  else anonyme crane digest "$1/$2" > "$W/crane.out" 2> "$W/crane.err" || rc=$?; fi
  if [ "$rc" = 0 ]; then cat "$W/crane.out"
  elif grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err"; then echo absent
  else echo "non concluant : $(grep -v 'falling back on GET' "$W/crane.err" | head -c 160 | tr '\n' ' ')"; fi
}
garde() { # registre dépôt tag attendu : « libre » (tag et digest absents) ; sinon l'état, et rien n'est poussé (bundles.sh)
  local t d
  t=$(digest_de "$1" "$2:$3"); d=$(digest_de "$1" "$2@$4")
  if [ "$t" = absent ] && [ "$d" = absent ]; then echo libre
  elif [ "$t" = absent ]; then echo "tag absent, digest prévu : $d"
  else echo "tag sur : $t"; fi
}
pousser_un() { # registre dépôt tag fichier attendu : garde, poussée, digest relu face à l'attendu ; code 0 s'il est égal (bundles.sh)
  local g d rc=0
  g=$(garde "$1" "$2" "$3" "$5")
  echo "     garde de $2:$3 juste avant : $g"
  [ "$g" = libre ] || { echo "     refus : rien n'est poussé"; return 1; }
  if [ "$1" = "$R" ]; then tkn bundle push "$1/$2:$3" -f "$4" < /dev/null > "$W/tkn.out" 2>&1 || rc=$?
  else DOCKER_CONFIG=$W/auth SSL_CERT_FILE=$P/ca-poc.crt tkn bundle push "$1/$2:$3" -f "$4" < /dev/null > "$W/tkn.out" 2>&1 || rc=$?; fi
  echo "     tkn bundle push : code $rc ; $(grep -v '^$' "$W/tkn.out" | tail -1 | cut -c1-200)"
  d=$(digest_de "$1" "$2:$3")
  echo "     relu en lecture anonyme : $2:$3 -> $d"
  [ "$d" = "$5" ]
}
objet() { # fichier-a fichier-b : « égal » si les deux objets chargés (YAML ou JSON) sont égaux, sinon « différent » (bundles.sh)
  /usr/bin/python3 -I -c 'import sys, yaml
a, b = (yaml.safe_load(open(f)) for f in sys.argv[1:3])
print("égal" if a == b else "différent")' "$1" "$2" < /dev/null
}
relire() { # registre dépôt@digest : manifeste et unique couche du bundle sous $W/relu/<registre>-<nom> ; chemin de l'objet (pipeline.sh)
  local x=$W/relu/${1//[:.]/_}-${2##*/} l
  x=${x%@*}; rm -rf "$x"; mkdir -p "$x/objet"
  if [ "$1" = "$R" ]; then crane manifest --insecure "$1/$2" < /dev/null > "$x/manifeste.json"
  else anonyme crane manifest "$1/$2" > "$x/manifeste.json"; fi
  l=$(jq -r 'if (.layers | length) == 1 then .layers[0].digest else "couches" end' "$x/manifeste.json")
  if [ "$1" = "$R" ]; then crane blob --insecure "$1/${2%@*}@$l" < /dev/null > "$x/couche"
  else anonyme crane blob "$1/${2%@*}@$l" > "$x/couche"; fi
  tar -xzf "$x/couche" -C "$x/objet" 2> /dev/null
  echo "$x/objet/$(ls "$x/objet" | head -1)"
}
controle_relu() { # registre dépôt@digest fichier-signé témoin : couche relue égale au signé, différente du témoin, vérifiée
  local o
  o=$(relire "$1" "$2")
  attendu "$2 : une seule couche, un seul fichier nommé comme la pipeline" "$(jq '.layers | length' "${o%/objet/*}/manifeste.json") $(ls "${o%/*}" | paste -sd' ' -)" "1 $NOM"
  attendu "$2 : annotations de la couche" "$(jq -c '.layers[0].annotations' "${o%/objet/*}/manifeste.json")" "$ANNOTATIONS"
  attendu "$2 : objet relu égal au fichier signé ${3##*/}" "$(objet "$o" "$3")" égal
  attendu "témoin : objet relu face à ${4##*/} (autre fichier)" "$(objet "$o" "$4")" différent
  attendu "$2 : objet relu vérifié par taches.pub" "$(verifie "$o" "$PUB_TACHES")" acceptée
  attendu "$2 : objet relu refusé par la clé jetable" "$(verifie "$o" "$W/jetable.pub")" refusée
  raison
}
porte_hash() { kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]' | sha256sum | cut -c1-16; }
runs_depuis() { # instant : PipelineRuns de builds créés depuis, avec le label de déclencheur et les gestionnaires (hors sous-ressources ;
  # l'ordre de managedFields ne désigne pas le créateur : relevé 1, sample-app-deb-6391fd43)
  kubectl get pipelinerun -n builds -o json --show-managed-fields < /dev/null | jq -r --arg t "$1" '[.items[] | select(.metadata.creationTimestamp >= $t)
    | "\(.metadata.name) (\(.metadata.creationTimestamp), \(.status.conditions[0].reason // "-"), déclencheur \(.metadata.labels["poc.test/declencheur"] // "-"), gestionnaires \([.metadata.managedFields[]? | select(.subresource == null) | .manager] | unique | join(",")), pipeline \(.metadata.labels["tekton.dev/pipeline"] // "-"))"]
    | if length == 0 then "aucun" else join(" ; ") end'
}
taskruns_en_cours() { kubectl get taskrun -n builds -o json < /dev/null | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucune" else join(",") end'; }
lanceurs() { # CronJobs du service qui créent des runs dans builds (pipeline-lanceur-1) : planning, suspension, dernier lancement
  kubectl get cronjobs -n declencheurs -o json < /dev/null | jq -r '.items[] | select(.metadata.name | test("^rattrapage")) | "     \(.metadata.namespace)/\(.metadata.name) : planning \(.spec.schedule), suspendu \(.spec.suspend // false), dernier lancement \(.status.lastScheduleTime // "-")"'
}
libre_zot() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 'df -B1 --output=avail / | tail -n 1' < /dev/null | tr -d ' '; }
audit_zot() { # motif debut(epoch) : écritures du journal d'audit de Zot dans Loki, client de contrôle de la 19b (bundles.sh)
  curl -sS --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$O/secrets/controle.key" -G \
    "https://192.168.161.13:3100/loki/api/v1/query_range" --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" \
    --data-urlencode "start=$2" --data-urlencode "limit=500" < /dev/null \
    | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action != "GET" and .action != "HEAD") | "\(.time) \(.subject) \(.action) \(.object | sub("/blobs/uploads/[^?]*"; "/blobs/uploads/…")) \(.status)"' | sort
}

entree() {
  attendu "fuseau : décalage de l'époque 0 (TZ=$TZ)" "$(date -d @0 +%:z)" "$DECALAGE"
  attendu "SOURCE_DATE_EPOCH" "${SOURCE_DATE_EPOCH-absente}" absente
  attendu "tkn (client)" "$(tkn version --component client)" "$TKN_VERSION"
  echo "     crane $(crane version 2>/dev/null) ; zot $(mise exec -- zot --version 2>&1 < /dev/null | head -1 | cut -c1-120)"
  mkdir -p "$W/anonyme" && echo '{}' > "$W/anonyme/config.json"
  (umask 077 && openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable.key" 2>/dev/null \
    && openssl pkey -in "$W/jetable.key" -pubout -out "$W/jetable.pub" 2>/dev/null)
  echo "     clé publique des tâches $(empreinte_pub "$PUB_TACHES") (DER) ; clé jetable des négatifs $(empreinte_pub "$W/jetable.pub")"
}
fichiers() {
  local r k
  echo "## $VERSION"
  attendu "sha256 de la copie de travail" "$(sha256sum < "$VERSION" | cut -c1-64)" "$VERSION_SHA"
  attendu "sha256 du fichier dans la tête du dépôt ($(git rev-parse --short=8 HEAD))" "$(git show "HEAD:./$VERSION" 2> /dev/null | sha256sum | cut -c1-64)" "$VERSION_SHA"
  attendu "une seule ligne de signature" "$(grep -c 'tekton.dev/signature:' "$VERSION")" 1
  attendu "kind et metadata.name" "$(yq -r '.kind + " " + .metadata.name' "$VERSION" < /dev/null)" "Pipeline $NOM"
  attendu "empreinte hors ligne de signature (pipeline-signer-1)" "$(grep -v 'tekton.dev/signature:' "$VERSION" | sha256sum | cut -c1-64)" "$SANS_SIG_SHA"
  attendu "vérifiée par taches.pub" "$(verifie "$VERSION" "$PUB_TACHES")" acceptée
  attendu "refusée par la clé jetable" "$(verifie "$VERSION" "$W/jetable.pub")" refusée
  raison
  k=0
  for r in $(grep -v 'tekton.dev/signature:' "$VERSION" | grep -o "$REG/[a-z0-9._/-]*@sha256:[0-9a-f]\{64\}" | sort -u); do
    attendu "référence du contenu signé dans le vrai Zot : ${r#"$REG"/}" "$(digest_de "$REG_HOTE" "${r#"$REG"/}")" "${r##*@}"
    k=$((k + 1))
  done
  attendu "références par digest du contenu signé" "$k" 2
  attendu "fichier f2 en cache (brique 03, lu seulement) : sha256" "$(sha256sum < "$CACHE_F2" | cut -c1-64)" "$CACHE_F2_SHA"
}
zot_reel() { # lecture anonyme : tags en service, puis tag et digest prévus absents, relecture éprouvée sur f2
  local l d
  echo "## vrai Zot, lecture anonyme ($REG_HOTE)"
  while IFS='|' read -r l d; do attendu "tag en service $l" "$(digest_de "$REG_HOTE" "$l")" "$d"; done <<< "$TAGS_AVANT"
  attendu "garde de $DEPOT_PIPELINE:$TAG (tag et digest prévu ${PREVU:7:12} absents)" "$(garde "$REG_HOTE" "$DEPOT_PIPELINE" "$TAG" "$PREVU")" libre
  echo "     tags de $DEPOT_PIPELINE : $(anonyme crane ls "$REG_HOTE/$DEPOT_PIPELINE" 2>&1 | paste -sd' ' -)"
  echo "## relecture d'une couche dans le vrai Zot (chemin d'après la poussée), éprouvée sur le bundle en service f2"
  controle_relu "$REG_HOTE" "$DEPOT_PIPELINE@$BUNDLE_F2" "$CACHE_F2" "$VERSION"
}
jetable() { # Zot jetable : témoin f2, poussée au tag TAG, couche relue, fuseau, refus rejoués
  local x
  echo "## Zot jetable ($R, compat docker2s2 comme stockage/zot.json)"
  [ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || arret "port 5077 occupé"
  mkdir -p "$W/zot/data"
  jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot/config.json"
  mise exec -- zot serve "$W/zot/config.json" > "$W/zot/zot.log" 2>&1 &
  PID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 1; done
  tkn bundle push "$R/$DEPOT_PIPELINE:temoin" -f "$CACHE_F2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  attendu "témoin : bundle du fichier f2 en cache = bundle f2 en service" "$(digest_de "$R" "$DEPOT_PIPELINE:temoin")" "$BUNDLE_F2"
  # la poussée au tag TAG d'abord : les refus rejoués ensuite poussent le même contenu (digest prévu), que la garde refuserait
  echo "## poussée au tag $TAG (Zot jetable), depuis la version versionnée"
  attendu "$DEPOT_PIPELINE:$TAG au Zot jetable : digest égal au prévu" "$(pousser_un "$R" "$DEPOT_PIPELINE" "$TAG" "$VERSION" "$PREVU" > "$W/pu.out" && echo égal || echo écart)" égal
  sed 's/^/  /' "$W/pu.out"
  controle_relu "$R" "$DEPOT_PIPELINE@$PREVU" "$VERSION" "$CACHE_F2"
  TZ=UTC tkn bundle push "$R/$DEPOT_PIPELINE:utc" -f "$VERSION" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  x=$(digest_de "$R" "$DEPOT_PIPELINE:utc")
  attendu "témoin du fuseau : la version poussée sous TZ=UTC, digest face au prévu" "$([ "$x" = "$PREVU" ] && echo égal || echo différent)" différent
  echo "     sous TZ=UTC : $x"
  echo "## refus rejoués au Zot jetable"
  attendu "témoin : garde de $DEPOT_PIPELINE:$TAG une fois poussé (tag sur le prévu), une nouvelle poussée est refusée" "$(pousser_un "$R" "$DEPOT_PIPELINE" "$TAG" "$VERSION" "$PREVU" > "$W/pu.out" && echo poussée || echo refusée)" refusée
  sed 's/^/  /' "$W/pu.out"
  tkn bundle push "$R/$DEPOT_PIPELINE:occupe" -f "$CACHE_F2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  attendu "témoin : tag occupé par un autre digest, la poussée est refusée" "$(pousser_un "$R" "$DEPOT_PIPELINE" occupe "$VERSION" "$PREVU" > "$W/pu.out" && echo poussée || echo refusée)" refusée
  sed 's/^/  /' "$W/pu.out"
  attendu "témoin : après le refus, le tag occupé n'a pas bougé" "$(digest_de "$R" "$DEPOT_PIPELINE:occupe")" "$BUNDLE_F2"
  x=${PREVU%?}$([ "${PREVU: -1}" = 0 ] && echo 1 || echo 0)
  attendu "témoin : digest prévu altéré (${x: -4}), la poussée s'arrête sur l'écart" "$(pousser_un "$R" "$DEPOT_PIPELINE" altere "$VERSION" "$x" > "$W/pu.out" && echo poursuit || echo arrêt)" arrêt
  sed 's/^/  /' "$W/pu.out"
  kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; PID=
  attendu "Zot jetable arrêté : écoutes sur 5077" "$(ss -ltn | grep -c ':5077 ')" 0
}

releve() {
  local A=claude/argo-l3 F=poc/bricks/08-trust-plane/politique/porte/taches.yml Z=$B/08-trust-plane/stockage/zot.json b f x
  echo "# relevé avant la poussée du bundle de la pipeline, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  entree
  fichiers
  zot_reel
  echo "## liste revue : digest prévu absent (déployée, deux branches) ; empreinte de la déployée"
  echo "     taches.yml déployé (porte/porte) : $(porte_hash)"
  attendu "${PREVU:7:12} dans la liste déployée" "$(kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]' | grep -c "${PREVU#sha256:}")" 0
  for b in "$M" "$A"; do attendu "${PREVU:7:12} dans taches.yml de $b" "$(git show "$b:$F" | grep -c "${PREVU#sha256:}")" 0; done
  echo "## droits et rétention de Zot (stockage/zot.json de cette branche ; la configuration déployée n'est pas relue)"
  attendu "règles d'accès propres à tekton/ (plus précises que **)" "$(jq -r '[.http.accessControl.repositories | keys[] | select(startswith("tekton"))] | length' "$Z")" 0
  echo "     ** : $(jq -c '.http.accessControl.repositories["**"]' "$Z")"
  echo "     rétention de ** : $(jq -c '.storage.retention.policies[] | select(.repositories == ["**"])' "$Z")"
  echo "## poste et stockage"
  echo "     mot de passe de poc-ecriture : $(test -s "$MDP" && echo présent || echo ABSENT), droits $(stat -c %a "$MDP" 2>/dev/null) (jamais lu ici)"
  echo "     port 5077 : $(ss -ltn | grep -c ':5077 ') écoute(s)"
  echo "     octets libres sur / de sc-stockage (porte /var/lib/zot) : $(libre_zot) (seuil de la poussée : $LIBRE_MIN)"
  echo "## qui cite $DEPOT_PIPELINE"
  for b in "$M" "$A"; do
    echo "     code de $b (git grep depuis la racine, hors resultats/ et *.md) :"
    (cd "$(git rev-parse --show-toplevel)" && git grep -nE "pipelines/prefetch-sample-app([^-a-z0-9]|$)" "$b" -- poc tools ':(exclude)**/resultats/**' ':(exclude)*.md') \
      2> /dev/null | sed "s#^$b:##" | cut -c1-190 | sed 's/^/       /'
  done
  attendu "objets du cluster qui le citent (TriggerTemplates, CronJobs, ConfigMaps, Pipelines, Tasks)" "$(
    kubectl get triggertemplates,cronjobs,configmaps,pipelines.tekton.dev,tasks.tekton.dev -A -o json < /dev/null 2> /dev/null \
      | jq -r '[.items[] | select(tostring | test("pipelines/prefetch-sample-app")) | "\(.kind) \(.metadata.namespace)/\(.metadata.name)"] | if length == 0 then "aucun" else join(", ") end')" aucun
  # PipelineRuns : ceux de la brique 03 (f2-prefetch-*, 23/11) tirent f2 par digest (relevé 1) ; un tag neuf ne les change pas
  kubectl get pipelineruns.tekton.dev -A -o json < /dev/null > "$W/runs.json" 2> /dev/null
  echo "     PipelineRuns qui le citent : $(jq -r '[.items[] | select(tostring | test("pipelines/prefetch-sample-app")) | "\(.metadata.namespace)/\(.metadata.name) (\(.metadata.creationTimestamp), \(.status.conditions[0].reason // "-"))"] | if length == 0 then "aucun" else join(", ") end' "$W/runs.json")"
  attendu "bundles de ce dépôt cités par les PipelineRuns (pipelineRef, distincts)" "$(jq -r '[.items[] | .spec.pipelineRef.params[]? | select(.name == "bundle") | .value | select(test("pipelines/prefetch-sample-app"))] | unique | map(sub(".*@"; "")) | join(" ")' "$W/runs.json")" "$BUNDLE_F2"
  attendu "PipelineRuns qui citent le tag $TAG ou le digest prévu" "$(jq -r --arg t "prefetch-sample-app:$TAG" --arg d "${PREVU#sha256:}" '[.items[] | select(tostring | contains($t) or contains($d))] | length' "$W/runs.json")" 0
  echo "## lecteurs de tags de Zot (code de $M, hors resultats/)"
  x=$( (cd "$(git rev-parse --show-toplevel)" && git grep -nE 'tags/list|_catalog' "$M" -- poc tools ':(exclude)**/resultats/**') 2> /dev/null | sed "s#^$M:##")
  echo "     lignes qui lisent tags/list ou _catalog : $(grep -c . <<< "$x"), dans $(cut -d: -f1 <<< "$x" | sort -u | grep -c .) fichiers"
  attendu "lignes de ces lectures qui nomment tekton/" "$(grep -c 'tekton/' <<< "$x")" 0
  for f in $LECTEURS; do
    x=$( (cd "$(git rev-parse --show-toplevel)" && git show "$M:poc/$f") 2> /dev/null | grep -n 'tekton/pipelines')
    echo "     $f : $(grep -c . <<< "$x") ligne(s) tekton/pipelines, dépôts $(grep -oE 'tekton/pipelines/[a-z0-9$_{}-]+' <<< "$x" | sort -u | paste -sd' ' -)"
  done
  attendu "lignes des huit scripts qui nomment $DEPOT_PIPELINE" "$(for f in $LECTEURS; do (cd "$(git rev-parse --show-toplevel)" && git show "$M:poc/$f") 2> /dev/null; done | grep -cE "pipelines/prefetch-sample-app([^-a-z0-9]|$)")" 0
  echo "## activité du cluster : lanceurs du service, PipelineRuns de builds créés depuis $DEPUIS, TaskRuns non terminés"
  lanceurs
  echo "     PipelineRuns : $(runs_depuis "$DEPUIS")"
  echo "     TaskRuns non terminés : $(taskruns_en_cours)"
  echo "## audit de Zot dans Loki (chemin de lecture d'après la poussée) : écritures sur /v2/tekton/pipelines/ depuis 2026-11-26T20:00:00Z"
  x=$(audit_zot "/v2/tekton/pipelines/" "$(date -u -d 2026-11-26T20:00:00Z +%s)")
  echo "     $(grep -c . <<< "$x") écriture(s), sujets $(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -) ; écritures de manifeste :"
  grep '/manifests/' <<< "$x" | sed 's/^/       /'
  x=$(audit_zot "/v2/" "$(date -u -d '-1 hour' +%s)")
  echo "     témoin du chemin : écritures sur /v2/ dans la dernière heure : $(grep -c . <<< "$x"), sujets $(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -)"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

passage() { # mode : repetition ou pousser
  local mode=$1 l x t0 h0 libre
  if [ "$mode" = pousser ]; then
    : "${ACCORD:?accord nommé du propriétaire requis}"
    test -s "$MDP" || { echo "mot de passe de poc-ecriture absent"; exit 1; }
  fi
  t0=$(date -u +%FT%TZ)
  echo "# bundle de la pipeline ($mode), $t0, $(git rev-parse --short=8 HEAD)"
  [ "$mode" = pousser ] && echo "accord du propriétaire (verbatim) : « $ACCORD »"
  entree
  fichiers
  zot_reel
  jetable
  echo "## avant le vrai Zot : $N cas, $KO écart(s)"
  if [ "$mode" != pousser ]; then echo "## bilan : $N cas, $KO écart(s) (répétition : rien n'est écrit dans le vrai Zot)"; [ "$KO" = 0 ]; return; fi
  [ "$KO" = 0 ] || arret "écart avant le vrai Zot : rien n'y est poussé"
  libre=$(libre_zot)
  echo "     octets libres sur / de sc-stockage : $libre"
  [ "$libre" -ge "$LIBRE_MIN" ] 2> /dev/null || arret "octets libres sur / de sc-stockage sous $LIBRE_MIN : rien n'est poussé"
  h0=$(porte_hash)
  echo "     taches.yml déployé : $h0"
  echo "     PipelineRuns de builds créés depuis $DEPUIS : $(runs_depuis "$DEPUIS") ; TaskRuns non terminés : $(taskruns_en_cours)"
  (umask 077 && mkdir -p "$W/auth" && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG_HOTE" \
    "$(printf '%s:%s' poc-ecriture "$(cat "$MDP")" | base64 -w0)" > "$W/auth/config.json")   # auth_zot, commun.sh l. 49 à 53
  echo "## poussée dans le vrai Zot ($REG_HOTE, compte poc-ecriture, tag $TAG, tkn $(tkn version --component client), TZ=$TZ)"
  while IFS='|' read -r l x; do [ "$(digest_de "$REG_HOTE" "$l")" = "$x" ] || arret "tag en service déplacé avant la poussée : $l"; done <<< "$TAGS_AVANT"
  if pousser_un "$REG_HOTE" "$DEPOT_PIPELINE" "$TAG" "$VERSION" "$PREVU" > "$W/pu.out"; then sed 's/^/  /' "$W/pu.out"; attendu "$DEPOT_PIPELINE:$TAG poussé : digest égal au prévu" égal égal
  else sed 's/^/  /' "$W/pu.out"; attendu "$DEPOT_PIPELINE:$TAG poussé : digest égal au prévu" écart égal; find "$W/auth" -depth -delete; arret "écart sur $DEPOT_PIPELINE"; fi
  find "$W/auth" -depth -delete
  echo "## après (lecture anonyme)"
  while IFS='|' read -r l x; do attendu "tag en service inchangé : $l" "$(digest_de "$REG_HOTE" "$l")" "$x"; done <<< "$TAGS_AVANT"
  attendu "$DEPOT_PIPELINE:$TAG" "$(digest_de "$REG_HOTE" "$DEPOT_PIPELINE:$TAG")" "$PREVU"
  echo "     tags de $DEPOT_PIPELINE : $(anonyme crane ls "$REG_HOTE/$DEPOT_PIPELINE" 2>&1 | paste -sd' ' -)"
  controle_relu "$REG_HOTE" "$DEPOT_PIPELINE@$PREVU" "$VERSION" "$CACHE_F2"
  attendu "taches.yml déployé inchangé" "$(porte_hash)" "$h0"
  echo "     PipelineRuns de builds créés depuis $t0 : $(runs_depuis "$t0") ; TaskRuns non terminés : $(taskruns_en_cours)"
  # motif resserré sur le dépôt (relecture du conseiller) : un PUT de manifeste d'une autre pipeline ne termine pas l'attente
  echo "## journal d'audit de Zot dans Loki : écritures sur /v2/$DEPOT_PIPELINE/ depuis $t0 (Alloy : 60 s au plus)"
  for _ in $(seq 12); do
    x=$(audit_zot "/v2/$DEPOT_PIPELINE/" "$(date -u -d "$t0" +%s)"); [ "$(grep -c '/manifests/' <<< "$x")" -ge 1 ] && break; sleep 5
  done
  sed 's/^/     /' <<< "$x"
  echo "     lu à $(date -u +%FT%TZ) : $(grep -c . <<< "$x") écriture(s), dont $(grep -c '/manifests/' <<< "$x") de manifeste"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

case ${1:-} in
  releve|repetition|pousser)
    W=$HOME/.cache/supply-chain-argo-l3/bundle-pipeline-$1
    test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
    mkdir -p "$W" && chmod 700 "$W"
    PID=
    fin() { [ -z "$PID" ] || { kill "$PID" 2>/dev/null; sleep 1; }; find "$W" -delete 2>/dev/null; }   # authentification comprise
    ( trap fin EXIT; if [ "$1" = releve ]; then releve; else passage "$1"; fi ) 2>&1 | sed "s#$HOME#~#g"   # même en échec
    rc=${PIPESTATUS[0]}
    find "$W" -delete 2>/dev/null
    exit "$rc" ;;
  *) sed -n '2,21p' "$0"; exit 2 ;;
esac
