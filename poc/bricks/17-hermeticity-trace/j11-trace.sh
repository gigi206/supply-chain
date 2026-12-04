#!/usr/bin/env bash
# Brique 17, J11 (voie 1, « Essai signé ») : signature du prédicat runtime-trace v0.2 par la clé Transit « trace », puis
# révocation de soi du secret et suppression de la clé. Accord nommé « Lance J11 (Recommandé) », 2026-12-04T14:00:04Z, valeurs
# hostID, type et event acceptées telles quelles. Prédictions : resultats/j11-predictions.md (U1 à U15).
# Modèles (non modifiés) : o5-cosign.sh de la 09 (redirection, client hashivault, vérification hors réseau) et j10-cle.sh
# (racine, en_trace, clés, journal et contrôles K3 à K5). Écarts : $HOME masqué dans les journaux ; le sujet est passé par
# digest (--hash) et nommé j9-sujet.txt, cosign lancé depuis le dossier de travail où une copie du sujet porte ce nom (que
# cosign lise ou non le fichier, nom et digest sont les mêmes) ; garde de l'enveloppe commitée avant toute écriture par root.
#   temoin_garde  local, sans accord : la garde de supprimer refuse une enveloppe non suivie par git (U9)
#   signer        redirection ouverte le temps de l'étape : cosign public-key, attest-blob, vérification hors réseau, témoins,
#                 contrôle de l'énoncé, archivage de l'enveloppe et de l'énoncé décodé ; comptes d'audit avant et après
#   supprimer     après le commit de l'enveloppe : révocation de soi, lecture refusée, accesseur mort, deletion_allowed=true,
#                 suppression de la clé, relectures, revérification ; fichiers du secret effacés après K5
#   audit         comptes dans Loki (sélecteur du pod, fenêtre bornée au début de signer) contre les écarts du fichier d'audit
# Arrêt sans réessai au moindre écart : chaque étape s'arrête au premier KO qui précède une écriture.
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/17-hermeticity-trace/j11-trace.sh <étape>   (journal : resultats/j11-<étape>[-n].log)
# Les lignes de journal évitent les deux mots que le masquage remplace (le secret y est dit « secret trace »).
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
TOP=$(git -C "$here" rev-parse --show-toplevel)
R=$here/resultats
S8=$HOME/.cache/supply-chain-poc/08/secrets
S17=$HOME/.cache/supply-chain-poc/17/secrets
W=$HOME/.cache/supply-chain-poc/17/j11
WT=$HOME/.cache/supply-chain-poc/17/j11-temoin
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
GRAF=https://192.168.161.13:3001
COSIGN=$(cd "$TOP" && mise which cosign)
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
JL=$S17/openbao-trace.secret
JA=$S17/openbao-trace.accesseur
PEM=$R/trace-cle-publique.pem
PEM_AUTRE=$here/../09-openpgp-signing/resultats/lien-cle-publique.pem
PRED=$R/j9-predicat.json
SUJET=$R/j9-sujet.txt
BUNDLE=$R/j11-trace.bundle.json
ENONCE=$R/j11-enonce.json
NOM_SUJET=j9-sujet.txt
TYPE=https://in-toto.io/attestation/runtime-trace/v0.2
TYPE_AUTRE=https://in-toto.io/attestation/runtime-trace/v0.1
SPKI=5dc687f895a0861383ceb119edf6a25fd9aa0a0fe1575c183ad1a7f4edbb432d
PRED_SHA=d54f082b1228027f68432a0f78a738fc786a792744c20c67ca9b61fcf9236ff7
SUJET_SHA=3c1d9f283e15e2b8bcc9759adb34523f412e2d8ca78e9c173d4bb514d95e6549
NOM_TLS=openbao.openbao.svc.cluster.local
CINQ="chains ecdsa-p256 1 false
lien ecdsa-p256 1 false
scanner ecdsa-p256 1 false
tsa ecdsa-p256 1 false
vex ecdsa-p256 1 false"
PF=; PORT=; KOS=0

masquer() { sed -u -E "s#$HOME#~#g"' ; s/<[^>]*@[^>]*>/<adresse retirée>/g; s/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+/<adresse retirée>/g; /jeton|token/I c\[ligne masquée : motif jeton|token]'; }
ko() { echo "KO   $*"; KOS=$((KOS + 1)); }
spki() { openssl pkey -pubin -in "$1" -outform DER 2>/dev/null | sha256sum | cut -c1-64; }
racine() { # script sh sur l'entrée standard, exécuté dans openbao-0 avec le jeton root lu sur l'entrée standard (07a, 08, J10)
  { tr -d '\n' < "$S8/openbao-root.token"; echo; cat; } \
    | kubectl exec -i -n openbao openbao-0 -- sh -c 'read -r BAO_TOKEN && export BAO_TOKEN && exec sh -s'
}
en_trace() { # script sh sur l'entrée standard, exécuté dans openbao-0 avec le secret trace lu sur l'entrée standard (J10)
  { tr -d '\n' < "$JL"; echo; cat; } | kubectl exec -i -n openbao openbao-0 -- sh -c '
read -r BAO_TOKEN && export BAO_TOKEN
refus() { l=$1; shift; if o=$("$@" 2>&1); then echo "ACCEPTE|$l"; else echo "REFUSE|$l|$(echo "$o" | grep -E "Code:|\* " | tr "\n\t" "  " | sed "s/  */ /g")"; fi; }
eval "$(cat)"'
}
politiques() { racine <<<'bao policy list -format=json' | jq -r '.[]' | sort; }
cles() { # une ligne par clé Transit : nom type dernière_version exportable, triée (J10)
  local l k
  l=$(racine <<<'bao list -format=json transit/keys') || { echo "ERREUR liste"; return 1; }
  for k in $(jq -r '.[]' <<<"$l"); do
    [[ $k =~ ^[a-z0-9-]+$ ]] || { echo "ERREUR nom de clé inattendu"; return 1; }
    racine <<<"bao read -format=json transit/keys/$k" | jq -r --arg k "$k" '.data | "\($k) \(.type) \(.latest_version) \(.exportable)"'
  done | sort
}
etat_bao() {
  local s
  s=$(racine <<<'bao status -format=json || true')
  echo "OpenBao : $(jq -r '"version \(.version), initialisé \(.initialized), scellé \(.sealed)"' <<<"$s")"
  [ "$(jq -r .sealed <<<"$s")" = false ] && [ "$(jq -r .initialized <<<"$s")" = true ]
}
audit_fichier() { # trois comptes du fichier d'audit du pod : transit/keys/trace transit/sign/trace trace-signature ; « illisible » sinon
  local m n out=
  for m in transit/keys/trace transit/sign/trace trace-signature; do
    n=$(kubectl exec -n openbao openbao-0 -- grep -c -F "$m" /openbao/data/audit.log 2>/dev/null) || true
    [[ $n =~ ^[0-9]+$ ]] || n=illisible
    out="$out $n"
  done
  echo "${out# }"
}
ouvrir() { # redirection 127.0.0.1:<port libre> → openbao-0:8200 ; PORT et PF (o5-cosign.sh)
  local _
  kubectl port-forward -n openbao pod/openbao-0 --address 127.0.0.1 :8200 > "$W/redirection.log" 2>&1 &
  PF=$!
  for _ in $(seq 1 75); do
    PORT=$(sed -n 's/^Forwarding from 127\.0\.0\.1:\([0-9][0-9]*\) -> 8200$/\1/p' "$W/redirection.log" | head -1)
    [ -n "$PORT" ] && break
    kill -0 "$PF" 2>/dev/null || break
    sleep 0.2
  done
  [ -n "$PORT" ] && echo "OK   redirection ouverte : 127.0.0.1:$PORT → openbao-0:8200 (processus $PF)" \
    || { ko "redirection non ouverte : $(head -1 "$W/redirection.log" | cut -c1-160)"; kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null; PF=; return 1; }
}
fermer() {
  [ -n "$PF" ] || return 0
  kill "$PF" 2>/dev/null; wait "$PF" 2>/dev/null
  if kill -0 "$PF" 2>/dev/null; then ko "redirection : processus $PF toujours vivant"
  elif (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then ko "redirection fermée mais 127.0.0.1:$PORT répond encore"
  else echo "OK   redirection fermée : processus $PF arrêté, 127.0.0.1:$PORT n'écoute plus"; fi
  PF=
}
avec_bao() { # commande… : environnement du client hashivault ; VAULT_TOKEN lu et exporté dans le sous-shell, jamais en argument
  ( VAULT_TOKEN=$(cat "$JL"); export VAULT_TOKEN
    export VAULT_ADDR="https://127.0.0.1:$PORT" VAULT_CACERT="$CA" VAULT_TLS_SERVER_NAME="$NOM_TLS"
    cd "$W" && exec "$@" < /dev/null )
}
verifier() { # bundle clé type fichier : vérification hors réseau (o5-cosign.sh) ; sortie de cosign
  unshare --map-auto --map-root-user -n env -i PATH=/usr/bin:/bin HOME="$W" LC_ALL=C "$COSIGN" verify-blob-attestation --bundle "$1" \
    --new-bundle-format --key "$2" --insecure-ignore-tlog --type "$3" "$4" 2>&1
}
temoin_refuse() { # libellé bundle clé type fichier : le témoin doit être refusé
  local v s
  v=$(verifier "$2" "$3" "$4" "$5"); s=$?
  if [ "$s" != 0 ] && ! grep -q '^Verified OK' <<<"$v"; then echo "OK   témoin $1 : refusé (code $s ; $(grep -m1 '^Error' <<<"$v" | cut -c1-140))"
  else ko "témoin $1 : accepté (code $s)"; fi
}
garde_enveloppe() { # bundle énoncé sha256_attendu : suivis par git, égaux au commit, sha256 du bundle égal à celui du journal de signer
  local b=$1 e=$2 s=$3 f
  for f in "$b" "$e"; do
    git -C "$TOP" ls-files --error-unmatch "$f" > /dev/null 2>&1 || { ko "garde : ${f#"$TOP"/} non suivi par git"; return 1; }
    git -C "$TOP" diff --quiet HEAD -- "$f" || { ko "garde : ${f#"$TOP"/} diffère du commit"; return 1; }
  done
  [[ $s =~ ^[0-9a-f]{64}$ ]] || { ko "garde : sha256 de l'enveloppe absent du journal de signer"; return 1; }
  [ "$(sha256sum < "$b" | cut -c1-64)" = "$s" ] || { ko "garde : sha256 de l'enveloppe différent de celui du journal de signer"; return 1; }
  echo "OK   garde : enveloppe et énoncé suivis par git, égaux à HEAD ($(git -C "$TOP" log -1 --format=%h -- "$b")), sha256 de l'enveloppe = journal de signer"
}
sha_signer() { sed -n 's/^OK   enveloppe archivée : .* sha256 \([0-9a-f]\{64\}\)$/\1/p' "$R"/j11-signer*.log 2>/dev/null | tail -1; }

etape_temoin_garde() {
  set +e
  local k0=$KOS b=$R/j11-temoin-garde.bundle.json n=$R/j11-temoin-garde.enonce.json
  [ ! -e "$WT" ] && [ ! -e "$b" ] && [ ! -e "$n" ] || { ko "dossier ou fichiers du témoin déjà présents"; return 1; }
  mkdir -p "$WT"
  # fichiers non suivis DANS le dépôt (resultats/), effacés aussitôt : la garde doit les refuser
  printf '{"temoin":"enveloppe non suivie"}\n' > "$b"; cp "$b" "$n"
  garde_enveloppe "$b" "$n" "$(sha256sum < "$b" | cut -c1-64)" > "$WT/sortie" 2>&1
  if [ "$KOS" -gt "$k0" ] && grep -q '^KO   garde : .* non suivi par git' "$WT/sortie"; then
    echo "OK   U9 témoin : la garde refuse une enveloppe non suivie ($(grep -m1 '^KO' "$WT/sortie" | cut -c6-120))"; KOS=$k0
  else KOS=$k0; ko "U9 témoin : la garde accepte une enveloppe non suivie, ou refuse pour une autre raison"; fi
  find "$b" "$n" -maxdepth 0 -type f -delete
  find "$WT" -type f -delete && find "$WT" -type d -empty -delete
  echo "fichiers et dossier du témoin effacés : $([ -e "$WT" ] || [ -e "$b" ] || [ -e "$n" ] && echo non || echo oui)"
  [ "$KOS" = 0 ]
}

etape_signer() {
  set +e
  trap fermer EXIT
  local ttl a0 a1 s v o x0 y0 z0
  echo "### gardes"
  [ -s "$JL" ] && [ -s "$JA" ] && echo "OK   secret trace et accesseur présents dans 17/secrets (non lus par la session)" || { ko "secret trace ou accesseur absent"; return 1; }
  etat_bao && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  ttl=$( { echo "bao token lookup -format=json -accessor $(cat "$JA")"; } | racine | jq -r '.data.ttl')
  [[ $ttl =~ ^[0-9]+$ ]] && [ "$ttl" -ge 3600 ] && [ "$ttl" -le 259200 ] \
    && echo "OK   durée restante du secret trace : $ttl s (fin au plus tard $(date -u -d "@$(( $(date +%s) + ttl ))" +%FT%TZ))" \
    || { ko "durée restante du secret trace : ${ttl:-illisible} (attendu : 3600 à 259200 s)"; return 1; }
  [ "$(spki "$PEM")" = "$SPKI" ] && echo "OK   clé publique archivée : SPKI $SPKI" || { ko "clé publique archivée : SPKI $(spki "$PEM")"; return 1; }
  [ "$(sha256sum < "$PRED" | cut -c1-64)" = "$PRED_SHA" ] && echo "OK   prédicat ${PRED#"$here"/} : sha256 $PRED_SHA" || { ko "prédicat : sha256 différent"; return 1; }
  [ "$(sha256sum < "$SUJET" | cut -c1-64)" = "$SUJET_SHA" ] && echo "OK   sujet ${SUJET#"$here"/} : sha256 $SUJET_SHA" || { ko "sujet : sha256 différent"; return 1; }
  [ ! -e "$BUNDLE" ] && [ ! -e "$ENONCE" ] && echo "OK   enveloppe et énoncé absents de resultats/ (rien n'est écrasé)" || { ko "enveloppe ou énoncé déjà présent"; return 1; }
  [ -f "$PEM_AUTRE" ] && [ -f "$CA" ] || { ko "clé publique lien de la 09 ou CA du PoC absente"; return 1; }
  [ ! -e "$W" ] || { ko "$W existe déjà : rien n'est réutilisé"; return 1; }
  mkdir -p "$W"
  cp "$SUJET" "$W/$NOM_SUJET"
  echo "     cosign $("$COSIGN" version 2>&1 | sed -n 's/^GitVersion: *//p') ; kubectl $(kubectl version --client 2>/dev/null | sed -n 's/^Client Version: *//p')"
  a0=$(audit_fichier)
  echo "audit avant (fichier du pod ; transit/keys/trace transit/sign/trace trace-signature) : $a0"
  [ "$a0" = "16 2 33" ] && echo "OK   U1 : comptes de J10" || echo "ÉCART U1 : $a0 (prédiction : 16 2 33)"
  echo "### signature"
  ouvrir || return 1
  avec_bao "$COSIGN" public-key --key hashivault://trace > "$W/cle.pem" 2> "$W/cle.err"; s=$?
  [ "$s" = 0 ] && [ "$(spki "$W/cle.pem")" = "$SPKI" ] && echo "OK   U2 : cosign public-key --key hashivault://trace : code 0, SPKI $SPKI" \
    || { ko "U2 : cosign public-key : code $s, SPKI $(spki "$W/cle.pem") ; $(grep -m1 -E 'Error|error' "$W/cle.err" | cut -c1-160)"; fermer; return 1; }
  avec_bao "$COSIGN" attest-blob --key hashivault://trace --type "$TYPE" --predicate "$PRED" --bundle "$W/trace.bundle" \
    --hash "$SUJET_SHA" --new-bundle-format --use-signing-config=false --tlog-upload=false --yes "$NOM_SUJET" > "$W/signer.out" 2>&1; s=$?
  fermer
  [ "$s" = 0 ] && [ -s "$W/trace.bundle" ] && echo "OK   U3 : cosign attest-blob --key hashivault://trace --hash … $NOM_SUJET : code 0" \
    || { ko "U3 : attest-blob : code $s, $(grep -m1 -E 'Error|error' "$W/signer.out" | cut -c1-200)"; return 1; }
  echo "### enveloppe et énoncé"
  o=$(python3 -I - "$W/trace.bundle" "$W/enonce.json" "$PRED" "$NOM_SUJET" "$SUJET_SHA" "$TYPE" 2>&1 <<'PY'
import base64, json, sys
b_f, e_f, p_f, nom, sha, typ = sys.argv[1:]
b = json.load(open(b_f, encoding="utf-8"))
env = b.get("dsseEnvelope", {})
vm = b.get("verificationMaterial", {})
raw = base64.b64decode(env.get("payload", ""))
open(e_f, "wb").write(raw)
st = json.loads(raw)
pred = json.load(open(p_f, encoding="utf-8"))
def l(ok, txt): print(("OK   " if ok else "KO   ") + txt)
print(f"     enveloppe : mediaType {b.get('mediaType')} ; verificationMaterial : {', '.join(sorted(vm))} ; tlogEntries : {len(vm.get('tlogEntries', []))} ; payloadType {env.get('payloadType')} ; signatures : {len(env.get('signatures', []))}")
l(b.get("mediaType") == "application/vnd.dev.sigstore.bundle.v0.3+json" and sorted(vm) == ["publicKey"] and env.get("payloadType") == "application/vnd.in-toto+json" and len(env.get("signatures", [])) == 1,
  "U3 : bundle v0.3, matériel publicKey seul, DSSE in-toto, une signature")
print(f"     énoncé : _type {st.get('_type')} ; predicateType {st.get('predicateType')} ; sujet {json.dumps(st.get('subject'), ensure_ascii=False)} ; {len(raw)} octets")
l(st.get("_type") == "https://in-toto.io/Statement/v0.1", "U5 : _type Statement/v0.1")
l(st.get("predicateType") == typ, "U5 : predicateType runtime-trace v0.2")
l(st.get("subject") == [{"name": nom, "digest": {"sha256": sha}}], f"U5 : un seul sujet, {nom}, sha256 {sha[:8]}…")
p = st.get("predicate")
l(p == pred, "U5 : prédicat égal en JSON à j9-predicat.json")
fichier = open(p_f, "rb").read().rstrip(b"\n")
print("     octets du fichier du prédicat présents tels quels dans la charge : " + ("oui" if raw.find(fichier) >= 0 else "non"))
p = p or {}
mp = p.get("monitoredProcess", {})
champs = [p.get("monitor", {}).get("type"), mp.get("hostID"), mp.get("type"), mp.get("event"), p.get("monitorLog")]
l(all(champs), "U5 : sept champs requis présents (monitor, monitor.type, monitoredProcess, hostID, type, event, monitorLog)")
print("     monitoredProcess : " + json.dumps(mp, ensure_ascii=False, sort_keys=True))
PY
); s=$?
  echo "$o"
  [ "$s" = 0 ] || ko "contrôle de l'énoncé : code $s"
  KOS=$((KOS + $(grep -c '^KO' <<<"$o")))
  v=$(verifier "$W/trace.bundle" "$PEM" "$TYPE" "$SUJET"); s=$?
  [ "$s" = 0 ] && grep -q '^Verified OK' <<<"$v" && echo "OK   U4 : vérification hors réseau avec la clé publique commitée, sur ${SUJET#"$here"/} : Verified OK" \
    || ko "U4 : vérification : code $s ; $(tail -1 <<<"$v" | cut -c1-200)"
  echo "### témoins (U6), sans signature de plus"
  temoin_refuse "autre clé (lien de la 09)" "$W/trace.bundle" "$PEM_AUTRE" "$TYPE" "$SUJET"
  python3 -I - "$W/trace.bundle" "$W/altere.bundle" <<'PY'
import base64, json, sys
b = json.load(open(sys.argv[1], encoding="utf-8"))
raw = base64.b64decode(b["dsseEnvelope"]["payload"])
i = raw.index(b"kata-essai")
raw = raw[:i] + b"kata-essaj" + raw[i + 10:]
b["dsseEnvelope"]["payload"] = base64.b64encode(raw).decode()
json.dump(b, open(sys.argv[2], "w", encoding="utf-8"))
print("     copie altérée : un octet du prédicat changé (kata-essai → kata-essaj)")
PY
  temoin_refuse "prédicat altéré" "$W/altere.bundle" "$PEM" "$TYPE" "$SUJET"
  printf '%s' "autre" > "$W/autre.txt"
  temoin_refuse "autre entrée" "$W/trace.bundle" "$PEM" "$TYPE" "$W/autre.txt"
  temoin_refuse "autre type (runtime-trace v0.1)" "$W/trace.bundle" "$PEM" "$TYPE_AUTRE" "$SUJET"
  echo "### chemins personnels et secret"
  for f in "$W/trace.bundle" "$W/enonce.json"; do
    grep -q -F "$HOME" "$f" && ko "${f##*/} contient le chemin personnel" || echo "OK   ${f##*/} sans chemin personnel"
    [ "$(tr -d '\n' < "$JL" | grep -c -F -f - "$f" || true)" = 0 ] && echo "OK   ${f##*/} sans la valeur du secret trace" || ko "${f##*/} contient la valeur du secret trace"
  done
  if [ "$KOS" = 0 ]; then
    cp "$W/trace.bundle" "$BUNDLE" && cp "$W/enonce.json" "$ENONCE"
    echo "OK   enveloppe archivée : ${BUNDLE#"$here"/} et ${ENONCE#"$here"/} ; sha256 $(sha256sum < "$BUNDLE" | cut -c1-64)"
  else ko "enveloppe non archivée : $KOS écart(s) avant l'archivage"; fi
  a1=$(audit_fichier)
  echo "audit après (fichier du pod) : $a1"
  read -r x0 y0 z0 <<<"$a0"; set -- $a1
  if [[ "$1$2$3$x0$y0$z0" =~ ^[0-9]+$ ]]; then
    echo "     écarts pendant signer : transit/keys/trace +$(( $1 - x0 )), transit/sign/trace +$(( $2 - y0 )), trace-signature +$(( $3 - z0 ))"
    [ $(( $2 - y0 )) -ge 2 ] && [ $(( $2 - y0 )) -le 4 ] && [ $(( $1 - x0 )) -ge 2 ] && [ $(( $1 - x0 )) -le 8 ] && [ $(( $3 - z0 )) -ge $(( $1 - x0 + $2 - y0 )) ] \
      && echo "OK   U7 : écarts dans les bornes" || echo "ÉCART U7 : écarts hors des bornes prédites"
  else echo "ÉCART U7 : comptes illisibles"; fi
  echo "à effacer après le passage supprimer (chemin littéral) : $W"
  [ "$KOS" = 0 ]
}

etape_supprimer() {
  set +e
  local a0 a1 kavant kapres pavant papres s r o v x0 y0 z0
  echo "### gardes"
  garde_enveloppe "$BUNDLE" "$ENONCE" "$(sha_signer)" || return 1
  [ -s "$JL" ] && [ -s "$JA" ] && echo "OK   secret trace et accesseur présents (non lus par la session)" || { ko "secret trace ou accesseur absent"; return 1; }
  [ -d "$W" ] || { ko "$W absent (étape signer)"; return 1; }
  etat_bao && echo "OK   OpenBao initialisé et descellé" || { ko "OpenBao scellé, non initialisé ou illisible"; return 1; }
  a0=$(audit_fichier); echo "audit avant (fichier du pod ; transit/keys/trace transit/sign/trace trace-signature) : $a0"
  kavant=$(cles) || { ko "liste des clés Transit illisible (avant)"; return 1; }
  echo "clés Transit avant : $(paste -sd';' <<<"$kavant")"
  [ "$kavant" = "$(printf '%s\n%s\n' "$CINQ" "trace ecdsa-p256 1 false" | sort)" ] && echo "OK   six clés, dont trace" || { ko "clés Transit différentes de l'état de J10"; return 1; }
  pavant=$(politiques); echo "politiques avant : $(paste -sd' ' <<<"$pavant")"
  echo "### révocation de soi du secret trace (U10)"
  r=$(en_trace <<'EOF'
if o=$(bao token revoke -self 2>&1); then echo "REVOQUE|oui"; else echo "REVOQUE|non|$(echo "$o" | grep -E "Code:|\* " | tr "\n\t" "  ")"; fi
EOF
)
  sed 's/^/     | /' <<<"$r"
  grep -qx 'REVOQUE|oui' <<<"$r" && echo "OK   U10 : révocation de soi : code 0" \
    || { ko "U10 : révocation de soi refusée ou illisible : arrêt avant toute écriture par root ; le secret expire seul"; return 1; }
  r=$(en_trace <<<'refus "lecture de transit/keys/trace après révocation" bao read transit/keys/trace')
  sed 's/^/     | /' <<<"$r"
  grep -q '^REFUSE|lecture de transit/keys/trace après révocation' <<<"$r" && echo "OK   U10 : lecture avec le secret révoqué refusée" \
    || { ko "U10 : lecture avec le secret révoqué non refusée : arrêt"; return 1; }
  o=$( { echo "bao token lookup -format=json -accessor $(cat "$JA") 2>&1; echo \"code \$?\""; } | racine 2>&1)
  if grep -q '^code 0$' <<<"$o"; then ko "U10 : accesseur encore valide après la révocation : arrêt"; return 1; fi
  echo "OK   U10 : recherche de l'accesseur par root refusée ($(grep -E -m1 'Code:|\* ' <<<"$o" | tr -s ' \t' ' ' | cut -c1-120))"
  echo "### suppression de la clé trace (U11), par root"
  o=$(racine <<<'bao write transit/keys/trace/config deletion_allowed=true' 2>&1); s=$?
  sed 's/^/     | /' <<<"$o" | head -3
  [ "$s" = 0 ] && echo "OK   deletion_allowed=true : code 0" || { ko "deletion_allowed=true : code $s : arrêt"; return 1; }
  v=$(racine <<<'bao read -format=json transit/keys/trace' | jq -r '.data.deletion_allowed')
  [ "$v" = true ] && echo "OK   relecture : deletion_allowed true" || { ko "relecture : deletion_allowed $v : arrêt"; return 1; }
  o=$(racine <<<'bao delete transit/keys/trace' 2>&1); s=$?
  sed 's/^/     | /' <<<"$o" | head -3
  [ "$s" = 0 ] && echo "OK   bao delete transit/keys/trace : code 0" || { ko "suppression : code $s : arrêt, la clé reste"; return 1; }
  o=$( { echo 'bao read -format=json transit/keys/trace > /dev/null 2>&1; echo "code $?"'; } | racine 2>&1)
  grep -q '^code 0$' <<<"$o" && ko "relecture : transit/keys/trace encore lisible" || echo "OK   relecture : transit/keys/trace absente ($o)"
  kapres=$(cles) || { ko "liste des clés Transit illisible (après)"; return 1; }
  echo "clés Transit après : $(paste -sd';' <<<"$kapres")"
  [ "$kapres" = "$CINQ" ] && echo "OK   U11 : cinq clés, chains, lien, scanner, tsa, vex, inchangées depuis J10 (type, version, exportable)" \
    || ko "U11 : clés Transit différentes des cinq de J10"
  papres=$(politiques)
  [ "$papres" = "$pavant" ] && grep -qx trace-signature <<<"$papres" && echo "OK   U11 : politiques inchangées, trace-signature comprise" || ko "U11 : politiques changées"
  echo "### revérification de l'enveloppe commitée (U12)"
  v=$(verifier "$BUNDLE" "$PEM" "$TYPE" "$SUJET"); s=$?
  [ "$s" = 0 ] && grep -q '^Verified OK' <<<"$v" && echo "OK   U12 : enveloppe commitée vérifiée hors réseau après la suppression : Verified OK" \
    || ko "U12 : vérification : code $s ; $(tail -1 <<<"$v" | cut -c1-200)"
  a1=$(audit_fichier); echo "audit après (fichier du pod) : $a1"
  read -r x0 y0 z0 <<<"$a0"; set -- $a1
  if [[ "$1$2$3$x0$y0$z0" =~ ^[0-9]+$ ]]; then
    echo "     écarts pendant supprimer : transit/keys/trace +$(( $1 - x0 )), transit/sign/trace +$(( $2 - y0 )), trace-signature +$(( $3 - z0 ))"
    [ $(( $1 - x0 )) -ge 4 ] && [ $(( $2 - y0 )) = 0 ] && [ $(( $3 - z0 )) -ge 2 ] && echo "OK   U13 : écarts dans les bornes" || echo "ÉCART U13 : écarts hors des bornes prédites"
  else echo "ÉCART U13 : comptes illisibles"; fi
  echo "REVOCATION_FAITE"
  [ "$KOS" = 0 ]
}

loki() { # requête LogQL de compte, par Grafana (compte auditeur), comme j10-cle.sh ; « illisible » sinon. Corps jamais affichés.
  local t=$(date -u +%s)000 body
  body=$(jq -nc --arg q "$1" --arg t "$t" '{from:$t,to:$t,queries:[{refId:"A",datasource:{uid:"loki"},expr:$q,queryType:"instant",maxLines:1}]}')
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -sS -K - --max-time 30 --cacert "$O8/pki/ca-poc.crt" -H 'Content-Type: application/json' -X POST "$GRAF/api/ds/query" -d "$body" 2>/dev/null \
    | jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' 2>/dev/null || echo "illisible"
}

etape_audit() { # U14 : comptes seulement ; aucune écriture
  set +e
  local j debut a0 a1 fen n m i x0 y0 z0 d0
  j=$(grep -l '^OK   enveloppe archivée' "$R"/j11-signer*.log 2>/dev/null | tail -1)
  [ -n "$j" ] || { ko "journal de signer avec l'enveloppe archivée introuvable"; return 1; }
  debut=$(sed -n '1s/^étape signer commencée : \([0-9T:-]*Z\).*/\1/p' "$j")
  a0=$(sed -n 's/^audit avant (fichier du pod ; [^)]*) : //p' "$j" | head -1)
  [[ $debut =~ Z$ ]] && [ -n "$a0" ] || { ko "début ou comptes d'avant illisibles dans ${j#"$here"/}"; return 1; }
  a1=$(audit_fichier)
  echo "début de signer : $debut (${j#"$here"/}) ; fichier d'audit avant signer : $a0 ; maintenant : $a1"
  echo "### Loki, par Grafana (30 s d'attente pour l'ingestion), sélecteur du pod"
  sleep 30
  fen=$(( $(date -u +%s) - $(date -u -d "$debut" +%s) + 30 ))
  n=$(loki "sum(count_over_time({espace=\"openbao\", pod=\"openbao-0\"}[${fen}s]))")
  echo "     témoin : lignes du pod openbao-0 sur ${fen} s : $n"
  [[ $n =~ ^[0-9]+$ ]] && [ "$n" -ge 1 ] && echo "OK   U14 : témoin positif" || echo "ÉCART U14 : témoin $n"
  read -r x0 y0 z0 <<<"$a0"; set -- $a1
  [[ "$1$2$3$x0$y0$z0" =~ ^[0-9]+$ ]] || { ko "comptes du fichier illisibles"; return 1; }
  i=0
  for m in transit/keys/trace transit/sign/trace trace-signature; do
    i=$((i + 1))
    n=$(loki "sum(count_over_time({espace=\"openbao\", pod=\"openbao-0\"} |= \"$m\" [${fen}s]))")
    case $i in 1) d0=$(( $1 - x0 )) ;; 2) d0=$(( $2 - y0 )) ;; 3) d0=$(( $3 - z0 )) ;; esac
    echo "     $m : Loki $n ; écart du fichier depuis le début de signer : $d0"
    [ "$n" = "$d0" ] && echo "OK   U14 : $m, Loki égal au fichier" || echo "ÉCART U14 : $m, Loki $n, fichier $d0"
  done
  [ "$KOS" = 0 ]
}

e=${1:-}
case "$e" in
  temoin_garde|signer|supprimer|audit)
    mkdir -p "$R"
    printf '%s\t%s\t%s\n' "17 J11 $e" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "" >> "$R/chrono.tsv"
    L=$R/j11-$e.log; k=2
    if [ "$e" != temoin_garde ]; then
      [ -n "${ACCORD:-}" ] || { echo "accord nommé absent (ACCORD='…')" >&2; exit 1; }
    fi
    while [ -e "$L" ]; do L=$R/j11-$e-$k.log; k=$((k + 1)); done
    set +e
    # Journal écrit d'abord sans affichage (0600), contrôlé par K3, K4 et K5, puis seulement affiché.
    (umask 077 && : > "$L")
    { echo "étape $e commencée : $(date -u '+%Y-%m-%dT%H:%M:%SZ') ; $(git -C "$here" rev-parse --short=8 HEAD) ; j11-trace.sh $(sha256sum < "$here/j11-trace.sh" | cut -c1-16)…${ACCORD:+ ; accord du propriétaire, recopié : « $ACCORD »}"
      "etape_$e"; r=$?; echo "étape $e finie : $(date -u '+%Y-%m-%dT%H:%M:%SZ')"; exit $r; } 2>&1 | masquer >> "$L"; rc=${PIPESTATUS[0]}
    vider() { : > "$L"; echo "$1" > "$L"; chmod 644 "$L"; cat "$L"; exit 1; }
    n=$(grep -c -E -e '-----BEGIN (PGP|[A-Z ]*PRIVATE)' "$L" || true)
    [ "$n" = 0 ] || vider "KO   K3 : $n ligne(s) de bloc privé dans le journal : journal vidé"
    echo "OK   K3 : aucune ligne de bloc privé dans le journal" >> "$L"
    n=$(tr -d '\n' < "$S8/openbao-root.token" | grep -c -F -f - "$L" || true)
    [ "$n" = 0 ] || vider "KO   K4 : valeur du jeton root dans le journal : journal vidé"
    echo "OK   K4 : valeur du jeton root absente du journal" >> "$L"
    n=$(grep -c -F "$HOME" "$L" || true)
    [ "$n" = 0 ] && echo "OK   K6 : chemin personnel absent du journal" >> "$L" || echo "KO   K6 : chemin personnel dans le journal ($n ligne(s))" >> "$L"
    if [ -s "$JL" ]; then
      n=$(tr -d '\n' < "$JL" | grep -c -F -f - "$L" || true)
      m=0
      for f in "$W" "$BUNDLE" "$ENONCE"; do
        [ -e "$f" ] && m=$(( m + $(tr -d '\n' < "$JL" | grep -r -l -F -f - "$f" 2>/dev/null | grep -c . || true) ))
      done
      [ "$n" = 0 ] && [ "$m" = 0 ] || vider "KO   K5 : valeur du secret trace dans le journal, le dossier de travail ou l'enveloppe : journal vidé"
      echo "OK   K5 : valeur du secret trace absente du journal, du dossier de travail, de l'enveloppe et de l'énoncé" >> "$L"
      if [ "$e" = supprimer ] && grep -qx 'REVOCATION_FAITE' "$L"; then
        find "$JL" "$JA" -maxdepth 0 -type f -delete
        [ ! -e "$JL" ] && [ ! -e "$JA" ] && echo "OK   U15 : fichiers du secret trace (révoqué) effacés de 17/secrets" >> "$L" || echo "KO   U15 : fichiers du secret trace encore présents" >> "$L"
      fi
    fi
    k=$(grep -c '^KO' "$L" || true)
    [ "$k" = 0 ] || { echo "bilan : $k ligne(s) KO" >> "$L"; rc=1; }
    chmod 644 "$L"; cat "$L"
    printf '%s\t%s\t%s\n' "17 J11 $e fait" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "code $rc" >> "$R/chrono.tsv"
    exit "$rc" ;;
  *) echo "usage : $0 temoin_garde | signer | supprimer | audit" >&2; exit 64 ;;
esac
