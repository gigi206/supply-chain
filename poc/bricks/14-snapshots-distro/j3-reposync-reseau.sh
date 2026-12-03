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
#   banc_signature_baseos  hors ligne : signature_ok de l'étape baseos sur le cache BaseOS de la 05 (repomd et .asc), puis un témoin altéré.
#   compte       hors ligne : reposync --urls (rien téléchargé) contre les quatre jeux de métadonnées déjà sur disque (BaseOS : cache de
#                la 05 ; AppStream et CRB : banc réseau, métadonnées seules ; extras : banc réseau), repo_gpgcheck=1 ; rpm listés par dépôt
#                face au primary (MESURE de j2-meta97-lecture.log), noms manquants classés par architecture.
#   banc_reprise hors ligne : la même reprise (passe coupée, puis reprise) contre le dépôt local du troisième banc de M1b.
#   baseos       REQUÊTE EXTERNE, ACCORD NOMMÉ (ACCORD='<réponse>') : vault/rocky/9.7/BaseOS complet (2 160 paquets, 12,86 Go annoncés
#                par le primary signé, lu en J2), premier passage réel de reposync à cette échelle. Garde-fou : au moins 20 Go libres
#                sous ~/.cache/supply-chain-poc/14. Passe 1 coupée à COUPURE secondes (120 par défaut ; timeout, --kill-child tue tout
#                l'espace de noms de processus) ; relevé (chemin, inode, date, taille) des fichiers présents ; passe 2 sur la même
#                sortie, jusqu'au bout (timeout de 6 h) ; fichiers de la passe 1 gardés ou réécrits ; durées, débit moyen, place.
#                Verdicts : condition 1, condition 3, chaque rpm au sha256 du primary (2 160 attendus, i686 compris : si reposync en
#                écarte, le KO le dira) ; manifeste sha256.
#   Verdicts (OK ou KO, code non nul au moindre KO) : condition 1, pour les trois dépôts, repomd.xml égal au relevé du 17/11, .asc
#   valide par gpgv et identique à celui lu à 08:35 ; condition 3, chaque type cité par le repomd copié à son checksum, au moins un
#   fichier modules pour AppStream et CRB ; aucun rpm dans les passes de métadonnées, 58 rpm dans extras, chacun au sha256 du primary.
# Sortie : ~/.cache/supply-chain-poc/14/j3/reseau-<étape>-<horodatage>/.
# Usage (racine du dépôt) : [ACCORD='…'] [COUPURE=…] bash poc/bricks/14-snapshots-distro/j3-reposync-reseau.sh <banc|banc_reprise|banc_signature_baseos|compte|extras|metadonnees|baseos> > poc/bricks/14-snapshots-distro/resultats/j3-reposync-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
LOCAL=$HOME/.cache/supply-chain-poc/05/m1b-repro3-20261118T201556Z/racine/m/depot
BASEOS05=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd/repodata   # repomd fa6d5054… et .asc (la lecture de 08:35 n'a pas tiré le .asc de BaseOS)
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

synchro() { # $1 = sortie, $2 = nom du dépôt, $3 = baseurl, $4 = réseau (oui|non), $5 = repo_gpgcheck, $6 = métadonnées seules (oui|non), $7 = source montée sur /mnt (ou vide), $8 = durée maximale en secondes (facultatif : baseos)
  local O=$1 n=$2 u=$3 net=$4 rg=$5 ms=$6 src=$7 rc=0 t0 ex="" garde="" tm=()
  mkdir -p "$O/haut" "$O/travail" "$O/racine"
  cp /etc/ssl/certs/ca-certificates.crt "$O/ca.crt"
  printf '[%s]\nname=%s\nbaseurl=%s\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=%s\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\nsslcacert=/srv/ca.crt\nsslverify=1\n' "$n" "$n" "$u" "$rg" > "$O/$n.repo"
  [ "$ms" = oui ] && ex="--setopt=$n.excludepkgs=*"
  local un=(--map-auto --map-root-user --mount --pid --fork)
  [ -n "${8:-}" ] && { tm=(timeout "$8"); un+=(--kill-child); }
  if [ "$net" = non ]; then
    un+=(--net)
    garde="i=\$(awk 'NR > 2 {sub(\":\", \"\", \$1); print \$1}' /proc/self/net/dev | tr '\n' ' '); echo \"interfaces de l'espace de noms : \$i\"; [ \"\$i\" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent, arrêt avant dnf'; exit 97; } &&"
  else
    garde="echo \"interfaces de l'espace de noms : \$(awk 'NR > 2' /proc/self/net/dev | wc -l)\" &&"
  fi
  t0=$(date +%s)
  "${tm[@]}" unshare "${un[@]}" sh -c "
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
  " >> "$O/reposync.out" 2>&1 || rc=$?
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

signature_ok() { # $1 = repodata copié, $2 = nom (extras97…), $3 = libellé, $4 = .asc de référence (défaut : celui lu à 08:35) ; condition 1
  local s a r=${4:-$M97/$2/repomd.xml.asc}
  [ -s "$1/repomd.xml.asc" ] || { ko "$3 : condition 1, repomd.xml.asc absent de la copie"; return 0; }
  a=$(grep -E "^$2 : repomd.xml sha256 " "$H97" | awk '{print $NF}')
  s=$(sha256sum "$1/repomd.xml" | cut -c1-64)
  [ "$s" = "$a" ] && ok "$3 : repomd.xml égal au relevé du 17/11 ($s)" || ko "$3 : repomd.xml $s, relevé du 17/11 $a"
  s=$({ gpgv --status-fd 1 --keyring "$K/rocky.gpg" "$1/repomd.xml.asc" "$1/repomd.xml" 2>/dev/null || true; } | awk '$2 == "VALIDSIG" {print $3}')
  [ "$s" = "$SIGNATAIRE" ] && ok "$3 : repomd.xml.asc valide (VALIDSIG $s)" || ko "$3 : repomd.xml.asc non valide ($s)"
  [ -s "$r" ] || { ko "$3 : .asc de référence absent ($(court "$r"))"; return 0; }
  cmp -s "$1/repomd.xml.asc" "$r" && ok "$3 : repomd.xml.asc identique à la référence ($(court "$r"))" || ko "$3 : repomd.xml.asc différent de la référence ($(court "$r"))"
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

releve() { # $1 = copie, $2 = fichier de relevé : chemin, inode, date (ns), taille
  (cd "$1" && find . -type f -printf '%P\t%i\t%T@\t%s\n' | sort) > "$2"
}

reprise() { # $1 = sortie, $2 = nom, $3 = baseurl, $4 = réseau (oui|non), $5 = coupure (s), $6 = rpm attendus, $7 = source montée (ou vide), $8 = repo_gpgcheck ; pose COUPEE
  local O=$1 n=$2 t0 t1 t2
  echo "## passe 1, coupée à $5 s"
  t0=$(date +%s.%N)
  synchro "$O" "$n" "$3" "$4" "$8" non "$7" "$5"
  t1=$(date +%s.%N)
  echo "passe 1 : code $RC (124 = coupée par timeout) en $(python3 -I -c 'import sys; print(f"{float(sys.argv[2]) - float(sys.argv[1]):.1f}".replace(".", ","))' "$t0" "$t1") s"
  COUPEE=non; [ "$RC" = 124 ] && COUPEE=oui
  mkdir -p "$O/copie/$n"; releve "$O/copie/$n" "$O/passe1.tsv"
  echo "passe 1 : $(grep -c '\.rpm' "$O/passe1.tsv" || true) rpm présents, $(awk -F'\t' '{t += $4} END {print t + 0}' "$O/passe1.tsv") octets"
  echo "## passe 2, sur la même sortie, jusqu'au bout"
  echo "--- passe 2" >> "$O/reposync.out"
  synchro "$O" "$n" "$3" "$4" "$8" non "$7" 21600
  t2=$(date +%s.%N)
  [ "$RC" = 0 ] && ok "$n : passe 2, reposync code 0" || ko "$n : passe 2, reposync code $RC"
  releve "$O/copie/$n" "$O/passe2.tsv"
  python3 -I - "$O/passe1.tsv" "$O/passe2.tsv" "$t0" "$t1" "$t2" <<'PY2'
import sys
def lire(f): return {l.split('\t')[0]: l.rstrip('\n').split('\t')[1:] for l in open(f) if l.strip()}
a, b = lire(sys.argv[1]), lire(sys.argv[2]); t0, t1, t2 = map(float, sys.argv[3:6])
garde = sum(1 for k, v in a.items() if k in b and b[k][:2] == v[:2]); reecrit = sum(1 for k, v in a.items() if k in b and b[k][:2] != v[:2])
disparu = sum(1 for k in a if k not in b); tot = sum(int(v[2]) for v in b.values())
print(f"durées : passe 2 {t2 - t1:.1f} s ; total {t2 - t0:.1f} s".replace('.', ','))
print(f"reprise : fichiers de la passe 1 gardés (même inode et même date) {garde}, réécrits {reecrit}, disparus {disparu}")
print(f"copie finale : {len(b)} fichiers, {tot} octets ; débit moyen sur les deux passes : {tot / max(t2 - t0, 0.001) / 1e6:.1f} Mo/s".replace('.', ','))
PY2
  metadonnees_ok "$O/copie/$n" "$n" non
  rpm_ok "$O/copie/$n" "$6" "$n"
  (cd "$O/copie/$n" && find . -type f | sort | xargs -d '\n' sha256sum) > "$O/manifeste.sha256"
  echo "manifeste : $(wc -l < "$O/manifeste.sha256") fichiers, sha256 $(sha256sum "$O/manifeste.sha256" | cut -c1-64)"
  echo "place : copie $(du -sb "$O/copie" | cut -f1) octets ; cache de dnf $(du -sb "$O/cache" | cut -f1) octets ; libre ensuite $(df -B1 --output=avail "$O" | tail -1) octets"
}

etape_banc_reprise() { # hors ligne : la même reprise contre le dépôt local du troisième banc de M1b (222 rpm), coupure courte
  local O
  O=$HOME/.cache/supply-chain-poc/14/j3/reseau-banc-reprise-$(date -u +%Y%m%dT%H%M%SZ)
  echo "sortie : $(court "$O")"
  reprise "$O" src file:///mnt/ non "${COUPURE:-2}" 222 "$LOCAL" 0
  [ "$COUPEE" = oui ] && ok "passe 1 coupée par timeout" || ko "passe 1 non coupée : reprise non éprouvée"
  echo "processus restants de l'espace de noms : $(pgrep -f "$O/racine" | wc -l)"
}

etape_baseos() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  cle_ball
  local O libre
  libre=$(df -B1 --output=avail "$HOME/.cache/supply-chain-poc/14" | tail -1)
  echo "place libre sous ~/.cache/supply-chain-poc/14 : $libre octets"
  [ "$libre" -ge 20000000000 ] || { ko "moins de 20 Go libres"; exit 1; }
  O=$HOME/.cache/supply-chain-poc/14/j3/reseau-baseos-$(date -u +%Y%m%dT%H%M%SZ)
  echo "sortie : $(court "$O")"
  reprise "$O" baseos "$VAULT97/BaseOS/x86_64/os/" oui "${COUPURE:-120}" 2160 "" 1
  [ "$COUPEE" = oui ] || echo "note : passe 1 finie avant la coupure, reprise non mesurée"
  signature_ok "$O/copie/baseos/repodata" baseos97 baseos "$BASEOS05/repomd.xml.asc"
}

etape_compte() {
  cle_ball
  local O n d src J3=$HOME/.cache/supply-chain-poc/14/j3
  O=$J3/reseau-compte-$(date -u +%Y%m%dT%H%M%SZ); echo "sortie : $(court "$O")"
  for n in baseos appstream crb extras; do
    case $n in
      baseos) src=${BASEOS05%/repodata} ;;
      appstream|crb) src=$(find "$J3" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)/$n/copie/$n ;;
      extras) src=$(find "$J3" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)/copie/extras ;;
    esac
    d=$O/$n; mkdir -p "$d/haut" "$d/travail" "$d/racine"
    printf '[%s]\nname=%s\nbaseurl=file:///mnt/\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\n' "$n" "$n" > "$d/$n.repo"
    unshare --map-auto --map-root-user --mount --pid --fork --net sh -c "
      i=\$(awk 'NR > 2 {sub(\":\", \"\", \$1); print \$1}' /proc/self/net/dev | tr '\n' ' '); [ \"\$i\" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
      mount -t overlay overlay -o 'lowerdir=$B,upperdir=$d/haut,workdir=$d/travail' '$d/racine' &&
      for x in null zero urandom random; do touch '$d/racine/dev/'\$x && mount --bind /dev/\$x '$d/racine/dev/'\$x; done &&
      mount -t proc proc '$d/racine/proc' &&
      mount --bind -o ro '$src' '$d/racine/mnt' &&
      mount --bind '$d' '$d/racine/srv' &&
      for x in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$d/racine/'\$x; done &&
      chroot '$d/racine' /usr/bin/dnf-3 -y --setopt=reposdir=/srv --setopt=cachedir=/srv/cache --setopt=logdir=/srv/log \
        --disablerepo='*' --enablerepo='$n' reposync --urls
    " > "$d/urls.out" 2>&1 || ko "$n : reposync --urls en échec ($(grep -m1 -i -E 'error|GARDE' "$d/urls.out" | cut -c1-120))"
    grep -E '^file:///mnt/.*\.rpm$' "$d/urls.out" | sed 's#^file:///mnt/##' | sort > "$d/urls.txt" || true
    python3 -I - "$src" "$d/urls.txt" "$n" "$repo/poc/bricks/14-snapshots-distro/resultats/j2-meta97-lecture.log" <<'PY2' || KO=1
import collections, gzip, os, sys, xml.etree.ElementTree as ET
c, u, n, mes = sys.argv[1:5]
nr = {'r': 'http://linux.duke.edu/metadata/repo'}; nc = {'c': 'http://linux.duke.edu/metadata/common'}
x = [d for d in ET.parse(os.path.join(c, 'repodata', 'repomd.xml')).getroot().findall('r:data', nr) if d.attrib['type'] == 'primary'][0]
prim = {p.find('c:location', nc).attrib['href']: p.find('c:arch', nc).text for p in ET.fromstring(gzip.decompress(open(os.path.join(c, x.find('r:location', nr).attrib['href']), 'rb').read())).findall('c:package', nc)}
urls = set(l.strip() for l in open(u) if l.strip())
attendu = int(next(l.split('\t')[2] for l in open(mes) if l.startswith(f'MESURE\t{n}97\t')))
manq = [k for k in prim if k not in urls]; hors = [k for k in urls if k not in prim]
par = collections.Counter(prim[k] for k in manq)
print(f"{n} : listés {len(urls)} ; primary {len(prim)} ; mesure de J2 {attendu} ; manquants {len(manq)} ({dict(par) or '-'}) ; hors primary {len(hors)}")
for k in manq[:5]: print(f"  manquant : {k}")
ok = len(urls) == len(prim) == attendu and not hors
print(("OK   " if ok else "KO   ") + f"{n} : compte de reposync --urls égal au primary et à la mesure de J2")
sys.exit(0 if ok else 1)
PY2
  done
}

etape_banc_signature_baseos() { # hors ligne : signature_ok de l'étape baseos jouée sur le cache BaseOS de la 05, puis sur une copie altérée
  cle_ball
  local O; O=$HOME/.cache/supply-chain-poc/14/j3/reseau-banc-sig-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$O/altere"
  echo "sortie : $(court "$O")"
  signature_ok "$BASEOS05" baseos97 "banc baseos (cache de la 05)" "$BASEOS05/repomd.xml.asc"
  cp "$BASEOS05/repomd.xml" "$BASEOS05/repomd.xml.asc" "$O/altere/"; printf ' ' >> "$O/altere/repomd.xml"
  local avant=$KO
  signature_ok "$O/altere" baseos97 "témoin altéré" "$BASEOS05/repomd.xml.asc" > "$O/altere.out"
  grep -c '^KO' "$O/altere.out" | sed 's/^/  lignes KO sur la copie altérée (attendu 2 : repomd et signature) : /'
  [ "$(grep -c '^KO' "$O/altere.out")" = 2 ] && { KO=$avant; ok "témoin altéré refusé deux fois"; } || { KO=1; echo "KO   témoin altéré"; }
}

for e in "$@"; do
  echo "# j3-reposync-reseau.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  [ "$KO" = 0 ] && echo "OK   étape $e tenue" || echo "KO   étape $e : au moins un verdict KO"
  echo "# fin $(date -u +%FT%TZ)"
  [ "$KO" = 0 ] || exit 1
done
