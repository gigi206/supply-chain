# Témoin sbomnix sur une cible de flake (01/12/2026). Gabarit copié en flake.nix, hors de git, à côté du verrou de generic_e2e
# en JSON (verrou.json) et de parametres.json ({ "meta": true } ou { "meta": false }). Les artefacts sont des URL simples (pas
# d'entrée maven dans ce scénario), récupérés comme dans generic.nix : même nom, même somme, donc même chemin de sortie.
# Avec meta : chaque fichier reçoit meta.license = MIT, posée à la main par le témoin (c'est la licence déclarée par
# is-number 7.0.0 dans son package.json), et chaque fichier est aussi exposé sous packages.<système>.<nom du fichier>.
{
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  outputs = { self, nixpkgs }:
    let
      p = builtins.fromJSON (builtins.readFile ./parametres.json);
      l = builtins.fromJSON (builtins.readFile ./verrou.json);
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      lib = nixpkgs.lib;
      nom = x: if (x.filename or "") != "" then baseNameOf x.filename else baseNameOf x.download_url;
      fichier = x: pkgs.fetchurl ({ url = x.download_url; name = nom x; hash = x.checksum; }
        // lib.optionalAttrs p.meta { meta.license = lib.licenses.mit; });
      fichiers = map fichier l.artifacts;
      tout = pkgs.linkFarm "cdx-temoin-generic" (map (f: { name = f.name; path = f; }) fichiers);
    in
    {
      packages.x86_64-linux = { default = tout; inherit tout; }
        // lib.optionalAttrs p.meta (builtins.listToAttrs (map (f: { name = f.name; value = f; }) fichiers));
    };
}
