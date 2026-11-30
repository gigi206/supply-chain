# Témoin pnpm (30/11/2026) : dépendances du scénario pnpm_e2e_v11 du corpus de Hermeto récupérées par fetchPnpmDeps
# (nixpkgs 9de57ddb, pnpm 11 de nixpkgs), node_modules installé hors réseau par pnpmConfigHook. src est la copie de
# travail du scénario, hors de git.
{ src, hash }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  racine = /. + src;
  pnpm = pkgs.pnpm_11;
  deps = pkgs.fetchPnpmDeps {
    pname = "cdx-temoin-pnpm";
    version = "0";
    src = racine;
    inherit pnpm hash;
    fetcherVersion = 5;
  };
in
{
  inherit deps;
  modules = pkgs.stdenv.mkDerivation {
    pname = "cdx-temoin-pnpm-modules";
    version = "0";
    src = racine;
    pnpmDeps = deps;
    nativeBuildInputs = [ pkgs.nodejs pnpm pkgs.pnpmConfigHook ];
    dontBuild = true;
    dontCheckForBrokenSymlinks = true;
    installPhase = ''
      mkdir -p $out
      cp -a node_modules $out/
    '';
  };
  outils = pkgs.symlinkJoin {
    name = "cdx-temoin-pnpm-outils";
    paths = [ pkgs.nodejs pnpm ];
  };
}
