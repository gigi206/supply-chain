# Témoin npm par fetchNpmDeps (30/11/2026) : même scénario que npm.nix (npm_smoketest_lockfile3), récupéré par
# fetchNpmDeps (une empreinte globale, via buildNpmPackage et npmDepsHash), installé par le crochet par défaut, sans
# scripts et sans remplacement. src est la copie de travail du scénario, hors de git.
# (journal 1 : npm ci veut écrire dans le cache, posé dans le store en lecture seule : EACCES sur _cacache/tmp.
#  Journal 2 : makeCacheWritable, l'option documentée de buildNpmPackage pour ce cas, recopie le cache avant.)
{ src, npmDepsHash, cacheEcrivable ? false }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  modules = pkgs.buildNpmPackage {
    pname = "cdx-temoin-npm-fetch";
    version = "0";
    src = /. + src;
    inherit npmDepsHash;
    dontNpmBuild = true;
    npmFlags = [ "--ignore-scripts" ];
    dontCheckForBrokenSymlinks = true;
    makeCacheWritable = cacheEcrivable;
    installPhase = ''
      mkdir -p $out
      cp -a node_modules $out/
    '';
  };
in
{
  inherit modules;
  deps = modules.npmDeps;
}
