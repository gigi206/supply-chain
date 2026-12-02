# Bornes restantes, onzième passe, gomod (02/12/2026). Reprend n-gomod9.nix (T1B, recette d'origine, sources),
# n-gomod10.nix (fodGd) et n-gomod11.nix (consoCrochet, sourceVendor) sans les modifier, et réécrit à l'identique leur
# recette de banc (pname propre à cette passe).
#   gh2s, gh3s : consoCrochet de n-gomod11.nix sous attributs structurés (pname cdx-temoin-n-gomod11-gh2s et -gh3s) :
#                FOD de T1B et source d'origine (go.sum complet) avec le crochet ; source de T1B sans le crochet ;
#   gk         : la FOD de T1B, nom propre, avec le crochet de peirates (export GOFLAGS="$GOFLAGS -mod=mod") à la fin de
#                son preBuild, suivi d'une ligne « gk-env: » ; même empreinte X ;
#   pf         : la FOD des modules de peirates (nixpkgs épinglé), nom propre, avec HTTPS_PROXY et https_proxy vers le
#                proxy de banc (env : sous attributs structurés, setup.sh les exporte après les variables impures posées
#                par Nix), des lignes « pf-env: » et « pf-proxy: » après le crochet, et un postBuild qui relève go.sum et
#                les fichiers des deux caches de la base de sommes, avant que l'installation n'efface cache/download/sumdb.
#                x = true ajoute -x à env.GOFLAGS ; goproxy, s'il est donné, pose env.GOPROXY (sinon GOPROXY reste la
#                variable impure, vide sous le démon) ; sumdbOff = true pose env.GOSUMDB = "off" ;
#   pfBase     : le chemin de base des proxys file:// de PF1 et PF2 : la sortie de PF0, ou (baseOrigine = true) la FOD
#                d'origine de peirates, substituable ;
#   gdf        : la FOD des modules de la recette d'origine (proxyVendor), source = sourceVendor (dossier vendor/
#                modifié), nom propre, GOPROXY = l'ancienne sortie : buildGoModule refuse un dossier vendor/ (module.nix,
#                l. 150 à 153) ;
#   gdp        : la recette d'origine, source = sourceVendor, rien d'autre : sa FOD garde le nom et l'empreinte de
#                l'ancienne sortie, donc le même chemin, déjà valide ; un postBuild relève GOFLAGS et vendor/ ;
#   gdtSource  : la source d'origine plus vendor/ = fodGd (non modifié) ;
#   gdt, gd5   : fetchzip sur le serveur HTTP de banc (127.0.0.1:18480) de l'archive de gdtSource, ou de celle de
#                sourceVendor, sous l'empreinte hOrig (celle de gdtSource) ;
#   gd4c       : consommateur à vendorHash = null de fetchzip(sourceVendor) sous l'empreinte hGot (le « got: » de GD5).
{ vendorHash, x, goSumGr, proxyAlt, v0, proxyAltPe ? null, proxy ? "http://127.0.0.1:18477", baseOrigine ? false,
  hOrig ? "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=", hGot ? "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  neuf = import ./n-gomod9.nix { inherit vendorHash x goSumGr proxyAlt; };
  dix = import ./n-gomod10.nix { inherit vendorHash x goSumGr proxyAlt v0; };
  onze = import ./n-gomod11.nix { inherit vendorHash x goSumGr proxyAlt v0; };
  webui = builtins.storePath /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0;
  ancien = builtins.storePath /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules;
  recette = { nom, src, proxyVendor, vendorHash }: pkgs.buildGo127Module {
    pname = "cdx-temoin-n-gomod12-${nom}";
    version = "3.0.0";
    inherit src vendorHash proxyVendor;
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
  };
  court = "sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\\1…|g'";
  pf = { nom, x ? false, goproxy ? null, sumdbOff ? false }: pkgs.peirates.goModules.overrideAttrs (m: {
    name = "cdx-temoin-n-gomod12-${nom}-go-modules";
    env = m.env // { HTTPS_PROXY = proxy; https_proxy = proxy; }
      // (if x then { GOFLAGS = m.env.GOFLAGS + " -x"; } else { })
      // (if goproxy == null then { } else { GOPROXY = goproxy; })
      // (if sumdbOff then { GOSUMDB = "off"; } else { });
    preBuild = m.preBuild + ''
      for v in GOPROXY GOSUMDB GONOSUMDB GOFLAGS GOPRIVATE GONOPROXY; do echo "pf-env: $v=$(go env $v | ${court})"; done
      for v in HTTPS_PROXY https_proxy NO_PROXY no_proxy; do
        if [ -z "''${!v+x}" ]; then echo "pf-proxy: $v absente"
        else y=''${!v}
          if [ -z "$y" ]; then echo "pf-proxy: $v définie, vide"
          elif [[ "$y" =~ ^http://127\.0\.0\.1:[0-9]+$ ]]; then echo "pf-proxy: $v=$y"
          else echo "pf-proxy: $v définie, ''${#y} caractères"; fi
        fi
      done
      echo "pf-gosum: avant, go.sum $([ -f go.sum ] && echo "présent, $(wc -l < go.sum) lignes" || echo absent)"
    '';
    postBuild = (m.postBuild or "") + ''
      echo "pf-gosum: après go mod download, go.sum $([ -f go.sum ] && echo "présent, $(wc -l < go.sum) lignes" || echo absent)"
      for d in "$GOPATH/pkg/mod/cache/download/sumdb" "$GOPATH/pkg/sumdb"; do
        echo "pf-sumdb: ''${d#$GOPATH/} : $( { find "$d" -type f 2> /dev/null || true; } | wc -l) fichiers"
        { find "$d" -type f 2> /dev/null || true; } | sed "s|^$GOPATH/|pf-sumdb:   |" | sort | head -6 || true
      done
    '';
  });
  pf0 = pf { nom = "pf0"; x = true; };
  pfBase = if baseOrigine then pkgs.peirates.goModules else pf0;
  altPe = if proxyAltPe == null then null else builtins.path { path = /. + proxyAltPe; name = "proxy-altere-pe"; };
  pfAlt = { nom, sumdbOff }: pf {
    inherit nom sumdbOff;
    x = true;
    goproxy = "file://${altPe},file://${pfBase}";
  };
  gdtSource = pkgs.runCommand "cdx-temoin-n-gomod12-gdt-source" { } ''
    cp -r ${neuf.srcNix} $out
    chmod -R u+w $out
    test ! -e $out/vendor
    cp -r ${dix.fodGd} $out/vendor
  '';
  zip = { nom, fichier, hash }: pkgs.fetchzip {
    name = "cdx-temoin-n-gomod12-${nom}-source";
    url = "http://127.0.0.1:18480/${fichier}.tar.gz";
    inherit hash;
  };
in
{
  inherit (neuf) t1b base srcNix;
  inherit (dix) fodGd;
  inherit (onze) sourceVendor vendorModifie;
  inherit gdtSource pf0 pfBase;
  gh2s = onze.consoCrochet { nom = "gh2s"; modulesT1B = true; srcComplete = true; structures = true; };
  gh3s = onze.consoCrochet { nom = "gh3s"; modulesT1B = true; crochet = false; structures = true; };
  gk = neuf.t1b.overrideAttrs (m: {
    name = "cdx-temoin-n-gomod12-gk-go-modules";
    preBuild = m.preBuild + ''
      export GOFLAGS="$GOFLAGS -mod=mod"
      echo "gk-env: GOFLAGS=$(go env GOFLAGS)"
    '';
  });
  pf1 = pfAlt { nom = "pf1"; sumdbOff = false; };
  pf2 = pfAlt { nom = "pf2"; sumdbOff = true; };
  peOrigine = pkgs.peirates.goModules;
  gdf = (neuf.base.overrideAttrs (a: { src = onze.sourceVendor; pname = "cdx-temoin-n-gomod12-gdf"; })).goModules.overrideAttrs (m: {
    env = m.env // { GOPROXY = "file://${ancien}"; };
  });
  gdp = neuf.base.overrideAttrs (a: {
    src = onze.sourceVendor;
    postBuild = (a.postBuild or "") + ''
      echo "gp-env: GOFLAGS=$(go env GOFLAGS) ; GOPROXY=$(go env GOPROXY | ${court}) ; vendor/modules.txt $([ -f vendor/modules.txt ] && echo présent || echo absent)"
    '';
  });
  gdt = zip { nom = "gdt"; fichier = "origine"; hash = hOrig; };
  gd5 = zip { nom = "gd5"; fichier = "modifie"; hash = hOrig; };
  gd4c = recette { nom = "gd4c"; vendorHash = null; proxyVendor = false; src = zip { nom = "gd5"; fichier = "modifie"; hash = hGot; }; };
}
