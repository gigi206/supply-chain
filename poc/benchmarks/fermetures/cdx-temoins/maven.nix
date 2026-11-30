# Témoin Maven (30/11/2026) : scénario maven_e2e du corpus de Hermeto construit par buildMavenPackage (nixpkgs 9de57ddb).
# Un but de cyclonedx-maven-plugin 2.9.3 est appelé dans la dérivation qui télécharge (le plugin y est récupéré) puis
# dans la construction, sans réseau, qui écrit le SBOM dans le bac à sable. src est la copie de travail du scénario,
# hors de git.
# (journal 1 : makeAggregateBom refuse le mode hors ligne de Maven, « Goal requires online mode ». Journal 2 : but au
#  choix, et mvnOffline réglable ; avec horsLigne = false, Maven tourne sans -o, mais toujours sans réseau.)
{ src, mvnHash, but ? "makeAggregateBom", horsLigne ? true }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  projet = pkgs.maven.buildMavenPackage {
    pname = "cdx-temoin-maven";
    version = "0.0.1";
    src = /. + src;
    inherit mvnHash;
    mvnOffline = horsLigne;
    mvnParameters = "-s settings.xml org.cyclonedx:cyclonedx-maven-plugin:2.9.3:${but}";
    doCheck = false;
    installPhase = ''
      mkdir -p $out
      cp target/bom.json target/bom.xml $out/
      ls target > $out/target.txt
    '';
  };
in
{
  inherit projet;
  depot = projet.fetchedMavenDeps;
  outils = pkgs.symlinkJoin {
    name = "cdx-temoin-maven-outils";
    paths = [ pkgs.maven pkgs.maven.jdk ];
  };
}
