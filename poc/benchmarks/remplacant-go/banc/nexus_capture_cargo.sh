#!/usr/bin/env bash
# Recapture du vrai Nexus pour cargo par le vrai cargo (cadrage-cargo-binaire.md, prédictions RC-A, RC-B et MN5 écrites avant ce
# script). Le vrai cargo lit l'index sous le préfixe du mandataire, que les captures validées n'ont pas : deux captures neuves,
# dans des dossiers et des manifestes à part (les captures validées ne bougent pas) :
#   RC-A : lecture anonyme ouverte, requireAuthentication faux, konflux-build-cli (façade, sans identifiants) sur fd ;
#   RC-B : lecture anonyme coupée, requireAuthentication vrai, façade avec les identifiants CANARIS sur fd ;
#   MN5  : lecture anonyme ouverte, requireAuthentication faux, identifiants posés, sans capture.
# Réseau ouvert (le Nexus joint index.crates.io). À la fin : conteneur, volume et mot de passe effacés.
# Usage : bash nexus_capture_cargo.sh <dossier contenant l'exécutable hermeto (lien vers closure)> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
N=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus
CA=$N/captures-cargo-anonyme; CB=$N/captures-cargo-auth
IMAGE=docker.io/sonatype/nexus3@sha256:2f5fe227cc673b2ac3ec8ac2ebe4c4e3dfa4717ac837396be4469917e5254849
for x in "$CA" "$CB"; do [ -e "$x" ] && { echo "ARRÊT : $x existe déjà"; exit 1; }; done
if podman container exists closure-nexus || podman volume exists closure-nexus-data || [ -e "$N/admin.secret" ]; then
  echo "ARRÊT : un Nexus de banc existe déjà (conteneur, volume ou $N/admin.secret)"; exit 1
fi
mkdir -p "$W"
. "$BANC/mandataire_commun.sh"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd
umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/juste"; umask 022
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$(readlink -f "$H/hermeto")" | cut -c1-16) ; $("$CARGO_FERMETURE/cargo" --version)"
podman run -d --name closure-nexus -p 127.0.0.1:18081:8081 -v closure-nexus-data:/nexus-data "$IMAGE" > /dev/null || exit 1
mkdir -p "$N" && chmod 700 "$N"
python3 -I "$BANC/nexus_banc.py" http://127.0.0.1:18081 closure-nexus "$N/admin.secret" > "$W/nexus-banc.log" 2>&1 || { echo "ARRÊT : nexus_banc.py"; exit 1; }
echo "Nexus : $(podman container inspect -f '{{.ImageName}}' closure-nexus | cut -c1-90)"
classes() {
  [ -s "$1" ] || { echo "aucune demande"; return; }
  grep 'cargo-proxy' "$1" | awk '{c = ($2 ~ /config\.json$/) ? "config.json" : (($2 ~ /\/crates\//) ? "crates" : "index"); print c "/" $1 "/" ($3 == "" ? "-" : $3)}' | sort | uniq -c | tr '\n' ' ' | tr -s ' '
}
facade() {  # $1 dossier, puis les variables
  local d=$1; shift; mkdir -p "$d/maison"; source_de cargo "$d/source"
  env -i HOME="$d/maison" PATH="$CARGO_FERMETURE:/usr/bin:/bin" SSL_CERT_FILE="$W/tls/ac.pem" SOURCE_DATE_EPOCH=1764547200 "$@" \
    "$W/bin/hermeto" fetch-deps '{"type": "cargo"}' --source "$d/source" --output "$d/output" > "$d/log" 2>&1
}

python3 -I "$BANC/nexus_cargo.py" http://127.0.0.1:18081 "$N/admin.secret" anonyme faux | tail -1
mandataire "$CA" relais "$W/rc-a.journal" --nexus http://127.0.0.1:18081 --capture
d=$W/rc-a; mkdir -p "$d"; source_de cargo "$d/source"; kbc "$d" "$(entree_de cargo)" cyclonedx "$W/plateforme.ini" true ac; r=$?; arreter
echo "RC-A (anonyme, kbc) : code $r ; $(classes "$W/rc-a.journal") ; $(proxy_ligne "$d/kbc.log")"
mandataire "$W/sans-capture" relais "$W/mn5.journal" --nexus http://127.0.0.1:18081 --note-auth "$W/juste"
facade "$W/mn5" HERMETO_CARGO__PROXY_URL="$M/cargo-proxy/" HERMETO_CARGO__PROXY_LOGIN="$LOGIN" HERMETO_CARGO__PROXY_PASSWORD="$MDP"; r=$?; arreter
echo "MN5 (anonyme, requireAuthentication faux, identifiants posés) : code $r ; $(classes "$W/mn5.journal") ; journal : $(grep -c 'cargo sends no credentials' "$W/mn5/log") ligne(s) « cargo sends no credentials »"
python3 -I "$BANC/nexus_cargo.py" http://127.0.0.1:18081 "$N/admin.secret" ferme vrai | tail -1
mandataire "$CB" relais "$W/rc-b.journal" --nexus http://127.0.0.1:18081 --capture --note-auth "$W/juste"
facade "$W/rc-b" HERMETO_CARGO__PROXY_URL="$M/cargo-proxy/" HERMETO_CARGO__PROXY_LOGIN="$LOGIN" HERMETO_CARGO__PROXY_PASSWORD="$MDP"; r=$?; arreter
echo "RC-B (authentifié, façade) : code $r ; $(classes "$W/rc-b.journal") ; $(grep -m1 -E 'ERROR' "$W/rc-b/log" | cut -c1-200)"
podman rm -f closure-nexus > /dev/null; podman volume rm closure-nexus-data > /dev/null; rm -f "$N/admin.secret"
echo "Nexus retiré : conteneur $(podman container exists closure-nexus && echo présent || echo absent), volume $(podman volume exists closure-nexus-data && echo présent || echo absent)"
for x in anonyme:"$CA" auth:"$CB"; do
  nom=${x%%:*}; dir=${x#*:}
  if [ -d "$dir" ]; then (cd "$dir" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum) > "$BANC/nexus-captures-cargo-$nom.sha256"; fi
  echo "captures $nom : $(wc -l < "$BANC/nexus-captures-cargo-$nom.sha256" 2>/dev/null) fichiers, $(du -sh "$dir" 2>/dev/null | cut -f1)"
done
echo "canaris dans les captures : $(grep -rlF -e "$LOGIN" -e "$MDP" -e "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" "$CA" "$CB" 2>/dev/null | wc -l)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
