#!/usr/bin/env bash
# Bornes restantes, cinquième passe (01/12/2026) : lectures faites avant le cadrage, sans prédiction, sans privilège.
# Seuls accès réseau : des fichiers source en texte, jamais exécutés, lus sur raw.githubusercontent.com comme dans
# restes3-lecture.sh : Nix 2.34.9 (NixOS/nix), isahc 1.7.2 (sagebind/isahc), curl 8.23.0 (curl/curl). Ils sont gardés dans
# ~/.cache/supply-chain-argo-l3/nix-src-2.34.9 et ~/.cache/supply-chain-argo-l3/sources-tierces. Rien d'autre n'est écrit.
#   M1 : Nix, réglages du poste ; chemin demandé après l'échec du constructeur (sortie de travail, nettoyage, bac à sable) ;
#   M2 : Nix, /etc d'une FOD dans le bac à sable (nsswitch.conf, hosts, resolv.conf) ;
#   M3 : go 1.27.4 sans cgo, ordre de résolution tiré de la ligne hosts de nsswitch.conf ; ligne du poste ;
#   M4 : prefetch-npm-deps : libcurl liée, isahc (options TLS, classement des erreurs), curl (nom d'hôte quand le pair
#        n'est pas vérifié) ;
#   M5 : l'archive à altérer, debug-4.3.4.tgz, seule adresse du verrou de NY sur registry.npmjs.org.
source "$(dirname "$0")/commun.sh"
NS=$HOME/.cache/supply-chain-argo-l3/nix-src-2.34.9
ST=$HOME/.cache/supply-chain-argo-l3/sources-tierces
mkdir -p "$NS" "$ST"
GS=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/share/go/src
S=/nix/store/y4qwlnkqn4mqhmnq9rfm2rqzknvhp23p-source
P=$S/pkgs/build-support/node/prefetch-npm-deps
B=/nix/store/c5r5hl0whyllz2ycmnsnmfrqjycb1d21-prefetch-npm-deps-0.1.0
num() { sed -n "$2,$3p" "$1" | nl -ba -v "$2" | sed 's/^/    /'; }
court() { sed -E 's|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
prendre() { # url fichier
  curl -sS --fail -o "$2" "$1"; echo "  $(echo "$1" | sed 's|https://raw.githubusercontent.com/||') : code $? ; sha256 $(sha256sum < "$2" | cut -c1-64) ; $(wc -l < "$2") lignes"
}

h "M1 : Nix, réglages du poste et chemin demandé après l'échec du constructeur"
echo "  $(nix --version) ; magasin $(nix store info 2>&1 | grep '^Store URL' | cut -d: -f2- | tr -d ' ') ; nix-daemon $(systemctl is-active nix-daemon.service)"
echo "  réglages vus par le client : $(nix config show 2> /dev/null | grep -E '^(sandbox|sandbox-fallback|build-users-group|keep-failed|auto-allocate-uids) ' | tr '\n' ';')"
echo "  clés posées dans /etc/nix/nix.conf parmi ces réglages : $(grep -cE '^(sandbox|sandbox-fallback|build-users-group|keep-failed|auto-allocate-uids) *=' /etc/nix/nix.conf)"
NB=https://raw.githubusercontent.com/NixOS/nix/2.34.9/src/libstore
for f in unix/build/chroot-derivation-builder.cc unix/build/linux-derivation-builder.cc build/derivation-building-goal.cc; do
  prendre "$NB/$f" "$NS/$(echo "$f" | tr / _)"
done
F2=$NS/unix_build_derivation-builder.cc; FC=$NS/unix_build_chroot-derivation-builder.cc; FL=$NS/unix_build_linux-derivation-builder.cc; FG=$NS/build_derivation-building-goal.cc
echo "  derivation-builder.cc (gardé depuis restes3-lecture), sha256 $(sha256sum < "$F2" | cut -c1-64)"
echo "  derivation-builder.cc, sortie de travail (scratch) :"; num "$F2" 778 798
echo "  derivation-builder.cc, échec du constructeur :"; num "$F2" 586 600
echo "  derivation-builder.cc, cleanupBuild :"; num "$F2" 2002 2028
echo "  derivation-builder.cc, choix du bac à sable (sandbox = true) :"; num "$F2" 2084 2100
echo "  chroot-derivation-builder.cc, lignes qui nomment le store du bac à sable, les sorties ou le nettoyage :"
grep -n 'chrootRootDir\|chrootParentDir\|chrootStoreDir\|realPathInHost\|deletePath\|cleanupBuild\|scratchOutputs\|outputs\|bind' "$FC" | cut -c1-200 | sed 's/^/    /'
echo "  derivation-building-goal.cc, lignes qui effacent ou contrôlent un chemin de sortie :"
grep -n 'deletePath\|isValidPath\|invalid\|Invalid\|pathExists\|deleteTmp' "$FG" | cut -c1-200 | head -40 | sed 's/^/    /'

h "M2 : Nix, /etc d'une FOD dans le bac à sable"
for x in "$FC" "$FL"; do
  echo "  $(basename "$x") :"; grep -n 'nsswitch\|resolv.conf\|/etc/hosts\|/etc/services\|isSandboxed\|/etc/passwd\|/etc/group' "$x" | cut -c1-200 | sed 's/^/    /'
done

h "M3 : go 1.27.4 sans cgo, ordre de résolution"
echo "  net/cgo_stub.go, contrainte et cgoAvailable :"; grep -n '^//go:build\|cgoAvailable' "$GS/net/cgo_stub.go" | sed 's/^/    /'
echo "  net/conf.go, mustUseGoResolver :"; grep -n -A3 'func (c \*conf) mustUseGoResolver' "$GS/net/conf.go" | sed 's/^/    /'
echo "  net/conf.go, lookupOrder : repli, nsswitch.conf absent, critères, source inconnue, choix final :"
num "$GS/net/conf.go" 241 251; num "$GS/net/conf.go" 351 364; num "$GS/net/conf.go" 376 395; num "$GS/net/conf.go" 444 481
echo "  poste : ligne hosts « $(grep '^hosts:' /etc/nsswitch.conf | tr -s ' ') » ; /etc/mdns.allow $([ -e /etc/mdns.allow ] && echo présent || echo absent)"
echo "  go 1.27.4 : $(/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin/go version -m /nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4/bin/go 2> /dev/null | grep -E 'CGO_ENABLED' | tr -s ' \t\n' ' ')"

h "M4 : prefetch-npm-deps, libcurl et isahc"
echo "  $B/bin : $(ls -A "$B/bin" | tr '\n' ' ')" | court
echo "  enveloppe : $(head -1 "$B/bin/prefetch-npm-deps" | court) ; exécute $(grep -o 'exec [^ ]*' "$B/bin/prefetch-npm-deps" | court)"
echo "  binaire, bibliothèques demandées : $(readelf -d "$B/bin/.prefetch-npm-deps-wrapped" | grep NEEDED | grep -o '\[.*\]' | tr '\n' ' ')"
echo "  références : $(nix-store -q --references "$B" | court | tr '\n' ' ')"
C=$(nix-store -q --references "$B" | grep -- '-curl-')
echo "  curl lié : $(echo "$C" | court) ; ses références TLS : $(nix-store -q --references "$C" | grep -E 'openssl|gnutls|mbedtls|rustls|wolfssl' | court | tr '\n' ' ')"
echo "  Cargo.toml :"; grep -n 'isahc\|curl' "$P/Cargo.toml" | sed 's/^/    /'
echo "  Cargo.lock : $(grep -A1 -E '^name = "(isahc|curl|curl-sys|openssl-sys)"$' "$P/Cargo.lock" | grep -v '^--' | paste -sd' ' | sed 's/name = //g; s/version = //g')"
IB=https://raw.githubusercontent.com/sagebind/isahc/1.7.2/src
mkdir -p "$ST/isahc-1.7.2" "$ST/curl-8.23.0"
prendre "$IB/config/ssl.rs" "$ST/isahc-1.7.2/config_ssl.rs"
prendre "$IB/error.rs" "$ST/isahc-1.7.2/error.rs"
prendre "https://raw.githubusercontent.com/curl/curl/curl-8_23_0/lib/vtls/openssl.c" "$ST/curl-8.23.0/vtls_openssl.c"
I1=$ST/isahc-1.7.2/config_ssl.rs; I2=$ST/isahc-1.7.2/error.rs; CO=$ST/curl-8.23.0/vtls_openssl.c
echo "  isahc, config/ssl.rs, options et leur effet sur curl :"; grep -n 'DANGER_ACCEPT_INVALID\|ssl_verify_peer\|ssl_verify_host\|fn set_opt' "$I1" | sed 's/^/    /'
echo "  isahc, error.rs, is_network, is_timeout, certificat :"; grep -n 'fn is_network\|fn is_timeout\|BadServerCertificate\|is_peer_failed_verification\|is_ssl_cacert\|could not be validated\|is_ssl_connect_error\|ConnectionFailed =>\|Timeout =>\|matches!' "$I2" | cut -c1-200 | sed 's/^/    /'
echo "  curl 8.23.0, vtls/openssl.c, vérification du nom d'hôte et du pair :"; grep -n 'verifyhost\|verifypeer\|ossl_verifyhost\|Curl_ossl_verifyhost\|subject name\|SSL certificate verify result' "$CO" | cut -c1-200 | head -40 | sed 's/^/    /'

h "M5 : l'archive à altérer"
L=$W/n-npm-fetch5/src/package-lock.json
echo "  verrou (copie de n-npm-fetch5) : adresses sur registry.npmjs.org $(jq -r '.packages | to_entries[] | select(.key != "") | .value.resolved' "$L" | grep -c '^https://registry.npmjs.org/')"
jq -r '.packages | to_entries[] | select(.key != "") | select(.value.resolved | startswith("https://registry.npmjs.org/")) | "    \(.key) \(.value.resolved) \(.value.integrity | split(" ") | map(split("-")[0]) | join("+"))"' "$L"
M=$W/n-npm-fetch5/sorties/mitm-nv3.log
echo "  journal du proxy de NV3 (gardé) : CONNECT vers registry.npmjs.org $(grep -c 'CONNECT registry.npmjs.org' "$M") ; ligne RÉP de l'archive : $(grep 'RÉP registry.npmjs.org /debug/-/debug-4.3.4.tgz' "$M" | awk '{print "statut", $6, "longueur", $8, "encodage", $10}')"
h "fin"
