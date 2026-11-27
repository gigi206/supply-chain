{
  # Jalon B19 (27/11/2026) : copie de b18/flake.nix ; seule l'image change : utilisateur non root 65532:65532 (numérique),
  # /etc/passwd et /etc/group en fichiers ordinaires, bundle CA de nixpkgs par SSL_CERT_FILE (le binaire ne fait aucun appel
  # TLS sortant : présent, non exercé, retirable), port 8080 déclaré. Choix du propriétaire : « Non root d'abord ».
  # Jalon B18 (27/11/2026) : copie de b15/flake.nix ; seul changement, Go 1.26.10 → 1.26.11 (GO-2026-6859, CVE-2026-97054,
  # net/http, corrigée en 1.26.11 d'après https://vuln.go.dev/ID/GO-2026-6859.json ; choix du propriétaire « Oui »).
  # Banc B15 (27/11/2026) : copie de b5/flake.nix, seule la dérivation web change (importNpmLock, sans Rust).
  # Banc B5 : sample-app sur nixos-26.05 (stdenv depuis hex0), avec Go amorcé
  # depuis les sources : gccgo (gcc 15.3.0, go1.18) -> Go 1.20.14 -> 1.22.12
  # -> 1.24.13 -> 1.26.10 (recette de nixpkgs). Même révision que B4, ref
  # explicite pour que le verrou dise vrai. Prédictions : resultats/b5-predictions.md.
  description = "Jalon B19 : sample-app depuis hex0, Go 1.26.11, image non root";

  inputs.nixpkgs.url = "git+https://github.com/NixOS/nixpkgs?ref=nixos-26.05&shallow=1&rev=0dc498bfe49baeb18b0f9891e800b53bb2603193";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      version = "1.0.0";
      src = ../../../sample-app;

      # Recette minimale d'un Go intermédiaire : make.bash, sans cgo, sans
      # correctif ni test (forme de la recette de nixpkgs). Empreintes lues
      # sur https://go.dev/dl/?mode=json&include=all (non contrôlées).
      goAmorce = prev: { version, sha256, gorootBootstrap }:
        prev.stdenv.mkDerivation {
          pname = "go-amorce";
          inherit version;
          src = prev.fetchurl {
            url = "https://go.dev/dl/go${version}.src.tar.gz";
            inherit sha256;
          };
          strictDeps = true;
          env = {
            GOROOT_BOOTSTRAP = gorootBootstrap;
            CGO_ENABLED = "0";
          };
          buildPhase = ''
            runHook preBuild
            export GOCACHE=$TMPDIR/go-cache HOME=$TMPDIR
            (cd src && bash ./make.bash)
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            mkdir -p $out/share $out/bin
            cp -a . $out/share/go
            ln -s $out/share/go/bin/* $out/bin/
            runHook postInstall
          '';
        };

      surcouche = final: prev:
        let
          amorce = goAmorce prev;
          # Comme nixpkgs avant NixOS/nixpkgs#322825 : GOROOT_BOOTSTRAP sur le paquet gccgo lui-même.
          go120 = amorce { version = "1.20.14"; sha256 = "1aef321a0e3e38b7e91d2d7eb64040666cabdcc77d383de3c9522d0d69b67f4e"; gorootBootstrap = "${prev.gccgo}"; };
          go122 = amorce { version = "1.22.12"; sha256 = "012a7e1f37f362c0918c1dfa3334458ac2da1628c4b9cf4d9ca02db986e17d71"; gorootBootstrap = "${go120}/share/go"; };
          go124 = amorce { version = "1.24.13"; sha256 = "639a6204c2486b137df1eb6e78ee3ed038f9877d0e4b5a465e796a2153f858d7"; gorootBootstrap = "${go122}/share/go"; };
        in
        {
          chaineGo = { inherit go120 go122 go124; gccgo = prev.gccgo; };
          go_1_26 = prev.go_1_26.overrideAttrs (old: {
            # B18 : nixos-26.05 est encore en 1.26.10 (pkgs/development/compilers/go/1.26.nix, lu le 27/11/2026) ;
            # empreinte de la source lue sur https://go.dev/dl/?mode=json&include=all (sha256 d44101b0…e1969, non contrôlée).
            version = "1.26.11";
            src = prev.fetchurl {
              url = "https://go.dev/dl/go1.26.11.src.tar.gz";
              hash = "sha256-1EEBsP8n7SpMda1GwXucdDWSCeLrLKfJ32y0/baOGWk=";
            };
            env = old.env // { GOROOT_BOOTSTRAP = "${go124}/share/go"; };
            disallowedReferences = [ go124 ];
            passthru = old.passthru // { goBootstrap = go124; };
          });
          # B15, passage 2 (27/11/2026, choix « Épingler aa78545f ») : l'étiquette upstream/1.37.2 de salsa sert un arbre
          # sans debian/ (NAR sha256-tZn0YTTe…), plus celui que nixpkgs épingle (sha256-TU/9oltd…) ; épinglé sur le commit
          # qu'elle désigne aujourd'hui, avec l'empreinte mesurée le 27/11 (resultats/b15.md). Seul écart : debian/, que la
          # recette ne lit pas.
          fakeroot = prev.fakeroot.overrideAttrs (old: {
            src = prev.fetchFromGitLab {
              owner = "clint";
              repo = "fakeroot";
              rev = "aa78545fdb4bcc61e485ed81954a7c062f39157b";
              domain = "salsa.debian.org";
              hash = "sha256-tZn0YTTeY+sh1mRYZUDDwwD/t01Ssr+QMSandJ/LOGc=";
            };
          });
        };

      construire = pkgs: rec {
        # B15 : dépendances npm par importNpmLock (une FOD par paquet, lue dans package-lock.json, en Nix pur)
        # au lieu de fetchNpmDeps, dont le crochet prefetch-npm-deps est un programme Rust (graine binaire de rustc).
        web = pkgs.buildNpmPackage {
          pname = "sample-app-web";
          inherit version;
          src = "${src}/web";
          npmDeps = pkgs.importNpmLock { npmRoot = "${src}/web"; };
          npmConfigHook = pkgs.importNpmLock.npmConfigHook;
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
          # Fichiers ordinaires écrits dans la couche de personnalisation (pas des liens vers le store).
          extraCommands = ''
            mkdir -p etc
            printf 'root:x:0:0:root:/root:/sbin/nologin\nnonroot:x:65532:65532:nonroot:/home/nonroot:/sbin/nologin\n' > etc/passwd
            printf 'root:x:0:\nnonroot:x:65532:\n' > etc/group
          '';
          config = {
            Cmd = [ "${app}/bin/sample-app" ];
            User = "65532:65532";
            ExposedPorts."8080/tcp" = { };
            Env = [ "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" ];
          };
        };

        gccgo = pkgs.chaineGo.gccgo;
        go = pkgs.go_1_26;
      };

      pkgs = import nixpkgs { inherit system; overlays = [ surcouche ]; };
      pkgsTrace = import nixpkgs {
        inherit system;
        overlays = [ surcouche ];
        config = {
          allowNonSource = false;
          allowNonSourcePredicate = p: builtins.trace "NONSOURCE ${p.name or p.pname or "?"}" true;
        };
      };
    in
    {
      packages.${system} = construire pkgs // { default = (construire pkgs).app; };
      legacyPackages.${system} = { trace = construire pkgsTrace; chaineGo = pkgs.chaineGo; };
    };
}
