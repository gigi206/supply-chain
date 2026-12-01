# Bornes restantes, sixième passe (01/12/2026) : consommateur npm d'une FOD de dépendances. C'est la dérivation modules de
# npm-fetch.nix (buildNpmPackage, crochet de configuration par défaut, npm ci hors ligne, cache rendu écrivable comme dans
# npm-construction.nix), sous un nom propre à l'essai ; la phase d'installation est celle de npm-fetch.nix (copie de
# node_modules).
#   depsHash = null : npmDeps reste la FOD de npm-fetch.nix sous npmDepsHash ;
#   depsHash donné  : npmDeps est remplacé par la FOD de npm-fetch-proxy.nix sous cette empreinte, ce nom (depsNom) et ce
#                     proxy. Le consommateur prend donc ce chemin-là, et non une FOD de son propre nom.
# buildNpmPackage reçoit npmDeps en argument et le passe tel quel à la dérivation (default.nix, l. 58 et 90, lecture L1 de
# n-bornes7-lecture-1) ; le crochet ne lit que la variable $npmDeps.
{ src, npmDepsHash, nom, depsHash ? null, depsNom ? null, proxy ? null }:
let
  base = (import ./npm-fetch.nix { inherit src npmDepsHash; cacheEcrivable = true; }).modules;
in
base.overrideAttrs (o: {
  pname = "cdx-temoin-n-npm-${nom}";
} // (if depsHash == null then { } else {
  npmDeps = import ./npm-fetch-proxy.nix { inherit src proxy; npmDepsHash = depsHash; nom = depsNom; };
}))
