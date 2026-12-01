# Bornes restantes, huitième passe, gomod (01/12/2026). Recette de ../test2-temoins/proxyvendor.nix (témoin X3' de test2),
# réécrite ici à l'identique sauf deux arguments de buildGo127Module, pname propre à chaque essai et proxyVendor, et des
# arguments en plus (extra) pour les témoins d'évaluation. proxyvendor.nix n'est pas modifié.
# (corrigé le 01/12/2026 après le passage à sec n-gomod9-sec-1 : GOFLAGS passé en argument à buildGo127Module fait échouer
#  l'évaluation, « The `env` attribute set cannot contain any attributes passed to derivation », même vide : module.nix ne
#  l'exclut pas des arguments de la dérivation (excludeDrvArgNames, l. 11 à 13) et le pose aussi dans env (l. 240). Ce sont
#  maintenant deux témoins d'évaluation, GE1 (argument GOFLAGS) et GE2 (env.GOFLAGS de la recette, que module.nix remplace,
#  l. 222) ; le consommateur -mod=mod reçoit GOFLAGS par overrideAttrs, après le calcul de module.nix)
#   ge1, ge2  : la recette avec GOFLAGS = [ "-mod=mod" ], ou avec env.GOFLAGS = "-mod=mod", évaluée seulement ;
#   fodVendor : la FOD goModules en mode vendor (proxyVendor = false, go mod vendor, module.nix l. 163 à 168), avec
#               GOPROXY=file:// sur l'ancienne sortie proxyVendor (précédée du proxy altéré si alterne), env complété par
#               envSup, et la ligne « gs-env: » de n-gosum.nix ;
#   consoMod  : le consommateur en proxyVendor, env.GOFLAGS préfixé de -mod=mod par overrideAttrs, goModules remplacé par
#               la FOD donnée (l'ancienne sortie, ou T1B de n-gosum.nix telle que la reprend n-gomod-conso.nix).
{ vendorHash, x, goSumGr, proxyAlt }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  srcNix = builtins.storePath /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source;
  webui = builtins.storePath /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0;
  ancien = builtins.storePath /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules;
  sept = import ./n-gomod-conso.nix { inherit vendorHash x goSumGr proxyAlt; };
  alt = builtins.path { path = /. + proxyAlt; name = "proxy-altere"; };
  recette = { nom, src, proxyVendor, vendorHash, extra ? { } }: pkgs.buildGo127Module ({
    pname = "cdx-temoin-n-gomod9-${nom}";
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
  } // extra);
in
{
  inherit (sept) t1b base;
  srcGr = sept.t1b.src;
  inherit srcNix;
  fodVendor = { nom, sourceGr, alterne, envSup ? { }, vendorHash }:
    ((recette { inherit nom vendorHash; src = if sourceGr then sept.t1b.src else srcNix; proxyVendor = false; }).goModules).overrideAttrs (m: {
      env = (m.env or { }) // { GOPROXY = (if alterne then "file://${alt}," else "") + "file://${ancien}"; } // envSup;
      preBuild = ''
        for v in GOPROXY GOSUMDB GONOSUMDB GOFLAGS GOINSECURE; do echo "gs-env: $v=$(go env $v)"; done
      '' + (m.preBuild or "");
    });
  ge1 = recette { nom = "ge1"; src = srcNix; proxyVendor = true; inherit vendorHash; extra = { GOFLAGS = [ "-mod=mod" ]; }; };
  ge2 = recette { nom = "ge2"; src = srcNix; proxyVendor = true; inherit vendorHash; extra = { env = { CGO_ENABLED = 0; GOFLAGS = "-mod=mod"; }; }; };
  consoMod = { nom, sourceGr, modulesT1B }:
    (recette { inherit nom vendorHash; src = if sourceGr then sept.t1b.src else srcNix; proxyVendor = true; }).overrideAttrs (a: {
      env = a.env // { GOFLAGS = "-mod=mod " + a.env.GOFLAGS; };
      goModules = if modulesT1B then sept.t1b else sept.base.goModules;
    });
}
