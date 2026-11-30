# Témoin « yarn par Nix » : cache yarn par fetchYarnBerryDeps (nixpkgs 9de57ddb), interface web par
# yarnBerryConfigHook, puis binaire proxyVendor avec cette interface. test2 n'est pas modifié.
{ yarnHash, vendorHash }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  src = builtins.storePath /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source;
  webuiSrc = "${src}/webui";
  missingHashes = ./missing-hashes.json;

  offlineCache = pkgs.yarn-berry_4.fetchYarnBerryDeps {
    src = webuiSrc;
    inherit missingHashes;
    hash = yarnHash;
  };

  webui = pkgs.stdenv.mkDerivation {
    pname = "traefik-webui";
    version = "3.0.0-yarn-nix";
    src = webuiSrc;
    nativeBuildInputs = [
      pkgs.nodejs_24
      pkgs.yarn-berry_4
      pkgs.yarn-berry_4.yarnBerryConfigHook
    ];
    inherit offlineCache missingHashes;
    buildPhase = ''
      runHook preBuild
      yarn --version
      yarn build
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      mkdir -p "$out"
      cp -r static/. "$out/"
      runHook postInstall
    '';
    dontFixup = true;
  };

  traefik = pkgs.buildGo127Module {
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
  };
in
{
  inherit offlineCache webui traefik;
}
