# Témoin generic (30/11/2026 en UTC ; la première version disait 01/12) : le verrou artifacts.lock.yaml de Hermeto, converti en JSON sur le poste (Nix ne lit pas le YAML),
# puis un fetchurl par artefact, avec la somme du verrou passée telle quelle (hash = "sha256:<hex>" ; fetchurl de nixpkgs
# 9de57ddb, default.nix l. 317-333, sépare l'algorithme et la valeur). Les entrées de type maven suivent la règle d'URL de
# Hermeto 0.64.0 (generic/models.py, l. 270-320) : groupe en chemin, artifactId-version[-classifier].extension.
# Le nom dans le store est le nom de fichier du verrou (sans dossier), sinon celui que Hermeto calcule.
{ verrou }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  lib = pkgs.lib;
  l = builtins.fromJSON (builtins.readFile (/. + verrou));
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
  url = x:
    if estMaven x then
      let a = x.attributes; in
      "${lib.removeSuffix "/" a.repository_url}/${lib.replaceStrings [ "." ] [ "/" ] a.group_id}/${a.artifact_id}/${a.version}/${fichierMaven a}"
    else x.download_url;
  nom = x:
    if (x.filename or "") != "" then baseNameOf x.filename
    else if estMaven x then fichierMaven x.attributes
    else baseNameOf x.download_url;
  fichier = x: pkgs.fetchurl { url = url x; name = nom x; hash = x.checksum; };
  fichiers = map fichier l.artifacts;
in
{
  inherit fichiers;
  urls = map url l.artifacts;
  tout = pkgs.linkFarm "cdx-temoin-generic" (map (f: { name = f.name; path = f; }) fichiers);
}
