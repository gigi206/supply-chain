#!/usr/bin/env bash
# Banc Argo, T5 à sec (PR1 à PR3) : bundles de l'attesteur vérifiés par cosign, sur fichiers puis dans un Zot local.
# Tout tourne dans un espace réseau vide (unshare -rn, boucle locale seule) : aucune sortie possible. Clés jetables.
# Appelé par essais.sh cosign, qui pose GOROOT et les variables de Go.
set -euo pipefail
GO=$1
cd "$(dirname "$0")"
if [ "${2:-}" != dedans ]; then
  Z=$(mise which zot) K=$(mise which cosign)
  T=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/cosign.XXXXXX")
  trap 'rm -rf -- "${T:?}"' EXIT
  # Les binaires sont compilés hors de l'espace vide ; HOME neuf : aucun cache TUF de l'hôte.
  (cd attesteur && "$GO" build -trimpath -o "$T/attesteur" . && "$GO" test -c -o "$T/essais" .)
  export T Z K
  unshare -rn bash "$0" "$GO" dedans
  exit
fi
ip link set lo up
export HOME=$T/home
mkdir -p "$HOME" "$T/zot" "$T/e"
ok=0 ko=0
dire() { # attendu obtenu libellé
  if [ "$1" = "$2" ]; then ok=$((ok + 1)); echo "OK   $3 : $2"; else ko=$((ko + 1)); echo "KO   $3 : $2, attendu $1"; fi
}
verdict() { if timeout 60 "$@" > "$T/sortie" 2>&1; then echo accepté; else echo refusé; fi; }
motif() { grep -m1 -iE '^(Error|error):?' "$T/sortie" | cut -c1-170 | sed 's/^/       motif : /' || true; }

date -u +%Y-%m-%dT%H:%M:%SZ
"$K" version 2>/dev/null | grep GitVersion
dire refusé "$(verdict curl -sS -m 3 https://1.1.1.1/)" "témoin, sortie réseau"

echo "## sur fichiers : commande enonce, signature openssl, commande bundle"
(cd attesteur && ARGO_BANC_EXPORT=$T/e "$T/essais" -test.run '^TestExporter$' -test.count=1) > /dev/null
openssl ecparam -name prime256v1 -genkey -noout -out "$T/k.pem"; openssl pkey -in "$T/k.pem" -pubout -out "$T/k.pub"
openssl ecparam -name prime256v1 -genkey -noout -out "$T/autre.pem"; openssl pkey -in "$T/autre.pem" -pubout -out "$T/autre.pub"
"$T/attesteur" enonce -config "$T/e/config.json" -workflow "$T/e/workflow.json" -modele "$T/e/modele.json" -pods "$T/e/pods.json" -sortie "$T/e"
for x in provenance signature; do
  openssl dgst -sha256 -sign "$T/k.pem" -out "$T/e/$x.sig" "$T/e/$x.pae"
  "$T/attesteur" bundle -cle "$T/k.pub" -charge "$T/e/$x.json" -signature "$T/e/$x.sig" > "$T/e/$x.bundle"
done
D=$(jq -r '.subject[0].digest.sha256' "$T/e/provenance.json")
P=https://slsa.dev/provenance/v1 S=https://sigstore.dev/cosign/sign/v1
vb() { # bundle clé type digest
  verdict "$K" verify-blob-attestation --bundle "$1" --new-bundle-format --key "$2" --insecure-ignore-tlog --type "$3" --digest "$4" --digestAlg sha256
}
dire accepté "$(vb "$T/e/provenance.bundle" "$T/k.pub" $P "$D")" "PR1 provenance"; motif
dire accepté "$(vb "$T/e/signature.bundle" "$T/k.pub" $S "$D")" "PR1 signature d'image"; motif
dire refusé "$(vb "$T/e/provenance.bundle" "$T/autre.pub" $P "$D")" "PR2 autre clé"; motif
dire refusé "$(vb "$T/e/provenance.bundle" "$T/k.pub" $S "$D")" "PR2 provenance présentée comme signature"; motif
dire refusé "$(vb "$T/e/signature.bundle" "$T/k.pub" $P "$D")" "PR2 signature présentée comme provenance"; motif
dire refusé "$(vb "$T/e/provenance.bundle" "$T/k.pub" $P "$(printf 'b%.0s' $(seq 64))")" "PR2 autre digest"; motif
jq -c '.dsseEnvelope.payload |= (@base64d | sub("6391fd43"; "00000000") | @base64)' "$T/e/provenance.bundle" > "$T/e/altere.bundle"
! cmp -s "$T/e/provenance.bundle" "$T/e/altere.bundle" || { echo "KO   témoin : charge non altérée"; exit 1; }
dire refusé "$(vb "$T/e/altere.bundle" "$T/k.pub" $P "$D")" "PR2 commit changé dans la charge"; motif
dire refusé "$(verdict "$T/attesteur" bundle -cle "$T/autre.pub" -charge "$T/e/provenance.json" -signature "$T/e/provenance.sig")" "bundle, clé épinglée différente"
jq '.metadata.name = "hostile"' "$T/e/modele.json" > "$T/e/modele2.json"
dire refusé "$(verdict "$T/attesteur" enonce -config "$T/e/config.json" -workflow "$T/e/workflow.json" -modele "$T/e/modele2.json" -pods "$T/e/pods.json" -sortie "$T/e")" "enonce, modèle étranger"
dire accepté "$(verdict "$T/attesteur" relire -config "$T/e/config.json" -modele "$T/e/modele.json")" "relire, modèle du banc"

echo "## dans Zot : client de registre de l'attesteur, puis cosign par la référence de l'image"
cat > "$T/zot.json" <<FIN
{"distSpecVersion":"1.1.1","storage":{"rootDirectory":"$T/zot","gc":false},"http":{"address":"127.0.0.1","port":"5055"},"log":{"level":"error"}}
FIN
"$Z" serve "$T/zot.json" > "$T/zot.log" 2>&1 & z=$!
trap 'kill $z 2>/dev/null || true' EXIT
for _ in $(seq 50); do curl -sf -o /dev/null http://127.0.0.1:5055/v2/ && break; sleep 0.2; done
(cd attesteur && ARGO_BANC_ZOT=127.0.0.1:5055 ARGO_BANC_DIR=$T "$T/essais" -test.run '^TestZot$' -test.count=1) | tail -5
A=$(cat "$T/image-a") B=$(cat "$T/image-b")
refs() { curl -sf "http://127.0.0.1:5055/v2/builds/banc/referrers/${1#*@}" | jq '.manifests | length'; }
dire 2 "$(refs "$A")" "referrers de l'image a après deux passages"
dire 1 "$(refs "$B")" "referrers de l'image b"
va() { # image clé type
  verdict "$K" verify-attestation --key "$2" --new-bundle-format --insecure-ignore-tlog --allow-http-registry --type "$3" "$1"
}
vi() { verdict "$K" verify --key "$2" --new-bundle-format --insecure-ignore-tlog --allow-http-registry "$1"; }
dire accepté "$(va "$A" "$T/cle.pub" $P)" "a, provenance"; motif
dire accepté "$(va "$A" "$T/cle.pub" $S)" "a, signature (contrôle strict)"; motif
dire accepté "$(vi "$A" "$T/cle.pub")" "a, cosign verify"; motif
dire refusé "$(va "$A" "$T/autre.pub" $P)" "a, autre clé"; motif
dire accepté "$(va "$B" "$T/cle.pub" $P)" "b, provenance"; motif
dire accepté "$(vi "$B" "$T/cle.pub")" "PR3 b sans signature, cosign verify (constat du banc C)"; motif
dire refusé "$(va "$B" "$T/cle.pub" $S)" "PR3 b sans signature, contrôle strict"; motif
echo "## politique de vérification (Rego, par cosign)"
M=$(jq -r '.modeles["banc-v1"].specSha256' "$T/e/config.json")
pol() { # constructeur type dépôt commit modèle : politique rendue
  sed -e "s|@CONSTRUCTEUR@|$1|; s|@TYPE@|$2|; s|@DEPOT@|$3|; s|@COMMIT@|$4|; s|@MODELE@|$5|" verification/politique.rego > "$T/pol.rego"
}
vp() { verdict "$K" verify-attestation --key "$T/cle.pub" --new-bundle-format --insecure-ignore-tlog --allow-http-registry --type $P --policy "$T/pol.rego" "${1:-$A}"; }
BI=https://supply-chain.example/builders/argo-attesteur@v1 BT=https://supply-chain.example/buildtypes/argo-workflow/v1
DP=https://forgejo.poc.test/workspace/sample-app.git CM=6391fd43aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
pol $BI $BT $DP $CM "$M"; dire accepté "$(vp)" "politique, attentes justes"; motif
pol https://supply-chain.example/builders/tekton-chains@v1 $BT $DP $CM "$M"; dire refusé "$(vp)" "politique, autre constructeur"; motif
pol $BI https://supply-chain.example/buildtypes/autre/v1 $DP $CM "$M"; dire refusé "$(vp)" "politique, autre type de construction"
pol $BI $BT https://forgejo.poc.test/workspace/autre.git $CM "$M"; dire refusé "$(vp)" "politique, autre dépôt"
pol $BI $BT $DP "$(printf '0%.0s' $(seq 40))" "$M"; dire refusé "$(vp)" "politique, autre commit"
pol $BI $BT $DP $CM "$(printf '0%.0s' $(seq 64))"; dire refusé "$(vp)" "politique, autre modèle"
echo "## PR12 : deux provenances de notre clé sur le même digest, une conforme et une d'un autre commit"
pol $BI $BT $DP $CM "$M"
dire 2 "$(refs "$(cat "$T/image-c1")")" "référents de c1 (conforme puis autre commit)"
dire refusé "$(vp "$(cat "$T/image-c1")")" "PR12 c1, politique"; motif
dire 2 "$(refs "$(cat "$T/image-c2")")" "référents de c2 (autre commit puis conforme)"
dire refusé "$(vp "$(cat "$T/image-c2")")" "PR12 c2, politique"; motif
echo "## PR13 : énoncé de signature, l'attesteur face à cosign sign"
export COSIGN_PASSWORD=
(cd "$T" && "$K" import-key-pair --key k.pem --output-key-prefix cs > sortie 2>&1 && "$K" signing-config create --out vide.json >> sortie 2>&1)
Q=$(cat "$T/image-d")
dire accepté "$(verdict "$K" sign --key "$T/cs.key" --signing-config "$T/vide.json" --new-bundle-format --allow-http-registry --yes "$Q")" "cosign sign"; motif
charge() { # référence : énoncé du referrer de type signature
  local h=http://127.0.0.1:5055/v2/builds/banc m l
  m=$(curl -sf "$h/referrers/${1#*@}" | jq -r '[.manifests[] | select(.annotations["dev.sigstore.bundle.predicateType"] == "https://sigstore.dev/cosign/sign/v1")][0].digest')
  l=$(curl -sf "$h/manifests/$m" -H 'Accept: application/vnd.oci.image.manifest.v1+json' | jq -r '.layers[0].digest')
  curl -sf "$h/blobs/$l" | jq -r '.dsseEnvelope.payload | @base64d'
}
echo "     cosign    : $(charge "$Q")"
echo "     attesteur : $(charge "$A")"
dire '{"annotations":{}}' "$(diff <(charge "$Q" | jq -S 'del(.subject[0].digest)') <(charge "$A" | jq -S 'del(.subject[0].digest)') > /dev/null && echo identique || charge "$Q" | jq -c '.subject[0] | del(.digest)')" "PR13, constat connu : seul écart, cosign écrit annotations vide et pas de nom"
dire "$(charge "$Q" | jq -c '[._type, .predicateType, .predicate, (.subject | length), (.subject[0].digest | keys)]')" "$(charge "$A" | jq -c '[._type, .predicateType, .predicate, (.subject | length), (.subject[0].digest | keys)]')" "PR13, le reste de l'énoncé"
date -u +%Y-%m-%dT%H:%M:%SZ
echo "cas conformes : $ok ; écarts : $ko"
[ "$ko" = 0 ]
