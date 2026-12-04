#!/usr/bin/env bash
# Banc Argo, jalon 1c de l'ADR 0008, passe B1 (à sec) : manifestes de service (deploiement-service/) et pods de sample-app-v1
# formés comme le contrôleur d'Argo v4.1.6 (pods-service.py), jugés au CLI de Kyverno 1.19.2 règle par règle
# (--policy-report --output-format json, comme durcissement.sh de la 08c). Quatre jeux de règles :
#   service  politiques du service à e91e91eb : 08 politique/admission.yaml, et 08c durcissement.yaml passé en Deny comme le
#            fait regles_deny (h5_deny, 06/11/2026, rejouée par rejeu.sh) ;
#   propose  les mêmes, zone-confiance remplacée par celle d'admission/kyverno-service.yaml (liste élargie), plus zone-build-argo ;
#   psa      Pod Security restricted par admission/psa-restricted.yaml : intermédiaire (bibliothèque embarquée par Kyverno) ;
#   natif    argo-pods d'admission/regles-service.yaml (exécuteur : copie Zot ; déployeur system:admin), créé par le contrôleur.
# Usage : essais-kyverno-service.sh <namespace-install.yaml d'Argo v4.1.6> ; empreintes contrôlées. Rien n'est posé.
# Ce que cela ne prouve pas : la sémantique de l'API server (mutations, UPDATE, exemptions de Pod Security), ni des pods réels.
set -euo pipefail
cd "$(dirname "$0")"
SHA=acf23714e633a9c9808e9e72550e1ce13e8cb4ea20398a4d9b540022c6469164   # relevée le 24/11/2026 sur l'asset de la release
[ "$(sha256sum < "$1" | cut -c1-64)" = "$SHA" ] || { echo "KO   empreinte de $1" >&2; exit 1; }
BASE=e91e91eb
XS=sc-stockage.poc.test:5000/amont/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
KY=$(mise which kyverno)
T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/kyv.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
ko=0
date -u +%Y-%m-%dT%H:%M:%SZ
"$KY" version | head -1
lire() { # $1 = chemin à $BASE, $2 = empreinte attendue, $3 = fichier écrit
  git show "$BASE:$1" > "$3"
  if [ "$(sha256sum < "$3" | cut -c1-64)" = "$2" ]; then echo "OK   $1 à $BASE (sha256 ${2:0:16}…)"; else echo "KO   empreinte de $1"; exit 1; fi
}
executeur() { yq 'select(.kind == "Deployment") | .spec.template.spec.containers[0].args[] | select(test("^--executor-image="))' "$1" | sed 's/^--executor-image=//'; }
sans_commentaires() { yq "select(.metadata.name == \"$1\") | ... comments = \"\"" "$2"; }

echo "## politiques du service"
lire poc/bricks/08-trust-plane/politique/admission.yaml 2bd1fa03807feb70e0c8db4c883214eff9a6a60c8364cfdf2dcf47c5d7ac77ce "$T/admission.yaml"
lire poc/bricks/08c-durcissement/politiques/kyverno/durcissement.yaml 476ab94d84eaeb5fc870af32e9b3756bd4629b97b1501ff7fc472761e9bb5194 "$T/durcissement.yaml"
sed 's/^  validationActions: \[Audit\]$/  validationActions: [Deny]/' "$T/durcissement.yaml" > "$T/durcissement-deny.yaml"
echo "durcissement.yaml : $(grep -c '^  validationActions: \[Deny\]$' "$T/durcissement-deny.yaml") règles en Deny sur $(grep -c '^  validationActions:' "$T/durcissement.yaml")"
{ cat "$T/admission.yaml"; echo "---"; cat "$T/durcissement-deny.yaml"; } > "$T/service.yaml"
{ yq 'select(.metadata.name != "zone-confiance")' "$T/admission.yaml"; echo "---"; cat "$T/durcissement-deny.yaml"; echo "---"; cat admission/kyverno-service.yaml; } > "$T/propose.yaml"
echo "jeu service : $(yq -N '.metadata.name' "$T/service.yaml" | sort | tr '\n' ' ')"
echo "jeu propose : $(yq -N '.metadata.name' "$T/propose.yaml" | sort | tr '\n' ' ')"
echo "## diff de zone-confiance, de $BASE à la règle proposée (commentaires retirés)"
diff -u <(sans_commentaires zone-confiance "$T/admission.yaml") <(sans_commentaires zone-confiance admission/kyverno-service.yaml) | tail -n +3 || true
echo "## diff des manifestes du banc kind (deploiement/) à ceux du service (deploiement-service/)"
for f in argo attesteur; do echo "#### $f.yaml"; diff -u "deploiement/$f.yaml" "deploiement-service/$f.yaml" | tail -n +3 || true; done

echo "## PB1 : oracle, banc-v1 et la ConfigMap du banc face aux six pods de captures-b"
yq -o json -I0 'select(.kind == "ConfigMap") | .data.executor | from_yaml' deploiement/argo.yaml > "$T/exec-banc.json"
yq -o json -I0 'select(.kind == "ConfigMap") | .data.executor | from_yaml' deploiement-service/argo.yaml > "$T/exec-service.json"
XB=$(executeur deploiement/argo.yaml)
[ "$(executeur deploiement-service/argo.yaml)" = "$XS" ] && echo "OK   exécuteur du service : copie Zot au digest du banc" || { echo "KO   exécuteur du service"; ko=1; }
M=attesteur/testdata/captures-b/modele.json
python3 -I pods-service.py oracle "$M" "$T/exec-banc.json" "$XB" attesteur/testdata/captures-b/pods.json banc-a banc-b || ko=1
echo "## témoin de l'oracle : la ConfigMap du service (resources de wait et init) doit rendre six pods différents"
if python3 -I pods-service.py oracle "$M" "$T/exec-service.json" "$XB" attesteur/testdata/captures-b/pods.json banc-a banc-b > "$T/temoin"; then
  echo "KO   témoin : formes égales"; ko=1
else
  echo "$(grep -c '^KO ' "$T/temoin") pods différents ; premier écart : $(grep -m1 '^KO ' "$T/temoin" | cut -c1-260)"
fi

yq -o json modeles/sample-app-v1.yaml > "$T/modele.json"
echo "## relevé (additif de B1) : pods formés face aux pods exportés du banc Go de la passe A, sur la forme réduite de l'attesteur"
python3 -I pods-service.py exportes "$T/modele.json" "$T/exec-service.json" "$XS" rattrapage/testdata/workflow.json attesteur/testdata/sample-app-pods.json

echo "## cas"
yq -o json -I0 '.' deploiement-service/argo.yaml deploiement-service/attesteur.yaml deploiement-service/rattrapage.yaml > "$T/manifestes.jsonl"
python3 -I pods-service.py cas "$T/cas" "$T/modele.json" "$T/exec-service.json" "$XS" "$T/manifestes.jsonl" rattrapage/testdata/workflow.json
yq 'select(.kind == "CustomResourceDefinition")' "$1" > "$T/crds.yaml"
sed "s|@EXECUTEUR@|$XS|; s|@DEPLOYEUR@|system:admin|" admission/regles-service.yaml | yq 'select(.metadata.name == "argo-pods")' > "$T/natif.yaml"
echo '{"apiVersion": "cli.kyverno.io/v1alpha1", "kind": "UserInfo", "metadata": {"name": "u"}, "userInfo": {"username": "system:serviceaccount:argo:argo"}}' > "$T/controleur.user.json"
{
  printf 'apiVersion: cli.kyverno.io/v1alpha1\nkind: Values\nmetadata:\n  name: v\nnamespaceSelector:\n'
  for e in builds-argo argo attesteur declencheurs declencheurs-argo kube-system; do
    printf -- '- name: %s\n  labels:\n    kubernetes.io/metadata.name: %s\n' "$e" "$e"
  done
} > "$T/valeurs.yaml"
ok=0 ec=0
while IFS=$'\t' read -r cas jeu attendu desc; do
  a=()
  case $jeu in
    service) p=$T/service.yaml ;;
    propose) p=$T/propose.yaml ;;
    psa) p=admission/psa-restricted.yaml ;;
    natif) p=$T/natif.yaml; a=(--crd-paths "$T/crds.yaml" --userinfo "$T/controleur.user.json") ;;
  esac
  "$KY" apply "$p" --resource "$T/cas/$cas.json" -f "$T/valeurs.yaml" "${a[@]}" --policy-report --output-format json > "$T/sortie" 2>&1 < /dev/null || true
  sed -n '/^{/,$p' "$T/sortie" > "$T/sortie.json"   # la ClusterPolicy fait précéder le JSON d'un avertissement d'obsolescence
  v=$(jq -r '[.results[]? | "\(.policy):\(.result)"] | sort | join(",")' "$T/sortie.json" 2>/dev/null || echo erreur)
  [ -n "$v" ] || v=aucun
  m=$(jq -r '[.results[]? | select(.result != "pass") | "\(.policy) : \(.message)"] | join(" | ")' "$T/sortie.json" 2>/dev/null | cut -c1-220 || true)
  if [ "$v" = "$attendu" ]; then ok=$((ok + 1)); e=OK; else ec=$((ec + 1)); e=KO; fi
  printf '%-4s %-30s %-8s %s%s\n' "$e" "$cas" "$jeu" "$desc" "${m:+ → $m}"
  [ "$e" = OK ] || { echo "     attendu : $attendu"; echo "     obtenu  : $v"; [ "$v" != erreur ] || tail -3 "$T/sortie" | sed 's/^/     /'; }
done < "$T/cas/cas.tsv"
date -u +%Y-%m-%dT%H:%M:%SZ
echo "cas : $((ok + ec)) ; conformes : $ok ; écarts : $ec"
[ "$ec" = 0 ] && [ "$ko" = 0 ]
