#!/usr/bin/env bash
# Chapitre C6 + C2, volet C2, essai avant code : un bloc « annotations » ajouté à la main au CycloneDX de la façade (celui d'un
# scénario Konflux d'un rejeu : bom.json et syft.json), comme le code l'écrirait (une annotation par backend, sujets triés,
# annotateur {"component": {"type": "application", "name": "closure"}}, horodatage fixe). Puis cyclonedx-cli (image locale,
# sans réseau) et mobster 4e1b13c1 (même commande que konflux_rpm.sh et konflux_e2e.sh). Rien n'est écrit dans le rejeu.
# Usage : bash c2_mobster.sh <dossier du scénario Konflux (cachi2/output/bom.json, syft.json)> <backend> <dossier de travail neuf>
set -u
S=$1; BK=$2; W=$3
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
MOB=$HOME/.cache/supply-chain-poc/outils/mobster/venv/bin/python
python3 -I - "$S/cachi2/output/bom.json" "$W/bom.json" "$BK" <<'EOF'
import json, sys
d = json.load(open(sys.argv[1]))
refs = sorted(c["bom-ref"] for c in d["components"])
a = {"subjects": refs, "annotator": {"component": {"type": "application", "name": "closure"}},
     "timestamp": "2025-12-01T00:00:00Z", "text": "hermeto:backend:" + sys.argv[3]}
out = {"bomFormat": d["bomFormat"], "annotations": [a]}
out.update({k: v for k, v in d.items() if k != "bomFormat"})
json.dump(out, open(sys.argv[2], "w"), indent=2)
print("composants", len(refs), "clés", list(out))
EOF
docker run --rm --network none -v "$W:/b:ro" cyclonedx/cyclonedx-cli:latest validate --input-file /b/bom.json --input-format json \
  --input-version v1_6 --fail-on-errors > "$W/cdx.log" 2>&1
echo "cyclonedx-cli : code $? ; $(tail -1 "$W/cdx.log")"
"$MOB" -m mobster.main generate --output "$W/mobster.json" oci-image --from-syft "$S/syft.json" --from-hermeto "$W/bom.json" \
  --image-pullspec example.org/rpm:bench --image-digest "sha256:$(printf '%064d' 0)" --arch amd64 > "$W/mobster.log" 2>&1
echo "mobster : code $? ; $(grep -ciE 'error|warning' "$W/mobster.log") lignes error/warning ; $(grep -m1 -iE 'error' "$W/mobster.log" | cut -c1-200)"
[ -f "$W/mobster.json" ] && python3 -I -c 'import json, sys; d = json.load(open(sys.argv[1])); print("sortie mobster : composants", len(d.get("components", [])), "annotations", len(d.get("annotations", [])), [len(a.get("subjects", [])) for a in d.get("annotations", [])])' "$W/mobster.json"
