#!/usr/bin/env bash
# Brique 21, étape B2 : caddy dans le Forgejo de la plateforme, par la synchro de la brique 01 (modèle : forgejo.sh traefik).
# Prédictions : resultats/caddy-forgejo-predictions.md.
#   sec       aucun réseau, virsh ni ssh : fichiers chargés, marques présentes (non vides), lecture de Loki en échec prévu
#   allumer   seuils de l'hôte, réseau supply-chain-poc, sc-stockage SEULE (Zot, Forgejo, Loki et Grafana y sont des services
#             systemd ; pas de cluster, OpenBao non requis), attente de ssh et de Forgejo ; minuteurs de la VM relevés
#   miroir    mirror/caddy créé vide (administrateur), /etc/synchro/caddy.env, un run de synchro@caddy : la VM télécharge caddy
#             depuis github.com et le publie avec le compte poc-sync ; pas de minuteur activé
#   fork      workspace/caddy, fork de mirror/caddy ; écriture pour l'équipe synchro (poc-sync) ; second run
#   controler lectures anonymes : tag, commit et arbre de v2.11.9 égaux à ceux tirés sur l'hôte ; droits des comptes ;
#             aucun webhook ; workspace/sample-app inchangé ; journaux de la synchro comptés dans Loki, à travers Grafana
#   eteindre  arrêt ACPI de sc-stockage si allumer l'a démarrée, jamais de destroy ; réseau si allumer l'a démarré
# Aucun secret en argument de commande ni dans le journal. Rien n'est supprimé dans Forgejo.
# Usage (racine du dépôt) : ACCORD='…' bash poc/bricks/21-applications/caddy-forgejo.sh <étape>
#   journal : resultats/caddy-forgejo-<étape>.log, refusé s'il existe ; reprise : PASSAGE=N.
set -euo pipefail
export LC_ALL=C DISTRO=rke2
[ -n "${ACCORD:-}" ] || { echo "ACCORD absent" >&2; exit 2; }
[[ ${PASSAGE:-1} =~ ^[0-9]+$ ]] || { echo "PASSAGE : chiffres seulement" >&2; exit 2; }
case ${1:-} in sec|allumer|miroir|fork|controler|eteindre) etape=$1 ;; *) echo "étape : sec|allumer|miroir|fork|controler|eteindre" >&2; exit 2 ;; esac
here=$(cd "$(dirname "$0")" && pwd)
. "$here/../08-trust-plane/commun.sh"
LOG=$here/resultats/caddy-forgejo-$etape${PASSAGE:+-passage$PASSAGE}.log
[ ! -e "$LOG" ] || { echo "journal déjà présent : $LOG" >&2; exit 2; }
F=https://${IP[sc-stockage]}:3000
M=$HOME/.cache/supply-chain-poc/21/b2-vm   # marqueurs : ce que « allumer » a démarré
TAG_OBJET=a356e5048bf0059a7b7bdc10f7823d410bd8d86b COMMIT=0d98caea58f794f88e709b1bef2880996a471bca ARBRE=5af0329527ad6aadebc48e02953d8385fa428b78   # caddy-tirer.log
TETE_SAMPLE=6391fd437f26696847041be3226bbbf633f55a2f
T=$HOME/.cache/supply-chain-poc/21/b2-travail   # rapports de sync.py et lignes de journal lues ; aucun jeton n'y est écrit
(umask 077 && mkdir -p "$T/loki")
EV_T=$T/loki
. "$here/../08c-durcissement/evenements-loki.sh"   # ev_requete : lecture de Loki à travers Grafana, compte auditeur
v() { virsh -c qemu:///system "$@" < /dev/null; }
echec() { echo "KO   $*"; exit 1; }
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echec "$1 : $2 (attendu : $3)"; fi; }
actif() { local l; if [ "$1" = net ]; then l=$(v net-list --name); else l=$(v list --name); fi || echec "virsh illisible"; grep -xF "$2" <<< "$l" > /dev/null; }
jeton() { printf 'header = "Authorization: token %s"\n' "$(cat "$S/forgejo-$1.token")"; }   # lu par curl sur son entrée standard
api() { # compte méthode chemin [corps]
  local c=$1 m=$2 u=$3; shift 3
  jeton "$c" | curl -q -K - -fsS --max-time 120 --cacert "$P/ca-poc.crt" -H 'Content-Type: application/json' -X "$m" "$F/api/v1$u" ${1:+-d "$1"}
}
code() { jeton admin | curl -q -K - -sS -o /dev/null -w '%{http_code}' --max-time 60 --cacert "$P/ca-poc.crt" "$F/api/v1$1"; }
creer() { # chemin-du-dépôt méthode chemin corps : créé seulement si le dépôt est absent (404), jamais sur une autre erreur
  local c; c=$(code "/repos/$1")
  case $c in 200) echo "$1 déjà présent" ;; 404) api admin "$2" "$3" "$4" > /dev/null; echo "$1 créé" ;; *) echec "$1 : HTTP $c" ;; esac
}
anonyme() { GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_TERMINAL_PROMPT=0 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.sslCAInfo GIT_CONFIG_VALUE_0="$P/ca-poc.crt" git "$@"; }
ref() { anonyme ls-remote "$F/$1.git" "$2" | awk -v r="$2" '$2 == r {print $1}'; }
run_synchro() { # libellé
  local f r=0
  sur sc-stockage "sudo systemctl start synchro@caddy.service" || r=$?
  sur sc-stockage "sudo journalctl -u synchro@caddy.service -b -o short-unix" | awk '/Starting synchro@/ {s = $1} /Finished synchro@/ {f = $1} END {printf "  durée : %.1f s\n", f - s}'
  [ "$r" = 0 ] || { sur sc-stockage "sudo journalctl -u synchro@caddy.service -n 15 -o cat"; echec "$1 : code $r"; }
  f=$(sur sc-stockage "sudo sh -c 'ls -1 /var/lib/synchro/caddy/rapports/*.json | tail -1'")
  sur sc-stockage "sudo cat $f" > "$T/rapport.json"
  echo "$1 : $(jq -c '{status, evenements: (.events | group_by(.type) | map({(.[0].type): length}) | add), refs_du_bundle: ((.bundle.refs // []) | length)}' "$T/rapport.json")"
  egal "$1 : état du rapport" "$(jq -r .status "$T/rapport.json")" ok
}
place() { sur sc-stockage "df -B1M / | tail -1 | awk '{print \"  disque de la VM : \" \$4 \" Mo libres\"}'; sudo du -sm /var/lib/synchro/caddy 2> /dev/null || true"; }

etape_sec() {
  local x
  for x in ev_requete sur copier jeton api code creer ref run_synchro; do egal "fonction $x" "$(declare -F "$x")" "$x"; done
  for x in forgejo-admin.token forgejo-poc-sync.token forgejo-poc-dev.token forgejo-poc-amont.token grafana-auditeur.password; do [ -s "$S/$x" ] && echo "OK   $x présent" || echec "$x absent"; done
  [ -s "$P/ca-poc.crt" ] && [ -s "$O/ssh/id_ed25519" ] && echo "OK   CA et clé ssh présentes" || echec "CA ou clé ssh absente"
  sed "s#^MIROIR=@FORGEJO@/#MIROIR=$F/#" "$here/systemd/caddy.env" > "$T/caddy.env"
  egal "caddy.env : adresse remplacée" "$(grep -c "^MIROIR=$F/mirror/caddy.git\$" "$T/caddy.env")" 1
  EV_GRAFANA=https://127.0.0.1:1
  ev_requete '{source="journal"} |= "synchro@caddy"' "$(date -d '-6 hours' +%s)" "$(date +%s)" 500
  egal "lecture de Loki, port fermé : pas d'arrêt du script" "$ev_etat, $ev_n, $ev_err" "erreur, 0, HTTP 000"
  F=https://127.0.0.1:1
  egal "Forgejo muet : code" "$(code /repos/mirror/caddy 2> /dev/null || true)" 000
  egal "Forgejo muet : rien n'est créé" "$( (creer mirror/caddy POST /x '{}') 2> /dev/null | tail -1 | grep -c '^KO')" 1
}
etape_allumer() {
  local m d d0
  ! actif dom sc-stockage || echec "sc-stockage déjà allumée, pas par ce script : rien n'est touché"
  ! actif dom sc-confiance && ! actif dom sc-build || echec "une autre VM du cluster tourne : rien n'est touché"
  [ ! -e "$M" ] || echec "marqueur 21/b2-vm présent : session déjà ouverte"
  m=$(awk '/^MemAvailable:/ {print int($2 / 1024)}' /proc/meminfo); d=$(stat -f -c '%a %S' /home | awk '{print int($1 * $2 / 1048576)}')
  echo "mémoire disponible $m Mo (seuil 14644 : VM 6144, autres charges 5500, marge 3000) ; /home $d Mo libres (seuil 15360)"
  [ "$m" -ge 14644 ] && [ "$d" -ge 15360 ] || echec "sous le seuil : rien n'est touché"
  mkdir -p "$M"
  actif net supply-chain-poc || { v net-start supply-chain-poc > /dev/null; : > "$M/reseau"; echo "réseau supply-chain-poc démarré"; }
  : > "$M/vm"; v start sc-stockage > /dev/null; d0=$SECONDS; echo "sc-stockage démarrée à $(date -u +%FT%TZ)"
  until sur sc-stockage true 2> /dev/null && [ "$(curl -q -sS -o /dev/null --max-time 5 --cacert "$P/ca-poc.crt" -w '%{http_code}' "$F/api/healthz" 2> /dev/null)" = 200 ]; do
    [ $((SECONDS - d0)) -lt 240 ] || echec "ssh ou Forgejo muet après 240 s (étape eteindre à jouer)"
    sleep 3
  done
  echo "OK   ssh et Forgejo : $((SECONDS - d0)) s"
  sur sc-stockage "systemctl is-active zot forgejo loki alloy grafana-server grafana 2> /dev/null | paste -sd' '; systemctl list-timers --no-pager --plain | awk '{print \"  \" \$0}'" || true
}
etape_miroir() {
  place
  [ "$(sur sc-stockage "sudo sh -c 'test -e /var/lib/synchro/caddy/miroir.git && echo oui || echo non'")" = non ] || echo "ÉCART état de caddy déjà présent dans la VM : run incrémental"
  creer mirror/caddy POST /orgs/mirror/repos '{"name": "caddy", "default_branch": "master", "private": false}'
  sed "s#^MIROIR=@FORGEJO@/#MIROIR=$F/#" "$here/systemd/caddy.env" > "$T/caddy.env"
  egal "caddy.env : adresse remplacée" "$(grep -c "^MIROIR=$F/mirror/caddy.git\$" "$T/caddy.env")" 1
  copier sc-stockage /tmp/caddy-env "$T/caddy.env"
  sur sc-stockage "sudo install -m 0644 /tmp/caddy-env/caddy.env /etc/synchro/caddy.env && rm -r /tmp/caddy-env"
  run_synchro "premier run (sans fork)"
  egal "mirror/caddy : tag v2.11.9" "$(ref mirror/caddy refs/tags/v2.11.9)" "$TAG_OBJET"
  place
}
etape_fork() {
  local id
  creer workspace/caddy POST /repos/mirror/caddy/forks '{"organization": "workspace", "name": "caddy"}'
  for _ in $(seq 60); do [ -n "$(ref workspace/caddy refs/tags/v2.11.9)" ] && break; sleep 2; done
  id=$(api admin GET /orgs/workspace/teams | jq -r '.[] | select(.name == "synchro") | .id')
  [[ $id =~ ^[0-9]+$ ]] || echec "équipe workspace/synchro introuvable (créée par la brique 01)"
  api admin PUT "/teams/$id/repos/workspace/caddy" > /dev/null
  sur sc-stockage "sudo sed -i 's#^FORK=\$#FORK=$F/workspace/caddy.git#' /etc/synchro/caddy.env && grep ^FORK= /etc/synchro/caddy.env"
  run_synchro "second run (avec fork)"
  egal "workspace/caddy : tag v2.11.9" "$(ref workspace/caddy refs/tags/v2.11.9)" "$TAG_OBJET"
}
etape_controler() {
  local d c l
  for d in mirror/caddy workspace/caddy; do
    egal "$d : objet du tag, lecture anonyme" "$(ref "$d" refs/tags/v2.11.9)" "$TAG_OBJET"
    egal "$d : commit du tag" "$(ref "$d" 'refs/tags/v2.11.9^{}')" "$COMMIT"
    # arbre lu dans les objets reçus : l'API de Forgejo 15.0.11 rend l'identifiant du commit dans commit.tree.sha (passage 1)
    l=$T/lecture-${d%/*}-${PASSAGE:-1}.git
    [ ! -e "$l" ] || echec "dossier déjà présent : $l"
    anonyme init -q --bare "$l"; anonyme -C "$l" fetch -q --depth 1 "$F/$d.git" refs/tags/v2.11.9:refs/tags/v2.11.9
    egal "$d : arbre du commit, objets lus" "$(git -C "$l" rev-parse "$COMMIT^{tree}")" "$ARBRE"
    egal "$d : webhooks" "$(api admin GET "/repos/$d/hooks" | jq length)" 0
    for c in poc-sync:true poc-dev:false poc-amont:false; do
      egal "$d : écriture de ${c%:*}" "$(api "${c%:*}" GET "/repos/$d" | jq -r .permissions.push)" "${c#*:}"
    done
  done
  egal "workspace/caddy : fork de" "$(api admin GET /repos/workspace/caddy | jq -r .parent.full_name)" mirror/caddy
  egal "workspace/sample-app : main inchangée" "$(ref workspace/sample-app refs/heads/main)" "$TETE_SAMPLE"
  egal "minuteur de caddy" "$(sur sc-stockage "systemctl is-enabled synchro@caddy.timer 2> /dev/null || true")" disabled
  ev_requete '{source="journal"} |= "synchro@caddy"' "$(date -d '-6 hours' +%s)" "$(date +%s)" 500
  [ "$ev_etat" = ok ] && [ "$ev_n" -gt 0 ] && echo "OK   journaux de la synchro lisibles à travers Grafana : $ev_n lignes" || echec "journaux de la synchro à travers Grafana : $ev_etat, $ev_n ligne(s) $ev_err"
}
etape_eteindre() {
  local d0=$SECONDS
  [ -e "$M/vm" ] || echec "21/b2-vm/vm absent : sc-stockage pas démarrée par ce script"
  actif dom sc-stockage && { v shutdown sc-stockage --mode acpi > /dev/null; echo "arrêt demandé à $(date -u +%FT%TZ)"; }
  while actif dom sc-stockage; do [ $((SECONDS - d0)) -lt 300 ] || echec "sc-stockage encore allumée après 300 s, rien forcé"; sleep 2; done
  echo "OK   sc-stockage éteinte : $((SECONDS - d0)) s, sans destroy"
  if [ -e "$M/reseau" ] && ! actif dom sc-confiance && ! actif dom sc-build; then v net-destroy supply-chain-poc > /dev/null; echo "réseau supply-chain-poc arrêté (définition gardée)"; fi
  mv "$M" "$M-$(date -u +%Y%m%dT%H%M%SZ)"
}
{ echo "# caddy-forgejo.sh $etape, $(date -u +%FT%TZ), dépôt $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), accord : $ACCORD"
  "etape_$etape"; echo "# fin $(date -u +%FT%TZ)"; } 2>&1 | sed -u "s#$HOME#~#g" | tee "$LOG"
