#!/usr/bin/env bash
# Brique 07d, étape 6 de la carte, deuxième partie : fermeture deb de sample-app à 158 paquets (verrou de la variante packaging/,
# packaging publié sous entrees/sample-app/packaging-deb@b11c99a9, deb-go-publier.log). Pipeline prefetch-deb-sample-app de la 06
# (gabarit 06-deb-sbuild/fermetures/prefetch-deb-sample-app.yaml inchangé) rendue avec la liste de la variante ; tâches de la liste
# revue inchangées (prefetch-deb@4dac0609, publier-fermeture@7fa92ad3). Écrit à sec le 26/11/2026 ; s4b.sh n'est pas modifié et son
# cache (s4b-06) est lu sans y écrire.
#   prealables  hôte, Zot JETABLE (127.0.0.1:5079) et lecture anonyme du vrai Zot : tâches dans la liste revue ; liste de la
#               variante (158 lignes, celle de la 06 moins les 4 paquets Go) ; témoin de la 06 (gabarit rendu avec la liste de
#               HEAD égal au rendu du cache de s4b, signature du cache vérifiée, contenu signé égal au rendu, copie altérée refusée,
#               bundle en service bb18243b reproduit dans le Zot jetable) ; rendu 07d (4 lignes de liste retirées, rien d'autre) ;
#               fermeture prédite : fermeture en service bb7599a2 tirée par digest, repoussée par la commande de
#               publier-fermeture (témoin : bb7599a2), puis sans les 4 paquets Go
#   signer      hôte seul, ACCORD NOMMÉ (ACCORD='<réponse>') : pipeline 07d signée une seule fois par la clé des tâches (lue par
#               tkn, jamais affichée), reprise si la signature versionnée existe ; vérifiée ; contenu signé = rendu ; négatif ;
#               bundle prédit dans le Zot jetable (deux poussées) ; signature versionnée fermetures/prefetch-deb-sample-app.signee.yaml
#   bundle      ÉCRITURE dans le vrai Zot (poc-ecriture), ACCORD NOMMÉ : tekton/pipelines/prefetch-deb-sample-app:07d, deux poussées,
#               digest égal au digest prédit
#   pipeline    cluster et Zot, ACCORD NOMMÉ : deux PipelineRuns l'un après l'autre (s6-07d-fermeture-1, -2 ; podTemplate de
#               s4b.sh, sans Kata) ; fermeture publiée égale à la fermeture prédite, deux fois ; signature de Chains
#   provenance  lecture dans Zot : provenance du premier PipelineRun vérifiée par cosign (clé de Chains), sujet, bundles,
#               InRelease ; autre clé refusée
# Prédictions : resultats/fermeture-go-predictions.md, commitées avant tout lancement.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/fermeture-go.sh <étape>   (journal : resultats/fermeture-go-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, W, S, P, bundle, signe, listee, auth_zot, purger_pr
R=$h/resultats
PKGV=$h/packaging
F06=$h/../06-deb-sbuild/fermetures
B4B=$W/s4b-06                                       # cache de s4b (reprise du 23/11) : lu, jamais écrit
T=$HOME/.cache/supply-chain-poc/07d/fermeture-go
SIGNEE=$h/fermetures/prefetch-deb-sample-app.signee.yaml
mkdir -p "$T" "$R" "$h/fermetures"

INSTANTANE=http://snapshot.debian.org/archive/debian/20261105T000000Z   # s4b.sh
INRELEASE=0584fba32e13e0ab8285fb16c27adea1ec03a73669c18702821094fd6ca86675
DEPOT_DEB=$REG/builds/fermetures/sample-app-deb
PD=$REG/tekton/tasks/prefetch-deb@sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5
PF=$REG/tekton/tasks/publier-fermeture@sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135
FERM06=sha256:bb7599a2e1cde30770fdb4405a5f9cce94de5ea5b12c358e512dfbe7d5b9f290   # fermeture en service (162)
PIPE06=sha256:bb18243b3e6e802df9475ac7d550356c5127fd8f8c340cc5bf1085ce78bb6712   # pipeline en service (cache de s4b, .ref)
CLE=$S/taches.key   # jamais lue ni affichée : passée à tkn
PUB=$P/taches.pub
ZJ=127.0.0.1:5079
PRS="s6-07d-fermeture-1 s6-07d-fermeture-2"
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
remplacer() { # source destination clé=valeur… : comme s4b.sh (@LISTE@ = fichier indenté ; commentaires non rendus)
  python3 -I - "$@" <<'FIN'
import sys
src, dst, *kv = sys.argv[1:]
paires = [a.split('=', 1) for a in kv]
r = []
for ligne in open(src, encoding='utf-8').read().split('\n'):
    if not ligne.lstrip().startswith('#'):
        for k, v in paires:
            if k == 'LISTE':
                v = open(v, encoding='utf-8').read().rstrip('\n')
            ligne = ligne.replace(f'@{k}@', v)
    r.append(ligne)
open(dst, 'w', encoding='utf-8').write('\n'.join(r))
FIN
  ! grep -n '@[A-Z_]*@' "$2" | grep -v '^[0-9]*:#' || { echo "KO   variable non rendue dans ${2##*/}" >&2; exit 1; }
}
rendre() { # verrou destination : liste « sha256 taille chemin » (s4b.sh liste), pipeline rendue
  awk '{print $4, $5, $6}' "$1" > "$2.liste"
  sed 's/^/        /' "$2.liste" > "$2.liste-indentee"
  remplacer "$F06/prefetch-deb-sample-app.yaml" "$2" "PREFETCH_DEB=$PD" "PUBLIER_FERMETURE=$PF" \
    "INSTANTANE=$INSTANTANE" "INRELEASE=$INRELEASE" "LISTE=$2.liste-indentee" "DEPOT_FERMETURE=$DEPOT_DEB"
  attendu "${2##*/} : liste rendue identique à la liste" \
    "$(yq '.spec.tasks[0].params[] | select(.name == "liste") | .value' "$2" | sed '/^$/d' | cmp - "$2.liste" && echo identique)" identique
}
verifie() { tkn pipeline verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
norme() { # comme pipeline-go.sh : annotation de signature, resources vides et « description: "" » des résultats retirés
  yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
    | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)
    | if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'
}
egal() { if cmp -s <(norme "$1") <(norme "$2"); then echo égal; else diff <(norme "$1") <(norme "$2") | head -n 10 | sed 's/^/     /' >&2; echo différent; fi; }
negatif() { # nom fichier-signé : première ligne de liste altérée (sha256 mis à zéro) : doit être refusée
  sed '0,/^        [0-9a-f]\{64\} /s//        '"$(printf '0%.0s' {1..64})"' /' "$2" > "$T/alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  case $(verifie "$T/alteree.yaml") in refusée*) attendu "$1 : négatif, copie altérée (liste)" refusée refusée ;;
    *) attendu "$1 : négatif, copie altérée (liste)" acceptée refusée ;; esac
}
ZJPID=""
zj_demarrer() { # Zot jetable (méthode de pipeline-go.sh, autre port, autre dossier)
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/07d/fermeture-go/zot -delete
  mkdir -p "$T/zot/data"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5079" | .http.compat = ["docker2s2"]' "$repo/poc/bricks/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  trap 'kill $ZJPID 2> /dev/null || true' EXIT
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_arreter() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; find ~/.cache/supply-chain-poc/07d/fermeture-go/zot -delete; }
zj_pousser() { # fichier étiquette : digest du bundle dans le Zot jetable
  tkn bundle push "$ZJ/tekton/pipelines/prefetch-deb-sample-app:$2" -f "$1" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out" >&2
  crane digest --insecure "$ZJ/tekton/pipelines/prefetch-deb-sample-app:$2"
}
pousser_fermeture() { # dossier layout : même commande que publier-fermeture (fichiers triés, bom.json exclu), digest
  local f=() p
  [ ! -e "$2" ] || { echo "KO   layout déjà présent : $2" >&2; exit 1; }
  while IFS= read -r p; do f+=("$p:application/vnd.supply-chain.deps-closure.file.v1"); done < <(cd "$1" && find . -type f ! -name bom.json | sed 's#^\./##' | LC_ALL=C sort)
  (cd "$1" && oras push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type application/vnd.supply-chain.deps-closure.v1 \
    --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$2:fermeture" "${f[@]}")
}

etape_prealables() {
  local p=$T/p d n g
  find ~/.cache/supply-chain-poc/07d/fermeture-go/p -delete 2> /dev/null || true; mkdir -p "$p"
  echo "$(tkn version | head -1) ; oras $(oras version | awk '/^Version/ {print $2}')"
  for t in "$PD" "$PF"; do listee "$t" && echo "OK   dans la liste revue : ${t#"$REG"/}" || { echo "KO   absente de la liste revue : $t" >&2; exit 1; }; done
  # F1 : listes
  git -C "$repo" show HEAD:poc/packaging/verrou-deb.txt > "$p/verrou-head.txt"
  rendre "$p/verrou-head.txt" "$p/pipeline-06.yaml"
  attendu "F1 liste de HEAD égale à celle du cache de s4b" "$(cmp -s "$p/pipeline-06.yaml.liste" "$B4B/liste.txt" && echo égal || echo différent)" égal
  rendre "$PKGV/verrou-deb.txt" "$T/prefetch-deb-sample-app.yaml"
  cp "$T/prefetch-deb-sample-app.yaml.liste" "$T/liste.txt"
  attendu "F1 liste de la variante : lignes" "$(grep -c . "$T/liste.txt")" 158
  attendu "F1 lignes retirées (chemins)" "$(comm -23 <(sort "$B4B/liste.txt") <(sort "$T/liste.txt") | awk '{print $3}' | sed 's#.*/##' | sort | paste -sd' ')" \
    "$(grep -v '^#' "$p/verrou-head.txt" | awk '$1 ~ /^golang-/ {print $6}' | sed 's#.*/##' | sort | paste -sd' ')"
  attendu "F1 lignes ajoutées" "$(comm -13 <(sort "$B4B/liste.txt") <(sort "$T/liste.txt") | wc -l)" 0
  echo "liste : $(awk '{s += $2} END {print s}' "$T/liste.txt") octets (06 : $(awk '{s += $2} END {print s}' "$B4B/liste.txt"))"
  # F2 : témoin de la 06
  attendu "F2 rendu de la 06 identique au rendu du cache de s4b" "$(cmp -s "$p/pipeline-06.yaml" "$B4B/prefetch-deb-sample-app.yaml" && echo identique || echo différent)" identique
  attendu "F2 06 : pipeline.ref du cache de s4b" "$(cut -d@ -f2 "$B4B/prefetch-deb-sample-app.ref")" "$PIPE06"
  attendu "F2 06 : signature du cache vérifiée par la clé publique" "$(verifie "$B4B/prefetch-deb-sample-app-signee.yaml")" acceptée
  attendu "F2 06 : contenu signé = rendu (comparaison sémantique)" "$(egal "$B4B/prefetch-deb-sample-app-signee.yaml" "$p/pipeline-06.yaml")" égal
  negatif "F2 06" "$B4B/prefetch-deb-sample-app-signee.yaml"
  zj_demarrer
  attendu "F2 06 : bundle de la pipeline signée du cache, poussé dans le Zot jetable" "$(zj_pousser "$B4B/prefetch-deb-sample-app-signee.yaml" temoin)" "$PIPE06"
  zj_arreter
  # F3 : rendu 07d
  d=$(diff "$p/pipeline-06.yaml" "$T/prefetch-deb-sample-app.yaml" || true)
  attendu "F3 rendu 07d contre 06 : lignes retirées, ajoutées" "$(grep -c '^<' <<< "$d") $(grep -c '^>' <<< "$d" || true)" "4 0"
  attendu "F3 lignes retirées = les 4 lignes Go de la liste" "$(grep '^<' <<< "$d" | sed 's/^< *//' | sort | sha256sum | cut -c1-64)" \
    "$(comm -23 <(sort "$B4B/liste.txt") <(sort "$T/liste.txt") | sort | sha256sum | cut -c1-64)"
  attendu "F3 YAML lisible" "$(yq '.kind + " " + .metadata.name' "$T/prefetch-deb-sample-app.yaml")" "Pipeline prefetch-deb-sample-app"
  # F4 : fermeture prédite
  mkdir -p "$p/f06"
  oras pull --no-tty --ca-file "$P/ca-poc.crt" -o "$p/f06" "$REG_HOTE/builds/fermetures/sample-app-deb@$FERM06" > /dev/null
  attendu "F4 fermeture en service : fichiers, .deb" "$(find "$p/f06" -type f | wc -l) $(find "$p/f06/miroir/pool" -type f -name '*.deb' | wc -l)" "167 162"
  attendu "F4 témoin : fermeture en service repoussée (commande de publier-fermeture)" "$(pousser_fermeture "$p/f06" "$p/l06")" "$FERM06"
  # Corrigé le 26/11/2026 après les mesures (règle du dépôt : pas de rm sur une expansion de variable) : find à racine littérale
  find ~/.cache/supply-chain-poc/07d/fermeture-go/p/f06/miroir/pool -type f \( $(comm -23 <(sort "$B4B/liste.txt") <(sort "$T/liste.txt") | awk '{n = split($3, c, "/"); printf "-name %s -o ", c[n]}') -false \) -delete
  attendu "F4 sans les 4 paquets Go : fichiers, .deb" "$(find "$p/f06" -type f | wc -l) $(find "$p/f06/miroir/pool" -type f -name '*.deb' | wc -l)" "163 158"
  attendu "F4 pool égal à la liste de la variante (sha256 taille chemin)" \
    "$(cd "$p/f06/miroir" && find pool -type f | sort | while read -r f; do echo "$(sha256sum < "$f" | cut -c1-64) $(stat -c %s "$f") $f"; done | sha256sum | cut -c1-64)" \
    "$(sort -k3 "$T/liste.txt" | sha256sum | cut -c1-64)"
  n=$(pousser_fermeture "$p/f06" "$p/l07d-1"); d=$(pousser_fermeture "$p/f06" "$p/l07d-2")
  attendu "F4 fermeture prédite, deux layouts" "$n" "$d"
  echo "$n" > "$T/fermeture-predite"
  echo "FERMETURE PRÉDITE : $DEPOT_DEB@$n"
  find ~/.cache/supply-chain-poc/07d/fermeture-go/p -delete
}

etape_signer() {
  local d1 d2
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/prefetch-deb-sample-app.yaml" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  if [ -s "$SIGNEE" ]; then
    echo "signature versionnée présente : reprise, non refaite"
  elif [ -s "$T/signee-candidate.yaml" ]; then
    echo "signature du cache (passage précédent arrêté) : reprise, non refaite"
  else
    [ -s "$CLE" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
    tkn pipeline sign "$T/prefetch-deb-sample-app.yaml" -K "$CLE" -f "$T/signee.yaml" > /dev/null
    echo "signée une fois à $(date -u +%H:%M:%S)"
    cp "$T/signee.yaml" "$T/signee-candidate.yaml"
  fi
  local s=${SIGNEE}; [ -s "$s" ] || s=$T/signee-candidate.yaml
  attendu "S1 signature vérifiée par la clé publique" "$(verifie "$s")" acceptée
  attendu "S2 contenu signé = rendu (comparaison sémantique)" "$(egal "$s" "$T/prefetch-deb-sample-app.yaml")" égal
  negatif S3 "$s"
  zj_demarrer
  d1=$(zj_pousser "$s" 07d-1); d2=$(zj_pousser "$s" 07d-2)
  zj_arreter
  attendu "S4 deux poussées dans le Zot jetable, même digest" "$d1" "$d2"
  [ -s "$SIGNEE" ] || cp "$s" "$SIGNEE"
  echo "signature versionnée : ${SIGNEE#"$repo"/}, sha256 $(sha "$SIGNEE")"
  echo "$d1" > "$T/bundle-predit"
  echo "BUNDLE PRÉDIT : $REG/tekton/pipelines/prefetch-deb-sample-app@$d1"
}

etape_bundle() {
  local d1 d2
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$SIGNEE" ] && [ -s "$T/bundle-predit" ] || { echo "KO   lancer d'abord signer" >&2; exit 1; }
  attendu "B1 signature versionnée vérifiée, égale au rendu" "$(verifie "$SIGNEE") $(egal "$SIGNEE" "$T/prefetch-deb-sample-app.yaml")" "acceptée égal"
  find ~/.cache/supply-chain-poc/07d/fermeture-go/auth -delete 2> /dev/null || true
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/fermeture-go/auth -delete 2> /dev/null || true' EXIT
  auth_zot "$T/auth/docker/config.json"
  d1=$(bundle "$SIGNEE" tekton/pipelines/prefetch-deb-sample-app 07d); d2=$(bundle "$SIGNEE" tekton/pipelines/prefetch-deb-sample-app 07d)
  attendu "B2 deux poussées sous :07d, digest égal au digest prédit" "$d1 $d2" "$(cat "$T/bundle-predit") $(cat "$T/bundle-predit")"
  echo "$REG/tekton/pipelines/prefetch-deb-sample-app@$d1" | tee "$T/pipeline.ref"
}

pr_json() { # nom : PipelineRun de s4b.sh (podTemplate du gabarit sample-app, sans Kata, PVC 1Gi)
  jq -n --arg n "$1" --arg b "$(cat "$T/pipeline.ref")" '
    {nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}} as $z
    | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"},
      spec: {pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: "prefetch-deb-sample-app"}, {name: "kind", value: "pipeline"}]},
        workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}],
        taskRunTemplate: {serviceAccountName: "build", podTemplate: $z}}}' > "$T/pr-$1.json"
}
fin_pr() { # nom : attend la fin (3600 s) ; « statut|raison|message »
  local st=""
  for _ in $(seq 1800); do
    st=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}' < /dev/null)
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kubectl get pipelinerun -n builds "$1" -o json < /dev/null | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)|\(.message | gsub("\n"; " ") | .[0:300])"'
}

etape_pipeline() {
  local pr r t p d
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/pipeline.ref" ] && [ -s "$T/fermeture-predite" ] || { echo "KO   lancer d'abord bundle et prealables" >&2; exit 1; }
  for pr in $PRS; do
    attendu "$pr absent avant" "$(kubectl get pipelinerun -n builds "$pr" -o name --ignore-not-found < /dev/null)" ""
    pr_json "$pr"
    kubectl create -f "$T/pr-$pr.json" < /dev/null > /dev/null
    echo "## $pr créé à $(date -u +%H:%M:%S) ($(cat "$T/pipeline.ref"))"
    r=$(fin_pr "$pr")
    echo "fin à $(date -u +%H:%M:%S) : $(cut -d'|' -f1,2 <<< "$r")"
    for t in $(kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$pr" -o jsonpath='{.items[*].metadata.name}' < /dev/null); do
      p=$(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.podName}' < /dev/null)
      kubectl logs -n builds "$p" --all-containers < /dev/null 2>&1 | grep -viE 'jeton|token' > "$T/$t.log" || true
      echo "### TaskRun $t ($(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.conditions[0].reason}' < /dev/null)), pod $p sur $(
        kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}, runtimeClassName « {.spec.runtimeClassName} »' < /dev/null 2> /dev/null)"
      grep -vE '^\s*$' "$T/$t.log" | grep -vE 'INFO (Downloading|Retrieving)' | tail -n 8 | cut -c1-220 | sed 's/^/     /'
    done
    mesure "P1 $pr réussi" "$(cut -d'|' -f1,2 <<< "$r")" "True|Succeeded"
    d=$(kubectl get pipelinerun -n builds "$pr" -o json < /dev/null | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
    echo "$d" > "$T/$pr.digest"
    mesure "P2 $pr : fermeture publiée égale à la fermeture prédite" "$d" "$(cat "$T/fermeture-predite")"
    mesure "P3 $pr signé par Chains" "$(signe pipelinerun "$pr")" true
  done
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_provenance() {
  local pr=s6-07d-fermeture-1 d uid
  d=$(cat "$T/$pr.digest")
  uid=$(kubectl get pipelinerun -n builds "$pr" -o jsonpath='{.metadata.uid}' < /dev/null)
  cosign verify-attestation --key "$here/resultats/chains-cle-publique.pem" --type slsaprovenance1 --insecure-ignore-tlog=true \
    --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/builds/fermetures/sample-app-deb@$d" > "$T/att.json" 2> "$T/cosign.err" || { cat "$T/cosign.err" >&2; exit 1; }
  echo "cosign verify-attestation : $(wc -l < "$T/att.json") enveloppe(s) valide(s) sur $d"
  jq -c --arg u "$uid" '.payload | @base64d | fromjson | select(.predicate.runDetails.metadata.invocationId == $u)' "$T/att.json" > "$T/prov.json"
  mesure "V1 enveloppes du PipelineRun $pr" "$(wc -l < "$T/prov.json")" 1
  mesure "V2 sujet" "$(jq -r '.subject[] | .name + "@sha256:" + .digest.sha256' "$T/prov.json" | sort -u | paste -sd' ')" "$REG/builds/fermetures/sample-app-deb@$d"
  jq -r '.predicate.buildDefinition.resolvedDependencies[] | "  \(.name // "-") \(.uri) \(.digest | to_entries | map(.key + ":" + .value) | join(","))"' "$T/prov.json" | cut -c1-200
  mesure "V3 bundles et InRelease dans resolvedDependencies" "$(jq -r '[.predicate.buildDefinition.resolvedDependencies[] | (.digest | to_entries[0].value)] | map(select(. == "'"$(cut -d: -f2 <<< "${PD#*@}")"'" or . == "'"$(cut -d: -f2 <<< "${PF#*@}")"'" or . == "'"$INRELEASE"'" or . == "'"$(cut -d@ -f2 "$T/pipeline.ref" | cut -d: -f2)"'")) | length' "$T/prov.json")" 4
  cosign verify-attestation --key "$P/taches.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/builds/fermetures/sample-app-deb@$d" > /dev/null 2>&1 && r=acceptée || r=refusée
  mesure "V4 autre clé (clé des tâches) refusée" "$r" refusée
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  j=$R/fermeture-go-$e.log; k=2
  while [ -e "$j" ]; do j=$R/fermeture-go-$e-$k.log; k=$((k + 1)); done
  case $e in
    prealables|signer|bundle|pipeline|provenance) { echo "# fermeture-go.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
