{
  # Entrées Nix de l'image de prefetch de closure (Q7, « Sur l'hôte (Reco.) ») : verrou propre à cette image, à jour, distinct de
  # poc/benchmarks/nix, qui sert à l'image des tâches signées. Archive immuable de releases.nixos.org ; flake.lock en fige le narHash.
  description = "Entrées de l'image de prefetch de closure : node 22, git, python3, autorités, busybox";

  inputs.nixpkgs.url = "https://releases.nixos.org/nixos/26.11/nixos-26.11.3221.1fbe61b5b277/nixexprs.tar.xz";

  outputs = { self, nixpkgs }:
    let pkgs = nixpkgs.legacyPackages.x86_64-linux;
    in {
      packages.x86_64-linux = {
        inherit (pkgs) nodejs_22 gitMinimal python313 cacert;
        busybox = pkgs.pkgsStatic.busybox;
      };
    };
}
