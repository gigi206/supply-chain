#!/usr/bin/env bash
# Jalon B14 (27/11/2026) : contrôles après la destruction de la clé fichier poc-nix-cache-1 (décision du propriétaire,
# « La retirer » ; shred -u à 2026-11-26T23:11:24Z). Clé absente ; historique toujours vérifiable par la clé publique gardée ;
# cache re-signé vérifiable par supply-chain-nix-1 seule ; contrat S3 rejoué contre versitygw local (bucket nix-essai-4) avec
# la clé éphémère qui remplace l'ancienne dans b9-conformite-s3.sh. Service versitygw arrêté à la fin.
# Usage : poc/benchmarks/nix/b14-retrait.sh > poc/benchmarks/nix/resultats/b14-retrait.log 2>&1
set -uo pipefail
cd "$(dirname "$0")" || exit 1
C=$HOME/.cache/supply-chain-poc/nix-cache
X=$HOME/.cache/supply-chain-poc/b14-xdg
echo "début : $(date -u +%FT%TZ)"
[ ! -e "$C/secrets/cle-cache.sec" ] && echo "OK   cle-cache.sec absent ; secrets/ : $(ls -A "$C/secrets" | wc -l) fichier(s)" || echo "KO   cle-cache.sec encore présent"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/b14-xdg"; mkdir -p "$X/a" "$X/b"
XDG_CACHE_HOME=$X/a nix store verify --store "file://$C/cache" --all --trusted-public-keys "$(cat cache/cle-publique.txt)" > "$X/a.out" 2>&1
echo "cache de B8, clé publique poc-nix-cache-1 seule : code $? ; untrusted $(grep -c 'is untrusted' "$X/a.out") ; modifiés $(grep -c 'was modified' "$X/a.out")"
XDG_CACHE_HOME=$X/b nix store verify --store "file://$C/cache-openbao" --all --trusted-public-keys "$(cat cache/cle-publique-openbao.txt)" > "$X/b.out" 2>&1
echo "cache-openbao, clé supply-chain-nix-1 seule : code $? ; untrusted $(grep -c 'is untrusted' "$X/b.out") ; modifiés $(grep -c 'was modified' "$X/b.out")"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/b14-xdg"
B=$HOME/.cache/supply-chain-poc/s3/versitygw-essai; V=/home/gigi/.local/share/mise/installs/aqua-versity-versitygw/1.11.0/versitygw_v1.11.0_Linux_x86_64/versitygw; K=$B/secrets
systemd-run --user --unit=versitygw-essai -p EnvironmentFile="$K/racine.env" -p MemoryMax=2G -p UnsetEnvironment="AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY" \
  "$V" --port 127.0.0.1:7070 --quiet --access-log "$B/journal/acces.log" --admin-access-log "$B/journal/admin.log" --iam-dir "$B/iam" posix --versioning-dir "$B/versions" "$B/donnees" 2>&1
for _ in $(seq 20); do ss -ltn | grep -q '127.0.0.1:7070' && break; sleep 0.5; done
./b10-pose.sh nix-essai-4 | grep -E '^[2-5] PUT' | tr -s ' '
S3_ENDPOINT=http://127.0.0.1:7070 S3_REGION=us-east-1 S3_BUCKET=nix-essai-4 S3_STYLE=path S3_CLES=$K/forge.env S3_CLES_ADMIN=$K/racine.env ./b9-conformite-s3.sh
systemctl --user stop versitygw-essai; echo "versitygw : $(systemctl --user is-active versitygw-essai)"
[ ! -e "$HOME/.cache/supply-chain-poc/s3-conformite/essai.sec" ] && echo "OK   clé éphémère absente après le passage" || echo "KO   clé éphémère encore présente"
echo "fin : $(date -u +%FT%TZ)"
