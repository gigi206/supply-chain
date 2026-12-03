#!/usr/bin/env bash
# Brique 14, J4 : moitié positive du témoin. protobuf-compiler, refusé hors ligne faute de ses rpm, est tiré une fois en ligne,
# ajouté à l'archive comme second verrou, puis résolu et construit sans réseau.
# Liste fermée, tirée des métadonnées signées déjà sur disque (aucune résolution en ligne) :
#   - 2 rpm (primary signé d'AppStream et de CRB, vault 9.7) : protobuf 3.14.0-17.el9_7 (1 053 207 octets) et protobuf-compiler
#     3.14.0-17.el9_7 (882 707 octets) ;
#   - 5 fichiers de métadonnées de BaseOS absents du cache de la 05 (repomd fa6d5054…) : other, primary_db, filelists_db, other_db,
#     group_xz (17,00 Mo au total), pour compléter le jeu signé.
# Chaque fichier : curl en https seul, sans redirection suivie, taille plafonnée à celle annoncée, sha256 comparé à celui du primary ou
# du repomd signé. Hôte admis : dl.rockylinux.org.
#   banc    hors ligne, à jouer sous « unshare --map-root-user --net » : la fonction de téléchargement sur des URL file:// (fichier juste
#           admis ; fichier altéré, autre hôte, taille dépassée refusés).
#   reseau  REQUÊTES EXTERNES, ACCORD NOMMÉ (ACCORD='<réponse>') : les 7 fichiers ci-dessus, vers ~/.cache/supply-chain-poc/14/j4/temoin-<horodatage>/.
# Usage (racine du dépôt) : [ACCORD='…'] bash poc/bricks/14-snapshots-distro/j4-temoin-positif.sh <banc|reseau> > poc/bricks/14-snapshots-distro/resultats/j4-temoin-positif-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
J=$HOME/.cache/supply-chain-poc/14/j4
BASEOS=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd/repodata
LOCAL=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
VAULT97=https://dl.rockylinux.org/vault/rocky/9.7
court() { echo "~/${1#"$HOME"/}"; }

telecharger() { # $1 = URL, $2 = sha256 attendu, $3 = taille attendue, $4 = fichier de sortie, $5 = hôte admis (« file » au banc)
  local u=$1 s=$2 t=$3 f=$4 h
  h=$(python3 -I -c 'import sys, urllib.parse as p; u = p.urlparse(sys.argv[1]); print(u.hostname if u.scheme == "https" else u.scheme)' "$u")
  [ "$h" = "$5" ] || { echo "KO   ${u##*/} : hôte « $h » refusé avant toute requête"; return 1; }
  local o=(-sS --fail --max-redirs 0 --max-filesize "$t" -o "$f.part")
  [ "$5" = file ] || o+=(--proto '=https' --tlsv1.2)
  curl "${o[@]}" "$u" 2> "$f.err" || { echo "KO   ${u##*/} : curl $(head -c 120 "$f.err")"; return 1; }
  [ "$(stat -c %s "$f.part")" = "$t" ] || { echo "KO   ${u##*/} : $(stat -c %s "$f.part") octets, $t attendus"; return 1; }
  [ "$(sha256sum < "$f.part" | cut -c1-64)" = "$s" ] || { echo "KO   ${u##*/} : sha256 différent du jeu signé"; return 1; }
  mv "$f.part" "$f"; echo "OK   ${u##*/} : $t octets, sha256 ${s:0:16}… du jeu signé"
}

liste() { # les 7 entrées « chemin sha256 taille dossier », lues dans les métadonnées signées
  python3 -I - "$BASEOS" "$(find "$HOME/.cache/supply-chain-poc/14/j3" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)" <<'PY'
import gzip, os, sys, xml.etree.ElementTree as E
R = {'r': 'http://linux.duke.edu/metadata/repo'}; C = '{http://linux.duke.edu/metadata/common}'
b, m = sys.argv[1:3]
for x in E.parse(os.path.join(b, 'repomd.xml')).getroot().findall('r:data', R):
    h = x.find('r:location', R).get('href')
    if not os.path.exists(os.path.join(b, os.path.basename(h))):
        print(f"BaseOS/x86_64/os/{h} {x.find('r:checksum', R).text} {x.find('r:size', R).text} baseos-repodata")
for d, n in (('appstream', 'protobuf'), ('crb', 'protobuf-compiler')):
    rd = os.path.join(m, d, 'copie', d, 'repodata')
    h = next(x.find('r:location', R).get('href') for x in E.parse(os.path.join(rd, 'repomd.xml')).getroot().findall('r:data', R) if x.get('type') == 'primary')
    for p in E.parse(gzip.open(os.path.join(rd, os.path.basename(h)))).getroot().findall(C + 'package'):
        v = p.find(C + 'version')
        if p.find(C + 'name').text == n and v.get('ver') == '3.14.0' and v.get('rel') == '17.el9_7' and p.find(C + 'arch').text == 'x86_64':
            print(f"{'AppStream' if d == 'appstream' else 'CRB'}/x86_64/os/{p.find(C + 'location').get('href')} {p.find(C + 'checksum').text} {p.find(C + 'size').get('package')} {d}")
PY
}

etape_banc() {
  local i; i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')
  [ "$i" = 'lo ' ] || { echo "KO   le banc doit tourner sans réseau (interfaces : $i)"; exit 1; }
  local O=$J/temoin-banc-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$O/v" "$O/sortie"
  echo "sortie du banc : $(court "$O") ; interfaces : $i"
  echo "## liste fermée lue dans les métadonnées signées"
  liste | tee "$O/liste.txt" | awk '{n = split($1, a, "/"); printf "  %s %s… %s octets (%s)\n", a[n], substr($2, 1, 16), $3, $4}'
  echo "entrées : $(wc -l < "$O/liste.txt") ; octets : $(awk '{s += $3} END {print s}' "$O/liste.txt")"
  local f=bash-5.1.8-9.el9.x86_64.rpm s t; s=$(sha256sum < "$LOCAL/$f" | cut -c1-64); t=$(stat -c %s "$LOCAL/$f")
  cp "$LOCAL/$f" "$O/v/$f"; cp "$LOCAL/$f" "$O/v/altere.rpm"
  python3 -I -c 'import sys; p = sys.argv[1]; d = bytearray(open(p, "rb").read()); d[len(d) // 2] ^= 1; open(p, "wb").write(bytes(d))' "$O/v/altere.rpm"
  echo "## fonction de téléchargement, URL file://"
  telecharger "file://$O/v/$f" "$s" "$t" "$O/sortie/$f" file || { echo "KO   fichier juste refusé"; exit 1; }
  if telecharger "file://$O/v/altere.rpm" "$s" "$t" "$O/sortie/altere.rpm" file; then echo "KO   fichier altéré admis"; exit 1; else echo "OK   fichier altéré refusé"; fi
  if telecharger "https://ailleurs.example/$f" "$s" "$t" "$O/sortie/x.rpm" dl.rockylinux.org; then echo "KO   autre hôte admis"; exit 1; else echo "OK   autre hôte refusé"; fi
  if telecharger "file://$O/v/$f" "$s" 1000 "$O/sortie/petit.rpm" file; then echo "KO   taille dépassée admise"; exit 1; else echo "OK   taille dépassée refusée"; fi
  [ ! -e "$O/sortie/altere.rpm" ] && [ ! -e "$O/sortie/petit.rpm" ] && echo "OK   aucun fichier refusé laissé sous son nom final" || { echo "KO   fichier refusé gardé"; exit 1; }
  find "$O" -name '*.part' -delete
  echo "OK   banc tenu"
}

etape_reseau() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  local O=$J/temoin-$(date -u +%Y%m%dT%H%M%SZ) c d s t ko=0; mkdir -p "$O"
  echo "sortie : $(court "$O")"
  liste > "$O/liste.txt"
  echo "entrées : $(wc -l < "$O/liste.txt") ; octets : $(awk '{s += $3} END {print s}' "$O/liste.txt")"
  local t0; t0=$(date +%s)
  while read -r c s t d; do
    mkdir -p "$O/$d"
    telecharger "$VAULT97/$c" "$s" "$t" "$O/$d/${c##*/}" dl.rockylinux.org || ko=1
  done < "$O/liste.txt"
  echo "durée : $(( $(date +%s) - t0 )) s"
  find "$O" -name '*.part' -delete
  [ "$ko" = 0 ] && echo "OK   7 fichiers tirés, tailles et sha256 du jeu signé" || { echo "KO   au moins un fichier refusé"; exit 1; }
}

for e in "$@"; do
  echo "# j4-temoin-positif.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  echo "# fin $(date -u +%FT%TZ)"
done
