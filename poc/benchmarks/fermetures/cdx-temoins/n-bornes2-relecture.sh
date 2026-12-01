#!/usr/bin/env bash
# Bornes restantes, relecture (01/12/2026), en lecture seule, sans prédiction : ce que laissent dans le store les FOD dont
# l'empreinte ne concorde pas (GA, et les essais à empreinte fausse dont le constructeur aboutit), la source de Nix qui
# l'explique, et l'origine des empreintes SHA-512 de NF1e et NF2e. Aucun réseau : la source de Nix 2.34.9 est celle déjà
# relevée dans ~/.cache/supply-chain-argo-l3/nix-src-2.34.9 (restes, cinquième et sixième passes). Rien n'est effacé.
source "$(dirname "$0")/commun.sh"
VH=$(cat "$F/test2-temoins/pv-vendorHash.txt")
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9/unix_build_derivation-builder.cc
NPX=/nix/store/p8smj3p22cslfwgmi24zywy7m55x7wp9-3z7ka1xvh8cpn0f6l9papjb5lskdbkns-source/pkgs/build-support/node
etat() { # chemin -> présent/absent, valide/invalide, taille apparente
  local p=$1 v
  if nix path-info "$p" > /dev/null 2>&1; then v=valide; else v=invalide; fi
  if [ -e "$p" ]; then echo "présent, $v, $(du -s --apparent-size -BM "$p" 2> /dev/null | cut -f1)"; else echo "absent, $v"; fi
}
fixe() { nix-store --print-fixed-path --recursive sha256 "$1" "$2" 2> /dev/null; } # empreinte nom -> chemin

h "R1 : store, sorties fixes de gomod (nom, empreinte demandée, empreinte obtenue)"
echo "  auto-optimise-store : $(nix config show auto-optimise-store 2> /dev/null)"
GA_GOT=$(empreinte_obtenue "$W/n-gosum3/sorties/ga.log")
for e in "gs1 $VH -" "gr $FAUX $VH" "gc1 $FAUX $VH" "gc2 $FAUX $VH" "gc3 $FAUX $VH" "ga $VH $GA_GOT" "gm $FAUX -" "gb $FAUX -" "gas $FAUX -"; do
  set -- $e; n=cdx-temoin-n-gosum-$1-go-modules
  a=$(fixe "$2" "$n"); echo "  $1 : demandé $a : $(etat "$a")"
  [ "$3" != - ] && { b=$(fixe "$3" "$n"); echo "  $1 : obtenu  $b : $(etat "$b")"; }
done
echo "  GA, .ziphash du module dans le chemin demandé : $(cat "$(fixe "$VH" cdx-temoin-n-gosum-ga-go-modules)/cloud.google.com/go/auth/oauth2adapt/@v/v0.3.1.ziphash" 2> /dev/null)"
echo "  GA, .ziphash du module dans le chemin obtenu : $(cat "$(fixe "$GA_GOT" cdx-temoin-n-gosum-ga-go-modules)/cloud.google.com/go/auth/oauth2adapt/@v/v0.3.1.ziphash" 2> /dev/null)"
L=()
for n in gr gc1 gc2 gc3 ga; do for x in "$FAUX" "$VH" "$GA_GOT"; do p=$(fixe "$x" "cdx-temoin-n-gosum-$n-go-modules"); [ -e "$p" ] && L+=("$p"); done; done
echo "  chemins présents de gr, gc1, gc2, gc3 et ga : ${#L[@]} ; place occupée ensemble (liens durs comptés une fois) : $(du -sc -BM "${L[@]}" 2> /dev/null | tail -1 | cut -f1)"

h "R2 : store, fetchNpmDeps de NF0"
NH=$(empreinte_obtenue "$W/n-npm-fetch2/sorties/nf0.log"); nd=cdx-temoin-npm-fetch-0-npm-deps
a=$(fixe "$FAUX" "$nd"); b=$(fixe "$NH" "$nd")
echo "  demandé $a : $(etat "$a")"; echo "  obtenu  $b : $(etat "$b")"
D1=$(grep -o 'nf1 : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch2-1.log" | awk '{print $3}')
echo "  entrée npm-deps de la dérivation de NF1 : $(nix-store -q --references "$D1" | grep -- '-npm-deps.drv$' | xargs -r nix-store -q --outputs | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|') ; égale au chemin obtenu par NF0 : $(nix-store -q --references "$D1" | grep -- '-npm-deps.drv$' | xargs -r nix-store -q --outputs | grep -qx "$b" && echo oui || echo NON)"

h "R3 : source de Nix 2.34.9, derivation-builder.cc (sha256 $(sha256sum < "$NS" | cut -c1-16)…)"
for r in 1794,1803 1846,1851 1937,1948 1957,1960; do echo "  -- l. ${r/,/ à }"; sed -n "${r}p" "$NS" | sed 's/^/  | /'; done

h "R4 : NF, origine des SHA-512"
SRCL=$W/n-npm-fetch2/src/package-lock.json
echo "  verrou du projet, integrity par algorithme (nom@version distincts) :"
jq -r '.packages | to_entries[] | select(.key != "") | select(.value.integrity) | "\(.key | sub(".*node_modules/"; ""))@\(.value.version) \(.value.integrity | sub("-.*"; ""))"' "$SRCL" | sort -u | awk '{print $2}' | sort | uniq -c | sed 's/^/    /'
echo "  cache de NF0 ($b), entrées de l'index par algorithme :"
find "$b" -path '*index-v5*' -type f -print0 2> /dev/null | xargs -0 -r cat | grep -o '"integrity":"[a-z0-9]*-' | sort | uniq -c | sed 's/^/    /'
for e in nf1 nf1e nf2e; do
  p=$(grep -A1 "\] $e : vraie" "$F/resultats/cdx-temoin-n-npm-fetch2-1.log" | grep -o '/nix/store/[^ ]*' | head -1)
  echo "  $e : npm ls, integrity par algorithme (nom@version distincts) :"
  jq -r '.. | objects | select(.integrity) | "\(.name)@\(.version) \(.integrity | sub("-.*"; ""))"' "$p/constat/npm-ls.json" | sort -u | awk '{print $2}' | sort | uniq -c | sed 's/^/    /'
done
echo "  prefetch-npm-deps : choix de l'empreinte (parse/lock.rs, l. 155 à 157 et 198 et 199 ; parse/mod.rs, l. 172 à 178 ; cacache.rs, l. 67 à 83)"
sed -n '155,157p;198,199p' "$NPX/prefetch-npm-deps/src/parse/lock.rs" | sed 's/^/  | /'
sed -n '172,178p' "$NPX/prefetch-npm-deps/src/parse/mod.rs" | sed 's/^/  | /'
sed -n '67,83p' "$NPX/prefetch-npm-deps/src/cacache.rs" | sed 's/^/  | /'
echo "  crochet : $(grep -n 'fixup-lockfile\|export NIX_NODEJS' "$NPX/build-npm-package/hooks/npm-config-hook.sh" | tr '\n' ' ')"

# (ajouté après le journal -1 : les comptes « par algorithme » de R4, comme ceux des bornes des cases N, ne lisent que la
#  première empreinte de chaque champ integrity ; un champ peut en porter plusieurs, séparées par des espaces)
h "R5 : verrou du projet de NF et NY, champs integrity comptés empreinte par empreinte"
echo "  nom@version distincts, par nombre d'empreintes dans le champ et par algorithmes présents :"
jq -r '.packages | to_entries[] | select(.key != "") | select(.value.integrity) | "\(.key | sub(".*node_modules/"; ""))@\(.value.version)\t\(.value.integrity)"' "$SRCL" | sort -u \
  | awk -F'\t' '{n = split($2, t, " "); a = ""; for (i = 1; i <= n; i++) { sub(/-.*/, "", t[i]); a = a (i > 1 ? "+" : "") t[i] } print n " empreinte(s) : " a}' | sort | uniq -c | sed 's/^/    /'
u=$(jq -r '.packages | to_entries[] | select(.key != "") | select(.value.integrity | startswith("sha1")) | .value.resolved' "$SRCL" | head -1)
echo "  exemple : $(jq -r --arg u "$u" '.packages[] | select(.resolved == $u) | "\(.resolved) : \(.integrity | gsub("(?<a>sha[0-9]+-)[^ ]*"; "\(.a)…"))"' "$SRCL" | head -1)"
echo "  même adresse dans l'index du cache de NF0 : $(find "$b" -path '*index-v5*' -type f -print0 | xargs -0 grep -h -o "\"key\":\"make-fetch-happen:request-cache:$u\",\"integrity\":\"sha[0-9]*-" | sed 's/.*"integrity":"//' | sort | uniq -c | tr '\n' ' ')"

# (ajouté après la relecture du conseiller, journal -3 : qui a construit les chemins valides ; l'arbre nixpkgs lu est-il
#  celui de 9de57ddb (évaluation du flake épinglé, depuis le cache de Nix ou GitHub) ; quelle empreinte fixent les archives de NY)
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
h "R6 : dériveurs des chemins valides"
D0=$(grep -o 'NF0 : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-npm-fetch2-1.log" | head -1 | awk '{print $3}')
echo "  dérivation de NF0 (journal n-npm-fetch2-1) : $D0" | court
echo "  dérivation de NF1 (même journal) : $D1" | court
echo "  NF0, chemin obtenu $b : dériveur $(nix-store -q --deriver "$b")" | court
echo "  nf1.log, lignes « building » d'une dérivation npm-deps : $(grep -c "building '/nix/store/[a-z0-9]*-[^']*npm-deps.drv'" "$W/n-npm-fetch2/sorties/nf1.log")"
DGA=$(grep -o 'ga : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-gosum3-2.log" | head -1 | awk '{print $3}')
echo "  dérivation de GA (journal n-gosum3-2) : $DGA" | court
for n in "ga $GA_GOT" "gr $VH" "gc1 $VH" "gc2 $VH" "gc3 $VH"; do
  set -- $n; p=$(fixe "$2" "cdx-temoin-n-gosum-$1-go-modules"); echo "  $1, chemin obtenu $p : dériveur $(nix-store -q --deriver "$p")" | court
done
h "R7 : arbre nixpkgs lu face au flake épinglé"
o=$(nix eval --raw --expr '(builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888").outPath' 2> "$W/n-bornes2-r7.err")
echo "  outPath de 9de57ddb : $o ; égal à l'arbre lu (p8smj3p2…) : $([ "$o" = "${NPX%/pkgs/build-support/node}" ] && echo oui || echo NON)"
h "R8 : archives de NY, empreinte fixée par importNpmLock"
DNY=$(grep -o 'ny1 : /nix/store/[^ ]*' "$F/resultats/cdx-temoin-n-npm-registre-1.log" | head -1 | awk '{print $3}')
echo "  dérivation de NY1 (journal n-npm-registre-1) : $DNY" | court
mapfile -t TG < <(nix-store -qR "$DNY" | grep -E '\.tgz\.drv$')
echo "  dérivations d'archive dans sa fermeture : ${#TG[@]}"
# (journal -3 : jq relevait aussi les entrées, où outputs est une liste ; seules les dérivations, où c'est un objet, sont lues)
for d in "${TG[@]}"; do echo "$(nix derivation show "$d" 2> /dev/null | jq -r '.. | objects | select(.outputs | type == "object") | .outputs.out.hash // empty' | head -1) $d"; done > "$W/n-bornes2-r8.txt"
awk '{sub(/-.*/, "", $1); print $1}' "$W/n-bornes2-r8.txt" | sort | uniq -c | sed 's/^/    algorithme fixé : /'
awk '$1 !~ /^(sha1|sha512)-/ {print $2}' "$W/n-bornes2-r8.txt" | sed -E 's|^/nix/store/[a-z0-9]{32}-|    autre algorithme : |'
echo "  import-npm-lock/default.nix, l. 52 à 58 :"; sed -n '52,58p' "$NPX/import-npm-lock/default.nix" | sed 's/^/  | /'
echo "  fetchurl/default.nix, l. 243 à 247 :"; sed -n '243,247p' "${NPX%/node}/fetchurl/default.nix" | sed 's/^/  | /'
# (ajouté après le journal -3 : R7 montre que l'arbre lu n'est pas celui de 9de57ddb ; les fichiers cités sont comparés)
h "R9 : fichiers nixpkgs cités, arbre lu face à l'arbre de 9de57ddb"
A=${NPX%/pkgs/build-support/node}
if [ -n "$o" ] && [ -d "$o" ]; then
  for f in pkgs/build-support/go/module.nix lib/fetchers.nix pkgs/build-support/fetchurl/default.nix \
    pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh pkgs/build-support/node/import-npm-lock/default.nix \
    pkgs/build-support/node/prefetch-npm-deps/src/main.rs pkgs/build-support/node/prefetch-npm-deps/src/cacache.rs \
    pkgs/build-support/node/prefetch-npm-deps/src/parse/lock.rs pkgs/build-support/node/prefetch-npm-deps/src/parse/mod.rs; do
    echo "  $(cmp -s "$A/$f" "$o/$f" && echo identique || echo DIFFÉRENT) : $f"
  done
else echo "  arbre de 9de57ddb non obtenu : comparaison impossible"; fi
h "fin"
