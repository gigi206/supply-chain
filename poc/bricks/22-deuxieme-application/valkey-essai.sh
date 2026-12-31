#!/usr/bin/env bash
# Brique 22, étape C : l'image de valkey construite par taches.sh, sur l'hôte, sans réseau. Prédictions : resultats/c-predictions.md.
#   C-4 le serveur démarre dans la racine de son image et répond ; C-5 deux constructions, même image ; C-7 ce que voient Syft et Grype
# Le serveur tourne dans un espace isolé (réseau à lui, boucle locale seule) et s'arrête par sa propre commande.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/22-deuxieme-application/valkey-essai.sh <construction 1> <construction 2> ; PASSAGE=N
#   constructions : noms de dossiers sous ~/.cache/supply-chain-poc/22, écrits par taches.sh construire valkey
set -uo pipefail
export LC_ALL=C.UTF-8
[ -n "${ISOLE:-}" ] || exec unshare -rnmp --fork env ISOLE=1 bash "$0" "$@"
here=$PWD/poc/bricks/22-deuxieme-application
C=$HOME/.cache/supply-chain-poc
[[ ${1:-} =~ ^t-construire-valkey[a-z0-9-]*$ && ${2:-} =~ ^t-construire-valkey[a-z0-9-]*$ && $1 != "$2" ]] || { echo "deux constructions différentes attendues" >&2; exit 2; }
A=$C/22/$1 B=$C/22/$2
LOG=$here/resultats/c-valkey-essai${PASSAGE:+-passage$PASSAGE}.log
W=$C/22/valkey-essai${PASSAGE:+-passage$PASSAGE}
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
echo "# valkey-essai.sh, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
mkdir -p "$W"; cp -a "$A/racine" "$W/racine"
echo "## C-5"
egal "même image" "$(cat "$B/digest")" "$(cat "$A/digest")"
egal "mêmes fichiers" "$(cd "$B/racine" && find . -type f -exec sha256sum {} + | sort | sha256sum | cut -c1-16)" "$(cd "$A/racine" && find . -type f -exec sha256sum {} + | sort | sha256sum | cut -c1-16)"
echo "  chemins ou noms de l'hôte dans le serveur : $(grep -acE "$(uname -n)|$HOME" "$W/racine/usr/bin/valkey-server")"
echo "## C-4"
ip link set lo up
egal "bibliothèques demandées, toutes dans l'image" "$(for f in valkey-server valkey-cli; do readelf -d "$W/racine/usr/bin/$f" | sed -n 's/.*NEEDED.*\[\(.*\)\]/\1/p'; done | sort -u | while read -r l; do find "$W/racine" -name "$l" | grep -q . || echo "$l"; done | paste -sd' ' -)" ""
chroot "$W/racine" /usr/bin/valkey-server --save '' --dir /data > "$W/serveur.log" 2>&1 & s=$!
cli() { chroot "$W/racine" /usr/bin/valkey-cli "$@" 2>&1; }
for _ in $(seq 20); do [ "$(cli ping)" = PONG ] && break; sleep 0.5; done
egal "PING" "$(cli ping)" PONG
egal "écrire puis lire" "$(cli set essai 42) $(cli get essai)" "OK 42"
egal "script Lua" "$(cli eval 'return redis.call("get", KEYS[1]) + 1' 1 essai)" 43
egal "version vue par le client" "$(cli info server | tr -d '\r' | sed -n 's/^valkey_version://p')" 9.2.2
cli shutdown nosave > /dev/null; wait $s; egal "arrêt : code" "$?" 0
echo "  avertissements du serveur : $(grep -c ' # ' "$W/serveur.log")"; grep ' # ' "$W/serveur.log" | sed 's/^[^#]*# /    /' | cut -c1-150
echo "## C-7 scan de l'image, versions épinglées par mise, sans réseau"
export SYFT_CHECK_FOR_APP_UPDATE=false GRYPE_CHECK_FOR_APP_UPDATE=false GRYPE_DB_AUTO_UPDATE=false GRYPE_DB_VALIDATE_AGE=false
syft "oci-archive:$A/sortie/image.tar" -q -o "json=$W/sbom.json" 2> "$W/syft.err"; egal "Syft $(syft --version | cut -d' ' -f2) : code" "$?" 0
echo "  paquets vus : $(jq '.artifacts | length' "$W/sbom.json") : $(jq -r '[.artifacts[] | "\(.name) \(.version) (\(.type))"] | unique | join(", ")' "$W/sbom.json" | cut -c1-400)"
egal "paquet nommé valkey, prédit absent" "$(jq '[.artifacts[] | select(.name | test("valkey"; "i"))] | length' "$W/sbom.json")" 0
if [ -d "$W/racine/var/lib/dpkg/status.d" ]; then
  echo "## glibc livrée : vue par la chaîne en service (Syft sans option, fusion d'aujourd'hui, Grype), base du 30/11 ; prédit : 28 avis, 0 KEV"
  syft "oci-archive:$A/sortie/image.tar" -q -o "cyclonedx-json=$W/image.json"
  echo '{"components":[]}' > "$W/vide.json"
  "$C/22/valkey-chaine/avant/scan-outil" fusion "$W/vide.json" "$W/image.json" source image "sc-stockage.poc.test:5000/builds/valkey@$(cat "$A/digest")" > "$W/fusion.json"
  GRYPE_DB_CACHE_DIR=$HOME/.cache/supply-chain-argo-l3/cdx-temoins/grype/db grype "sbom:$W/fusion.json" -q -o json --file "$W/grype.json"; egal "Grype : code" "$?" 0
  egal "avis sur libc6" "$(jq '[.matches[] | select(.artifact.name == "libc6")] | length' "$W/grype.json")" 28
  egal "KEV" "$(jq '[.matches[] | select((.vulnerability.knownExploited // []) | length > 0)] | length' "$W/grype.json")" 0
  echo "  avis par paquet : $(jq -c '[.matches[].artifact.name] | group_by(.) | map({(.[0]): length}) | add' "$W/grype.json")"
fi
echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
[ "$k" = 0 ]
