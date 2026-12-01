#!/usr/bin/env bash
# Bornes restantes, quatrième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège.
# Lit le store (go 1.27.4, l'arbre nixpkgs épinglé, l'ancienne sortie proxyVendor), la copie de travail gardée du verrou de
# NY et l'état du poste. Aucun accès réseau. Rien n'est écrit ni effacé, sauf deux petits fichiers de sonde sous
# ~/.cache/supply-chain-argo-l3/cdx-temoins/n-bornes5-lecture, effacés en fin de script.
#   L1 : go 1.27.4, ce que -x écrit (« # get ») et ce qu'il n'écrit pas (schéma file://, redirections) ;
#   L2 : go 1.27.4, CONNECT par un proxy : délai et réponse autre que 200 ;
#   L3 : go 1.27.4, initBase : sonde « supported », repli direct ;
#   L4 : buildGoModule, FOD goModules : attributs structurés, env, go mod download, GOFLAGS ;
#   L5 : prefetch-npm-deps : certificats, reprises, archive, intégrité, écriture du cache, version du récupérateur ;
#   L6 : le poste : résolveurs à l'écoute, /etc/resolv.conf et /etc/nsswitch.conf, espaces de noms sans privilège, outils ;
#   L7 : verrou de NY (adresses, intégrités) et plus gros zip de l'ancienne sortie.
source "$(dirname "$0")/commun.sh"
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
GS=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src
G=$GS/cmd/go/internal
P=$S/pkgs/build-support/node/prefetch-npm-deps
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }

h "L1 : go 1.27.4, ce que -x écrit"
echo "  web/http.go, schéma file:// rendu avant toute ligne « # get » :"; num "$G/web/http.go" 78 83
echo "  web/http.go, ligne « # get » avant la requête :"; num "$G/web/http.go" 108 113
echo "  web/http.go, ligne d'issue (adresse demandée et statut final) :"; num "$G/web/http.go" 254 256
echo "  web/http.go, contrôle des redirections (aucune écriture) :"; num "$G/web/http.go" 55 76

h "L2 : go 1.27.4, CONNECT par un proxy"
echo "  net/http/transport.go, délai d'attente de la réponse au CONNECT :"; num "$GS/net/http/transport.go" 1992 1995
echo "  net/http/transport.go, réponse autre que 200 :"; num "$GS/net/http/transport.go" 2035 2042

h "L3 : go 1.27.4, initBase"
num "$G/modfetch/sumdb.go" 185 225

h "L4 : buildGoModule, FOD goModules"
M=$S/pkgs/build-support/go/module.nix
num "$M" 102 103; num "$M" 117 125; num "$M" 155 161; num "$M" 240 250

h "L5 : prefetch-npm-deps"
echo "  src/util.rs, certificats (seule l'option DANGER_ACCEPT_INVALID_CERTS ; aucune option sur le nom d'hôte) :"; num "$P/src/util.rs" 40 51
echo "  options SslOption nommées dans src : $(grep -oh 'SslOption::[A-Z_]*' "$P"/src/*.rs | sort | uniq -c | tr -s ' \n' ' ')"
echo "  src/util.rs, reprises (réseau ou délai : transitoire ; le reste : définitif) :"; num "$P/src/util.rs" 77 96
echo "  src/parse/mod.rs, intégrité retenue (into_best) et archive d'un paquet du registre :"; num "$P/src/parse/mod.rs" 170 178; num "$P/src/parse/mod.rs" 189 191
echo "  src/main.rs, mise en cache des archives :"; num "$P/src/main.rs" 449 467
echo "  src/cacache.rs, put (chemin tiré de l'intégrité donnée ; data écrit tel quel) :"; num "$P/src/cacache.rs" 62 104
echo "  src/main.rs et default.nix, version du récupérateur :"; num "$P/src/main.rs" 470 474; num "$P/default.nix" 245 245; num "$P/default.nix" 305 306

h "L6 : le poste"
echo "  résolveurs à l'écoute sur le port 53 en UDP, adresses de bouclage : 127.0.0.1 $(ss -lun | awk '{print $4}' | grep -c '^127\.0\.0\.1:53$') ; 127.0.0.53 $(ss -lun | awk '{print $4}' | grep -c '^127\.0\.0\.53%lo:53$') ; 127.0.0.54 $(ss -lun | awk '{print $4}' | grep -c '^127\.0\.0\.54:53$')"
echo "  /etc/resolv.conf : lien vers $(readlink /etc/resolv.conf) ; lignes nameserver $(grep -c '^nameserver' /etc/resolv.conf)"
echo "  /etc/nsswitch.conf, ligne hosts : « $(grep '^hosts:' /etc/nsswitch.conf | tr -s ' ') »"
echo "  /etc/hosts : $(wc -l < /etc/hosts) lignes, sha256 $(sha256sum < /etc/hosts | cut -c1-16)…"
echo "  apparmor_restrict_unprivileged_userns : $(cat /proc/sys/kernel/apparmor_restrict_unprivileged_userns 2> /dev/null || echo absent)"
T=$W/n-bornes5-lecture; rm -rf "$T"; mkdir -p "$T"
printf 'nameserver 127.0.0.1\n' > "$T/r.conf"; printf 'hosts: files dns\n' > "$T/n.conf"
unshare -rm bash -c 'mount --bind "$1/r.conf" /etc/resolv.conf && mount --bind "$1/n.conf" /etc/nsswitch.conf && echo "  unshare -rm : montages faits ; dans l espace : $(grep -c "^nameserver 127.0.0.1$" /etc/resolv.conf) nameserver 127.0.0.1, hosts « $(grep "^hosts:" /etc/nsswitch.conf) »"' _ "$T"
echo "  après : /etc/resolv.conf de l'hôte inchangé : $(grep -c '^nameserver 127.0.0.53$' /etc/resolv.conf) ligne 127.0.0.53"
unshare -rmn bash -c 'ip link set lo up && echo "  unshare -rmn : interfaces $(ip -br link | awk "{print \$1}" | tr "\n" " ")" && /usr/bin/python3 -I -c "import socket; s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.bind((\"127.0.0.1\", 53)); print(\"  port 53 lié dans l espace réseau\")"'
rm -rf "$T"
echo "  outils : $(openssl version | cut -d' ' -f1-2) ; $(curl --version | head -1 | cut -d' ' -f1-2) ; python3 $(python3 -I -c 'import sys, ssl; print(sys.version.split()[0], ssl.OPENSSL_VERSION)')"
echo "  /etc/ssl/certs/ca-certificates.crt : $([ -f /etc/ssl/certs/ca-certificates.crt ] && echo présent || echo absent)"

h "L7 : verrou de NY et ancienne sortie"
L=$W/n-npm-fetch4/src/package-lock.json
echo "  verrou (copie de n-npm-fetch4) : entrées resolved $(jq '[.packages | to_entries[] | select(.key != "") | .value.resolved] | length' "$L"), distinctes $(jq '[.packages | to_entries[] | select(.key != "") | .value.resolved] | unique | length' "$L")"
echo "  intégrités par algorithme : $(jq -r '.packages | to_entries[] | select(.key != "") | .value.integrity // "AUCUNE"' "$L" | cut -d- -f1 | sort | uniq -c | tr -s ' \n' ' ')"
echo "  ancienne sortie, zip de plus de 30 Mo (octets, module) :"
find "$ANCIEN" -name '*.zip' -size +30M -printf '%s %P\n' | sort -n | sed 's/^/    /'
h "fin"
