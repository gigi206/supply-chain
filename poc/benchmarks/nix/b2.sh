#!/usr/bin/env bash
# Banc B2 de Nix, à sec : fermetures de build, graines binaires, origine des
# sources (M1 à M4), puis cache file:// signé par une clé de test et tests
# d'altération (M5, T1 à T5). Prédictions : resultats/b2-predictions.md.
#
# Aucune construction de paquet, aucun accès au cache public (--offline,
# substituters vides), aucun cluster. Dossier de travail hors de /tmp :
# ~/.cache/supply-chain-poc/nix-b2 (effacé puis recréé à chaque passage).
# Usage : poc/benchmarks/nix/b2.sh 2>&1 | tee poc/benchmarks/nix/resultats/b2.log
set -euo pipefail
cd "$(dirname "$0")"
ICI=$PWD
W="$HOME/.cache/supply-chain-poc/nix-b2"
HORS=(--offline --option substituters "")
SYS=x86_64-linux

echo "début : $(date -u +%FT%TZ)"
nix --version
echo "nixpkgs du verrou : $(python3 -c 'import json;n=json.load(open("flake.lock"))["nodes"]["nixpkgs"]["locked"];print(n["url"],n["narHash"])')"

# Les stores vierges (local?root=) sont en lecture seule : rendre le droit
# d'écriture avant d'effacer le passage précédent.
if [ -d "$HOME/.cache/supply-chain-poc/nix-b2" ]; then
  chmod -R u+w -- "$HOME/.cache/supply-chain-poc/nix-b2"
fi
rm -rf --one-file-system -- "$HOME/.cache/supply-chain-poc/nix-b2"
mkdir -p "$W"

# ---------------------------------------------------------------- M1 à M3
for cible in app image; do
  nix derivation show -r "${HORS[@]}" ".#$cible" > "$W/$cible.json"
  python3 -I "$ICI/b2-analyse.py" "$W/$cible.json" ".#$cible" "$W/$cible.noms"
done
echo "M1 .#image ajoute $(comm -13 "$W/app.noms" "$W/image.noms" | wc -l) dérivations à .#app"

# ---------------------------------------------------------------- M4
# Premier passage (16:35:53Z) : gcc-latest refuse de s'évaluer en x86_64-linux,
# car tinycc-musl ne déclare que i686-linux. On relève donc quels maillons
# s'évaluent par plateforme, puis la fermeture de gcc-latest en i686-linux.
MB="(builtins.getFlake (toString $ICI)).inputs.nixpkgs.legacyPackages"
for plat in x86_64-linux i686-linux; do
  ok=(); ko=()
  # mes et tinycc-* sont des ensembles (compiler, libs) : on évalue leur compilateur.
  for a in stage0-posix.hex0 mescc-tools mes tinycc-bootstrappable tinycc-mes tinycc-musl gcc46 gcc46-cxx gcc8 gcc-latest musl binutils; do
    e="let x = $MB.$plat.minimal-bootstrap.$a; d = if x ? drvPath then x else x.compiler; in d.drvPath"
    if nix eval "${HORS[@]}" --impure --raw --expr "$e" > /dev/null 2> "$W/eval.err"; then
      ok+=("$a")
    else
      ko+=("$a($(grep -m1 -o -E "Package ‘[^’]+’|error: .{0,60}" "$W/eval.err" | sed 's/Package //'))")
    fi
  done
  echo "M4 $plat : s'évaluent : ${ok[*]:-aucun} ; refusés : ${ko[*]:-aucun}"
done
nix derivation show -r "${HORS[@]}" --impure --expr "$MB.i686-linux.minimal-bootstrap.gcc-latest" > "$W/mb.json"
python3 -I "$ICI/b2-analyse.py" "$W/mb.json" "minimal-bootstrap.gcc-latest (i686-linux)" "$W/mb.noms"
# Plateformes différentes (i686 contre x86_64) : un recouvrement nul est attendu
# et ne prouve rien seul. La preuve du non-raccordement est la lecture de
# pkgs/stdenv (aucune référence à minimal-bootstrap), relevée ici.
echo "M4 dérivations communes à minimal-bootstrap.gcc-latest (i686) et .#app (x86_64) : $(comm -12 "$W/app.noms" "$W/mb.noms" | wc -l)"
echo "M4 dérivations communes à minimal-bootstrap.gcc-latest (i686) et .#image (x86_64) : $(comm -12 "$W/image.noms" "$W/mb.noms" | wc -l)"
NPS=$(nix eval "${HORS[@]}" --impure --raw --expr "(builtins.getFlake (toString $ICI)).inputs.nixpkgs.outPath")
echo "M4 mentions de minimal-bootstrap sous pkgs/stdenv du nixpkgs épinglé : $(grep -r -l -E 'minimal-bootstrap|minimalBootstrap' "$NPS/pkgs/stdenv" | wc -l)"

# ---------------------------------------------------------------- M5
# Clés de test du banc (jamais utilisées ailleurs) : test et « autre » (T3).
nix key generate-secret --key-name b2-test-1 > "$W/cle.sec"
nix key generate-secret --key-name b2-autre-1 > "$W/autre.sec"
chmod 600 "$W/cle.sec" "$W/autre.sec"
nix key convert-secret-to-public < "$W/cle.sec" > "$W/cle.pub"
PUB=$(cat "$W/cle.pub")
SEUL=(--option require-sigs true --option trusted-public-keys "$PUB")

# Fermeture d'essai : celle de la Nix de l'hôte (déjà dans le store).
NIXBIN=$(readlink -f "$(command -v nix)")
P=$(echo "$NIXBIN" | cut -d/ -f1-4)
echo "M5 chemin d'essai : $P"
echo "M5 fermeture : $(nix path-info -r "$P" | wc -l) chemins, $(nix path-info -S "$P" | awk '{print $2}') octets"
nix copy "${HORS[@]}" --to "file://$W/cache?compression=xz&secret-key=$W/cle.sec" "$P"
echo "M5 narinfo dans le cache : $(ls "$W/cache"/*.narinfo | wc -l)"
if nix store verify "${HORS[@]}" --store "file://$W/cache" --trusted-public-keys "$PUB" -r "$P"; then
  echo "M5 vérification du cache (contenu et signatures) : OK"
else
  echo "M5 vérification du cache : ÉCHEC (code $?)"
fi
if nix copy "${HORS[@]}" "${SEUL[@]}" --from "file://$W/cache" --to "local?root=$W/sv0" "$P"; then
  echo "M5 substitution dans un store vierge, require-sigs et clé de test seule : OK"
else
  echo "M5 substitution dans un store vierge : ÉCHEC"
fi

# ---------------------------------------------------------------- T1 à T5
# Sur deux chemins sans référence de la fermeture : X (cible) et Y (contenu d'emprunt).
mapfile -t FEUILLES < <(for q in $(nix path-info -r "$P"); do
  [ -z "$(nix-store -q --references "$q" | grep -v -x -F "$q")" ] && echo "$(nix path-info -S "$q" | awk '{print $2}') $q"
done | sort -n | awk '{print $2}' | head -2)
X=${FEUILLES[0]}; Y=${FEUILLES[1]}
echo "T  X = $X ; Y = $Y"
hx() { basename "$1" | cut -c1-32; }

essai() { # essai <nom> <cache> : substitution de X dans un store vierge
  # Cache disque des narinfo vierge à chaque essai : sinon Nix relirait le
  # narinfo d'origine, mémorisé lors de l'écriture du cache, et non l'altéré.
  if XDG_CACHE_HOME="$W/xdg-$1" nix copy "${HORS[@]}" "${SEUL[@]}" --from "file://$2" --to "local?root=$W/sv-$1" --no-recursive "$X" 2> "$W/$1.err"; then
    echo "$1 : ACCEPTÉ"
  else
    echo "$1 : REFUSÉ : $(grep -m1 -i -E 'error|erreur' "$W/$1.err" | cut -c1-220)"
  fi
}
neuf() { # neuf <dossier> [secret] : cache de X et Y
  local q="file://$1?compression=xz"
  [ -n "${2:-}" ] && q="$q&secret-key=$2"
  nix copy "${HORS[@]}" --to "$q" --no-recursive "$X" "$Y"
}
champ() { grep -m1 "^$2: " "$1" | cut -d' ' -f2-; }

# Témoin : cache signé intact.
neuf "$W/c-temoin" "$W/cle.sec"; essai temoin "$W/c-temoin"

# T1 : NarHash de X remplacé par celui de Y, signature d'origine gardée.
neuf "$W/c-t1" "$W/cle.sec"
NX="$W/c-t1/$(hx "$X").narinfo"; NY="$W/c-t1/$(hx "$Y").narinfo"
sed -i "s|^NarHash: .*|NarHash: $(champ "$NY" NarHash)|" "$NX"
essai T1 "$W/c-t1"

# T2 : fichier NAR de X remplacé par celui de Y, narinfo intact.
neuf "$W/c-t2" "$W/cle.sec"
NX="$W/c-t2/$(hx "$X").narinfo"; NY="$W/c-t2/$(hx "$Y").narinfo"
cp -f "$W/c-t2/$(champ "$NY" URL)" "$W/c-t2/$(champ "$NX" URL)"
essai T2 "$W/c-t2"

# T3 : signature d'origine retirée, narinfo re-signé par une clé non approuvée.
neuf "$W/c-t3" "$W/cle.sec"
sed -i '/^Sig: /d' "$W/c-t3/$(hx "$X").narinfo"
nix store sign "${HORS[@]}" --store "file://$W/c-t3" --key-file "$W/autre.sec" "$X"
essai T3 "$W/c-t3"

# T4 : vol de clé simulé : X reçoit le contenu de Y, narinfo réécrit et re-signé avec la clé de test.
neuf "$W/c-t4" "$W/cle.sec"
NX="$W/c-t4/$(hx "$X").narinfo"; NY="$W/c-t4/$(hx "$Y").narinfo"
for f in URL FileHash FileSize NarHash NarSize; do
  sed -i "s|^$f: .*|$f: $(champ "$NY" "$f")|" "$NX"
done
sed -i '/^Sig: /d' "$NX"
nix store sign "${HORS[@]}" --store "file://$W/c-t4" --key-file "$W/cle.sec" "$X"
essai T4 "$W/c-t4"
if [ -e "$W/sv-T4$X" ]; then
  echo "T4 contenu de X dans le store vierge identique à celui de Y : $(diff -r -q "$W/sv-T4$X" "$Y" > /dev/null && echo oui || echo non)"
fi

# T5 : cache sans signature, require-sigs actif.
neuf "$W/c-t5"
essai T5 "$W/c-t5"

echo "fin : $(date -u +%FT%TZ)"
