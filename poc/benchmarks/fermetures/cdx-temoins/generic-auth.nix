# Témoin generic, authentification et URL injoignable (01/12/2026) : un fetchurl de nixpkgs 9de57ddb par artefact du verrou
# (converti en JSON sur le poste), avec la somme du verrou. Les identifiants sont lus dans le verrou à l'évaluation ; aucun
# n'est écrit dans ce fichier.
#   mode = "curl"   : basique par curlOptsList (-u), porteur par curlOptsList (-H) ;
#   mode = "netrc"  : basique par netrcPhase (fichier netrc écrit par la phase) ;
#   mode = "aucune" : aucun identifiant dans la dérivation.
#   prefixe : préfixe du nom dans le store, pour qu'une variante ne retrouve pas la sortie d'une autre (même somme, même nom
#   = même chemin de sortie).
#   somme : remplace la somme du verrou (témoin des miroirs par empreinte), sinon null.
#   ca : certificat (chemin) mis dans SSL_CERT_FILE par env, choix du témoin pour le serveur auto-signé, sinon null.
#   miroirs : (ajouté pour les restes, deuxième passe) liste qui remplace config.hashedMirrors de nixpkgs (miroir par
#   empreinte privé) ; nixpkgs est alors importé avec cette configuration. null, la valeur par défaut, garde legacyPackages :
#   les dérivations des autres variantes ne changent pas.
#   netrcHote : (ajouté pour les restes, quatrième passe) hôte de la ligne machine du netrc en mode "netrc" ; null, la valeur
#   par défaut, garde 127.0.0.1 : la chaîne de netrcPhase, donc la dérivation, ne change pas.
#   (Étendu au mode "netrc-env" pour les restes, cinquième passe, avec la même règle : null garde la chaîne, donc la
#   dérivation de S1.)
{ verrou, mode ? "curl", prefixe ? "ga", somme ? null, ca ? null, miroirs ? null, netrcHote ? null }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = if miroirs == null then nixpkgs.legacyPackages.x86_64-linux
    else import nixpkgs.outPath { system = "x86_64-linux"; config.hashedMirrors = miroirs; };
  lib = pkgs.lib;
  l = builtins.fromJSON (builtins.readFile (/. + verrou));
  base = x: "${prefixe}-${baseNameOf x.download_url}";
  auth = x: x.auth or { };
  optsCurl = x:
    let a = auth x; in
    if mode != "curl" then [ ]
    else if a ? basic then [ "-u" "${a.basic.username}:${a.basic.password}" ]
    else if a ? bearer then [ "-H" "${a.bearer.header or "Authorization"}: ${a.bearer.value}" ]
    else [ ];
  # (ajouté pour les restes qui demandent sudo : mode = "netrc-env" écrit le netrc à partir de CDX_TEMOIN_U et CDX_TEMOIN_P,
  #  déclarées dans netrcImpureEnvVars, donc lues dans l'environnement du démon ; aucune valeur n'entre dans la dérivation.
  #  Dans les autres modes, rien ne change.)
  netrc = x:
    let a = auth x; in
    if mode == "netrc" && a ? basic then
      ''printf 'machine ${if netrcHote == null then "127.0.0.1" else netrcHote} login %s password %s\n' ${lib.escapeShellArg a.basic.username} ${lib.escapeShellArg a.basic.password} > netrc''
    else if mode == "netrc-env" then
      ''printf 'machine ${if netrcHote == null then "127.0.0.1" else netrcHote} login %s password %s\n' "$CDX_TEMOIN_U" "$CDX_TEMOIN_P" > netrc''
    else null;
  fichier = x: pkgs.fetchurl ({
    url = x.download_url;
    name = base x;
    hash = if somme != null then somme else x.checksum;
    curlOptsList = optsCurl x;
    netrcPhase = netrc x;
    # (corrigé après le journal cdx-temoin-generic-auth-1 : la première version fusionnait env dans le résultat de fetchurl,
    #  et non dans ses arguments ; la dérivation de GA3b gardait donc le cacert de nixpkgs. Sans ca, derivationArgs vaut {},
    #  sa valeur par défaut : les dérivations des autres variantes ne changent pas.)
    derivationArgs = lib.optionalAttrs (ca != null) { env.SSL_CERT_FILE = "${/. + ca}"; };
  } // lib.optionalAttrs (mode == "netrc-env") {
    netrcImpureEnvVars = [ "CDX_TEMOIN_U" "CDX_TEMOIN_P" ];
  });
in
{
  fichiers = map fichier l.artifacts;
}
