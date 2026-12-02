# Bornes restantes, troisième passe (01/12/2026) : la FOD fetchNpmDeps de NV0 (npm-fetch.nix, sans changement), avec deux
# changements seulement :
#   - un nom propre à l'essai ;
#   - un crochet preBuild qui exporte HTTPS_PROXY et https_proxy vers le proxy de banc (proxy-journal.py), puis relève
#     dans le shell les variables de proxy (lignes « nv-proxy: », sur le modèle de « gs-proxy: » de n-gosum.nix).
# Le crochet est nécessaire : sans attributs structurés, Nix pose l'environnement de la dérivation, puis remet chaque nom de
# impureEnvVars (dont HTTPS_PROXY) à la valeur du démon, ou à vide (journal n-bornes3-lecture-1, L3). Un attribut de la
# dérivation ne survivrait donc pas ; un export dans le crochet, joué après, si.
# (ajouté le 02/12/2026 pour la neuvième passe : versionRecup, s'il est donné, remplace NPM_FETCHER_VERSION de l'env de la
#  FOD, seule trace de fetcherVersion dans fetchNpmDeps (prefetch-npm-deps/default.nix, l. 305 à 317, lecture L16 de
#  n-bornes10-lecture-3). null, la valeur par défaut, ne change pas la dérivation)
{ src, npmDepsHash, nom, proxy, versionRecup ? null }:
let
  deps = (import ./npm-fetch.nix { inherit src npmDepsHash; }).deps;
in
deps.overrideAttrs (o: {
  name = "cdx-temoin-n-npm-${nom}-npm-deps";
} // (if versionRecup == null then { } else {
  env = o.env // { NPM_FETCHER_VERSION = toString versionRecup; };
}) // {
  preBuild = ''
    export HTTPS_PROXY=${proxy} https_proxy=${proxy}
    for v in HTTPS_PROXY https_proxy HTTP_PROXY http_proxy ALL_PROXY all_proxy NO_PROXY no_proxy; do
      if [ -z "''${!v+x}" ]; then echo "nv-proxy: $v absente"
      else x=''${!v}
        if [ -z "$x" ]; then echo "nv-proxy: $v définie, vide"
        elif [[ "$x" =~ ^http://127\.0\.0\.1:[0-9]+$ ]]; then echo "nv-proxy: $v=$x"
        else echo "nv-proxy: $v définie, ''${#x} caractères"; fi
      fi
    done
  '' + (o.preBuild or "");
})
