# Bornes restantes, dixième passe, gomod (02/12/2026). Reprend n-gomod9.nix (T1B, recette d'origine, sources) et
# n-gomod10.nix (FOD en mode vendor fodGd) sans les modifier, et réécrit à l'identique leur recette de banc (pname propre à
# cette passe), avec un paramètre de plus : structures = true pose __structuredAttrs, comme peirates.
#   consoCrochet    : consommateur en proxyVendor ; crochet = true ajoute à la fin du preBuild, comme à la neuvième passe,
#                     export GOFLAGS="$GOFLAGS -mod=mod" puis une ligne « gh-env: » ; goModules = la FOD de T1B (contenu
#                     altéré) ou l'ancienne sortie (témoin) ; src = la source de T1B (go.sum sans la ligne du module) ou la
#                     source d'origine (go.sum complet) ;
#   vendorModifie   : une dérivation ordinaire qui recopie fodGd et ajoute, à la fin du fichier existant oauth2adapt.go du
#                     module cloud.google.com/go/auth/oauth2adapt, une fonction init qui écrit « cdx-temoin : code altere
#                     execute » sur la sortie d'erreur ; aucun fichier ajouté, vendor/modules.txt non touché ;
#   consoVendor     : consommateur en mode vendor (proxyVendor = false, vendorHash = V0), source d'origine, goModules
#                     remplacé par vendorModifie ;
#   sourceVendor    : la source d'origine, plus un dossier vendor/ égal à vendorModifie ;
#   consoSrcVendor  : consommateur de sourceVendor avec vendorHash = null : buildGoModule ne fait aucune FOD des modules,
#                     pose -mod=vendor et ne recopie rien (go/module.nix, l. 80, 81, 245 et 272) ;
#   peirates        : la recette du nixpkgs épinglé, sans changement de nom ni de version (la FOD de ses modules reste la
#                     même, donc substituable) ; obs ajoute postConfigure (copie de go.sum et go.mod avant la construction)
#                     et postBuild (GOFLAGS, GOPROXY et GOSUMDB vus par go, lignes ajoutées ou retirées de go.sum et go.mod).
#                     La FOD des modules n'hérite ni de postConfigure ni de postBuild (go/module.nix, l. 111 à 119) ;
#                     sansMod = true vide le preBuild (plus de -mod=mod), ce dont la FOD hérite, mais son chemin de sortie
#                     ne dépend que de son nom et de son empreinte.
{ vendorHash, x, goSumGr, proxyAlt, v0 }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  neuf = import ./n-gomod9.nix { inherit vendorHash x goSumGr proxyAlt; };
  dix = import ./n-gomod10.nix { inherit vendorHash x goSumGr proxyAlt v0; };
  webui = builtins.storePath /nix/store/5y4fk35m1z2m6xbin5wdx5v7f3yb8mqv-traefik-webui-3.0.0;
  recette = { nom, src, proxyVendor, vendorHash, structures ? false }: pkgs.buildGo127Module ({
    pname = "cdx-temoin-n-gomod11-${nom}";
    version = "3.0.0";
    inherit src vendorHash proxyVendor;
    subPackages = [ "cmd/traefik" ];
    ldflags = [
      "-s"
      "-w"
    ];
    env.CGO_ENABLED = 0;
    doCheck = false;
    preBuild = ''
      rm -rf webui/static
      cp -r ${webui} webui/static
    '';
  } // (if structures then { __structuredAttrs = true; } else { }));
  vendorModifie = pkgs.runCommand "cdx-temoin-n-gomod11-gd2-vendor-modifie" { } ''
    cp -r ${dix.fodGd} $out
    chmod -R u+w $out
    f=$out/cloud.google.com/go/auth/oauth2adapt/oauth2adapt.go
    test -f $f
    printf '\nfunc init() { println("cdx-temoin : code altere execute") }\n' >> $f
  '';
  sourceVendor = pkgs.runCommand "cdx-temoin-n-gomod11-gd3-source" { } ''
    cp -r ${neuf.srcNix} $out
    chmod -R u+w $out
    test ! -e $out/vendor
    cp -r ${vendorModifie} $out/vendor
  '';
  # (corrigé le 02/12/2026 après le passage à sec n-gomod11-sec-1 : la source de peirates n'a pas de go.sum ; le cp
  #  aurait fait échouer la construction. Un go.sum absent est relevé comme tel, et comparé comme un fichier vide)
  obs = {
    postConfigure = ''
      if [ -f go.sum ]; then cp go.sum "$TMPDIR/pe-go.sum.avant"; echo "pe-avant: go.sum $(wc -l < go.sum) lignes"
      else : > "$TMPDIR/pe-go.sum.avant"; echo "pe-avant: go.sum absent"; fi
      cp go.mod "$TMPDIR/pe-go.mod.avant"
      echo "pe-avant: go.mod $(wc -l < go.mod) lignes"
    '';
    postBuild = ''
      echo "pe-env: GOFLAGS=$(go env GOFLAGS) ; GOPROXY=$(go env GOPROXY | sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|') ; GOSUMDB=$(go env GOSUMDB)"
      echo "pe-gosum: après la construction $([ -f go.sum ] && echo "présent, $(wc -l < go.sum) lignes" || echo absent) ; ajoutées $(diff "$TMPDIR/pe-go.sum.avant" go.sum | grep -c '^>') ; retirées $(diff "$TMPDIR/pe-go.sum.avant" go.sum | grep -c '^<')"
      diff "$TMPDIR/pe-go.sum.avant" go.sum | grep '^[<>]' | head -20 | sed 's/^/pe-gosum-ligne: /' || true
      echo "pe-gomod: ajoutées $(diff "$TMPDIR/pe-go.mod.avant" go.mod | grep -c '^>') ; retirées $(diff "$TMPDIR/pe-go.mod.avant" go.mod | grep -c '^<')"
      diff "$TMPDIR/pe-go.mod.avant" go.mod | grep '^[<>]' | head -20 | sed 's/^/pe-gomod-ligne: /' || true
    '';
  };
in
{
  inherit (neuf) t1b base srcNix srcGr;
  inherit (dix) fodGd;
  inherit vendorModifie sourceVendor;
  consoCrochet = { nom, modulesT1B, srcComplete ? false, crochet ? true, structures ? false }:
    (recette {
      inherit nom vendorHash structures;
      src = if srcComplete then neuf.srcNix else neuf.srcGr;
      proxyVendor = true;
    }).overrideAttrs (a: {
      goModules = if modulesT1B then neuf.t1b else neuf.base.goModules;
    } // (if crochet then {
      preBuild = a.preBuild + ''
        export GOFLAGS="$GOFLAGS -mod=mod"
        echo "gh-env: GOFLAGS=$(go env GOFLAGS)"
      '';
    } else { }));
  consoVendor = { nom }:
    (recette { inherit nom; vendorHash = v0; src = neuf.srcNix; proxyVendor = false; }).overrideAttrs (a: {
      goModules = vendorModifie;
    });
  consoSrcVendor = { nom }: recette { inherit nom; vendorHash = null; src = sourceVendor; proxyVendor = false; };
  peirates = { sansMod ? false }:
    pkgs.peirates.overrideAttrs (a: obs // (if sansMod then { preBuild = ""; } else { }));
  peiratesOrigine = pkgs.peirates;
}
