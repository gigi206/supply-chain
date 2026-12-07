#!/usr/bin/env bash
# Capture du vrai Nexus (décision du propriétaire « Vrai Nexus (Recommandé) », 04/12/2026 ; cadrage-mandataire-2.md), une fois,
# réseau ouvert. Nexus 3.94.0 lancé par son digest s'il ne tourne pas, configuré par nexus_banc.py (EULA acceptée, lecture
# anonyme, cinq dépôts sans authentification), derrière le frontal TLS du banc (mandataire_banc.py, mode relais) sur le port
# 18443, le même qu'au rejeu (le config.json de cargo porte l'hôte et le port du frontal).
#   Z4, Z1, Z2 : les sept projets par konflux-build-cli, mandataires posés (INI), frontal en relais AVEC capture : ce que
#                closure demande est gardé dans les captures (corps, code, Content-Type, Location) ; pnpm aussi en SPDX ;
#   Z3 : Hermeto 0.64.0 sur le même frontal, SANS capture, marques comparées à celles de closure (npm, pnpm CycloneDX et
#        SPDX, bundler, gomod, pip avec ses crates, cargo) ; yarn n'a pas d'oracle ;
#   manifeste des captures (chemin, sha256) écrit dans banc/nexus-captures.sha256, vérifié par konflux_mandataire.sh.
# Usage : bash nexus_capture.sh <dossier contenant l'exécutable hermeto> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
. "$BANC/mandataire_commun.sh"
N=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus
IMAGE=docker.io/sonatype/nexus3@sha256:2f5fe227cc673b2ac3ec8ac2ebe4c4e3dfa4717ac837396be4469917e5254849
if [ -e "$CAP" ]; then echo "ARRÊT : $CAP existe déjà (captures à refaire dans un dossier neuf)"; exit 1; fi
if [ "$(podman container inspect -f '{{.State.Running}}' closure-nexus 2>/dev/null)" != true ]; then
  # volume neuf : le mot de passe gardé d'un Nexus retiré ne vaut plus (constat du 07/12/2026, cadrage-yarn-registre.md, B4)
  if ! podman volume exists closure-nexus-data 2>/dev/null && [ -e "$N/admin.secret" ]; then
    echo "ARRÊT : $N/admin.secret existe sans le volume closure-nexus-data (mot de passe d'un Nexus retiré) : l'effacer d'abord"; exit 1
  fi
  podman run -d --name closure-nexus -p 127.0.0.1:18081:8081 -v closure-nexus-data:/nexus-data "$IMAGE" > /dev/null || exit 1
fi
echo "Nexus : $(podman container inspect -f '{{.ImageName}}' closure-nexus | cut -c1-90)"
mkdir -p "$N" && chmod 700 "$N"
python3 -I "$BANC/nexus_banc.py" http://127.0.0.1:18081 closure-nexus "$N/admin.secret" > "$W/nexus-banc.log" 2>&1
r=$?; tail -1 "$W/nexus-banc.log"; [ $r = 0 ] || { echo "ARRÊT : configuration de Nexus en échec (code $r, $W/nexus-banc.log)"; exit 1; }

# Z1, Z2, Z4 : closure par konflux-build-cli, capture
mkdir -p "$CAP"
for n in $PROJETS; do
  d=$W/$n; mkdir -p "$d"; source_de "$n" "$d/source"
  mandataire "$CAP" relais "$W/$n.journal" --nexus http://127.0.0.1:18081 --capture
  kbc "$d" "$(entree_de "$n")" cyclonedx "$W/plateforme.ini" true ac; r=$?; arreter
  echo "$n : code $r ; $(proxy_ligne "$d/kbc.log") ; requêtes : $(awk '{print $1}' "$W/$n.journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ')"
done
d=$W/pnpm-spdx; mkdir -p "$d"; source_de pnpm "$d/source"
mandataire "$CAP" relais "$W/pnpm-spdx.journal" --nexus http://127.0.0.1:18081 --capture
kbc "$d" "$(entree_de pnpm)" spdx "$W/plateforme.ini" true ac; echo "pnpm SPDX : code $?"; arreter

# Z3 : Hermeto 0.64.0 sur le même frontal, sans capture
for n in npm pnpm bundler gomod pip cargo; do
  T=$(echo "$n" | tr a-z A-Z); d=$W/$n-hermeto; mkdir -p "$d/maison"; source_de "$n" "$d/source"
  v="HERMETO_${T}__PROXY_URL=$M/$(depot_de "$n")/"; [ $n = pip ] && v="$v HERMETO_CARGO__PROXY_URL=$M/cargo-proxy/"
  mandataire "$W/hermeto-copie" relais "$d.journal" --nexus http://127.0.0.1:18081
  env -i HOME="$d/maison" PATH="$W/cales:/usr/bin:/bin" SSL_CERT_FILE="$W/tls/ac.pem" REQUESTS_CA_BUNDLE="$W/tls/ac.pem" $v \
    timeout 1800 "$HM" fetch-deps "$(entree_de $n)" --source "$d/source" --output "$d/output" > "$d.log" 2>&1
  r=$?; arreter
  echo -n "Z3 $n : Hermeto code $r ; "
  if [ $r = 0 ]; then python3 -I "$BANC/mandataire_compare.py" marques "$d/output/bom.json" "$W/$n/cachi2/output/bom.json"
  else grep -m1 '^Error' "$d.log" | cut -c1-160; fi
done
d=$W/pnpm-hermeto-spdx; mkdir -p "$d/maison"; source_de pnpm "$d/source"
mandataire "$W/hermeto-copie" relais "$d.journal" --nexus http://127.0.0.1:18081
env -i HOME="$d/maison" PATH=/usr/bin:/bin SSL_CERT_FILE="$W/tls/ac.pem" REQUESTS_CA_BUNDLE="$W/tls/ac.pem" HERMETO_PNPM__PROXY_URL="$M/npm-proxy/" \
  "$HM" fetch-deps '{"type": "pnpm"}' --source "$d/source" --output "$d/output" --sbom-output-type spdx > "$d.log" 2>&1; r=$?; arreter
echo -n "Z3 pnpm SPDX : Hermeto code $r ; "; python3 -I "$BANC/mandataire_compare.py" marques "$d/output/bom.json" "$W/pnpm-spdx/cachi2/output/bom.json"

# manifeste
(cd "$CAP" && find . -type f | LC_ALL=C sort | xargs -d '\n' sha256sum) > "$BANC/nexus-captures.sha256"
echo "captures : $(wc -l < "$BANC/nexus-captures.sha256") fichiers, $(du -sh "$CAP" | cut -f1)"
