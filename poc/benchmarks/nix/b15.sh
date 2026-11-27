#!/usr/bin/env bash
# Jalon B15 (27/11/2026) : sample-app (binaire Go, web, image) construite depuis hex0 (« Construire sample-app »).
# Store neuf dont le SEUL substitut est notre cache cache-openbao (construit depuis hex0 en B7, re-signé en B13) et la seule
# clé de confiance supply-chain-nix-1 ; tout ce qui n'y est pas est construit ici. Prédictions : resultats/b15-predictions.md.
# Lancement (construction longue, survit à la session) :
#   systemd-run --user --unit nix-b15 --collect --same-dir -E PATH="$PATH" -E HOME="$HOME" bash -c 'poc/benchmarks/nix/b15.sh > poc/benchmarks/nix/resultats/b15.log 2>&1'
# REPRISE=1 : store déjà rempli (passage précédent) ; ni refus du store existant ni L1 ; contrôles sur les sorties valides seulement.
set -uo pipefail
export LC_ALL=C
cd "$(dirname "$0")" || exit 1
MOI=$(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)   # après le cd : chemin relatif au dossier du script
W=$HOME/.cache/supply-chain-poc/nix-b15
R=$W/racine
S="local?root=$R"
CACHE=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
PUB=$(cat cache/cle-publique-openbao.txt)
[ -n "${REPRISE:-}" ] || [ ! -e "$R" ] || { echo "REFUS : $R existe déjà (store neuf exigé)"; exit 1; }
mkdir -p "$W/build" "$W/xdg"
export XDG_CACHE_HOME=$W/xdg
OPTS=(--store "$S" --option substituters "file://$CACHE" --option trusted-public-keys "$PUB" --option require-sigs true
      --option sandbox true --option sandbox-fallback false --option build-dir "$W/build" --option hashed-mirrors ""
      --keep-going)
echo "début : $(date -u +%FT%TZ) ; b15.sh $MOI…${REPRISE:+ ; REPRISE} ; flake $(sha256sum < b15/flake.nix | cut -c1-16)…"
nix --version; df -h "$HOME" | tail -1

if [ -z "${REPRISE:-}" ]; then
echo "## L0 : prix dans le store neuf"
nix build "${OPTS[@]}" --dry-run ./b15#image 2>&1 | grep -E 'will be (built|fetched)' || true

echo "## L1 : construction (P1)"
t0=$(date +%s)
if nix build "${OPTS[@]}" --no-link --print-out-paths -L ./b15#web ./b15#app ./b15#image > "$W/sorties.txt" 2> "$W/build.log"; then
  echo "L1 RÉUSSIE à $(date -u +%FT%TZ), $(( $(date +%s) - t0 )) s"
else
  echo "L1 ÉCHEC à $(date -u +%FT%TZ), $(( $(date +%s) - t0 )) s"
  grep -E "error:|failed with exit code|builder for" "$W/build.log" | head -20
  tail -40 "$W/build.log"; exit 1
fi
mapfile -t OUT < "$W/sorties.txt"; WEB=${OUT[0]}; APP=${OUT[1]}; IMG=${OUT[2]}
else
  echo "## L1 : sauté (REPRISE) ; sorties valides du store"
  WEB=$(nix path-info --store "$S" ./b15#web 2>/dev/null); APP=$(nix path-info --store "$S" ./b15#app 2>/dev/null); IMG=$(nix path-info --store "$S" ./b15#image 2>/dev/null)
fi
printf '     web %s\n     app %s\n     image %s\n' "$WEB" "$APP" "$IMG"
echo "     chemins valides : $(nix path-info --store "$S" --all | wc -l) ; taille du store : $(du -sh "$R" | cut -f1)"

echo "## K1 : origine des chemins (P2)"
nix path-info --store "$S" --all --json > "$W/chemins.json"
python3 -I - "$W/chemins.json" "$CACHE" "${PUB%%:*}" <<'EOF'
import json, os, sys
d = json.load(open(sys.argv[1])); cache = sys.argv[2]; nom = sys.argv[3]
d = d if isinstance(d, list) else [dict(path=k, **(v or {})) for k, v in d.items()]
construits = [x for x in d if x.get("ultimate")]
subst = [x for x in d if not x.get("ultimate")]
hors = [x["path"] for x in subst if not os.path.exists(os.path.join(cache, x["path"][11:43] + ".narinfo"))]
sig = [x["path"] for x in subst if not any(s.startswith(nom + ":") for s in x.get("signatures") or []) and not x.get("ca")]
ca = [x["path"] for x in subst if x.get("ca")]
print(f"     construits ici : {len(construits)} ; substitués : {len(subst)} (dont {len(ca)} à adresse de contenu)")
print(f"     substitués absents de cache-openbao : {len(hors)} ; substitués sans signature {nom} (hors CA) : {len(sig)}")
for p in (hors + sig)[:10]: print("       " + p)
EOF

echo "## K2 : graines (P3)"
n=$(nix path-info --store "$S" --all | grep -c -i -E 'rust|cargo|bootstrap-tools|busybox|linux-amd64|unknown-linux' || true)
echo "     noms suspects dans le store : $n"
nix path-info --store "$S" --all | grep -i -E 'rust|cargo|bootstrap-tools|busybox|linux-amd64|unknown-linux' | head -5
echo "     hex0-seed : $(nix path-info --store "$S" --all | grep -c -- '-hex0-seed' || true) chemin(s)"
t=$(nix eval --no-eval-cache --raw ./b15#legacyPackages.x86_64-linux.trace.image.drvPath 2>&1 >/dev/null | grep -c NONSOURCE || true)
echo "     trace NONSOURCE de b15#image : $t ligne(s)"

echo "## K3 : miroir (P4)"
echo "     lignes du journal vers tarballs.nixos.org : $(grep -c 'tarballs.nixos.org' "$W/build.log" || true)"

echo "## K4 : binaire statique (P5)"
B=$R$APP/bin/sample-app
echo "     $(file -b "$B" | cut -c1-160)"
echo "     PT_INTERP : $(readelf -lW "$B" | grep -c INTERP || true) ; DT_NEEDED : $(readelf -dW "$B" 2>/dev/null | grep -c NEEDED || true) ; taille $(stat -c %s "$B") octets"
echo "     sha256 $(sha256sum < "$B" | cut -c1-64)"

echo "## K5 : fermeture d'exécution de app (P6)"
nix path-info --store "$S" -r "$APP" | sed 's/^/     /'
nix path-info --store "$S" -rS "$APP" | sed 's/^/     taille /' | tail -1

if [ -z "$IMG" ]; then echo "## K6 : image absente du store, sauté"; else
echo "## K6 : contenu de l'image (P7, P8)"
I=$W/image; rm -rf "$I"; mkdir -p "$I"
tar -xzf "$R$IMG" -C "$I"
jq -c '.[0] | {Config, RepoTags, couches: (.Layers | length)}' "$I/manifest.json" | sed 's/^/     manifeste : /'
C=$(jq -r '.[0].Config' "$I/manifest.json")
jq -c '{architecture, os, config}' "$I/$C" | sed 's/^/     config : /'
for l in $(jq -r '.[0].Layers[]' "$I/manifest.json"); do tar -tf "$I/$l"; done | sort -u > "$W/image-fichiers.txt"
echo "     entrées des couches : $(wc -l < "$W/image-fichiers.txt") ; chemins de store distincts : $(grep -o '^nix/store/[^/]*' "$W/image-fichiers.txt" | sort -u | wc -l)"
grep -o '^nix/store/[^/]*' "$W/image-fichiers.txt" | sort -u | sed 's/^/       /'
echo "     hors /nix/store : $(grep -v -c '^nix/store' "$W/image-fichiers.txt" || true)"; grep -v '^nix/store' "$W/image-fichiers.txt" | head -20 | sed 's/^/       /'
echo "     shell (bin/sh, bash) : $(grep -c -E '(^|/)(sh|bash)$' "$W/image-fichiers.txt" || true) ; libc (libc.so, ld-linux) : $(grep -c -E 'libc\.so|ld-linux' "$W/image-fichiers.txt" || true) ; etc/passwd : $(grep -c -E '(^|/)etc/passwd$' "$W/image-fichiers.txt" || true) ; certificats : $(grep -c -E 'ca-bundle|ca-certificates' "$W/image-fichiers.txt" || true)"
echo "     utilisateur déclaré : $(jq -r '.config.User // "aucun (root)"' "$I/$C")"
echo "     sha256 de l'archive : $(sha256sum < "$R$IMG" | cut -c1-64)"
fi

echo "## K7 : reproductibilité (P9, P10)"
for a in web app ${IMG:+image}; do
  if nix build "${OPTS[@]}" --no-link --rebuild ./b15#$a > /dev/null 2> "$W/rebuild-$a.err"; then echo "     $a : --rebuild identique"
  else echo "     $a : --rebuild ÉCHEC ou DIFFÉRENT : $(grep -m1 -E 'differ|error' "$W/rebuild-$a.err" | cut -c1-200)"; fi
done

echo "## K8 : marked.umd.js (limite)"
M=$(find "$R$WEB" -name marked.umd.js | head -1)
echo "     dans web : ${M#"$R"} ; sha256 $(sha256sum < "$M" | cut -c1-16)… ; présent dans le binaire : $(grep -c -a -F 'marked v16.4.1' "$B" || true) occurrence(s) de l'en-tête"

echo "## K9 : blobs des sources de Node (limite)"
NS=$(nix path-info --store "$S" --all | grep -E '/[a-z0-9]{32}-node-v24\.22\.3\.tar\.(xz|gz)$' | head -1)
if [ -n "$NS" ]; then
  echo "     source ${NS##*/} : $(tar -tf "$R$NS" | grep -c '\.wasm$' || true) fichier(s) .wasm"; tar -tf "$R$NS" | grep '\.wasm$' | head -10 | sed 's/^/       /'
else echo "     archive des sources de Node introuvable par son nom"; fi

echo "     taille finale du store : $(du -sh "$R" | cut -f1) ; $(df -h "$HOME" | tail -1)"
echo "fin : $(date -u +%FT%TZ)"
