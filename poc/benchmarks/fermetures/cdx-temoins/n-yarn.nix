# Cases N, yarn 4 (01/12/2026) : fetchYarnBerryDeps de nixpkgs 9de57ddb (yarn-berry_4, yarn-berry-fetcher 1.3.2, le même
# que pour Traefik dans test2) sur un petit projet fait à la main (n-yarn.sh). src : dossier du projet ; hash : empreinte de
# la sortie ; missingHashes : chemin d'un missing-hashes.json, ou null.
{ src, hash, missingHashes ? null }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  s = builtins.path { path = /. + src; name = "cdx-temoin-n-yarn-src"; };
  mh = if missingHashes == null then { } else {
    missingHashes = builtins.path { path = /. + missingHashes; name = "missing-hashes.json"; };
  };
in
pkgs.yarn-berry_4.fetchYarnBerryDeps ({ src = s; inherit hash; } // mh)
