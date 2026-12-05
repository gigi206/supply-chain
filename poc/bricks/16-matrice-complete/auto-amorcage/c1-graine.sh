#!/usr/bin/env bash
# Auto-amorçage, C1 : copie de la graine sbuild-debian13 (disposition OCI gardée par G1) dans le vrai Zot, sous
# plateforme/graines/sbuild-debian13 (prédictions C1-1 à C1-18 : c1-predictions.md, 525b4b93 retouché en cba2ca1a).
# Accord du propriétaire : « Écrire (Reco.) », réponse reçue à 2026-12-05T22:18:21Z :
#   copie par le compte poc-ecriture (image par digest, .sig et .att par étiquette), lectures anonymes de Zot, un dry-run
#   serveur dans builds (aucun pod créé), lectures de Grafana (Loki, Prometheus) par le compte auditeur. Aucun pod, aucune
#   VM, aucune signature ; l'amorce n'est pas tirée.
# Confinement d'oras, cosign et curl (comme G1) : DOCKER_CONFIG vide, TUF_ROOT neuf, mandataire mort (127.0.0.1:9) sauf
# l'adresse de Zot (qui sert aussi Grafana) ; kubectl seul est lancé sans mandataire.
# Valeurs lues dans les fichiers, jamais recopiées ; auth_zot lue dans 08-trust-plane/commun.sh (fichier 0600, dossier 0700,
# effacé dès la fin des copies et à la sortie, même en échec).
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/16-matrice-complete/auto-amorcage/c1-graine.sh <étape>
#   sec     lectures locales et rendu du pod du dry-run, aucune requête
#   essai   hors réseau : les mêmes oras cp vers une disposition d'essai (~/.cache/supply-chain-poc/16/c1/essai), contrôlée
#           par verifier de g1-graine.sh, puis effacée
#   copie   le passage, sous l'accord (ACCORD='…' exigé) ; journal : c1-graine.log, refusé s'il existe
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
B=$here/../..
O8=$HOME/.cache/supply-chain-poc/08
S=$O8/secrets
CA=$O8/pki/ca-poc.crt
CLE=$B/08-trust-plane/resultats/chains-cle-publique.pem
COMMUN=$B/08-trust-plane/commun.sh
JREJEU=$B/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log
DEFAUTS_Y=$B/08c-durcissement/politiques/tekton-defauts.yaml
G=$O8/telechargements/oci/graines/builds/builders/sbuild-debian13
ANCIEN=builds/builders/sbuild-debian13
DEPOT=plateforme/graines/sbuild-debian13
W=$HOME/.cache/supply-chain-poc/16/c1
L=$here/c1-graine.log
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml

REG_HOTE=$(sed -n 's/^REG_HOTE=\([0-9.]*:[0-9]*\) .*/\1/p' "$COMMUN")
REGN=$(sed -n 's/^REG=\([a-z0-9.-]*:[0-9]*\) .*/\1/p' "$COMMUN")
IP=${REG_HOTE%%:*}
GRAF=https://$IP:3001
D=$(sed -n 's/^OK   E6 digest publié : sha256:\([0-9a-f]\{64\}\)$/\1/p' "$JREJEU")
read -r RAC_T RAC_D < <(sed -n 's/^OK   E3 mmdebstrap racine : \([0-9]*\) \([0-9a-f]\{64\}\)$/\1 \2/p' "$JREJEU")
read -r CHR_D CHR_T < <(sed -n 's/^OK   E5 couche du chroot, configuration : \([0-9a-f]\{64\}\) \([0-9]*\) [0-9a-f]\{64\}$/\1 \2/p' "$JREJEU")
T_SIG=sha256-$D.sig
T_ATT=sha256-$D.att
ACC='application/vnd.oci.image.manifest.v1+json,application/vnd.docker.distribution.manifest.v2+json,application/vnd.oci.image.index.v1+json'
ECARTS=0

masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g" \
  | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]'; }
arret() { echo "KO   $* ; arrêt"; exit 1; }
mesure() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); fi; }
# digest d'un objet de la disposition, lu dans index.json par son étiquette
idx() { python3 -I -c 'import json,sys; print(next(m["digest"][7:] for m in json.load(open(sys.argv[1]))["manifests"] if (m.get("annotations") or {}).get("org.opencontainers.image.ref.name") == sys.argv[2]))' "$G/index.json" "$1" 2>/dev/null; }

valeurs() {
  echo "## valeurs lues dans les fichiers"
  echo "  Zot depuis l'hôte : $REG_HOTE ; depuis les pods : $REGN (commun.sh) ; Grafana : $GRAF"
  echo "  graine : ${D:-VIDE} (E6 du rejeu du 01/12) ; dépôt de destination : $DEPOT"
  SIG_D=$(idx "$T_SIG"); ATT_D=$(idx "$T_ATT")
  CFG_D=$(python3 -I -c 'import json,sys; m=json.load(open(sys.argv[1])); print(m["config"]["digest"][7:], m["config"]["size"])' "$G/blobs/sha256/$D" 2>/dev/null)
  echo "  objets de la disposition : .sig ${SIG_D:0:12}… ; .att ${ATT_D:0:12}… ; config ${CFG_D:0:12}…"
  echo "  couches attendues (E3, E5) : ${RAC_D:0:12}… $RAC_T octets ; ${CHR_D:0:12}… $CHR_T octets"
  echo "  clé de Chains : $(sha256sum < "$CLE" | cut -c1-12)… ; CA : $([ -s "$CA" ] && echo présente || echo ABSENTE)"
  local v
  for v in REG_HOTE REGN IP D RAC_T RAC_D CHR_D CHR_T SIG_D ATT_D CFG_D; do [ -n "${!v}" ] || arret "valeur vide : $v"; done
  [ -s "$CA" ] && [ -s "$CLE" ] || arret "CA ou clé absente"
  DEFAUTS=$(yq -o=json '.default' "$DEFAUTS_Y")
  [ "$(jq -r '[.limits.cpu, .limits.memory] | map(select(. != null)) | length' <<< "$DEFAUTS")" = 2 ] || arret "limites par défaut de Tekton illisibles"
}

pod_json() { # pod nu du dry-run (forme de essai-aa-prefetch de v-banc.sh : runc, compte build, limites par défaut de Tekton)
  jq -n --arg i "$REGN/$DEPOT@sha256:$D" --argjson r "$DEFAUTS" '
    {runAsUser: 65532, runAsGroup: 65532, runAsNonRoot: true, allowPrivilegeEscalation: false, capabilities: {drop: ["ALL"]}} as $sc
    | {apiVersion: "v1", kind: "Pod", metadata: {name: "essai-aa-c1", namespace: "builds", labels: {"tekton.dev/task": "prefetch-deb", "essai": "auto-amorcage-c1"}},
       spec: {restartPolicy: "Never", serviceAccountName: "build", automountServiceAccountToken: false, nodeSelector: {zone: "build"},
         tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
         securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}},
         containers: [{name: "essai", image: $i, command: ["true"], securityContext: $sc, resources: $r}]}}'
}

verifier_disp() { bash "$here/g1-graine.sh" verifier "$1" "$D" "$RAC_T" "$RAC_D" "$CHR_D" "$CHR_T"; }

confiner() { # dossier de travail neuf (vide/ et tuf/ vides) ; mandataire mort sauf Zot
  mkdir -p "$W/vide" "$W/tuf" && chmod 700 "$W"
  [ -z "$(find "$W/vide" "$W/tuf" -mindepth 1 2>/dev/null)" ] || arret "dossier de confinement non vide : $W"
  : > "$W/curl.err"
  export DOCKER_CONFIG=$W/vide TUF_ROOT=$W/tuf
  export HTTPS_PROXY=http://127.0.0.1:9 HTTP_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9 http_proxy=http://127.0.0.1:9
  export NO_PROXY=$IP no_proxy=$IP
}
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
cu() { curl -sS --proto '=https' --cacert "$CA" --max-time 20 "$@" 2>> "$W/curl.err"; }
U=https://$REG_HOTE/v2
tete() { # chemin : code HTTP et Docker-Content-Digest (ou Content-Length) d'un HEAD anonyme
  cu -I -o "$W/tete.h" -H "Accept: $ACC" -w '%{http_code}' "$U/$1"; echo " $(tr -d '\r' < "$W/tete.h" | awk '{k = tolower($1)} k == "docker-content-digest:" {d = $2} k == "content-length:" {l = $2} END {print (d ? d : "-"), (l ? l : "-")}')"
}
etiquettes() { # dépôt : code HTTP, puis les étiquettes triées sur une ligne (ou « - »)
  local c; c=$(cu -o "$W/tags.json" -w '%{http_code}' "$U/$1/tags/list?n=1000")
  echo "$c $(python3 -I -c 'import json,sys; t=sorted(json.load(open(sys.argv[1])).get("tags") or []); print(" ".join(t) if t else "-")' "$W/tags.json" 2>/dev/null || echo "-")"
}
graf() { # uid expression : réponse brute dans $W/r.json, code HTTP en sortie (compte auditeur, comme 20-kpi/alertes-verif.sh)
  jq -nc --arg u "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $u}, expr: $e, instant: true, range: false, queryType: "instant", maxLines: 1}]}' > "$W/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$W/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$W/q.json" "$GRAF/api/ds/query" 2>> "$W/curl.err"
}
disque() { # « point=valeur » par système de fichiers de sc-stockage
  local c; c=$(graf prometheus 'disque_utilise_ratio')
  [ "$c" = 200 ] || { echo "illisible (HTTP $c)"; return; }
  jq -r '[.results.A.frames[]? | select((.data.values | length) > 1) | "\(.schema.fields[1].labels.point)=\(.data.values[1][0])"] | if length == 0 then "aucune" else join(" ") end' "$W/r.json"
}
loki_compte() { # expression LogQL de compte : nombre (0 si aucune série), « illisible » sinon
  local c; c=$(graf loki "$1")
  [ "$c" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$W/r.json" 2>/dev/null || echo illisible
}
verdict() { # libellé obtenu attendu : arrêt fermé en mode témoin (avant toute écriture), écart mesuré sinon
  if [ "$MODE" = temoin ]; then [ "$2" = "$3" ] && echo "OK   $1 : $2" || arret "$1 : $2 (attendu : $3)"; else mesure "$@"; fi
}
relire() { # dépôt suffixe : relectures anonymes et cosign d'un dépôt qui doit porter la graine et ses deux objets (MODE fixé par l'appelant)
  local dep=$1 s=$2 h dg ln c tags rc n bd bt
  read -r h dg _ < <(tete "$dep/manifests/sha256:$D")
  verdict "$s HEAD du manifeste ($dep)" "$h $dg" "200 sha256:$D"
  read -r c tags < <(etiquettes "$dep")
  verdict "$s étiquettes ($dep)" "$c $tags" "200 $(printf '%s\n' "$T_ATT" "$T_SIG" | sort | tr '\n' ' ' | sed 's/ $//')"
  read -r h dg _ < <(tete "$dep/manifests/$T_SIG"); verdict "$s .sig ($dep)" "$h $dg" "200 sha256:$SIG_D"
  read -r h dg _ < <(tete "$dep/manifests/$T_ATT"); verdict "$s .att ($dep)" "$h $dg" "200 sha256:$ATT_D"
  for b in "${CFG_D% *} ${CFG_D#* }" "$RAC_D $RAC_T" "$CHR_D $CHR_T"; do
    read -r bd bt <<< "$b"
    read -r h _ ln < <(tete "$dep/blobs/sha256:$bd")
    verdict "$s HEAD du blob ${bd:0:12}… ($dep)" "$h $ln" "200 $bt"
  done
  c=$(cu -o "$W/referrers-$s.json" -w '%{http_code}' "$U/$dep/referrers/sha256:$D")
  verdict "$s referrers ($dep)" "$c $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1])).get("manifests") or []))' "$W/referrers-$s.json" 2>/dev/null || echo illisible)" "200 0"
  rc=0
  cosign verify-attestation --key "$CLE" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$dep@sha256:$D" > "$W/att-$s.json" 2> "$W/cosign-att-$s.err" < /dev/null || rc=$?
  n=$(python3 -I - "$W/att-$s.json" "$D" <<'PY'
import base64, json, sys
n = 0
for l in open(sys.argv[1]):
    l = l.strip()
    if not l: continue
    s = json.loads(base64.b64decode(json.loads(l)["payload"]))
    n += any((x.get("digest") or {}).get("sha256") == sys.argv[2] for x in s.get("subject", []))
print(n)
PY
)
  [ "$rc" = 0 ] || grep -v '^$' "$W/cosign-att-$s.err" | sed -E 's#https?://([A-Za-z0-9.:-]+)[^ ]*#\1#g' | sed 's/^/    cosign : /' | head -6
  verdict "$s verify-attestation ($dep ; code, enveloppes dont le sujet est la graine)" "$rc ${n:-illisible}" "0 2"
  rc=0
  cosign verify --key "$CLE" --insecure-ignore-tlog=true --registry-cacert "$CA" "$REG_HOTE/$dep@sha256:$D" \
    > "$W/sig-$s.json" 2> "$W/cosign-sig-$s.err" < /dev/null || rc=$?
  [ "$rc" = 0 ] || grep -v '^$' "$W/cosign-sig-$s.err" | sed -E 's#https?://([A-Za-z0-9.:-]+)[^ ]*#\1#g' | sed 's/^/    cosign : /' | head -6
  verdict "$s verify du .sig ($dep ; code, signatures)" "$rc $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$W/sig-$s.json" 2>/dev/null || echo illisible)" "0 1"
}
auth_fermer() { find "$HOME/.cache/supply-chain-poc/16/c1/auth" -mindepth 1 -delete 2> /dev/null || true; }

case "${1:-}" in
  sec)
    { echo "# c1-graine.sh sec, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$here" rev-parse --short=8 HEAD)"
      ( valeurs && echo "## C1-1 (hors réseau)" && verifier_disp "$G" && echo "## pod du dry-run (rendu)" && pod_json | jq -c '{nom: .metadata.name, espace: .metadata.namespace, image: .spec.containers[0].image, limites: .spec.containers[0].resources.limits}' )
    } 2>&1 | masque; exit ;;
  essai)
    E=$HOME/.cache/supply-chain-poc/16/c1/essai
    [ ! -e "$E" ] || [ -z "$(ls -A "$E")" ] || { echo "disposition d'essai non vide : $E" >&2; exit 1; }
    { valeurs || exit 1
      mkdir -p "$E"
      echo "## essai hors réseau : les mêmes copies, vers une disposition (début $(date -u +%H:%M:%S))"
      oras cp --from-oci-layout "$G@sha256:$D" --to-oci-layout "$E/d@sha256:$D" > "$W.essai-image.out" 2>&1 && echo "OK   image par digest" || echo "KO   image : $(tail -2 "$W.essai-image.out" | tr '\n' ' ')"
      for e in "$T_SIG" "$T_ATT"; do
        oras cp --from-oci-layout "$G:$e" --to-oci-layout "$E/d:$e" > "$W.essai-tag.out" 2>&1 && echo "OK   étiquette ${e: -3}" || echo "KO   ${e: -3} : $(tail -2 "$W.essai-tag.out" | tr '\n' ' ')"
      done
      echo "  sortie d'oras (image) : $(grep -cE '^Exists' "$W.essai-image.out") Exists, $(grep -cE '^(Uploaded|Copied)' "$W.essai-image.out") Uploaded ou Copied (fin $(date -u +%H:%M:%S))"
      verifier_disp "$E/d" && echo "OK   disposition d'essai conforme" || echo "KO   disposition d'essai"
    } 2>&1 | masque
    find "$HOME/.cache/supply-chain-poc/16/c1/essai" -delete 2> /dev/null; find "$HOME/.cache/supply-chain-poc/16" -maxdepth 1 -name 'c1.essai-*.out' -delete
    echo "disposition d'essai effacée : $([ -e "$E" ] && echo NON || echo oui)"; exit ;;
  copie) ;;
  *) echo "usage : $0 sec|essai|copie" >&2; exit 2 ;;
esac

[ -n "${ACCORD:-}" ] || { echo "accord nommé absent (ACCORD='…')" >&2; exit 1; }
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
{
  echo "# c1-graine.sh copie, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$here" rev-parse --short=8 HEAD), oras $(oras version 2>/dev/null | awk '/^Version/ {print $2}'), cosign $(cosign version 2>&1 | awk '/^GitVersion/ {print $2}')"
  echo "accord du propriétaire, recopié : « $ACCORD »"
  valeurs || exit 1
  confiner
  trap auth_fermer EXIT

  echo "## C1-1 : disposition de G1, revérifiée hors réseau"
  verifier_disp "$G" || arret "C1-1 disposition de G1"
  echo "OK   C1-1 disposition de G1 conforme"

  echo "## C1-2 : état de départ du dépôt de destination (anonyme)"
  read -r c tags < <(etiquettes "$DEPOT")
  echo "  étiquettes : HTTP $c ; $tags"
  if [ "$c" = 404 ] && grep -q NAME_UNKNOWN "$W/tags.json"; then
    DEPART=absent
  elif [ "$c" = 200 ]; then
    for t in $tags; do [ "$t" = - ] || [ "$t" = "$T_SIG" ] || [ "$t" = "$T_ATT" ] || arret "C1-2 étiquette étrangère : $t"; done
    for t in $tags; do
      [ "$t" = - ] && continue
      a=$([ "$t" = "$T_SIG" ] && echo "$SIG_D" || echo "$ATT_D")
      read -r h dg _ < <(tete "$DEPOT/manifests/$t")
      [ "$dg" = "sha256:$a" ] || arret "C1-2 $t désigne ${dg:-rien} (HTTP $h), pas ${a:0:12}…"
    done
    DEPART=present
  else
    arret "C1-2 état illisible (HTTP $c)"
  fi
  echo "OK   C1-2 départ : $DEPART"

  echo "## C1-3 : témoins avant, sur $ANCIEN (instrument relu avant toute écriture ; un KO arrête)"
  python3 -I -c 'import json,sys; print("\n".join(sorted(json.load(open(sys.argv[1]))["repositories"])))' <(cu "$U/_catalog?n=1000") > "$W/catalogue-avant" 2>/dev/null
  N=$(grep -c . "$W/catalogue-avant"); echo "  dépôts au catalogue : $N"
  [ "$N" -gt 0 ] || arret "C1-3 catalogue illisible"
  read -r c AV_TAGS < <(etiquettes "$ANCIEN")
  AV=$(for t in $AV_TAGS; do read -r h dg _ < <(tete "$ANCIEN/manifests/$t"); echo "$t=$dg"; done | sort | tr '\n' ' ')
  read -r h AV_D _ < <(tete "$ANCIEN/manifests/sha256:$D")
  MODE=temoin relire "$ANCIEN" "C1-3 témoin"
  Q_LOKI='sum(count_over_time({noeud="sc-stockage", source="audit-zot"} |= "plateforme/graines" [1h]))'
  LOKI_AV=$(loki_compte "$Q_LOKI"); echo "  C1-16 compte Loki avant : $LOKI_AV"
  [ "$LOKI_AV" != illisible ] || arret "C1-3 Loki illisible"
  echo "## C1-4 : disque de sc-stockage avant (Prometheus par Grafana)"
  DQ_AV=$(disque); echo "  $DQ_AV"
  case $DQ_AV in illisible*|aucune) arret "C1-4 disque illisible" ;; esac
  for x in $DQ_AV; do python3 -I -c 'import sys; sys.exit(0 if float(sys.argv[1]) < 0.75 else 1)' "${x#*=}" || arret "C1-4 ${x%%=*} à ${x#*=} (seuil 0,75)"; done
  echo "OK   C1-4 disque sous 0,75"

  echo "## copie (poc-ecriture), début $(date -u +%H:%M:%S)"
  (umask 077 && mkdir -p "$W/auth")
  eval "$(awk '/^auth_zot\(\) \{/,/^}/' "$COMMUN")"
  declare -F auth_zot > /dev/null || arret "auth_zot introuvable dans commun.sh"
  auth_zot "$W/auth/config.json"
  t0=$(date -u +%s)
  oras cp --from-oci-layout "$G@sha256:$D" "$REG_HOTE/$DEPOT@sha256:$D" --to-ca-file "$CA" --to-registry-config "$W/auth/config.json" \
    > "$W/oras-image.out" 2> "$W/oras-image.err" < /dev/null; rc=$?
  t1=$(date -u +%s)
  mesure "C1-5 oras cp de l'image par digest (code)" "$rc" 0
  echo "  C1-6 sortie d'oras : $(grep -cE '^Exists' "$W/oras-image.out") Exists, $(grep -cE '^(Uploaded|Copied)' "$W/oras-image.out") Uploaded ou Copied ; durée $((t1 - t0)) s"
  sed -E 's/^/    /' "$W/oras-image.out" | cut -c1-110 | head -8
  [ "$rc" = 0 ] || { sed 's/^/    erreur : /' "$W/oras-image.err" | tail -4; arret "C1-5 copie de l'image"; }
  mesure "C1-6 durée inférieure à 600 s" "$([ $((t1 - t0)) -lt 600 ] && echo oui || echo "non ($((t1 - t0)) s)")" oui
  for e in "$T_SIG" "$T_ATT"; do
    oras cp --from-oci-layout "$G:$e" "$REG_HOTE/$DEPOT:$e" --to-ca-file "$CA" --to-registry-config "$W/auth/config.json" \
      > "$W/oras-${e: -3}.out" 2> "$W/oras-${e: -3}.err" < /dev/null; rc=$?
    mesure "C1-7 oras cp de l'étiquette ${e: -3} (code)" "$rc" 0
    [ "$rc" = 0 ] || sed 's/^/    erreur : /' "$W/oras-${e: -3}.err" | tail -4
  done
  auth_fermer
  T_FIN=$(date -u +%s)
  echo "  fin des copies $(date -u +%H:%M:%S) ; authentification effacée : $([ -z "$(ls -A "$W/auth")" ] && echo oui || echo NON)"

  echo "## relectures anonymes et cosign au nouveau chemin (C1-8 à C1-14 ; options de cosign de G2)"
  MODE=mesure relire "$DEPOT" "C1-8..14"
  python3 -I -c 'import json,sys; print("\n".join(sorted(json.load(open(sys.argv[1]))["repositories"])))' <(cu "$U/_catalog?n=1000") > "$W/catalogue-apres" 2>/dev/null
  mesure "C1-12 dépôts nouveaux au catalogue" "$(comm -13 "$W/catalogue-avant" "$W/catalogue-apres" | tr '\n' ' ' | sed 's/ $//')" "$([ "$DEPART" = absent ] && echo "$DEPOT")"
  mesure "C1-12 dépôts disparus du catalogue" "$(comm -23 "$W/catalogue-avant" "$W/catalogue-apres" | grep -c . || true)" 0
  read -r c AP_TAGS < <(etiquettes "$ANCIEN")
  AP=$(for t in $AP_TAGS; do read -r h dg _ < <(tete "$ANCIEN/manifests/$t"); echo "$t=$dg"; done | sort | tr '\n' ' ')
  read -r h AP_D _ < <(tete "$ANCIEN/manifests/sha256:$D")
  mesure "C1-12 $ANCIEN inchangé (étiquettes et digests, graine)" "$AP $AP_D" "$AV $AV_D"

  echo "## C1-15 : admission (dry-run serveur, aucun pod créé)"
  pod_json > "$W/pod.json"
  if kc create --dry-run=server -f "$W/pod.json" > "$W/dry.out" 2>&1; then mesure "C1-15 pod à la nouvelle référence admis" admis admis
  else mesure "C1-15 pod à la nouvelle référence admis" "refusé : $(head -c 300 "$W/dry.out" | tr '\n' ' ')" admis; fi
  echo "  pods essai-aa-c1 présents dans builds : $(kc get pod -n builds essai-aa-c1 --ignore-not-found -o name | grep -c . || true)"

  echo "## C1-16 : audit de Zot dans Loki (Grafana, compte auditeur ; reprises toutes les 15 s jusqu'à 90 s)"
  for i in 1 2 3 4 5 6 7; do
    v=$(loki_compte "$Q_LOKI"); [ "$v" != illisible ] && [ "$v" -gt "$LOKI_AV" ] 2> /dev/null && break
    [ "$i" = 7 ] || sleep 15
  done
  mesure "C1-16 lignes d'audit qui citent plateforme/graines (hausse)" "$([ "$v" != illisible ] && [ "$v" -gt "$LOKI_AV" ] 2> /dev/null && echo hausse || echo "$v")" hausse
  echo "  compte : $LOKI_AV avant, $v après"

  echo "## C1-17 : disque de sc-stockage après (au moins 120 s après la fin des copies)"
  while [ $(( $(date -u +%s) - T_FIN )) -lt 120 ]; do sleep 10; done
  DQ_AP=$(disque); echo "  avant : $DQ_AV ; après : $DQ_AP"
  for x in $DQ_AP; do
    av=$(tr ' ' '\n' <<< "$DQ_AV" | sed -n "s#^${x%%=*}=##p")
    mesure "C1-17 hausse sur ${x%%=*} inférieure à 0,04" "$(python3 -I -c 'import sys; a, b = float(sys.argv[1]), float(sys.argv[2]); print("oui" if b - a < 0.04 else "non (%+.4f)" % (b - a))' "${av:-nan}" "${x#*=}" 2>/dev/null || echo illisible)" oui
  done

  echo "## C1-18 : confinement et secrets"
  mesure "C1-18 TUF_ROOT vide" "$([ -z "$(ls -A "$W/tuf")" ] && echo oui || echo non)" oui
  mesure "C1-18 DOCKER_CONFIG vide" "$([ -z "$(ls -A "$W/vide")" ] && echo oui || echo non)" oui
  mesure "C1-18 requêtes refusées par le mandataire mort" "$(cat "$W"/*.err 2>/dev/null | grep -ciE 'proxyconnect|127\.0\.0\.1:9')" 0
  mesure "C1-18 dossier d'authentification vide" "$([ -z "$(ls -A "$W/auth")" ] && echo oui || echo non)" oui
  echo "  erreurs de curl : $(wc -l < "$W/curl.err") ligne(s)"
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "écarts mesurés : $ECARTS"
} 2>&1 | masque > "$L"
auth_fermer
N=$(grep -cE '^ *(KO|ÉCART)' "$L")
echo "écarts : $N" >> "$L"
cat "$L"
[ "$N" = 0 ]
