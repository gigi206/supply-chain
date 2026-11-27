#!/usr/bin/env bash
# Jalon B23 (27/11/2026) : contenu de l'archive de release traefik-v3.7.16.src.tar.gz (forme 2), en lecture seule.
# Téléchargement par nix store prefetch-file dans le store de banc ~/.cache/supply-chain-poc/nix-b23 ; extraction dans un
# dossier neuf ; rien n'est exécuté depuis l'archive, rien n'est construit. Comparaison au commit af6d927c (source de B21,
# lue dans le store nix-b21). Prédictions : resultats/b23-predictions.md (A1-A9).
# Usage (racine du dépôt) : poc/benchmarks/nix/b23-archive.sh > poc/benchmarks/nix/resultats/b23-archive.log 2>&1
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
cd "$ICI" || exit 1
W=$HOME/.cache/supply-chain-poc/nix-b23
R=$W/racine; S="local?root=$R"
GIT=$HOME/.cache/supply-chain-poc/nix-b21/racine$(nix eval --raw ./b21#traefik.src.outPath)
V=3.7.16
BASE=https://github.com/traefik/traefik/releases/download/v$V
NP=$(nix eval --raw --impure --expr "(builtins.getFlake (toString ./b21)).inputs.nixpkgs.outPath")
NPHASH=$(sed -n 's/^ *hash = "\(sha256-[^"]*\)";/\1/p' "$NP/pkgs/by-name/tr/traefik/package.nix" | head -1)
echo "début : $(date -u +%FT%TZ) ; b23-archive.sh $(sha256sum < "${BASH_SOURCE[0]##*/}" | cut -c1-16)… ; $(nix --version)"
[ -d "$GIT/webui" ] || { echo "KO   source git absente : $GIT"; exit 1; }
[ -e "$W" ] && { echo "KO   $W existe déjà : rien n'est lancé"; exit 1; }
mkdir -p "$R" "$W/archive"

echo "## A1 : téléchargement et sha256"
GH=$(gh api "repos/traefik/traefik/releases/tags/v$V" --jq ".assets[] | select(.name==\"traefik-v$V.src.tar.gz\") | [.size, .digest] | @tsv")
echo "     annoncé par GitHub : $GH"
J=$(nix store prefetch-file --store "$S" --json --hash-type sha256 "$BASE/traefik-v$V.src.tar.gz")
F=$R$(jq -r .storePath <<<"$J")
HEX=$(sha256sum < "$F" | cut -d' ' -f1)
echo "     téléchargé : $(stat -c %s "$F") octets ; sha256 $HEX ; égal à GitHub : $([ "sha256:$HEX" = "$(cut -f2 <<<"$GH")" ] && echo OUI || echo NON)"

echo "## A2 : NAR du contenu dépaqueté"
tar -xzf "$F" -C "$W/archive" --no-same-owner --no-same-permissions
NAR=$(nix hash path --type sha256 --sri "$W/archive")
echo "     NAR $NAR ; nixpkgs $NPHASH ; égal : $([ "$NAR" = "$NPHASH" ] && echo OUI || echo NON)"
echo "     entrées de l'archive : $(tar -tzf "$F" | wc -l) ; premières : $(tar -tzf "$F" | head -3 | paste -sd' ' -)"

echo "## A3 : fichier de sommes"
JC=$(nix store prefetch-file --store "$S" --json --hash-type sha256 "$BASE/traefik_v${V}_checksums.txt")
C=$R$(jq -r .storePath <<<"$JC")
echo "     lignes : $(wc -l < "$C") ; mentions de src.tar.gz : $(grep -c 'src.tar.gz' "$C" || true) ; mentions du sha256 de l'archive : $(grep -c "$HEX" "$C" || true)"
echo "     ligne linux_amd64 (témoin) : $(grep -c "traefik_v${V}_linux_amd64.tar.gz" "$C" || true)"

echo "## A4 : attestations connues de GitHub pour ce sha256"
A=$(gh api "repos/traefik/traefik/attestations/sha256:$HEX" 2>&1); echo "     code $? ; réponse : $(tr -s ' \n' ' ' <<<"$A" | cut -c1-200)"

echo "## A5 : comparaison au commit af6d927c ($GIT)"
diff -rq --no-dereference "$GIT" "$W/archive" > "$W/diff.txt"; echo "     code de diff : $?"
echo "     seulement dans le commit : $(grep -c "^Only in $GIT" "$W/diff.txt" || true)"
grep "^Only in $GIT" "$W/diff.txt" | sed "s|^Only in $GIT|       commit seul : |"
echo "     seulement dans l'archive : $(grep -c "^Only in $W/archive" "$W/diff.txt" || true)"
grep "^Only in $W/archive" "$W/diff.txt" | sed "s|^Only in $W/archive|       archive seule : |" | head -40
echo "     contenus différents : $(grep -c '^Files ' "$W/diff.txt" || true)"
grep '^Files ' "$W/diff.txt" | sed "s|$GIT||; s|$W/archive||g" | sed 's/^/       /'
echo "     autres lignes de diff : $(grep -v -c -E '^(Only in|Files )' "$W/diff.txt" || true)"
grep -v -E '^(Only in|Files )' "$W/diff.txt" | sed 's/^/       /' | head -10
echo "     fichiers sous webui/static absents du commit : $( (cd "$W/archive" && find webui/static -type f) | while read -r f; do [ -e "$GIT/$f" ] || echo "$f"; done | wc -l)"

echo "## A6 : go.mod et go.sum"
for f in go.mod go.sum; do echo "     $f : $(cmp -s "$GIT/$f" "$W/archive/$f" && echo identique || echo DIFFÉRENT) ($(sha256sum < "$W/archive/$f" | cut -c1-16)…)"; done

echo "## A7 : sources de l'interface"
for f in webui/src webui/package.json webui/yarn.lock webui/vite.config.ts; do echo "     $f : $([ -e "$W/archive/$f" ] && echo présent || echo absent)"; done
echo "     fichiers sous webui/src : archive $(find "$W/archive/webui/src" -type f | wc -l) ; commit $(find "$GIT/webui/src" -type f | wc -l)"

echo "## A8 : webui/static"
ST=$W/archive/webui/static
echo "     fichiers : $(find "$ST" -type f | wc -l) ; octets : $(find "$ST" -type f -printf '%s\n' | awk '{s+=$1} END {print s}') ; liens : $(find "$ST" -type l | wc -l)"
echo "     par extension (nombre, octets) :"
find "$ST" -type f -printf '%s %f\n' | awk '{n=$2; e=(n ~ /\./) ? n : "(sans)"; sub(/^.*\./, "", e); c[e]++; o[e]+=$1} END {for (k in c) printf "       %s %d %d\n", k, c[k], o[k]}' | sort -k3 -n -r
echo "     index.html : $([ -f "$ST/index.html" ] && echo présent || echo absent) ; fichier d'avertissement : $([ -f "$ST/DONT-EDIT-FILES-IN-THIS-DIRECTORY.md" ] && echo présent || echo absent)"
echo "     cartes de sources (.map) : $(find "$ST" -type f -name '*.map' | wc -l) ; commentaires sourceMappingURL : $(grep -rl 'sourceMappingURL' "$ST" 2>/dev/null | wc -l)"
echo "     plus gros fichiers :"; find "$ST" -type f -printf '%s %P\n' | sort -n -r | head -5 | sed 's/^/       /'

echo "## A9 : octets magiques sous webui/static"
n_elf=0; n_pe=0; n_macho=0; n_wasm=0
while IFS= read -r -d '' f; do
  m=$(head -c 4 "$f" | od -An -tx1 | tr -d ' \n')
  case "$m" in 7f454c46) n_elf=$((n_elf+1)); echo "       ELF : ${f#"$ST"/}";; 4d5a*) n_pe=$((n_pe+1)); echo "       MZ : ${f#"$ST"/}";;
    feedface|feedfacf|cefaedfe|cffaedfe|cafebabe) n_macho=$((n_macho+1)); echo "       Mach-O : ${f#"$ST"/}";; 0061736d) n_wasm=$((n_wasm+1)); echo "       wasm : ${f#"$ST"/}";; esac
done < <(find "$ST" -type f -print0)
echo "     ELF $n_elf ; PE (MZ) $n_pe ; Mach-O $n_macho ; wasm $n_wasm"
echo "     même lecture sur toute l'archive :"
while IFS= read -r -d '' f; do
  m=$(head -c 4 "$f" | od -An -tx1 | tr -d ' \n')
  case "$m" in 7f454c46|4d5a*|feedface|feedfacf|cefaedfe|cffaedfe|0061736d) echo "       $m ${f#"$W/archive"/}";; esac
done < <(find "$W/archive" -type f -print0) | sort | head -20

echo "## Nettoyage"
chmod -R u+w "$W" 2>/dev/null; rm -rf -- "$W"
echo "     banc restant : $([ -e "$W" ] && echo OUI || echo non)"
echo "fin : $(date -u +%FT%TZ)"
