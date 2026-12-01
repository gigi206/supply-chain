# Témoin npm dans une vraie construction (restes, deuxième passe, 01/12/2026) : la dérivation modules de npm.nix
# (importNpmLock, voie = "import") ou de npm-fetch.nix (fetchNpmDeps, voie = "fetch"), dont seule la phase d'installation
# change. Au lieu de copier node_modules, elle écrit dans $out/constat ce que voit la construction après le crochet de
# configuration : la variable NIX_NODEJS_BUILDNPMPACKAGE, les dates du verrou caché et des dossiers du projet qui portent un
# package.json, npm ls --all --long hors réseau (journal verbeux), puis cyclonedx-npm 7.0.1 (copie de l'outil des témoins,
# ajoutée au store par builtins.path). Les autres phases et options sont celles des deux témoins.
# (ajouté après le journal cdx-temoin-restes2-npm-1 : ignorer = true passe --ignore-npm-errors à cyclonedx-npm, comme la copie
#  hors-ignorer de npm.sh ; false, la valeur par défaut, ne change rien)
# (ajouté après la relecture du conseiller : effacerVariable = true retire NIX_NODEJS_BUILDNPMPACKAGE, après l'avoir relevée,
#  avant npm ls et cyclonedx-npm ; false, la valeur par défaut, ne change pas le texte de la phase)
{ voie, src, npmDepsHash ? "", isPositiveHash ? "", isNumberLocal ? false, outil, ignorer ? false, effacerVariable ? false }:
let
  base =
    if voie == "import" then (import ./npm.nix { inherit src isPositiveHash isNumberLocal; }).modules
    else (import ./npm-fetch.nix { inherit src npmDepsHash; cacheEcrivable = true; }).modules;
  o = builtins.path { path = /. + outil; name = "cdx-temoin-cyclonedx-npm-outil"; };
in
base.overrideAttrs (a: {
  pname = a.pname + "-construction";
  installPhase = ''
    mkdir -p $out/constat
    c=$out/constat
    echo "NIX_NODEJS_BUILDNPMPACKAGE=''${NIX_NODEJS_BUILDNPMPACKAGE-absente}" > $c/variable.txt${if effacerVariable then "; unset NIX_NODEJS_BUILDNPMPACKAGE; echo 'effacée avant npm ls et cyclonedx-npm' >> $c/variable.txt" else ""}
    # (stdenv lance les phases sous set -e : chaque code est relevé sans arrêter la phase)
    stat -c '%Y %n' node_modules/.package-lock.json package-lock.json > $c/dates.txt 2>&1 || true
    find . -name package.json -not -path './node_modules/*' -printf '%h\n' | sort | while read -r d; do stat -c '%Y %n' "$d"; done >> $c/dates.txt || true
    export HOME=$TMPDIR
    r=0; npm ls --all --long --json --offline --loglevel verbose > $c/npm-ls.json 2> $c/npm-ls.err || r=$?
    echo $r > $c/npm-ls.code
    r=0; node ${o}/node_modules/@cyclonedx/cyclonedx-npm/bin/cyclonedx-npm-cli.js ${if ignorer then "--ignore-npm-errors " else ""}--output-format JSON --output-file $c/cdx.json > $c/cdx.log 2>&1 || r=$?
    echo $r > $c/cdx.code
  '';
})
