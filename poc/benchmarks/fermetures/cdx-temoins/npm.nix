# Témoin npm (30/11/2026) : paquets du scénario npm_smoketest_lockfile3 du corpus de Hermeto récupérés par importNpmLock
# (nixpkgs 9de57ddb), node_modules installé par son crochet, sans scripts. src est la copie de travail du scénario,
# hors de git. isPositiveHash : vide pour laisser importNpmLock suivre le verrou (git+ssh), ou l'empreinte d'une source
# GitHub de remplacement (packageSourceOverrides), prise au premier téléchargement.
# (journal 1 : importNpmLock lit « file:is-number-7.0.0.tgz » comme un chemin relatif, faute de « :// », et échoue ;
#  isNumberLocal remplace cette entrée par l'archive du scénario.)
{ src, isPositiveHash ? "", isNumberLocal ? false }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  racine = /. + src;
  remplacement = pkgs.lib.optionalAttrs isNumberLocal {
    "node_modules/is-number" = racine + "/is-number-7.0.0.tgz";
  } // pkgs.lib.optionalAttrs (isPositiveHash != "") {
    "node_modules/is-positive" = pkgs.fetchFromGitHub {
      owner = "kevva";
      repo = "is-positive";
      rev = "97edff6f525f192a3f83cea1944765f769ae2678";
      hash = isPositiveHash;
    };
  };
  deps = pkgs.importNpmLock {
    npmRoot = racine;
    packageSourceOverrides = remplacement;
  };
in
{
  inherit deps;
  modules = pkgs.buildNpmPackage {
    pname = "cdx-temoin-npm";
    version = "0";
    src = racine;
    npmDeps = deps;
    npmConfigHook = pkgs.importNpmLock.npmConfigHook;
    dontNpmBuild = true;
    npmFlags = [ "--ignore-scripts" ];
    # (journal 2 : les 5 liens des espaces de travail, relatifs à la racine du projet, pendaient dans $out, qui ne
    #  garde que node_modules ; le contrôle de nixpkgs refusait la sortie. Le témoin les recopie dans un projet complet.)
    dontCheckForBrokenSymlinks = true;
    installPhase = ''
      mkdir -p $out
      cp -a node_modules $out/
    '';
  };
  outils = pkgs.symlinkJoin {
    name = "cdx-temoin-npm-outils";
    paths = [ pkgs.nodejs ];
  };
}
