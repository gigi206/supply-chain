# Témoin d'exposition des variables impures (restes qui demandent sudo, 01/12/2026) : une dérivation à sortie fixe quelconque,
# sans netrcPhase, qui déclare CDX_TEMOIN_U et CDX_TEMOIN_P dans impureEnvVars. Son journal de construction, lisible par
# l'utilisateur qui la lance, donne la LONGUEUR de chaque valeur reçue, jamais la valeur. La sortie est fixe (« temoin »), et
# phase entre dans le nom, pour que chaque phase construise une sortie neuve au lieu de retrouver celle d'une autre.
{ phase }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
in
pkgs.runCommand "cdx-temoin-impure-${phase}" {
  outputHash = builtins.hashString "sha256" "temoin\n";
  outputHashAlgo = "sha256";
  outputHashMode = "flat";
  impureEnvVars = [ "CDX_TEMOIN_U" "CDX_TEMOIN_P" ];
} ''
  echo "longueurs reçues : CDX_TEMOIN_U ''${#CDX_TEMOIN_U} ; CDX_TEMOIN_P ''${#CDX_TEMOIN_P}"
  echo temoin > $out
''
