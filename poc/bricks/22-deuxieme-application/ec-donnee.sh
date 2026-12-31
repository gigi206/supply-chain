#!/usr/bin/env bash
# Brique 22, étape B, sonde : comment ec validate image remet une valeur de --extra-rule-data à une règle, et ce que rend son absence.
# Hôte seul, sans interface réseau (unshare -rn, boucle locale) : registre en mémoire (crane), image vide, clé jetable, énoncé fabriqué.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/22-deuxieme-application/ec-donnee.sh ; journal : resultats/ec-donnee.log
set -uo pipefail
export LC_ALL=C
umask 077
[ -n "${ISOLE:-}" ] || exec unshare -rn env ISOLE=1 bash "$0" "$@"
ip link set lo up
here=$PWD/poc/bricks/22-deuxieme-application
W=$HOME/.cache/supply-chain-poc/22/ec-donnee
LOG=$here/resultats/ec-donnee${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] || { echo "journal déjà présent, jamais réécrit : $LOG" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
echo "# ec-donnee.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), ec $(ec version 2> /dev/null | awk '/^Version/ {print $2}')"
mkdir -p "$W/regle" "$W/m" "$W/vide"
R=127.0.0.1:5055
crane registry serve --address "$R" > "$W/registre.log" 2>&1 & s=$!
trap 'kill "$s"' EXIT
for _ in $(seq 20); do crane catalog "$R" > /dev/null 2>&1 && break; sleep 0.3; done
tar -cf "$W/vide.tar" -C "$W/vide" .
crane append --insecure -f "$W/vide.tar" -t "$R/essai:1" > /dev/null 2> "$W/crane.err"
I=$R/essai@$(crane digest --insecure "$R/essai:1")
export COSIGN_PASSWORD='' HOME=$W/m TUF_ROOT=$W/m/tuf
[ -s "$W/cle.key" ] || (cd "$W" && cosign generate-key-pair --output-key-prefix cle > /dev/null 2>&1)
cosign signing-config create --out "$W/sc.json" > /dev/null 2>&1
echo '{"buildDefinition":{"buildType":"https://tekton.dev/chains/v2/slsa-tekton","externalParameters":{},"resolvedDependencies":[]},"runDetails":{"builder":{"id":"x"}}}' > "$W/pred.json"
cosign sign --key "$W/cle.key" --signing-config "$W/sc.json" --allow-insecure-registry --yes "$I" > "$W/sign.log" 2>&1; echo "signature : code $?"
cosign attest --key "$W/cle.key" --signing-config "$W/sc.json" --allow-insecure-registry --yes --type slsaprovenance1 --predicate "$W/pred.json" "$I" > "$W/att.log" 2>&1; echo "attestation : code $?"
cat > "$W/regle/essai.rego" <<'F'
package essai

import rego.v1

# METADATA
# title: valeur recue
# custom:
#   short_name: valeur
deny contains {"code": "essai.valeur", "msg": msg} if {
	msg := json.marshal(data.rule_data__configuration__)
}
F
printf 'sources:\n  - name: e\n    policy: [%s/regle]\n    ruleData:\n      allowed_builder_ids: [x]\n    config:\n      include: [essai]\n' "$W" > "$W/p.yaml"
juger() { # libellé, options
  local l=$1; shift
  SIGSTORE_REKOR_PUBLIC_KEY=$W/cle.pub ec validate image --image "$I" --public-key "$W/cle.pub" --policy "$W/p.yaml" --ignore-rekor --strict=false --output json "$@" > "$W/o.json" 2> "$W/o.err"
  echo "$l : code $? ; $(jq -r '[.components[].violations[]? | select(.metadata.code == "essai.valeur") | .msg] | join(" ")' "$W/o.json" 2> /dev/null) $(head -c 300 "$W/o.err")"
}
juger "sans option"
juger "une valeur" --extra-rule-data 'attendu_recette=sha256:abc'
juger "deux valeurs" --extra-rule-data 'attendu_recette=sha256:abc' --extra-rule-data 'attendu_fermeture=aucune'
juger "clé de la politique redonnée" --extra-rule-data 'allowed_builder_ids=y'
juger "liste JSON" --extra-rule-data 'attendu_liste=["a"]'
echo "# fin $(date -u +%FT%TZ)"
