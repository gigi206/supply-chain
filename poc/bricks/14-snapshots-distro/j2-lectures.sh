#!/usr/bin/env bash
# Brique 14, préparation de J2, hors ligne, sans aucune requête réseau : trois lectures locales avant la question du seuil.
#   1. Taille des dépôts complets, d'après les index déjà vérifiés et restés dans le cache :
#      - vault/rocky/9.7 BaseOS (cible de mock de la 05, D2 a) : cache dnf du banc m1b-boot-langue (19/11), repomd.xml au sha256
#        fixé par la pipeline du bootstrap (m1b-builders.sh), signature gpgv avec la clé de Rocky relevée le 18/11, primary à son
#        checksum ; AppStream et CRB 9.7 ne sont pas dans le cache : AppStream 9.8 (primary vérifié le 18/11, m1b-sources.log)
#        sert d'ordre de grandeur, BaseOS 9.8 de point de comparaison ;
#      - pub/archive/epel/9.8 (outillage de M1b, « Oui 9.8 ») : repomd.xml comparé à l'ancre de m1b-builders.sh ;
#      - trixie main amd64 de l'instantané 20261105T000000Z (06, 07d) : InRelease au sha256 fixé par la pipeline signée de la 07d,
#        Packages.xz au sha256 lu dans l'InRelease (signataires vérifiés sur l'hôte par la 06 en S1, pas de trousseau Debian ici).
#      Répartition de la fermeture rpm de la 05 par dépôt (m4b-liste.txt).
#   2. EPEL figé ou non : URL admises par les tâches rpm et ancres des pipelines.
#   3. Source de TÉLÉCHARGEMENT dans les tâches de prefetch (elles tirent une liste figée, elles ne résolvent rien) : paramètre,
#      valeur fixée par une pipeline signée, ou motif écrit dans le script signé ; sortie réseau des CiliumNetworkPolicy propres.
#   4. Lieu de la RÉSOLUTION (calcul du verrou) et dépôts actifs de mock ; EPEL encore cité par les scripts du chemin en service.
#   5. Place libre : hôte (df local), sc-stockage (dernier relevé archivé, aucune connexion à la VM).
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j2-lectures.sh > poc/bricks/14-snapshots-distro/resultats/j2-lectures.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
C=$HOME/.cache/supply-chain-poc
M=$C/05/m1b-sources-20261118T195832Z
B97=$C/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd/repodata
H06=$C/06/rejeu-entrees/s1-06/hote
P05=$repo/poc/bricks/05-rpm-mock
W=$HOME/.cache/supply-chain-poc/14/j2   # trousseau gpg de travail (clé publique de Rocky seulement), gardé
mkdir -p "$W"
egal() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : attendu $3, lu $2"; exit 1; }; }
echo "# j2-lectures.sh, début $(date -u +%FT%TZ)"

echo "## 1a. vault/rocky/9.7 BaseOS complet"
a=$(grep -o -E '^DEPOTS_B="baseos97 [^ ]+ [0-9a-f]{64}' "$P05/m1b-builders.sh" | awk '{print $3}')
egal "repomd.xml de baseos97 = ancre de m1b-builders.sh" "$(sha256sum "$B97/repomd.xml" | cut -c1-64)" "$a"
echo "clé de Rocky : sha256 $(sha256sum "$M/RPM-GPG-KEY-Rocky-9" | cut -c1-64)"
gpg --homedir "$W" --batch --quiet --yes --dearmor -o "$W/rocky.gpg" "$M/RPM-GPG-KEY-Rocky-9" 2>/dev/null
gpgv --status-fd 1 --keyring "$W/rocky.gpg" "$B97/repomd.xml.asc" "$B97/repomd.xml" 2>/dev/null | awk '$2 == "VALIDSIG" {print "OK   signature de repomd.xml : VALIDSIG " $3}'
python3 -I - "$B97" "$M" <<'PY'
import gzip, hashlib, lzma, os, sys, xml.etree.ElementTree as ET
nr = {'r': 'http://linux.duke.edu/metadata/repo'}; nc = {'c': 'http://linux.duke.edu/metadata/common'}
def mesure(nom, prim_bytes):
    n = 0; t = 0; arch = {}; s64 = 0
    for p in ET.fromstring(prim_bytes).findall('c:package', nc):
        s = int(p.find('c:size', nc).attrib['package']); a = p.find('c:arch', nc).text
        n += 1; t += s; arch[a] = arch.get(a, 0) + 1
        if a in ('x86_64', 'noarch'): s64 += s
    print(f"{nom} : {n} paquets, {t} octets ({t / 1e9:.2f} Go) ; par architecture : " + ", ".join(f"{k} {v}" for k, v in sorted(arch.items())))
    print(f"  x86_64 et noarch seuls : {s64} octets ({s64 / 1e9:.2f} Go)")
    return t
b97, m = sys.argv[1], sys.argv[2]
d = [x for x in ET.parse(os.path.join(b97, 'repomd.xml')).getroot().findall('r:data', nr) if x.attrib['type'] == 'primary'][0]
f = os.path.join(b97, os.path.basename(d.find('r:location', nr).attrib['href']))
raw = open(f, 'rb').read()
ok = hashlib.sha256(raw).hexdigest() == d.find('r:checksum', nr).text
print(f"{'OK  ' if ok else 'KO  '} primary.xml.gz de baseos97 conforme au checksum du repomd")
if not ok: sys.exit(1)
t97 = mesure('vault 9.7 BaseOS', gzip.decompress(raw))
print("## 1b. vault/rocky/9.8 (AppStream, CRB et extras 9.7 absents du cache ; 9.8 n’en est pas un substitut, voir le rapport BaseOS)")
for r in ('vault98-baseos98', 'vault98-appstream98'):
    oc = [x.find('r:open-checksum', nr).text for x in ET.parse(os.path.join(m, r + '.repomd.xml')).getroot().findall('r:data', nr) if x.attrib['type'] == 'primary'][0]
    raw = open(os.path.join(m, r + '.primary.xml'), 'rb').read()
    ok = hashlib.sha256(raw).hexdigest() == oc
    print(f"{'OK  ' if ok else 'KO  '} primary de {r} conforme à l'open-checksum de son repomd")
    if not ok: sys.exit(1)
    t = mesure(r, raw)
    if r == 'vault98-baseos98': print(f"  rapport BaseOS 9.7 / BaseOS 9.8 : {t97 / t:.2f}")
print("## 1c. pub/archive/epel/9.8 (outillage de M1b)")
r = 'archive-9.8'
oc = [x.find('r:open-checksum', nr).text for x in ET.parse(os.path.join(m, r + '.repomd.xml')).getroot().findall('r:data', nr) if x.attrib['type'] == 'primary'][0]
raw = open(os.path.join(m, r + '.primary.xml'), 'rb').read()
ok = hashlib.sha256(raw).hexdigest() == oc
print(f"{'OK  ' if ok else 'KO  '} primary de {r} conforme à l'open-checksum de son repomd")
if ok: mesure('archive/epel/9.8 Everything x86_64', raw)
PY
egal "repomd.xml de archive/epel/9.8 = ancre epel9 de m1b-builders.sh" "$(sha256sum "$M/archive-9.8.repomd.xml" | cut -c1-64)" \
  "$(grep -o -E '^epel9 \$EPA [0-9a-f]{64}' "$P05/m1b-builders.sh" | awk '{print $3}')"
echo "signature de repomd.xml d'archive/epel/9.8 : $(ls "$M" | grep -c '^archive-9.8.repomd.xml.asc$' || true) fichier .asc dans le cache (README de la 05 : « non signé »)"

echo "## 1d. Debian trixie main amd64, instantané 20261105T000000Z"
i=$(grep -A1 'name: inrelease' "$repo/poc/bricks/07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml" | grep -o -E '[0-9a-f]{64}')
egal "InRelease de la 06 = valeur fixée par la pipeline signée de la 07d" "$(sha256sum "$H06/InRelease" | cut -c1-64)" "$i"
egal "Packages.xz = sha256 lu dans l'InRelease" "$(sha256sum "$H06/Packages.xz" | cut -c1-64)" \
  "$(awk '$3 == "main/binary-amd64/Packages.xz" && length($1) == 64 {print $1}' "$H06/InRelease")"
echo "InRelease : $(grep -m1 '^Date:' "$H06/InRelease") ; $(grep -m1 '^Components:' "$H06/InRelease")"
xz -dc "$H06/Packages.xz" | awk '/^Package: /{n++} /^Size: /{t+=$2} /^Architecture: all$/{a++} END {printf "trixie main binary-amd64 : %d paquets (dont %d en all), %d octets (%.2f Go)\n", n, a, t, t/1e9}'
echo "hors mesure : sources (dists/trixie/main/source), contrib, non-free, trixie-updates, trixie-security, trixie-backports"

echo "## 1e. fermetures en service, pour comparaison"
awk '{print $1}' "$P05/resultats/m4b-liste.txt" | sed -E 's|^https://dl.rockylinux.org/vault/rocky/9.7/([^/]+)/.*|\1|' | sort | uniq -c | sed 's/^/  rpm de la fermeture de la 05 par dépôt : /'
awk '{t += $3} END {print "  rpm de la fermeture de la 05 : " NR " fichiers, " t " octets"}' "$P05/resultats/m4b-liste.txt"

echo "## 2. EPEL : URL admises par les tâches rpm"
for f in builders/prefetch-racine-rpm.signee.yaml fermeture/prefetch-rpm.signee.yaml; do
  grep -n -o -E 'case \$url in https://[^)]*\)' "$P05/$f" | sed "s|^|  $f:|"
done

echo "## 3. source de téléchargement dans les tâches de prefetch (versions signées)"
grep -n -o -E 'case \$INSTANTANE in [^)]*\)' "$repo/poc/bricks/06-deb-sbuild/builder/prefetch-deb.signee.yaml" | sed 's|^|  06-deb-sbuild/builder/prefetch-deb.signee.yaml:|'
grep -n -A1 'name: instantane' "$repo/poc/bricks/07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml" | grep value | sed 's|^|  07d-deb-go126/fermetures/prefetch-deb-sample-app.signee.yaml:|'
echo "  paramètres des tâches : prefetch-racine-rpm (depots, liste, cles, cle_sup, couche) ; prefetch-rpm (source, dossier, empreinte, repomd, liste) ; prefetch-deb (instantane, inrelease, liste)"
echo "## 3b. sortie réseau des politiques propres aux tâches"
for f in poc/bricks/05-rpm-mock/politiques/prefetch-rpm-sortie.yaml poc/bricks/08c-durcissement/politiques/cilium-sortie/prefetch-deb-sortie.yaml; do
  echo "  $f : ports $(grep -o -E 'port: "[0-9]+"' "$repo/$f" | sort -u | tr -d '"' | tr '\n' ' ')"
  grep -n -E 'toCIDR(Set)?:|cidr:|except:|- [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/[0-9]+' "$repo/$f" | sed 's/^/    /'
done
echo "## 4. lieu de la résolution (calcul du verrou)"
grep -n -E '^DEPOTS97=' "$P05/s1.sh" | sed 's|^|  05-rpm-mock/s1.sh:|'
grep -n -m1 -o "étape \`verrou_derivee\` passée[^;]*; bootstrap de mock[^;]*" "$P05/README.md" | sed 's|^|  05-rpm-mock/README.md:|'
grep -n -m1 -o "étape \`verrou\` de S1 passée le [^(]*" "$P05/README.md" | sed 's|^|  05-rpm-mock/README.md:|'
echo "  lieu : pod Kata privilégié du cluster lancé par s1.sh depuis l'hôte (helper kubectl create/exec, s1.sh l.215-225), hors pipeline signée ; liste figée ensuite sous signature"
grep -n -m1 'rocky-9.tpl : dépôts actifs' "$P05/resultats/s1-derivee-banc-applique.log" | sed 's|^|  05-rpm-mock/resultats/s1-derivee-banc-applique.log:|'
grep -n -E '^dépôt \[(crb|extras)\]' "$P05/resultats/m2-releve6.log" | sed 's|^|  05-rpm-mock/resultats/m2-releve6.log:|'
echo "  résolution hors ligne déjà signée (images de M1b) :"
grep -n -o -E 'dnf-3 -y -c /m/dnf.conf' "$P05/builders/construire-racine-rpm.signee.yaml" | head -1 | sed 's|^|    05-rpm-mock/builders/construire-racine-rpm.signee.yaml:|'
grep -n -o -E 'chaque fichier de métadonnées cité par repomd.xml à son sha256' "$P05/builders/prefetch-racine-rpm.yaml" | sed 's|^|    05-rpm-mock/builders/prefetch-racine-rpm.yaml (en-tête):|'
grep -n -E '^baseurl=' "$P05/builders/bootstrap-dnf.conf" "$P05/builders/outillage-dnf.conf" | sed "s|^$repo/poc/bricks/|    |"
grep -n -m1 'Étape `verrou`\*\* (16:25:30 UTC' "$repo/poc/bricks/06-deb-sbuild/README.md" | grep -o '^[0-9]*:.*Il est égal à la fermeture de S2' | sed 's|^|  06-deb-sbuild/README.md:|'
echo "## 4b. EPEL cité par les scripts du chemin en service (rejeu de la 05, outillage de M1b)"
for f in m5b-rejeu.sh m5b-republier.sh m1b-builders.sh m1b-pipeline.sh; do
  echo "  05-rpm-mock/$f : pub/epel/9 $(grep -c -E 'pub/epel/9|EPEL9' "$P05/$f" || true) ligne(s) ; archive/epel $(grep -c 'archive/epel' "$P05/$f" || true) ligne(s)"
done
echo "## 4c. doc 00, §11"
grep -n -A3 '^\*\*Snapshots publics\*\*' "$repo/docs/00-etude-existant.md" | sed 's|^|  docs/00-etude-existant.md:|'
echo "## 5. place libre"
echo "  hôte, $(date -u +%FT%TZ) :"
df -B1 --output=target,avail / /home | tail -n +2 | awk '{printf "    %s : %d octets (%.2f Go)\n", $1, $2, $2/1e9}'
echo "  disques des VM : $(grep -o -E '^POOL_DIR=[^ ]+' "$repo/poc/bricks/08-trust-plane/vm.sh") (sur /)"
grep -n 'octets libres sur / de sc-stockage' "$repo/poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log" | tail -1 | sed 's|^|  08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log (rejeu du 01/12):|'
echo "  disque de sc-stockage : $(grep -o -E '\[sc-stockage\]=[0-9]+G' "$repo/poc/bricks/08-trust-plane/vm.sh" || echo 'taille non lue')"
echo "# fin $(date -u +%FT%TZ)"
