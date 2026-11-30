# Témoin cargo (30/11/2026) : crates du scénario cargo_e2e du corpus de Hermeto récupérées par importCargoLock
# (nixpkgs 9de57ddb), et outils (cargo, rustc, cargo-cyclonedx) du même nixpkgs. Le scénario n'est pas dans git :
# src est sa copie de travail sous ~/.cache/supply-chain-argo-l3/cdx-temoins/cargo/src.
{ src, gitHash }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
in
{
  vendor = pkgs.rustPlatform.importCargoLock {
    lockFile = /. + "${src}/Cargo.lock";
    outputHashes = { "rand-0.8.4" = gitHash; };
  };
  outils = pkgs.symlinkJoin {
    name = "cdx-temoin-cargo-outils";
    paths = [ pkgs.cargo pkgs.rustc pkgs.cargo-cyclonedx ];
  };
}
