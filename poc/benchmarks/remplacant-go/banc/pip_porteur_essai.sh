#!/usr/bin/env bash
# Porteur pip minimal des témoins du client de closure (cadrage-bundler-binaire.md, « Bancs : inventaire et porteur », PP-1) :
# une source à un seul sdist (mdurl 0.1.2), façade sans roues, sous unshare -rn, mandataire en copie sur les captures du vrai Nexus.
# Usage : bash pip_porteur_essai.sh <exécutable closure> <dossier de travail neuf>
set -u
X=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/h"; cp "$X" "$W/h/hermeto"; H=$W/h
. "$BANC/mandataire_commun.sh" > /dev/null 2>&1
if ! (cd "$CAP" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1); then echo "ARRÊT : captures changées"; exit 1; fi
d=$W/pp-1; mkdir -p "$d/source/install" "$d/maison"
R=$F/pip-sigstore/depot/install/requirements.txt
awk '/^mdurl==0.1.2 /{f=1} f && /^    # via/{exit} f' "$R" > "$d/source/install/requirements.txt"
(cd "$d/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
  git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/porteur.git)
echo "requirements.txt : $(tr '\n' ' ' < "$d/source/install/requirements.txt" | tr -s ' ' | cut -c1-200)"
{ printf 'cd %q\n' "$d"
  printf '%q ' env -i "HOME=$d/maison" PATH=/usr/bin:/bin "SSL_CERT_FILE=$W/tls/ac.pem" SOURCE_DATE_EPOCH=1764547200 \
    "HERMETO_PIP__PROXY_URL=$M/pypi-proxy/simple/" "$W/bin/hermeto" fetch-deps '{"type": "pip", "path": "install"}' \
    --source "$d/source" --output "$d/output"
  printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie > /dev/null 2>&1 &
  sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
echo "PP-1 : code $? ; fichiers : $(find "$d/output/deps" -type f 2>/dev/null | sed "s|$d/output/||" | tr '\n' ' ') ; demandes : $(tr '\n' ';' < "$d/journal")"
grep -m3 -E 'WARNING|ERROR|Error' "$d/log" | cut -c1-250
