#!/usr/bin/env bash
# NOTE du 27/11/2026 (B14) : la clé secrète poc-nix-cache-1 (cle-cache.sec) a été détruite sur décision du propriétaire
# (« La retirer ») ; ce banc ne se relance plus tel quel. La clé publique reste dans cache/cle-publique.txt.
# Banc B8, additif : N6 (rejeu depuis le cache signé : la toolchain est-elle
# réutilisée, les origines sont-elles inutiles ?) et N7 (quels fichiers du
# cache sont réécrits, ce qui intéresse le WORM). Prédictions :
# resultats/b8-predictions.md (additif). La clé secrète n'est jamais affichée.
# Usage : poc/benchmarks/nix/b8-rejeu.sh > poc/benchmarks/nix/resultats/b8-rejeu.log 2>&1
set -euo pipefail
cd "$(dirname "$0")"
B7="local?root=$HOME/.cache/supply-chain-poc/nix-b7/racine"
C="$HOME/.cache/supply-chain-poc/nix-cache"
CACHE="file://$C/cache"
SEC="$C/secrets/cle-cache.sec"
PUB=$(cat cache/cle-publique.txt)
R4="$C/b8-racine4"
NOUS=(--option substituters "$CACHE" --option trusted-public-keys "$PUB")
echo "début : $(date -u +%FT%TZ)"

# ---------------------------------------------------------------- N6
if [ -d "$R4" ]; then chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine4"; fi
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/b8-racine4"
GO=$(nix build --store "local?root=$R4" "${NOUS[@]}" --no-link --print-out-paths ./b5#go 2> "$C/n6-a.log")
echo "N6 étape 1 (obtenir go) : $GO ; constructions : $(grep -c "^building '" "$C/n6-a.log" || true)"
t0=$(date +%s)
if nix build --store "local?root=$R4" "${NOUS[@]}" --rebuild --no-link -L ./b5#go 2> "$C/n6-b.log"; then
  echo "N6 --rebuild : RÉUSSI en $(( $(date +%s) - t0 )) s (sortie reconstruite identique à celle du cache)"
else
  echo "N6 --rebuild : ÉCHEC en $(( $(date +%s) - t0 )) s"; grep -E "error|differ" "$C/n6-b.log" | head -5
fi
# Sous -L, Nix n'écrit pas « building '…' » : on compte les préfixes de journal par dérivation (« nom> »).
echo "N6 dérivations construites (préfixes de journal distincts) : $(grep -o -E '^[A-Za-z0-9._+-]+>' "$C/n6-b.log" | sort -u | tr '\n' ' ')"
echo "N6 chemins copiés depuis notre cache : $(grep -c "^copying path .* from 'file://" "$C/n6-b.log" || true)"
echo "N6 lignes « trying http » (téléchargement d'une origine) : $(grep -c 'trying http' "$C/n6-b.log" || true)"
echo "N6 chemins hors .drv dans le store : $(nix path-info --store "local?root=$R4" --all | grep -v -c '\.drv$')"

# ---------------------------------------------------------------- N7
avant="$C/n7-avant.tsv"; apres="$C/n7-apres.tsv"
( cd "$C/cache" && find . -type f -printf '%P\t%s\t%T@\n' | sort ) > "$avant"
nix copy --from "$B7" --to "$CACHE?compression=zstd&secret-key=$SEC" --all 2> "$C/n7-copie.log"
( cd "$C/cache" && find . -type f -printf '%P\t%s\t%T@\n' | sort ) > "$apres"
echo "N7 second nix copy --all : fichiers avant $(wc -l < "$avant"), après $(wc -l < "$apres"), modifiés ou ajoutés $(comm -13 "$avant" "$apres" | wc -l)"
# Signature ajoutée, sur un mini-cache d'un seul chemin (le vrai cache n'est pas touché), avec une clé jetable.
M="$C/n7-mini"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/n7-mini"
mkdir -p "$M"
# Premier passage (21:27:31Z) : grep -m1 fermait le tube sous pipefail (« Broken pipe »).
P=$(nix path-info --store "$B7" --all | grep -E -- '-hex0-seed$' | tail -1)
nix copy --from "$B7" --to "file://$M/c?secret-key=$SEC" --no-recursive "$P" 2> /dev/null
( umask 077 && nix key generate-secret --key-name n7-jetable > "$M/jetable.sec" )
( cd "$M/c" && find . -type f -printf '%P\t%s\t%T@\t' -exec sha256sum {} \; | cut -d' ' -f1 | sort ) > "$M/avant.tsv"
sleep 1
nix store sign --store "file://$M/c" --key-file "$M/jetable.sec" "$P"
( cd "$M/c" && find . -type f -printf '%P\t%s\t%T@\t' -exec sha256sum {} \; | cut -d' ' -f1 | sort ) > "$M/apres.tsv"
echo "N7 nix store sign : fichiers réécrits : $(comm -13 "$M/avant.tsv" "$M/apres.tsv" | cut -f1 | tr '\n' ' ')"
echo "N7 lignes Sig du narinfo après : $(grep -c '^Sig:' "$M"/c/*.narinfo)"
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-cache/n7-mini"
echo "fin : $(date -u +%FT%TZ)"
