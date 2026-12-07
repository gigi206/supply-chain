#!/usr/bin/env bash
# Mesures MG du chapitre « mandataires » (cadrage-mandataires-identifiants.md, prédictions détaillées) : le vrai go 1.27.3
# reçoit-il les identifiants du mandataire par NETRC, et où les envoie-t-il ? go mod download -json dans une copie de go-yq,
# environnement de goEnv (internal/closure/gomod.go) sauf GOAUTH et NETRC ; GOPROXY = captures du vrai Nexus servies par
# mandataire_banc.py en mode copie avec --exige-auth, sous unshare -rn. Canaris seuls.
# Usage : bash mandataires_go.sh <dossier neuf>
set -u
W=$1
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
BANC=$(cd "$(dirname "$0")" && pwd)
G=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.27.3.linux-amd64/bin
CAP=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e; SPECIAL='canari#"\é-91bd'
ZIP=/github.com/go-ini/ini/@v/v1.67.0.zip
mkdir -p "$W/tls"
# autorité et certificat du banc pour 127.0.0.1 et 127.0.0.2 (comme ac_banc.sh, un nom de plus)
( cd "$W/tls"
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=ac-banc-mandataires -keyout ac.key -out ac.pem \
    -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=127.0.0.1 -keyout srv.key -out srv.csr 2>/dev/null
  printf 'subjectAltName=IP:127.0.0.1,IP:127.0.0.2\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n' > ext
  openssl x509 -req -in srv.csr -CA ac.pem -CAkey ac.key -CAcreateserial -days 2 -extfile ext -out srv.pem 2>/dev/null )
basic() { printf 'Basic %s' "$(printf '%s:%s' "$1" "$2" | base64 -w0)"; }
basic "$LOGIN" "$MDP" > "$W/auth-juste"
basic "$LOGIN" "$SPECIAL" > "$W/auth-special"

# $1 cas, $2 GOAUTH, $3 mot de passe du netrc ("" : pas de netrc), $4 fichier d'en-tête exigé, $5 second serveur
# ("" | port | hote), $6 strace (0|1)
cas() {
  local c=$1 d=$W/$1
  mkdir -p "$d/tmp/home"; cp -r "$F/go-yq/depot" "$d/source"
  local netrc=()
  if [ -n "$3" ]; then
    printf 'machine 127.0.0.1:18443\nlogin %s\npassword %s\n' "$LOGIN" "$3" > "$d/netrc"; chmod 600 "$d/netrc"; netrc=("NETRC=$d/netrc")
  fi
  local opts=() second=""
  case $5 in
    port) opts=(--redirige-vers https://127.0.0.1:18444 "$ZIP"); second="18444 127.0.0.1" ;;
    hote) opts=(--redirige-vers https://127.0.0.2:18443 "$ZIP"); second="18443 127.0.0.2" ;;
  esac
  unshare -rn bash -c 'ip link set lo up
    W=$1; d=$2; CAP=$3; BANC=$4; G=$5; AUTH=$6; GOAUTH=$7; ST=$8; SECOND=$9; shift 9
    python3 -I "$BANC/mandataire_banc.py" 18443 "$CAP" "$d.journal" "$W/tls/srv.pem" "$W/tls/srv.key" copie --exige-auth "$AUTH" "$@" > /dev/null 2>&1 &
    p1=$!; p2=
    if [ -n "$SECOND" ]; then
      set -- $SECOND
      python3 -I "$BANC/mandataire_banc.py" "$1" "$CAP" "$d.second.journal" "$W/tls/srv.pem" "$W/tls/srv.key" copie --exige-auth "$AUTH" --hote "$2" > /dev/null 2>&1 &
      p2=$!
    fi
    sleep 1
    t=$d/tmp
    e=(PATH=$G HOME=$t/home GOENV=off GOTOOLCHAIN=local GOFLAGS= GOPROXY=https://127.0.0.1:18443/repository/go-proxy/ GONOPROXY= GOPRIVATE=
       GONOSUMDB= GOINSECURE= "GOVCS=*:off" GOSUMDB=off GOAUTH=$GOAUTH GOCACHEPROG= GO111MODULE=on GOWORK=off CGO_ENABLED=0
       GOMODCACHE=$t/modcache GOCACHE=$t/cache GOPATH=$t/gopath GOTMPDIR=$t/home SSL_CERT_FILE=$W/tls/ac.pem)
    [ -f "$d/netrc" ] && e+=(NETRC=$d/netrc)
    cd "$d/source"
    if [ "$ST" = 1 ]; then
      env -i "${e[@]}" /usr/bin/strace -f -v -qq -s 1000 -e trace=execve -o "$d.strace" "$G/go" mod download -json > "$d.out" 2> "$d.err"
    else
      env -i "${e[@]}" "$G/go" mod download -json > "$d.out" 2> "$d.err"
    fi
    r=$?; kill $p1 $p2 2>/dev/null; wait 2>/dev/null; exit $r' _ "$W" "$d" "$CAP" "$BANC" "$G" "$4" "$2" "$6" "$second" "${opts[@]}"
  local r=$?
  local marques; marques=$(awk '{print $1 "/" $NF}' "$d.journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';')
  echo "== $c : code $r ; demandes $(wc -l < "$d.journal") ; codes/en-tête :$marques ; première : $(head -1 "$d.journal" | awk '{print $1, $NF}')"
  [ -f "$d.second.journal" ] && echo "   second serveur ($5) : $(awk '{print $1 "/" $NF, $2}' "$d.second.journal" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
  [ $r != 0 ] && grep -m1 -oE '"Error": "[^"]{0,160}' "$d.out" | head -1
  local fuite=0
  for f in "$d.out" "$d.err" "$d.journal" ${6:+"$d.strace"}; do
    [ -f "$f" ] || continue
    fuite=$((fuite + $(grep -c -F -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "canari#" "$f")))
  done
  echo "   canaris dans la sortie, le journal ou strace : $fuite"
  if [ "$6" = 1 ]; then
    echo "   execve : $(grep -c 'execve(' "$d.strace") ; NETRC vu dans strace : $(grep -c 'NETRC=' "$d.strace")"
  fi
}

cas MG1 netrc "$MDP" "$W/auth-juste" "" 1
cas MG1b off "$MDP" "$W/auth-juste" "" 0
cas MG1c netrc "$FAUX" "$W/auth-juste" "" 0
cas MG1d netrc "$SPECIAL" "$W/auth-special" "" 0
cas MG3a netrc "$MDP" "$W/auth-juste" port 0
cas MG3b netrc "$MDP" "$W/auth-juste" hote 0
