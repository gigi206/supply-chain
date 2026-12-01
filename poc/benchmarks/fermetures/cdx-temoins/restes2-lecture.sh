#!/usr/bin/env bash
# Restes, deuxième passe, lectures (R0), 01/12/2026 : faits lus pendant le cadrage, relus ici au journal. Lecture seule, hors
# réseau : l'image de Hermeto est lancée sans réseau et sans tirage. Aucun identifiant n'est affiché.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
HM=$HOME/.cache/supply-chain-argo-l3/hermeto/src/hermeto
IMG=233158d87822
GA=$W/generic-auth
T=$W/restes2-lecture; rm -rf "$T"; mkdir -p "$T"
pr() { podman run --rm --network none --pull=never "$@"; }
P=/venv/lib64/python3.12/site-packages

h "R0a : image de Hermeto du poste (la source citée jusqu'ici est la 0.64.0 du corpus)"
echo "  $(podman image inspect $IMG --format '{{index .RepoTags 0}} | {{index .RepoDigests 0}} | créée {{.Created}}')"
echo "  version : $(pr $IMG --version 2>&1 | head -1)"
for f in core/package_managers/generic/main.py core/package_managers/generic/models.py core/package_managers/general.py core/config.py; do
  g=$T/$(echo "$f" | tr / _)
  pr --entrypoint cat $IMG "$P/hermeto/$f" > "$g" 2>&1
  n=$(diff "$HM/$f" "$g" | grep -c '^[<>]')
  if [ "$n" = 0 ]; then echo "  $f : identique à la 0.64.0"; else echo "  $f : $n lignes diffèrent de la 0.64.0"; fi
done
echo "  différences, generic/models.py :"; diff "$HM/core/package_managers/generic/models.py" "$T/core_package_managers_generic_models.py" | sed 's/^/    /'
echo "  différences, general.py :"; diff "$HM/core/package_managers/general.py" "$T/core_package_managers_general.py" | grep '^[<>]' | cut -c1-150 | sed 's/^/    /'
G=$T/core_package_managers_general.py
echo "  image, general.py : $(grep -n 'STATUS_FORCELIST = ' "$G")"
echo "  image, config.py : $(grep -n -B4 'max_retries: int' "$T/core_config.py" | grep -E 'class HttpSettings|max_retries' | tr -s ' ' | tr '\n' ' ')"
echo "  image, general.py, relances de tenacity : $(grep -n 'retry=retry_if_exception_type' "$G" | tr -s ' ' | tr '\n' ' ')"
echo "  image, general.py, relances d'aiohttp_retry : $(grep -n 'attempts=max_retries\|statuses=set(STATUS_FORCELIST)\|ExponentialRetry(' "$G" | tr -s ' ' | tr '\n' ' ')"
echo "  image, generic/main.py, téléchargement : $(grep -n 'async_download_files(\|ssl' "$T/core_package_managers_generic_main.py" | tr -s ' ' | tr '\n' ' ')"
echo "  image, generic/models.py, variables dans les identifiants : $(grep -n 'template.substitute(os.environ)\|Template(' "$T/core_package_managers_generic_models.py" | tr -s ' ' | tr '\n' ' ')"
echo "  Python de l'image : $(pr --entrypoint /venv/bin/python3.12 $IMG -I -c 'import ssl, aiohttp, sys, importlib.util as u; v = ssl.get_default_verify_paths(); print("python", sys.version.split()[0], "| aiohttp", aiohttp.__version__, "|", v.openssl_cafile_env, "sinon", v.openssl_cafile, "| truststore", u.find_spec("truststore") is not None)' 2>&1)"
echo "  aiohttp de l'image, contexte TLS par défaut : $(pr --entrypoint sh $IMG -c "grep -n '_SSL_CONTEXT_VERIFIED = \|def _make_ssl_context\|ssl.create_default_context()' $P/aiohttp/connector.py" 2>&1 | tr -s ' ' | tr '\n' ' ')"

h "R0b : Nix du poste"
echo "  $(nix --version) ; magasin : $(nix store info --json 2>&1)"
echo "  réglages : $(nix config show 2> /dev/null | grep -E '^(trusted-users|netrc-file|download-attempts) ' | tr '\n' ';')"
echo "  /etc/nix/netrc : $(if [ -e /etc/nix/netrc ]; then echo présent; else echo absent; fi)"

h "R0c : fetchurl de nixpkgs, miroirs par empreinte"
echo "  config.nix : $(grep -n -A2 'hashedMirrors = mkOption' "$S/pkgs/top-level/config.nix" | grep -o 'default = .*')"
echo "  all-packages.nix : $(grep -n 'inherit (config) hashedMirrors' "$S/pkgs/top-level/all-packages.nix" | tr -s ' ')"
echo "  default.nix : $(grep -n 'inherit hashedMirrors;\|toFile "mirrors-list"\|"NIX_HASHED_MIRRORS"\|^        mirrorsListFile' "$S/pkgs/build-support/fetchurl/default.nix" | tr -s ' ' | tr '\n' '|')"
echo "  builder.sh :"; awk 'NR==6 || NR==24 || (NR>=36 && NR<=38) || (NR>=44 && NR<=49) || (NR>=101 && NR<=104) || (NR>=117 && NR<=119) || NR==191 || NR==192 || NR==219 || NR==220 { printf "    l. %d : %s\n", NR, $0 }' "$S/pkgs/build-support/fetchurl/builder.sh"

h "R0d : GA5 (identifiants faux par curlOptsList), étape des miroirs"
D5=$(cat "$GA/sorties/ga5.drv")
echo "  $(basename "$D5") : $(nix derivation show "$D5" 2> /dev/null | jq -r '(.derivations // .) | to_entries[0].value.structuredAttrs | "outputHashAlgo \(.outputHashAlgo) | outputHash \(.outputHash) | preferHashedMirrors \(.preferHashedMirrors) | curlOptsList \(.curlOptsList | length) élément(s) | urls \(.urls | join(","))"')"
for m in $(nix derivation show "$D5" 2> /dev/null | jq -r '.. | strings | select(test("^/nix/store/[^/]*-mirrors-list$"))' | sort -u); do
  echo "  liste des miroirs $(basename "$m") : $(grep -o "_mirror_hashedMirrors=.*" "$m")"
done
echo "  journal de GA5 : réponses 401 $(grep -c 'returned error: 401' "$GA/sorties/ga5.log") | lignes « tarballs » $(grep -c tarballs "$GA/sorties/ga5.log") | « cannot download » $(grep -c 'cannot download' "$GA/sorties/ga5.log")"

h "R0e : crochets npm de nixpkgs qui posent NIX_NODEJS_BUILDNPMPACKAGE"
grep -rn 'NIX_NODEJS_BUILDNPMPACKAGE' "$S/pkgs/build-support/node/" | sed "s|$S/||; s/^/  /"
echo "  crochet d'importNpmLock : $(ls "$S"/pkgs/build-support/node/import-npm-lock/hooks/ | tr '\n' ' ') ; mentions de la variable $(grep -c NIX_NODEJS_BUILDNPMPACKAGE "$S"/pkgs/build-support/node/import-npm-lock/hooks/* | awk -F: '{s+=$2} END {print s+0}')"
echo "  unpackFile, source en dossier : $(grep -n 'cp -r --preserve=timestamps' "$S/pkgs/stdenv/generic/setup.sh" | tr -s ' ' | head -3 | tr '\n' ' ')"

h "R0f : builtins.fetchurl accepte name et sha256 (fichier local, essai de forme)"
echo essai > "$T/essai.txt"
echo "  name seul : $(nix eval --impure --raw --expr "builtins.fetchurl { url = \"file://$T/essai.txt\"; name = \"r0f-essai\"; }" 2>&1 | tail -1)"
echo "  name et sha256 : $(nix eval --impure --raw --expr "builtins.fetchurl { url = \"file://$T/essai.txt\"; name = \"r0f-essai-2\"; sha256 = \"$(sha256sum < "$T/essai.txt" | cut -c1-64)\"; }" 2>&1 | tail -1)"
h "fin"
