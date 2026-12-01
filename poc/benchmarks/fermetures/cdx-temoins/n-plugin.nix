# Cases N, yarn 4 (01/12/2026) : le plugin yarn de CycloneDX 3.4.0 dans une dérivation, sur la sortie brute de la FOD yarn de
# test2 (cache de 661 zips), comme l'essai C1 de test2, qui tournait hors de Nix. Rien n'est installé : ni crochet, ni
# node_modules. Deux sondes écrites dans $out, avant le plugin :
#   - interfaces.txt : les interfaces réseau vues par la construction ;
#   - sonde.txt : une connexion TCP à 127.0.0.1:<port>, où n-plugin.sh fait écouter un serveur du poste. Dans le bac à sable,
#     la boucle locale est privée et la connexion échoue ; hors du bac à sable (sandbox-fallback), le serveur la journalise.
# pluginDir : dossier du paquet du plugin déjà téléchargé pour test2 ; port : port du serveur du poste.
{ pluginDir, port }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
  src = builtins.storePath /nix/store/iqip331m8527kdazgw3hpmiv6j7xp1qd-source;
  offline = builtins.storePath /nix/store/na1cpkz1j1n50yd57vb34yhx10likcib-offline;
  node = builtins.storePath /nix/store/b71pp6v8i9v6cjv6d3qnhbsb29p73bcz-nodejs-24.22.3;
  yarnHorsLigne = builtins.storePath /nix/store/qmvs1kxr9xsdn80qf5nxvg8jj4ya800r-yarn-berry-offline-4.19.0;
  plugin = builtins.path { path = /. + pluginDir; name = "cdx-temoin-yarn-plugin-cyclonedx"; };
in
pkgs.stdenvNoCC.mkDerivation {
  name = "cdx-temoin-n-plugin";
  dontUnpack = true;
  dontInstall = true;
  dontFixup = true;
  buildPhase = ''
    mkdir -p $out
    ls /sys/class/net > $out/interfaces.txt 2>&1 || true
    if timeout 5 ${pkgs.bash}/bin/bash -c 'exec 3<>/dev/tcp/127.0.0.1/${toString port}; printf "GET /sonde-construction HTTP/1.0\r\n\r\n" >&3; head -1 <&3' > $out/sonde.txt 2>&1; then
      echo "connexion : oui" >> $out/sonde.txt
    else
      echo "connexion : non" >> $out/sonde.txt
    fi
    cp -r ${src}/webui w
    chmod -R u+w w
    mkdir -p w/.yarn
    cp -r ${offline}/cache w/.yarn/cache
    chmod -R u+w w/.yarn/cache
    export HOME=$TMPDIR/home
    mkdir -p $HOME
    export PATH=${yarnHorsLigne}/bin:${node}/bin:$PATH
    export YARN_IGNORE_PATH=1
    cd w
    ls .yarn/cache | wc -l > $out/zips-avant.txt
    yarn config set enableTelemetry false > /dev/null
    yarn config set enableGlobalCache false > /dev/null
    r=0
    node ${plugin}/bin/cyclonedx-yarn-cli.js --spec-version 1.6 -o $out/yarn.cdx.json > $out/plugin.log 2>&1 || r=$?
    echo $r > $out/plugin.code
    ls .yarn/cache | wc -l > $out/zips-apres.txt
  '';
}
