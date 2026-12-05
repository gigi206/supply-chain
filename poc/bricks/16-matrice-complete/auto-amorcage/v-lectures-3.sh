#!/usr/bin/env bash
# Chantier d'auto-amorçage, V (complément demandé par le conseiller après 987d650b) : hôte seul, aucune requête. Configuration OCI
# des deux images (Env, User, WorkingDir, Entrypoint, Cmd), lue par le digest de leur manifeste : la graine dans sa disposition
# gardée par G1, l'amorce dans le cache OCI de l'hôte. Sert à dire ce que le pod hérite de l'image (PATH, HOME…).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/v-lectures-3.sh   (journal : v-lectures-3.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../../.." && pwd)
L=$here/v-lectures-3.log
O=$HOME/.cache/supply-chain-poc/08/telechargements/oci
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
GR=$(sed -n 's/^OK   E6 .*sha256:\([0-9a-f]\{64\}\).*/\1/p' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-2.log" | head -n 1)
AM=$(sed -n 's#.*amont/library/debian@sha256:\([0-9a-f]\{64\}\).*#\1#p' "$repo/poc/bricks/07d-deb-go126/builder/construire-builder.signee.yaml" | head -n 1)
{
  echo "# v-lectures-3.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  for v in GR AM; do [ -n "${!v}" ] || { echo "KO   valeur vide : $v"; exit 1; }; done
  python3 -I - "$O/graines/builds/builders/sbuild-debian13/blobs/sha256" "$GR" "$O/amont/library/debian/blobs/sha256" "$AM" <<'PY'
import hashlib, json, os, sys
for nom, b, d in (("graine", sys.argv[1], sys.argv[2]), ("amorce", sys.argv[3], sys.argv[4])):
    raw = open(os.path.join(b, d), "rb").read()
    assert hashlib.sha256(raw).hexdigest() == d, "manifeste altéré"
    c = json.load(open(os.path.join(b, json.loads(raw)["config"]["digest"].split(":")[1])))
    k = c.get("config", {})
    print("## %s, manifeste %s…, configuration %s…" % (nom, d[:12], json.loads(raw)["config"]["digest"].split(":")[1][:12]))
    for f in ("Env", "User", "WorkingDir", "Entrypoint", "Cmd"): print("  %-10s %s" % (f, json.dumps(k.get(f), ensure_ascii=False)))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
