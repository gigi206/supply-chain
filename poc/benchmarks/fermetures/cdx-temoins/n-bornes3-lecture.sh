#!/usr/bin/env bash
# Bornes restantes, troisième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège.
# Seul accès réseau : trois fichiers source de Nix 2.34.9 (hash.cc, base-n.cc, primops.cc), lus sur raw.githubusercontent.com
# (NixOS/nix, étiquette 2.34.9) comme dans restes3-lecture.sh, gardés dans ~/.cache/supply-chain-argo-l3/nix-src-2.34.9
# (texte, jamais exécuté). Le reste lit le store, l'arbre nixpkgs épinglé et les copies de travail gardées. Rien n'est effacé.
#   L1 : Nix, lecture d'une empreinte SRI (importNpmLock, seconde empreinte du champ integrity) ;
#   L2 : go 1.27.4, client HTTP de la base de sommes et choix de sa base (voie de GR) ;
#   L3 : Nix et stdenv, variables impures d'une sortie fixe et env sous attributs structurés ;
#   L4 : prefetch-npm-deps, --fixup-lockfile, et traces « Fixing lockfile » des journaux NF gardés ;
#   L5 : les proxys altérés du store, dates des entrées du zip (cause des chemins différents) ;
#   L6 : verrou du scénario de NY, empreintes par entrée.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
G=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/cmd/go/internal
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
MODZ=cloud.google.com/go/auth/oauth2adapt/@v/v0.3.1.zip
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }

h "L1 : Nix 2.34.9, lecture d'une empreinte SRI"
B=https://raw.githubusercontent.com/NixOS/nix/2.34.9/src
for f in libutil/hash.cc libutil/base-n.cc libexpr/primops.cc; do
  o=$NS/$(echo "$f" | tr / _)
  curl -sS --fail -o "$o" "$B/$f"; echo "  $f : code $? ; sha256 $(sha256sum < "$o" | cut -c1-64) ; $(wc -l < "$o") lignes"
done
H=$NS/libutil_hash.cc; BN=$NS/libutil_base-n.cc; PR=$NS/libexpr_primops.cc
echo "  hash.cc, parseLowLevel (décodage, puis contrôle de la longueur) :"; num "$H" 145 165
echo "  hash.cc, parseAnyHelper (« : » d'abord, puis « - » = SRI, toujours en base64) :"; num "$H" 188 212
echo "  base-n.cc, base64::decode :"; num "$BN" 87 112
echo "  primops.cc, lecture de outputHash par derivationStrict :"
grep -n 'outputHash\b\|newHashAllowEmpty\|parseAny' "$PR" | head -12 | sed 's/^/    /'
echo "  arbre épinglé, import-npm-lock/default.nix (hash = module.integrity) et fetchurl/default.nix (outputHash = hash) :"
grep -n 'hash = module.integrity' "$S/pkgs/build-support/node/import-npm-lock/default.nix" | sed 's/^/    /'
grep -n -A3 'if hash != "" && (outputHash == ""' "$S/pkgs/build-support/fetchurl/default.nix" | sed 's/^/    /'

h "L2 : go 1.27.4, client de la base de sommes"
echo "  web/http.go :"; num "$G/web/http.go" 39 50
echo "  web/http.go, choix du client sécurisé :"; grep -n 'client = securityPreservingDefaultClient' "$G/web/http.go" | sed 's/^/    /'
echo "  modfetch/sumdb.go, initBase et ReadRemote :"; num "$G/modfetch/sumdb.go" 200 225; num "$G/modfetch/sumdb.go" 155 168
ls /nix/store/*-go-1.27.4/share/go/src/net/http/transport.go > /dev/null 2>&1 && echo "  net/http/transport.go, DefaultTransport :" && grep -n -A3 '^var DefaultTransport' /nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src/net/http/transport.go | sed 's/^/    /'

h "L3 : variables impures d'une sortie fixe, env sous attributs structurés"
NB=$NS/unix_build_derivation-builder.cc
echo "  derivation-builder.cc (sha256 $(sha256sum < "$NB" | cut -c1-16)…), initEnv : env de la dérivation, puis variables impures :"
num "$NB" 1090 1093; num "$NB" 1129 1142
echo "  stdenv/generic/setup.sh, attributs structurés :"; num "$S/pkgs/stdenv/generic/setup.sh" 576 581
echo "  go/module.nix, FOD des modules :"; grep -n '__structuredAttrs = true\|env = finalAttrs.env\|"GOPROXY"' "$S/pkgs/build-support/go/module.nix" | sed 's/^/    /'
echo "  lib/fetchers.nix, proxyImpureEnvVars :"; sed -n '/proxyImpureEnvVars = \[/,/\];/p' "$S/lib/fetchers.nix" | grep '"' | tr -d ' \n'; echo

h "L4 : --fixup-lockfile"
M=$S/pkgs/build-support/node/prefetch-npm-deps/src/main.rs
echo "  prefetch-npm-deps/src/main.rs, fixup_lockfile (v2 et v3) :"; num "$M" 240 265
echo "  main.rs, appel :"; num "$M" 381 397
echo "  npm-config-hook.sh :"; grep -n 'srcLockfile=\|--map-cache\|--fixup-lockfile' "$S/pkgs/build-support/node/build-npm-package/hooks/npm-config-hook.sh" | sed 's/^/    /'
for f in "$W"/n-npm-fetch2/sorties/nf*.log; do
  echo "  journal gardé $(basename "$f") : « Executing npmConfigHook » $(grep -c 'Executing npmConfigHook' "$f") ; « Fixing lockfile » $(grep -c 'Fixing lockfile' "$f")"
done

h "L5 : proxys altérés du store"
for p in /nix/store/*-proxy-altere; do
  t=$(nix path-info --json --json-format 1 "$p" 2> /dev/null | jq -r 'to_entries[0].value.registrationTime')
  echo "  ${p:11:8}… : enregistré à $(date -u -d "@$t" +%T) ; zip sha256 $(sha256sum < "$p/$MODZ" | cut -c1-16)…"
done
python3 -I - "$ANCIEN/$MODZ" /nix/store/*-proxy-altere << 'FIN'
import sys, zipfile
anc = sys.argv[1]
def dates(z): return [i.date_time for i in zipfile.ZipFile(z).infolist()]
print(f"  ancienne sortie : {len(dates(anc))} entrées, dates distinctes {sorted(set(dates(anc)))}")
for p in sys.argv[2:]:
    d = dates(p + "/cloud.google.com/go/auth/oauth2adapt/@v/v0.3.1.zip")
    print(f"  {p[11:19]}… : dates distinctes {sorted(set(d))}")
FIN

h "L6 : verrou du scénario de NY (copie gardée de n-npm-fetch2), empreintes par entrée"
L=$W/n-npm-fetch2/src/package-lock.json
jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // "AUCUNE"' "$L" \
  | awk '{ if ($0 == "AUCUNE") n0++; else if (NF == 2) { n2++; k[$1 ~ /^sha1-/ && $2 ~ /^sha512-/ ? "sha1 puis sha512" : "autre ordre"]++ } else { n1++; a[substr($1, 1, index($1, "-") - 1)]++ } }
         END { printf "  entrées sans integrity %d ; à deux empreintes %d", n0, n2; for (x in k) printf " (%s : %d)", x, k[x];
               printf " ; à une empreinte %d", n1; for (x in a) printf " (%s : %d)", x, a[x]; print "" }'
echo "  entrées : $(jq '[.packages | keys[] | select(. != "")] | length' "$L") ; lockfileVersion $(jq .lockfileVersion "$L") ; lignes du fichier $(wc -l < "$L")"
h "fin"
