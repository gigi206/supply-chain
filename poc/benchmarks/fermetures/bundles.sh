#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 26/11/2026) : poussée dans le vrai Zot des bundles des deux tâches signées le
# 26/11 (signature.sh signer, accord « J'autorise (Recommandé) ») : tache/prefetch-gomod.v3.signee.yaml et
# tache/publier-fermeture.v2.signee.yaml, au tag neuf TAG (jamais f2 ni s4b, qui restent sur leurs digests). Script frère de
# signature.sh (non touché) et de bricks/05-rpm-mock/m5b-republier.sh (précédent de la republication de bundles signés).
# Rien n'est signé ici et aucune clé de signature n'est lue. Ni la liste revue (taches.yml), ni la pipeline, ni le cluster ne
# sont touchés : seul Zot reçoit deux manifestes, par le compte poc-ecriture (stockage/zot.json : read, create, update sur **,
# aucun delete ; rétention de ** : deleteUntagged false). Une écriture dans Zot est définitive.
#   releve      lecture seule : environnement de tkn, fichiers et leurs vérifications, références du contenu signé dans Zot, tags
#               en service, tag et digests prévus absents, liste revue déployée, ConfigMap du code, mot de passe présent (test -s,
#               jamais lu), place sur sc-stockage, lecteurs des dépôts de fermeture, autres sessions
#   repetition  le relevé utile, puis un Zot JETABLE (127.0.0.1:5077, compat docker2s2) : trois témoins, témoin du fuseau,
#               refus rejoués (tag occupé, digest prévu altéré), poussées au tag TAG égales aux digests prévus, couches relues
#               égales aux fichiers signés ; aucun accès en écriture au vrai Zot, mot de passe non lu
#   pousser     SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal) : la répétition entière dans le même passage, puis,
#               si elle tient (0 écart), garde juste avant chaque poussée (lecture anonyme), poussée, digest relu face au prévu,
#               arrêt au premier écart ; après : tags en service inchangés, couches relues, liste revue et PipelineRuns
#               inchangés, audit de Zot dans Loki
# Environnement imposé (m5b-republier.sh, RE5 à RE7 du 20/11) : tkn 0.46.2 écrit l'époque 0 en heure locale, et le digest en
# dépend ; TZ=Europe/Paris (décalage +01:00) et SOURCE_DATE_EPOCH absente sont des cas contrôlés.
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash bundles.sh releve|repetition|pousser   (journal : lanceur du brouillon)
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
TAG=sans-hermeto
TKN_VERSION=0.46.2
DECALAGE=+01:00
LIBRE_MIN=1073741824                          # m5b-republier.sh
TACHE_PY="/usr/bin/python3 -I tache.py"
CM=fermer-49f060449a
# fichier versionné | dépôt | sha256 du fichier (signature-signer-1) | digest prévu (Zot jetable de signature-signer-1)
A_POUSSER="tache/prefetch-gomod.v3.signee.yaml|tekton/tasks/prefetch-gomod|a90febef6895df00f24bab297b1b79e95ee03e49a2ff55681ae847d50162c45c|sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550
tache/publier-fermeture.v2.signee.yaml|tekton/tasks/publier-fermeture|e3e6e070d2803255548bab7cec1b7509eeddee4c2f319b33662bee555ee7643a|sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e"
# versions en service et digest de leur bundle (liste revue) : témoins de la méthode au Zot jetable (signature.sh)
TEMOINS="$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml|tekton/tasks/prefetch-gomod|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
$B/06-deb-sbuild/fermetures/prefetch-gomod.signee.yaml|tekton/tasks/prefetch-gomod|sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml|tekton/tasks/publier-fermeture|sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135"
# tags en service dans le vrai Zot (signature-releve-3) : jamais déplacés ici
TAGS_AVANT="tekton/tasks/prefetch-gomod:f2|sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
tekton/tasks/prefetch-gomod:s4b|sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f
tekton/tasks/publier-fermeture:f2|sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
tekton/pipelines/prefetch-sample-app:f2|sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e"
SERVICE_PREFETCH=$B/08-trust-plane/politique/taches/prefetch-gomod.signee.yaml
SERVICE_PUBLIER=$B/08-trust-plane/politique/taches/publier-fermeture.signee.yaml

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
empreinte_pub() { openssl pkey -pubin -in "$1" -outform DER 2>/dev/null | sha256sum | cut -c1-16; }
verifie() { tkn task verify "$1" -K "$2" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
raison() { echo "     raison (tkn) : $(grep -m1 -i 'error' "$W/verif.out" | cut -c1-200)"; }   # du dernier refus (signature.sh)
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }   # entrée vide : les boucles lisent des chaînes
digest_de() { # registre référence : digest ; « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls ; sinon « non concluant : … »
  local rc=0
  if [ "$1" = "$R" ]; then crane digest --insecure "$1/$2" < /dev/null > "$W/crane.out" 2> "$W/crane.err" || rc=$?
  else anonyme crane digest "$1/$2" < /dev/null > "$W/crane.out" 2> "$W/crane.err" || rc=$?; fi
  if [ "$rc" = 0 ]; then cat "$W/crane.out"
  elif grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err"; then echo absent
  else echo "non concluant : $(grep -v 'falling back on GET' "$W/crane.err" | head -c 160 | tr '\n' ' ')"; fi
}
garde() { # registre dépôt tag attendu : « libre » (tag et digest absents) ; sinon l'état, et rien n'est poussé
  local t d
  t=$(digest_de "$1" "$2:$3"); d=$(digest_de "$1" "$2@$4")
  if [ "$t" = absent ] && [ "$d" = absent ]; then echo libre
  elif [ "$t" = absent ]; then echo "tag absent, digest prévu : $d"
  else echo "tag sur : $t"; fi
}
pousser_un() { # registre dépôt tag fichier attendu : garde, poussée, digest relu face à l'attendu ; code 0 s'il est égal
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
objet() { # fichier-a fichier-b : « égal » si les deux objets chargés (YAML ou JSON) sont égaux, sinon « différent »
  /usr/bin/python3 -I -c 'import sys, yaml
a, b = (yaml.safe_load(open(f)) for f in sys.argv[1:3])
print("égal" if a == b else "différent")' "$1" "$2" < /dev/null
}
relire() { # registre dépôt@digest : objet de l'unique couche du bundle, écrit dans $W/relu/<nom> ; son chemin
  local x=$W/relu/${2##*/} l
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
  attendu "$2 : une seule couche, un seul fichier nommé comme la tâche" "$(jq '.layers | length' "${o%/objet/*}/manifeste.json") $(ls "${o%/*}" | paste -sd' ' -)" "1 $(basename "${2%@*}")"
  attendu "$2 : objet relu égal au fichier signé ${3##*/}" "$(objet "$o" "$3")" égal
  attendu "témoin : objet relu face à ${4##*/} (autre fichier)" "$(objet "$o" "$4")" différent
  attendu "$2 : objet relu vérifié par taches.pub" "$(verifie "$o" "$PUB_TACHES")" acceptée
  attendu "$2 : objet relu refusé par la clé jetable" "$(verifie "$o" "$W/jetable.pub")" refusée
  raison
}
porte_hash() { kubectl get cm -n porte porte -o json | jq -j '.data["taches.yml"]' | sha256sum | cut -c1-16; }
runs_depuis() { # instant : PipelineRuns de builds créés depuis, et TaskRuns non terminés
  kubectl get pipelinerun -n builds -o json | jq -r --arg t "$1" '[.items[] | select(.metadata.creationTimestamp >= $t)
    | "\(.metadata.name) (\(.metadata.creationTimestamp), \(.status.conditions[0].reason // "-"))"] | if length == 0 then "aucun" else join(" ; ") end'
}
taskruns_en_cours() { kubectl get taskrun -n builds -o json | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucune" else join(",") end'; }
libre_zot() { ssh "${SSH_OPTS[@]}" poc@192.168.161.13 'df -B1 --output=avail / | tail -n 1' < /dev/null | tr -d ' '; }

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
  local f d s a n r k
  while IFS='|' read -r f d s a; do
    n=${d##*/}
    echo "## $f"
    attendu "sha256 du fichier" "$(sha256sum < "$f" | cut -c1-64)" "$s"
    attendu "une seule ligne de signature" "$(grep -c 'tekton.dev/signature:' "$f")" 1
    attendu "metadata.name" "$(yq -r .metadata.name "$f" < /dev/null)" "$n"
    attendu "vérifié par taches.pub" "$(verifie "$f" "$PUB_TACHES")" acceptée
    attendu "refusé par la clé jetable" "$(verifie "$f" "$W/jetable.pub")" refusée
    raison
    k=0
    for r in $(grep -v 'tekton.dev/signature:' "$f" | grep -o "$REG/[a-z0-9._/-]*@sha256:[0-9a-f]\{64\}" | sort -u); do
      attendu "référence du contenu signé dans le vrai Zot : ${r#"$REG"/}" "$(digest_de "$REG_HOTE" "${r#"$REG"/}")" "${r##*@}"
      k=$((k + 1))
    done
    echo "     références par digest du contenu signé : $k"
  done <<< "$A_POUSSER"
  $TACHE_PY a_signer "$W/rendu" > /dev/null
  kubectl get cm -n builds "$CM" -o json > "$W/cm-code.json" 2> /dev/null && $TACHE_PY cm_egale "$W/cm-code.json" "$W/rendu/configmap.json" > "$W/cm.txt"
  attendu "ConfigMap $CM dans builds (lue par prefetch-gomod v3) : immuable, égale au rendu" "$(cut -d'|' -f3- "$W/cm.txt" 2>/dev/null)" "nom égal|immuable True|données égales"
}
zot_reel() { # lecture anonyme : tags en service, puis tag et digests prévus absents
  local l t d f a s n
  echo "## vrai Zot, lecture anonyme ($REG_HOTE)"
  while IFS='|' read -r l d; do attendu "tag en service $l" "$(digest_de "$REG_HOTE" "$l")" "$d"; done <<< "$TAGS_AVANT"
  while IFS='|' read -r f d s a; do
    attendu "garde de $d:$TAG (tag et digest prévu ${a:7:12} absents)" "$(garde "$REG_HOTE" "$d" "$TAG" "$a")" libre
    echo "     tags de $d : $(anonyme crane ls "$REG_HOTE/$d" 2>&1 | paste -sd' ' -)"
  done <<< "$A_POUSSER"
  echo "     tags de tekton/pipelines/prefetch-sample-app : $(anonyme crane ls "$REG_HOTE/tekton/pipelines/prefetch-sample-app" 2>&1 | paste -sd' ' -)"
  echo "## relecture d'une couche dans le vrai Zot (chemin d'après la poussée), éprouvée sur le bundle en service f2"
  controle_relu "$REG_HOTE" "tekton/tasks/prefetch-gomod@$(sed -n 1p <<< "$TEMOINS" | cut -d'|' -f3)" "$SERVICE_PREFETCH" "$(head -1 <<< "$A_POUSSER" | cut -d'|' -f1)"
}
jetable() { # Zot jetable : témoins, fuseau, refus rejoués, poussées au tag TAG, couches relues
  local f d s a x
  echo "## Zot jetable ($R, compat docker2s2 comme stockage/zot.json)"
  [ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || arret "port 5077 occupé"
  mkdir -p "$W/zot/data"
  jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot/config.json"
  mise exec -- zot serve "$W/zot/config.json" > "$W/zot/zot.log" 2>&1 &
  PID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 1; done
  while IFS='|' read -r f d a; do
    tkn bundle push "$R/$d:temoin" -f "$f" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
    attendu "témoin : bundle de ${f#"$B"/} = liste revue" "$(digest_de "$R" "$d:temoin")" "$a"
  done <<< "$TEMOINS"
  # les poussées au tag TAG d'abord : les refus rejoués ensuite poussent le même contenu (digest prévu), que la garde refuserait
  echo "## poussées au tag $TAG (Zot jetable)"
  while IFS='|' read -r f d s a; do
    attendu "$d:$TAG au Zot jetable : digest égal au prévu" "$(pousser_un "$R" "$d" "$TAG" "$f" "$a" > "$W/pu.out" && echo égal || echo écart)" égal
    sed 's/^/  /' "$W/pu.out"
    controle_relu "$R" "$d@$a" "$f" "$([ "${d##*/}" = prefetch-gomod ] && echo "$SERVICE_PREFETCH" || echo "$SERVICE_PUBLIER")"
  done <<< "$A_POUSSER"
  IFS='|' read -r f d s a <<< "$(head -1 <<< "$A_POUSSER")"
  TZ=UTC tkn bundle push "$R/$d:utc" -f "$f" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  x=$(digest_de "$R" "$d:utc")
  attendu "témoin du fuseau : $f poussé sous TZ=UTC, digest face au prévu" "$([ "$x" = "$a" ] && echo égal || echo différent)" différent
  echo "     sous TZ=UTC : $x"
  echo "## refus rejoués au Zot jetable"
  attendu "témoin : garde de $d:$TAG une fois poussé (tag sur le prévu), une nouvelle poussée est refusée" "$(pousser_un "$R" "$d" "$TAG" "$f" "$a" > "$W/pu.out" && echo poussée || echo refusée)" refusée
  sed 's/^/  /' "$W/pu.out"
  tkn bundle push "$R/$d:occupe" -f "$SERVICE_PREFETCH" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  attendu "témoin : tag occupé par un autre digest, la poussée est refusée" "$(pousser_un "$R" "$d" occupe "$f" "$a" > "$W/pu.out" && echo poussée || echo refusée)" refusée
  sed 's/^/  /' "$W/pu.out"
  attendu "témoin : après le refus, le tag occupé n'a pas bougé" "$(digest_de "$R" "$d:occupe")" "$(sed -n 1p <<< "$TEMOINS" | cut -d'|' -f3)"
  x=${a%?}$([ "${a: -1}" = 0 ] && echo 1 || echo 0)
  attendu "témoin : digest prévu altéré (${x: -4}), la poussée s'arrête sur l'écart" "$(pousser_un "$R" "$d" altere "$f" "$x" > "$W/pu.out" && echo poursuit || echo arrêt)" arrêt
  sed 's/^/  /' "$W/pu.out"
  kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; PID=
  attendu "Zot jetable arrêté : écoutes sur 5077" "$(ss -ltn | grep -c ':5077 ')" 0
}
lecteurs_fermetures() { # pour le choix du dépôt : qui lit builds/fermetures/sample-app et builds/fermetures/essai
  local M=claude/focused-fermi-ul5y20 x
  echo "## lecteurs des deux dépôts de fermeture (choix du propriétaire)"
  for x in sample-app essai; do
    echo "     builds/fermetures/$x, code de $M (git grep depuis la racine, hors resultats/ et *.md) :"
    (cd "$(git rev-parse --show-toplevel)" && git grep -nE "builds/fermetures/$x([^-a-z0-9]|$)" "$M" -- poc tools ':(exclude)**/resultats/**' ':(exclude)*.md') \
      2> /dev/null | sed "s#^$M:##" | cut -c1-190 | sed 's/^/       /'
    echo "     builds/fermetures/$x, documents *.md de $M qui le citent : $( (cd "$(git rev-parse --show-toplevel)" && git grep -lE "builds/fermetures/$x([^-a-z0-9]|$)" "$M" -- '*.md' ':(exclude)**/resultats/**') 2> /dev/null | sed "s#^$M:##" | paste -sd' ' -)"
    echo "     builds/fermetures/$x, objets du cluster qui le citent (TriggerTemplates, CronJobs, ConfigMaps, Pipelines, Tasks) : $(
      kubectl get triggertemplates,cronjobs,configmaps,pipelines.tekton.dev,tasks.tekton.dev -A -o json 2> /dev/null \
        | jq -r --arg x "builds/fermetures/$x" '[.items[] | select(tostring | test($x + "([^-a-z0-9]|$)")) | "\(.kind) \(.metadata.namespace)/\(.metadata.name)"] | if length == 0 then "aucun" else join(", ") end')"
    echo "     builds/fermetures/$x, tags dans Zot : $(anonyme crane ls "$REG_HOTE/builds/fermetures/$x" 2>&1 | awk '/^sha256-.*\.sig$/ {s++; next} /^sha256-.*\.att$/ {a++; next} {o = o " " $0} END {printf "%d .sig, %d .att, autres :%s", s, a, (o == "" ? " aucun" : o)}')"
  done
}

releve() {
  local M=claude/focused-fermi-ul5y20 A=claude/argo-l3 F=poc/bricks/08-trust-plane/politique/porte/taches.yml f d s a b x
  echo "# relevé avant la poussée des bundles, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  entree
  fichiers
  zot_reel
  echo "## liste revue : digests prévus absents (déployée, deux branches) ; empreinte de la déployée"
  echo "     taches.yml déployé (porte/porte) : $(porte_hash)"
  while IFS='|' read -r f d s a; do
    attendu "${d##*/} ${a:7:12} dans la liste déployée" "$(kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]' | grep -c "${a#sha256:}")" 0
    for b in "$M" "$A"; do attendu "${d##*/} ${a:7:12} dans taches.yml de $b" "$(git show "$b:$F" | grep -c "${a#sha256:}")" 0; done
  done <<< "$A_POUSSER"
  echo "## poste et stockage"
  echo "     mot de passe de poc-ecriture : $(test -s "$MDP" && echo présent || echo ABSENT), droits $(stat -c %a "$MDP" 2>/dev/null) (jamais lu ici)"
  echo "     port 5077 : $(ss -ltn | grep -c ':5077 ') écoute(s)"
  echo "     octets libres sur / de sc-stockage (porte /var/lib/zot) : $(libre_zot) (seuil de la poussée : $LIBRE_MIN)"
  lecteurs_fermetures
  echo "## autres sessions : PipelineRuns de builds créés depuis 2026-11-26T20:00:00Z, TaskRuns non terminés"
  echo "     $(runs_depuis 2026-11-26T20:00:00Z)"
  echo "     TaskRuns non terminés : $(taskruns_en_cours)"
  echo "## audit de Zot dans Loki (chemin de lecture d'après la poussée) : écritures sur /v2/tekton/ depuis 2026-11-26T20:00:00Z"
  x=$(audit_zot "/v2/tekton/" "$(date -u -d 2026-11-26T20:00:00Z +%s)")
  echo "     $(grep -c . <<< "$x") écriture(s), sujets $(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -) ; écritures de manifeste :"
  grep '/manifests/' <<< "$x" | sed 's/^/       /'
  echo "     dépôts écrits (toutes écritures) : $(grep -oE '/v2/tekton/[a-z]+/[a-z0-9-]+' <<< "$x" | sort | uniq -c | awk '{printf "%s (%s) ", $2, $1}')"
  x=$(audit_zot "/v2/" "$(date -u -d '-1 hour' +%s)")
  echo "     témoin du chemin : écritures sur /v2/ dans la dernière heure : $(grep -c . <<< "$x"), sujets $(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -)"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

passage() { # mode : repetition ou pousser
  local mode=$1 f d s a l x t0 h0 libre
  if [ "$mode" = pousser ]; then
    : "${ACCORD:?accord nommé du propriétaire requis}"
    test -s "$MDP" || { echo "mot de passe de poc-ecriture absent"; exit 1; }
  fi
  t0=$(date -u +%FT%TZ)
  echo "# bundles ($mode), $t0, $(git rev-parse --short=8 HEAD)"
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
  echo "     taches.yml déployé : $h0 ; autres sessions, PipelineRuns depuis 2026-11-26T20:00:00Z : $(runs_depuis 2026-11-26T20:00:00Z) ; TaskRuns non terminés : $(taskruns_en_cours)"
  (umask 077 && mkdir -p "$W/auth" && printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$REG_HOTE" \
    "$(printf '%s:%s' poc-ecriture "$(cat "$MDP")" | base64 -w0)" > "$W/auth/config.json")   # auth_zot, commun.sh l. 49 à 53
  echo "## poussées dans le vrai Zot ($REG_HOTE, compte poc-ecriture, tag $TAG, tkn $(tkn version --component client), TZ=$TZ)"
  while IFS='|' read -r f d s a; do
    while IFS='|' read -r l x; do [ "$(digest_de "$REG_HOTE" "$l")" = "$x" ] || arret "tag en service déplacé avant la poussée : $l"; done <<< "$TAGS_AVANT"
    if pousser_un "$REG_HOTE" "$d" "$TAG" "$f" "$a" > "$W/pu.out"; then sed 's/^/  /' "$W/pu.out"; attendu "$d:$TAG poussé : digest égal au prévu" égal égal
    else sed 's/^/  /' "$W/pu.out"; attendu "$d:$TAG poussé : digest égal au prévu" écart égal; arret "écart sur $d : aucune autre poussée"; fi
  done <<< "$A_POUSSER"
  find "$W/auth" -depth -delete
  echo "## après (lecture anonyme)"
  while IFS='|' read -r l x; do attendu "tag en service inchangé : $l" "$(digest_de "$REG_HOTE" "$l")" "$x"; done <<< "$TAGS_AVANT"
  while IFS='|' read -r f d s a; do
    attendu "$d:$TAG" "$(digest_de "$REG_HOTE" "$d:$TAG")" "$a"
    echo "     tags de $d : $(anonyme crane ls "$REG_HOTE/$d" 2>&1 | paste -sd' ' -)"
    controle_relu "$REG_HOTE" "$d@$a" "$f" "$([ "${d##*/}" = prefetch-gomod ] && echo "$SERVICE_PREFETCH" || echo "$SERVICE_PUBLIER")"
  done <<< "$A_POUSSER"
  attendu "taches.yml déployé inchangé" "$(porte_hash)" "$h0"
  echo "     PipelineRuns de builds créés depuis $t0 : $(runs_depuis "$t0") ; TaskRuns non terminés : $(taskruns_en_cours)"
  echo "## journal d'audit de Zot dans Loki : écritures sur tekton/tasks depuis $t0 (Alloy : 60 s au plus)"
  for _ in $(seq 12); do
    x=$(audit_zot "/v2/tekton/tasks/" "$(date -u -d "$t0" +%s)"); [ "$(grep -c '/manifests/' <<< "$x")" -ge 2 ] && break; sleep 5
  done
  sed 's/^/     /' <<< "$x"
  echo "     lu à $(date -u +%FT%TZ) : $(grep -c . <<< "$x") écriture(s), dont $(grep -c '/manifests/' <<< "$x") de manifeste"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}
audit_zot() { # motif debut(epoch) : écritures du journal d'audit de Zot dans Loki, client de contrôle de la 19b (pod.sh l. 46)
  curl -sS --cacert "$P/ca-poc.crt" --cert "$P/controle.crt" --key "$O/secrets/controle.key" -G \
    "https://192.168.161.13:3100/loki/api/v1/query_range" --data-urlencode "query={source=\"audit-zot\"} |= \"$1\"" \
    --data-urlencode "start=$2" --data-urlencode "limit=500" \
    | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action != "GET" and .action != "HEAD") | "\(.time) \(.subject) \(.action) \(.object | sub("/blobs/uploads/[^?]*"; "/blobs/uploads/…")) \(.status)"' | sort
}

case ${1:-} in
  releve|repetition|pousser)
    W=$HOME/.cache/supply-chain-argo-l3/bundles-$1
    test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
    mkdir -p "$W" && chmod 700 "$W"
    PID=
    fin() { [ -z "$PID" ] || { kill "$PID" 2>/dev/null; sleep 1; }; find "$W" -delete 2>/dev/null; }   # authentification comprise
    ( trap fin EXIT; if [ "$1" = releve ]; then releve; else passage "$1"; fi ) 2>&1 | sed "s#$HOME#~#g"   # même en échec
    rc=${PIPESTATUS[0]}
    find "$W" -delete 2>/dev/null
    exit "$rc" ;;
  *) sed -n '2,23p' "$0"; exit 2 ;;
esac
