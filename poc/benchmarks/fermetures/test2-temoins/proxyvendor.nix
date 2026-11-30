# Témoin 2 : même construction que le flake de test2 (nix-build/flake.nix), avec proxyVendor = true.
# Le flake de test2 n'est pas modifié. Évaluation impure (storePath, getFlake d'un nixpkgs épinglé).
{ vendorHash }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  src = builtins.storePath /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source;
  webui = builtins.storePath /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0;
in
pkgs.buildGo127Module {
  pname = "traefik";
  version = "3.0.0-nix-proxyvendor";
  inherit src vendorHash;
  proxyVendor = true;
  subPackages = [ "cmd/traefik" ];
  ldflags = [
    "-s"
    "-w"
  ];
  env.CGO_ENABLED = 0;
  doCheck = false;
  preBuild = ''
    rm -rf webui/static
    cp -r ${webui} webui/static
  '';
}
