{
  # Jalon B24 (27/11/2026) : inventaire à sec de l'interface de traefik compilée par Nix (forme 3, choix du propriétaire :
  # « je veux l'application complète entièrement compilée par nix »). Flake de B22 à l'identique ; seul ajout : pkgs exposé
  # dans legacyPackages pour évaluer node, esbuild, rustc et yarn-berry sous la même surcouche. Rien n'est construit.
  # Prédictions : resultats/b24-predictions.md.
  # Jalon B22 (27/11/2026) : image distroless non root de traefik, sur le modèle de B19 ; la recette de traefik est celle de
  # B21 à l'identique (prédictions : resultats/b22-predictions.md). Seule la partie image s'ajoute.
  # Jalon B21 (27/11/2026) : traefik 3.7.16, logiciel livré, sur la même révision de nixpkgs et la même surcouche que B19
  # (Go 1.26.11 amorcé depuis hex0 par gccgo, fakeroot épinglé) : seule la partie construire change. Choix du propriétaire :
  # « Ce que tu veux » ; prédictions : resultats/b21-predictions.md.
  # Recette à nous (nixpkgs reste la base) : celle de nixpkgs (pkgs/by-name/tr/traefik/package.nix) part de l'archive de
  # release traefik-v3.7.16.src.tar.gz, « with static assets for webui » d'après son commentaire : l'interface web y est déjà
  # compilée par Traefik (vite 8, liaisons natives Rust rolldown et lightningcss d'après webui/yarn.lock). Ici, la source est
  # le commit git de l'étiquette v3.7.16 (af6d927c, étiquette légère), où webui/static ne contient qu'un fichier d'avertissement :
  # traefik SANS tableau de bord, tout depuis les sources. Le reste reprend la recette de nixpkgs à l'identique.
  description = "Jalon B24 (inventaire à sec, flake de B22) : image non root de traefik 3.7.16 (B21), depuis hex0, sans tableau de bord";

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
        traefik = pkgs.buildGo126Module (finalAttrs: {
          pname = "traefik";
          version = "3.7.16";
          # Mesurée le 27/11/2026 par nix flake prefetch github:traefik/traefik/af6d927c… (NAR de l'arbre au commit).
          src = pkgs.fetchFromGitHub {
            owner = "traefik";
            repo = "traefik";
            rev = "af6d927c51191ae1df104aaf907793386b816c28";
            hash = "sha256-1O1xQBi53gv2/X8jHYz+uWtw0m64Vd3IvabKa9G+PmA=";
          };
          # Valeur de nixpkgs (calculée sur l'archive de release) ; à réépingler si le passage la contredit.
          vendorHash = "sha256-3Xt2HSx2XfNSnVMi9sNmcFmTO9hZrSQv6Ilh7eRuaE0=";
          proxyVendor = true;
          subPackages = [ "cmd/traefik" ];
          env.CGO_ENABLED = 0;
          preBuild = ''
            # B21 : refus si webui/static contient autre chose que le fichier d'avertissement du dépôt git.
            test "$(ls -A webui/static)" = "DONT-EDIT-FILES-IN-THIS-DIRECTORY.md" || { echo "B21 : webui/static inattendu : $(ls -A webui/static)"; exit 1; }

            GOOS= GOARCH= go generate

            CODENAME=$(grep -Po "CODENAME \?=\s\K.+$" Makefile)

            ldflags="-s"
            ldflags+=" -w"
            ldflags+=" -X github.com/traefik/traefik/v${pkgs.lib.versions.major finalAttrs.version}/pkg/version.Version=${finalAttrs.version}"
            ldflags+=" -X github.com/traefik/traefik/v${pkgs.lib.versions.major finalAttrs.version}/pkg/version.Codename=$CODENAME"
          '';
          doCheck = false;
          meta.mainProgram = "traefik";
        });

        # B22 : image non root. Binaire en Entrypoint (un argument ne le remplace pas). Aucun /etc/traefik : traefik ne lit
        # qu'une source de configuration, la première trouvée (cmd/traefik/traefik.go : fichier, drapeaux, puis variables ;
        # boucle de paerser cli/commands.go), un fichier par défaut ferait ignorer les drapeaux. Pas d'ExposedPorts : les
        # ports se fixent au déploiement (le :80 par défaut de traefik demande une capacité en non root).
        image = pkgs.dockerTools.buildLayeredImage {
          name = "traefik";
          tag = traefik.version;
          extraCommands = ''
            mkdir -p etc
            printf 'root:x:0:0:root:/root:/sbin/nologin\nnonroot:x:65532:65532:nonroot:/home/nonroot:/sbin/nologin\n' > etc/passwd
            printf 'root:x:0:\nnonroot:x:65532:\n' > etc/group
          '';
          config = {
            Entrypoint = [ "${traefik}/bin/traefik" ];
            User = "65532:65532";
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
      packages.${system} = construire pkgs // { default = (construire pkgs).traefik; };
      legacyPackages.${system} = { trace = construire pkgsTrace; chaineGo = pkgs.chaineGo; inherit pkgs; };
    };
}
