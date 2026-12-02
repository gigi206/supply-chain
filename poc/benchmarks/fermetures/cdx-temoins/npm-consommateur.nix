# Bornes restantes, sixième passe (01/12/2026) : consommateur npm d'une FOD de dépendances. C'est la dérivation modules de
# npm-fetch.nix (buildNpmPackage, crochet de configuration par défaut, npm ci hors ligne, cache rendu écrivable comme dans
# npm-construction.nix), sous un nom propre à l'essai ; la phase d'installation est celle de npm-fetch.nix (copie de
# node_modules).
#   depsHash = null : npmDeps reste la FOD de npm-fetch.nix sous npmDepsHash ;
#   depsHash donné  : npmDeps est remplacé par la FOD de npm-fetch-proxy.nix sous cette empreinte, ce nom (depsNom) et ce
#                     proxy. Le consommateur prend donc ce chemin-là, et non une FOD de son propre nom.
# buildNpmPackage reçoit npmDeps en argument et le passe tel quel à la dérivation (default.nix, l. 58 et 90, lecture L1 de
# n-bornes7-lecture-1) ; le crochet ne lit que la variable $npmDeps.
# (ajouté le 01/12/2026 pour la huitième passe : journalComplet = true pose npm_config_loglevel=silly et un crochet
#  failureHook, joué par stdenv sur un échec (exitHandler), qui écrit dans le journal de construction chaque fichier
#  $npm_config_cache/_logs/*.log, ligne par ligne, préfixé par « npm-journal: », après une ligne
#  « npm-journal-fichier: <nom> <n> lignes ». false, la valeur par défaut, ne change pas la dérivation)
# (ajouté le 02/12/2026 pour la neuvième passe : versionRecup, s'il est donné, est passé à npm-fetch-proxy.nix et pose
#  NIX_NPM_FETCHER_VERSION de l'env du consommateur, que buildNpmPackage tire de npmDepsFetcherVersion (default.nix, l. 92
#  à 94) et que le crochet compare au fichier .fetcher-version de npmDeps (npm-config-hook.sh, l. 31 à 43, lecture L13 de
#  n-bornes10-lecture-3). null, la valeur par défaut, ne change pas la dérivation)
{ src, npmDepsHash, nom, depsHash ? null, depsNom ? null, proxy ? null, journalComplet ? false, versionRecup ? null }:
let
  base = (import ./npm-fetch.nix { inherit src npmDepsHash; cacheEcrivable = true; }).modules;
in
base.overrideAttrs (o: {
  pname = "cdx-temoin-n-npm-${nom}";
} // (if depsHash == null then { } else {
  npmDeps = import ./npm-fetch-proxy.nix { inherit src proxy versionRecup; npmDepsHash = depsHash; nom = depsNom; };
}) // (if versionRecup == null then { } else {
  env = o.env // { NIX_NPM_FETCHER_VERSION = versionRecup; };
}) // (if !journalComplet then { } else {
  npm_config_loglevel = "silly";
  failureHook = ''
    for f in "''${npm_config_cache:-/inexistant}"/_logs/*.log; do
      [ -f "$f" ] || continue
      echo "npm-journal-fichier: $(basename "$f") $(wc -l < "$f") lignes"
      sed 's/^/npm-journal: /' "$f"
    done
  '';
}))
