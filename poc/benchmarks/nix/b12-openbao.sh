#!/usr/bin/env bash
# Jalon B12 (26/11/2026) : pose de la clé du cache Nix dans l'OpenBao du cluster. Accord nommé du propriétaire, mot pour mot :
# « Oui, pose-les », en réponse à « Tu donnes l'accord pour les cinq écritures sur l'OpenBao du cluster ? » (liste dans
# resultats/b11.md, § Pose sur le cluster). Calque de vex-openbao.sh (07b) : jeton root lu par ce script et passé sur l'entrée
# standard de kubectl exec dans openbao-0, jamais affiché ; journal écrit sans affichage, contrôlé (K4), puis montré.
#   releve  lecture seule : état, montages, politiques, clés de transit/ (type, version, exportable, empreinte de la clé publique)
#           et absence de nix-transit/, de la politique nix-signature et de cache/cle-publique-openbao.txt
#   pose    refuse si l'un de ces objets existe ; sinon les cinq écritures :
#             1. moteur Transit dédié nix-transit/
#             2. audit_non_hmac_request_keys=input sur ce seul moteur
#             3. clé nix-transit/keys/cache : ed25519, exportable=false, allow_plaintext_backup=false
#             4. politique nix-signature (b11/nix-signature.hcl, éprouvée en B11)
#             5. clé publique écrite dans cache/cle-publique-openbao.txt sous le nom supply-chain-nix-1
#           puis relecture de chaque objet, et contrôle que transit/, ses clés et les autres politiques n'ont pas changé.
# Banc : BANC=<dossier> (OpenBao jetable) remplace kubectl, le jeton root et le fichier de clé publique par ceux du banc.
# Usage (racine du dépôt) : poc/benchmarks/nix/b12-openbao.sh <releve|pose>   (journal : resultats/b12-openbao-<étape>.log)
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
R=$ICI/resultats
JETON=$HOME/.cache/supply-chain-poc/08/secrets/openbao-root.token
PUBF=$ICI/cache/cle-publique-openbao.txt
POL=$ICI/b11/nix-signature.hcl
NOM_CLE=supply-chain-nix-1
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
if [ -n "${BANC:-}" ]; then R=$BANC/resultats; JETON=$BANC/secrets/racine.token; PUBF=$BANC/cle-publique-openbao.txt; mkdir -p "$R"; fi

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
cles_transit() { # une ligne par clé de transit/ : nom type version exportable suppression empreinte-de-la-clé-publique
  local k j
  for k in $(racine <<<'bao list -format=json transit/keys' | jq -r '.[]'); do
    [[ $k =~ ^[a-z0-9-]+$ ]] || { echo "ERREUR nom de clé inattendu"; return 1; }
    j=$(racine <<<"bao read -format=json transit/keys/$k")
    echo "$k $(jq -r '.data | "\(.type) \(.latest_version) \(.exportable) \(.deletion_allowed)"' <<<"$j") $(jq -c .data.keys <<<"$j" | sha256sum | cut -c1-16)"
  done | sort
}
releve_objets() { # code 0 si aucun des objets de la pose n'existe
  local m p r=0
  m=$(montages); p=$(politiques)
  grep -q '^nix-transit/ ' <<<"$m" && { ko "montage nix-transit/ déjà présent"; r=1; } || echo "OK   montage nix-transit/ absent"
  grep -qx nix-signature <<<"$p" && { ko "politique nix-signature déjà présente"; r=1; } || echo "OK   politique nix-signature absente"
  [ ! -e "$PUBF" ] && echo "OK   ${PUBF##*/} absent" || { ko "${PUBF##*/} existe déjà"; r=1; }
  return $r
}
photo() { # état comparé avant et après : montages, politiques, clés de transit/
  echo "montages : $(montages | paste -sd';' -)"
  echo "politiques : $(politiques | paste -sd' ' -)"
  echo "clés de transit/ (nom type version exportable suppression empreinte) :"; cles_transit | sed 's/^/     /'
}

etape_releve() {
  etat && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  photo
  releve_objets
}

etape_pose() {
  local avant apres w j pub n
  etat && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  releve_objets || { ko "un objet de la pose existe déjà : aucune écriture"; return 1; }
  avant=$(photo); echo "### avant"; echo "$avant"
  echo "### écritures (les cinq de l'accord)"
  w=$(racine <<<'bao secrets enable -path=nix-transit -description="Cache Nix : signature des narinfo (B12)" transit' 2>&1); echo "1    $w"
  w=$(racine <<<'bao secrets tune -audit-non-hmac-request-keys=input nix-transit/' 2>&1); echo "2    $w"
  w=$(racine <<<'bao write -f nix-transit/keys/cache type=ed25519 exportable=false allow_plaintext_backup=false' 2>&1); echo "3    $(head -1 <<<"$w")"
  w=$(racine <<<"bao policy write nix-signature - <<'FINPOL'
$(cat "$POL")
FINPOL" 2>&1); echo "4    $w"
  j=$(racine <<<'bao read -format=json nix-transit/keys/cache')
  pub=$(jq -r '.data.keys["1"].public_key' <<<"$j")
  n=$(printf %s "$pub" | base64 -d 2>/dev/null | wc -c)
  [ "$n" = 32 ] && { echo "$NOM_CLE:$pub" > "$PUBF"; echo "5    ${PUBF##*/} écrit : $NOM_CLE:$pub"; } || ko "5 clé publique de $n octets : fichier non écrit"
  echo "### relecture"
  echo "     nix-transit/ : $(montages | grep '^nix-transit/ ' || echo absent) ; audit_non_hmac_request_keys = $(racine <<<'bao read -format=json sys/mounts/nix-transit/tune' | jq -c .data.audit_non_hmac_request_keys)"
  [ "$(racine <<<'bao read -format=json sys/mounts/nix-transit/tune' | jq -c .data.audit_non_hmac_request_keys)" = '["input"]' ] && echo "OK   réglage d'audit du moteur" || ko "réglage d'audit du moteur"
  echo "     clé : $(jq -r '.data | "type=\(.type) exportable=\(.exportable) allow_plaintext_backup=\(.allow_plaintext_backup) deletion_allowed=\(.deletion_allowed) latest_version=\(.latest_version) supports_signing=\(.supports_signing)"' <<<"$j")"
  [ "$(jq -r '.data | "\(.type),\(.exportable),\(.allow_plaintext_backup),\(.deletion_allowed),\(.latest_version),\(.supports_signing)"' <<<"$j")" = "ed25519,false,false,false,1,true" ] \
    && echo "OK   attributs de la clé cache" || ko "attributs de la clé cache"
  [ "$(racine <<<'bao policy read -format=json nix-signature' | jq -r '.policy // .rules' | sans_commentaires)" = "$(sans_commentaires < "$POL")" ] \
    && echo "OK   politique nix-signature identique à b11/nix-signature.hcl (hors commentaires)" || ko "politique nix-signature différente du fichier"
  apres=$(photo); echo "### après"; echo "$apres"
  diff <(grep -v -e '^montages' -e '^politiques' <<<"$avant") <(grep -v -e '^montages' -e '^politiques' <<<"$apres") > /dev/null \
    && echo "OK   clés de transit/ inchangées (type, version, exportable, suppression, empreinte)" || ko "clés de transit/ changées"
  [ "$(comm -13 <(montages_de "$avant") <(montages_de "$apres") | paste -sd' ' -)" = "nix-transit/ transit" ] && [ -z "$(comm -23 <(montages_de "$avant") <(montages_de "$apres"))" ] \
    && echo "OK   seul montage ajouté : nix-transit/ transit" || ko "montages : différence inattendue"
  [ "$(comm -13 <(pols_de "$avant") <(pols_de "$apres") | paste -sd' ' -)" = "nix-signature" ] && [ -z "$(comm -23 <(pols_de "$avant") <(pols_de "$apres"))" ] \
    && echo "OK   seule politique ajoutée : nix-signature" || ko "politiques : différence inattendue"
}
montages_de() { sed -n 's/^montages : //p' <<<"$1" | tr ';' '\n' | sort; }
pols_de() { sed -n 's/^politiques : //p' <<<"$1" | tr ' ' '\n' | sort; }

e=${1:-}
case $e in
  releve|pose)
    L=$R/b12-openbao-$e.log
    [ ! -e "$L" ] || { echo "REFUS : journal déjà présent : ${L#"$ICI"/} (rien n'est réécrit)"; exit 1; }
    (umask 077 && : > "$L")
    { echo "étape $e commencée : $(date -u '+%Y-%m-%dT%H:%M:%SZ') ; b12-openbao.sh $(sha256sum < "$0" | cut -c1-16)…${BANC:+ ; BANC}"
      "etape_$e"; echo "étape $e finie : $(date -u '+%Y-%m-%dT%H:%M:%SZ')"; } >> "$L" 2>&1
    n=$(tr -d '\n' < "$JETON" | grep -c -F -f - "$L" || true)   # valeur lue par le script, jamais affichée
    [ "$n" = 0 ] || { : > "$L"; echo "KO   K4 : valeur du jeton root dans le journal : journal vidé" | tee "$L"; exit 1; }
    echo "OK   K4 : valeur du jeton root absente du journal" >> "$L"
    k=$(grep -c '^KO' "$L" || true); rc=0
    [ "$k" = 0 ] || { echo "bilan : $k ligne(s) KO" >> "$L"; rc=1; }
    chmod 644 "$L"; cat "$L"; exit "$rc" ;;
  *) echo "usage : $0 releve | pose" >&2; exit 64 ;;
esac
