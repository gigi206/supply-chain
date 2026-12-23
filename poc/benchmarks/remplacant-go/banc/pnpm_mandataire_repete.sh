#!/usr/bin/env bash
# MT-403 pnpm (mandataires_temoins.sh) et X5 pnpm-altere (konflux_mandataire.sh), répétés seuls en alternant deux binaires : variation du
# nombre de demandes servies avant l'arrêt de pnpm (cadrage-modernisation.md, « Valeurs hors plage »). Même mandataire, mêmes captures.
# Usage : bash pnpm_mandataire_repete.sh <ancien binaire> <nouveau binaire> <dossier de travail neuf> <répétitions>
set -u
ANCIEN=$1; NEUF=$2; W=$3; N=$4
BANC=$(cd "$(dirname "$0")" && pwd)
[ ! -e "$W" ] || { echo "ARRÊT : $W existe déjà"; exit 1; }
mkdir -p "$W/h" "$W/b/ancien" "$W/b/neuf"; cp "$ANCIEN" "$W/h/hermeto"; H=$W/h
cp "$ANCIEN" "$W/b/ancien/hermeto"; cp "$NEUF" "$W/b/neuf/hermeto"
. "$BANC/mandataire_commun.sh" > /dev/null 2>&1
(cd "$CAP" && sha256sum -c --quiet "$BANC/nexus-captures.sha256" > /dev/null 2>&1) || { echo "ARRÊT : captures changées"; exit 1; }
LOGIN=canari-login-7f3a; MDP=canari-mdp-91bd
printf 'Basic %s' "$(printf '%s:%s' "$LOGIN" "$MDP" | base64 -w0)" > "$W/exige"
source_de pnpm "$W/s"
A=/typescript/-/typescript-6.0.3.tgz
for b in ancien neuf; do echo "$b : $(sha256sum < "$W/b/$b/hermeto" | cut -c1-16)"; done
un() {  # $1 cas, $2 binaire, $3 numéro, $4 options du mandataire, $5 variables en plus
  local d=$W/$1-$2-$3; mkdir -p "$d/maison"; cp -r "$W/s" "$d/source"
  unshare -rn bash -c "ip link set lo up; python3 -I $BANC/mandataire_banc.py $PORT $CAP $d/journal $W/tls/srv.pem $W/tls/srv.key copie $4 > /dev/null 2>&1 & m=\$!
    sleep 1; env -i HOME=$d/maison PATH=$NODE:$PNPM_FERMETURE:/usr/bin:/bin SSL_CERT_FILE=$W/tls/ac.pem SOURCE_DATE_EPOCH=1764547200 \
      HERMETO_PNPM__PROXY_URL=$M/npm-proxy/ $5 $W/b/$2/hermeto fetch-deps '{\"type\": \"pnpm\"}' --source $d/source --output $d/output > $d/log 2>&1
    r=\$?; kill \$m; exit \$r"
  echo "$1 $2 $? $(grep -c '^200' "$d/journal") $([ -e "$d/output/bom.json" ] && echo bom || echo sans-bom) $(awk 'v {n++} $1 == 403 {v = 1} END {print n + 0}' "$d/journal")" >> "$W/mesures"
  chmod -R u+w "$d"; rm -r -f --one-file-system -- "$d"
}
for i in $(seq "$N"); do for b in ancien neuf; do
  un mt403 $b "$i" "--exige-auth $W/exige --interdit $A" "HERMETO_PNPM__PROXY_LOGIN=$LOGIN HERMETO_PNPM__PROXY_PASSWORD=$MDP"
  un altere $b "$i" "--altere $A" ""
done; done
for c in mt403 altere; do for b in ancien neuf; do
  echo "$c $b : codes et bom $(awk -v c=$c -v b=$b '$1==c && $2==b {print $3, $5}' "$W/mesures" | sort | uniq -c | tr '\n' ';' | tr -s ' ') 200 servis : $(awk -v c=$c -v b=$b '$1==c && $2==b {print $4}' "$W/mesures" | sort -n | tr '\n' ' ') ; demandes après le 403 : $(awk -v c=$c -v b=$b '$1==c && $2==b {print $6}' "$W/mesures" | sort -n | tr '\n' ' ')"
done; done
