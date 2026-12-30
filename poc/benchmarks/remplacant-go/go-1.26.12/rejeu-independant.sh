#!/usr/bin/env bash
# Passage à Go 1.26.12, étape I7 : rejeu indépendant de l'image et VSA. Cadrage : « I7 ». Le travail est celui de replay.sh (brique 10), non modifié, tiré du
# commit POUSSÉ dans un clone jetable ; ce script fixe les valeurs, l'ordre et les contrôles. Journaux et VSA : resultats/rejeu-96f729be (jamais réécrits).
#   hote      HÔTE SEUL, VM éteintes : commit poussé, outils et politique, recette signée, archive Go, chargement de replay.sh et de preuves.sh, garde des 24 h
#   entrees   ACCORD ; sc-stockage et sc-replay allumées : archive Go copiée dans ~/.cache/supply-chain-poc/10, Go remplacé dans sc-replay (sudo dans la VM), R3
#   rebuild   ACCORD ; sc-replay, au moins 24 h après la construction : R4, lien réseau de la VM coupé 1 200 s
#   vsa       ACCORD ; sc-replay : énoncé écrit et signé dans la VM par la clé du domaine, qui n'en sort pas
#   porte     ACCORD ; cluster : clé de VSA en service, porte avant (un Job dans porte)
#   pousser   ACCORD ; cluster ; ÉCRIT DÉFINITIVEMENT DANS ZOT (builds/vsa/sample-app). Lit zot-poc-replay.password, jamais affiché ; porte après, lectures
#   loki      cluster, lecture seule, lit controle.key : manifestes écrits sous builds/vsa/sample-app depuis DEPUIS (epoch)
# Usage : [ACCORD='…'] mise -C <principale> exec -- bash <chemin absolu> <étape>…      Arrêt à la première étape en écart.
set -uo pipefail
export LC_ALL=C; umask 077; unset SSH_AUTH_SOCK
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain B10=poc/bricks/10-independent-replay B08=poc/bricks/08-trust-plane
POUSSE=214d44c22e672bd018d5c252b9102bd8964bae30 BR=refs/remotes/origin/claude/focused-fermi-ul5y20 POLITIQUE=6c44219 POL=143c6227818b73183bc33a4775cdede288b3b8714a13ef6eed43d4a6235d49dd
VE=eda0fe010d219cb3819c22f0d8746c33526508ccffa555c3697b000b9245ca7a RB=a1945ff2374ffd66a8e130c29aa313f259a62128a11986dc4d07045cdf6b6534 VS=734fb1a8a372997208eed30137483d4e6030078611964ce65da332ee29c6d540
pred() { awk -F'\t' -v k="$1" '$1 == k {print $2}' "$h/predits.tsv"; }; NI=$(pred image) NB=$(pred image_de_build) BIN=$(pred binaire_image) SHA=$(pred archive)
NCI=$(awk -F'\t' '$1 == "construire-image" {sub("sha256:", "", $3); print $3}' "$h/signees/refs.tsv"); COMMIT=6391fd437f26696847041be3226bbbf633f55a2f
FER=74c265e703fb1ab823b64ac7d62c31c73b5e426895a15d54c57670bdfbffbcdd WEB=47f72275aa786c3c2d4393d7601e118fb2b1a17d928dca477f6dac89eb852bcb
UID_RUN=3e0745a8-7bf4-4ad5-9031-51ef4cb669c8 FIN=2026-12-30T14:30:52Z A=go1.26.12.linux-amd64.tar.gz
O=$HOME/.cache/supply-chain-poc G=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12; TEL=${TEL_ESSAI:-$O/10/telechargements}; RJ=${RJ_ESSAI:-$h/resultats/rejeu-96f729be}
ZOT=192.168.161.13:5000 CA=$O/08/pki/ca-poc.crt; export KUBECONFIG=${KUBECONFIG_ESSAI:-$HOME/.kube/supply-chain-poc.yaml}
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
arret() { echo "ARRÊT : $*"; KO=$((KO + 1)); echo "## arrêt : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"; exit 1; }
accord() { [ -n "${ACCORD:-}" ] || { echo "ACCORD absent : rien n'est fait"; exit 2; }; echo "accord du propriétaire : « $ACCORD »"; }
somme() { sha256sum < "$1" | cut -c1-64; }
nb() { grep -cE -- "$1" "$2" 2> /dev/null || true; }
place_vm() { # Mo libres, puis Mo laissés par le rejeu précédent (r4 et racine BuildKit), que rebuild.sh efface au départ
  ssh -i "$O/10/ssh/id_ed25519" -o IdentitiesOnly=yes -o UserKnownHostsFile="$O/10/ssh/known_hosts" -o StrictHostKeyChecking=yes -o BatchMode=yes replay@192.168.162.14 \
    'df -BM --output=avail / | tail -1 | tr -dc 0-9; echo; sudo du -smc /home/replay/r4 /var/lib/replay-buildkit 2> /dev/null | tail -1 | cut -f1' < /dev/null 2> /dev/null | paste -sd' '; }
vsa_zot() { curl -sS --noproxy '*' --max-time 30 --cacert "$CA" "https://$ZOT/v2/builds/vsa/sample-app/referrers/sha256:$NI" | jq -r '.manifests | length' 2> /dev/null; }

depot() { # clone jetable au commit poussé ; la garde « HEAD poussé » de replay.sh y lit des branches locales : ici, le suivi local d'origin
  [ -z "${DEPOT_ESSAI:-}" ] || { W_DEPOT=$DEPOT_ESSAI; return; }
  W_DEPOT=$W/depot; [ ! -e "$W_DEPOT" ] || return 0
  git -C "$PR" merge-base --is-ancestor "$POUSSE" "$BR" || arret "$POUSSE absent de $BR"
  git clone -q --shared --no-checkout "$PR" "$W_DEPOT" && git -C "$W_DEPOT" checkout -q --detach "$POUSSE" || arret "clone refusé"; echo "     clone au commit poussé $(git -C "$W_DEPOT" rev-parse --short=8 HEAD)"; }
rejouer() { # jalon étape : replay.sh du clone, avec les valeurs de l'image neuve ; code de sortie rendu
  local r; env DISTRO=rke2 RESEAU=cilium JALON="$1" RESULTATS_REPLAY="$RJ" IMAGE="builds/sample-app@sha256:$NI" INVOCATION="$UID_RUN" FIN_BUILD="${FIN_ESSAI:-$FIN}" \
    GO_ARCHIVE="$A" GO_SHA256="$SHA" POLITIQUE_COMMIT="$POLITIQUE" APP_REEL="sha256:$NI" bash "$W_DEPOT/$B10/replay.sh" "$2" < /dev/null 2>&1 | cut -c1-330 | sed 's/^/     /'; r=${PIPESTATUS[0]}
  attendu "replay.sh $2 : code, KO" "$r $(nb '^ *KO ' "$RJ/$1-$2.log")" "0 0"; [ "$KO" = 0 ] || arret "étape $2 en écart ; journal gardé"; }

etape_hote() {
  local f r; depot; cd / || exit 1
  for f in "verifier_entrees.py $VE" "rebuild.sh $RB" "vsa.py $VS"; do attendu "${f% *} = celui de la VSA du 25/11" "$(somme "$W_DEPOT/$B10/outils/${f% *}")" "${f#* }"; done
  attendu "politique à $POLITIQUE" "$(git -C "$PR" show "$POLITIQUE:$B10/politique-replay.md" | sha256sum | cut -c1-64)" "$POL"; attendu "politique changée depuis" "$(git -C "$PR" log --oneline "$POLITIQUE..$POUSSE" -- "$B10/politique-replay.md" "$B10/outils" | wc -l)" 0
  attendu "recette de la tâche signée" "$(/usr/bin/python3 -I - "$h/signees/construire-image.signee.yaml" "$NB" <<'PY'
import hashlib, re, sys, yaml
t = "\n".join(e.get("script", "") for e in yaml.safe_load(open(sys.argv[1]))["spec"]["steps"])
l = re.search(r"cat > /tmp/df/Dockerfile <<'FIN'\n(.*?)\n *FIN\n", t, re.S).group(1).split("\n")
r = min(len(x) - len(x.lstrip()) for x in l if x.strip()); d = "\n".join(x[r:] for x in l) + "\n"
c = re.search(r'sha256sum < /tmp/df/Dockerfile \| cut -c1-64\)" = ([0-9a-f]{64})', t).group(1)
b = re.search(r"(buildctl --addr \S+ build .*?rewrite-timestamp=true)", t, re.S).group(1)
print(hashlib.sha256(d.encode()).hexdigest() == c, f"magasin@sha256:{sys.argv[2]}" in b, '-trimpath -buildvcs=false -ldflags "-s -w -buildid= -X main.Version=1.0.0"' in d)
PY
)" "True True True"
  attendu "invocation et entrées dans l'attestation de I5" "$(while read -r l; do /usr/bin/python3 -I "$W_DEPOT/$B10/outils/entrees.py" "$UID_RUN" <<< "$l"; done < "$G/construction/att.json" | awk '{print $1 "=" substr($3, 1, 8)}' | sort | paste -sd' ')" \
    "builder-go-voie-d=${NB:0:8} construire-image=${NCI:0:8} fermeture=${FER:0:8} web-dist=${WEB:0:8}"
  attendu "archive Go vérifiée le 29/12" "$(somme "$G/telecharge/$A")" "$SHA"; attendu "outils du domaine présents" "$(cd "$O/10/telechargements" && for f in buildkit-v0.25.2.linux-amd64.tar.gz runc.amd64 cosign-linux-amd64 oras_1.3.6_linux_amd64.tar.gz; do test -s "$f" && echo x; done | wc -l)" 4
  r=0; f=$(env IMAGE=x INVOCATION=x RESULTATS_REPLAY="$W/rj" JALON=essai bash "$W_DEPOT/$B10/replay.sh" essai-chargement 2>&1 < /dev/null) || r=$?; attendu "replay.sh se charge" "$r ${f##*$'\n'}" "2 étape inconnue : essai-chargement"
  r=0; f=$(env DISTRO=rke2 RESEAU=cilium APP_REEL="sha256:$NI" RESULTATS="$W" bash "$W_DEPOT/$B08/preuves.sh" essai-chargement 2>&1 < /dev/null) || r=$?; attendu "preuves.sh se charge" "$r ${f##*$'\n'}" "2 étape inconnue : essai-chargement"
  if [ "$(date -u +%s)" -lt $(($(date -u -d "$FIN" +%s) + 86400)) ]; then   # refus réel de replay.sh, avant tout transport
    f=$(env RESULTATS_REPLAY="$W/rj" JALON=essai FIN_BUILD="$FIN" bash "$W_DEPOT/$B10/replay.sh" rebuild 2>&1 < /dev/null | tail -1); attendu "garde des 24 h" "$f" "REFUS : moins de 24 h depuis la fin du build ($FIN)"; fi; }

etape_entrees() {
  accord; local l x; depot; x=$(place_vm); attendu "place dans sc-replay : ${x:-illisible} Mo (libres, repris au départ) ; 1500 libres et 4500 en tout au moins" "$(awk '{print (NF == 2 && $1 >= 1500 && $1 + $2 >= 4500) ? "oui" : "non"}' <<< "${x:-0 0}")" oui
  [ "$KO" = 0 ] || arret "place : ne rien effacer, prévenir la session qui tient caddyrv"; [ -e "$TEL/$A" ] || cp "$G/telecharge/$A" "$TEL/$A"; attendu "archive Go dans le cache du domaine" "$(somme "$TEL/$A")" "$SHA"; [ "$KO" = 0 ] || arret "archive"
  rejouer r2 outils; l=$RJ/r2-outils.log; attendu "R-1, empreintes, version de Go" "$(nb ': OK$' "$l") $(sed -n 's/^go version //p' "$l")" "5 go1.26.12 linux/amd64"; [ "$KO" = 0 ] || arret "outils"
  rejouer r3 transporter; l=$RJ/r3-transporter.log; attendu "R-2, bundles" "$(sed -n "s/^bundles horodatés de l'image : //p" "$l")" 6
  attendu "R-2, entrées" "$(sed -nE 's/^copié : (tekton|plateforme|builds\/fermetures|entrees)[^@]*@sha256:([0-9a-f]{8})[0-9a-f]* -> (.*)$/\3=\2/p' "$l" | sort | paste -sd' ')" "builder-go-voie-d=${NB:0:8} construire-image=${NCI:0:8} fermeture=${FER:0:8} web-dist=${WEB:0:8}"
  rejouer r3 verifier_entrees; l=$RJ/r3-verifier_entrees.log
  attendu "R-3, bundles, commit, bilan" "$(sed -n 's/^bundles vérifiés : //p' "$l") $(sed -n 's/^OK   commit de main //p' "$l") $(sed -n 's/^## bilan : //p' "$l")" "6 sur 6 $COMMIT 0 KO"
  attendu "R-3, fin signée" "$(sed -n 's/^finishedOn signé : \([^ ]*\) .*/\1/p' "$l")" "$FIN"; }

etape_rebuild() {
  accord; local l=$RJ/r4-rebuild.log; depot; grep -q '^## bilan : 0 KO' "$RJ/r3-verifier_entrees.log" 2> /dev/null || arret "R3 absente ou en écart"
  [ "$(date -u +%s)" -ge $(($(date -u -d "${FIN_ESSAI:-$FIN}" +%s) + 86400)) ] || arret "moins de 24 h depuis $FIN : rien n'est lancé"
  rejouer r4 rebuild; v() { sed -n "s/^$1=//p" "$l" | head -1 | cut -d' ' -f1; }
  attendu "R-4, verdict, image" "$(v verdict) $(v image_reconstruite)" "PASSED sha256:$NI"; attendu "R-4, binaire de l'image" "$(v binaire_image)" "$BIN"; attendu "R-4, binaire du go build" "$(v binaire_go_build)" "$BIN"
  attendu "R-4, hors ligne" "$(nb '^OK   (sortie de la VM inchangée|rebuild terminé)' "$l")" 2; echo "     image de build du domaine (relevé) : $(v image_de_build_domaine)"; }

etape_vsa() {
  accord; local e=$RJ/r5-vsa-enonce.json l=$RJ/r5-vsa.log; depot; rejouer r5 vsa
  attendu "R-5, un seul bundle" "$(nb "^OK   bundles de l'invocation $UID_RUN parmi 6 : \['bundle-[0-9a-f]+'\]" "$l")" 1; attendu "R-5, signée puis revérifiée" "$(nb '^(attest-blob|verify-blob-attestation, clé du domaine) : code 0' "$l")" 2
  attendu "R-5, énoncé" "$(jq -r '[.subject[0].digest.sha256, .predicate.verificationResult, .predicate.verifier.version.go, .predicate.policy.digest.sha256, .predicate.verifier.version["verifier_entrees.py"], .predicate.verifier.version["rebuild.sh"], .predicate.verifier.version["vsa.py"], (.predicate.verifiedLevels | join("+"))] | join(" ")' "$e")" \
    "$NI PASSED go1.26.12 $POL $VE $RB $VS SLSA_BUILD_LEVEL_3+POC_REPLAY_BIT_IDENTIQUE"
  attendu "R-5, clé du dépôt" "$(cosign verify-blob-attestation --bundle "$RJ/r5-vsa.bundle.json" --new-bundle-format --key "$W_DEPOT/$B10/resultats/vsa-cle-publique.pem" --insecure-ignore-tlog --type https://slsa.dev/verification_summary/v1 --digest "$NI" --digestAlg sha256 2>&1 | tail -1)" "Verified OK"; }

champs() { sed -n 's/^VERDICT|//p' "$1" | head -1 | cut -d'|' -f2,6,8,9 | sed 's/ VSA retenue.*//'; }   # verdict de ec, horodatage, contrôle 6 et son compte
bonne_image() { attendu "image jugée" "$(sed -n 's/^## passage [a-z]* ; image //p' "$1")" "builds/sample-app@sha256:$NI"; }
etape_porte() {
  accord; depot; attendu "clé de VSA en service dans la porte" "$(kubectl --request-timeout=20s get configmap -n porte porte -o json 2> /dev/null < /dev/null | jq -j '.data["vsa.pub"]' | sha256sum | cut -c1-64)" "$(somme "$W_DEPOT/$B10/resultats/vsa-cle-publique.pem")"
  attendu "VSA de l'image dans Zot" "$(vsa_zot)" 0; [ "$KO" = 0 ] || arret "porte non lancée"
  rejouer r5 porte_avant; bonne_image "$RJ/r5-porte-avant.copie.log"; attendu "R-6, ec, horodatage, contrôle 6" "$(champs "$RJ/r5-porte-avant.copie.log")" "true|ok|refus|0/0"; }

etape_pousser() {
  accord; depot; [ -s "$RJ/r5-porte-avant.copie.log" ] || arret "porte avant non jouée"; attendu "VSA de l'image dans Zot, avant" "$(vsa_zot)" 0; [ "$KO" = 0 ] || arret "rien n'est poussé"
  echo "     DEPUIS=$(date -u +%s)"; rejouer r5 pousser_vsa; attendu "VSA de l'image dans Zot, après" "$(vsa_zot)" 1
  rejouer r5 porte_apres; bonne_image "$RJ/r5-porte-apres.copie.log"; attendu "R-7, ec, horodatage, contrôle 6" "$(champs "$RJ/r5-porte-apres.copie.log")" "true|ok|ok|1/1"; attendu "R-7, même verdict" "$(nb '^OK   même verdict' "$RJ/r5-porte_apres.log")" 1
  rejouer r5 lire_vsa; attendu "R-8, lectures" "$(nb '^OK ' "$RJ/r5-lire_vsa.log")" 10; }

etape_loki() {
  local x n; for _ in $(seq 24); do x=$(curl -sS --noproxy '*' --cacert "$CA" --cert "$O/08/pki/controle.crt" --key "$O/08/secrets/controle.key" -G https://192.168.161.13:3100/loki/api/v1/query_range --data-urlencode 'query={source="audit-zot"} |= "/v2/builds/vsa/sample-app/manifests/"' \
      --data-urlencode "start=${DEPUIS:?epoch du push}" --data-urlencode limit=1000 | jq -r '.data.result[]?.values[]? | .[1] | fromjson? | select(.action == "PUT") | "\(.time[0:19])Z \(.subject) \(.object) \(.status)"' | sort)
    n=$(awk 'NF {print $2, $4}' <<< "$x" | sort | uniq -c | awk '{print $2 "=" $1 " " $3}' | paste -sd' ' -); [ "$n" != "poc-replay=1 201" ] || break; sleep 5; done
  attendu "R-9, manifestes sous builds/vsa/sample-app" "${n:-aucun}" "poc-replay=1 201"; sed '/^$/d; s/^/       /' <<< "$x" | cut -c1-230; }

[ $# -gt 0 ] || { sed -n 2,11p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
[[ "$NI $NB $BIN $SHA $NCI" =~ ^([0-9a-f]{64}\ ?){5}$ ]] || { echo "valeurs prédites illisibles"; exit 1; }
W=$(mktemp -d "$G/rejeu-w.XXXXXX"); trap 'cd /; rm -r -f --one-file-system -- "${W:?}"' EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; [ "$KO" = 0 ] || exit 1; done
