#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : banc HORS RÉSEAU de u24-node-n3.sh (demandé par le conseiller avant l'étape reseau, qui ne se
# rejoue pas). Un curl factice (bin/curl, python, repris du banc de N1) en tête de PATH sert des fichiers locaux ; il n'appelle
# jamais le vrai curl et rend 404 pour toute URL inconnue. Les fichiers servis sont des fichiers de zéros AUX TAILLES ATTENDUES
# (archive : taille lue dans le journal reseau de N1 ; paquets : tailles lues dans l'index de noble-security du cache).
#   passage 1 : tailles justes, une redirection vers le même hôte sur R2 ; reseau et complement (R5, libatomic1) doivent
#               finir sans écart ; lecture doit compter 5 requêtes en 200, refuser l'archive et les paquets (sha256 faux),
#               refuser le témoin négatif, et s'arrêter avant toute extraction
#   passage 2 : R1 rend un fichier de mauvaise taille : arrêt, R2 à R4 « non tentées » ; complement passe ; lecture s'arrête
#   passage 3 : reseau nominal, R5 rend un fichier de mauvaise taille : complement s'arrête
# (ajout du 11/12, après « Ajouter libatomic1 (Reco.) » : étape complement ; ancien journal du banc renommé en -passage2)
#   confinement : la fonction bw du script, extraite telle quelle, lance node 22.22.0 --version, puis un shell qui lit /run,
#               $HOME, l'interface réseau et tente une écriture hors du dossier du passage
# La garde ACCORD du script est franchie avec la valeur de l'accord : aucune requête réelle ne peut partir (command -v curl
# contrôlé avant chaque passage). Tout sous ~/.cache/supply-chain-poc/16/u24-node-n3-banc ; journal du banc :
# resultats/u24-node-n3-banc.log. Usage (racine du dépôt) : bash poc/bricks/16-matrice-complete/u24-node-n3-banc.sh
set -uo pipefail
export LC_ALL=C
umask 077
R=poc/bricks/16-matrice-complete
S=$R/u24-node-n3.sh
B=$HOME/.cache/supply-chain-poc/16/u24-node-n3-banc
JB=$R/resultats/u24-node-n3-banc.log
PK=$HOME/.cache/supply-chain-poc/16/u24/noble-security/main/Packages
NODE22=$HOME/.local/share/mise/installs/node/22.22.0
test ! -e "$B" || { echo "existe déjà : $B"; exit 1; }
test ! -e "$JB" || { echo "existe déjà : $JB"; exit 1; }
test -s "$PK" && test -x "$NODE22/bin/node" || { echo "index de noble-security ou node 22.22.0 absent"; exit 1; }
mkdir -p "$B/bin" "$B/srv"
cat > "$B/bin/curl" <<'PY'
#!/usr/bin/python3 -I
# curl factice du banc : lit les routes, n'ouvre aucune connexion.
import os, sys
routes = {}
for l in open(os.environ["BANC_ROUTES"], encoding="utf-8"):
    u, c, f, loc = l.rstrip("\n").split("\t")
    routes[u] = (c, f, loc)
a = sys.argv[1:]; o = d = w = None; url = None; i = 0
while i < len(a):
    x = a[i]
    if x in ("-o", "-D", "-w", "-H", "--proto", "--max-time"):
        v = a[i + 1]
        if x == "-o": o = v
        elif x == "-D": d = v
        elif x == "-w": w = v
        i += 2; continue
    if x.startswith("https://"): url = x
    i += 1
c, f, loc = routes.get(url, ("404", "", ""))
with open(os.environ["BANC_TRACE"], "a") as t: t.write("GET " + str(url) + " -> " + c + "\n")
corps = open(f, "rb").read() if f else b"absent du banc\n"
if d:
    with open(d, "w") as h:
        h.write("HTTP/1.1 %s banc\r\n" % c)
        if loc: h.write("location: %s\r\n" % loc)
        h.write("content-length: %d\r\n\r\n" % len(corps))
if o and o != "/dev/null":
    open(o, "wb").write(corps)
if w:
    sys.stdout.write(w.replace("%{http_code}", c).replace("%{redirect_url}", loc).replace("\\n", "\n"))
PY
chmod 700 "$B/bin/curl"
CL=$(awk '$1 == "Content-Length" {print $3}' "$R/resultats/u24-node-n1-reseau.log" | head -1)
truncate -s "$CL" "$B/srv/archive"; truncate -s 1000 "$B/srv/archive-courte"
python3 -I - "$PK" "$B/srv" <<'PY' > "$B/paquets.tsv"
import os, sys
pk, srv = sys.argv[1], sys.argv[2]
for st in open(pk, encoding="utf-8").read().split("\n\n"):
    d = dict(l.split(": ", 1) for l in st.split("\n") if ": " in l and not l.startswith(" "))
    if d.get("Package") in ("libc6", "libstdc++6", "libgcc-s1", "libatomic1") and d.get("Architecture") == "amd64":
        n = os.path.join(srv, d["Package"])
        with open(n, "wb") as f: f.truncate(int(d["Size"]))
        print(d["Package"], d["Filename"], n, sep="\t")
PY
SNAP=https://snapshot.ubuntu.com/ubuntu/20261210T000000Z
routes() { # $1 = fichier de routes, $2 = fichier servi pour R1, $3 = fichier servi pour R5 (vide : celui de l'index)
  {
    printf '%s\t%s\t%s\t%s\n' https://nodejs.org/dist/v26.15.0/node-v26.15.0-linux-x64.tar.xz 200 "$2" ""
    while IFS=$'\t' read -r p f n; do
      if [ "$p" = libatomic1 ] && [ -n "${3:-}" ]; then printf '%s\t%s\t%s\t%s\n' "$SNAP/$f" 200 "$3" ""
      elif [ "$p" = libc6 ]; then
        printf '%s\t%s\t%s\t%s\n' "$SNAP/$f" 301 "" "$SNAP/redirige/$f"
        printf '%s\t%s\t%s\t%s\n' "$SNAP/redirige/$f" 200 "$n" ""
      else printf '%s\t%s\t%s\t%s\n' "$SNAP/$f" 200 "$n" ""; fi
    done < "$B/paquets.tsv"
  } > "$1"
}
passage() { # $1 = numéro, $2 = fichier servi pour R1, $3 = fichier servi pour R5 (facultatif)
  local w=$B/w$1
  routes "$B/routes$1.tsv" "$2" "${3:-}"
  export BANC_ROUTES=$B/routes$1.tsv BANC_TRACE=$B/trace$1.txt
  echo "## passage $1 : curl = $(PATH="$B/bin:$PATH" command -v curl | sed "s#$HOME#~#g")"
  W=$w J=$B/w$1-reseau.log BRUT=$B/brut$1-reseau.txt ACCORD="Lancer N3 (Reco.)" PATH="$B/bin:$PATH" bash "$S" reseau > /dev/null 2>&1
  echo "  reseau : code $?"; sed 's/^/    /' "$B/w$1-reseau.log"
  W=$w J=$B/w$1-complement.log BRUT=$B/brut$1-complement.txt ACCORD="Ajouter libatomic1 (Reco.)" PATH="$B/bin:$PATH" bash "$S" complement > /dev/null 2>&1
  echo "  complement : code $?"; sed 's/^/    /' "$B/w$1-complement.log"
  W=$w J=$B/w$1-lecture.log BRUT=$B/brut$1-lecture.txt PATH="$B/bin:$PATH" bash "$S" lecture > /dev/null 2>&1
  echo "  lecture : code $?"; sed 's/^/    /' "$B/w$1-lecture.log"
  echo "  trace du curl factice :"; sed "s/^/    /" "$B/trace$1.txt"
}
confinement() {
  local L=$B/bw o
  mkdir -m 700 "$L" "$L/home"
  eval "$(sed -n '/^bw() {/,/^}/p' "$S")"
  echo "## confinement : fonction bw extraite du script ($(sed -n '/^bw() {/,/^}/p' "$S" | sha256sum | cut -c1-16))"
  echo "  node 22.22.0 --version : $(bw "$L" "$NODE22/bin/node" --version 2>&1 | head -1)"
  o=$(bw "$L" /bin/sh -c 'echo "run=$(ls -A /run | wc -l) home=$(ls -A "$1" | wc -l) secrets=$(test -e "$1/.cache/supply-chain-poc/08/secrets" && echo vus || echo invisibles) net=$(tail -n +3 /proc/net/dev | cut -d: -f1 | tr -d " " | paste -sd,)"; touch "$2" 2>/dev/null && echo "ecrit-dans-bwrap"' _ "$HOME" "$B/temoin-hors" 2>&1)
  echo "  vu depuis bwrap : $(echo "$o" | paste -sd' ' | sed "s#$HOME#~#g")"
  echo "  témoin hors du passage sur l'hôte : $(test -e "$B/temoin-hors" && echo PRÉSENT || echo absent)"
  touch "$L/hote-ecrit" && echo "  écriture dans le passage depuis l'hôte : possible (contrôle)"
}
debut=$(date -u +%FT%TZ)
{
  echo "# u24-node-n3-banc.sh, $debut, $(git rev-parse --short=8 HEAD), script testé $(sha256sum < "$S" | cut -c1-16)"
  passage 1 "$B/srv/archive"
  passage 2 "$B/srv/archive-courte"
  passage 3 "$B/srv/archive" "$B/srv/archive-courte"
  confinement
  echo "## fin $(date -u +%FT%TZ)"
} 2>&1 | sed -e "s#$HOME#~#g" > "$JB"
cat "$JB"
