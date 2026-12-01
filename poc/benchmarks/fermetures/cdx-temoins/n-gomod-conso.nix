# Bornes restantes, septième passe (01/12/2026) : consommateur de la FOD goModules de T1B (deuxième passe des bornes
# restantes, journal n-gosum4-1). C'est la dérivation de traefik de ../test2-temoins/proxyvendor.nix (buildGo127Module,
# proxyVendor, témoin X3' de test2, déjà construite), avec au plus trois attributs remplacés :
#   pname     : un nom propre à l'essai (nom) ;
#   src       : sourceGr = true, la source de la FOD de T1B (go.sum sans la ligne h1 du zip du module altéré, GR) ;
#               false, la source d'origine ;
#   goModules : modulesT1B = true, la FOD de T1B (n-gosum.nix, mêmes arguments que dans n-gosum4.sh) ; false,
#               l'attribut goModules de la recette d'origine (ancienne sortie, valide).
# buildGoModule lit $goModules dans la phase de configuration (GOPROXY=file://$goModules) ; goModules est un attribut de
# la dérivation (module.nix, l. 79 et 272 à 284, lecture L1 de n-bornes8-lecture-1).
# nom = null rend le témoin neutre : la recette d'origine, goModules remis à sa propre valeur, sans autre changement.
{ vendorHash, x, goSumGr, proxyAlt, nom ? null, sourceGr ? false, modulesT1B ? false }:
let
  base = import ../test2-temoins/proxyvendor.nix { inherit vendorHash; };
  t1b = import ./n-gosum.nix {
    nom = "t1b";
    vendorHash = x;
    goSumAltere = goSumGr;
    releverSumdb = true;
    releveTolerant = true;
    envSup = { GOSUMDB = "off"; };
    inherit proxyAlt;
  };
in
{
  inherit t1b base;
  conso =
    if nom == null then base.overrideAttrs (a: { goModules = base.goModules; })
    else base.overrideAttrs (a: {
      pname = "cdx-temoin-n-gomod-${nom}";
      src = if sourceGr then t1b.src else a.src;
      goModules = if modulesT1B then t1b else base.goModules;
    });
}
