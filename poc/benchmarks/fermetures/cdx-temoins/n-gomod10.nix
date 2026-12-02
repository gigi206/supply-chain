# Bornes restantes, neuvième passe, gomod (02/12/2026). Reprend n-gomod9.nix (T1B, recette d'origine, source, FOD en mode
# vendor) sans le modifier, et réécrit à l'identique sa recette de banc (pname propre à cette passe).
#   consoCrochet : consommateur en proxyVendor dont -mod=mod est posé par un crochet du shell, sous la forme de peirates
#                  (pkgs/by-name/pe/peirates/package.nix, l. 24 à 26 : export GOFLAGS="$GOFLAGS -mod=mod" dans preBuild),
#                  ajouté au preBuild de la recette (copie de webui), suivi d'une ligne « gh-env: » qui relève GOFLAGS vu
#                  par go ; env.GOFLAGS de la dérivation n'est pas touché. Source de T1B ; goModules = la FOD de T1B
#                  (contenu altéré) ou l'ancienne sortie (témoin). peirates a __structuredAttrs = true, cette recette non ;
#   fodGd        : la FOD en mode vendor de n-gomod9.nix (fodVendor, nom gd0), source d'origine, modules d'origine en
#                  file://, GOSUMDB=off, sous l'empreinte V0 relevée par GV3 (huitième passe) ;
#   vendorAltere : une dérivation ordinaire (pas une FOD) qui recopie fodGd et ajoute au dossier du module
#                  cloud.google.com/go/auth/oauth2adapt un fichier zz_cdx_temoin.go, du même paquet, dont la fonction init
#                  écrit « cdx-temoin : code altere execute » sur la sortie d'erreur ; vendor/modules.txt n'est pas touché ;
#   consoVendor  : consommateur en mode vendor (proxyVendor = false, vendorHash = V0), source d'origine, goModules
#                  remplacé par overrideAttrs (fodGd, ou vendorAltere). La FOD propre à la recette n'est alors pas construite.
{ vendorHash, x, goSumGr, proxyAlt, v0 }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  neuf = import ./n-gomod9.nix { inherit vendorHash x goSumGr proxyAlt; };
  webui = builtins.storePath /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0;
  recette = { nom, src, proxyVendor, vendorHash }: pkgs.buildGo127Module {
    pname = "cdx-temoin-n-gomod10-${nom}";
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
  fodGd = neuf.fodVendor { nom = "gd0"; sourceGr = false; alterne = false; envSup = { GOSUMDB = "off"; }; vendorHash = v0; };
  vendorAltere = pkgs.runCommand "cdx-temoin-n-gomod10-gd1-vendor-altere" { } ''
    cp -r ${fodGd} $out
    chmod -R u+w $out
    d=$out/cloud.google.com/go/auth/oauth2adapt
    test -d $d
    p=$(grep -h -m1 '^package ' $(ls $d/*.go | grep -v '_test\.go$') | head -1 | awk '{print $2}')
    test -n "$p"
    printf 'package %s\n\nfunc init() { println("cdx-temoin : code altere execute") }\n' "$p" > $d/zz_cdx_temoin.go
  '';
in
{
  inherit (neuf) t1b base srcNix srcGr;
  inherit fodGd vendorAltere;
  consoCrochet = { nom, modulesT1B }:
    (recette { inherit nom vendorHash; src = neuf.srcGr; proxyVendor = true; }).overrideAttrs (a: {
      goModules = if modulesT1B then neuf.t1b else neuf.base.goModules;
      preBuild = a.preBuild + ''
        export GOFLAGS="$GOFLAGS -mod=mod"
        echo "gh-env: GOFLAGS=$(go env GOFLAGS)"
      '';
    });
  consoVendor = { nom, altere }:
    (recette { inherit nom; vendorHash = v0; src = neuf.srcNix; proxyVendor = false; }).overrideAttrs (a: {
      goModules = if altere then vendorAltere else fodGd;
    });
}
