# Outils des restes (30/11/2026), tous de nixpkgs 9de57ddb, du cache binaire : uv, cdxgen, bundix, Python 3.12 et
# cyclonedx-py. yarn1 : dépendances du scénario yarn_classic_e2e par fetchYarnDeps, node_modules par yarnConfigHook,
# sans scripts. src est la copie de travail du scénario, hors de git.
{ src ? null, yarnHash ? "" }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  racine = /. + src;
in
{
  uv = pkgs.uv;
  cdxgen = pkgs.cdxgen;
  bundix = pkgs.bundix;
  python = pkgs.python312;
  cyclonedx-py = pkgs.cyclonedx-python;
  node = pkgs.symlinkJoin { name = "cdx-temoin-node-yarn1"; paths = [ pkgs.nodejs pkgs.yarn ]; };
  yarnDeps = pkgs.fetchYarnDeps { yarnLock = racine + "/yarn.lock"; hash = yarnHash; };
  yarnModules = pkgs.stdenv.mkDerivation {
    pname = "cdx-temoin-yarn1-modules";
    version = "0";
    src = racine;
    yarnOfflineCache = pkgs.fetchYarnDeps { yarnLock = racine + "/yarn.lock"; hash = yarnHash; };
    nativeBuildInputs = [ pkgs.nodejs pkgs.yarn pkgs.yarnConfigHook ];
    dontBuild = true;
    dontCheckForBrokenSymlinks = true;
    installPhase = ''
      mkdir -p $out
      cp -a node_modules $out/
    '';
  };
}
