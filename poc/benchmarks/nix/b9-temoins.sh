#!/usr/bin/env bash
# Relevé B9, témoins sans OpenBao ni installation :
#  T-sig : vérifier HORS de Nix (OpenSSL, Ed25519) une signature du cache, en
#          recalculant l'empreinte « 1;chemin;narHash;narSize;références ».
#          C'est le format qu'une signature par OpenBao Transit devra produire.
#  T-copie : une copie file:// -> file:// sans clé garde-t-elle les signatures ?
# Usage : poc/benchmarks/nix/b9-temoins.sh > poc/benchmarks/nix/resultats/b9-temoins.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
C="$HOME/.cache/supply-chain-poc/nix-cache"
PUB=$(cat cache/cle-publique.txt)
T="$C/b9-temoins"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/b9-temoins"
mkdir -p "$T"
echo "début : $(date -u +%FT%TZ)"
openssl version

verifier() { # verifier <narinfo> <clé publique nom:base64> : 0 si la Sig de ce nom vérifie
  python3 -I - "$1" "$2" "$T" <<'PY'
import base64, subprocess, sys, os
narinfo, pub, t = sys.argv[1], sys.argv[2], sys.argv[3]
champs = {}
sigs = []
for l in open(narinfo):
    k, _, v = l.rstrip("\n").partition(": ")
    if k == "Sig":
        sigs.append(v)
    else:
        champs[k] = v
nom, cle = pub.split(":", 1)
refs = ",".join("/nix/store/" + r for r in sorted(champs.get("References", "").split()))
empreinte = "1;%s;%s;%s;%s" % (champs["StorePath"], champs["NarHash"], champs["NarSize"], refs)
sig = [s.split(":", 1)[1] for s in sigs if s.split(":", 1)[0] == nom]
if not sig:
    print("  aucune Sig de", nom); sys.exit(2)
brut = base64.b64decode(cle)
der = bytes.fromhex("302a300506032b6570032100") + brut          # SubjectPublicKeyInfo Ed25519
open(os.path.join(t, "pub.der"), "wb").write(der)
open(os.path.join(t, "msg"), "wb").write(empreinte.encode())
open(os.path.join(t, "sig"), "wb").write(base64.b64decode(sig[0]))
print("  empreinte :", empreinte[:110] + ("…" if len(empreinte) > 110 else ""))
print("  clé publique : %d octets, signature : %d octets" % (len(brut), len(base64.b64decode(sig[0]))))
r = subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-keyform", "DER", "-inkey", os.path.join(t, "pub.der"),
                    "-rawin", "-in", os.path.join(t, "msg"), "-sigfile", os.path.join(t, "sig")], capture_output=True, text=True)
print("  openssl :", (r.stdout + r.stderr).strip().splitlines()[0] if (r.stdout + r.stderr).strip() else r.returncode)
sys.exit(r.returncode)
PY
}

# T-sig : trois narinfo du cache (le plus gros NAR, un chemin avec références, la graine).
for motif in hex0-seed go-1.26.10 gccgo-15.3.0; do
  f=$(grep -l -E "^StorePath: /nix/store/[a-z0-9]{32}-$motif\$" "$C"/cache/*.narinfo | head -1 || true)
  [ -n "$f" ] || { echo "T-sig $motif : narinfo non trouvé"; continue; }
  echo "T-sig $motif ($(basename "$f")) :"
  if verifier "$f" "$PUB"; then echo "T-sig $motif : SIGNATURE VALIDE hors de Nix"; else echo "T-sig $motif : ÉCHEC"; fi
done
# Témoin négatif : même narinfo, NarSize modifié d'un octet.
f=$(grep -l -E '^StorePath: /nix/store/[a-z0-9]{32}-go-1.26.10$' "$C"/cache/*.narinfo | head -1)
awk -F': ' 'BEGIN{OFS=": "} $1=="NarSize"{$2=$2+1} {print}' "$f" > "$T/altere.narinfo"
echo "T-sig témoin altéré (NarSize + 1) :"
if verifier "$T/altere.narinfo" "$PUB"; then echo "T-sig témoin : ACCEPTÉ (anomalie)"; else echo "T-sig témoin : REFUSÉ, comme attendu"; fi

# T-copie : file:// -> file:// sans clé, pour go-1.26.10 et sa fermeture.
GO=$(sed -n 's/^StorePath: //p' "$f")
nix copy --from "file://$C/cache" --to "file://$T/copie?compression=zstd" "$GO" 2> "$T/copie.log"
n=$(find "$T/copie" -maxdepth 1 -name '*.narinfo' | wc -l)
s=$(grep -l "^Sig: poc-nix-cache-1:" "$T"/copie/*.narinfo | wc -l)
echo "T-copie : $n narinfo copiés sans clé, dont $s portent encore la Sig poc-nix-cache-1"
diff <(grep '^Sig:' "$f") <(grep '^Sig:' "$T/copie/$(basename "$f")") > /dev/null && echo "T-copie : Sig de go-1.26.10 identique octet pour octet" || echo "T-copie : Sig de go-1.26.10 DIFFÉRENTE"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/b9-temoins"
echo "fin : $(date -u +%FT%TZ)"
