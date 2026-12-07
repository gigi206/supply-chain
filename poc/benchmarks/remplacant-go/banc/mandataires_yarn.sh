#!/usr/bin/env bash
# Mesures MY du chapitre « mandataires » (cadrage-mandataires-identifiants.md, prédictions détaillées) : yarn 4.18.0 reçoit-il
# les identifiants du mandataire par npmAuthIdent, sous quelle forme, et où les envoie-t-il ? Copie de Traefik webui, réglages de
# runYarn comme yarn_registre.sh, autorité par NODE_USE_SYSTEM_CA=1 et SSL_CERT_FILE (comme closure) ; registre_tls.py
# --exige-auth sur le deps/npm vérifié de fermetures/reel/yarn-traefik/nous. Canaris seuls.
# Usage : bash mandataires_yarn.sh <dossier neuf>
set -u
W=$1
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W/tls"
CP=$HOME/.cache/supply-chain-poc/outils/corepack
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
T=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/yarn-traefik
NPM=$T/nous/deps/npm
P1=18481; P2=18482
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
SPECIAL='canari${HOME}#"\é'
R=react-icons/-/react-icons-5.7.0.tgz
( cd "$W/tls"
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 2 -subj /CN=ac-banc-mandataires -keyout ac.key -out ac.pem \
    -addext basicConstraints=critical,CA:TRUE -addext keyUsage=critical,keyCertSign,cRLSign 2>/dev/null
  openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -subj /CN=127.0.0.1 -keyout srv.key -out srv.csr 2>/dev/null
  printf 'subjectAltName=IP:127.0.0.1,IP:127.0.0.2\nbasicConstraints=critical,CA:FALSE\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=serverAuth\nsubjectKeyIdentifier=hash\nauthorityKeyIdentifier=keyid\n' > ext
  openssl x509 -req -in srv.csr -CA ac.pem -CAkey ac.key -CAcreateserial -days 2 -extfile ext -out srv.pem 2>/dev/null )
AC=$W/tls/ac.pem
b64() { printf '%s:%s' "$1" "$2" | base64 -w0; }
printf 'Basic %s' "$(b64 "$LOGIN" "$MDP")" > "$W/auth-juste"
printf 'Basic %s' "$(b64 "$LOGIN" "$SPECIAL")" > "$W/auth-special"
# valeur YAML entre guillemets doubles (comme le JSON qu'écrit closure) : \ et " échappés
yq_special=$(printf '%s' "$LOGIN:$SPECIAL" | sed 's/\\/\\\\/g; s/"/\\"/g')

copie() {  # $1 dossier, $2 lignes ajoutées au .yarnrc.yml
  cp -r "$T/src/webui" "$1"; rm -rf "$1/node_modules" "$1/.yarn/cache" "$1/.yarn/install-state.gz"
  { cat "$T/src/webui/.yarnrc.yml"
    printf 'enableGlobalCache: true\nglobalFolder: %s\nenableMirror: false\nenableScripts: false\nenableConstraintsChecks: false\n' "$1.glob"
    printf 'checksumBehavior: throw\nenableImmutableInstalls: true\nenableTelemetry: false\nnpmRegistryServer: "https://127.0.0.1:%s"\n' "$P1"
    printf 'unsafeHttpWhitelist: []\nenableStrictSsl: true\nenableNetwork: true\n'
    printf '%s\n' "$2"; } > "$1/.yarnrc.yml.neuf"
  mv "$1/.yarnrc.yml.neuf" "$1/.yarnrc.yml"; chmod 600 "$1/.yarnrc.yml"
}
lancer() {  # $1 dossier ; yarn install --immutable --mode skip-build sous strace (execve, environnement compris)
  local d=$1; mkdir -p "$d.maison"
  (cd "$d" && env -i "PATH=$CP/bin:$NODE:/usr/bin:/bin" "COREPACK_HOME=$CP" COREPACK_ENABLE_NETWORK=0 CI=1 "HOME=$d.maison" \
    "XDG_CONFIG_HOME=$d.maison/.config" NODE_USE_SYSTEM_CA=1 "SSL_CERT_FILE=$AC" timeout 900 \
    /usr/bin/strace -f -v -qq -s 1000 -e trace=execve -o "$d.strace" yarn install --immutable --mode skip-build > "$d.log" 2>&1)
}
registre() {  # $1 port, $2 journal, $3… options de registre_tls.py
  local p=$1 j=$2; shift 2
  python3 -I "$BANC/registre_tls.py" "$NPM" "$p" "$j" "$W/tls/srv.pem" "$W/tls/srv.key" "$@" &
  sleep 1
}
marques() { awk '{m = "sans"; if ($0 ~ /Authorization juste/) m = "juste"; else if ($0 ~ /Authorization fausse/) m = "fausse"; print $1 "/" m}' "$1" | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
zips() { find "$1.glob/cache" -name '*.zip' 2>/dev/null | wc -l; }
erreur() { grep -o -E 'YN[0-9]{4}: .*' "$1.log" | grep -v -E 'YN0000|YN0085|YN0013' | head -1 | cut -c1-150; }
fuites() { cat "$1.log" "$1.strace" 2>/dev/null | grep -c -F -e "$LOGIN" -e "$MDP" -e "$FAUX" -e "canari\${" -e "$(b64 "$LOGIN" "$MDP")"; }

veut() { [ -z "${CAS:-}" ] || [[ " $CAS " == *" $1 "* ]]; }  # CAS="MY2d MY2e" : ces cas seuls

cas() {  # $1 cas, $2 lignes de réglages, $3 en-tête exigé, $4 second registre ("" | port | hote)
  local c=$1 d=$W/$1 r o=() R1 R2=
  veut "$c" || return 0
  case $4 in
    port) o=(--redirige "$R" "https://127.0.0.1:$P2/$R") ;;
    hote) o=(--redirige "$R" "https://127.0.0.2:$P1/$R") ;;
  esac
  registre $P1 "$d.registre" --exige-auth "$3" "${o[@]}"; R1=$!
  case $4 in
    port) registre $P2 "$d.second" --exige-auth "$3"; R2=$! ;;
    hote) registre $P1 "$d.second" --exige-auth "$3" --hote 127.0.0.2; R2=$! ;;
  esac
  copie "$d" "$2"; lancer "$d"; r=$?
  kill $R1 $R2 2>/dev/null; wait $R1 $R2 2>/dev/null
  echo "== $c : code $r ; zips $(zips "$d") ; demandes $(wc -l < "$d.registre") : $(marques "$d.registre") ; $(erreur "$d")"
  [ -n "$4" ] && echo "   second registre ($4) : $(marques "$d.second") $(head -2 "$d.second" | cut -c1-120 | tr '\n' ' ')"
  echo "   canaris dans la sortie de yarn ou strace (arguments, environnement) : $(fuites "$d") ; execve : $(grep -c 'execve(' "$d.strace")"
}

cas MY0 "" "$W/auth-juste" ""
cas MY1 "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s:%s"' "$LOGIN" "$MDP")" "$W/auth-juste" ""
cas MY1b "$(printf 'npmRegistries:\n  "//127.0.0.1:%s":\n    npmAlwaysAuth: true\n    npmAuthIdent: "%s:%s"' "$P1" "$LOGIN" "$MDP")" "$W/auth-juste" ""
cas MY2a "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s"' "$(b64 "$LOGIN" "$MDP")")" "$W/auth-juste" ""
cas MY2b "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s"' "$yq_special")" "$W/auth-special" ""
cas MY2c "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s"' "$(b64 "$LOGIN" "$SPECIAL")")" "$W/auth-special" ""
# MY2d et MY2e (relecture après MY) : séparer la cause de MY2b
yq_d=$(printf '%s' "$LOGIN:canari\${HOME}" | sed 's/\\/\\\\/g; s/"/\\"/g'); printf 'Basic %s' "$(b64 "$LOGIN" 'canari${HOME}')" > "$W/auth-d"
yq_e=$(printf '%s' "$LOGIN:canari#\"\\é" | sed 's/\\/\\\\/g; s/"/\\"/g'); printf 'Basic %s' "$(b64 "$LOGIN" 'canari#"\é')" > "$W/auth-e"
cas MY2d "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s"' "$yq_d")" "$W/auth-d" ""
cas MY2e "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s"' "$yq_e")" "$W/auth-e" ""
cas MY3a "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s:%s"' "$LOGIN" "$MDP")" "$W/auth-juste" port
cas MY3b "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s:%s"' "$LOGIN" "$MDP")" "$W/auth-juste" hote
cas MY4 "$(printf 'npmAlwaysAuth: true\nnpmAuthIdent: "%s:%s"' "$LOGIN" "$FAUX")" "$W/auth-juste" ""
