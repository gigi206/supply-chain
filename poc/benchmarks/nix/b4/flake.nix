{
  # Banc B4 : sample-app (comme le banc B) évaluée sur nixos-26.05, dont le
  # stdenv x86_64 part de minimal-bootstrap (hex0). nixpkgs est épinglé sur
  # git, par révision, en clone superficiel (préférence du propriétaire) ;
  # flake.lock en fige le narHash.
  description = "Banc B4 : sample-app sur nixos-26.05 (stdenv depuis hex0), épinglé sur git";

  inputs.nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?shallow=1&rev=0dc498bfe49baeb18b0f9891e800b53bb2603193";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      version = "1.0.0";
      src = ../../../sample-app;

      construire = pkgs: rec {
        web = pkgs.buildNpmPackage {
          pname = "sample-app-web";
          inherit version;
          src = "${src}/web";
          npmDepsHash = "sha256-3+4R8TNuuQqVjFaA8O3UoUCFZQBGqbSgwlxzAOj/VP4=";
          installPhase = ''
            runHook preInstall
            cp -r dist $out
            runHook postInstall
          '';
        };

        app = pkgs.buildGoModule {
          pname = "sample-app";
          inherit version src;
          vendorHash = "sha256-yORLX/6dJqy7/IWKTqoEdBYTK++cvNsqm0SkPfrfPNM=";
          env.CGO_ENABLED = "0";
          ldflags = [ "-s" "-w" "-X main.Version=${version}" ];
          preBuild = ''
            rm -rf web/dist
            cp -r ${web} web/dist
          '';
        };

        image = pkgs.dockerTools.buildLayeredImage {
          name = "sample-app";
          tag = version;
          config.Cmd = [ "${app}/bin/sample-app" ];
        };
      };

      pkgs = nixpkgs.legacyPackages.${system};

      # Même construction, mais chaque paquet marqué non source
      # (meta.sourceProvenance) est tracé à l'évaluation puis admis.
      pkgsTrace = import nixpkgs {
        inherit system;
        config = {
          allowNonSource = false;
          allowNonSourcePredicate = p: builtins.trace "NONSOURCE ${p.name or p.pname or "?"}" true;
        };
      };
    in
    {
      packages.${system} = construire pkgs // { default = (construire pkgs).app; };
      legacyPackages.${system}.trace = construire pkgsTrace;
    };
}
