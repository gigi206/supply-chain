#!/usr/bin/env bash
# Chantier d'auto-amorçage, C (complément demandé par le conseiller après 5f2a6475) : hôte seul, aucune requête, ni Zot, ni clé.
# Quelles tâches la provenance de la graine sbuild-debian13@627a3614 cite-t-elle ? Attestation gardée par G1 (manifeste .att du
# layout OCI graines/builds/builders/sbuild-debian13), lue sans vérification de signature (G1 l'a vérifiée par cosign) : pour
# chaque enveloppe DSSE, type de prédicat, sujet, invocationId, et les resolvedDependencies (nom, uri, digest).
# Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/auto-amorcage/c-lectures-2.sh   (journal : c-lectures-2.log)
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
L=$here/c-lectures-2.log
G=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
{
  echo "# c-lectures-2.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  python3 -I - "$G" <<'PY'
import base64, hashlib, json, os, sys
g = sys.argv[1]
b = lambda d: os.path.join(g, "blobs", "sha256", d.split(":")[1])
def lire(d):
    x = open(b(d), "rb").read()
    assert hashlib.sha256(x).hexdigest() == d.split(":")[1], "sha256 du blob %s" % d
    return x
idx = json.load(open(os.path.join(g, "index.json")))
att = [m for m in idx["manifests"] if m.get("annotations", {}).get("org.opencontainers.image.ref.name", "").endswith(".att")]
print("manifestes .att dans l'index : %d" % len(att))
for m in att:
    man = json.loads(lire(m["digest"]))
    print("manifeste .att %s : %d couche(s)" % (m["digest"][7:19], len(man["layers"])))
    for c in man["layers"]:
        env = json.loads(lire(c["digest"]))
        st = json.loads(base64.b64decode(env["payload"]))
        p = st.get("predicate", {})
        print("## enveloppe %s : %s" % (c["digest"][7:19], st.get("predicateType")))
        print("  sujet : %s" % ", ".join("%s@sha256:%s" % (s["name"], s["digest"]["sha256"][:12]) for s in st.get("subject", [])))
        print("  invocationId : %s" % p.get("runDetails", {}).get("metadata", {}).get("invocationId"))
        for r in p.get("buildDefinition", {}).get("resolvedDependencies", []):
            dg = ",".join("%s:%s" % (k, v[:12]) for k, v in (r.get("digest") or {}).items())
            print("  dépendance %-14s %s %s" % (r.get("name", "-"), r.get("uri", "-"), dg))
PY
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | sed "s#$HOME#~#g" > "$L"
cat "$L"
