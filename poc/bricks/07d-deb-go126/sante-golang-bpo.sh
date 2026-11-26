#!/usr/bin/env bash
# Brique 07d : santé de golang-1.26 dans trixie-backports selon les critères du doc 04 (§1), sans rien installer. Méthode de
# sante-lintian.sh (06) : lectures publiques et anonymes en https seulement, rien d'écrit hors de
# ~/.cache/supply-chain-poc/07d/sante et du journal. Prédictions : resultats/sante-golang-bpo-predictions.md. Un passage.
#   sources.debian.org : versions de golang-1.26 et suites ; changelog de la version employée : entrées, dates, signataires
#                        (domaine seul) sur 6 et 12 mois ; Maintainer et Uploaders de debian/control (domaines seuls)
#   security-tracker   : page du paquet source golang-1.26 : entrées CVE/TEMP comptées, suites nommées
#   backports          : page d'accueil de backports.debian.org : phrases qui contiennent « security » (comptées, citées
#                        tronquées à 160 caractères)
# Toute lecture en échec écrit une ligne KO ; code 1 dès qu'une ligne KO sort.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
T=$HOME/.cache/supply-chain-poc/07d/sante
mkdir -p "$T"
SRC=https://sources.debian.org
V=1.26.11-1~bpo13+1
ko() { echo "KO   $*"; }
lire() { # URL fichier : 0 si HTTP 200
  local c
  c=$(curl -sS -L --proto =https --proto-redir =https --max-time 60 -o "$2" -w '%{http_code}' "$1" 2>/dev/null || echo "erreur curl")
  [ "$c" = 200 ] || { ko "$1 : HTTP $c"; return 1; }
}
{
echo "# santé de golang-1.26 (trixie-backports), $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "## sources.debian.org : versions et suites"
if lire "$SRC/api/src/golang-1.26/" "$T/versions.json"; then
  jq -r '.versions[] | "  \(.version) : \(.suites | join(", "))"' "$T/versions.json" | head -15 || ko "jq versions"
  echo "version employée $V : $(jq -r --arg v "$V" '[.versions[] | select(.version == $v) | .suites[]] | join(", ") | if . == "" then "absente" else . end' "$T/versions.json")"
fi
echo "## debian/changelog de $V"
if lire "$SRC/data/main/g/golang-1.26/$V/debian/changelog" "$T/changelog"; then
  python3 -I - "$T/changelog" <<'PY' || ko "analyse du changelog"
import re, sys
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
now = datetime.now(timezone.utc)
e, v = [], None
for l in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.match(r"^golang-1\.26 \(([^)]+)\) ([^;]+);", l)
    if m:
        v = (m.group(1), m.group(2).strip()); continue
    m = re.match(r"^ -- (.+?) <[^@>]+@([^>]+)>  (.+)$", l.rstrip("\n"))
    if m and v:
        try: d = parsedate_to_datetime(m.group(3))
        except Exception: d = None
        e.append((v[0], v[1], m.group(2), d)); v = None
print(f"entrées : {len(e)}")
for ver, dist, dom, d in e[:12]:
    print(f"  {ver} ({dist}) : {d.date() if d else 'date illisible'}, signataire @{dom}")
for jours in (183, 365):
    s = [x for x in e if x[3] and x[3] >= now - timedelta(days=jours)]
    print(f"sur {jours} jours : {len(s)} entrées, {len({x[2] for x in s})} domaine(s) de signataires : {sorted({x[2] for x in s})}")
bpo = [x for x in e if "bpo" in x[0]]
print(f"entrées de backports : {len(bpo)} ; plus ancienne {min(x[3] for x in bpo if x[3]).date() if bpo else '-'}")
PY
fi
echo "## debian/control de $V"
if lire "$SRC/data/main/g/golang-1.26/$V/debian/control" "$T/control"; then
  awk '/^Maintainer:/ || /^Uploaders:/ {p = 1} p && /^[A-Z][a-zA-Z-]*:/ && !/^(Maintainer|Uploaders):/ {p = 0} p' "$T/control" \
    | grep -o '<[^>]*@[^>]*>' | sed -E 's/<[^@]*@([^>]*)>/@\1/' | sort | uniq -c | sed 's/^/  /'
  echo "Maintainer (domaine) : $(sed -n 's/^Maintainer:.*@\([^>]*\)>.*/@\1/p' "$T/control")"
fi
echo "## security-tracker.debian.org : golang-1.26"
if lire "https://security-tracker.debian.org/tracker/source-package/golang-1.26" "$T/tracker.html"; then
  echo "entrées CVE : $(grep -oE 'CVE-[0-9]{4}-[0-9]+' "$T/tracker.html" | sort -u | wc -l) ; TEMP : $(grep -oE 'TEMP-[0-9]+-[0-9a-f]+' "$T/tracker.html" | sort -u | wc -l)"
  echo "suites nommées : $(grep -oE '(bookworm|trixie|forky|sid)(-backports|-security)?' "$T/tracker.html" | sort | uniq -c | awk '{printf "%s %s ; ", $2, $1}')"
fi
echo "## backports.debian.org : phrases sur la sécurité"
if lire "https://backports.debian.org/" "$T/backports.html"; then
  sed -e 's/<[^>]*>//g' "$T/backports.html" | tr -s ' \t' ' ' | tr '.' '\n' | grep -i 'security' | cut -c1-160 | sed 's/^ */  /'
  echo "phrases : $(sed -e 's/<[^>]*>//g' "$T/backports.html" | tr '.' '\n' | grep -ci 'security')"
fi
echo "## bilan : $(grep -c '^KO' "$J.tmp" 2>/dev/null || echo 0) KO"
} > "$J.tmp" 2>&1
sed -i "s#$HOME#~#g" "$J.tmp"
k=$(grep -c '^KO' "$J.tmp")
sed -i "s/^## bilan : .*/## bilan : $k KO/" "$J.tmp"
mv "$J.tmp" "$J"
cat "$J"
[ "$k" = 0 ]
