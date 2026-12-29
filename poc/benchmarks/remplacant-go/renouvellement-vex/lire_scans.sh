#!/usr/bin/env bash
# Lecture seule : dernier scan signé de chaque artefact dans Zot (signature vérifiée par la clé publique du scanner), entrées et VEX appliqué.
# Compare les entrées aux 11 du cadrage. Aucun secret. Lancer par : mise -C <principale> exec -- bash <chemin absolu>/lire_scans.sh
set -uo pipefail; export LC_ALL=C
P=${P:-$HOME/Documents/git/github/gigi206/supply-chain}; CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt; Z=192.168.161.13:5000; K=$P/poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem
W=$(mktemp -d); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT; ko=0
echo "# lire_scans.sh, $(date -u +%FT%TZ)"
printf '%s\n' GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3 GHSA-mqqf-5wvp-8fh8 GHSA-rjr7-jggh-pgcp GO-2026-5775 GO-2026-6824 GO-2026-7037 GO-2026-7039 GO-2026-7049 GO-2026-7051 GO-2026-7052 | sort > "$W/prevu"
for i in sample-app@sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 sample-app-deb@sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6; do n=${i%@*}; h=${i##*:}; rm -f "$W"/p-*
  for m in $(curl -sS --cacert "$CA" "https://$Z/v2/builds/scan/$n/referrers/sha256:$h" | jq -r '.manifests[].digest'); do
    b=$(curl -sS --cacert "$CA" "https://$Z/v2/builds/scan/$n/manifests/$m" | jq -r '.layers[0].digest'); curl -sS --cacert "$CA" "https://$Z/v2/builds/scan/$n/blobs/$b" > "$W/b.json"
    [ "sha256:$(sha256sum < "$W/b.json" | cut -c1-64)" = "$b" ] && cosign verify-blob-attestation --key "$K" --insecure-ignore-tlog --type https://supply-chain.example/scan/v1 --bundle "$W/b.json" --digest "$h" --digestAlg sha256 > "$W/v" 2>&1 || { echo "KO   $n, $m : signature"; tail -1 "$W/v"; ko=1; continue; }
    jq -r .dsseEnvelope.payload "$W/b.json" | base64 -d | jq .predicate > "$W/p"; cp "$W/p" "$W/p-$(jq -r .scannedAt "$W/p")"; done
  f=$(ls "$W"/p-* 2> /dev/null | sort | tail -1); [ -n "$f" ] || { echo "KO   $n : aucun scan lisible"; ko=1; continue; }
  echo "## $n : $(ls "$W"/p-* | wc -l) scan(s) vérifié(s), dernier $(jq -r .scannedAt "$f"), $(jq '[.vulnerabilities[]|select(.kev)]|length' "$f") KEV"
  jq -r '.vulnerabilities[] | "\(.id)|\(.vex.status // "sans VEX")|\(.vex.timestamp // "-")"' "$f" | sort | tee "$W/l"; cut -d'|' -f1 "$W/l" | sort > "$W/vu"
  if d=$(diff "$W/prevu" "$W/vu"); then echo "OK   entrées = les 11 prévues"; else echo "KO   entrées différentes des 11 prévues"; echo "$d"; ko=1; fi
done; exit $ko
