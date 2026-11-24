#!/usr/bin/env bash
# Banc Argo : témoin que les règles d'admission sont en vigueur dans le cluster (dry-run serveur, rien n'est créé).
# Ce n'est pas T3 ni T4 : seulement de quoi lire la passe b. Usage : temoins-regles.sh (kubeconfig du banc).
set -euo pipefail
export KUBECONFIG=$HOME/.kube/supply-chain-argo-l3.yaml
S=$(mktemp "$HOME/.cache/supply-chain-argo-l3/t.XXXXXX")
DECL=system:serviceaccount:declencheurs:declencheur
date -u +%Y-%m-%dT%H:%M:%SZ
wf() { printf '{"apiVersion":"argoproj.io/v1alpha1","kind":"Workflow","metadata":{"name":"temoin","namespace":"builds"},"spec":{"workflowTemplateRef":{"name":"banc-v1"}%s}}' "$1"; }
voir() { # attendu libellé commande…
  local a=$1 l=$2 v; shift 2
  if "$@" > $S 2>&1; then v=accepté; else v=refusé; fi
  m=$(grep -oE "denied request: .*|Forbidden.*|cannot [a-z]+ .*" $S | head -1 | cut -c1-120 || true); rm -f $S
  [ "$v" = "$a" ] && e=OK || e=KO
  echo "$e   $l : $v${m:+ ($m)}"
}
D=(kubectl create --dry-run=server -f -)
voir accepté "Workflow intègre, par le déclencheur" "${D[@]}" --as="$DECL" < <(wf '')
voir refusé "Workflow intègre, par l'administrateur" "${D[@]}" < <(wf '')
voir refusé "podSpecPatch, par le déclencheur" "${D[@]}" --as="$DECL" < <(wf ',"podSpecPatch":"{}"')
voir refusé "pod dans builds, par l'administrateur" "${D[@]}" < <(echo '{"apiVersion":"v1","kind":"Pod","metadata":{"name":"t","namespace":"builds"},"spec":{"serviceAccountName":"build","automountServiceAccountToken":false,"containers":[{"name":"main","image":"x@sha256:1111111111111111111111111111111111111111111111111111111111111111"}]}}')
voir accepté "pod dans default, par l'administrateur (témoin du sélecteur d'espace)" "${D[@]}" < <(echo '{"apiVersion":"v1","kind":"Pod","metadata":{"name":"t","namespace":"default"},"spec":{"containers":[{"name":"main","image":"x"}]}}')
voir refusé "statut de banc-b modifié, par l'administrateur" kubectl -n builds patch wf banc-b --dry-run=server --type=merge -p '{"status":{"phase":"Failed"}}'
voir refusé "spec de banc-b modifiée, par l'administrateur" kubectl -n builds patch wf banc-b --dry-run=server --type=merge -p '{"spec":{"shutdown":"Stop"}}'
voir refusé "modèle revu modifié, par le déployeur" kubectl -n builds patch workflowtemplate banc-v1 --dry-run=server --type=merge -p '{"spec":{"entrypoint":"publier"}}'
date -u +%Y-%m-%dT%H:%M:%SZ
