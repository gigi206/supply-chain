#!/usr/bin/env bash
# Brique 14, J2 (lecture du seuil A, « A : rpm complet », 2026-12-03T08:29:09Z) : taille complète de la cible rpm de la 05, vault 9.7
# BaseOS, AppStream, CRB et extras, par leurs métadonnées.
#   banc     hors ligne : la fonction de lecture d'un dépôt (lire_depot) jouée en file:// sur un arbre construit dans le cache avec
#            le BaseOS 9.7 resté du banc m1b-boot-langue (19/11) ; doit redonner 2 160 paquets et 12 861 281 974 octets
#            (j2-lectures.log). Témoins de refus, chacun arrêté avant tout téléchargement du primary : repomd.xml altéré ; plafond
#            mis à 1 octet. Un dossier de sortie neuf par passage (rien n'est effacé).
#   lecture  REQUÊTE EXTERNE, ACCORD NOMMÉ (ACCORD='<réponse>') : seul hôte joint dl.rockylinux.org, en HTTPS, par curl, sans
#            identifiant. Par dépôt : repomd.xml et repomd.xml.asc (quelques Ko), signature gpgv exigée avec la clé de Rocky relevée
#            le 18/11 (sha256 3a66e521…, signataire 21CB256A…), sha256 du repomd comparé à celui du 17/11 (s1-hote97.log ; un écart
#            dirait que vault 9.7 a bougé depuis, il est relevé, rien n'est fait de plus) ; puis le primary.xml.gz cité, refusé avant
#            téléchargement si le repomd signé l'annonce au-delà de 100 Mo, téléchargé avec --max-filesize au même plafond et
#            contrôlé à son checksum. BaseOS : si son repomd est égal à celui du 17/11, le primary resté dans le cache (même
#            checksum) sert, rien n'est téléchargé. Aucun rpm téléchargé.
# Fichiers : ~/.cache/supply-chain-poc/14/ (rien sous /tmp).
# Usage (racine du dépôt) : [ACCORD='…'] bash poc/bricks/14-snapshots-distro/j2-meta97.sh <banc|lecture> > poc/bricks/14-snapshots-distro/resultats/j2-meta97-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
C=$HOME/.cache/supply-chain-poc
M=$C/05/m1b-sources-20261118T195832Z
B97=$C/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd/repodata
H97=$repo/poc/bricks/05-rpm-mock/resultats/s1-hote97.log
VAULT97=https://dl.rockylinux.org/vault/rocky/9.7
CLE_SHA=3a66e521e7a4abac9768d889c7cd60a8250f59512b275cf576c8a10ff34624c1
SIGNATAIRE=21CB256AE16FC54C6E652949702D426D350D275D
PLAFOND=100000000
K=$C/14/j2   # trousseau de travail (clé publique de Rocky seulement), celui de j2-lectures.sh
ko() { echo "KO   $*"; exit 1; }
court() { echo "~/${1#"$HOME"/}"; }

cle() {
  [ "$(sha256sum "$M/RPM-GPG-KEY-Rocky-9" | cut -c1-64)" = "$CLE_SHA" ] || ko "clé de Rocky différente de celle de j2-lectures.log"
  mkdir -p "$K"
  gpg --homedir "$K" --batch --quiet --yes --dearmor -o "$K/rocky.gpg" "$M/RPM-GPG-KEY-Rocky-9" 2>/dev/null
  echo "OK   clé de Rocky : sha256 $CLE_SHA"
}

signataire() { # $1 = dossier contenant repomd.xml et repomd.xml.asc ; écrit le signataire valide, ou rien
  { gpgv --status-fd 1 --keyring "$K/rocky.gpg" "$1/repomd.xml.asc" "$1/repomd.xml" 2>/dev/null || true; } | awk '$2 == "VALIDSIG" {print $3}'
}

verifier() { # $1 = nom (baseos97…), $2 = dossier contenant repomd.xml, repomd.xml.asc et le primary cité
  local n=$1 d=$2 s
  s=$(signataire "$d")
  [ "$s" = "$SIGNATAIRE" ] && echo "OK   $n : repomd.xml signé par $s" || ko "$n : signature de repomd.xml absente ou autre signataire ($s)"
  python3 -I - "$n" "$d" <<'PY'
import gzip, hashlib, os, sys, xml.etree.ElementTree as ET
n, d = sys.argv[1], sys.argv[2]
nr = {'r': 'http://linux.duke.edu/metadata/repo'}; nc = {'c': 'http://linux.duke.edu/metadata/common'}
x = [e for e in ET.parse(os.path.join(d, 'repomd.xml')).getroot().findall('r:data', nr) if e.attrib['type'] == 'primary'][0]
f = os.path.join(d, os.path.basename(x.find('r:location', nr).attrib['href']))
raw = open(f, 'rb').read()
if hashlib.sha256(raw).hexdigest() != x.find('r:checksum', nr).text:
    print(f"KO   {n} : primary différent du checksum du repomd"); sys.exit(1)
print(f"OK   {n} : {os.path.basename(f)} conforme au checksum du repomd ({len(raw)} octets)")
t = s64 = k = 0
for p in ET.fromstring(gzip.decompress(raw)).findall('c:package', nc):
    s = int(p.find('c:size', nc).attrib['package']); k += 1; t += s
    if p.find('c:arch', nc).text in ('x86_64', 'noarch'): s64 += s
print(f"{n} : {k} paquets, {t} octets ({t / 1e9:.2f} Go) ; x86_64 et noarch : {s64} octets ({s64 / 1e9:.2f} Go)")
print(f"MESURE\t{n}\t{k}\t{t}\t{s64}")
PY
}

lire_depot() { # $1 = base (URL du dépôt sans /repodata), $2 = protocole admis par curl, $3 = nom, $4 = dossier de sortie,
               # $5 = plafond en octets, $6 = reprendre le primary du cache si le repomd est égal au 17/11 (oui|non)
  local u=$1 pr=$2 n=$3 d=$4 pl=$5 re=$6 a s h z
  mkdir -p "$d"
  curl -fsS --proto "=$pr" --max-time 60 --max-filesize 1000000 -o "$d/repomd.xml" "$u/repodata/repomd.xml"
  curl -fsS --proto "=$pr" --max-time 60 --max-filesize 1000000 -o "$d/repomd.xml.asc" "$u/repodata/repomd.xml.asc"
  s=$(signataire "$d")
  [ "$s" = "$SIGNATAIRE" ] || ko "$n : repomd.xml non signé par $SIGNATAIRE ($s), primary non téléchargé"
  a=$(grep -E "^$n : repomd.xml sha256 " "$H97" | awk '{print $NF}')
  s=$(sha256sum "$d/repomd.xml" | cut -c1-64)
  echo "$n : repomd.xml sha256 $s ; relevé du 17/11 $a ; $( [ "$s" = "$a" ] && echo égal || echo DIFFÉRENT )"
  read -r h z < <(python3 -I - "$d/repomd.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
nr = {'r': 'http://linux.duke.edu/metadata/repo'}
x = [e for e in ET.parse(sys.argv[1]).getroot().findall('r:data', nr) if e.attrib['type'] == 'primary'][0]
print(x.find('r:location', nr).attrib['href'], x.find('r:size', nr).text)
PY
)
  case $h in repodata/*-primary.xml.gz) ;; *) ko "$n : chemin du primary inattendu : $h" ;; esac
  case $h in *..*|*[!A-Za-z0-9._/-]*) ko "$n : chemin du primary invalide : $h" ;; esac
  case $z in ''|*[!0-9]*) ko "$n : taille du primary illisible : $z" ;; esac
  [ "$z" -le "$pl" ] || ko "$n : primary annoncé à $z octets, au-delà du plafond $pl, non téléchargé"
  echo "$n : primary annoncé à $z octets par le repomd signé"
  if [ "$re" = oui ] && [ "$s" = "$a" ] && [ -s "$B97/$(basename "$h")" ]; then
    cp "$B97/$(basename "$h")" "$d/"
    echo "$n : repomd égal au 17/11, primary repris du cache ($(court "$B97")), rien téléchargé"
  else
    curl -fsS --proto "=$pr" --max-time 300 --max-filesize "$pl" -o "$d/$(basename "$h")" "$u/$h"
  fi
  verifier "$n" "$d"
}

etape_banc() {
  cle
  local A=$K/banc-arbre/BaseOS/x86_64/os/repodata S
  S=$K/banc-$(date -u +%Y%m%dT%H%M%SZ)
  mkdir -p "$A"
  cp "$B97/"{repomd.xml,repomd.xml.asc,992a27c23b8d59070d247f034b8c646230cb24a07e95d7cdb189e56a56d56829-primary.xml.gz} "$A/"
  echo "sortie du banc : $(court "$S")"
  echo "## nominal : lire_depot en file://, téléchargement du primary (pas de reprise du cache)"
  lire_depot "file://$K/banc-arbre/BaseOS/x86_64/os" file baseos97 "$S/nominal" "$PLAFOND" non | tee "$S.out"
  grep -q $'^MESURE\tbaseos97\t2160\t12861281974\t' "$S.out" && echo "OK   banc : mesure égale à j2-lectures.log" || ko "banc : mesure différente de j2-lectures.log"
  echo "## reprise : repomd égal au 17/11, primary repris du cache"
  lire_depot "file://$K/banc-arbre/BaseOS/x86_64/os" file baseos97 "$S/reprise" "$PLAFOND" oui | grep -E 'repris du cache|^MESURE'
  echo "## témoin : plafond à 1 octet"
  if ( lire_depot "file://$K/banc-arbre/BaseOS/x86_64/os" file baseos97 "$S/plafond" 1 non ) > "$S-plafond.out" 2>&1; then ko "témoin : plafond franchi"; fi
  grep '^KO' "$S-plafond.out"
  echo "OK   témoin : primary présents dans la sortie : $(find "$S/plafond" -name '*primary*' | wc -l)"
  echo "## témoin : repomd.xml altéré"
  printf ' ' >> "$A/repomd.xml"
  if ( lire_depot "file://$K/banc-arbre/BaseOS/x86_64/os" file baseos97 "$S/altere" "$PLAFOND" non ) > "$S-altere.out" 2>&1; then ko "témoin : repomd altéré admis"; fi
  grep '^KO' "$S-altere.out"
  echo "OK   témoin : primary présents dans la sortie : $(find "$S/altere" -name '*primary*' | wc -l)"
  cp "$B97/repomd.xml" "$A/repomd.xml"
}

etape_lecture() {
  [ -n "${ACCORD:-}" ] || ko "accord nommé absent (ACCORD)"
  echo "accord : « $ACCORD »"
  cle
  local W r n
  W=$C/14/meta97-$(date -u +%Y%m%dT%H%M%SZ)
  mkdir -p "$W"
  echo "dossier : $(court "$W")"
  for r in BaseOS AppStream CRB extras; do
    n=$(echo "$r" | tr 'A-Z' 'a-z')97
    lire_depot "$VAULT97/$r/x86_64/os" https "$n" "$W/$n" "$PLAFOND" "$( [ "$n" = baseos97 ] && echo oui || echo non )" | tee -a "$W/mesures.out"
  done
  awk -F'\t' '$1 == "MESURE" {k += $3; t += $4; s += $5} END {printf "cible complète (4 dépôts) : %d paquets, %d octets (%.2f Go) ; x86_64 et noarch : %d octets (%.2f Go)\n", k, t, t/1e9, s, s/1e9}' "$W/mesures.out"
}

etape_analyse() { # hors ligne : dossier meta97 le plus récent ; plus gros paquets par dépôt, part de la dernière version par nom et arch
  local W
  W=$(find "$C/14" -maxdepth 1 -type d -name 'meta97-*' | sort | tail -1)
  [ -n "$W" ] || ko "aucun dossier meta97"
  echo "dossier lu : $(court "$W")"
  python3 -I - "$W" <<'PY'
import glob, gzip, os, sys, xml.etree.ElementTree as ET
nc = {'c': 'http://linux.duke.edu/metadata/common'}
tot_d = tot_a = 0
for n in ('baseos97', 'appstream97', 'crb97', 'extras97'):
    f = glob.glob(os.path.join(sys.argv[1], n, '*-primary.xml.gz'))[0]
    ps = []
    for p in ET.fromstring(gzip.decompress(open(f, 'rb').read())).findall('c:package', nc):
        a = p.find('c:arch', nc).text
        if a not in ('x86_64', 'noarch'): continue
        ps.append((int(p.find('c:size', nc).attrib['package']), p.find('c:name', nc).text, a, int(p.find('c:time', nc).attrib['build']), p.find('c:location', nc).attrib['href'].rsplit('/', 1)[-1]))
    t = sum(x[0] for x in ps)
    der = {}
    for s, nom, a, b, fic in ps:
        if (nom, a) not in der or b > der[(nom, a)][0]: der[(nom, a)] = (b, s)
    d = sum(v[1] for v in der.values())
    tot_d += d; tot_a += t
    print(f"## {n} (x86_64 et noarch) : {len(ps)} paquets, {t / 1e9:.2f} Go ; {len(der)} couples nom et arch ; dernière construction de chacun : {d / 1e9:.2f} Go")
    pre = {}
    for s, nom, a, b, fic in ps:
        k = nom.split('-')[0]
        pre[k] = pre.get(k, 0) + s
    print("  préfixes de nom les plus lourds : " + ", ".join(f"{k} {v / 1e9:.2f} Go" for k, v in sorted(pre.items(), key=lambda x: -x[1])[:6]))
    for s, nom, a, b, fic in sorted(ps, reverse=True)[:3]:
        print(f"  {fic} : {s / 1e6:.0f} Mo")
print(f"cible (x86_64 et noarch) : {tot_a / 1e9:.2f} Go en entier ; {tot_d / 1e9:.2f} Go en ne gardant que la dernière construction par nom et arch (approximation par date de construction, pas par ordre de version rpm)")
PY
  echo "## fermeture rpm de la 05 face au filtre « dernière construction »"
  python3 -I - "$W" "$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt" <<'PY'
import glob, gzip, os, sys, xml.etree.ElementTree as ET
nc = {'c': 'http://linux.duke.edu/metadata/common'}
der, fic = {}, {}
for n in ('baseos97', 'appstream97', 'crb97', 'extras97'):
    f = glob.glob(os.path.join(sys.argv[1], n, '*-primary.xml.gz'))[0]
    for p in ET.fromstring(gzip.decompress(open(f, 'rb').read())).findall('c:package', nc):
        k = (n, p.find('c:name', nc).text, p.find('c:arch', nc).text); b = int(p.find('c:time', nc).attrib['build'])
        h = p.find('c:location', nc).attrib['href'].rsplit('/', 1)[-1]
        fic[(n, h)] = k
        if k not in der or b > der[k][0]: der[k] = (b, h)
dedans = absents = anciens = 0; ex = []
for l in open(sys.argv[2]):
    u = l.split()[0]; r = u.split('/vault/rocky/9.7/')[1].split('/')[0].lower() + '97'; h = u.rsplit('/', 1)[-1]
    if (r, h) not in fic: absents += 1; continue
    if der[fic[(r, h)]][1] == h: dedans += 1
    else: anciens += 1; ex.append(f"{h} (dernière : {der[fic[(r, h)]][1]})")
print(f"222 rpm : {dedans} sont la dernière construction de leur nom et arch, {anciens} ne le sont pas, {absents} absents des primary lus")
for x in ex[:8]: print("  " + x)
PY
  echo "## témoin hors fermeture : dépôt des dépendances candidates"
  python3 -I - "$W" "$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt" <<'PY'
import glob, gzip, os, sys, xml.etree.ElementTree as ET
nc = {'c': 'http://linux.duke.edu/metadata/common'}
cands = ('protobuf-compiler', 'git', 'jq', 'help2man', 'asciidoc')
ferm = open(sys.argv[2]).read()
for n in ('baseos97', 'appstream97', 'crb97', 'extras97'):
    f = glob.glob(os.path.join(sys.argv[1], n, '*-primary.xml.gz'))[0]
    vu = {}
    for p in ET.fromstring(gzip.decompress(open(f, 'rb').read())).findall('c:package', nc):
        nm = p.find('c:name', nc).text
        if nm in cands and p.find('c:arch', nc).text in ('x86_64', 'noarch'):
            v = p.find('c:version', nc).attrib; vu.setdefault(nm, []).append(f"{v['ver']}-{v['rel']}")
    for k, v in sorted(vu.items()):
        print(f"  {n} : {k}, {len(v)} version(s) ; dans la fermeture de la 05 : {'oui' if '/' + k + '-' in ferm else 'non'}")
PY
  echo "## marge du disque des VM sur /"
  echo "  dossier du pool : $(ls /var/lib/libvirt/supply-chain-poc/ >/dev/null 2>&1 && echo lisible || echo 'illisible sans sudo : tailles allouées des qcow2 non lues, marge non vérifiée')"
  echo "  tailles virtuelles déclarées : $(grep -o -E '^declare -A TAILLE=\([^)]*\)' "$repo/poc/bricks/08-trust-plane/vm.sh")"
  echo "## /home, pour un disque de données"
  echo "  $(date -u +%FT%TZ) : /home libre $(df -B1 --output=avail /home | tail -1) octets ; droits $(stat -c '%a %U' /home) ; dossier personnel $(stat -c '%a %U' "$HOME")"
  echo "  cache du PoC (~/.cache/supply-chain-poc, sur /home) : $(du -s -B1 --apparent-size "$C" 2>/dev/null | cut -f1) octets en taille apparente (quelques dossiers de bancs illisibles sans sudo non comptés)"
}

for e in "$@"; do
  echo "# j2-meta97.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  echo "# fin $(date -u +%FT%TZ)"
done
