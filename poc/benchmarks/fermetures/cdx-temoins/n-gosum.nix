# Cases N, gomod (01/12/2026) : contrôle de go.sum dans la FOD des modules de buildGoModule (proxyVendor).
# Reprend goModules de ../test2-temoins/proxyvendor.nix (témoin X3' de test2), avec trois changements :
#   - GOPROXY=file:// sur la sortie proxyVendor déjà construite : la FOD ne télécharge rien ;
#   - un nom propre à l'essai : à nom et empreinte égaux, la sortie déjà valide ne serait pas reconstruite ;
#   - go env relevé dans le journal de construction (ligne « gs-env: »).
# goSumAltere : chemin d'un go.sum qui remplace celui de la source ; null laisse la source inchangée.
# (ajouté pour les bornes des cases N, 01/12/2026 : releverSumdb = true écrit dans le journal de construction, en fin de
#  construction et avant l'installation qui efface cache/download/sumdb, les fichiers des deux caches de la base de sommes
#  de go (lignes « gs-sumdb: ») ; false, la valeur par défaut, ne change pas la dérivation)
# (ajouté pour les bornes restantes, 01/12/2026 : envSup ajoute des variables à env de la FOD (GOSUMDB, GONOSUMDB, GOPRIVATE,
#  GONOPROXY) ; proxyAlt est le chemin d'un dossier au format proxy de go, placé avant l'ancienne sortie dans GOPROXY
#  (« file://alt,file://ancien » : go ne passe à la seconde que sur une absence, 404) ; dès que l'un des deux est donné, la
#  ligne « gs-env: » relève aussi GOPRIVATE et GONOPROXY. À leurs valeurs par défaut ({} et null), la dérivation ne change pas)
# (ajouté après le journal cdx-temoin-n-gosum3-1 : stdenv lance les crochets sous set -e et pipefail ; le relevé de
#  releverSumdb arrête donc la construction quand un dossier de la base de sommes est absent (find rend 1), après go mod
#  download. releveTolerant = true ajoute « || true » au relevé ; false, la valeur par défaut, garde le texte de GR inchangé)
# (ajouté pour la deuxième passe des bornes restantes, 01/12/2026 : releverProxy = true écrit, avant go mod download, une
#  ligne « gs-proxy: » par variable HTTPS_PROXY, https_proxy, NO_PROXY et no_proxy, lue dans le shell (go env ne les donne
#  pas) : absente, définie et vide, sa valeur si elle a la forme http://127.0.0.1:<port>, sinon sa seule longueur ; false, la
#  valeur par défaut, ne change pas la dérivation)
{ nom, vendorHash, goSumAltere ? null, releverSumdb ? false, envSup ? { }, proxyAlt ? null, releveTolerant ? false, releverProxy ? false }:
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
  alt = if proxyAlt == null then null else builtins.path { path = /. + proxyAlt; name = "proxy-altere"; };
  enPlus = envSup != { } || proxyAlt != null;
in
((base.overrideAttrs (a: { inherit src; })).goModules).overrideAttrs (m: {
  name = "cdx-temoin-n-gosum-${nom}-go-modules";
  env = (m.env or { }) // { GOPROXY = (if alt == null then "" else "file://${alt},") + "file://${ancien}"; } // envSup;
  preBuild = ''
    for v in GOPROXY GOSUMDB GONOSUMDB GOFLAGS GOINSECURE${if enPlus then " GOPRIVATE GONOPROXY" else ""}; do echo "gs-env: $v=$(go env $v)"; done
  '' + (if releverProxy then ''
    for v in HTTPS_PROXY https_proxy NO_PROXY no_proxy; do
      if [ -z "''${!v+x}" ]; then echo "gs-proxy: $v absente"
      else x=''${!v}
        if [ -z "$x" ]; then echo "gs-proxy: $v définie, vide"
        elif [[ "$x" =~ ^http://127\.0\.0\.1:[0-9]+$ ]]; then echo "gs-proxy: $v=$x"
        else echo "gs-proxy: $v définie, ''${#x} caractères"; fi
      fi
    done
  '' else "") + (m.preBuild or "");
} // (if releverSumdb && !releveTolerant then {
  postBuild = (m.postBuild or "") + ''
    for d in "$GOPATH/pkg/mod/cache/download/sumdb" "$GOPATH/pkg/sumdb"; do
      echo "gs-sumdb: ''${d#$GOPATH/} : $(find "$d" -type f 2> /dev/null | wc -l) fichiers"
      find "$d" -type f 2> /dev/null | sed "s|^$GOPATH/|gs-sumdb:   |" | sort | head -12
    done
  '';
} else if releverSumdb then {
  postBuild = (m.postBuild or "") + ''
    for d in "$GOPATH/pkg/mod/cache/download/sumdb" "$GOPATH/pkg/sumdb"; do
      echo "gs-sumdb: ''${d#$GOPATH/} : $( { find "$d" -type f 2> /dev/null || true; } | wc -l) fichiers"
      { find "$d" -type f 2> /dev/null || true; } | sed "s|^$GOPATH/|gs-sumdb:   |" | sort | head -12 || true
    done
  '';
} else { }))
