#!/usr/bin/env bash
# Banc Argo, T4 à sec (PR5, PR6) : règles d'admission en création, par le CLI de Kyverno 1.19.2.
# Le CLI n'évalue pas les ValidatingAdmissionPolicy sur les CRD d'Argo (« failed to map gvk to gvr », passage du 24/11/2026).
# Chaque règle native est donc convertie mécaniquement (mêmes variables, mêmes expressions, mêmes critères de ressource) en
# ValidatingPolicy de Kyverno, une par fichier. Ce que cela ne prouve pas : le sélecteur d'espace des liaisons, la sémantique de
# l'API server, les modifications (oldObject) et les entrées (CONNECT) : kind.
set -euo pipefail
cd "$(dirname "$0")"
X=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
KY=$(mise which kyverno)
T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/adm.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
date -u +%Y-%m-%dT%H:%M:%SZ
"$KY" version | head -1
python3 -I admission/cas.py "$T" "$X"
sed "s|@EXECUTEUR@|$X|; s|@DEPLOYEUR@|kubernetes-admin|" admission/regles.yaml | yq -o json -I 0 . > "$T/regles.jsonl"
jq -c 'select(.kind == "ValidatingAdmissionPolicy") | {apiVersion: "policies.kyverno.io/v1", kind: "ValidatingPolicy", metadata: {name: .metadata.name},
  spec: ({validationActions: ["Deny"], evaluation: {background: {enabled: false}},
          matchConstraints: {resourceRules: [.spec.matchConstraints.resourceRules[] | .apiVersions |= map(if . == "*" then "v1alpha1" else . end)]},
          validations: .spec.validations} + (if .spec.variables then {variables: .spec.variables} else {} end))}' "$T/regles.jsonl" > "$T/vpol.jsonl"
while IFS= read -r p; do jq . <<< "$p" > "$T/vpol-$(jq -r .metadata.name <<< "$p").yaml"; done < "$T/vpol.jsonl"
echo "règles converties : $(wc -l < "$T/vpol.jsonl")"
ok=0 ko=0
while IFS=$'\t' read -r cas attendu regle desc; do
  "$KY" apply "$T/vpol-$regle.yaml" --resource "$T/$cas.json" --userinfo "$T/$cas.user.json" > "$T/sortie" 2>&1 < /dev/null || true
  r=$(sed -n 's/^pass: \([0-9]*\), fail: \([0-9]*\), warn: [0-9]*, error: \([0-9]*\), skip: \([0-9]*\).*/\1 \2 \3 \4/p' "$T/sortie")
  case $r in "1 0 0 0") v=pass ;; "0 1 0 0") v=fail ;; *) v="autre (${r:-$(tail -1 "$T/sortie" | cut -c1-120)})" ;; esac
  m=$(sed -n 's/^1 - *//p' "$T/sortie" | head -1)
  if [ "$v" = "$attendu" ]; then ok=$((ok + 1)); e=OK; else ko=$((ko + 1)); e=KO; fi
  printf '%-4s %-22s %-5s %s%s\n' "$e" "$cas" "$v" "$desc" "${m:+ → $m}"
done < "$T/cas.tsv"
date -u +%Y-%m-%dT%H:%M:%SZ
echo "cas conformes : $ok ; écarts : $ko"
[ "$ko" = 0 ]
