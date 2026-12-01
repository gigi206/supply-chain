#!/usr/bin/env bash
# Compléments des restes (01/12/2026), après les journaux generic-auth 1-2 et sbomnix-flake-1 ; prédictions commitées avant.
#   RC1 : clés du miroir tarballs.nixos.org (copy-tarballs.pl de nixpkgs 9de57ddb), et HEAD sous les autres formes de somme ;
#   RC2 : témoin positif du repli par empreinte, avec une somme ancienne (source de hello 2.10), si le miroir l'a ;
#   RC3 : filtre de sbomnix sur les noms qui ressemblent à une archive (artifacts.py) ;
#   SM2 bis : la licence posée par le témoin, sur un fichier nommé sans extension et exposé sous l'attribut is-number.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
SX=/nix/store/dmijapikdxjyymgc3zw0f937m3c16ndn-sbomnix-1.10.0/bin/sbomnix
P=$(dirname "$SX")/../lib/python3.14/site-packages/sbomnix
NB=$(dirname "$(readlink -f "$(command -v nix)")")
T=$W/restes-complements; O=$T/sorties
chmod -R u+w "$T" 2> /dev/null; rm -rf "$T"; mkdir -p "$O"
E=$D/generic-auth.nix; JN=$W/generic-auth/generic_file_not_reachable.json

h "RC1 : clés du miroir (K) et HEAD sous les formes base16 et base32"
grep -n 'redirect "sha256\|my \$sha256_32 =\|my \$sha256_16 =\|mainKey =' "$S/maintainers/scripts/copy-tarballs.pl" | sed 's/^/  /'
HELLO=$(grep -o 'sha256-[A-Za-z0-9+/=]*' "$S/pkgs/by-name/he/hello/package.nix" | head -1)
SIX=sha256:$(jq -r '.artifacts[0].checksum | sub("^sha256:"; "")' "$W/generic-auth/generic_e2e_basic_auth.json")
for k in "$HELLO" "$SIX"; do
  for f in base16 nix32; do
    v=$(nix hash convert --hash-algo sha256 --to $f "$k"); echo "  $k en $f : HEAD https://tarballs.nixos.org/sha256/$v -> HTTP $(curl -s -o /dev/null --head --max-time 30 -w '%{http_code}' "https://tarballs.nixos.org/sha256/$v")"
  done
done

h "RC2 : somme de la source de hello 2.10 (nix32 0ssi1wpa…, ancienne somme de nixpkgs), URL injoignable du corpus"
H10=0ssi1wpaf7plaswqqjwigppsg5fyh99vdlb9kzl7c9lng89ndq1i
X10=$(nix hash convert --hash-algo sha256 --from nix32 --to base16 "$H10" 2> /dev/null)
c=$(curl -s -o /dev/null --head --max-time 30 -w '%{http_code}' "https://tarballs.nixos.org/sha256/$X10"); echo "  HEAD base16 $X10 -> HTTP $c"
if [ "$c" = 200 ] || [ "${c#3}" != "$c" ]; then
  x="(builtins.head (import $E { verrou = \"$JN\"; mode = \"aucune\"; prefixe = \"rc2\"; somme = \"sha256:$X10\"; }).fichiers)"
  R=$(nix build -L --impure --no-link --print-out-paths --expr "$x" 2> "$O/rc2.log"); echo "  rc2 : code $? ; sortie ${R:-aucune}"
  grep -iE 'trying|error|curl: \(|cannot download' "$O/rc2.log" | cut -c1-200 | sed 's/^/    /'
  if [ -n "$R" ]; then
    echo "    sha256 de la sortie $(sha256sum < "$R" | cut -c1-64) ; attendu $X10 ; deux premiers octets $(head -c 2 "$R" | od -An -tx1 | tr -s ' ')"
    d=$(nix eval --impure --raw --expr "$x.drvPath"); c2=$T/sx.home; mkdir -p "$c2"
    (cd "$c2" && env -i HOME="$c2" XDG_CACHE_HOME="$c2/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 "$SX" --cdx "$O/rc2.cdx.json" "$R" > "$O/rc2-sx.log" 2>&1)
    echo "    sbomnix : code $? ; nix:fetch_url $(jq -r '[.. | objects | select(.name? == "nix:fetch_url") | .value] | unique | join(" ")' "$O/rc2.cdx.json" 2> /dev/null)"
  fi
else
  echo "  le miroir n'a pas cette somme : RC2 non lancé"
fi

h "RC3 : filtre des noms d'archive dans sbomnix (K)"
grep -n '_SOURCE_ARCHIVE_RE = \|r"\[.\](?:tgz\|def is_non_package_artifact_name' "$P/artifacts.py" | sed 's/^/  /'
grep -n 'if _is_non_package_artifact(component):' "$P/package_meta.py" | sed 's/^/  /'
for n in is-number-7.0.0.tgz is-number-7.0.0 ant.jar ant-launcher.jar six-1.17.0-py2.py3-none-any.whl; do
  echo "  $n : écarté $("$(head -1 "$(dirname "$SX")/.sbomnix-wrapped" | sed 's/^#!//')" -I -c 'import sys; sys.path.insert(0, sys.argv[2]); from sbomnix.artifacts import is_non_package_artifact_name as f; print(f(sys.argv[1]))' "$n" "$P/.." 2>&1 | tail -1)"
done

h "SM2 bis : flake, fichier nommé sans extension, licence posée par le témoin, attribut is-number"
F=$T/flake-paquet; mkdir -p "$F"
cp "$D/generic-flake.nix" "$F/flake.nix"; cp "$W/generic/generic_e2e.json" "$F/verrou.json"; echo '{ "meta": true, "nomPaquet": true }' > "$F/parametres.json"
r=$(nix build --no-link --print-out-paths "path:$F#tout" 2> "$O/construire-paquet.log"); echo "  flake : code $? ; $r"
echo "  attribut is-number : $(nix eval --raw "path:$F#is-number.name" 2> /dev/null) ; drv $(nix eval --raw "path:$F#is-number.drvPath" 2> /dev/null) ; licence lue par nix eval $(nix eval --json "path:$F#is-number.meta.license.spdxId" 2> /dev/null) ; sortie sha256 $(sha256sum < "$(nix eval --raw "path:$F#is-number.outPath" 2> /dev/null)" 2> /dev/null | cut -c1-64)"
c=$T/sm2b.home; mkdir -p "$c"
(cd "$c" && env -i HOME="$c" XDG_CACHE_HOME="$c/.cache" PATH="$NB:/usr/bin:/bin" NIX_REMOTE=daemon LC_ALL=C.UTF-8 \
   "$SX" --cdx "$O/sm2b.cdx.json" --spdx "$O/sm2b.spdx.json" "path:$F#tout" > "$O/sm2b.log" 2>&1)
echo "  sm2b : code $? ; $(stats "$O/sm2b.cdx.json" 2> /dev/null)"
grep -iE 'meta|licen|matched' "$O/sm2b.log" | sed -E 's/^[0-9: ,.-]+//' | sort | uniq -c | head -5 | cut -c1-200 | sed 's/^/    /'
jq -r '[.metadata.component] + (.components // []) | .[] | "    \(.type) | \(.name)@\(.version // "") | \(.purl // "sans purl") | licences \([.licenses[]? | .license.id // .license.name // .expression] | join(",")) | url \([.properties[]? | select(.name == "nix:fetch_url") | .value] | join(","))"' "$O/sm2b.cdx.json" 2> /dev/null
echo "  licences dans le SPDX : $(jq -r '[.packages[]? | "\(.name)=\(.licenseDeclared // "")/\(.licenseConcluded // "")"] | join(" ")' "$O/sm2b.spdx.json" 2> /dev/null)"
h "fin"
