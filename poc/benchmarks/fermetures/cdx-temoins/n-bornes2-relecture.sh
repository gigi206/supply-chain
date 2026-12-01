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
h "fin"
