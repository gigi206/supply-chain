#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon T. Prédictions : resultats/u24-t-predictions.md (40379f33, retouché en 6125a766).
# Étape sonde (envoi 0) : deux GET en HTTP vers snapshot.ubuntu.com depuis l'hôte, prédictions H1 et H2. Accord : « Sonder HTTP
# (Reco.) », question 2026-12-14T16:16:04Z, réponse 2026-12-14T16:18:58Z (journal de la session) ; reprises NON comprises.
# curl -q, -4, --noproxy '*', --proto '=http', sans -L, entrée /dev/null, délai 120 s ; arrêt au premier écart (code, somme,
# taille, redirection ou code de sortie de curl) : aucune requête de plus. Retouché après relecture sur cd2f4976.
# Sommes attendues lues dans les fichiers (journal local de BE1, listes de L1), jamais recopiées. Corps gardés dans un sous-dossier
# neuf de ~/.cache/supply-chain-poc/16/u24-t (données de tiers, hors de git) ; seuls codes, tailles et sommes vont au journal.
# Ni kubectl, ni ssh, ni VM, ni Zot, ni sudo, ni signature. Les étapes sec et banc s'ajouteront après l'accord de l'envoi 1.
# Usage (racine du dépôt) : ACCORD="Sonder HTTP (Reco.)" bash poc/bricks/16-matrice-complete/u24-t.sh sonde
set -uo pipefail
export LC_ALL=C
umask 022
R=poc/bricks/16-matrice-complete
C16=$HOME/.cache/supply-chain-poc/16
W=$C16/u24-t
BASE=http://snapshot.ubuntu.com/ubuntu/20261210T000000Z
HOTE=snapshot.ubuntu.com
DEB=pool/main/g/gcc-defaults/gcc-x86-64-linux-gnu_13.2.0-7ubuntu1_amd64.deb
ETAPE=${1:-}
N=0; KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
h256() { sha256sum < "$1" | cut -c1-64; }

sonde() {
  local J=$R/resultats/u24-t-sonde.log S ir_h deb_l deb_h deb_z
  [ "${ACCORD:-}" = "Sonder HTTP (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent de la réponse du propriétaire"; exit 1; }
  test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
  ir_h=$(sed -nE 's/^OK   E1 noble : InRelease du miroir égal au relevé : ([0-9a-f]{64})$/\1/p' "$R/resultats/u24-be1-local.log")
  [ ${#ir_h} = 64 ] || { echo "sha256 de l'InRelease de noble introuvable dans u24-be1-local.log"; exit 1; }
  deb_l=$(awk -v p="$DEB" '$6 == p {print $4, $5}' "$R/ubuntu2404/racine-noble.txt" "$R/ubuntu2404/chroot-noble.txt" "$R/ubuntu2404/amorce-noble.txt" | sort -u)
  [ "$(printf '%s\n' "$deb_l" | grep -c .)" = 1 ] || { echo "ligne du .deb introuvable ou ambiguë dans les listes"; exit 1; }
  deb_h=${deb_l% *}; deb_z=${deb_l#* }
  mkdir -p "$W"
  S=$(mktemp -d -p "$W" sonde.XXXXXX)
  exec > >(tee "$J") 2>&1
  echo "# u24-t.sh sonde, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(h256 "$0" | cut -c1-16)"
  echo "dossier : ${S##*/} ; base $BASE ; InRelease attendu $ir_h ; .deb attendu $deb_h, $deb_z octets"
  # requete n° chemin fichier sha256 taille(ou vide) : code, redirection, taille, somme, code de sortie de curl ;
  # retour 1 au moindre écart de cette requête
  requete() {
    local c r z k=$KO rc=0
    # redirect_url en dernier : vide s'il n'y a pas de redirection
    curl -q -sS -4 --noproxy '*' --proto '=http' --max-time 120 -H 'User-Agent: releve-sante-poc' -o "$S/$3" \
      -w '%{http_code} %{size_download} %{redirect_url}\n' "$BASE/$2" < /dev/null > "$S/$3.w" 2>> "$S/curl-err.txt" || rc=$?
    read -r c z r < "$S/$3.w" || true
    [ -n "${c:-}" ] || c=000; [ -n "${z:-}" ] || z=0; [ -n "${r:-}" ] || r=-
    echo "  $BASE/$2 : code $c, redirection $r, $z octets reçus, code de sortie de curl $rc"
    attendu "$1 code" "$c" 200
    attendu "$1 code de sortie de curl" "$rc" 0
    [ "$c" = 200 ] || { echo "  corps gardé dans le cache (${S##*/}/$3), non lu ici"; return 1; }
    attendu "$1 sans redirection" "$r" -
    attendu "$1 sha256" "$(h256 "$S/$3")" "$4"
    [ -z "$5" ] || attendu "$1 taille" "$(stat -c %s "$S/$3")" "$5"
    [ "$KO" = "$k" ]
  }
  echo "## H1 InRelease de noble"
  if requete H1 dists/noble/InRelease InRelease "$ir_h" ""; then
    echo "## H2 .deb sous pool/"
    requete H2 "$DEB" "${DEB##*/}" "$deb_h" "$deb_z" || true
  else
    echo "ARRÊT : H2 non lancée (écart sur H1)"
  fi
  echo "  erreurs de curl : $(if [ -s "$S/curl-err.txt" ]; then grep -c . "$S/curl-err.txt"; else echo 0; fi) ligne(s)"
  echo "  hôte visé : $HOTE seul, par construction (sans -L : aucune redirection n'est suivie)"
  echo "## bilan : $N cas, $KO écart(s) ; fin $(date -u +%FT%TZ)"
  echo "# fin $(date -u +%FT%TZ), code $([ "$KO" = 0 ] && echo 0 || echo 1)"
  [ "$KO" = 0 ]
}

case $ETAPE in
  sonde) sonde ;;
  *) echo "usage : ACCORD=… bash $R/u24-t.sh sonde"; exit 2 ;;
esac
