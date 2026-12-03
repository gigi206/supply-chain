#!/usr/bin/env bash
# Brique 14, J3 : résolution hors ligne contre les métadonnées copiées de vault 9.7, sans accord (aucune requête réseau, rien
# d'installé). Ce n'est pas une cinquième condition de retour de Pulp : c'est la prédiction de J4.
# Dépôts, montés en lecture seule par file:// : BaseOS (cache dnf du banc m1b-boot-langue de la 05, repomd au sha256 fa6d5054…),
# AppStream et CRB (copies « métadonnées seules » du banc réseau), extras (copie complète du banc réseau). repo_gpgcheck=1.
# dnf de la racine b-all à travers une surcouche, espace de noms sans réseau (--net) et garde-fou indépendant (lo seul).
# dnf -y makecache d'abord (importe la clé de Rocky et vérifie les quatre repomd), puis -C --assumeno install sur ce cache :
# --assumeno seul refuse aussi l'import de la clé, et dnf le rapporte comme « Bad GPG signature » (constaté le 03/12).
#   1. Témoin : dnf install --assumeno protobuf-compiler dans une racine vide ; paquets de la transaction, dépôt de chacun, et
#      ceux qui sont hors de la fermeture de la 05 (m4b-liste.txt).
#   2. Modules : dnf install --assumeno nodejs ; la version retenue doit être celle de la fermeture (16.20.2-8.el9_4), ce qui montre
#      que le client lit le fichier modules copié (sans lui, la construction modulaire 22 serait la plus haute).
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-resolution.sh > poc/bricks/14-snapshots-distro/resultats/j3-resolution.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
B=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/b-all
BASEOS=$HOME/.cache/supply-chain-poc/05/m1b-boot-langue-20261119T125140Z/cache-all/baseos97-1e2155c6704ce0dd
J=$HOME/.cache/supply-chain-poc/14/j3
META=$(find "$J" -maxdepth 1 -type d -name 'reseau-meta-*' | sort | tail -1)
EXTRAS=$(find "$J" -maxdepth 1 -type d -name 'reseau-extras-*' | sort | tail -1)/copie/extras
LISTE=$repo/poc/bricks/05-rpm-mock/resultats/m4b-liste.txt
O=$J/resolution-$(date -u +%Y%m%dT%H%M%SZ)
court() { echo "~/${1#"$HOME"/}"; }
echo "# j3-resolution.sh, début $(date -u +%FT%TZ)"
echo "sortie : $(court "$O")"
[ "$(sha256sum "$BASEOS/repodata/repomd.xml" | cut -c1-64)" = fa6d50542ea30eff797235527b46f0d21b7ec4159980f64580b4797589055258 ] && echo "OK   BaseOS : repomd au sha256 fa6d5054… (relevé du 17/11)" || { echo "KO   BaseOS : repomd différent"; exit 1; }
echo "BaseOS, fichiers du cache : $(ls "$BASEOS/repodata" | sed -E 's/^[0-9a-f]{64}-//' | tr '\n' ' ')"
mkdir -p "$O/haut" "$O/travail" "$O/racine" "$O/log"
{
  printf '[main]\ngpgcheck=1\nrepo_gpgcheck=1\nreposdir=/srv/aucun\n'
  for n in baseos appstream crb extras; do
    printf '[%s]\nname=%s\nbaseurl=file:///mnt/%s/\nenabled=1\ngpgcheck=1\nrepo_gpgcheck=1\ngpgkey=file:///etc/pki/rpm-gpg/RPM-GPG-KEY-Rocky-9\n' "$n" "$n" "$n"
  done
} > "$O/dnf.conf"
resoudre() { # $1 = libellé, $2… = paquets demandés
  local l=$1; shift
  unshare --map-auto --map-root-user --mount --pid --fork --net sh -c "
    i=\$(awk 'NR > 2 {sub(\":\", \"\", \$1); print \$1}' /proc/self/net/dev | tr '\n' ' '); [ \"\$i\" = 'lo ' ] || { echo 'GARDE-FOU : réseau présent'; exit 97; }
    mount -t overlay overlay -o 'lowerdir=$B,upperdir=$O/haut,workdir=$O/travail' '$O/racine' &&
    for d in null zero urandom random; do touch '$O/racine/dev/'\$d && mount --bind /dev/\$d '$O/racine/dev/'\$d; done &&
    mount -t proc proc '$O/racine/proc' &&
    mkdir -p '$O/racine/mnt/baseos' '$O/racine/mnt/appstream' '$O/racine/mnt/crb' '$O/racine/mnt/extras' &&
    mount --bind -o ro '$BASEOS' '$O/racine/mnt/baseos' &&
    mount --bind -o ro '$META/appstream/copie/appstream' '$O/racine/mnt/appstream' &&
    mount --bind -o ro '$META/crb/copie/crb' '$O/racine/mnt/crb' &&
    mount --bind -o ro '$EXTRAS' '$O/racine/mnt/extras' &&
    mount --bind '$O' '$O/racine/srv' &&
    for d in tmp var/cache/dnf var/log var/lib/dnf; do mount -t tmpfs tmpfs '$O/racine/'\$d; done &&
    chroot '$O/racine' /usr/bin/dnf-3 -c /srv/dnf.conf --setopt=cachedir=/srv/cache-$l --setopt=logdir=/srv/log \
      --installroot=/tmp/ir --releasever=9 -y makecache &&
    echo '--- makecache tenu, résolution' &&
    chroot '$O/racine' /usr/bin/dnf-3 -c /srv/dnf.conf --setopt=cachedir=/srv/cache-$l --setopt=logdir=/srv/log \
      --installroot=/tmp/ir --releasever=9 -C --assumeno install $*
  " > "$O/$l.out" 2>&1 || true
  grep -q 'GARDE-FOU' "$O/$l.out" && { echo "KO   garde-fou : réseau présent"; exit 1; }
  echo "$l : makecache (signatures des quatre repomd vérifiées par dnf, clé importée avec -y) $(grep -q '^--- makecache tenu' "$O/$l.out" && echo tenu || echo 'EN ÉCHEC')"
  echo "$l : $(grep -c -E '^ [A-Za-z0-9_.+-]+ +(x86_64|noarch|i686) ' "$O/$l.out" || true) paquets dans la transaction"
  grep -i -E 'error|erreur|no match|aucune correspondance|Operation aborted|Opération annulée' "$O/$l.out" | head -3 | sed 's/^/  /' || true
}
echo "## 1. témoin protobuf-compiler, racine vide"
resoudre temoin protobuf-compiler
python3 -I - "$O/temoin.out" "$LISTE" <<'PY'
import re, sys
liste = open(sys.argv[2]).read()
pk = []
for l in open(sys.argv[1]):
    m = re.match(r'^ (\S+)\s+(x86_64|noarch|i686)\s+(\S+)\s+(\S+)\s', l)
    if m: pk.append(m.groups())
par = {}
for n, a, v, r in pk: par[r] = par.get(r, 0) + 1
print("  par dépôt : " + ", ".join(f"{r} {k}" for r, k in sorted(par.items())))
hors = [(n, a, v, r) for n, a, v, r in pk if f"/{n}-{v}.{a}.rpm" not in liste]
print(f"  hors de la fermeture de la 05 : {len(hors)} sur {len(pk)}")
for n, a, v, r in pk:
    if n.startswith('protobuf'): print(f"  {n}-{v}.{a} ({r})")
print("  premiers hors fermeture : " + ", ".join(f"{n}-{v} ({r})" for n, a, v, r in hors[:8]))
PY
echo "## 2. modules : nodejs"
resoudre nodejs nodejs
grep -E '^ nodejs +x86_64 ' "$O/nodejs.out" | awk '{print "  nodejs retenu : " $3 " (" $4 ")"}' || true
v=$(grep -E '^ nodejs +x86_64 ' "$O/nodejs.out" | awk '{print $3}' | head -1 || true)
[ "$v" = "1:16.20.2-8.el9_4" ] || [ "$v" = "16.20.2-8.el9_4" ] && echo "OK   nodejs résolu à la version de la fermeture : le fichier modules est appliqué" || echo "KO   nodejs résolu à « $v », pas à 16.20.2-8.el9_4"
echo "# fin $(date -u +%FT%TZ)"
