#!/usr/bin/env bash
# Brique 16, J4 : recherche de l'amont de l'image CentOS Stream 10 (prédictions : resultats/j4-predictions.md, e598a88b).
# Accord du propriétaire : « Complète, 2 hôtes (Reco.) », réponse reçue à 2026-12-05T12:32:53Z, deux hôtes nommés :
#   composes.stream.centos.org, api.github.com (par gh, sans GITHUB_TOKEN : identifiants enregistrés de gh, les requêtes
#   partent sous le compte GitHub du propriétaire).
# Bornes : G1 30 requêtes au plus (HEAD compris), 5 Mo par fichier, 20 Mo en tout, listes et métadonnées JSON seulement,
#   aucun artefact ; G2 10 requêtes au plus. Ni VM, ni pod, ni Zot, ni signature, ni installation, ni verdict.
# curl : HTTPS seul, sans -L, aucune redirection suivie (une 3xx est journalisée avec l'hôte nommé, non jointe).
# Relu par le conseiller après 7fcf520b et avant le passage : compteur de G2, ordre de la recherche, fichier par dépôt,
#   chaîne exacte comptée, code de sortie de curl, ordre des fichiers JSON, valeurs de type et de format, journal protégé.
# Digests de l'image lus dans les fichiers gardés par J1 et J3, jamais recopiés.
# Journal public : comptes, dates et dépôts d'organisation seulement ; aucun compte personnel, nom ni adresse.
set -uo pipefail
export LC_ALL=C
umask 077
here=$(cd "$(dirname "$0")" && pwd)
C=$HOME/.cache/supply-chain-poc/16
W=$C/j4
L=$here/resultats/j4-releve.log
mkdir -p "$W" && chmod 700 "$W"
[ ! -e "$L" ] || { echo "journal de premier passage présent : $L ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
ACCORDES="composes.stream.centos.org api.github.com"
PROD=https://composes.stream.centos.org/stream-10/production/   # j1-sources.log, ligne 35
MAX_REQ_G1=30; MAX_FICHIER=5242880; MAX_TOTAL=20971520; MAX_REQ_G2=10
NREQ=0; TOTAL=0; NGH=0
GH=$(command -v gh)
masque() { sed -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e "s#$HOME#~#g"; }
: > "$W/hotes.txt"; : > "$W/curl-err.txt"; : > "$W/gh-verbeux.txt"
gh() { NGH=$((NGH + 1)); GH_DEBUG=1 env -u GITHUB_TOKEN "$GH" "$@" 2>>"$W/gh-verbeux.txt"; }

# Digests de l'image, lus dans les fichiers gardés
LOG1=$here/resultats/j1-images.log
BLK=$(sed -n '/^### quay.io\/centos\/centos:stream10/,/^cosign tree/p' "$LOG1")
D_INDEX=$(printf '%s\n' "$BLK" | sed -n 's/^digest : sha256:\([0-9a-f]\{64\}\)$/\1/p')
D_MAN=$(printf '%s\n' "$BLK" | sed -n 's/^amd64 : sha256:\([0-9a-f]\{64\}\)$/\1/p')
D_BASE=$(printf '%s\n' "$BLK" | sed -n 's/.*base\.digest = sha256:\([0-9a-f]\{64\}\)$/\1/p')
D_CFG=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["config"]["digest"].split(":")[1])' "$C/j1/amd64.json")
D_COUCHE=$(python3 -I -c 'import json,sys; print(" ".join(l["digest"].split(":")[1] for l in json.load(open(sys.argv[1]))["layers"]))' "$C/j1/amd64.json")
D_DIFF=$(python3 -I -c 'import json,sys; print(" ".join(d.split(":")[1] for d in json.load(open(sys.argv[1]))["rootfs"]["diff_ids"]))' "$C/j3/centos-config.json")
ETIQ=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["config"]["Labels"]["org.label-schema.name"])' "$C/j3/centos-config.json")
DIGESTS="index:$D_INDEX manifeste:$D_MAN base:$D_BASE config:$D_CFG"
for d in $D_COUCHE; do DIGESTS="$DIGESTS couche:$d"; done
for d in $D_DIFF; do DIGESTS="$DIGESTS diff_id:$d"; done

cherche_digests() { # $1 = fichier : compte de chaque digest de l'image, tel quel
  local x n
  for x in $DIGESTS; do n=$(grep -c "${x#*:}" "$1" 2>/dev/null); echo "    ${x%%:*} ${x#*:}: ${n:-0}" | sed -E 's/([0-9a-f]{12})[0-9a-f]{52}/\1…/'; done
}

lire() { # $1 = URL HTTPS, $2 = fichier ; HEAD puis GET, bornes vérifiées ; rc 1 si refusé
  local u=$1 o=$2 h c l t x
  [ $((NREQ + 2)) -le $MAX_REQ_G1 ] || { echo "  BORNE requêtes atteinte ($NREQ) : $u non lu"; return 1; }
  h=${u#https://}; h=${h%%/*}; echo "$h" >> "$W/hotes.txt"
  NREQ=$((NREQ + 1))
  read -r c x t < <(curl -sS --proto '=https' --max-time 30 -I -o /dev/null -w '%{http_code} %{exitcode} %header{content-length}\n' "$u" 2>>"$W/curl-err.txt")
  [ "${x:-1}" = 0 ] || { echo "  HEAD échec de curl (code ${x:-?}, HTTP ${c:-?}) : ${u#https://$h}"; return 1; }
  case "$c" in 2??) ;; *) echo "  HEAD $c : ${u#https://$h}"; return 1 ;; esac
  if [ -n "$t" ] && [ "$t" != "-" ]; then
    [ "$t" -le $MAX_FICHIER ] || { echo "  BORNE fichier : ${u#https://$h} annonce $t octets, non lu"; return 1; }
    [ $((TOTAL + t)) -le $MAX_TOTAL ] || { echo "  BORNE totale : ${u#https://$h} non lu"; return 1; }
  fi
  NREQ=$((NREQ + 1))
  read -r c x l < <(curl -sS --proto '=https' --max-time 60 --max-filesize $MAX_FICHIER -o "$o" -w '%{http_code} %{exitcode} %{redirect_url}\n' "$u" 2>>"$W/curl-err.txt")
  if [ "${x:-1}" != 0 ]; then
    echo "  GET échec de curl (code ${x:-?}, HTTP ${c:-?}) : ${u#https://$h} ; fichier écarté"
    [ -e "$o" ] && TOTAL=$((TOTAL + $(stat -c %s "$o"))) && mv "$o" "$o.tronque"
    return 1
  fi
  case "$c" in
    2??) t=$(stat -c %s "$o"); TOTAL=$((TOTAL + t)); echo "  GET 200 ${u#https://$h} : $t octets" ;;
    3??) echo "  GET $c ${u#https://$h} : redirection vers l'hôte $(printf '%s' "$l" | sed -E 's#^https?://([^/]*).*#\1#'), non suivie"; return 1 ;;
    *) echo "  GET $c ${u#https://$h}"; return 1 ;;
  esac
}

liens() { # $1 = page HTML : liens relatifs de la liste (motif essayé hors réseau sur la page gardée par J1 : 15 composes)
  grep -oE 'href="[^"?#/][^"]*"' "$1" | sed -E 's/^href="//; s/"$//' | grep -v '^https\?:' | sort -u
}
vide() { # $1 = page HTML, $2 = nom : message distinct si une page 200 ne donne aucun lien relatif
  [ -n "$(liens "$1")" ] || echo "  page $2 reçue ($(stat -c %s "$1") octets) mais aucun lien relatif reconnu : analyse, pas mesure"
}

g1() {
  echo "## G1 : composes.stream.centos.org"
  echo "  digests de l'image lus dans les fichiers gardés : $(echo $DIGESTS | wc -w)"
  lire "$PROD" "$W/production.html" || return
  vide "$W/production.html" production
  liens "$W/production.html" | grep -E '^CentOS-Stream-10-[0-9]{8}\.[0-9]+/$' > "$W/composes.txt"
  echo "  composes listés : $(wc -l < "$W/composes.txt") ; premier : $(head -1 "$W/composes.txt") ; dernier : $(tail -1 "$W/composes.txt")"
  grep -E '^CentOS-Stream-10-202611(29|30)\.|^CentOS-Stream-10-20261201\.' "$W/composes.txt" > "$W/voisins.txt"
  echo "  voisins de l'entrée d'osbuild (29/11 au 01/12) : $(tr '\n' ' ' < "$W/voisins.txt")"
  # priorité : 30/11, puis 01/12, puis 29/11 ; 3 au plus
  { grep '20261130\.' "$W/voisins.txt"; grep '20261201\.' "$W/voisins.txt"; grep '20261129\.' "$W/voisins.txt"; } | head -3 > "$W/choisis.txt"
  local cp n f m
  n=0
  while read -r cp; do
    n=$((n + 1)); echo "### compose $cp"
    lire "$PROD$cp" "$W/c$n-racine.html" || continue
    vide "$W/c$n-racine.html" racine; echo "  liste : $(liens "$W/c$n-racine.html" | tr '\n' ' ')"
    liens "$W/c$n-racine.html" | grep -qx 'compose/' || { echo "  aucune entrée compose/ : descente arrêtée"; continue; }
    lire "$PROD${cp}compose/" "$W/c$n-compose.html" || continue
    vide "$W/c$n-compose.html" compose/; echo "  liste compose/ : $(liens "$W/c$n-compose.html" | tr '\n' ' ')"
    liens "$W/c$n-compose.html" | grep -qx 'metadata/' || { echo "  aucune entrée metadata/ : descente arrêtée"; continue; }
    lire "$PROD${cp}compose/metadata/" "$W/c$n-metadata.html" || continue
    vide "$W/c$n-metadata.html" metadata/; echo "  liste metadata/ : $(liens "$W/c$n-metadata.html" | tr '\n' ' ')"
    { liens "$W/c$n-metadata.html" | grep -E '\.json$' | grep image; liens "$W/c$n-metadata.html" | grep -x 'composeinfo\.json'; } > "$W/c$n-json.txt"   # fichiers d'images d'abord
    while read -r f; do
      m=$W/c$n-$f
      lire "$PROD${cp}compose/metadata/$f" "$m" || continue
      echo "  $f : digests de l'image trouvés tels quels :"
      cherche_digests "$m"
      python3 -I - "$m" <<'PY'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    print("    JSON illisible : %s" % type(e).__name__); sys.exit(0)
vus = []
def marche(x):
    if isinstance(x, dict):
        txt = " ".join(str(x.get(k, "")) for k in ("type", "format", "path", "subvariant")).lower()
        if any(m in txt for m in ("docker", "container", "oci")) and "x86_64" in str(x.get("path", "")) + str(x.get("arch", "")):
            vus.append(x)
        for v in x.values(): marche(v)
    elif isinstance(x, list):
        for v in x: marche(v)
tf = set()
def tous(x):
    if isinstance(x, dict):
        if "type" in x or "format" in x: tf.add("%s/%s" % (x.get("type"), x.get("format")))
        for v in x.values(): tous(v)
    elif isinstance(x, list):
        for v in x: tous(v)
tous(d)
print("    valeurs distinctes de type/format : %s" % (" ".join(sorted(tf))[:600] or "aucune"))
marche(d)
print("    entrées d'image de conteneur x86_64 : %d" % len(vus))
for x in vus[:6]:
    cs = x.get("checksums") or {}
    print("      type %s ; format %s ; chemin %s ; taille %s ; sha256 %s" % (x.get("type"), x.get("format"), x.get("path"), x.get("size"), (cs.get("sha256") or "-")[:12]))
PY
    done < "$W/c$n-json.txt"
  done < "$W/choisis.txt"
  echo "  requêtes G1 : $NREQ (borne $MAX_REQ_G1) ; octets lus : $TOTAL (borne $MAX_TOTAL)"
}

g2() {
  echo "## G2 : api.github.com (gh, compte du propriétaire)"
  echo "  chaîne cherchée : l'étiquette name de la config, « $ETIQ »"
  if ! gh api -X GET search/code -f q="\"$ETIQ\"" -f per_page=100 > "$W/recherche.json"; then
    echo "  recherche refusée : $(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1])).get("message","?"))' "$W/recherche.json" 2>/dev/null || head -c 200 "$W/recherche.json")"
    return
  fi
  python3 -I - "$W/recherche.json" > "$W/depots.txt" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
it = d.get("items", [])
org = {}
for i in it:  # ordre de la recherche gardé (rang du premier élément de chaque dépôt)
    r = i["repository"]
    if r["owner"]["type"] == "Organization" and r["full_name"] not in org:
        org[r["full_name"]] = i["path"]
print("#total %s ; éléments reçus %d ; dépôts d'organisation %d ; éléments sous des comptes personnels %d" % (
    d.get("total_count"), len(it), len(org), sum(1 for i in it if i["repository"]["owner"]["type"] != "Organization")))
for k in org:
    print(k + "\t" + org[k])
PY
  sed -n 's/^#/  /p' "$W/depots.txt"
  echo "  dépôts d'organisation, par rang (20 au plus) :"
  grep -v '^#' "$W/depots.txt" | head -20 | awk -F'\t' '{printf "    %d. %s (%s)\n", NR, $1, $2}'
  local dep chemin k=0
  while IFS=$'\t' read -r dep chemin; do
    [ $((NGH + 2)) -le $MAX_REQ_G2 ] || { echo "  BORNE G2 atteinte : $dep non lu"; break; }
    echo "### $dep ($chemin)"
    gh api "repos/$dep" --jq '"  archivé \(.archived) ; dernier push \(.pushed_at) ; licence \(.license.spdx_id // "-") ; branche \(.default_branch)"' || echo "  dépôt illisible"
    k=$((k + 1))
    gh api "repos/$dep/contents/$chemin" --jq '.content' > "$W/fichier-$k.b64" || echo "  contenu illisible"
    base64 -d "$W/fichier-$k.b64" > "$W/fichier-$k.txt" 2>/dev/null || true
    echo "  fichier : $(wc -c < "$W/fichier-$k.txt") octets ; chaîne exacte de l'étiquette : $(grep -cF "$ETIQ" "$W/fichier-$k.txt") ligne(s) ; digests de l'image trouvés tels quels :"
    cherche_digests "$W/fichier-$k.txt"
  done < <(grep -v '^#' "$W/depots.txt" | head -4)
  echo "  requêtes G2 : $NGH (borne $MAX_REQ_G2)"
}

{
  echo "# j4-releve.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  g1
  g2
  echo "## hôtes joints, face à la liste accordée"
  grep -oE 'https?://[A-Za-z0-9.-]+' "$W/gh-verbeux.txt" | sed -E 's#https?://##' >> "$W/hotes.txt" || true
  for h in $(sort -u "$W/hotes.txt"); do case " $ACCORDES " in *" $h "*) echo "  OK   $h ($(grep -cx "$h" "$W/hotes.txt"))" ;; *) echo "  ÉCART $h" ;; esac; done
  : > "$W/gh-verbeux.txt"
  echo "  journal verbeux de gh vidé"
  echo "## erreurs de curl : $(wc -l < "$W/curl-err.txt") ligne(s)"
  sed -E 's#https?://([A-Za-z0-9.-]+)[^ ]*#\1#g' "$W/curl-err.txt" | sed 's/^/  /'
  echo "# fin, $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} 2>&1 | masque | sed '/jeton\|token/I c\[ligne masquée : motif jeton|token]' > "$L"
cat "$L"
