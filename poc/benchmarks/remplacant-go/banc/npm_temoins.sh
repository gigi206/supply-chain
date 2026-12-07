#!/usr/bin/env bash
# Témoins NB-T du chapitre npm par le vrai npm (cadrage-npm-binaire.md, après le code) : le binaire closure sur les chemins que les
# vrais cas ne parcourent pas. Identifiants CANARIS du banc, écrits ici, jamais réels.
#   T1  façade, mandataire de banc qui exige l'authentification, identifiants justes (npm-fecha) : code 0, en-tête juste, deps/ égal
#       à nous/deps ; aucun canari dans la sortie, le journal ni les arguments des processus (strace execve -s 4096) ;
#   T1b la même, mot de passe faux : refus ; aucun canari nulle part ;
#   T2  façade, mandataire, resolved sur registry.yarnpkg.com : demandes au mandataire, code 0 ;
#   T3  O3, vrai registre : C3 (verrou écrit sous legacy-peer-deps) et C4 (pair incompatible) passent au second lancement ;
#       désaccord hors pairs (entrée scheduler retirée) refusé ;
#   T4  https sans integrity sur 127.0.0.1:443 (unshare -rn) : sans complément refus avant npm (aucune demande) ; complément juste :
#       code 0, npm-url/ écrit ; complément faux : refus (EINTEGRITY) ;
#   T5  refus de version (CLOSURE_NPM_CLI vers un faux npm qui répond 9.9.9) ;
#   T6  resolved en http:// : refus avant npm ;
#   T7  entrée incluse (inBundle) : code 0, la seule archive du parent écrite ;
#   T8  canaris : scripts et .npmrc du projet, sortie dans les sources : aucun canari créé, aucun .npmrc du projet ouvert
#       (strace openat), code 0 par le mandataire de banc ;
#   T1c identifiants par --config-file : fichier seul juste, code 0 ; fichier faux et variable juste, code 0 (la variable gagne) ;
#   T9  entrée https des sources sur l'origine du mandataire (127.0.0.1:443, unshare -rn) : refus avant npm, aucune demande ;
#   T10 espace de travail à bin absent de la copie : code 0.
# T1 cherche aussi les canaris dans l'environnement des processus enfants (strace -v), hors celui de closure (qui les reçoit).
# Usage : bash npm_temoins.sh <binaire closure> <dossier de travail neuf>
set -u
B=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
NODE=$HOME/.local/share/mise/installs/node/22.22.0/bin
CLI=$NODE/../lib/node_modules/npm/bin/npm-cli.js
F=$HOME/.cache/supply-chain-argo-l3/fermetures/reel/git/npm-fecha
P1=18481
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ)"
bash "$BANC/ac_banc.sh" "$W/tls"; AC=$W/tls/ac.pem
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd; FAUX=canari-faux-2c5e
umask 077; printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/exige"; umask 022

# verrous de react-dom écrits par npm (dispositif du banc, comme npm_pairs.sh)
verrou() {  # $1 dossier, $2 dépendances JSON, $3 legacy ou normal
  mkdir -p "$1/maison"; : > "$1/vu"; : > "$1/vg"
  printf '{"name": "pairs", "version": "1.0.0", "private": true, "dependencies": %s}\n' "$2" > "$1/package.json"
  local l=(); [ "$3" = legacy ] && l=(--legacy-peer-deps)
  (cd "$1" && env -i PATH=/usr/bin:/bin "HOME=$1/maison" "$NODE/node" "$CLI" install --package-lock-only --ignore-scripts --no-audit \
    --no-fund "${l[@]}" --prefix "$1" --userconfig "$1/vu" --globalconfig "$1/vg" --cache "$1/cache" --registry https://registry.npmjs.org/ \
    --update-notifier=false > "$1/log" 2>&1) || echo "  verrou $1 : échec"
  rm -rf "$1/maison" "$1/cache" "$1/vu" "$1/vg" "$1/log"
}
verrou "$W/m-C2" '{"react-dom": "18.2.0"}' normal
verrou "$W/m-C3" '{"react-dom": "18.2.0"}' legacy
verrou "$W/m-C4" '{"react": "17.0.2", "react-dom": "18.2.0"}' legacy
python3 -I "$BANC/npm_reg_banc.py" "$F/src/package-lock.json" "$F/nous/deps/npm" "$W/reg" > /dev/null
python3 -I "$BANC/npm_temoins_projets.py" "$W" "$F" "$F/nous/deps/npm/fecha-4.2.3.tgz"
ln -s . "$W/reg/prefixe"
: > "$W/p1.log"
python3 -I "$BANC/registre_tls.py" "$W/reg" "$P1" "$W/p1.log" "$W/tls/srv.pem" "$W/tls/srv.key" --exige-auth "$W/exige" &
S1=$!; sleep 1
MAND="https://127.0.0.1:$P1/prefixe/"

facade() {  # $1 nom, $2 source, $3 sortie, $4… variables ; sous strace (execve, openat) ; sortie : code
  local n=$1 src=$2 out=$3; shift 3; mkdir -p "$W/$n.maison"
  env -i "HOME=$W/$n.maison" "PATH=$NODE:/usr/bin:/bin" "SSL_CERT_FILE=$AC" "$@" \
    strace -f -qq -v -s 4096 -e trace=execve,openat -o "$W/$n.strace" "$B" hermeto ${CFG:+--config-file "$CFG"} fetch-deps '{"type": "npm"}' --source "$src" \
    --output "$out" > "$W/$n.log" 2>&1
  echo "$?"
}
fuite() {  # $1… fichiers ou dossiers : canaris trouvés
  local t=""
  for s in "$LOGIN" "$MDP" "$FAUX" "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" "$(printf '%s:%s' "$LOGIN" "$FAUX" | base64 -w0)"; do
    local x; x=$(grep -r -l -a -F -- "$s" "$@" 2>/dev/null | sed "s|$W/||" | tr '\n' ' '); [ -n "$x" ] && t="$t [${s:0:12}… dans $x]"
  done
  echo "${t:- aucun}"
}
avant() { wc -l < "$W/p1.log"; }
depuis() { tail -n +"$(( $1 + 1 ))" "$W/p1.log" | sed -E 's/ \[[^]]*\]$//' | awk '{print $1, $2, $3}' | sort | uniq -c | tr -s ' ' | tr '\n' ';'; }
raison() { grep -m1 -oE '(ERROR|Error:) .*' "$1" | cut -c1-200; }
egal() {  # $1 sortie : archives de deps/npm égales à nous/deps/npm
  local n=0 e=0; for f in "$1"/deps/npm/*.tgz; do [ -e "$f" ] || continue; n=$((n+1)); cmp -s "$f" "$F/nous/deps/npm/$(basename "$f")" && e=$((e+1)); done
  echo "$e sur $n égales à nous/deps/npm"
}

echo "== T1 (identifiants justes)"
a=$(avant); r=$(facade T1 "$W/src-fecha" "$W/T1.out" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T1 : code $r ; mandataire : $(depuis "$a") ; $(egal "$W/T1.out") ; journal : $(grep -c 'credentials of npm' "$W/T1.log") ligne(s) d'identifiants"
echo "  canaris dans la sortie et le journal :$(fuite "$W/T1.out" "$W/T1.log") ; dans les arguments et l'environnement des processus enfants :$(grep 'execve(' "$W/T1.strace" | tail -n +2 > "$W/T1.execve"; fuite "$W/T1.execve") ($(wc -l < "$W/T1.execve") exécutions)"
echo "  .tmp-npm restant : $(find "$W/T1.out" -name '.tmp-npm' | wc -l)"
echo "== T1b (mot de passe faux)"
a=$(avant); r=$(facade T1b "$W/src-fecha" "$W/T1b.out" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$FAUX")
echo "T1b : code $r ; mandataire : $(depuis "$a") ; $(raison "$W/T1b.log")"
echo "  canaris dans la sortie et le journal :$(fuite "$W/T1b.out" "$W/T1b.log") ; dans les processus enfants :$(grep 'execve(' "$W/T1b.strace" | tail -n +2 > "$W/T1b.execve"; fuite "$W/T1b.execve")"
echo "== T1c (identifiants par --config-file)"
printf 'npm:\n  proxy_url: %s\n  proxy_login: %s\n  proxy_password: %s\n' "$MAND" "$LOGIN" "$MDP" > "$W/cfg-juste.yaml"
printf 'npm:\n  proxy_url: %s\n  proxy_login: %s\n  proxy_password: %s\n' "$MAND" "$LOGIN" "$FAUX" > "$W/cfg-faux.yaml"
a=$(avant); r=$(CFG=$W/cfg-juste.yaml facade T1c-fichier "$W/src-fecha" "$W/T1c-fichier.out")
echo "T1c fichier seul : code $r ; mandataire : $(depuis "$a") ; canaris :$(fuite "$W/T1c-fichier.out" "$W/T1c-fichier.log")"
a=$(avant); r=$(CFG=$W/cfg-faux.yaml facade T1c-variable "$W/src-fecha" "$W/T1c-variable.out" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T1c fichier faux, variable juste : code $r ; mandataire : $(depuis "$a")"
echo "== T10 (bin d'un espace de travail absent de la copie)"
a=$(avant); r=$(facade T10 "$W/src-bin" "$W/T10.out" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T10 : code $r ; mandataire : $(depuis "$a") ; $(raison "$W/T10.log")"
echo "== T2 (registry.yarnpkg.com sous mandataire)"
a=$(avant); r=$(facade T2 "$W/src-yarnpkg" "$W/T2.out" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T2 : code $r ; mandataire : $(depuis "$a") ; $(egal "$W/T2.out") ; $(grep -o '[0-9]* registry.yarnpkg.com entries sent to the proxy' "$W/T2.log")"
echo "== T7 (entrée incluse)"
a=$(avant); r=$(facade T7 "$W/src-bundle" "$W/T7.out" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T7 : code $r ; mandataire : $(depuis "$a") ; deps : $(cd "$W/T7.out/deps" 2>/dev/null && find . -type f | sort | tr '\n' ' ') ; $(raison "$W/T7.log")"
echo "== T8 (canaris, sortie dans les sources)"
a=$(avant); r=$(facade T8 "$W/src-canaris" "$W/src-canaris/sortie" "HERMETO_NPM__PROXY_URL=$MAND" "HERMETO_NPM__PROXY_LOGIN=$LOGIN" "HERMETO_NPM__PROXY_PASSWORD=$MDP")
echo "T8 : code $r ; mandataire : $(depuis "$a") ; canaris créés : [$(ls "$W/canaris" | tr '\n' ' ')] ; connexions au port 9 : $(grep -c 'htons(9)' "$W/T8.strace")"
echo "  réglages lus ou tentés par npm (openat en lecture de userconfig, globalconfig, *npmrc) : $(grep -E 'openat\(' "$W/T8.strace" | grep 'O_RDONLY' | grep -E '"[^"]*(userconfig|globalconfig|npmrc)"' | sed -E 's/^[0-9]+ //; s/, O_RDONLY[^)]*\)//' | sed "s|$W/||" | sort | uniq -c | tr -s ' ' | tr '\n' ';')"
echo "  dont .npmrc du projet : $(grep -E "openat\(.*\"$W/src-canaris/\.npmrc\"" "$W/T8.strace" | grep -v -c ' = -1')"
kill $S1; wait $S1 2>/dev/null

echo "== T3 (O3, vrai registre)"
for c in C3 C4 desaccord; do
  s=$W/m-$c; [ $c = desaccord ] && s=$W/src-desaccord
  mkdir -p "$W/T3-$c.maison"
  env -i "HOME=$W/T3-$c.maison" "PATH=$NODE:/usr/bin:/bin" "$B" fetch "$s" "$W/T3-$c.out" '[{"type": "npm", "path": "."}]' > "$W/T3-$c.log" 2>&1
  r=$?
  echo "T3 $c : code $r ; relance : $(grep -c 'run again with it' "$W/T3-$c.log") ; $(grep -m1 -oE 'failed with [A-Z]+[^;]*' "$W/T3-$c.log" | cut -c1-120) ; $(tail -1 "$W/T3-$c.log" | cut -c1-160)"
  [ $c = desaccord ] && python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1]))["refused"]; print("  refus :", len(r), "|", (r[0]["reason"][:220] if r else ""))' "$W/T3-$c.out/closure.json" 2>&1 | tail -1
done

echo "== T4 (https sans integrity, 127.0.0.1:443 sous unshare -rn)"
for v in sans juste faux; do
  sup=(); [ $v = juste ] && sup=(--supplement "$W/complement-https.json"); [ $v = faux ] && sup=(--supplement "$W/complement-https-faux.json")
  : > "$W/p443-$v.log"; mkdir -p "$W/T4-$v.maison"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_tls.py $W/ext 443 $W/p443-$v.log $W/tls/srv.pem $W/tls/srv.key > /dev/null 2>&1 &
    sleep 1; env -i HOME=$W/T4-$v.maison PATH=$NODE:/usr/bin:/bin SSL_CERT_FILE=$AC $B fetch $W/src-https $W/T4-$v.out '[{\"type\": \"npm\", \"path\": \".\"}]' ${sup[*]} > $W/T4-$v.log 2>&1; r=\$?; kill %1; exit \$r"
  r=$?
  echo "T4 $v : code $r ; demandes au serveur : $(wc -l < "$W/p443-$v.log") ; npm-url : $(find "$W/T4-$v.out/deps/npm-url" -type f 2>/dev/null | wc -l) ; refus : $(python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1]))["refused"]; print(len(r), "|", r[0]["reason"][:160] if r else "")' "$W/T4-$v.out/closure.json" 2>&1 | tail -1)"
done

echo "== T9 (entrée des sources sur l'origine du mandataire, 127.0.0.1:443 sous unshare -rn)"
: > "$W/p443-origine.log"; mkdir -p "$W/T9.maison"
unshare -rn bash -c "ip link set lo up; python3 -I $BANC/registre_tls.py $W/reg 443 $W/p443-origine.log $W/tls/srv.pem $W/tls/srv.key --exige-auth $W/exige > /dev/null 2>&1 &
  sleep 1; env -i HOME=$W/T9.maison PATH=$NODE:/usr/bin:/bin SSL_CERT_FILE=$AC HERMETO_NPM__PROXY_URL=https://127.0.0.1/prefixe/ HERMETO_NPM__PROXY_LOGIN=$LOGIN HERMETO_NPM__PROXY_PASSWORD=$MDP $B hermeto fetch-deps '{\"type\": \"npm\"}' --source $W/src-origine --output $W/T9.out > $W/T9.log 2>&1; r=\$?; kill %1; exit \$r"
echo "T9 : code $? ; demandes : $(wc -l < "$W/p443-origine.log") (dont /autre : $(grep -c '/autre/' "$W/p443-origine.log")) ; $(raison "$W/T9.log")"
echo "== T5 (refus de version)"
printf 'console.log("9.9.9")\n' > "$W/faux-npm-cli.js"
env -i "HOME=$W/T5.maison" "PATH=$NODE:/usr/bin:/bin" CLOSURE_NPM_CLI="$W/faux-npm-cli.js" "$B" fetch "$W/src-fecha" "$W/T5.out" '[{"type": "npm", "path": "."}]' > "$W/T5.log" 2>&1
echo "T5 : code $? ; $(python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1]))["refused"]; print(len(r), "refus |", [x["reason"][:120] for x in r if "version" in x["reason"]][:1])' "$W/T5.out/closure.json" 2>&1 | tail -1)"
echo "== T6 (resolved en http://)"
env -i "HOME=$W/T6.maison" "PATH=$NODE:/usr/bin:/bin" "$B" fetch "$W/src-http" "$W/T6.out" '[{"type": "npm", "path": "."}]' > "$W/T6.log" 2>&1
echo "T6 : code $? ; $(python3 -I -c 'import json,sys; r=json.load(open(sys.argv[1]))["refused"]; print(len(r), "refus |", sorted({x["reason"][:110] for x in r}))' "$W/T6.out/closure.json" 2>&1 | tail -1)"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
