#!/usr/bin/env bash
# Banc Argo, T4 à sec (PR5) : les règles natives (ValidatingAdmissionPolicy et liaison) telles quelles, une par fichier, par
# `kyverno apply` 1.19.2 avec --crd-paths. Sans cette option, le CLI échoue sur les CRD d'Argo (« failed to map gvk to gvr »).
# Usage : essais-admission-vap.sh <namespace-install.yaml d'Argo v4.1.6> [service] ; l'empreinte est contrôlée.
# Mode service (jalon 1c de l'ADR 0008, passe A) : admission/regles-service.yaml et les cas de cas.py en mode service ; le
# diff avec regles.yaml est journalisé ; les règles du banc restent disponibles sous le nom <règle>-banc (témoins). Depuis la
# passe B1 : exécuteur = copie Zot d'argoexec au même digest, déployeur = system:admin (RKE2), en mode service seulement.
# Ce que cela ne prouve pas : la sémantique de l'API server, les modifications (oldObject) et les entrées (CONNECT) : kind.
set -euo pipefail
cd "$(dirname "$0")"
X=quay.io/argoproj/argoexec@sha256:28432d912a716167709429b28e2755f49416eb4754c35ca3013863fb72717a00
SHA=acf23714e633a9c9808e9e72550e1ce13e8cb4ea20398a4d9b540022c6469164   # relevée le 24/11/2026 sur l'asset de la release ; pas de signature
[ "$(sha256sum < "$1" | cut -c1-64)" = "$SHA" ] || { echo "KO   empreinte de $1" >&2; exit 1; }
MODE=${2:-banc}
case $MODE in banc) R=admission/regles.yaml ;; service) R=admission/regles-service.yaml ;; *) echo "mode inconnu : $MODE" >&2; exit 2 ;; esac
DEP=kubernetes-admin
if [ "$MODE" = service ]; then # passe B1 : copie Zot d'argoexec au même digest ; déployeur de RKE2, lu dans l'audit de la 08
  X=sc-stockage.poc.test:5000/amont/argoproj/argoexec@sha256:${X#*@sha256:}
  DEP=system:admin
fi
KY=$(mise which kyverno)
T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/vap.XXXXXX")
trap 'rm -rf -- "${T:?}"' EXIT
date -u +%Y-%m-%dT%H:%M:%SZ
"$KY" version | head -1
echo "mode : $MODE ($R)"
if [ "$MODE" = service ]; then
  python3 -I admission/cas.py "$T" "$X" service
  echo "## diff de regles.yaml à regles-service.yaml"
  diff -u admission/regles.yaml admission/regles-service.yaml | tail -n +3 || true
else
  python3 -I admission/cas.py "$T" "$X"
fi
yq 'select(.kind == "CustomResourceDefinition")' "$1" > "$T/crds.yaml"
decouper() { # $1 = fichier de règles, $2 = suffixe des fichiers produits
  sed "s|@EXECUTEUR@|$X|; s|@DEPLOYEUR@|$DEP|" "$1" > "$T/regles$2.yaml"
  for r in $(yq -N 'select(.kind == "ValidatingAdmissionPolicy") | .metadata.name' "$T/regles$2.yaml"); do
    yq "select(.metadata.name == \"$r\")" "$T/regles$2.yaml" > "$T/r-$r$2.yaml"
  done
}
decouper "$R" ""
[ "$MODE" = service ] && decouper admission/regles.yaml -banc
cat > "$T/valeurs.yaml" <<'FIN'
apiVersion: cli.kyverno.io/v1alpha1
kind: Values
metadata:
  name: v
namespaceSelector:
- name: builds
  labels:
    kubernetes.io/metadata.name: builds
- name: builds-argo
  labels:
    kubernetes.io/metadata.name: builds-argo
FIN
echo "## cas"
ok=0 ko=0
while IFS=$'\t' read -r cas attendu regle desc; do
  "$KY" apply "$T/r-$regle.yaml" --crd-paths "$T/crds.yaml" --resource "$T/$cas.json" --userinfo "$T/$cas.user.json" -f "$T/valeurs.yaml" \
    > "$T/sortie" 2>&1 < /dev/null || true
  r=$(sed -n 's/^pass: \([0-9]*\), fail: \([0-9]*\), warn: [0-9]*, error: \([0-9]*\), skip: \([0-9]*\).*/\1 \2 \3 \4/p' "$T/sortie")
  case $r in "1 0 0 0") v=pass ;; "0 1 0 0") v=fail ;; "0 0 0 1") v=sans ;; "0 0 0 0") v=aucun ;; *) v="autre (${r:-$(tail -1 "$T/sortie" | cut -c1-120)})" ;; esac
  m=$(sed -n "s/^1 - ${regle%-banc} //p" "$T/sortie" | head -1)
  if [ "$v" = "$attendu" ]; then ok=$((ok + 1)); e=OK; else ko=$((ko + 1)); e=KO; fi
  printf '%-4s %-26s %-5s %s%s\n' "$e" "$cas" "$v" "$desc" "${m:+ → $m}"
done < "$T/cas.tsv"
echo "## témoin : argo-workflows face à un Pod, que ses critères de ressource n'incluent pas (rend fail depuis le 24/11 : le CLI ignore ces critères)"
"$KY" apply "$T/r-argo-workflows.yaml" --crd-paths "$T/crds.yaml" --resource "$T/po-integre.json" --userinfo "$T/po-integre.user.json" 2>&1 | tail -1 || true
date -u +%Y-%m-%dT%H:%M:%SZ
echo "cas : $((ok + ko)) ; conformes : $ok ; écarts : $ko"
[ "$ko" = 0 ]
