# Bornes restantes, cinquième passe (01/12/2026) : dérivation témoin, sans réseau, dont le constructeur échoue toujours.
# Le constructeur écrit, en lignes « ne: », ce qu'il voit de /etc et du store. Si creer vaut true, il crée $out/a/jeton (un
# jeton tiré de /proc/sys/kernel/random/uuid, écrit aussi au journal). Il sort ensuite avec le code 1.
#   fixe = true  : sortie fixe (FOD), sous l'empreinte fausse de commun.sh ;
#   fixe = false : dérivation ordinaire (adressée par ses entrées).
# Le contenu de /etc/hosts et de /etc/resolv.conf n'est pas écrit : seulement des comptes et le début d'une somme.
{ nom, fixe, creer }:
let
  nixpkgs = builtins.getFlake "github:NixOS/nixpkgs/9de57ddbd4f8f6001f08020a2db0187e2e499888";
  pkgs = nixpkgs.legacyPackages.x86_64-linux;
in
derivation ({
  name = "cdx-temoin-n-echec-${nom}";
  system = "x86_64-linux";
  builder = "${pkgs.bash}/bin/bash";
  PATH = "${pkgs.coreutils}/bin:${pkgs.gnugrep}/bin";
  creer = if creer then "1" else "0";
  args = [ "-c" ''
    if [ -e /etc/nsswitch.conf ]; then echo "ne: nsswitch.conf présent : $(tr '\n' '|' < /etc/nsswitch.conf)"; else echo "ne: nsswitch.conf absent"; fi
    echo "ne: /etc : $(ls -A /etc | tr '\n' ' ')"
    if [ -e /etc/hosts ]; then echo "ne: hosts : $(wc -l < /etc/hosts) lignes, sha256 $(sha256sum < /etc/hosts | cut -c1-16)"; else echo "ne: hosts absent"; fi
    if [ -e /etc/resolv.conf ]; then echo "ne: resolv.conf présent, lignes nameserver $(grep -c '^nameserver' /etc/resolv.conf)"; else echo "ne: resolv.conf absent"; fi
    if [ -e /etc/services ]; then echo "ne: services présent"; else echo "ne: services absent"; fi
    echo "ne: store visible : $(ls -A /nix/store | wc -l) entrées"
    echo "ne: uid $(id -u) gid $(id -g)"
    echo "ne: sortie $out ; présente au départ : $([ -e "$out" ] && echo oui || echo non)"
    if [ "$creer" = 1 ]; then
      mkdir -p "$out/a" && cat /proc/sys/kernel/random/uuid > "$out/a/jeton" && echo "ne: jeton $(cat "$out/a/jeton")"
    fi
    echo "ne: fin, code 1"
    exit 1
  '' ];
} // (if fixe then {
  outputHashMode = "recursive";
  outputHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
} else { }))
