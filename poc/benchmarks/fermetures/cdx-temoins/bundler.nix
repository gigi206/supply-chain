# Témoin bundler (30/11/2026) : ruby de nixpkgs 9de57ddb, pour lancer cyclonedx-ruby. Pas de récupération par Nix :
# bundix, qui convertit Gemfile.lock en gemset.nix pour bundlerEnv, n'est pas couvert par l'accord du propriétaire.
{ }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
in
{
  outils = pkgs.symlinkJoin {
    name = "cdx-temoin-bundler-outils";
    paths = [ pkgs.ruby ];
  };
}
