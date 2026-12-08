#!/usr/bin/env bash
# Témoins CP-1 et CP-2 de la porte cargo (cadrage-cargo-binaire.md, prédictions écrites avant ce script) : les deux branches de
# cargoGate qui n'avaient qu'un test unitaire, par la façade, sur les captures cargo du vrai Nexus servies par le mandataire de
# banc en mode copie qui exige l'en-tête des canaris (--exige-auth), sous unshare -rn, identifiants CANARIS justes :
#   CP-1 : capture anonyme (config.json sans auth-required) : refus qui nomme auth-required ;
#   CP-2 : capture authentifiée, --interdit config.json (403 après le contrôle de l'en-tête) : refus au 403.
# Dispositif repris de mandataires_temoins.sh (lance, journal, canaris). Usage :
#   bash cargo_porte_temoins.sh <dossier contenant l'exécutable hermeto (lien vers closure)> <dossier de travail neuf>
set -u
H=$1; W=$2
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
. "$BANC/mandataire_commun.sh"
CAPCA=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-cargo-anonyme
CAPCB=$HOME/.cache/supply-chain-argo-l3/remplacant-go/nexus/captures-cargo-auth
for x in anonyme:"$CAPCA" auth:"$CAPCB"; do
  if ! (cd "${x#*:}" 2>/dev/null && sha256sum -c --quiet "$BANC/nexus-captures-cargo-${x%%:*}.sha256" > /dev/null 2>&1); then
    echo "ARRÊT : captures cargo ${x%%:*} absentes ou changées (refaire nexus_capture_cargo.sh)"; exit 1
  fi
done
B=$(readlink -f "$H/hermeto")
echo "début $(date -u +%Y-%m-%dT%H:%M:%SZ) ; binaire $(sha256sum "$B" | cut -c1-16) ; $("$CARGO_FERMETURE/cargo" --version)"
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd
B64J=$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)
umask 077; printf 'Basic %s' "$B64J" > "$W/exige"; umask 022
CHEMIN="$CARGO_FERMETURE:/usr/bin:/bin"

# lance : $1 dossier du cas (source en place), $2 capture, $3 options du mandataire ; façade sous strace -e execve, unshare -rn
lance() {
  local d=$1 cap=$2 opts=$3
  mkdir -p "$d/maison"
  local e=(env -i "HOME=$d/maison" "PATH=$CHEMIN" "SSL_CERT_FILE=$W/tls/ac.pem" SOURCE_DATE_EPOCH=1764547200
    "HERMETO_CARGO__PROXY_URL=$M/$(depot_de cargo)/" "HERMETO_CARGO__PROXY_LOGIN=$LOGIN" "HERMETO_CARGO__PROXY_PASSWORD=$MDP"
    /usr/bin/strace -f -v -s 4096 -e trace=execve -o "$d/strace"
    "$W/bin/hermeto" fetch-deps "$(entree_de cargo)" --source "$d/source" --output "$d/output")
  { printf 'cd %q\n' "$d"; printf '%q ' "${e[@]}"; printf '> %q 2>&1\n' "$d/log"; } > "$d/cmd.sh"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $cap $d/journal $W/tls/srv.pem $W/tls/srv.key copie $opts > /dev/null 2>&1 &
    sleep 1; bash $d/cmd.sh; r=\$?; kill %1; exit \$r"
}
journal() { [ -f "$1/journal" ] && awk '{c = ($2 ~ /config\.json$/) ? "config.json" : "autre"; print c "/" $1 "/" ($3 == "" ? "-" : $3)}' "$1/journal" | sort | uniq -c | tr '\n' ' ' | tr -s ' ' || echo "aucune demande"; }
canaris() {
  local n=0 c
  for c in "$LOGIN" "$MDP" "$B64J"; do n=$((n + $(grep -rlF -- "$c" "$1/output" "$1/log" "$1/journal" 2>/dev/null | wc -l))); done
  echo "canaris : fichiers $n ; execve enfants $(grep -F 'execve(' "$1/strace" | grep -vF -e "execve(\"$W/bin/hermeto\"" -e "execve(\"$B\"" | grep -cF -e "$LOGIN" -e "$MDP" -e "$B64J")"
}
vendor() { grep -F 'execve(' "$1/strace" | grep -cF '"vendor"'; }
raison() { grep -m1 -oE '(ERROR|REFUSED:|Error:) .*' "$1/log" | sed -E 's/^[0-9-]+ [0-9:]+ //' | cut -c1-260; }
temoin() {  # $1 nom, $2 capture, $3 options du mandataire
  local d=$W/$1; mkdir -p "$d"; source_de cargo "$d/source"
  lance "$d" "$2" "$3"; local r=$?
  echo "$1 : code $r ; bom.json $([ -e "$d/output/bom.json" ] && echo oui || echo non) ; $(journal "$d") ; execve de cargo vendor : $(vendor "$d") ; $(canaris "$d") ; $(raison "$d")"
}
temoin CP-1 "$CAPCA" "--exige-auth $W/exige"
temoin CP-2 "$CAPCB" "--exige-auth $W/exige --interdit config.json"
echo "fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
