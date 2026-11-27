#!/usr/bin/env bash
# Jalon B16 (27/11/2026) : pose de la clé des provenances du cache Nix dans l'OpenBao du cluster. Accord nommé du propriétaire,
# mot pour mot : « Clé dédiée (Recommandé) », en réponse à la question sur la clé de la provenance, dont l'option disait :
# « Nouvelle clé nix-transit/keys/attestation (ed25519, non exportable) et nouvelle politique nix-attestation dans l'OpenBao
# du cluster : écritures en zone Confiance, d'abord rejouées sur un OpenBao jetable comme en B12. » Calque de b12-openbao.sh.
#   releve  lecture seule : état, montages, politiques, clés de transit/ et de nix-transit/ (type, version, exportable,
#           suppression, empreinte de la clé publique), absence de nix-transit/keys/attestation, de la politique
#           nix-attestation et de cache/cle-publique-attestation.txt ; présence de nix-transit/ et de sa clé cache (B12)
#   pose    refuse si l'un des objets existe ou si nix-transit/ manque ; sinon les deux écritures de l'accord :
#             1. clé nix-transit/keys/attestation : ed25519, exportable=false, allow_plaintext_backup=false
#             2. politique nix-attestation (b16/nix-attestation.hcl)
#           puis le fichier local cache/cle-publique-attestation.txt (nom supply-chain-attestation-1), la relecture, et le
#           contrôle que montages, réglage d'audit de nix-transit/, clé cache et clés de transit/ n'ont pas changé.
# Banc : BANC=<dossier> et BANC_ADDR (OpenBao jetable) remplacent kubectl, le jeton root et le fichier de clé publique.
# Usage (racine du dépôt) : poc/benchmarks/nix/b16-openbao.sh <releve|pose>   (journal : resultats/b16-openbao-<étape>.log)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
R=$ICI/resultats
JETON=$HOME/.cache/supply-chain-poc/08/secrets/openbao-root.token
PUBF=$ICI/cache/cle-publique-attestation.txt
POL=$ICI/b16/nix-attestation.hcl
NOM_CLE=supply-chain-attestation-1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
if [ -n "${BANC:-}" ]; then R=$BANC/resultats; JETON=$BANC/secrets/racine.token; PUBF=$BANC/cle-publique-attestation.txt; mkdir -p "$R"; fi

racine() { # script sh sur l'entrée standard, exécuté avec le jeton root (lu sur l'entrée standard, jamais en argument)
  if [ -n "${BANC:-}" ]; then
    { tr -d '\n' < "$JETON"; echo; cat; } | env PATH="$BANC/bin:$PATH" BAO_ADDR="$BANC_ADDR" BAO_CACERT="$BANC/tls/vault-ca.pem" HOME="$BANC/home" \
      sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
  else
    { tr -d '\n' < "$JETON"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
  fi
}
ko() { echo "KO   $*"; }
sans_commentaires() { grep -v -e '^#' -e '^[[:space:]]*$' | sha256sum | cut -c1-16; }
etat() {
  local s; s=$(racine <<<'bao status -format=json || true')
  echo "OpenBao : $(jq -r '"version \(.version), initialisé \(.initialized), scellé \(.sealed), stockage \(.storage_type)"' <<<"$s")"
  [ "$(jq -r .sealed <<<"$s")" = false ] && [ "$(jq -r .initialized <<<"$s")" = true ]
}
montages() { racine <<<'bao secrets list -format=json' | jq -r 'to_entries[] | "\(.key) \(.value.type)"' | sort; }
politiques() { racine <<<'bao policy list -format=json' | jq -r '.[]' | sort; }
cles() { # cles <moteur> : une ligne par clé : moteur/nom type version exportable suppression empreinte-de-la-clé-publique
  local k j
  for k in $(racine <<<"bao list -format=json $1/keys" | jq -r '.[]'); do
    [[ $k =~ ^[a-z0-9-]+$ ]] || { echo "ERREUR nom de clé inattendu"; return 1; }
    j=$(racine <<<"bao read -format=json $1/keys/$k")
    echo "$1/$k $(jq -r '.data | "\(.type) \(.latest_version) \(.exportable) \(.deletion_allowed)"' <<<"$j") $(jq -c .data.keys <<<"$j" | sha256sum | cut -c1-16)"
  done | sort
}
reglage_audit() { racine <<<'bao read -format=json sys/mounts/nix-transit/tune' | jq -c .data.audit_non_hmac_request_keys; }
releve_objets() { # code 0 si la pose est possible : nix-transit/ et sa clé cache présents, aucun objet de la pose présent
  local m p r=0
  m=$(montages); p=$(politiques)
  grep -q '^nix-transit/ transit$' <<<"$m" && echo "OK   montage nix-transit/ présent (B12)" || { ko "montage nix-transit/ absent"; r=1; }
  racine <<<'bao read -format=json nix-transit/keys/cache' > /dev/null 2>&1 && echo "OK   clé nix-transit/keys/cache présente (B12)" || { ko "clé cache absente"; r=1; }
  racine <<<'bao read -format=json nix-transit/keys/attestation' > /dev/null 2>&1 && { ko "clé nix-transit/keys/attestation déjà présente"; r=1; } || echo "OK   clé nix-transit/keys/attestation absente"
  grep -qx nix-attestation <<<"$p" && { ko "politique nix-attestation déjà présente"; r=1; } || echo "OK   politique nix-attestation absente"
  [ ! -e "$PUBF" ] && echo "OK   ${PUBF##*/} absent" || { ko "${PUBF##*/} existe déjà"; r=1; }
  return $r
}
photo() { # état comparé avant et après
  echo "montages : $(montages | paste -sd';' -)"
  echo "politiques : $(politiques | paste -sd' ' -)"
  echo "audit_non_hmac_request_keys de nix-transit/ : $(reglage_audit)"
  echo "clés (moteur/nom type version exportable suppression empreinte) :"; { cles transit; cles nix-transit; } | sed 's/^/     /'
}

etape_releve() {
  etat && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  photo
  releve_objets
}

etape_pose() {
  local avant apres w j pub n
  etat && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  releve_objets || { ko "pose impossible : aucune écriture"; return 1; }
  avant=$(photo); echo "### avant"; echo "$avant"
  echo "### écritures (les deux de l'accord)"
  w=$(racine <<<'bao write -f nix-transit/keys/attestation type=ed25519 exportable=false allow_plaintext_backup=false' 2>&1); echo "1    $(head -1 <<<"$w")"
  w=$(racine <<<"bao policy write nix-attestation - <<'FINPOL'
$(cat "$POL")
FINPOL" 2>&1); echo "2    $w"
  j=$(racine <<<'bao read -format=json nix-transit/keys/attestation')
  pub=$(jq -r '.data.keys["1"].public_key' <<<"$j")
  n=$(printf %s "$pub" | base64 -d 2>/dev/null | wc -c)
  [ "$n" = 32 ] && { echo "$NOM_CLE:$pub" > "$PUBF"; echo "     fichier local ${PUBF##*/} écrit : $NOM_CLE:$pub"; } || ko "clé publique de $n octets : fichier non écrit"
  echo "### relecture"
  echo "     clé : $(jq -r '.data | "type=\(.type) exportable=\(.exportable) allow_plaintext_backup=\(.allow_plaintext_backup) deletion_allowed=\(.deletion_allowed) latest_version=\(.latest_version) supports_signing=\(.supports_signing)"' <<<"$j")"
  [ "$(jq -r '.data | "\(.type),\(.exportable),\(.allow_plaintext_backup),\(.deletion_allowed),\(.latest_version),\(.supports_signing)"' <<<"$j")" = "ed25519,false,false,false,1,true" ] \
    && echo "OK   attributs de la clé attestation" || ko "attributs de la clé attestation"
  [ "$(racine <<<'bao policy read -format=json nix-attestation' | jq -r '.policy // .rules' | sans_commentaires)" = "$(sans_commentaires < "$POL")" ] \
    && echo "OK   politique nix-attestation identique à b16/nix-attestation.hcl (hors commentaires)" || ko "politique nix-attestation différente du fichier"
  apres=$(photo); echo "### après"; echo "$apres"
  [ "$(grep '^montages' <<<"$avant")" = "$(grep '^montages' <<<"$apres")" ] && echo "OK   montages inchangés" || ko "montages changés"
  [ "$(grep '^audit_non_hmac' <<<"$avant")" = "$(grep '^audit_non_hmac' <<<"$apres")" ] && echo "OK   réglage d'audit de nix-transit/ inchangé" || ko "réglage d'audit changé"
  [ "$(comm -13 <(pols_de "$avant") <(pols_de "$apres") | paste -sd' ' -)" = "nix-attestation" ] && [ -z "$(comm -23 <(pols_de "$avant") <(pols_de "$apres"))" ] \
    && echo "OK   seule politique ajoutée : nix-attestation" || ko "politiques : différence inattendue"
  [ "$(comm -13 <(cles_de "$avant") <(cles_de "$apres") | cut -d' ' -f1 | paste -sd' ' -)" = "nix-transit/attestation" ] && [ -z "$(comm -23 <(cles_de "$avant") <(cles_de "$apres"))" ] \
    && echo "OK   seule clé ajoutée : nix-transit/attestation ; clé cache et clés de transit/ inchangées" || ko "clés : différence inattendue"
}
pols_de() { sed -n 's/^politiques : //p' <<<"$1" | tr ' ' '\n' | sort; }
cles_de() { sed -n 's/^     \([a-z-]*\/[a-z0-9-]* .*\)$/\1/p' <<<"$1" | sort; }

e=${1:-}
case $e in
  releve|pose)
    L=$R/b16-openbao-$e.log
    [ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$ICI"/} (rien n'est réécrit)"; exit 1; }
    (umask 077 && : > "$L")
    { echo "étape $e commencée : $(date -u '+%Y-%m-%dT%H:%M:%SZ') ; b16-openbao.sh $(sha256sum < "${BASH_SOURCE[0]}" | cut -c1-16)…${BANC:+ ; BANC}"
      "etape_$e"; echo "étape $e finie : $(date -u '+%Y-%m-%dT%H:%M:%SZ')"; } >> "$L" 2>&1
    n=$(tr -d '\n' < "$JETON" | grep -c -F -f - "$L" || true)   # valeur lue par le script, jamais affichée
    [ "$n" = 0 ] || { : > "$L"; echo "KO   K4 : valeur du jeton root dans le journal : journal vidé" | tee "$L"; exit 1; }
    echo "OK   K4 : valeur du jeton root absente du journal" >> "$L"
    k=$(grep -c '^KO' "$L" || true); rc=0
    [ "$k" = 0 ] || { echo "bilan : $k ligne(s) KO" >> "$L"; rc=1; }
    chmod 644 "$L"; cat "$L"; exit "$rc" ;;
  *) echo "usage : $0 releve | pose" >&2; exit 64 ;;
esac
