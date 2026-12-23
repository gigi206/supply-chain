#!/usr/bin/env bash
# Témoin N-yarn4 (README.md, section 6), YA2 : une somme fausse d'un caractère dans yarn.lock est refusée par le vrai yarn 4 lancé par
# closure ; même projet intact : code 0. Usage : bash yarn4_somme_fausse.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2; [ ! -e "$W" ] || { echo "ARRÊT : $W existe"; exit 1; }
REEL=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik; O=$HOME/.cache/supply-chain-poc/outils; MI=$HOME/.local/share/mise/installs
export PATH="$MI/node/22.22.0/bin:$O/corepack/bin:/usr/bin:/bin" COREPACK_HOME=$O/corepack COREPACK_ENABLE_NETWORK=0
mkdir -p "$W/faux"; cp -a "$REEL/src/webui" "$W/faux/webui"
"$MI/python/3.13.12/bin/python3" -I - "$W/faux/webui/yarn.lock" <<'PY'
import re, sys
p = sys.argv[1]; t = open(p).read(); m = re.search(r'"lodash@npm:[^\n]*\n(?:  .*\n)*?  checksum: 10c0/([0-9a-f]{128})', t) or re.search(r'  checksum: 10c0/([0-9a-f]{128})', t)
i = m.start(1); open(p, "w").write(t[:i] + ("0" if t[i] != "0" else "1") + t[i + 1:]); print("somme changée d'un caractère :", t[i:i + 12], "…")
PY
essai() { "$B" fetch "$2" "$W/s-$1" '[{"type":"yarn","path":"webui"}]' --supplement "$REEL/complement.json" > "$W/$1.log" 2>&1; echo "$1 : code $? ; $(grep -E 'YN0018|checksum|differ|refused|files,' "$W/$1.log" | tail -3 | cut -c1-260 | tr '\n' '|')"; }
essai intact "$REEL/src" & essai faux "$W/faux" & wait
