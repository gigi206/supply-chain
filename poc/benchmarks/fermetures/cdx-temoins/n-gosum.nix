# Cases N, gomod (01/12/2026) : contrôle de go.sum dans la FOD des modules de buildGoModule (proxyVendor).
# Reprend goModules de ../test2-temoins/proxyvendor.nix (témoin X3' de test2), avec trois changements :
#   - GOPROXY=file:// sur la sortie proxyVendor déjà construite : la FOD ne télécharge rien ;
#   - un nom propre à l'essai : à nom et empreinte égaux, la sortie déjà valide ne serait pas reconstruite ;
#   - go env relevé dans le journal de construction (ligne « gs-env: »).
# goSumAltere : chemin d'un go.sum qui remplace celui de la source ; null laisse la source inchangée.
{ nom, vendorHash, goSumAltere ? null }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  ancien = builtins.storePath /nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules;
  srcNix = builtins.storePath /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source;
  gs = if goSumAltere == null then null else builtins.path { path = /. + goSumAltere; name = "go.sum-altere"; };
  src =
    if gs == null then srcNix
    else pkgs.runCommand "source-gosum-altere" { } ''
      cp -r ${srcNix} $out
      chmod u+w $out $out/go.sum
      cp ${gs} $out/go.sum
    '';
  base = import ../test2-temoins/proxyvendor.nix { inherit vendorHash; };
in
((base.overrideAttrs (a: { inherit src; })).goModules).overrideAttrs (m: {
  name = "cdx-temoin-n-gosum-${nom}-go-modules";
  env = (m.env or { }) // { GOPROXY = "file://${ancien}"; };
  preBuild = ''
    for v in GOPROXY GOSUMDB GONOSUMDB GOFLAGS GOINSECURE; do echo "gs-env: $v=$(go env $v)"; done
  '' + (m.preBuild or "");
})
