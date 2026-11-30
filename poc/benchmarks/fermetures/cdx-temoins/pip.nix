# Témoin pip (30/11/2026) : cyclonedx-py 7.6.0 de nixpkgs 9de57ddb. Pas de récupération par Nix : nixpkgs n'a aucun
# lecteur de verrou Python (relevé cdx-types-releve).
{ }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
in
{
  outils = pkgs.cyclonedx-python;
}
