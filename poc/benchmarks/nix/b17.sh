#!/usr/bin/env bash
# Jalon B17 (27/11/2026) : construire web, app et image de b15 depuis un commit, et écrire la provenance SLSA v1 pendant le
# même passage (« Provenance automatique »). Prédictions : resultats/b17-predictions.md.
# Refus sans rien construire : arbre git non propre, script différent de sa version au commit HEAD, journal déjà présent.
# Store neuf ~/.cache/supply-chain-poc/nix-b17/racine ; seul substitut : une VUE de cache-openbao (liens symboliques) sans
# les narinfo des sorties demandées, qui sont donc construites ici. Provenance écrite SEULEMENT si nix build a réussi.
# Journal écrit hors du dépôt pendant le passage (le dépôt doit rester propre), copié dans resultats/ à la fin.
# TEMOIN=echec : web avec --max-jobs 0 (nix build échoue sans rien construire, aucune provenance) ; journal resultats/b17-temoin-echec.log.
# Lancement (construction longue, survit à la session) :
#   systemd-run --user --unit nix-b17 --collect --same-dir -E PATH="$PATH" -E HOME="$HOME" poc/benchmarks/nix/b17.sh
set -uo pipefail
export LC_ALL=C
ICI=$(cd "$(dirname "$0")" && pwd)
DEPOT=$(git -C "$ICI" rev-parse --show-toplevel)
REL=${ICI#"$DEPOT"/}
NOM=${NOM:-b17}; DOSSIER=${DOSSIER:-b15}; read -r -a ATTRS <<<"${CIBLES_B17:-web app image}"   # B18 : DOSSIER=b18 NOM=b18 ; B21 : CIBLES_B17=traefik
EXTRA=()
[ "${TEMOIN:-}" = echec ] && { NOM=b17-temoin-echec; ATTRS=(web); EXTRA=(--max-jobs 0); }
W=$HOME/.cache/supply-chain-poc/nix-$NOM
L=$ICI/resultats/$NOM.log
CACHE=$HOME/.cache/supply-chain-poc/nix-cache/cache-openbao
PUB=$(cat "$ICI/cache/cle-publique-openbao.txt")
REFUS() { echo "REFUS : $*"; exit 1; }

# Refus d'avance (avant tout fichier) : arbre propre, script identique au commit, journal absent.
[ -z "$(git -C "$DEPOT" status --porcelain)" ] || REFUS "arbre git non propre ($(git -C "$DEPOT" status --porcelain | wc -l) entrée(s)) : rien n'est construit"
REV=$(git -C "$DEPOT" rev-parse HEAD)
BLOB=$(git -C "$DEPOT" rev-parse "$REV:$REL/b17.sh")
[ "$(git -C "$DEPOT" hash-object "$ICI/b17.sh")" = "$BLOB" ] || REFUS "b17.sh diffère de sa version au commit $REV"
[ ! -e "$L" ] || REFUS "journal déjà présent : ${L#"$DEPOT"/}"
[ ! -e "$W" ] || REFUS "$W existe déjà (store neuf exigé)"
mkdir -p "$W/build" "$W/xdg" "$W/vue"
J=$W/$NOM.log
exec > "$J" 2>&1
export XDG_CACHE_HOME=$W/xdg
R=$W/racine; S="local?root=$R"
REF="git+file://$DEPOT?rev=$REV&dir=$REL/$DOSSIER"
echo "début : $(date -u +%FT%TZ) ; b17.sh blob $BLOB ; commit $REV ; attributs ${ATTRS[*]} ; invocation ${INVOCATION_ID:-aucune}"
nix --version; df -h "$HOME" | tail -1

echo "## E1 : évaluation depuis le commit"
declare -A SORTIE DRV
for a in "${ATTRS[@]}"; do
  SORTIE[$a]=$(nix eval --raw "$REF#$a.outPath" 2> "$W/eval-$a.err") || { echo "     $a : ÉVALUATION EN ÉCHEC : $(grep -m1 error "$W/eval-$a.err" | cut -c1-200)"; echo "AUCUNE PROVENANCE (évaluation en échec)"; echo "fin : $(date -u +%FT%TZ)"; cp "$J" "$L"; exit 1; }
  DRV[$a]=$(nix eval --raw "$REF#$a.drvPath")
  echo "     $a : ${SORTIE[$a]} (${DRV[$a]##*/})"
done

echo "## E2 : vue du cache sans les sorties demandées"
ln -s "$CACHE/nar" "$W/vue/nar"; cp "$CACHE/nix-cache-info" "$W/vue/"
for f in "$CACHE"/*.narinfo; do ln -s "$f" "$W/vue/${f##*/}"; done
for a in "${ATTRS[@]}"; do h=${SORTIE[$a]:11:32}   # B19 : n'annoncer « exclu » que pour un narinfo réellement présent
  if [ -e "$W/vue/$h.narinfo" ]; then rm -f -- "$W/vue/$h.narinfo"; echo "     exclu : $h.narinfo ($a)"; else echo "     absent du cache : $h.narinfo ($a)"; fi
done
echo "     vue : $(ls "$W/vue"/*.narinfo | wc -l) narinfo (cache : $(ls "$CACHE"/*.narinfo | wc -l))"

OPTS=(--store "$S" --option substituters "file://$W/vue" --option trusted-public-keys "$PUB" --option require-sigs true
      --option sandbox true --option sandbox-fallback false --option build-dir "$W/build" --option hashed-mirrors "" --keep-going "${EXTRA[@]}")
CIBLES=(); for a in "${ATTRS[@]}"; do CIBLES+=("$REF#$a"); done   # pas de ${…/#/…} : « & » de l'URL serait remplacé (bash 5.2)
echo "## E3 : construction"
nix build "${OPTS[@]}" --dry-run "${CIBLES[@]}" 2>&1 | grep -E 'will be (built|fetched)' || true
DEBUT=$(date -u +%FT%TZ); t0=$(date +%s)
if nix build "${OPTS[@]}" --no-link -L "${CIBLES[@]}" > /dev/null 2> "$W/build.log"; then
  FIN=$(date -u +%FT%TZ); echo "     RÉUSSIE : $DEBUT → $FIN, $(( $(date +%s) - t0 )) s"
else
  FIN=$(date -u +%FT%TZ); echo "     ÉCHEC : $DEBUT → $FIN, $(( $(date +%s) - t0 )) s"
  grep -E "error:|failed with exit code" "$W/build.log" | head -10
  echo "AUCUNE PROVENANCE (construction en échec)"; echo "fin : $(date -u +%FT%TZ)"; cp "$J" "$L"; exit 1
fi
echo "     miroir tarballs.nixos.org : $(grep -c 'tarballs.nixos.org' "$W/build.log" || true) ligne(s)"

echo "## E4 : comparaison avec les NarHash publiés dans cache-openbao"
for a in "${ATTRS[@]}"; do
  p=${SORTIE[$a]}; n=$(nix path-info --store "$S" --json --json-format 1 "$p" | jq -r '.[].narHash')
  if [ -e "$CACHE/${p:11:32}.narinfo" ]; then
    c=$(sed -n 's/^NarHash: //p' "$CACHE/${p:11:32}.narinfo"); c=$(nix hash convert --to sri --hash-algo sha256 "${c#sha256:}" 2>/dev/null || echo "?")
    echo "     $a : $n ; cache $c ; $( [ "$n" = "$c" ] && echo IDENTIQUE || echo DIFFÉRENT)"
  else echo "     $a : $n ; absent du cache (chemin nouveau)"; fi
done

echo "## E5 : provenance"
SORTIES_JSON=$(for a in "${ATTRS[@]}"; do jq -n --arg a "$a" --arg p "${SORTIE[$a]}" '{($a): $p}'; done | jq -s 'add')
DRVS_JSON=$(for a in "${ATTRS[@]}"; do echo "${DRV[$a]}"; done | jq -R . | jq -s .)
jq -n --arg store "$S" --arg racine "$R" --argjson sorties "$SORTIES_JSON" --argjson drvs "$DRVS_JSON" --arg rev "$REV" --arg dir "$REL/$DOSSIER" \
   --arg blob "$BLOB" --argjson opts "$(printf '%s\n' "${OPTS[@]}" | sed "s|$HOME|~|g" | jq -R . | jq -s .)" --arg debut "$DEBUT" --arg fin "$FIN" \
   --arg inv "${INVOCATION_ID:-aucune}" --arg nixv "$(nix --version | awk '{print $3}')" --argjson meta "$(nix flake metadata --json "$REF")" \
   --arg cle "${PUB%%:*}" --arg subst "file://~/.cache/supply-chain-poc/nix-cache/cache-openbao (vue sans les sorties)" \
   --arg refsc "git+file:<dépôt>?rev=$REV&dir=$REL/$DOSSIER" \
   '{store:$store, racine:$racine, sorties:$sorties, derivations:$drvs, rev:$rev, dir:$dir, scriptBlob:$blob, options:$opts,
     debut:$debut, fin:$fin, invocation:$inv, nixVersion:$nixv, flakeMetadata:$meta, cleCache:$cle, substitut:$subst, flakeRefSansChemin:$refsc}' > "$W/faits.json"
P=$W/$NOM-provenance.enonce.json
python3 -I "$ICI/b17-provenance.py" "$W/faits.json" "$P"

echo "## E6 : contrôles de la provenance"
echo "     taille $(wc -c < "$P") octets, sha256 $(sha256sum < "$P" | cut -c1-16)…"
jq -r '.subject[] | "\(.digest.sha256 // "-") \(.annotations.nixStorePath)\(.name | sub("^[^/]*"; ""))"' "$P" | while read -r h f; do
  [ "$h" = - ] && { echo "     sujet $f : sans sha256 (dossier)"; continue; }
  [ "$(sha256sum < "$R$f" | cut -c1-64)" = "$h" ] && echo "     sujet ${f##*/} : sha256 égal au fichier" || echo "KO   sujet ${f##*/} : sha256 DIFFÉRENT du fichier"
done
for c in .predicate.buildDefinition.buildType .predicate.buildDefinition.externalParameters .predicate.runDetails.builder.id; do
  [ "$(jq -c "$c // empty" "$P")" != "" ] && [ "$(jq -c "$c" "$P")" != '{}' ] && echo "     $c : présent" || echo "KO   $c : absent ou vide"
done
nf=$(nix derivation show --store "$S" -r "${DRV[@]}" | jq '[(.derivations // .)[] | select(.outputs.out.hash != null)] | length')
ns=$(jq '[.predicate.buildDefinition.resolvedDependencies[] | select(.annotations.nixHashMode != null)] | length' "$P")
echo "     FOD de la fermeture : $nf ; sources listées : $ns ; $( [ "$nf" = "$ns" ] && echo ÉGAL || echo "KO DIFFÉRENT")"
echo "     heures : $(jq -r '.predicate.runDetails.metadata | "\(.startedOn) → \(.finishedOn) ; invocation \(.invocationId)"' "$P")"
mkdir -p "$ICI/resultats"; cp "$P" "$ICI/resultats/$NOM-provenance.enonce.json"
echo "fin : $(date -u +%FT%TZ)"
cp "$J" "$L"
