{
  # Jalon B34 (28/11/2026) : B33, avec les crates vendues des deux liaisons nettoyées de leur code précompilé (archives
  # d'import Windows, DLL et EXE, objets wasm de wit-bindgen ; node-*.lib de napi-build vidés). Prédictions :
  # resultats/b34-predictions.md. Le reste de la recette est celui de B33.
  # Jalon B25 (27/11/2026) : CONTRÔLE INTERMÉDIAIRE de la forme 3 (« l'application complète entièrement compilée par nix »,
  # voie A). L'interface de traefik est construite par vite 8 comme chez Traefik, avec les liaisons natives de rolldown 1.2.6
  # et de lightningcss 1.33.0 compilées ici. Le rustc est celui de nixpkgs (rust_1_97, amorcé par la graine binaire
  # rust-1.97.1 de static.rust-lang.org) : ce n'est PAS la construction finale, qui remplacera ce compilateur par une chaîne
  # depuis mrustc. yarn 4.18.0 est le yarn.js publié (JS empaqueté, définition de B15), vérifié par l'empreinte packageManager ;
  # aucun paquet natif du verrou n'est téléchargé (supportedArchitectures vides). Prédictions : resultats/b25-predictions.md.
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
  description = "Jalon B25 : contrôle intermédiaire, interface de traefik 3.7.16 par vite avec liaisons Rust compilées (rustc à graine)";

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

        # ---- B25 ----
        # Compilateur Rust du contrôle intermédiaire : graine binaire de nixpkgs (rust-1.97.1), annoncée comme telle.
        # oxc 0.147.0 (tiré par rolldown 1.2.6) exige rust 1.96.0 : la 1.95 par défaut de nixpkgs ne suffit pas.
        rustc = pkgs.rust_1_97.packages.stable.rustc;
        rustPlatform = pkgs.rust_1_97.packages.stable.rustPlatform;

        # Liaison Node de rolldown : crate cdylib rolldown_binding, construite par cargo seul (sans pnpm ni @napi-rs/cli).
        # B33 : recette mise en fonction du rustPlatform (B25 : rust_1_97 à graine ; B33 : notre chaîne 1.96, sans auditable).
        faireLiaisonRolldown = rustPlatform: extra: rustPlatform.buildRustPackage (extra // {
          pname = "rolldown-binding";
          version = "1.2.6";
          # NAR mesuré le 27/11/2026 par nix flake prefetch github:rolldown/rolldown/v1.2.6.
          src = pkgs.fetchFromGitHub {
            owner = "rolldown";
            repo = "rolldown";
            tag = "v1.2.6";
            hash = "sha256-4SkxgJ5ZJjTSUrK4R/7AsvpQ9WLuWitprjR6Yz4rKFo=";
          };
          cargoHash = "sha256-HWWb+NdYUbM5lu07i3bHGwE9sQzHa1eK9ICXL3l/ti0="; # mesurée le 27/11/2026 (b25-vendor-liaisonRolldown-1.log, 22:02:16Z)
          cargoBuildFlags = [ "-p" "rolldown_binding" ];
          nativeBuildInputs = [ pkgs.cmake ];
          dontUseCmakeConfigure = true;
          doCheck = false;
          installPhase = ''
            runHook preInstall
            f=$(find target -path '*/release/librolldown_binding.so' | head -1)
            test -n "$f" || { echo "B25 : librolldown_binding.so introuvable"; exit 1; }
            install -Dm444 "$f" $out/lib/rolldown-binding.linux-x64-gnu.node
            runHook postInstall
          '';
        });

        liaisonRolldown = faireLiaisonRolldown rustPlatform { };
        # Liaison Node de lightningcss : crate cdylib lightningcss_node.
        faireLiaisonLightningcss = rustPlatform: extra: rustPlatform.buildRustPackage (extra // {
          pname = "lightningcss-node";
          version = "1.33.0";
          # NAR mesuré le 27/11/2026 par nix flake prefetch github:parcel-bundler/lightningcss/v1.33.0.
          src = pkgs.fetchFromGitHub {
            owner = "parcel-bundler";
            repo = "lightningcss";
            tag = "v1.33.0";
            hash = "sha256-twodhkzM/h4ijZFeB2tQAOAV131r1ggLr3tcXUUGHFo=";
          };
          cargoHash = "sha256-Jz6kpaan1HNJKhG7Jb5f5mfZoYNDwQhemTuVCf5Cn0Q="; # mesurée le 27/11/2026 (b25-vendor-liaisonLightningcss-1.log, 22:02:28Z)
          cargoBuildFlags = [ "-p" "lightningcss_node" ];
          doCheck = false;
          installPhase = ''
            runHook preInstall
            f=$(find target -path '*/release/liblightningcss_node.so' | head -1)
            test -n "$f" || { echo "B25 : liblightningcss_node.so introuvable"; exit 1; }
            install -Dm444 "$f" $out/lib/lightningcss.linux-x64-gnu.node
            runHook postInstall
          '';
        });
        liaisonLightningcss = faireLiaisonLightningcss rustPlatform { };

        # yarn 4.18.0 : le fichier que corepack vérifie (sources/corepackUtils.ts : sha512 du yarn.js téléchargé depuis
        # repo.yarnpkg.com), avec l'empreinte du champ packageManager de webui/package.json.
        yarnJs = pkgs.fetchurl {
          url = "https://repo.yarnpkg.com/4.18.0/packages/yarnpkg-cli/bin/yarn.js";
          hash = "sha512-/Lhxb+fNDuzhQf/Bi5IZOp35IEwbqDGJwoiDUiP8C75kr0c7qw1emSen2utcryuwfrJ4fMkzjKBA6hJfKh8vfg==";
        };

        sourceWebui = pkgs.runCommand "traefik-webui-source-3.7.16" { } ''cp -r ${traefik.src}/webui $out'';

        # Aucune condition os/cpu/libc ne correspond (tableaux vides : structUtils.isPackageCompatible de yarn 4.18.0 rend
        # faux pour toute condition), donc aucun des 47 paquets natifs conditionnels du verrou n'est récupéré ni installé.
        configYarn = cache: ''
          export HOME=$TMPDIR
          export YARN_ENABLE_TELEMETRY=0 YARN_ENABLE_PROGRESS_BARS=0 YARN_ENABLE_GLOBAL_CACHE=0 YARN_CACHE_FOLDER=${cache}
          cat >> .yarnrc.yml <<'EOF'
          supportedArchitectures:
            os: []
            cpu: []
            libc: []
          EOF
        '';

        # Dépendances : FOD qui ne contient que le dossier de cache de yarn (archives zip), sans node_modules.
        cacheYarn = pkgs.stdenvNoCC.mkDerivation {
          name = "traefik-webui-cache-yarn-3.7.16";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs_24 pkgs.cacert ];
          impureEnvVars = pkgs.lib.fetchers.proxyImpureEnvVars;
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            ${configYarn "$out"}
            export NODE_EXTRA_CA_CERTS=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
            node ${yarnJs} install --immutable --mode=skip-build
            rm -f $out/.gitignore
            runHook postBuild
          '';
          dontInstall = true;
          dontFixup = true;
          outputHashMode = "recursive";
          outputHashAlgo = "sha256";
          outputHash = "sha256-3GFweNnVvcJXmIH/DSFkTCTlRGsMmaUE8ORE00qwbUY="; # mesurée le 27/11/2026 (b25-cache-1.log, 20:47:06Z)
        };

        # Interface : vite build, comme `yarn build` chez Traefik. controle = "rolldown" ou "lightningcss" retire la liaison
        # correspondante : la construction doit alors échouer (témoin négatif) ; la dérivation réussit si vite échoue.
        construireWebui = controle: pkgs.stdenv.mkDerivation {
          name = "traefik-webui-3.7.16" + pkgs.lib.optionalString (controle != null) "-sans-${controle}";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs_24 ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cp -r ${cacheYarn} $TMPDIR/cache; chmod -R u+w $TMPDIR/cache
            ${configYarn "$TMPDIR/cache"}
            export YARN_ENABLE_NETWORK=0
            node ${yarnJs} install --immutable --immutable-cache --mode=skip-build
            echo "B25 : paquets natifs installés : $(find node_modules -name '*.node' | wc -l)"
            echo "B25 : chargeur de rolldown installé : $(ls node_modules/rolldown/dist/*binding*.cjs 2>/dev/null | paste -sd' ' -)"
            ${pkgs.lib.optionalString (controle != "rolldown") ''export NAPI_RS_NATIVE_LIBRARY_PATH=${liaisonRolldown}/lib/rolldown-binding.linux-x64-gnu.node''}
            ${pkgs.lib.optionalString (controle != "lightningcss") ''cp ${liaisonLightningcss}/lib/lightningcss.linux-x64-gnu.node node_modules/lightningcss/''}
            ${if controle == "wasm" then ''
              # Additif B25 (R12) : casse l'en-tête wasm en base64 (AGFzbQ) partout dans node_modules ; l'issue est notée.
              grep -rl --include='*.js' --include='*.cjs' --include='*.mjs' AGFzbQ node_modules > $TMPDIR/wasm.txt || true
              echo "B25 : fichiers à wasm en base64 cassés : $(wc -l < $TMPDIR/wasm.txt)"; cat $TMPDIR/wasm.txt
              while read -r f; do sed -i 's/AGFzbQ/AAAAAA/g' "$f"; done < $TMPDIR/wasm.txt
              echo "B25 : AGFzbQ restants : $(grep -rl AGFzbQ node_modules | wc -l)"
              if node ${yarnJs} build > $TMPDIR/vite.log 2>&1; then echo "B25 : vite a RÉUSSI sans wasm" > $TMPDIR/issue; else echo "B25 : vite a ÉCHOUÉ sans wasm" > $TMPDIR/issue; fi
              cat $TMPDIR/issue; tail -5 $TMPDIR/vite.log
            '' else if controle == null then ''
              node ${yarnJs} build
            '' else ''
              if node ${yarnJs} build > $TMPDIR/vite.log 2>&1; then echo "B25 : vite a RÉUSSI sans la liaison ${controle}"; cat $TMPDIR/vite.log; exit 1; fi
              echo "B25 : vite a échoué sans la liaison ${controle}, comme attendu"; tail -5 $TMPDIR/vite.log
            ''}
            runHook postBuild
          '';
          installPhase = if controle == null then ''cp -r static $out''
            else if controle == "wasm" then ''mkdir -p $out; cp $TMPDIR/vite.log $TMPDIR/issue $TMPDIR/wasm.txt $out/; if [ -d static ]; then cp -r static $out/static; fi''
            else ''mkdir -p $out; cp $TMPDIR/vite.log $out/'';
        };
        webui = construireWebui null;
        temoinSansWasm = construireWebui "wasm";
        temoinSansRolldown = construireWebui "rolldown";
        temoinSansLightningcss = construireWebui "lightningcss";

        # traefik complet : la recette de B21, avec webui/static rempli par notre interface au lieu du garde.
        traefikComplet = traefik.overrideAttrs (old: {
          pname = "traefik-complet";
          preBuild = builtins.replaceStrings
            [ ''test "$(ls -A webui/static)" = "DONT-EDIT-FILES-IN-THIS-DIRECTORY.md" || { echo "B21 : webui/static inattendu : $(ls -A webui/static)"; exit 1; }'' ]
            [ ''cp -r ${webui}/. webui/static/; chmod -R u+w webui/static; echo "B25 : webui/static : $(find webui/static -type f | wc -l) fichiers"'' ]
            old.preBuild;
        });

        # ---- B26 : premier maillon de la chaîne Rust sans graine, rustc 1.90.0 par mrustc ----
        # Reprise de rust-bootstrap-1.90 de Guix (gnu/packages/rust.scm, commit 85be0f42, lu en entier le 28/11/2026) :
        # mrustc au commit a822472b + mrustc-patches-1.90.patch de Guix ; source de rustc nettoyée comme le « snippet » de
        # Guix (llvm-project, openssl et jemalloc vendus retirés, bibliothèques .a/.dll/.exe/.lib retirées) ; LLVM 21 du
        # système (même dérivation que celle de rust_1_95, déjà construite dans le store de banc nix-b25).
        llvm21 = pkgs.llvmPackages_21.llvm;
        sourceMrustc190 = pkgs.applyPatches {
          name = "mrustc-0.12.0-a822472b";
          # NAR mesuré le 27/11/2026 par nix flake prefetch github:thepowersgang/mrustc/a822472b… (B24).
          src = pkgs.fetchFromGitHub {
            owner = "thepowersgang";
            repo = "mrustc";
            rev = "a822472b9ee744e58d8b1a79bdd8080f7a7b008f";
            hash = "sha256-/2vQbvpvg4pKvK/T+3RgK0nsxgxopuTnd7m9ac03bik=";
          };
          patches = [
            (pkgs.fetchurl {
              url = "https://codeberg.org/guix/guix/raw/commit/da52863e236f49de62044ff62d2232424950b74c/gnu/packages/patches/mrustc-patches-1.90.patch";
              hash = "sha256-QKMe42aQF8MS/G0zp2+6y90B5mNv9D0ANwpQuDDuhVI=";
            })
          ];
          # « snippet » de %mrustc-source-1.90 dans Guix.
          postPatch = ''
            find . -name '*Makefile*' -type f -exec sed -i -e 's/LINKFLAGS := -g/LINKFLAGS :=/' -e 's/-g //g' {} +
            sed -i -e 's/-xzf/-xf/g' -e 's/--features vendored-openssl//g' minicargo.mk
          '';
        };
        sourceRustc190 = pkgs.fetchurl {
          url = "https://static.rust-lang.org/dist/rustc-1.90.0-src.tar.gz";
          hash = "sha256-eZqfnLpO1TUeBxBIvPa1VgdV2QCWSN7zOkB91JYfm34="; # sha256 de Guix (0zlv3ybd…), converti
        };
        sourceRustc190Nettoyee = pkgs.runCommand "rustc-1.90.0-src.tar" { } ''
          tar -xzf ${sourceRustc190}
          cd rustc-1.90.0-src
          rm -rf src/llvm-project vendor/openssl-src-111.28.2+1.1.1w/openssl vendor/openssl-src-300.5.0+3.5.0/openssl \
            vendor/jemalloc-sys-0.5.3+5.3.0-patched/jemalloc vendor/jemalloc-sys-0.5.4+5.3.0-patched/jemalloc
          echo "B26 : bibliothèques vendues retirées : $(find vendor -type f \( -name '*.a' -o -name '*.dll' -o -name '*.exe' -o -name '*.lib' \) -print -delete | wc -l)"
          for f in vendor/tempfile-3.14.0/Cargo.toml vendor/tempfile-3.16.0/Cargo.toml vendor/tempfile-3.19.0/Cargo.toml \
                   vendor/tempfile-3.19.1/Cargo.toml vendor/tempfile-3.20.0/Cargo.toml; do
            sed -i 's/features = \["fs"/&, "use-libc"/' "$f"
          done
          cd ..
          tar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner -cf $out rustc-1.90.0-src
        '';
        rustBootstrap190 = pkgs.stdenv.mkDerivation {
          pname = "rust-bootstrap-mrustc";
          version = "1.90.0";
          src = sourceMrustc190;
          outputs = [ "out" "cargo" ];
          nativeBuildInputs = [ pkgs.pkg-config pkgs.makeWrapper ];
          buildInputs = [ llvm21 pkgs.openssl pkgs.zlib pkgs.bash ];
          dontConfigure = true;
          dontStrip = true;
          dontPatchELF = true;
          env.MINICARGO_DEFER_CODEGEN = "1";
          postPatch = ''
            sed -i -E 's|^LLVM_CONFIG [:?]= .*|LLVM_CONFIG := ${llvm21.dev}/bin/llvm-config|' minicargo.mk run_rustc/Makefile
            sed -i -E 's| -D VERSION_GIT_FULLHASH=.*| -D VERSION_GIT_FULLHASH=\\"a822472b9ee744e58d8b1a79bdd8080f7a7b008f\\" -D VERSION_GIT_BRANCH=\\"master\\" -D VERSION_GIT_SHORTHASH=\\"a822472\\" -D VERSION_BUILDTIME="\\"Thu, 01 Jan 1970 00:00:01 +0000\\"" -D VERSION_GIT_ISDIRTY=0|' Makefile
            sed -i 's|#!/bin/sh|#!${pkgs.bash}/bin/sh|' run_rustc/Makefile run_rustc/rustc_proxy.sh
          '';
          buildPhase = ''
            runHook preBuild
            export CC=gcc CXX=g++ LLVM_LINK_SHARED=1 CARGO_HOME=$PWD/.cargo
            mkdir -p $CARGO_HOME $TMPDIR/bin; ln -s $(command -v gcc) $TMPDIR/bin/cc; export PATH=$TMPDIR/bin:$PATH
            # Parallélisme borné à 8 pour la mémoire (Guix : 8 Go pour l'amorçage de 1.54).
            export PARLEVEL=$(( NIX_BUILD_CORES < 8 ? NIX_BUILD_CORES : 8 ))
            flags="RUSTC_TARGET=x86_64-unknown-linux-gnu RUSTC_VERSION=1.90.0 MRUSTC_TARGET_VER=1.90 RUSTC_SRC_TARBALL=${sourceRustc190Nettoyee} OUTDIR_SUF="
            echo "B26 : construction de mrustc ($(date -u +%FT%TZ))"; make $flags
            echo "B26 : RUSTCSRC ($(date -u +%FT%TZ))"; make RUSTCSRC $flags
            echo "B26 : LIBS ($(date -u +%FT%TZ))"; make -f minicargo.mk LIBS $flags
            echo "B26 : rustc ($(date -u +%FT%TZ))"; make -f minicargo.mk output/rustc $flags
            echo "B26 : cargo ($(date -u +%FT%TZ))"; make -f minicargo.mk output/cargo $flags
            # Passage 3 : sans MINICARGO_DEFER_CODEGEN, minicargo ne passe plus `-C emit-build-command` (option de mrustc,
            # tools/minicargo/build.cpp) au rustc obtenu, qui la refusait au passage 2. Guix ne pose pas cette variable.
            echo "B26 : bibliothèque standard par rustc ($(date -u +%FT%TZ))"; env -u MINICARGO_DEFER_CODEGEN make -C run_rustc $flags
            echo "B26 : fin de construction ($(date -u +%FT%TZ))"
            runHook postBuild
          '';
          installPhase = ''
            runHook preInstall
            cd run_rustc/output/prefix
            find . -name '*.rmeta' -delete
            install -Dm755 bin/rustc_binary $out/bin/.rustc-mrustc
            mkdir -p $out/lib; cp -r lib/. $out/lib/
            makeWrapper $out/bin/.rustc-mrustc $out/bin/rustc --set LD_LIBRARY_PATH $out/lib/rustlib/x86_64-unknown-linux-gnu/lib
            install -Dm755 bin/cargo $cargo/bin/cargo
            runHook postInstall
          '';
          doInstallCheck = true;
          installCheckPhase = ''
            $out/bin/rustc --version
            printf 'fn main() { println!("bonjour B26"); }\n' > $TMPDIR/b.rs
            $out/bin/rustc -o $TMPDIR/b $TMPDIR/b.rs && $TMPDIR/b | grep -q "bonjour B26" && echo "B26 : rustc 1.90 compile et exécute un programme"
          '';
        };

        # ---- B27 : témoin d'exécution du wasm (règle « Oui tout wasm » du 28/11/2026) ----
        # Script préchargé par NODE_OPTIONS dans chaque processus node : il enveloppe les points d'entrée de compilation de
        # WebAssembly du global et consigne, pour chaque module, son sha256, sa taille, le processus et la pile d'appel.
        # Limite écrite d'avance : un module interne de Node qui a capturé WebAssembly avant le préchargement n'est pas vu.
        temoinWasmJs = pkgs.writeText "temoin-wasm.cjs" ''
          'use strict';
          const fs = require('fs'), crypto = require('crypto');
          const journal = process.env.TEMOIN_WASM_JOURNAL;
          function octets(x) {
            if (x instanceof ArrayBuffer) return Buffer.from(x);
            if (ArrayBuffer.isView(x)) return Buffer.from(x.buffer, x.byteOffset, x.byteLength);
            return null;
          }
          function note(point, x) {
            try {
              const b = octets(x);
              const pile = (new Error().stack || "").split('\n').slice(2, 6).map(s => s.trim()).join(' | ');
              const ligne = JSON.stringify({ point, sha256: b ? crypto.createHash('sha256').update(b).digest('hex') : null,
                taille: b ? b.length : null, pid: process.pid, argv: process.argv.slice(1, 3).join(' '), pile });
              if (journal) fs.appendFileSync(journal, ligne + '\n');
            } catch (e) {}
          }
          const W = globalThis.WebAssembly;
          if (W) {
            const c = W.compile, i = W.instantiate, M = W.Module;
            W.compile = function (x, ...r) { note('compile', x); return c.call(this, x, ...r); };
            W.instantiate = function (x, ...r) { if (!(x instanceof M)) note('instantiate', x); return i.call(this, x, ...r); };
            const Mp = new Proxy(M, { construct(t, a, n) { note('Module', a[0]); return Reflect.construct(t, a, n); } });
            W.Module = Mp;
            if (W.compileStreaming) { const cs = W.compileStreaming; W.compileStreaming = function (x, ...r) { note('compileStreaming', null); return cs.call(this, x, ...r); }; }
            if (W.instantiateStreaming) { const is = W.instantiateStreaming; W.instantiateStreaming = function (x, ...r) { note('instantiateStreaming', null); return is.call(this, x, ...r); }; }
          }
        '';
        temoinWasm = pkgs.stdenv.mkDerivation {
          name = "traefik-webui-3.7.16-temoin-wasm";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs_24 ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            mkdir -p $out
            cp -r ${cacheYarn} $TMPDIR/cache; chmod -R u+w $TMPDIR/cache
            ${configYarn "$TMPDIR/cache"}
            export YARN_ENABLE_NETWORK=0
            export NODE_OPTIONS="--require ${temoinWasmJs}"
            echo "B27 : témoin chargé : $(node -e 'console.log(String(WebAssembly.compile).includes("note"))')"
            TEMOIN_WASM_JOURNAL=$out/install.jsonl node ${yarnJs} install --immutable --immutable-cache --mode=skip-build
            export NAPI_RS_NATIVE_LIBRARY_PATH=${liaisonRolldown}/lib/rolldown-binding.linux-x64-gnu.node
            cp ${liaisonLightningcss}/lib/lightningcss.linux-x64-gnu.node node_modules/lightningcss/
            TEMOIN_WASM_JOURNAL=$out/build.jsonl node ${yarnJs} build
            touch $out/install.jsonl $out/build.jsonl
            echo "B27 : modules compilés : install $(wc -l < $out/install.jsonl), build $(wc -l < $out/build.jsonl)"
            cmp -s static/assets/index-DTNwt7ba.js ${webui}/assets/index-DTNwt7ba.js && echo "B27 : sortie égale à webui"
            runHook postBuild
          '';
          dontInstall = true;
        };

        # ---- B28 : installer les dépendances de l'interface sans yarn ----
        # Contrôle (hors construction livrée) : l'installation par yarn, son état et le manifeste de son arbre.
        etatYarn = pkgs.stdenv.mkDerivation {
          name = "traefik-webui-etat-yarn-3.7.16";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs-slim_24 ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cp -r ${cacheYarn} $TMPDIR/cache; chmod -R u+w $TMPDIR/cache
            ${configYarn "$TMPDIR/cache"}
            export YARN_ENABLE_NETWORK=0
            node ${yarnJs} install --immutable --immutable-cache --mode=skip-build
            mkdir -p $out
            cp node_modules/.yarn-state.yml $out/
            (cd node_modules && find . -type f ! -path './.bin/*' ! -name '.yarn-state.yml' ! -name '.package-lock.json' -printf '%P\n' | LC_ALL=C sort | while IFS= read -r f; do printf '%s  %s\n' "$(sha256sum < "$f" | cut -c1-64)" "$f"; done) > $out/manifeste.txt
            (cd node_modules && find . -type l -printf '%P -> %l\n' | LC_ALL=C sort) > $out/liens.txt
            runHook postBuild
          '';
          dontInstall = true;
        };

        # Donnée versée au dépôt : résolution, nom, version et emplacement de chaque paquet installé par yarn.
        emplacements = builtins.filter (l: l != [ ]) (map (l: pkgs.lib.splitString "\t" l)
          (builtins.filter (l: l != "" && !(pkgs.lib.hasPrefix "#" l)) (pkgs.lib.splitString "\n" (builtins.readFile ./emplacements.tsv))));
        # Une archive par couple (nom, version) ; colonnes : resolution, nom, version, emplacement.
        archivesListe = pkgs.lib.unique (map (c: "${builtins.elemAt c 1}\t${builtins.elemAt c 2}") emplacements);
        archivesNpm = pkgs.stdenvNoCC.mkDerivation {
          name = "traefik-webui-archives-npm-3.7.16";
          nativeBuildInputs = [ pkgs.curl pkgs.cacert ];
          impureEnvVars = pkgs.lib.fetchers.proxyImpureEnvVars;
          liste = pkgs.lib.concatMapStrings (l: l + "\n") archivesListe; # une ligne finale terminée (read)
          passAsFile = [ "liste" ];
          dontUnpack = true;
          buildPhase = ''
            runHook preBuild
            mkdir -p $out
            export SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt
            n=0
            while IFS=$'\t' read -r nom version; do
              base=''${nom##*/}
              f=$out/$(printf '%s' "$nom" | sed 's|/|%2f|')-$version.tgz
              curl -fsSL --retry 3 -o "$f" "https://registry.npmjs.org/$nom/-/$base-$version.tgz"
              n=$((n+1))
            done < $listePath
            echo "B28 : archives téléchargées : $n"
            runHook postBuild
          '';
          dontInstall = true;
          dontFixup = true;
          outputHashMode = "recursive";
          outputHashAlgo = "sha256";
          outputHash = "sha256-kFjn5h1uVSwlRzFJTo3JK+h7IkyKPw8aDj+OzPC8QSo="; # mesurée le 28/11/2026 (b28-archives-2.log, 09:27:41Z)
        };
        nodeModulesSansYarn = pkgs.runCommand "traefik-webui-node-modules-sans-yarn-3.7.16" {
          poses = pkgs.lib.concatMapStrings (c: "${builtins.elemAt c 1}\t${builtins.elemAt c 2}\t${builtins.elemAt c 3}\n") emplacements;
          passAsFile = [ "poses" ];
        } ''
          mkdir -p $out
          n=0
          while IFS=$'\t' read -r nom version lieu; do
            f=${archivesNpm}/$(printf '%s' "$nom" | sed 's|/|%2f|')-$version.tgz
            mkdir -p "$out/$lieu"
            tar -xzf "$f" -C "$out/$lieu" --strip-components=1 --no-same-owner --no-same-permissions
            n=$((n+1))
          done < $posesPath
          echo "B28 : emplacements posés : $n"
        '';
        comparaisonArbre = pkgs.runCommand "traefik-webui-comparaison-arbre-3.7.16" { } ''
          (cd ${nodeModulesSansYarn} && find . -type f -printf '%P\n' | LC_ALL=C sort | while IFS= read -r f; do printf '%s  %s\n' "$(sha256sum < "$f" | cut -c1-64)" "$f"; done) > nous.txt
          mkdir -p $out
          cp nous.txt $out/manifeste-sans-yarn.txt
          diff ${etatYarn}/manifeste.txt nous.txt > $out/diff.txt || true
          echo "lignes de yarn : $(wc -l < ${etatYarn}/manifeste.txt) ; nôtres : $(wc -l < nous.txt) ; lignes de diff : $(grep -c '^[<>]' $out/diff.txt || true)" > $out/resume.txt
          cat $out/resume.txt
        '';
        webuiSansYarn = pkgs.stdenv.mkDerivation {
          name = "traefik-webui-3.7.16-sans-yarn";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs-slim_24 ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cp -r ${nodeModulesSansYarn} node_modules; chmod -R u+w node_modules
            export NAPI_RS_NATIVE_LIBRARY_PATH=${liaisonRolldown}/lib/rolldown-binding.linux-x64-gnu.node
            cp ${liaisonLightningcss}/lib/lightningcss.linux-x64-gnu.node node_modules/lightningcss/
            node node_modules/vite/bin/vite.js build
            runHook postBuild
          '';
          installPhase = "cp -r static $out";
        };
        temoinWasmSansYarn = webuiSansYarn.overrideAttrs (old: {
          name = "traefik-webui-3.7.16-sans-yarn-temoin-wasm";
          preBuild = ''export NODE_OPTIONS="--require ${temoinWasmJs}" TEMOIN_WASM_JOURNAL=$TMPDIR/build.jsonl'';
          installPhase = ''mkdir -p $out; touch $TMPDIR/build.jsonl; cp $TMPDIR/build.jsonl $out/; cp -r static $out/static'';
        });

        # ---- B29 : es-module-lexer 2.3.1 recompilé, et wasm amont retiré des archives npm ----
        # Le wasm intégré à vite 8.2.2 (chunks/node.js) est, au sha256 près, celui de dist/lexer.js d'es-module-lexer 2.3.1
        # (04270c74…). Upstream le produit par emcc 6.0.0 ; ici, clang 21 pour wasm32-unknown-wasi de nixpkgs, sans
        # emscripten : lexer.c n'appelle que memcmp de la libc et le JS l'instancie sans import.
        sourceEsModuleLexer = pkgs.fetchFromGitHub {
          owner = "guybedford";
          repo = "es-module-lexer";
          tag = "2.3.1";
          hash = "sha256-wBAerpOrpWi6PvwrQHCMR/dcpQ5MHLmWx447gWg4Jz8="; # NAR mesuré le 28/11/2026 (nix flake prefetch)
        };
        lexerWasm = pkgs.pkgsCross.wasi32.stdenv.mkDerivation {
          pname = "es-module-lexer-wasm";
          version = "2.3.1";
          src = sourceEsModuleLexer;
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            exports="parse sa e ri re it is ie ss ip se ai id es ee els ele ess f ms ra rsa aks ake avs ave __heap_base"
            ldx=""; for x in $exports; do ldx="$ldx -Wl,--export=$x"; done
            $CC src/lexer.c -o lexer.wasm -Oz -flto -nostartfiles -Wl,--no-entry $ldx \
              -Wno-logical-op-parentheses -Wno-parentheses
            runHook postBuild
          '';
          installPhase = "install -Dm444 lexer.wasm $out/lexer.wasm";
          dontFixup = true;
        };
        controleLexerWasm = pkgs.runCommand "es-module-lexer-wasm-controle" { nativeBuildInputs = [ pkgs.nodejs-slim_24 ]; } ''
          node -e '
            const fs = require("fs"), crypto = require("crypto");
            const b = fs.readFileSync("${lexerWasm}/lexer.wasm");
            const m = new WebAssembly.Module(b);
            const imp = WebAssembly.Module.imports(m), exp = WebAssembly.Module.exports(m).map(e => e.name + ":" + e.kind);
            console.log("B29 : taille", b.length, "sha256", crypto.createHash("sha256").update(b).digest("hex"));
            console.log("B29 : imports", imp.length, JSON.stringify(imp));
            console.log("B29 : exports", exp.length, exp.join(" "));
            new WebAssembly.Instance(m);
            console.log("B29 : instancié sans import");
          ' | tee $out
        '';

        # Archives npm dépaquetées puis nettoyées : tout wasm amont retiré, sauf celui d'es-module-lexer 2.3.1 remplacé par
        # le nôtre. Les archives d'origine (archivesNpm) restent telles quelles ; aucune construction ne les reçoit.
        paquetsNettoyes = pkgs.runCommand "traefik-webui-paquets-nettoyes-3.7.16" {
          nativeBuildInputs = [ pkgs.python3 ];
          liste = pkgs.lib.concatMapStrings (l: l + "\n") archivesListe;
          passAsFile = [ "liste" ];
        } ''
          mkdir -p $out
          while IFS=$'\t' read -r nom version; do
            n=$(printf '%s' "$nom" | sed 's|/|%2f|')-$version
            mkdir -p "$out/$n"
            tar -xzf ${archivesNpm}/$n.tgz -C "$out/$n" --strip-components=1 --no-same-owner --no-same-permissions
          done < $listePath
          chmod -R u+w $out
          python3 -I ${./../b29-nettoyer-wasm.py} $out ${lexerWasm}/lexer.wasm | tee $TMPDIR/nettoyage.txt
          echo "B29 : AGFzbQ restants : $(grep -rl AGFzbQ $out | wc -l) fichier(s)"
          echo "B29 : tableaux d'octets à en-tête wasm : $(grep -rlE '0, ?97, ?115, ?109|0x00, ?0x61, ?0x73, ?0x6d' $out | wc -l) fichier(s)"
          { grep -rlE '0, ?97, ?115, ?109|0x00, ?0x61, ?0x73, ?0x6d' $out || true; } | sed "s|$out/||" | head -20
          mkdir -p $out/.b29; cp $TMPDIR/nettoyage.txt $out/.b29/
        '';
        nodeModulesNettoyes = pkgs.runCommand "traefik-webui-node-modules-nettoyes-3.7.16" {
          poses = pkgs.lib.concatMapStrings (c: "${builtins.elemAt c 1}\t${builtins.elemAt c 2}\t${builtins.elemAt c 3}\n") emplacements;
          passAsFile = [ "poses" ];
        } ''
          mkdir -p $out
          while IFS=$'\t' read -r nom version lieu; do
            n=$(printf '%s' "$nom" | sed 's|/|%2f|')-$version
            mkdir -p "$out/$lieu"; cp -r ${paquetsNettoyes}/$n/. "$out/$lieu/"
          done < $posesPath
          chmod -R u+w $out
        '';
        # Dérivation écrite à part (et non par remplacement de chaîne) : la fermeture ne doit pas garder l'arbre non nettoyé.
        webuiNettoyee = pkgs.stdenv.mkDerivation {
          name = "traefik-webui-3.7.16-nettoyee";
          src = sourceWebui;
          nativeBuildInputs = [ pkgs.nodejs-slim_24 ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cp -r ${nodeModulesNettoyes} node_modules; chmod -R u+w node_modules
            export NAPI_RS_NATIVE_LIBRARY_PATH=${liaisonRolldown}/lib/rolldown-binding.linux-x64-gnu.node
            cp ${liaisonLightningcss}/lib/lightningcss.linux-x64-gnu.node node_modules/lightningcss/
            node node_modules/vite/bin/vite.js build
            runHook postBuild
          '';
          installPhase = "cp -r static $out";
        };
        temoinWasmNettoyee = webuiNettoyee.overrideAttrs (old: {
          name = "traefik-webui-3.7.16-nettoyee-temoin-wasm";
          preBuild = ''export NODE_OPTIONS="--require ${temoinWasmJs}" TEMOIN_WASM_JOURNAL=$TMPDIR/build.jsonl'';
          installPhase = ''mkdir -p $out; touch $TMPDIR/build.jsonl; cp $TMPDIR/build.jsonl $out/; cp -r static $out/static'';
        });

        # ---- B30 : Node 24.22.3 sans wasm d'amont ----
        # amaro (retrait des types TypeScript) : retiré par --without-amaro (configure.py). undici : Node charge à
        # l'exécution le fichier donné par --shared-builtin-undici/undici-path (configure.py : « Will be used instead of
        # bundled version at runtime ») ; ce fichier est notre undici.js, dont les deux llhttp sont recompilés ici avec les
        # options de deps/undici/src/build/wasm.js, par le clang wasm32 de nixpkgs (sans wasm-opt).
        sourceUndiciNode = pkgs.runCommand "node-24.22.3-deps-undici" { } ''
          tar -xf ${pkgs.nodejs-slim_24.src} node-v24.22.3/deps/undici
          cp -r node-v24.22.3/deps/undici $out
        '';
        llhttpWasm = pkgs.pkgsCross.wasi32.stdenv.mkDerivation {
          pname = "llhttp-wasm-undici";
          version = "node-24.22.3";
          src = sourceUndiciNode;
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cflags="-Ofast -fno-exceptions -fvisibility=hidden -mexec-model=reactor"
            ldflags="-Wl,-error-limit=0 -Wl,-O3 -Wl,--lto-O3 -Wl,--strip-all -Wl,--allow-undefined -Wl,--export-dynamic -Wl,--export-table -Wl,--export=malloc -Wl,--export=free -Wl,--no-entry"
            $CC $cflags $ldflags src/deps/llhttp/src/*.c -Isrc/deps/llhttp/include -o llhttp.wasm
            $CC $cflags -msimd128 $ldflags src/deps/llhttp/src/*.c -Isrc/deps/llhttp/include -o llhttp_simd.wasm
            runHook postBuild
          '';
          installPhase = "install -Dm444 -t $out llhttp.wasm llhttp_simd.wasm";
          dontFixup = true;
        };
        controleLlhttp = pkgs.runCommand "llhttp-wasm-controle" { nativeBuildInputs = [ pkgs.nodejs-slim_24 ]; } ''
          node -e '
            const fs = require("fs"), crypto = require("crypto");
            for (const n of ["llhttp", "llhttp_simd"]) {
              const a = fs.readFileSync("${sourceUndiciNode}/src/lib/llhttp/" + n + ".wasm"), b = fs.readFileSync("${llhttpWasm}/" + n + ".wasm");
              const ma = new WebAssembly.Module(a), mb = new WebAssembly.Module(b);
              const f = m => [WebAssembly.Module.imports(m).map(i => i.module + "." + i.name + ":" + i.kind).sort(), WebAssembly.Module.exports(m).map(e => e.name + ":" + e.kind).sort()];
              const [ia, ea] = f(ma), [ib, eb] = f(mb);
              const h = x => crypto.createHash("sha256").update(x).digest("hex");
              console.log("B30 :", n, "amont", a.length, h(a).slice(0, 16), "nôtre", b.length, h(b).slice(0, 16));
              console.log("B30 :", n, "imports identiques :", JSON.stringify(ia) === JSON.stringify(ib), ia.length, "/", ib.length);
              console.log("B30 :", n, "exports identiques :", JSON.stringify(ea) === JSON.stringify(eb), ea.length, "/", eb.length);
              if (JSON.stringify(ia) !== JSON.stringify(ib)) console.log("B30 : imports amont", JSON.stringify(ia), "nôtres", JSON.stringify(ib));
              if (JSON.stringify(ea) !== JSON.stringify(eb)) console.log("B30 : exports amont", JSON.stringify(ea), "nôtres", JSON.stringify(eb));
            }
          ' | tee $out
        '';
        undiciJs = pkgs.runCommand "undici-node-24.22.3-sans-wasm-amont.js" { nativeBuildInputs = [ pkgs.python3 ]; } ''
          python3 -I ${./../b30-undici.py} ${sourceUndiciNode}/undici.js $out \
            57184a16144b5bc8 ${llhttpWasm}/llhttp.wasm \
            2434215e1f7fa016 ${llhttpWasm}/llhttp_simd.wasm
        '';
        nodeSansWasm = pkgs.nodejs-slim_24.overrideAttrs (o: {
          pname = "nodejs-slim-sans-wasm-amont";
          configureFlags = (o.configureFlags or [ ]) ++ [ "--without-amaro" "--shared-builtin-undici/undici-path=${undiciJs}" ];
          # Passage 2 : test-debugger-probe-typescript lance un fichier .ts, ce qui demande amaro, retiré ici ; seul échec
          # sur 5 528 au passage 1. Ajouté à la liste CI_SKIP_TESTS de nixpkgs.
          checkFlags = map (f: if pkgs.lib.hasPrefix "CI_SKIP_TESTS=" f then f + ",test-debugger-probe-typescript" else f) (o.checkFlags or [ ]);
        });

        # N4, N5 : le binaire n'a plus d'en-tête wasm, amaro est absent, et fetch() passe par notre llhttp (serveur local).
        controleNode = pkgs.runCommand "nodejs-sans-wasm-amont-controle" { nativeBuildInputs = [ nodeSansWasm ]; } ''
          b=${nodeSansWasm}/bin/node
          {
          echo "B30 : $($b --version) ; binaire $(stat -L -c %s $b) octets"
          echo "B30 : AGFzbQ dans le binaire : $(grep -a -o AGFzbQ $b | wc -l) ; internal/deps/amaro : $(grep -a -c 'internal/deps/amaro' $b || true) ; internal/deps/undici/undici : $(grep -a -o 'internal/deps/undici/undici' $b | wc -l)"
          echo "B30 : undici.js chargé, AGFzbQ : $(grep -o AGFzbQ ${undiciJs} | wc -l)"
          $b -e '
            const http = require("http"), crypto = require("crypto");
            const vus = []; const C = WebAssembly.compile, M = WebAssembly.Module;
            const s = http.createServer((q, r) => r.end("bonjour B30")).listen(0, "127.0.0.1", async () => {
              const r = await fetch("http://127.0.0.1:" + s.address().port + "/");
              console.log("B30 : fetch", r.status, await r.text());
              s.close();
            });
          '
          $b --experimental-strip-types -e 'console.log(1)' >/dev/null 2>&1 && echo "B30 : retrait des types disponible" || echo "B30 : retrait des types indisponible (amaro absent)"
          } | tee $out
        '';
        # N6 : l'interface avec ce Node.
        webuiNodeSansWasm = webuiNettoyee.overrideAttrs (o: {
          name = "traefik-webui-3.7.16-nettoyee-node-sans-wasm";
          nativeBuildInputs = [ nodeSansWasm ];
        });

        # ---- B31 : maillon rustc 1.91.1, construit par notre rustc 1.90 (B26) ----
        # Recette rustc de nixpkgs (celle de rust_1_95 : LLVM 21.1.8), surchargée : version et source de 1.91.1 (sha256 de
        # Guix, rust-1.91), compilateur et cargo d'amorçage = ceux de B26, aucun correctif de nixpkgs (écrits pour 1.95),
        # bibliothèques vendues .a/.dll/.exe/.lib retirées comme en B26 (sommes cargo réécrites). cargo 1.91.1 : recette
        # cargo de nixpkgs, sans cargo-auditable (dont la variante d'amorçage tire le rust 1.95 à graine).
        attributsPrebuilt = pkgs.rust_1_95.packages.prebuilt.rustc; # seulement pour des attributs de plateforme (non construit)
        amorce190 = rustBootstrap190.overrideAttrs (o: {
          passthru = (o.passthru or { }) // {
            inherit (attributsPrebuilt) targetPlatforms targetPlatformsWithHostTools badTargetPlatforms;
            llvm = llvm21; llvmPackages = pkgs.llvmPackages_21; src = sourceRustc190;
          };
          meta = (o.meta or { }) // { description = "rustc 1.90.0 construit par mrustc (B26)"; };
        });
        # Passage 2 : pas d'enveloppe de nixpkgs (elle suppose un rustdoc, absent de la sortie de mrustc) ; bin/rustc de B26 porte déjà
        # son enveloppe (LD_LIBRARY_PATH).
        # Passage 3 : la bibliothèque de B26 (lib/rustlib/<cible>/lib) contient, en plus de std, les crates internes de rustc
        # (rustc_*, thin_vec…) : le bootstrap de 1.91 les trouvait deux fois (E0464). Copie « propre » : on ne garde que les
        # crates de library/Cargo.lock de rustc 1.90 (std et ses dépendances) ; librustc_driver.so passe dans lib/, comme dans
        # un rustc publié. La construction de B26 n'est pas refaite.
        amorce190Propre = (pkgs.runCommand "rust-bootstrap-mrustc-1.90.0-sysroot-propre" {
          nativeBuildInputs = [ pkgs.makeWrapper ];
        } ''
          mkdir -p $out/bin $out/lib
          cp -r ${amorce190}/lib/. $out/lib/; chmod -R u+w $out/lib
          D=$out/lib/rustlib/x86_64-unknown-linux-gnu/lib
          mv $D/librustc_driver*.so $out/lib/
          tar -xOf ${sourceRustc190Nettoyee} rustc-1.90.0-src/library/Cargo.lock | sed -n 's/^name = "\(.*\)"/\1/p' | tr - _ | sort -u > std.txt
          echo "B31 : crates de library/Cargo.lock : $(wc -l < std.txt)"
          gardes=0; retires=0
          for f in $D/*.rlib $D/*.rmeta; do
            [ -e "$f" ] || continue
            b=$(basename "$f"); c=''${b#lib}; c=''${c%.*}; c=''${c%-*}
            if grep -qx "$c" std.txt; then gardes=$((gardes+1)); else rm "$f"; retires=$((retires+1)); fi
          done
          echo "B31 : rlib gardées : $gardes ; retirées : $retires ; restant : $(ls $D | paste -sd' ' -)"
          install -Dm755 ${amorce190}/bin/.rustc-mrustc $out/bin/.rustc-mrustc
          makeWrapper $out/bin/.rustc-mrustc $out/bin/rustc --set LD_LIBRARY_PATH "$out/lib:$D"
          $out/bin/rustc --version
        '').overrideAttrs (o: {
          passthru = { inherit (amorce190) targetPlatforms targetPlatformsWithHostTools badTargetPlatforms llvm llvmPackages src; };
          meta = { description = "rustc 1.90.0 de B26, bibliothèque réduite à std"; };
        });
        # B32, passage 2 : (1) source nettoyée par version, dérivation à part, reçue par rustc ET cargo (seule la dérivation de
        # nettoyage reçoit l'archive d'origine, règle de B29) ; (2) maillons sans rustc-dev : le bootstrap 1.92 recopie la
        # bibliothèque du compilateur d'amorçage (compile.rs, cp_link_r de initial_sysroot/lib), dont rustc-src/rust (copie des
        # sources de 1.91) écrasait la source 1.92 par un lien du sysroot de stage0, Cargo.lock compris.
        sourceRustcNettoyee = { version, sha256 }:
          let
            brute = pkgs.fetchurl { url = "https://static.rust-lang.org/dist/rustc-${version}-src.tar.gz"; inherit sha256; };
          in (pkgs.runCommand "rustc-${version}-src.tar" { nativeBuildInputs = [ pkgs.python3 ]; } ''
            tar -xzf ${brute}
            chmod -R u+w rustc-${version}-src
            python3 ${./../b31-nettoyer-vendor.py} rustc-${version}-src/vendor
            tar --sort=name --mtime=@1 --owner=0 --group=0 --numeric-owner -cf $out rustc-${version}-src
          '').overrideAttrs (o: { passthru = (o.passthru or { }) // { isReleaseTarball = true; }; });
        etageRustc = { version, sha256, rustc, cargo }:
          (pkgs.rust_1_95.packages.stable.rustc-unwrapped.override {
            inherit version sha256 rustc cargo;
            rustfmt = null;
            patches = [ ];
            enableRustcDev = false;
          }).overrideAttrs (o: {
            src = sourceRustcNettoyee { inherit version sha256; };
            # B32, passage 3 : à partir de 1.92, la documentation de core pour wasm32 échoue sur un avertissement
            # (missing_docs sur `pub mod darwin {}`, -D warnings) ; les avertissements ne bloquent plus (1.91 inchangé).
            configureFlags = o.configureFlags ++ pkgs.lib.optional (pkgs.lib.versionAtLeast version "1.92") "--set=rust.deny-warnings=false";
          });
        etageCargo = { rustc, rustcAmorce, cargoAmorce }:
          pkgs.callPackage "${nixpkgs}/pkgs/development/compilers/rust/cargo.nix" {
            rustPlatform = pkgs.makeRustPlatform { rustc = rustcAmorce; cargo = cargoAmorce; };
            inherit rustc;
            auditable = false;
          };
        rustc191Brut = etageRustc {
          version = "1.91.1";
          sha256 = "08sp8idsymyrqj70sxhfjz5zx7nfl4vl4i7hc495fqczsc2y5p1q"; # Guix, rust-1.91
          rustc = amorce190Propre;
          cargo = amorce190.cargo;
        };
        rustc191 = pkgs.wrapRustcWith { rustc-unwrapped = rustc191Brut; };
        # Passage 3 : le correctif CVE-2026-5223 de nixpkgs rate un morceau, dans un fichier de tests de cargo
        # (tests/testsuite/registry.rs) ; il est repris sans ce fichier (empreinte mesurée), CVE-2026-5222 inchangé.
        cargo191 = (etageCargo { rustc = rustc191; rustcAmorce = amorce190Propre; cargoAmorce = amorce190.cargo; }).overrideAttrs (o: {
          patches = [
            (builtins.head o.patches)
            (pkgs.fetchpatch {
              name = "CVE-2026-5223-sans-tests.patch";
              url = "https://github.com/rust-lang/cargo/commit/285cebf58911eca5b7f177f5d0b1c53e1f646577.patch";
              stripLen = 1;
              extraPrefix = "src/tools/cargo/";
              excludes = [ "src/tools/cargo/tests/*" ];
              hash = "sha256-pkK+eQ3Yt4AB21ngecZbe/Fhut0BiozIJnWDHh4CTMk="; # mesurée le 28/11/2026 (b31-cargo191-hash.log)
            })
          ];
        });

        # ---- B32 : maillons 1.92 à 1.96, chacun construit par le précédent (rustc enveloppé et cargo) ----
        # Mêmes surcharges que B31 ; sha256 des sources tirés de Guix (rust-1.92 à rust-1.96), convertis.
        maillon = prec: { version, sha256 }:
          let
            brut = etageRustc { inherit version sha256; rustc = prec.rustc; cargo = prec.cargo; };
            rustc = pkgs.wrapRustcWith { rustc-unwrapped = brut; };
            cargo = (etageCargo { inherit rustc; rustcAmorce = prec.rustc; cargoAmorce = prec.cargo; }).overrideAttrs (o: {
              # Mêmes correctifs CVE que B31 (5223 sans tests), sauf à partir de 1.96 : la source 1.96.1 les contient
              # déjà (les deux s'appliquent à l'envers, à blanc ; B32 passage 4).
              patches = pkgs.lib.optionals (pkgs.lib.versionOlder version "1.96") cargo191.patches;
            });
          in { inherit brut rustc cargo; };
        chaine191 = { rustc = rustc191; cargo = cargo191; brut = rustc191Brut; };
        chaine192 = maillon chaine191 { version = "1.92.0"; sha256 = "1f6305lkp4vwj132fq232mfxdcxg0d5vymc2fpf5y9vybjkjq3cy"; };
        chaine193 = maillon chaine192 { version = "1.93.1"; sha256 = "07z02gq7x54sdbisbzcigk95h01qz0ckg52hz77g7jfrnd20l8sc"; };
        chaine194 = maillon chaine193 { version = "1.94.1"; sha256 = "056mbblkhn5ig62v09r6938qmnb09ygy32n62vvwvqqjbxi2l52c"; };
        chaine195 = maillon chaine194 { version = "1.95.0"; sha256 = "05d53hj717ildhvm3rln7821r08nzbbfk72nqcvpb5j67sl856za"; };
        chaine196 = maillon chaine195 { version = "1.96.1"; sha256 = "19xpk1pamj8v1gpi3ayfvh31smb38432ibqjmqw8b1j1ihcvbafh"; };
        rustc192 = chaine192.rustc; cargo192 = chaine192.cargo;
        rustc193 = chaine193.rustc; cargo193 = chaine193.cargo;
        rustc194 = chaine194.rustc; cargo194 = chaine194.cargo;
        rustc195 = chaine195.rustc; cargo195 = chaine195.cargo;
        rustc196 = chaine196.rustc; cargo196 = chaine196.cargo;

        # ---- B33 : l'application complète, entièrement compilée par Nix ----
        # Liaisons par notre chaîne 1.96 (mrustc → 1.90 → … → 1.96), sans cargo-auditable ; fetchCargoVendor reçoit le cargo
        # de cette plateforme (make-rust-platform.nix : « inherit cargo »). Interface : node_modules nettoyés (B29), Node sans
        # wasm d'amont (B30). traefik : recette de B21 (Go depuis hex0) avec cette interface ; image : celle de B22.
        rustPlatform196 = pkgs.makeRustPlatform { rustc = rustc196; cargo = cargo196; };
        # ---- B34 : crates des liaisons nettoyées de leur code précompilé (règle de B29, « Oui tout wasm ») ----
        # Copie du dossier de fetchCargoVendor (seule dérivation qui le reçoit, règle de B29), nettoyée par
        # b34-nettoyer-crates.py : archives ar, PE, wasm, ELF, Mach-O retirés ; node-*.lib de napi-build vidés (include_bytes!).
        # Même nom que l'original : le dossier de construction (/build/<nom>) est inscrit dans les .node (messages de panique).
        nettoyerCratesVendues = vendor: pkgs.runCommand vendor.name { nativeBuildInputs = [ pkgs.python3 ]; } ''
          cp -r ${vendor} $out
          chmod -R u+w $out
          python3 -I ${./../b34-nettoyer-crates.py} $out
        '';
        liaisonRolldownFinale = (faireLiaisonRolldown rustPlatform196 { auditable = false; }).overrideAttrs (o: {
          cargoDeps = nettoyerCratesVendues o.cargoDeps;
        });
        liaisonLightningcssFinale = (faireLiaisonLightningcss rustPlatform196 { auditable = false; }).overrideAttrs (o: {
          cargoDeps = nettoyerCratesVendues o.cargoDeps;
        });
        webuiFinale = pkgs.stdenv.mkDerivation {
          name = "traefik-webui-3.7.16-finale";
          src = sourceWebui;
          nativeBuildInputs = [ nodeSansWasm ];
          dontConfigure = true;
          buildPhase = ''
            runHook preBuild
            cp -r ${nodeModulesNettoyes} node_modules; chmod -R u+w node_modules
            export NAPI_RS_NATIVE_LIBRARY_PATH=${liaisonRolldownFinale}/lib/rolldown-binding.linux-x64-gnu.node
            cp ${liaisonLightningcssFinale}/lib/lightningcss.linux-x64-gnu.node node_modules/lightningcss/
            node node_modules/vite/bin/vite.js build
            runHook postBuild
          '';
          installPhase = "cp -r static $out";
        };
        # F6 : témoin de B27 (préchargement NODE_OPTIONS), appliqué à webuiFinale, comme temoinWasmNettoyee en B29.
        temoinWasmFinale = webuiFinale.overrideAttrs (old: {
          name = "traefik-webui-3.7.16-finale-temoin-wasm";
          preBuild = ''export NODE_OPTIONS="--require ${temoinWasmJs}" TEMOIN_WASM_JOURNAL=$TMPDIR/build.jsonl'';
          installPhase = ''mkdir -p $out; touch $TMPDIR/build.jsonl; cp $TMPDIR/build.jsonl $out/; cp -r static $out/static'';
        });
        traefikFinal = traefik.overrideAttrs (old: {
          pname = "traefik-complet-nix";
          preBuild = builtins.replaceStrings
            [ ''test "$(ls -A webui/static)" = "DONT-EDIT-FILES-IN-THIS-DIRECTORY.md" || { echo "B21 : webui/static inattendu : $(ls -A webui/static)"; exit 1; }'' ]
            [ ''cp -r ${webuiFinale}/. webui/static/; chmod -R u+w webui/static; echo "B33 : webui/static : $(find webui/static -type f | wc -l) fichiers"'' ]
            old.preBuild;
        });
        imageFinale = pkgs.dockerTools.buildLayeredImage {
          name = "traefik";
          tag = "3.7.16-complet";
          extraCommands = ''
            mkdir -p etc
            printf 'root:x:0:0:root:/root:/sbin/nologin\nnonroot:x:65532:65532:nonroot:/home/nonroot:/sbin/nologin\n' > etc/passwd
            printf 'root:x:0:\nnonroot:x:65532:\n' > etc/group
          '';
          config = {
            Entrypoint = [ "${traefikFinal}/bin/traefik" ];
            User = "65532:65532";
            Env = [ "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt" ];
          };
        };
        # Jalon B38 (30/11/2026) : la même image en disposition OCI, construite ici, pour que le digest du manifeste poussé
        # dans Zot soit une sortie de Nix (le sujet de la provenance de B36 est le tar.gz). Prédictions : resultats/b38-predictions.md.
        imageOci = pkgs.runCommand "traefik-oci-3.7.16-complet" { nativeBuildInputs = [ pkgs.python3 ]; } ''
          python3 -I ${./../b38-oci.py} ${imageFinale} $out 3.7.16-complet
        '';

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
      legacyPackages.${system} = { trace = construire pkgsTrace; chaineGo = pkgs.chaineGo; };
    };
}
