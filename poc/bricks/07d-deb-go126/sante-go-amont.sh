#!/usr/bin/env bash
# Brique 07d : relevé avant décision (réponse du propriétaire « Relevé et chiffrage de Go amont d'abord, décision ensuite »,
# transmise par une session forkée). Santé de Go amont selon les critères du doc 04 (§1), source de la reproductibilité lue,
# et signataires de golang-1.24 de trixie pour comparer à backports. Lectures publiques et anonymes en https seulement, aucun
# binaire téléchargé (l'URL de la signature .asc est sondée par HEAD). Rien d'écrit hors de ~/.cache/supply-chain-poc/07d/go-amont
# et du journal. Prédictions : resultats/sante-go-amont-predictions.md. Un passage.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C
J=$1
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
T=$HOME/.cache/supply-chain-poc/07d/go-amont
mkdir -p "$T"
GH=https://api.github.com/repos/golang/go
DEPUIS=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
V=go1.26.11
ko() { echo "KO   $*"; }
lire() { # URL fichier : 0 si HTTP 200
  local c
  c=$(curl -sS -L --proto =https --proto-redir =https --max-time 60 -H 'User-Agent: releve-sante-poc' -o "$2" -w '%{http_code}' "$1" 2>/dev/null || echo "erreur curl")
  [ "$c" = 200 ] || { ko "$1 : HTTP $c"; return 1; }
}
texte() { sed -e 's/<[^>]*>/ /g' -e 's/&nbsp;/ /g' "$1" | tr -s ' \t' ' '; }
{
echo "# santé de Go amont et signataires de golang-1.24, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
echo "## U1 releases (go.dev/doc/devel/release)"
if lire https://go.dev/doc/devel/release "$T/release.html"; then
  texte "$T/release.html" | grep -oE 'go1\.2[5-7](\.[0-9]+)? \(released [0-9]{4}-[0-9]{2}-[0-9]{2}\)' | head -8 | sed 's/^/  /'
  echo "versions mineures publiées en 2026 : $(texte "$T/release.html" | grep -oE 'go1\.[0-9]+\.[0-9]+ \(released 2026-' | sort -u | wc -l)"
  echo "dont annoncées avec des correctifs de sécurité : $(texte "$T/release.html" | grep -oE 'go1\.[0-9]+\.[0-9]+ \(released 2026-[0-9-]+\) includes (security )?fixes to [^.]*' | grep -c 'security')"
fi
echo "## U2-U3 commits de golang/go depuis $DEPUIS (API GitHub anonyme, 10 pages au plus)"
: > "$T/commits.tsv"
for p in $(seq 10); do
  lire "$GH/commits?since=$DEPUIS&per_page=100&page=$p" "$T/page.json" || break
  jq -r '.[] | [.commit.author.name, (.commit.author.email | split("@") | last), .commit.author.date[0:10]] | @tsv' "$T/page.json" > "$T/page.tsv" || { ko "jq commits"; break; }
  cat "$T/page.tsv" >> "$T/commits.tsv"
  [ "$(wc -l < "$T/page.tsv")" = 100 ] || break
done
n=$(wc -l < "$T/commits.tsv")
if [ "$n" -ge 1000 ]; then echo "commits : au moins $n (plafond)"; else echo "commits : $n"; fi
echo "auteurs distincts : $(cut -f1 "$T/commits.tsv" | sort -u | wc -l)"
echo "domaines des adresses (commits) :"
cut -f2 "$T/commits.tsv" | sort | uniq -c | sort -rn | head -8 | sed 's/^/  /'
echo "## U4 processus de sécurité"
echo "SECURITY.md de golang/go : HTTP $(curl -sS -o /dev/null -w '%{http_code}' --max-time 60 -H 'User-Agent: releve-sante-poc' "$GH/contents/SECURITY.md")"
if lire https://go.dev/doc/security/policy "$T/policy.html"; then
  echo "page de politique de sécurité : présente ; mentions « PRIVATE » : $(texte "$T/policy.html" | grep -o 'PRIVATE' | wc -l), « PUBLIC » : $(texte "$T/policy.html" | grep -o 'PUBLIC' | wc -l)"
fi
echo "## U5 signature et empreinte des archives"
if lire "https://go.dev/dl/?mode=json&include=all" "$T/dl.json"; then
  jq -r --arg v "$V" '.[] | select(.version == $v) | .files[] | select(.filename == ($v + ".linux-amd64.tar.gz")) | "\(.filename) : sha256 \(.sha256[0:16])…, \(.size) octets"' "$T/dl.json"
fi
echo "signature .asc de $V.linux-amd64.tar.gz (HEAD) : HTTP $(curl -sS -I -L -o /dev/null -w '%{http_code}' --max-time 60 "https://dl.google.com/go/$V.linux-amd64.tar.gz.asc")"
echo "## U6 reproductibilité : source lue"
if lire https://go.dev/blog/rebuild "$T/rebuild.html"; then
  echo "titre : $(sed -n 's:.*<title>\(.*\)</title>.*:\1:p' "$T/rebuild.html" | head -1)"
  echo "phrases avec « reproducible » : $(texte "$T/rebuild.html" | tr '.' '\n' | grep -ci 'reproducib')"
  echo "mentions de gorebuild : $(texte "$T/rebuild.html" | grep -o 'gorebuild' | wc -l) ; de checksum database : $(texte "$T/rebuild.html" | grep -oi 'checksum database' | wc -l)"
fi
echo "rapport gorebuild (go.dev/rebuild) : HTTP $(curl -sS -L -o "$T/rapport.html" -w '%{http_code}' --max-time 60 https://go.dev/rebuild)"
[ -s "$T/rapport.html" ] && echo "  $V nommée dans le rapport : $(grep -c "$V" "$T/rapport.html") ligne(s)"
echo "## U7 OpenSSF Scorecard (API publique)"
if lire https://api.securityscorecards.dev/projects/github.com/golang/go "$T/scorecard.json"; then
  jq -r '"score \(.score), date \(.date[0:10])"' "$T/scorecard.json"
  jq -r '.checks[] | select(.name | IN("Maintained","Signed-Releases","Code-Review","Vulnerabilities","Security-Policy")) | "  \(.name) : \(.score)"' "$T/scorecard.json"
fi
echo "## C1 golang-1.24 de Debian : versions, signataires sur 12 mois, sécurité"
if lire https://sources.debian.org/api/src/golang-1.24/ "$T/v124.json"; then
  jq -r '.versions[] | "  \(.version) : \(.suites | join(", "))"' "$T/v124.json" | head -8
  w=$(jq -r '.versions[0].version' "$T/v124.json")
  echo "changelog lu : $w"
  if lire "https://sources.debian.org/data/main/g/golang-1.24/$w/debian/changelog" "$T/changelog124"; then
    python3 -I - "$T/changelog124" <<'PY' || ko "analyse du changelog de golang-1.24"
import re, sys
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
now = datetime.now(timezone.utc); e = []; v = None
for l in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.match(r"^golang-1\.24 \(([^)]+)\) ([^;]+);", l)
    if m: v = (m.group(1), m.group(2).strip()); continue
    m = re.match(r"^ -- (.+?) <([^>]+)>  (.+)$", l.rstrip("\n"))
    if m and v:
        e.append((v[0], v[1], m.group(2), parsedate_to_datetime(m.group(3)))); v = None
for j in (183, 365):
    s = [x for x in e if x[3] >= now - timedelta(days=j)]
    print(f"sur {j} jours : {len(s)} entrées, {len({x[2] for x in s})} signataire(s) distinct(s)")
t = [x for x in e if "trixie" in x[1] or "deb13" in x[0]]
print(f"entrées visant trixie (suite ou version deb13) : {len(t)} ; plus récente : {max((x[3] for x in t), default=None)}")
print(f"entrée la plus récente : {e[0][0]} ({e[0][1]}) du {e[0][3].date()}" if e else "aucune entrée")
PY
  fi
fi
if lire https://security-tracker.debian.org/tracker/source-package/golang-1.24 "$T/tracker124.html"; then
  echo "security-tracker golang-1.24 : CVE $(grep -oE 'CVE-[0-9]{4}-[0-9]+' "$T/tracker124.html" | sort -u | wc -l) ; mentions « no-dsa » ou « no DSA » : $(grep -oiE 'no[- ]dsa' "$T/tracker124.html" | wc -l) ; « postponed » : $(grep -oi 'postponed' "$T/tracker124.html" | wc -l)"
fi
} > "$J.tmp" 2>&1
sed -i "s#$HOME#~#g" "$J.tmp"
k=$(grep -c '^KO' "$J.tmp")
echo "## bilan : $k KO" >> "$J.tmp"
mv "$J.tmp" "$J"
cat "$J"
[ "$k" = 0 ]
