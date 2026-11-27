#!/usr/bin/env bash
# Fermetures sans Hermeto (branche claude/argo-l3, 27/11/2026) : signature LOCALE de la pipeline prefetch-sample-app qui tire les
# deux bundles poussés le 26/11 (bundles.sh, tag sans-hermeto : tekton/tasks/prefetch-gomod@cdcd0efb…, publier-fermeture@da8ba68a…)
# et publie dans builds/fermetures/essai (choix du propriétaire du 26/11). Gabarit : celui du service, non touché
# (bricks/08-trust-plane/politique/taches/prefetch-sample-app.yaml), rendu comme prefetch.sh taches (brique 03) ; seules les trois
# valeurs changent face à la pipeline f2. Script frère de signature.sh et de bundles.sh (non touchés).
# Rien n'est écrit dans Zot ni dans le cluster (admission en --dry-run=server seulement), ni dans la liste revue (taches.yml, qui
# ne liste aucune pipeline). Le bundle de la pipeline vient au lot suivant, sur un accord à part : son digest n'existe qu'une fois
# la vraie signature faite (ECDSA aléatoire), comme pour les tâches (signature.sh puis bundles.sh).
#   releve      lecture seule : gabarit face aux deux branches, références des tâches dans Zot, tags de la pipeline, objets et code
#               qui citent tekton/pipelines/prefetch-sample-app, VerificationPolicy, tekton-references, liste revue déployée, clé
#               des tâches présente (test -s, jamais lue), version absente, autres sessions (PipelineRuns, audit de Zot dans Loki)
#   repetition  deux clés JETABLES : rendu, admission en dry-run serveur (témoin refusé), témoins de la méthode sur la pipeline f2
#               en service (fichier signé du 23/11 en cache de la brique 03, lu seulement ; couche du bundle f2), signature,
#               vérifications et négatifs, empreinte hors signature égale sous les deux clés, écarts face à f2, bundle dans un Zot
#               jetable (127.0.0.1:5077, compat docker2s2) et ses témoins ; aucune écriture dans le vrai Zot
#   signer      même chemin avec la clé des tâches (~/.cache/supply-chain-poc/08/secrets/taches.key, lue par tkn, jamais affichée),
#               SUR ACCORD NOMMÉ du propriétaire (ACCORD, recopié au journal) ; rendu et empreinte hors signature exigés égaux à ceux
#               de la répétition (constantes ci-dessous) ; si tout tient, version signée sous tache/ (absente avant) ; le digest du
#               bundle au Zot jetable devient la prédiction de la poussée
# Usage (dossier fermetures) : [ACCORD='<réponse>'] bash pipeline.sh releve|repetition|signer   (journal : lanceur du brouillon)
set -uo pipefail
export LC_ALL=C
export TZ=Europe/Paris      # bundles.sh : tkn 0.46.2 écrit l'époque 0 en heure locale, le digest en dépend
unset SOURCE_DATE_EPOCH
cd "$(dirname "$0")" || exit 1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
B=../../bricks
O=$HOME/.cache/supply-chain-poc/08
P=$O/pki
CLE_TACHES=$O/secrets/taches.key
PUB_TACHES=$P/taches.pub
REG_HOTE=192.168.161.13:5000
REG=sc-stockage.poc.test:5000
R=127.0.0.1:5077
TKN_VERSION=0.46.2
DECALAGE=+01:00
M=claude/focused-fermi-ul5y20
G_REL=poc/bricks/08-trust-plane/politique/taches/prefetch-sample-app.yaml
G=$B/08-trust-plane/politique/taches/prefetch-sample-app.yaml
NOM=prefetch-sample-app
DEPOT_PIPELINE=tekton/pipelines/prefetch-sample-app
TAG=sans-hermeto
# valeurs de la variante (bundles-pousser-1, choix du dépôt du 26/11)
REF_PREFETCH=$REG/tekton/tasks/prefetch-gomod@sha256:cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550
REF_PUBLIER=$REG/tekton/tasks/publier-fermeture@sha256:da8ba68af547e706d5d7b7ecff44b534d21b95f2dab44106556c6ba56b88660e
DEPOT=$REG/builds/fermetures/essai
# pipeline f2 en service : ses trois valeurs, son bundle, et le fichier signé du 23/11 (cache de la brique 03, lu seulement)
REF_PREFETCH_F2=$REG/tekton/tasks/prefetch-gomod@sha256:5e7e5662e6e9bdc306e30b41300f1253e52c3cc5f5323d61380d4d265111cd0c
REF_PUBLIER_F2=$REG/tekton/tasks/publier-fermeture@sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
DEPOT_F2=$REG/builds/fermetures/sample-app
BUNDLE_F2=sha256:17aff5814716d6eedbecc620389298dce057168980362a0e77d7c99398528a7e
CACHE_F2=$HOME/.cache/supply-chain-poc/03/f2/prefetch-sample-app-signee.yaml
CACHE_F2_SHA=6295996df3aa33573b183366a353df765911d585cf30c0e441c2bf3fe5812e26
# chemins qui diffèrent entre la pipeline f2 et la variante (prédiction : les trois valeurs, rien d'autre)
ECARTS_F2=".spec.tasks[0].taskRef.params[0].value .spec.tasks[1].params[0].value .spec.tasks[1].taskRef.params[0].value"
# objet de l'accord, épinglé après la répétition en brouillon du 27/11 (pipeline-repetition-1, 08:32:12 UTC, clés jetables a et b,
# 51 cas, 4 écarts : ces quatre constantes, vides) : sha256 du gabarit, du rendu, de la signée hors ligne de signature (égale sous
# les deux clés jetables), et nombre d'écarts mesuré sur f2 entre le fichier signé et la couche du bundle (signature retirée)
GABARIT_SHA=760d8b0a2bda9faaa498e4ee39bf359e74c065215db2ec99fae8ca8dc8f1c8d3
RENDU_SHA=19b9f946109b58438c9ab29f7a83def38c5d5b44f353805585b3f59aef6746ca
SANS_SIG_SHA=c87ecbd79a3bd2d54931b5e106da789c9acc8f6a1a57b596220b36c4eb019496
ECARTS_COUCHE_F2=0
VERSION=tache/prefetch-sample-app.sans-hermeto.signee.yaml

N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
empreinte_pub() { openssl pkey -pubin -in "$1" -outform DER 2>/dev/null | sha256sum | cut -c1-16; }
verifie() { tkn pipeline verify "$1" -K "$2" < /dev/null > "$W/verif.out" 2>&1 && echo acceptée || echo refusée; }
refus() { # titre fichier clé-publique : « refusée » attendu, puis la raison donnée par tkn
  attendu "$1" "$(verifie "$2" "$3")" refusée
  echo "     raison (tkn) : $(grep -m1 -i 'error' "$W/verif.out" | cut -c1-200)"
}
admission() { # fichier : code de kubectl create --dry-run=server -n builds (rien n'est créé) ; message dans $W/admission.err
  local rc=0
  kubectl create --dry-run=server -n builds -f "$1" < /dev/null > "$W/admission.out" 2> "$W/admission.err" || rc=$?
  echo "$rc"
}
sans_sig() { grep -v 'tekton.dev/signature:' "$1" | sha256sum | cut -c1-64; }
anonyme() { DOCKER_CONFIG=$W/anonyme SSL_CERT_FILE=$P/ca-poc.crt "$@" < /dev/null; }
digest_de() { # registre référence : digest ; « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls (bundles.sh)
  local rc=0
  if [ "$1" = "$R" ]; then crane digest --insecure "$1/$2" < /dev/null > "$W/crane.out" 2> "$W/crane.err" || rc=$?
  else anonyme crane digest "$1/$2" > "$W/crane.out" 2> "$W/crane.err" || rc=$?; fi
  if [ "$rc" = 0 ]; then cat "$W/crane.out"
  elif grep -qE 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$W/crane.err"; then echo absent
  else echo "non concluant : $(grep -v 'falling back on GET' "$W/crane.err" | head -c 160 | tr '\n' ' ')"; fi
}
relire() { # registre dépôt@digest : manifeste et unique couche du bundle sous $W/relu/<nom> ; chemin de l'objet (bundles.sh)
  local x=$W/relu/${1//[:.]/_}-${2##*/} l   # un dossier par registre : la couche f2 du vrai Zot reste lisible
  x=${x%@*}; rm -rf "$x"; mkdir -p "$x/objet"
  if [ "$1" = "$R" ]; then crane manifest --insecure "$1/$2" < /dev/null > "$x/manifeste.json"
  else anonyme crane manifest "$1/$2" > "$x/manifeste.json"; fi
  l=$(jq -r 'if (.layers | length) == 1 then .layers[0].digest else "couches" end' "$x/manifeste.json")
  if [ "$1" = "$R" ]; then crane blob --insecure "$1/${2%@*}@$l" < /dev/null > "$x/couche"
  else anonyme crane blob "$1/${2%@*}@$l" > "$x/couche"; fi
  tar -xzf "$x/couche" -C "$x/objet" 2> /dev/null
  echo "$x/objet/$(ls "$x/objet" | head -1)"
}
ecarts() { # fichier-a fichier-b strict|vides : objets chargés (YAML ou JSON), signature retirée ; 1re ligne le nombre d'écarts,
  # puis « chemin : a -> b » ; « vides » ignore une clé présente d'un seul côté si sa valeur est vide ("", null, [], {})
  /usr/bin/python3 -I -c 'import sys, json, yaml
def charge(f):
    o = yaml.safe_load(open(f))
    a = (o.get("metadata") or {}).get("annotations") or {}
    a.pop("tekton.dev/signature", None)
    if not a:
        o["metadata"].pop("annotations", None)
    return o
vides = sys.argv[3] == "vides"
out = []
def parcours(a, b, p):
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k in a and k in b:
                parcours(a[k], b[k], p + "." + k)
            elif not (vides and (a.get(k, b.get(k)) in ("", None, [], {}))):
                out.append("%s.%s : %s -> %s" % (p, k, json.dumps(a[k]) if k in a else "absent", json.dumps(b[k]) if k in b else "absent"))
    elif isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        for i, (x, y) in enumerate(zip(a, b)):
            parcours(x, y, "%s[%d]" % (p, i))
    elif a != b:
        out.append("%s : %s -> %s" % (p, json.dumps(a), json.dumps(b)))
parcours(charge(sys.argv[1]), charge(sys.argv[2]), "")
print(len(out))
print("\n".join(out))' "$1" "$2" "$3" < /dev/null
}
chemins() { tail -n +2 "$1" | sed 's/ : .*//' | sort | paste -sd' ' -; }   # chemins d'une sortie d'ecarts, triés
rendre() { # prefetch gomod publier dépôt sortie : rendu du gabarit (prefetch.sh l. 264 et 265)
  sed -e "s#@PREFETCH_TACHE@#$1#" -e "s#@PUBLIER_FERMETURE@#$2#" -e "s#@DEPOT_FERMETURE@#$3#" "$G" > "$4"
}
porte_hash() { kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]' | sha256sum | cut -c1-16; }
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
  mkdir -p "$W/anonyme" && echo '{}' > "$W/anonyme/config.json"
  (umask 077 && for k in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/jetable-$k.key" 2>/dev/null
     openssl pkey -in "$W/jetable-$k.key" -pubout -out "$W/jetable-$k.pub" 2>/dev/null; done)
}
zot_reel() { # lecture anonyme : références des tâches, tags de la pipeline
  echo "## vrai Zot, lecture anonyme ($REG_HOTE)"
  attendu "tekton/tasks/prefetch-gomod:$TAG" "$(digest_de "$REG_HOTE" "tekton/tasks/prefetch-gomod:$TAG")" "${REF_PREFETCH##*@}"
  attendu "tekton/tasks/publier-fermeture:$TAG" "$(digest_de "$REG_HOTE" "tekton/tasks/publier-fermeture:$TAG")" "${REF_PUBLIER##*@}"
  attendu "$DEPOT_PIPELINE:f2 (en service)" "$(digest_de "$REG_HOTE" "$DEPOT_PIPELINE:f2")" "$BUNDLE_F2"
  attendu "$DEPOT_PIPELINE:$TAG" "$(digest_de "$REG_HOTE" "$DEPOT_PIPELINE:$TAG")" absent
  echo "     tags de $DEPOT_PIPELINE : $(anonyme crane ls "$REG_HOTE/$DEPOT_PIPELINE" 2>&1 | paste -sd' ' -)"
}

releve() {
  local A=claude/argo-l3 F=poc/bricks/08-trust-plane/politique/porte/taches.yml b x
  echo "# relevé avant la signature de la pipeline, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  entree
  echo "## gabarit de la pipeline face aux deux branches"
  echo "     $G_REL : poste $(sha256sum < "$G" | cut -c1-64)"
  for b in "$M" "$A"; do echo "     $b : $(git show "$b:$G_REL" | sha256sum | cut -c1-64)"; done
  echo "     derniers commits du gabarit sur $M : $(git log --format='%h %cI' -3 "$M" -- ":/$G_REL" | paste -sd' ' -)"
  zot_reel
  echo "## qui cite $DEPOT_PIPELINE"
  for b in "$M" "$A"; do
    echo "     code de $b (git grep depuis la racine, hors resultats/ et *.md) :"
    (cd "$(git rev-parse --show-toplevel)" && git grep -nE "pipelines/prefetch-sample-app([^-a-z0-9]|$)" "$b" -- poc tools ':(exclude)**/resultats/**' ':(exclude)*.md') \
      2> /dev/null | sed "s#^$b:##" | cut -c1-190 | sed 's/^/       /'
  done
  echo "     objets du cluster (TriggerTemplates, CronJobs, ConfigMaps, Pipelines, Tasks) : $(
    kubectl get triggertemplates,cronjobs,configmaps,pipelines.tekton.dev,tasks.tekton.dev -A -o json < /dev/null 2> /dev/null \
      | jq -r '[.items[] | select(tostring | test("pipelines/prefetch-sample-app")) | "\(.kind) \(.metadata.namespace)/\(.metadata.name)"] | if length == 0 then "aucun" else join(", ") end')"
  echo "     Pipelines de builds : $(kubectl get pipelines.tekton.dev -n builds -o name < /dev/null 2>&1 | paste -sd' ' - | sed 's/^$/aucune/')"
  echo "## vérification par Tekton (trusted resources) et admission"
  kubectl get verificationpolicies.tekton.dev -A -o json < /dev/null | jq -r '.items[] | "     \(.metadata.namespace)/\(.metadata.name) : mode \(.spec.mode), motifs \([.spec.resources[].pattern] | join(" "))"'
  kubectl get verificationpolicies.tekton.dev -n builds taches-plateforme -o json < /dev/null | jq -r '.spec.authorities[0].key.data' > "$W/vp.pub"
  attendu "clé de taches-plateforme = taches.pub du poste (DER)" "$(empreinte_pub "$W/vp.pub")" "$(empreinte_pub "$PUB_TACHES")"
  x=$(kubectl get verificationpolicies.tekton.dev -n builds taches-plateforme -o json < /dev/null | jq -r '.spec.resources[0].pattern')
  attendu "motif de taches-plateforme (ancré) : $REG/$DEPOT_PIPELINE" "$(/usr/bin/python3 -I -c 'import re, sys; print("couvert" if re.fullmatch(sys.argv[1], sys.argv[2]) else "hors motif")' "$x" "$REG/$DEPOT_PIPELINE")" couvert
  kubectl get cm -n tekton-pipelines feature-flags -o json < /dev/null | jq -r '.data | "     feature-flags : trusted-resources-verification-no-match-policy=\(.["trusted-resources-verification-no-match-policy"])"'
  x=$(kubectl get validatingpolicies.policies.kyverno.io tekton-references -o json < /dev/null | jq -r '.spec.variables[] | select(.name == "pipeline") | .expression')
  echo "     tekton-references, variable pipeline : $x"
  echo "## liste revue"
  echo "     taches.yml déployé (porte/porte) : $(porte_hash) ; lignes citant tekton/pipelines : $(kubectl get cm -n porte porte -o json < /dev/null | jq -j '.data["taches.yml"]' | grep -c 'tekton/pipelines')"
  for b in "$M" "$A"; do echo "     taches.yml de $b : lignes citant tekton/pipelines : $(git show "$b:$F" | grep -c 'tekton/pipelines')"; done
  echo "## dépôt de la fermeture (lot du PipelineRun, rien à faire ici)"
  echo "     builds/fermetures/essai : tags $(anonyme crane ls "$REG_HOTE/builds/fermetures/essai" 2>&1 | paste -sd' ' - | sed 's/^$/aucun/')"
  echo "## poste"
  echo "     clé des tâches : $(test -s "$CLE_TACHES" && echo présente || echo ABSENTE), droits $(stat -c %a "$CLE_TACHES" 2>/dev/null) (jamais lue ici)"
  echo "     version à écrire : $VERSION $(test -e "$VERSION" && echo PRÉSENTE || echo absente) ; fichier f2 en cache : sha256 $(sha256sum < "$CACHE_F2" | cut -c1-64)"
  echo "     port 5077 : $(ss -ltn | grep -c ':5077 ') écoute(s)"
  echo "## autres sessions"
  echo "     PipelineRuns de builds créés depuis 2026-11-26T20:00:00Z : $(kubectl get pipelinerun -n builds -o json < /dev/null | jq -r '[.items[] | select(.metadata.creationTimestamp >= "2026-11-26T20:00:00Z") | "\(.metadata.name) (\(.metadata.creationTimestamp), \(.status.conditions[0].reason // "-"))"] | if length == 0 then "aucun" else join(" ; ") end')"
  echo "     TaskRuns non terminés : $(kubectl get taskrun -n builds -o json < /dev/null | jq -r '[.items[] | select((.status.completionTime // "") == "") | .metadata.name] | if length == 0 then "aucune" else join(",") end')"
  x=$(audit_zot "/v2/" "$(date -u -d 2026-11-26T23:06:00Z +%s)")
  echo "     audit de Zot (Loki) : écritures sur /v2/ depuis 2026-11-26T23:06:00Z (après la poussée des tâches) : $(grep -c . <<< "$x"), sujets $(awk 'NF {print $2}' <<< "$x" | sort -u | paste -sd' ' -)"
  echo "     dépôts écrits : $(grep -oE '/v2/[a-z0-9/-]+/(manifests|blobs)' <<< "$x" | sed -E 's#/(manifests|blobs)$##' | sort | uniq -c | awk '{printf "%s (%s) ", $2, $1}')"
  x=$(audit_zot "/v2/" "$(date -u -d '-1 hour' +%s)")
  echo "     témoin du chemin : écritures sur /v2/ dans la dernière heure : $(grep -c . <<< "$x")"
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

passage() { # mode : repetition (clés jetables) ou signer (clé des tâches, sur accord)
  local mode=$1 cle pub autre x d a b o v
  if [ "$mode" = signer ]; then
    : "${ACCORD:?accord nommé du propriétaire requis}"
    for x in "$GABARIT_SHA" "$RENDU_SHA" "$SANS_SIG_SHA" "$ECARTS_COUCHE_F2"; do [ -n "$x" ] || { echo "constantes de la répétition non épinglées"; exit 1; }; done
    test ! -e "$VERSION" || { echo "version déjà écrite : $VERSION"; exit 1; }
    test -s "$CLE_TACHES" || { echo "clé des tâches absente"; exit 1; }
  fi
  [ "$(ss -ltn | grep -c ':5077 ')" = 0 ] || { echo "port 5077 occupé"; exit 1; }
  entree
  if [ "$mode" = signer ]; then cle=$CLE_TACHES; pub=$PUB_TACHES; autre=$W/jetable-a.pub
  else cle=$W/jetable-a.key; pub=$W/jetable-a.pub; autre=$PUB_TACHES; fi
  if [ "$(readlink -f "$cle")" = "$(readlink -f "$CLE_TACHES")" ] && [ -z "${ACCORD:-}" ]; then echo "clé des tâches sans accord : refusé"; exit 1; fi
  echo "# signature locale de la pipeline ($mode), $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), tkn $(tkn version --component client)"
  [ "$mode" = signer ] && echo "accord du propriétaire (verbatim) : « $ACCORD »"
  echo "clé de signature : $([ "$mode" = signer ] && echo "clé des tâches" || echo "jetable a") ; publique $(empreinte_pub "$pub") (DER) ; autre clé des négatifs : $(empreinte_pub "$autre")"
  echo "## 1. rendu (gabarit du service, trois valeurs)"
  attendu "sha256 du gabarit" "$(sha256sum < "$G" | cut -c1-64)" "${GABARIT_SHA:-à épingler}"
  attendu "gabarit égal à celui de $M" "$(cmp -s "$G" <(git show "$M:$G_REL") && echo égal || echo différent)" égal
  rendre "$REF_PREFETCH" "$REF_PUBLIER" "$DEPOT" "$W/rendu.yaml"
  rendre "$REF_PREFETCH_F2" "$REF_PUBLIER_F2" "$DEPOT_F2" "$W/rendu-f2.yaml"
  attendu "variables non rendues (hors commentaires)" "$(grep -n '@[A-Z_]*@' "$W/rendu.yaml" | grep -vc '^[0-9]*:#')" 0
  attendu "sha256 du rendu" "$(sha256sum < "$W/rendu.yaml" | cut -c1-64)" "${RENDU_SHA:-à épingler}"
  attendu "références de tâches du rendu" "$(yq -r '.spec.tasks[].taskRef.params[] | select(.name == "bundle") | .value' "$W/rendu.yaml" < /dev/null | paste -sd' ' -)" "$REF_PREFETCH $REF_PUBLIER"
  attendu "dépôt passé à publier-fermeture" "$(yq -r '.spec.tasks[] | select(.name == "publier") | .params[] | select(.name == "depot") | .value' "$W/rendu.yaml" < /dev/null)" "$DEPOT"
  attendu "metadata.name" "$(yq -r .metadata.name "$W/rendu.yaml" < /dev/null)" "$NOM"
  echo "## 2. admission en dry-run serveur (rien n'est créé)"
  attendu "rendu admis (code de kubectl)" "$(admission "$W/rendu.yaml")" 0
  /usr/bin/python3 -I -c 'import sys, yaml; p = yaml.safe_load(open(sys.argv[1])); p["spec"]["tasks"][1]["name"] = "Publier_Invalide"; print(yaml.safe_dump(p), end="")' \
    "$W/rendu.yaml" > "$W/invalide.yaml" < /dev/null
  attendu "témoin : nom de tâche invalide refusé (code de kubectl non nul)" "$([ "$(admission "$W/invalide.yaml")" != 0 ] && echo refusé || echo admis)" refusé
  echo "     message : $(head -c 220 "$W/admission.err" | tr '\n' ' ')"
  echo "## 3. témoins de la méthode sur la pipeline f2 en service"
  attendu "fichier signé f2 en cache (brique 03, lu seulement) : sha256" "$(sha256sum < "$CACHE_F2" | cut -c1-64)" "$CACHE_F2_SHA"
  attendu "f2 en cache : vérifié par taches.pub" "$(verifie "$CACHE_F2" "$PUB_TACHES")" acceptée
  refus "f2 en cache : refusé par la clé jetable b" "$CACHE_F2" "$W/jetable-b.pub"
  tkn pipeline sign "$W/rendu-f2.yaml" -K "$W/jetable-a.key" -f "$W/f2-jetable.yaml" > /dev/null 2>&1
  attendu "gabarit rendu aux valeurs f2, signé (clé jetable a), hors signature, face au fichier f2" "$(cmp -s <(grep -v 'tekton.dev/signature:' "$W/f2-jetable.yaml") <(grep -v 'tekton.dev/signature:' "$CACHE_F2") && echo égal || echo différent)" égal
  o=$(relire "$REG_HOTE" "$DEPOT_PIPELINE@$BUNDLE_F2")
  attendu "couche du bundle f2 : un fichier nommé comme la pipeline" "$(ls "${o%/*}" | paste -sd' ' -)" "$NOM"
  ecarts "$CACHE_F2" "$o" strict > "$W/ecarts-couche.txt"
  attendu "fichier f2 face à la couche du bundle f2 (écarts, signature retirée)" "$(head -1 "$W/ecarts-couche.txt")$(tail -n +2 "$W/ecarts-couche.txt" | grep -v '^$' | sed 's/^/ | /' | tr -d '\n')" "${ECARTS_COUCHE_F2:-à épingler}"
  attendu "couche f2 : signature égale à celle du fichier f2" "$(yq -r '.metadata.annotations["tekton.dev/signature"]' "$o" < /dev/null | cmp -s - <(yq -r '.metadata.annotations["tekton.dev/signature"]' "$CACHE_F2" < /dev/null) && echo égale || echo différente)" égale
  attendu "couche f2 : vérifiée par taches.pub" "$(verifie "$o" "$PUB_TACHES")" acceptée
  echo "## 4. signature (tkn pipeline sign), vérifications, négatifs"
  # arrêt avant toute signature si une étape précédente a un écart : la clé ne signe qu'un objet tenu (répétition comprise)
  [ "$KO" = 0 ] || { echo "ARRÊT : $KO écart(s) avant la signature, rien n'est signé"; echo "## bilan : $N cas, $KO écart(s)"; exit 1; }
  tkn pipeline sign "$W/rendu.yaml" -K "$cle" -f "$W/signee.yaml" > "$W/sign.out" 2>&1; attendu "tkn pipeline sign" "$?" 0
  attendu "signée : vérifiée par sa clé publique" "$(verifie "$W/signee.yaml" "$pub")" acceptée
  refus "signée : refusée par l'autre clé" "$W/signee.yaml" "$autre"
  attendu "signée : une seule ligne de signature" "$(grep -c 'tekton.dev/signature:' "$W/signee.yaml")" 1
  ecarts "$W/rendu.yaml" "$W/signee.yaml" vides > "$W/e.txt"
  attendu "signée face au rendu, champs vides exceptés" "$(head -1 "$W/e.txt")" 0
  ecarts "$W/rendu.yaml" "$W/signee.yaml" strict > "$W/e.txt"
  echo "     écarts stricts face au rendu (champs vides ajoutés par tkn) : $(head -1 "$W/e.txt") ; $(tail -n +2 "$W/e.txt" | paste -sd';' -)"
  attendu "signée : empreinte hors signature" "$(sans_sig "$W/signee.yaml")" "${SANS_SIG_SHA:-à épingler}"
  if [ "$mode" != signer ]; then
    tkn pipeline sign "$W/rendu.yaml" -K "$W/jetable-b.key" -f "$W/signee-b.yaml" > /dev/null 2>&1
    attendu "empreinte hors signature égale sous la clé b" "$(sans_sig "$W/signee-b.yaml")" "$(sans_sig "$W/signee.yaml")"
    attendu "lignes de signature sous les clés a et b" "$(cmp -s <(grep 'tekton.dev/signature:' "$W/signee.yaml") <(grep 'tekton.dev/signature:' "$W/signee-b.yaml") && echo égales || echo différentes)" différentes
  fi
  sed "s/cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e550/cdcd0efbf44da8221d4689fff8decdda8feafa44d2920a4dc43aa33ae004e551/" "$W/signee.yaml" > "$W/alteree-1.yaml"
  refus "négatif : référence de prefetch-gomod changée (dernier chiffre)" "$W/alteree-1.yaml" "$pub"
  sed "s#builds/fermetures/essai#builds/fermetures/sample-app#" "$W/signee.yaml" > "$W/alteree-2.yaml"
  refus "négatif : dépôt de la fermeture remis à sample-app" "$W/alteree-2.yaml" "$pub"
  /usr/bin/python3 -I -c 'import sys, yaml; p = yaml.safe_load(open(sys.argv[1])); del p["spec"]["tasks"][1]["runAfter"]; print(yaml.safe_dump(p), end="")' \
    "$W/signee.yaml" > "$W/alteree-3.yaml" < /dev/null
  refus "négatif : runAfter de publier retiré" "$W/alteree-3.yaml" "$pub"
  for x in 1 2 3; do attendu "négatif $x : le fichier altéré diffère de la signée" "$(cmp -s "$W/alteree-$x.yaml" "$W/signee.yaml" && echo identique || echo différent)" différent; done
  attendu "signée admise (code de kubectl)" "$(admission "$W/signee.yaml")" 0
  echo "## 5. écarts face à la pipeline f2 en service (fichier signé, signature retirée)"
  ecarts "$CACHE_F2" "$W/signee.yaml" strict > "$W/e.txt"
  tail -n +2 "$W/e.txt" | sed 's/^/     /'
  attendu "chemins qui diffèrent de f2" "$(chemins "$W/e.txt")" "$ECARTS_F2"
  echo "## 6. bundle dans un Zot jetable ($R, compat docker2s2 comme stockage/zot.json)"
  mkdir -p "$W/zot/data"
  jq --arg d "$W/zot/data" '.storage.rootDirectory = $d | .http.port = "5077" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$W/zot/config.json"
  mise exec -- zot serve "$W/zot/config.json" > "$W/zot/zot.log" 2>&1 &
  PID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$R/v2/" > /dev/null 2>&1 && break; sleep 1; done
  tkn bundle push "$R/$DEPOT_PIPELINE:temoin" -f "$CACHE_F2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  attendu "témoin : bundle du fichier f2 en cache = bundle f2 en service" "$(digest_de "$R" "$DEPOT_PIPELINE:temoin")" "$BUNDLE_F2"
  tkn bundle push "$R/$DEPOT_PIPELINE:temoin-couche" -f "$o" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  attendu "témoin : bundle de l'objet extrait de la couche f2 = bundle f2 en service" "$(digest_de "$R" "$DEPOT_PIPELINE:temoin-couche")" "$BUNDLE_F2"
  TZ=UTC tkn bundle push "$R/$DEPOT_PIPELINE:utc" -f "$CACHE_F2" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"
  x=$(digest_de "$R" "$DEPOT_PIPELINE:utc")
  attendu "témoin du fuseau : fichier f2 poussé sous TZ=UTC, face au bundle f2" "$([ "$x" = "$BUNDLE_F2" ] && echo égal || echo différent)" différent
  for x in a b; do tkn bundle push "$R/$DEPOT_PIPELINE:$x" -f "$W/signee.yaml" < /dev/null > "$W/tkn.out" 2>&1 || cat "$W/tkn.out"; done
  a=$(digest_de "$R" "$DEPOT_PIPELINE:a"); b=$(digest_de "$R" "$DEPOT_PIPELINE:b")
  attendu "signée : digest du bundle bien formé" "$(grep -cE '^sha256:[0-9a-f]{64}$' <<< "$a")" 1
  attendu "signée : deux poussées, même digest" "$b" "${a:-vide}"
  v=$(relire "$R" "$DEPOT_PIPELINE@$a")
  attendu "couche relue : nombre de couches, fichier" "$(jq '.layers | length' "${v%/objet/*}/manifeste.json") $(ls "${v%/*}" | paste -sd' ' -)" "1 $NOM"
  attendu "couche relue : annotations" "$(jq -c '.layers[0].annotations' "${v%/objet/*}/manifeste.json")" '{"dev.tekton.image.apiVersion":"v1beta1","dev.tekton.image.kind":"pipeline","dev.tekton.image.name":"prefetch-sample-app"}'
  attendu "couche relue face à la signée (écarts, signature retirée)" "$(ecarts "$W/signee.yaml" "$v" strict | head -1)" 0
  attendu "couche relue : signature égale à celle de la signée" "$(yq -r '.metadata.annotations["tekton.dev/signature"]' "$v" < /dev/null | cmp -s - <(yq -r '.metadata.annotations["tekton.dev/signature"]' "$W/signee.yaml" < /dev/null) && echo égale || echo différente)" égale
  attendu "couche relue : vérifiée par la clé publique" "$(verifie "$v" "$pub")" acceptée
  echo "BUNDLE|$DEPOT_PIPELINE|$a$([ "$mode" = signer ] && echo " (prédiction de la poussée)")"
  kill "$PID" 2>/dev/null; wait "$PID" 2>/dev/null; PID=
  attendu "Zot jetable arrêté : écoutes sur 5077" "$(ss -ltn | grep -c ':5077 ')" 0
  zot_reel
  if [ "$mode" = signer ]; then d=$VERSION; else mkdir -p "$W/tache"; d=$W/$VERSION; fi
  if [ "$KO" = 0 ]; then
    echo "## 7. version signée ($([ "$mode" = signer ] && echo "sous tache/" || echo "dans le dossier de travail, effacé"))"
    cp "$W/signee.yaml" "$d"
    attendu "version écrite, égale à la signée" "$(cmp -s "$W/signee.yaml" "$d" && echo oui)" oui
    echo "     ${d#"$W"/} : sha256 $(sha256sum < "$d" | cut -c1-64)"
  else echo "écart : version NON écrite"; fi
  echo "## bilan : $N cas, $KO écart(s)"
  [ "$KO" = 0 ]
}

case ${1:-} in
  releve|repetition|signer)
    W=$HOME/.cache/supply-chain-argo-l3/pipeline-$1
    test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
    mkdir -p "$W" && chmod 700 "$W"
    PID=
    fin() { [ -z "$PID" ] || { kill "$PID" 2>/dev/null; sleep 1; }; find "$W" -delete 2>/dev/null; }   # clés jetables comprises
    ( trap fin EXIT; if [ "$1" = releve ]; then releve; else passage "$1"; fi ) 2>&1 | sed "s#$HOME#~#g"   # même en échec
    rc=${PIPESTATUS[0]}
    find "$W" -delete 2>/dev/null
    exit "$rc" ;;
  *) sed -n '2,22p' "$0"; exit 2 ;;
esac
