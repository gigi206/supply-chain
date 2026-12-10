#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : banc HORS RÉSEAU de u24-node-n1.sh (demandé par le conseiller avant l'étape reseau, qui ne se
# rejoue pas). Un curl factice (bin/curl, python) en tête de PATH sert des fichiers locaux ; il n'appelle jamais le vrai curl
# et rend 404 pour toute URL inconnue. Le fichier de sommes servi est l'InRelease signé en clair de noble-security (cache
# 16/u24), suivi d'une ligne de somme AJOUTÉE HORS de la partie signée : gpgv doit rendre VALIDSIG et le texte vérifié ne
# doit pas contenir cette ligne. La clé servie est celle de J2 (trousseau 16/j2/u24-gnupg), exportée en armure.
#   passage 1 : chemin nominal (une redirection vers le même hôte sur R2), reseau puis lecture
#   passage 2 : R1 rend 503 : arrêt, toutes les requêtes suivantes « non tentées », puis lecture
# La garde ACCORD du script est franchie avec la valeur de l'accord : aucune requête réelle ne peut partir (command -v curl
# contrôlé avant chaque passage). Tout sous ~/.cache/supply-chain-poc/16/u24-node-banc ; journal du banc :
# resultats/u24-node-n1-banc.log. Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/u24-node-n1-banc.sh
set -uo pipefail
export LC_ALL=C
umask 077
R=poc/bricks/16-matrice-complete
B=$HOME/.cache/supply-chain-poc/16/u24-node-banc
JB=$R/resultats/u24-node-n1-banc.log
IR=$HOME/.cache/supply-chain-poc/16/u24/noble-security/InRelease
G=$HOME/.cache/supply-chain-poc/16/j2/u24-gnupg
test ! -e "$B" || { echo "existe déjà : $B"; exit 1; }
test ! -e "$JB" || { echo "existe déjà : $JB"; exit 1; }
test -s "$IR" && test -s "$G/cles.gpg" || { echo "InRelease ou trousseau de J2 absent"; exit 1; }
mkdir -p "$B/bin" "$B/srv" "$B/gpg-export"
cat > "$B/bin/curl" <<'PY'
#!/usr/bin/python3 -I
# curl factice du banc : lit les routes, n'ouvre aucune connexion.
import os, sys
routes = {}
for l in open(os.environ["BANC_ROUTES"], encoding="utf-8"):
    u, c, f, loc = l.rstrip("\n").split("\t")
    routes[u] = (c, f, loc)
a = sys.argv[1:]; o = d = w = None; tete = False; url = None; i = 0
while i < len(a):
    x = a[i]
    if x in ("-o", "-D", "-w", "-H", "--proto", "--max-time"):
        v = a[i + 1]
        if x == "-o": o = v
        elif x == "-D": d = v
        elif x == "-w": w = v
        i += 2; continue
    if x == "-I": tete = True
    elif x.startswith("https://"): url = x
    i += 1
c, f, loc = routes.get(url, ("404", "", ""))
with open(os.environ["BANC_TRACE"], "a") as t: t.write(("HEAD " if tete else "GET ") + str(url) + " -> " + c + "\n")
corps = open(f, "rb").read() if f else b"absent du banc\n"
if d:
    with open(d, "w") as h:
        h.write("HTTP/1.1 %s banc\r\n" % c)
        if loc: h.write("location: %s\r\n" % loc)
        h.write("content-length: %d\r\n" % (30000000 if tete else len(corps)))
        if "api.github.com" in str(url): h.write("x-ratelimit-remaining: 42\r\n")
        h.write("\r\n")
if o and o != "/dev/null" and not tete:
    open(o, "wb").write(corps)
if w:
    sys.stdout.write(w.replace("%{http_code}", c).replace("%{redirect_url}", loc).replace("\\n", "\n"))
PY
chmod 700 "$B/bin/curl"
# clé de J2 en armure, et ses empreintes (signataire et primaire) lues sur une vraie vérification
gpg --homedir "$B/gpg-export" --batch --no-default-keyring --keyring "$G/cles.gpg" --export --armor > "$B/srv/cle.asc" 2>/dev/null
read -r FS FP < <(gpgv --homedir "$B/gpg-export" --keyring "$G/cles.gpg" --status-fd 1 "$IR" 2>/dev/null | awk '$2 == "VALIDSIG" {print $3, $NF; exit}')
python3 -I - "$B/srv" "$IR" "$FS" "$FP" "$(date -u +%F)" <<'PY'
import datetime, json, os, sys
srv, ir, fs, fp, auj = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4], datetime.date.fromisoformat(sys.argv[5])
j = lambda n: str(auj - datetime.timedelta(days=n))
idx = [
  {"version": "v26.3.0", "date": j(20), "lts": "Banc26", "security": True},
  {"version": "v26.2.0", "date": j(60), "lts": "Banc26", "security": False},
  {"version": "v25.9.0", "date": j(90), "lts": False, "security": False},
  {"version": "v24.12.0", "date": j(30), "lts": "Banc24", "security": True},
  {"version": "v22.21.0", "date": j(70), "lts": "Banc22", "security": False},
  {"version": "v20.20.2", "date": j(260), "lts": "Banc20", "security": False},
]
json.dump(idx, open(os.path.join(srv, "index.json"), "w"))
y = lambda n: str(auj + datetime.timedelta(days=n))
sch = {"v20": {"start": j(1300), "lts": j(1100), "maintenance": j(800), "end": j(220)},
       "v22": {"start": j(950), "lts": j(770), "maintenance": j(400), "end": y(140)},
       "v24": {"start": j(590), "lts": j(410), "maintenance": j(50), "end": y(500)},
       "v25": {"start": j(400), "maintenance": j(220), "end": j(190)},
       "v26": {"start": j(230), "lts": j(45), "maintenance": y(320), "end": y(870)}}
json.dump(sch, open(os.path.join(srv, "schedule.json"), "w"))
base = open(ir, "rb").read()
for v in ("v26.3.0", "v24.12.0", "v22.21.0"):
    open(os.path.join(srv, "sums-" + v), "wb").write(base + ("%s  node-%s-linux-x64.tar.xz\n" % ("ab" * 32, v)).encode())
    open(os.path.join(srv, "readme-" + v), "w").write("# banc\n\n* banc : `%s`\n" % fp)
    open(os.path.join(srv, "dossier-" + v), "w").write("".join('<a href="%s">x</a>\n' % n for n in ("SHASUMS256.txt", "SHASUMS256.txt.asc", "SHASUMS256.txt.sig", "node-%s-linux-x64.tar.xz" % v)))
json.dump([{"type": "file", "name": fp + ".asc", "download_url": "https://raw.githubusercontent.com/nodejs/release-keys/main/keys/" + fp + ".asc"},
           {"type": "file", "name": "0000000000000000000000000000000000000000.asc", "download_url": "https://exemple.invalid/x.asc"}],
          open(os.path.join(srv, "keys.json"), "w"))
def page(n, k):
    r = []
    for i in range(n):
        dom = ["users.noreply.github.com", "gmail.com", "example.org"][(i + k) % 3]
        r.append({"commit": {"author": {"email": "auteur%d@%s" % ((i + k) % 37, dom)}}})
    return r
json.dump(page(100, 0), open(os.path.join(srv, "p1.json"), "w")); json.dump(page(30, 1), open(os.path.join(srv, "p2.json"), "w"))
open(os.path.join(srv, "security.json"), "w").write("{}")
open(os.path.join(srv, "contributing"), "w").write("Developer's Certificate of Origin 1.1\n")
json.dump({"score": 8.1, "date": "2026-12-01T00:00:00Z", "checks": [{"name": n, "score": s} for n, s in
           (("Maintained", 10), ("Signed-Releases", -1), ("Code-Review", 9), ("Vulnerabilities", 7), ("Security-Policy", 10))]},
          open(os.path.join(srv, "scorecard.json"), "w"))
PY
routes() { # $1 = fichier de routes, $2 = code de R1
  local S=$B/srv D d
  D=$(date -u -d '90 days ago' +%Y-%m-%dT00:00:00Z)
  {
    printf '%s\t%s\t%s\t%s\n' https://nodejs.org/dist/index.json "$2" "$S/index.json" ""
    printf '%s\t%s\t%s\t%s\n' https://raw.githubusercontent.com/nodejs/Release/main/schedule.json 301 "" https://raw.githubusercontent.com/nodejs/Release/refs/heads/main/schedule.json
    printf '%s\t%s\t%s\t%s\n' https://raw.githubusercontent.com/nodejs/Release/refs/heads/main/schedule.json 200 "$S/schedule.json" ""
    for d in v26.3.0 v24.12.0 v22.21.0; do
      printf '%s\t%s\t%s\t%s\n' "https://nodejs.org/dist/$d/SHASUMS256.txt.asc" 200 "$S/sums-$d" ""
      printf '%s\t%s\t%s\t%s\n' "https://nodejs.org/dist/$d/node-$d-linux-x64.tar.xz" 200 "" ""
      printf '%s\t%s\t%s\t%s\n' "https://nodejs.org/dist/$d/" 200 "$S/dossier-$d" ""
      printf '%s\t%s\t%s\t%s\n' "https://raw.githubusercontent.com/nodejs/node/$d/README.md" 200 "$S/readme-$d" ""
      printf '%s\t%s\t%s\t%s\n' "https://raw.githubusercontent.com/nodejs/node/$d/CONTRIBUTING.md" 200 "$S/contributing" ""
    done
    printf '%s\t%s\t%s\t%s\n' https://api.github.com/repos/nodejs/release-keys/contents/keys 200 "$S/keys.json" ""
    printf '%s\t%s\t%s\t%s\n' "https://raw.githubusercontent.com/nodejs/release-keys/main/keys/$FP.asc" 200 "$S/cle.asc" ""
    printf '%s\t%s\t%s\t%s\n' "https://api.github.com/repos/nodejs/node/commits?since=$D&per_page=100&page=1" 200 "$S/p1.json" ""
    printf '%s\t%s\t%s\t%s\n' "https://api.github.com/repos/nodejs/node/commits?since=$D&per_page=100&page=2" 200 "$S/p2.json" ""
    printf '%s\t%s\t%s\t%s\n' https://api.github.com/repos/nodejs/node/contents/SECURITY.md 200 "$S/security.json" ""
    printf '%s\t%s\t%s\t%s\n' https://api.securityscorecards.dev/projects/github.com/nodejs/node 200 "$S/scorecard.json" ""
  } > "$1"
}
passage() { # $1 = numéro, $2 = code de R1
  local P=$B/p$1
  mkdir -p "$P"; routes "$P/routes.tsv" "$2"
  echo "### passage $1 (R1 rend $2)"
  echo "curl en tête de PATH : $(PATH="$B/bin:$PATH" command -v curl | sed "s#$HOME#~#")"
  [ "$(PATH="$B/bin:$PATH" command -v curl)" = "$B/bin/curl" ] || { echo "ARRÊT : le curl factice n'est pas en tête de PATH"; return 1; }
  PATH="$B/bin:$PATH" BANC_ROUTES="$P/routes.tsv" BANC_TRACE="$P/trace.txt" W="$P/w" J="$P/reseau.log" ACCORD="Lancer N1 (Reco.)" \
    bash "$R/u24-node-n1.sh" reseau > /dev/null 2>&1; echo "reseau : code $?"
  cat "$P/reseau.log"
  PATH="$B/bin:$PATH" BANC_ROUTES="$P/routes.tsv" BANC_TRACE="$P/trace.txt" W="$P/w" J="$P/lecture.log" \
    bash "$R/u24-node-n1.sh" lecture > /dev/null 2>&1; echo "lecture : code $?"
  cat "$P/lecture.log"
  echo "requêtes vues par le curl factice : $(wc -l < "$P/trace.txt") ; inconnues du banc (404) : $(grep -c ' -> 404$' "$P/trace.txt")"
}
{
  echo "# u24-node-n1-banc.sh, $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), u24-node-n1.sh $(sha256sum < "$R/u24-node-n1.sh" | cut -c1-16)"
  echo "clé servie : signataire $FS, primaire $FP"
  passage 1 200
  passage 2 503
  echo "# fin $(date -u +%FT%TZ)"
} > "$B/banc.brut" 2>&1
sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' -e '/jeton|token/I c\[ligne masquée : motif jeton|token]' "$B/banc.brut" > "$JB"
cat "$JB"
