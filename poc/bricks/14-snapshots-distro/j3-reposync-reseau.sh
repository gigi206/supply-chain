#!/usr/bin/env bash
# Brique 14, J3 (« reposync d'abord », 2026-12-03T09:17:54Z) : conditions 1 et 3 de retour de Pulp, qui demandent le réseau.
# reposync tourne dans la racine b-all de la 05 (Rocky 9.7, reposync.py c0aa7f77…) vue à travers une surcouche (overlayfs dans un
# espace de noms utilisateur) : resolv.conf est posé dans la couche haute, rien n'est écrit dans b-all. Le paquet de certificats de
# l'hôte est copié dans le dossier de sortie et passé par l'option de dépôt sslcacert (le lien ca-bundle.crt de b-all est absolu
# et pointe hors de la racine). Cache, journaux et copie vont dans le dossier de sortie. gpgme (repo_gpgcheck) demande /proc et
# /dev : espace de noms de processus propre (--pid --fork), /proc neuf, /dev/null, zero, urandom et random liés depuis l'hôte.
# Réseau : avec « réseau oui », l'espace de noms garde tout le réseau de l'hôte ; seule la configuration du dépôt (baseurl fixe sur
# dl.rockylinux.org, aucun mirrorlist) dit où dnf va. Avec « réseau non » (--net), un garde-fou indépendant de l'option arrête tout
# avant dnf si /proc/self/net/dev liste autre chose que lo (incident du 03/12 : « $( … echo -n ) » n'imprimait rien).
# Clé : --gpgcheck et repo_gpgcheck utilisent RPM-GPG-KEY-Rocky-9 de b-all ; son empreinte est comparée à celle vérifiée par la 05.
#   banc         hors ligne : la même fonction contre le dépôt local du troisième banc de M1b par file:// (passe complète, passe
#                « métadonnées seules »), témoins (repo_gpgcheck sans .asc, https sans réseau) ; fonctions de verdict jouées sur les
#                repomd lus à 08:35 (meta97), puis sur une copie altérée.
#   extras       REQUÊTE EXTERNE, ACCORD NOMMÉ (ACCORD='<réponse>') : vault/rocky/9.7/extras complet (58 rpm, 3,6 Mo ; 0,1 Mo de
#                métadonnées annoncées), --download-metadata --gpgcheck, repo_gpgcheck=1.
#   metadonnees  REQUÊTE EXTERNE, même accord : AppStream et CRB de vault 9.7, métadonnées seules (excludepkgs='*').
#   Verdicts (OK ou KO, code non nul au moindre KO) : condition 1, pour les trois dépôts, repomd.xml égal au relevé du 17/11, .asc
#   valide par gpgv et identique à celui lu à 08:35 ; condition 3, chaque type cité par le repomd copié à son checksum, au moins un
#   fichier modules pour AppStream et CRB ; aucun rpm dans les passes de métadonnées, 58 rpm dans extras, chacun au sha256 du primary.
# Sortie : ~/.cache/supply-chain-poc/14/j3/reseau-<étape>-<horodatage>/.
# Usage (racine du dépôt) : [ACCORD='…'] bash poc/bricks/14-snapshots-distro/j3-reposync-reseau.sh <banc|extras|metadonnees> > poc/bricks/14-snapshots-distro/resultats/j3-reposync-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
LOCAL=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
M97=$(find "$HOME/.cache/supply-chain-poc/14" -maxdepth 1 -type d -name 'meta97-*' | sort | tail -1)
H97=$repo/poc/bricks/05-rpm-mock/resultats/s1-hote97.log
VAULT97=https://dl.rockylinux.org/vault/rocky/9.7
SIGNATAIRE=21CB256AE16FC54C6E652949702D426D350D275D
K=$HOME/.cache/supply-chain-poc/14/j2
KO=0
court() { echo "~/${1#"$HOME"/}"; }
ok() { echo "OK   $*"; }
ko() { echo "KO   $*"; KO=1; }

cle_ball() { # empreinte de la clé de Rocky de b-all (celle de --gpgcheck) face au signataire vérifié par la 05 ; trousseau de gpgv
  local f
  f=$(gpg --batch --with-colons --show-keys "$B/etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9" 2>/dev/null | awk -F: '$1 == "fpr" {print $10; exit}')
  [ "$f" = "$SIGNATAIRE" ] && ok "clé de Rocky de b-all : empreinte $f, celle vérifiée par la 05" || { ko "clé de Rocky de b-all : empreinte $f"; exit 1; }
  [ -s "$K/rocky.gpg" ] || { ko "trousseau $K/rocky.gpg absent (j2-meta97.sh banc)"; exit 1; }
}

synchro() { # $1 = sortie, $2 = nom du dépôt, $3 = baseurl, $4 = réseau (oui|non), $5 = repo_gpgcheck, $6 = métadonnées seules (oui|non), $7 = source montée sur /mnt (ou vide)
  local O=$1 n=$2 u=$3 net=$4 rg=$5 ms=$6 src=$7 rc=0 t0 ex="" garde=""
  mkdir -p "$O/haut" "$O/travail" "$O/racine"
  cp /etc/ssl/certs/ca-certificates.crt "$O/ca.crt"
  printf '[%s]\nname=%s\nbaseurl=%s\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=%s\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\nsslcacert=/srv/ca.crt\nsslverify=1\n' "$n" "$n" "$u" "$rg" > "$O/$n.repo"
  [ "$ms" = oui ] && ex="--setopt=$n.excludepkgs=*"
  local un=(--map-auto --map-root-user --mount --pid --fork)
  if [ "$net" = non ]; then
    un+=(--net)
    garde="i=\$(awk 'NR > 2 {sub(\":\", \"\", \$1); print \$1}' /proc/self/net/dev | tr '\n' ' '); echo \"interfaces de l'espace de noms : \$i\"; [ \"\$i\" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent, arrêt avant dnf'; exit 97; } &&"
  else
    garde="echo \"interfaces de l'espace de noms : \$(awk 'NR > 2' /proc/self/net/dev | wc -l)\" &&"
  fi
  t0=$(date +%s)
  unshare "${un[@]}" sh -c "
    $garde
    mount -t overlay overlay -o 'lowerdir=$B,upperdir=$O/haut,workdir=$O/travail' '$O/racine' &&
    for d in null zero urandom random; do touch '$O/racine/dev/'\$d && mount --bind /dev/\$d '$O/racine/dev/'\$d; done &&
    mount -t proc proc '$O/racine/proc' &&
    cat /etc/resolv.conf > '$O/racine/etc/resolv.conf' &&
    $( [ -n "$src" ] && echo "mount --bind -o ro '$src' '$O/racine/mnt' &&" )
    mount --bind '$O' '$O/racine/srv' &&
    for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$O/racine/'\$d; done &&
    chroot '$O/racine' /usr/bin/dnf-3 -y --setopt=reposdir=/srv --setopt=cachedir=/srv/cache --setopt=logdir=/srv/log \
      --disablerepo='*' --enablerepo='$n' $ex reposync --download-metadata --gpgcheck -p /srv/copie
  " > "$O/reposync.out" 2>&1 || rc=$?
  echo "$n : options unshare : ${un[*]} ; $(grep -m1 "^interfaces de l'espace de noms" "$O/reposync.out" || echo 'interfaces non relevées')"
  echo "$n : reposync code $rc en $(( $(date +%s) - t0 )) s ; réseau $net ; métadonnées seules $ms ; repo_gpgcheck $rg"
  grep -i -E 'error|erreur|fail|removing|signature|curl|GARDE' "$O/reposync.out" | head -5 | sed 's/^/  /' || true
  [ "$rc" = 97 ] && { ko "garde-fou : réseau présent alors que « réseau non »"; exit 1; }
  RC=$rc
}

metadonnees_ok() { # $1 = copie du dépôt (contient repodata/), $2 = libellé, $3 = modules exigés (oui|non) ; condition 3
  python3 -I - "$1" "$3" <<'PY' && ok "$2 : condition 3, chaque type cité par le repomd est copié à son checksum" || ko "$2 : condition 3"
import hashlib, os, sys, xml.etree.ElementTree as ET
c, mod = sys.argv[1], sys.argv[2]; nr = {'r': 'http://linux.duke.edu/metadata/repo'}
bon = mauvais = 0; types = []
for d in ET.parse(os.path.join(c, 'repodata', 'repomd.xml')).getroot().findall('r:data', nr):
    f = os.path.join(c, d.find('r:location', nr).attrib['href']); types.append(d.attrib['type'])
    if os.path.exists(f) and hashlib.sha256(open(f, 'rb').read()).hexdigest() == d.find('r:checksum', nr).text: bon += 1
    else: mauvais += 1; print(f"  absent ou différent : {d.attrib['type']}")
print(f"  types cités : {len(types)} ({' '.join(types)}) ; à leur checksum : {bon}")
if mauvais or (mod == 'oui' and 'modules' not in types): sys.exit(1)
PY
}

signature_ok() { # $1 = repodata copié, $2 = nom (extras97…), $3 = libellé ; condition 1
  local s a r
  [ -s "$1/repomd.xml.asc" ] || { ko "$3 : condition 1, repomd.xml.asc absent de la copie"; return 0; }
  a=$(grep -E "^$2 : repomd.xml sha256 " "$H97" | awk '{print $NF}')
  s=$(sha256sum "$1/repomd.xml" | cut -c1-64)
  [ "$s" = "$a" ] && ok "$3 : repomd.xml égal au relevé du 17/11 ($s)" || ko "$3 : repomd.xml $s, relevé du 17/11 $a"
  s=$({ gpgv --status-fd 1 --keyring "$K/rocky.gpg" "$1/repomd.xml.asc" "$1/repomd.xml" 2>/dev/null || true; } | awk '$2 == "VALIDSIG" {print $3}')
  [ "$s" = "$SIGNATAIRE" ] && ok "$3 : repomd.xml.asc valide (VALIDSIG $s)" || ko "$3 : repomd.xml.asc non valide ($s)"
  r=$M97/$2/repomd.xml.asc
  cmp -s "$1/repomd.xml.asc" "$r" && ok "$3 : repomd.xml.asc identique à celui lu à 08:35 ($(court "$r"))" || ko "$3 : repomd.xml.asc différent de celui lu à 08:35"
}

rpm_ok() { # $1 = copie du dépôt, $2 = nombre attendu, $3 = libellé ; chaque rpm au sha256 du primary copié
  python3 -I - "$1" "$2" <<'PY' && ok "$3 : $2 rpm, chacun au sha256 du primary" || ko "$3 : rpm"
import glob, gzip, hashlib, os, sys, xml.etree.ElementTree as ET
c, n = sys.argv[1], int(sys.argv[2])
nr = {'r': 'http://linux.duke.edu/metadata/repo'}; nc = {'c': 'http://linux.duke.edu/metadata/common'}
rpms = glob.glob(os.path.join(c, '**', '*.rpm'), recursive=True)
print(f"  rpm dans la copie : {len(rpms)}")
if n == 0: sys.exit(0 if not rpms else 1)
x = [d for d in ET.parse(os.path.join(c, 'repodata', 'repomd.xml')).getroot().findall('r:data', nr) if d.attrib['type'] == 'primary'][0]
prim = gzip.decompress(open(os.path.join(c, x.find('r:location', nr).attrib['href']), 'rb').read())
bon = 0
for p in ET.fromstring(prim).findall('c:package', nc):
    f = os.path.join(c, p.find('c:location', nc).attrib['href'])
    if os.path.exists(f) and hashlib.sha256(open(f, 'rb').read()).hexdigest() == p.find('c:checksum', nc).text: bon += 1
print(f"  rpm du primary présents à leur sha256 : {bon}")
sys.exit(0 if bon == n == len(rpms) else 1)
PY
}

etape_banc() {
  cle_ball
  local O F
  O=$HOME/.cache/supply-chain-poc/14/j3/reseau-banc-$(date -u +%Y%m%dT%H%M%SZ)
  echo "sortie : $(court "$O")"
  echo "## complet, file://, sans réseau"
  synchro "$O/complet" src file:///mnt/ non 0 non "$LOCAL"
  [ "$RC" = 0 ] || ko "passe complète : code $RC"
  metadonnees_ok "$O/complet/copie/src" "banc complet" non; rpm_ok "$O/complet/copie/src" 222 "banc complet"
  echo "## métadonnées seules, file://, sans réseau"
  synchro "$O/meta" src file:///mnt/ non 0 oui "$LOCAL"
  [ "$RC" = 0 ] || ko "passe métadonnées : code $RC"
  metadonnees_ok "$O/meta/copie/src" "banc métadonnées" non; rpm_ok "$O/meta/copie/src" 0 "banc métadonnées"
  echo "## témoin : repo_gpgcheck=1 sur un dépôt sans repomd.xml.asc"
  synchro "$O/sans-asc" src file:///mnt/ non 1 oui "$LOCAL"
  [ "$RC" != 0 ] && ok "repo_gpgcheck=1 refuse un repomd sans signature" || ko "repomd sans signature admis"
  echo "## témoin : https sans réseau"
  synchro "$O/coupe" extras "$VAULT97/extras/x86_64/os/" non 1 oui ""
  [ "$RC" != 0 ] && grep -q 'resolve host' "$O/coupe/reposync.out" && ok "sans réseau, la synchronisation https échoue à la résolution" || ko "https sans réseau"
  echo "## fonctions de verdict sur les repomd lus à 08:35 (meta97), puis sur une copie altérée"
  for n in extras appstream crb; do
    F=$O/verdict/$n/repodata; mkdir -p "$F"
    cp "$M97/${n}97/repomd.xml" "$M97/${n}97/repomd.xml.asc" "$F/"
    signature_ok "$F" "${n}97" "banc $n (lecture de 08:35)"
  done
  F=$O/verdict/altere/repodata; mkdir -p "$F"
  cp "$M97/crb97/repomd.xml" "$M97/crb97/repomd.xml.asc" "$F/"; printf ' ' >> "$F/repomd.xml"
  local avant=$KO
  signature_ok "$F" crb97 "témoin altéré" > "$O/verdict-altere.out"
  grep -c '^KO' "$O/verdict-altere.out" | sed 's/^/  lignes KO sur la copie altérée (attendu 2 : repomd et signature) : /'
  [ "$(grep -c '^KO' "$O/verdict-altere.out")" = 2 ] && { KO=$avant; ok "témoin altéré refusé deux fois"; } || { KO=1; echo "KO   témoin altéré"; }
  echo "b-all : resolv.conf $( [ -e "$B/etc/resolv.conf" ] && echo PRÉSENT || echo 'toujours absent (rien écrit)')"
}

etape_extras() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  cle_ball
  local O
  O=$HOME/.cache/supply-chain-poc/14/j3/reseau-extras-$(date -u +%Y%m%dT%H%M%SZ)
  echo "sortie : $(court "$O")"
  synchro "$O" extras "$VAULT97/extras/x86_64/os/" oui 1 non ""
  [ "$RC" = 0 ] && ok "extras : reposync code 0" || ko "extras : reposync code $RC"
  signature_ok "$O/copie/extras/repodata" extras97 extras
  metadonnees_ok "$O/copie/extras" extras non
  rpm_ok "$O/copie/extras" 58 extras
  (cd "$O/copie/extras" && find . -type f | sort | xargs sha256sum) > "$O/manifeste.sha256"
  echo "manifeste : $(wc -l < "$O/manifeste.sha256") fichiers, sha256 $(sha256sum "$O/manifeste.sha256" | cut -c1-64)"
  echo "transfert : copie $(find "$O/copie" -type f -printf '%s\n' | awk '{t += $1} END {print t + 0}') octets ; cache de dnf $(find "$O/cache" -type f -printf '%s\n' | awk '{t += $1} END {print t + 0}') octets"
}

etape_metadonnees() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  cle_ball
  local O r n
  O=$HOME/.cache/supply-chain-poc/14/j3/reseau-meta-$(date -u +%Y%m%dT%H%M%SZ)
  echo "sortie : $(court "$O")"
  for r in AppStream CRB; do
    n=$(echo "$r" | tr 'A-Z' 'a-z')
    synchro "$O/$n" "$n" "$VAULT97/$r/x86_64/os/" oui 1 oui ""
    [ "$RC" = 0 ] && ok "$n : reposync code 0" || ko "$n : reposync code $RC"
    signature_ok "$O/$n/copie/$n/repodata" "${n}97" "$n"
    metadonnees_ok "$O/$n/copie/$n" "$n" oui
    rpm_ok "$O/$n/copie/$n" 0 "$n"
    echo "transfert $n : copie $(find "$O/$n/copie" -type f -printf '%s\n' | awk '{t += $1} END {print t + 0}') octets ; cache de dnf $(find "$O/$n/cache" -type f -printf '%s\n' | awk '{t += $1} END {print t + 0}') octets"
  done
}

for e in "$@"; do
  echo "# j3-reposync-reseau.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  [ "$KO" = 0 ] && echo "OK   étape $e tenue" || echo "KO   étape $e : au moins un verdict KO"
  echo "# fin $(date -u +%FT%TZ)"
  [ "$KO" = 0 ] || exit 1
done
