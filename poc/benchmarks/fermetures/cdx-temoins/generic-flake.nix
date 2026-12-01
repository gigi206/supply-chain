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
      # (ajouté après le journal cdx-temoin-sbomnix-flake-1 : avec "nomPaquet": true, le nom dans le store perd son extension
      #  .tgz, car sbomnix écarte des métadonnées tout nom qui ressemble à une archive, artifacts.py ; absent, rien ne change)
      # (ajouté pour les restes, deuxième passe : entrées maven, avec la règle d'URL de generic.nix ; avec "pnameVersion", pname
      #  et version viennent des attributs maven du verrou ; avec "meta", elles sont exposées sous leur artifact_id ; la licence
      #  posée est l'attribut de lib.licenses nommé par "licence", mit par défaut. Sans entrée maven ni "licence", rien ne change.)
      extensions = {
        pom = "pom"; jar = "jar"; maven-plugin = "jar"; ear = "ear"; ejb = "jar"; ejb-client = "jar";
        javadoc = "jar"; javadoc-source = "jar"; rar = "rar"; test-jar = "jar"; war = "war";
      };
      extension = t: extensions.${t} or t;
      estMaven = x: (x.type or "") == "maven";
      fichierMaven = a:
        "${a.artifact_id}-${a.version}"
        + lib.optionalString ((a.classifier or "") != "") "-${a.classifier}"
        + ".${extension (a.type or "jar")}";
      urlDe = x:
        if estMaven x then
          let a = x.attributes; in
          "${lib.removeSuffix "/" a.repository_url}/${lib.replaceStrings [ "." ] [ "/" ] a.group_id}/${a.artifact_id}/${a.version}/${fichierMaven a}"
        else x.download_url;
      brut = x: if (x.filename or "") != "" then baseNameOf x.filename
        else if estMaven x then fichierMaven x.attributes
        else baseNameOf x.download_url;
      nom = x: if p.nomPaquet or false then lib.removeSuffix ".tgz" (brut x) else brut x;
      attr = n: if p.nomPaquet or false then builtins.head (builtins.match "(.*)-[0-9].*" n) else n;
      # (ajouté pour l'erratum des restes : avec "pnameVersion": true, fetchurl reçoit pname et version, tirés du nom sans
      #  extension, au lieu de name ; absent, rien ne change)
      pv = x: builtins.match "(.*)-([0-9].*)" (nom x);
      identite = x: if p.pnameVersion or false
        then (if estMaven x then { pname = x.attributes.artifact_id; version = x.attributes.version; }
              else { pname = builtins.elemAt (pv x) 0; version = builtins.elemAt (pv x) 1; })
        else { name = nom x; };
      licence = lib.licenses.${p.licence or "mit"};
      fichier = x: pkgs.fetchurl ({ url = urlDe x; hash = x.checksum; } // identite x
        // lib.optionalAttrs p.meta { meta.license = licence; });
      paires = map (x: { inherit x; f = fichier x; }) l.artifacts;
      fichiers = map (q: q.f) paires;
      # (ajouté après le journal cdx-temoin-restes2-maven-1 : avec "attrNom": true, chaque fichier est exposé sous son nom dans
      #  le store, extension comprise ; absent, rien ne change)
      expose = q: if p.attrNom or false then q.f.name else if estMaven q.x then q.x.attributes.artifact_id else attr q.f.name;
      tout = pkgs.linkFarm "cdx-temoin-generic" (map (f: { name = f.name; path = f; }) fichiers);
    in
    {
      packages.x86_64-linux = { default = tout; inherit tout; }
        // lib.optionalAttrs p.meta (builtins.listToAttrs (map (q: { name = expose q; value = q.f; }) paires));
    };
}
