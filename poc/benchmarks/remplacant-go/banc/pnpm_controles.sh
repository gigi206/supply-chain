#!/usr/bin/env bash
# Contrôles avant le rejeu 35 du chapitre pnpm (cadrage-pnpm-binaire.md, « Contrôles avant le rejeu 35 », prédictions écrites avant
# ce script) : CR-1 écho d'identifiants par la sortie de pnpm (mot de passe faux, captures du vrai Nexus, --exige-auth, sous
# unshare -rn) ; CR-2 témoin de l'« égal » de pnpm (deux closure fetch de pnpm-defu, réseau). Identifiants CANARIS du banc.
# Usage : bash pnpm_controles.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
PN=$HOME/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
if ! (cd "$CAP" && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then echo "ARRÊT : captures du Nexus changées"; exit 1; fi
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$B" | cut -c1-16)"
bash "$BANC/ac_banc.sh" "$W/tls"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
B64J=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0); B64F=$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)
umask 077; printf 'Basic %s' "$B64J" > "$W/exige"; umask 022

# CR-1
cp -r "$F/pnpm-ni/src" "$W/cr1-src"; mkdir -p "$W/cr1-maison"
{ printf '%q ' env -i "HOME=$W/cr1-maison" "PATH=$PN:/usr/bin:/bin" "SSL_CERT_FILE=$W/tls/ac.pem" \
    "HERMETO_PNPM__PROXY_URL=https://127.0.0.1:18443/repository/npm-proxy/" "HERMETO_PNPM__PROXY_LOGIN=$LOGIN" \
    "HERMETO_PNPM__PROXY_PASSWORD=$FAUX" "$B" fetch "$W/cr1-src" "$W/cr1-out" '[{"type": "pnpm"}]' --hermeto-proxies
  printf '> %q 2>&1\n' "$W/cr1.log"; } > "$W/cr1.sh"
unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py 18443 $CAP $W/cr1.journal $W/tls/srv.pem $W/tls/srv.key copie --exige-auth $W/exige > /dev/null 2>&1 &
  sleep 1; bash $W/cr1.sh; r=\$?; kill %1; exit \$r"; r=$?
fichiers=("$W/cr1.log" "$W/cr1-out/closure.json" "$W/cr1-out/bom.json" "$W/cr1-out/bom.spdx.json")
n=0; detail=""
for m in authoriz Authoriz AUTHORIZ _auth "Basic " "$LOGIN" "$MDP" "$FAUX" "$B64J" "$B64F" "${B64J:0:4}" "${B64F:0:4}"; do
  k=$(cat "${fichiers[@]}" 2>/dev/null | grep -cF -- "$m"); n=$((n + k)); [ "$k" != 0 ] && detail="$detail $m:$k"
done
echo "CR-1 : code $r ; demandes : $(awk '{print $1"/"($3==""?"-":$3)}' "$W/cr1.journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ') ; refus : $(grep -m1 -oE 'pnpm install failed.{0,140}' "$W/cr1.log" | sed "s#$HOME#~#g") ; occurrences (authoriz, _auth, Basic, canaris, 4 premiers caractères des base64) : $n${detail:+ ($detail)}"

# CR-2
for i in 1 2; do
  mkdir -p "$W/cr2-maison$i"
  env -i HOME="$W/cr2-maison$i" PATH="$PN:/usr/bin:/bin" "$B" fetch "$F/pnpm-defu/src" "$W/cr2-out$i" '[{"type": "pnpm"}]' > "$W/cr2-$i.log" 2>&1
  echo "CR-2 fetch $i : code $?"
done
echo "CR-2 : index.db $(cmp -s "$W/cr2-out1/deps/pnpm/store/v11/index.db" "$W/cr2-out2/deps/pnpm/store/v11/index.db" && echo IDENTIQUES || echo différents) ; arbres deps/ : $(python3 -I "$BANC/pnpm_egal.py" arbres "$W/cr2-out1/deps" "$W/cr2-out2/deps") ; closure.json : $(python3 -I "$BANC/pnpm_egal.py" closure "$W/cr2-out1/closure.json" "$W/cr2-out2/closure.json") ; closure.json octet pour octet : $(cmp -s "$W/cr2-out1/closure.json" "$W/cr2-out2/closure.json" && echo égaux || echo différents)"
cp -a "$W/cr2-out2" "$W/cr2-out3"; f=$(find "$W/cr2-out3/deps/pnpm/store/v11/files" -type f | sort | head -1); chmod u+w "$f"; printf 'x' >> "$f"
echo "CR-2 témoin (un octet ajouté à un fichier de v11/files) : arbres deps/ : $(python3 -I "$BANC/pnpm_egal.py" arbres "$W/cr2-out1/deps" "$W/cr2-out3/deps")"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
