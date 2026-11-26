#!/usr/bin/env bash
# Brique 07d : historique complet des versions du paquet source golang-1.26 (API machine de snapshot.debian.org) et délai
# entre unstable et trixie-backports ; chemin du go 1.26 lu dans le paquet source (sources.debian.org). Lectures publiques et
# anonymes en https (JSON et fichiers texte du paquet source), aucun .deb. Prédictions : resultats/historique-golang-predictions.md.
# Un passage. Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
T=$HOME/.cache/supply-chain-poc/07d/historique
mkdir -p "$T"
V=1.26.11-1~bpo13+1
SN=https://snapshot.debian.org/mr/package/golang-1.26
SRC=https://sources.debian.org
ko() { echo "KO   $*"; }
lire() {
  local c
  c=$(curl -sS -L --proto =https --proto-redir =https --max-time 60 -o "$2" -w '%{http_code}' "$1" 2>/dev/null || echo "erreur curl")
  [ "$c" = 200 ] || { ko "$1 : HTTP $c"; return 1; }
}
{
echo "# historique de golang-1.26, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "## versions connues de snapshot.debian.org, première apparition du .dsc"
if lire "$SN/" "$T/versions.json"; then
  : > "$T/dates.tsv"
  for v in $(jq -r '.result[].version' "$T/versions.json"); do
    e=$(jq -rn --arg v "$v" '$v|@uri')
    if lire "$SN/$e/srcfiles?fileinfo=1" "$T/f.json"; then
      d=$(jq -r '[.fileinfo[][] | select(.name | endswith(".dsc")) | .first_seen] | min // "-"' "$T/f.json")
      printf '%s\t%s\n' "$v" "$d" >> "$T/dates.tsv"
    fi
  done
  sort -t$'\t' -k2 "$T/dates.tsv" | awk -F'\t' '{print "  " $2 "  " $1}'
  echo "versions : $(wc -l < "$T/dates.tsv") ; dont backports (~bpo) : $(grep -c '~bpo' "$T/dates.tsv")"
  echo "## délai unstable -> backports (version Go égale)"
  python3 -I - "$T/dates.tsv" <<'PY' || ko "analyse des dates"
import sys, re
from datetime import datetime
d = {}
for l in open(sys.argv[1]):
    v, t = l.rstrip("\n").split("\t")
    d[v] = datetime.strptime(t, "%Y%m%dT%H%M%SZ") if t != "-" else None
go = sorted({re.match(r"(1\.26\.\d+|1\.26(?:~rc\d+)?)", v).group(1) for v in d if re.match(r"1\.26", v)},
            key=lambda s: [int(x) if x.isdigit() else -1 for x in re.split(r"[.~rc]+", s)])
for g in go:
    u = [d[v] for v in d if v.startswith(g + "-") and "~bpo" not in v and d[v]]
    b = [d[v] for v in d if v.startswith(g + "-") and "~bpo" in v and d[v]]
    if not u: print(f"  {g} : pas d'envoi hors backports daté"); continue
    if b: print(f"  {g} : unstable {min(u):%Y-%m-%d}, backports {min(b):%Y-%m-%d}, {(min(b) - min(u)).days} j")
    else: print(f"  {g} : unstable {min(u):%Y-%m-%d}, jamais dans backports")
PY
fi
echo "## chemin du go 1.26 dans le paquet source $V"
if lire "$SRC/api/src/golang-1.26/$V/debian/" "$T/debian.json"; then
  jq -r '[.content[].name] | join(" ")' "$T/debian.json"
  for f in $(jq -r '.content[].name | select(test("^golang-1\\.26-go\\.(links|install)$"))' "$T/debian.json"); do
    lire "$SRC/data/main/g/golang-1.26/$V/debian/$f" "$T/$f" && { echo "--- $f (lignes avec bin/go)"; grep -n 'bin/go' "$T/$f" | head -5; }
  done
fi
} > "$J.tmp" 2>&1
sed -i "s#$HOME#~#g" "$J.tmp"
k=$(grep -c '^KO' "$J.tmp")
echo "## bilan : $k KO" >> "$J.tmp"
mv "$J.tmp" "$J"
cat "$J"
[ "$k" = 0 ]
