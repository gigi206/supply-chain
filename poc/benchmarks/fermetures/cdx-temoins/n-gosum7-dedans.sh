#!/usr/bin/env bash
# Bornes restantes, quatrième passe (01/12/2026) : partie jouée DANS un espace de noms sans privilège, appelée par
# n-gosum7-direct.sh sous « unshare -rm » (montage seul, réseau de l'hôte) ou « unshare -rmn » (montage et réseau neuf, lo
# seule). Jamais lancée directement.
# Usage : n-gosum7-dedans.sh <cas> <dossier> <go.sum> <hosts|-> <resolv.conf|-> <faux DNS 0|1> <go|getent|getent4>
#   Monte « hosts: files dns » sur /etc/nsswitch.conf, et au besoin le fichier hosts et le resolv.conf donnés (visibles
#   dans l'espace seulement). Avec le faux DNS, lève lo et lance dns-nxdomain.py sur 127.0.0.1:53.
#   go : go 1.27.4 lancé directement (env -i, GOENV=off, GOTOOLCHAIN=local, l'env de la FOD relevé par « gs-env: » avec
#        GOFLAGS « -trimpath -x »), « go mod download cloud.google.com/go/auth/oauth2adapt@v0.3.1 » dans un module vide dont
#        le go.sum est celui donné ; GOPATH, GOCACHE, HOME et TMPDIR neufs sous le dossier, effacés après le relevé.
#   getent : « getent hosts sum.golang.org » seulement (résolveur de la glibc du poste ; demande d'abord IPv6, et part au
#            DNS quand le fichier hosts n'a que de l'IPv4 : passage sec-1).
#   getent4 : « getent ahostsv4 sum.golang.org » (IPv4 seule ; AI_ADDRCONFIG : aucune question dans un espace réseau
#            neuf, qui n'a que l'adresse de bouclage : passage sec-2).
# Les adresses privées et la partie requête des adresses sont masquées dans ce qui est écrit sur la sortie.
set -uo pipefail
cas=$1 T=$2 gosum=$3 hosts=$4 resolv=$5 stub=$6 quoi=$7
D=$(cd "$(dirname "$0")" && pwd)
Fi=$T/fichiers; O=$T/sorties; G=$T/$cas
GO=/nix/store/94mdpmz6bvm0mib9db3b2shbf4dlzlzf-go-1.27.4
ANCIEN=/nix/store/ciqkgcyx3mayqaawzxlai0zyx9qs9dg5-traefik-3.0.0-nix-proxyvendor-go-modules
MOD=cloud.google.com/go/auth/oauth2adapt
masque() { sed -E 's/read udp [^ ]*->/read udp <adresse locale>->/g; s/(^|[^0-9.])(10\.[0-9]+\.[0-9]+\.[0-9]+|192\.168\.[0-9]+\.[0-9]+|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]+\.[0-9]+)/\1<adresse privée>/g; s/\[[0-9a-fA-F:]+\]/[v6]/g; s/\?[^ "]*/?…/g; s|/nix/store/([a-z0-9]{8})[a-z0-9]*|/nix/store/\1…|g'; }
mount --bind "$Fi/nsswitch.conf" /etc/nsswitch.conf || { echo "  MONTAGE de nsswitch.conf ÉCHOUÉ"; exit 90; }
if [ "$hosts" != - ]; then mount --bind "$hosts" /etc/hosts || { echo "  MONTAGE de hosts ÉCHOUÉ"; exit 91; }; fi
if [ "$resolv" != - ]; then mount --bind "$resolv" /etc/resolv.conf || { echo "  MONTAGE de resolv.conf ÉCHOUÉ"; exit 92; }; fi
P=
if ! ip -br link 2> /dev/null | awk '{print $1}' | grep -qv '^lo$'; then ip link set lo up; fi
if [ "$stub" = 1 ]; then
  : > "$O/dns-$cas.log"; python3 -I "$D/dns-nxdomain.py" "$O/dns-$cas.log" & P=$!
  for _ in $(seq 1 50); do grep -q '^écoute' "$O/dns-$cas.log" && break; sleep 0.1; done
fi
echo "  dans l'espace : $(ip -br link | wc -l) interfaces, lo $(ip -br link show lo | awk '{print $2}') ; hosts « $(grep '^hosts:' /etc/nsswitch.conf) » ; sum.golang.org dans /etc/hosts : $(grep -c 'sum\.golang\.org' /etc/hosts) ; nameserver $(grep '^nameserver' /etc/resolv.conf | awk '{print $2}' | masque | tr '\n' ' '); faux DNS $([ -n "$P" ] && echo "lancé, $(grep -c '^écoute' "$O/dns-$cas.log") ligne d'écoute" || echo absent)"
if [ "$quoi" = getent ] || [ "$quoi" = getent4 ]; then
  base=hosts; [ "$quoi" = getent4 ] && base=ahostsv4
  debut=$(date +%s); getent "$base" sum.golang.org > "$O/$cas.log" 2>&1; r=$?
  echo "  getent $base sum.golang.org : code $r ; durée $(( $(date +%s) - debut )) s ; $(masque < "$O/$cas.log" | head -2 | tr '\n' ' ')"
else
  chmod -R u+w "$G" 2> /dev/null; rm -rf "$G"; mkdir -p "$G/home" "$G/gopath" "$G/gocache" "$G/tmp"
  cp -r "$Fi/module" "$G/module"; cp "$gosum" "$G/module/go.sum"
  echo "  go.sum du module : $(wc -l < "$G/module/go.sum") lignes, dont ligne h1 du zip : $(grep -c "^$MOD v0.3.1 h1:" "$G/module/go.sum")"
  cd "$G/module" || exit 93
  debut=$(date +%s)
  env -i HOME="$G/home" PATH="$GO/bin" TMPDIR="$G/tmp" GOPATH="$G/gopath" GOCACHE="$G/gocache" GOENV=off GOTOOLCHAIN=local \
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 GOPROXY="file://$ANCIEN" GOSUMDB=sum.golang.org GONOSUMDB= GOPRIVATE= GONOPROXY= \
    GOINSECURE= GOFLAGS="-trimpath -x" go mod download "$MOD@v0.3.1" > "$O/$cas.log" 2>&1
  r=$?
  echo "  go mod download : code $r ; durée $(( $(date +%s) - debut )) s"
  L=$O/$cas.log
  echo "  lignes « # get » : $(grep -c '^# get ' "$L") ; vers https://sum.golang.org/ : $(grep -c '^# get https://sum.golang.org/' "$L") ; dont lookup : $(grep -c '^# get https://sum.golang.org/lookup/' "$L") ; vers /sumdb/ : $(grep -c '^# get .*/sumdb/' "$L") ; autres : $(grep '^# get ' "$L" | grep -vc '^# get https://sum.golang.org/')"
  grep '^# get ' "$L" | masque | head -6 | cut -c1-260 | sed 's/^/    | /'
  grep -v '^# get \|^mkdir \|^cd \|^rm \|^mv \|^cp \|^#' "$L" | masque | awk '!vu[$0]++' | head -6 | cut -c1-300 | sed 's/^/    > /'
  echo "  « verifying » : $(grep -c 'verifying' "$L") ; « no such host » : $(grep -c 'no such host' "$L") ; « i/o timeout » : $(grep -c 'i/o timeout' "$L") ; « connection refused » : $(grep -c 'connection refused' "$L") ; « SECURITY ERROR » : $(grep -c 'SECURITY ERROR' "$L") ; « checksum mismatch » : $(grep -c 'checksum mismatch' "$L")"
  echo "  base de sommes en cache : pkg/sumdb $(find "$G/gopath/pkg/sumdb" -type f 2> /dev/null | wc -l) fichiers ; pkg/mod/cache/download/sumdb $(find "$G/gopath/pkg/mod/cache/download/sumdb" -type f 2> /dev/null | wc -l) fichiers"
  echo "  zip du module dans le cache : $([ -f "$G/gopath/pkg/mod/cache/download/$MOD/@v/v0.3.1.zip" ] && echo présent || echo absent) ; ligne h1 du zip dans go.sum après : $(grep -c "^$MOD v0.3.1 h1:" "$G/module/go.sum")"
  cd "$T" || exit 94
  chmod -R u+w "$G" 2> /dev/null; rm -rf "$G"; echo "  dossier de l'essai effacé : $([ -e "$G" ] && echo NON || echo oui)"
fi
if [ -n "$P" ]; then
  kill "$P" 2> /dev/null; wait "$P" 2> /dev/null
  echo "  faux DNS : $(grep -c '^REQ ' "$O/dns-$cas.log") questions ; $(grep '^REQ ' "$O/dns-$cas.log" | sort | uniq -c | tr -s ' \n' ' ')$(grep -c '^ILLISIBLE' "$O/dns-$cas.log") illisibles"
fi
exit 0
