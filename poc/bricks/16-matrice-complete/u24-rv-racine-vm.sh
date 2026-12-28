#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, RV : corps de l'étape racine, exécuté DANS sc-replay en compte replay, SANS sudo, par u24-rv-racine.sh
# (ssh, bash -s). Modèle : d12-rv-racine-vm.sh ; Node en plus, par les commandes de la tâche construire-builder (Go d'abord, puis Node).
# Arguments : archive Go, sha256, empreintes de Google (virgules) ; archive Node, sha256, sha256 de bin/node, empreinte du signataire ;
# sha256 du chroot sans Go, avec Go, avec Go et Node ; digest de la couche du chroot. Sort avant toute copie si le chroot diffère.
# Écritures : /home/replay/u24rv/noble-amd64-go-node.tar ; /home/replay/u24rv/racine effacé à la fin. Aucun réseau.
set -uo pipefail
export LC_ALL=C
umask 022
ko=0
ok() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=1; fi; }
D=/home/replay/u24rv
S=$D/noble-amd64-go-node.tar
trap 'chmod -R u+w /home/replay/u24rv/racine 2> /dev/null; rm -rf -- /home/replay/u24rv/racine' EXIT
cd "$D/racine" && tar -xf racine.tar && rm racine.tar || { echo "KO   racine.tar illisible"; exit 1; }
echo "$(tar --version | head -1) ; $(xz --version | head -1) ; $(sqv --version 2>&1 | head -1) ; compte $(id -un)"
echo "## chroot sans Go"
ok "chroot sans Go" "$(sha256sum < "$D/noble-amd64.tar" | cut -c1-64)" "$8"
[ $ko = 0 ] || { echo "bilan : chroot sans Go différent, racine non construite"; exit 1; }
echo "## archive Go, vérifiée dans la VM"
ok "Go : sha256" "$(sha256sum < "$1" | cut -c1-64)" "$2"
s=$(sqv --keyring google.asc --signature-file "$1.asc" "$1" 2>&1); r=$?
e=0; for f in ${3//,/ }; do grep -qx "$f" <<< "$s" && e=1; done
if [ $r = 0 ] && [ $e = 1 ]; then echo "OK   Go : signature acceptée par sqv, empreinte de Google"; else echo "KO   Go : signature (code $r)"; ko=1; fi
echo "## archive Node, vérifiée dans la VM"
s=$(sqv --keyring node.asc --cleartext --output sommes.txt SHASUMS256.txt.asc 2>&1); r=$?
if [ $r = 0 ] && [ "$(grep -cE '^[0-9A-F]{40}$' <<< "$s")" = 1 ] && grep -qx "$7" <<< "$s"; then echo "OK   Node : sommes signées acceptées par sqv, empreinte $7"
else echo "KO   Node : signature des sommes (code $r)"; ko=1; fi
ok "Node : sha256 dans les sommes signées" "$(awk -v a="$4" '$2 == a {print $1}' sommes.txt 2> /dev/null)" "$5"
ok "Node : sha256 de l'archive" "$(sha256sum < "$4" | cut -c1-64)" "$5"
[ $ko = 0 ] || { echo "bilan : archive refusée, racine non construite"; exit 1; }
[ ! -e "$S" ] || { echo "REFUS : $S existe déjà"; exit 1; }
cp "$D/noble-amd64.tar" "$S"
echo "## ajout de Go puis de Node, commandes de la plateforme, sous unshare -r"
unshare -r bash -s "$1" "$4" "$S" "$6" "$9" <<'EOI'
set -euo pipefail
echo "dans l'espace de noms : uid $(id -u), umask $(umask)"
mkdir -p arbre-go/usr/local
tar -xzf "$1" -C arbre-go/usr/local
tar -C arbre-go --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf "$3" ./usr/local/go
c=$(sha256sum < "$3" | cut -c1-64)
[ "$c" = "$5" ] && echo "OK   chroot avec Go : $c ; $(arbre-go/usr/local/go/bin/go version)" || { echo "KO   chroot avec Go : $c (attendu : $5)"; exit 1; }
mkdir -p node-x arbre-node/usr/local/bin
# écart avec la tâche : --no-same-owner, car l'archive de Node porte l'uid 1001, absent de l'espace de noms (EINVAL, vu au banc)
tar --no-same-owner -xJf "$2" -C node-x --wildcards 'node-v*-linux-x64/bin/node'
nb=$(find node-x -type f)
[ "$(grep -c . <<< "$nb")" = 1 ] && [ "$(sha256sum < "$nb" | cut -c1-64)" = "$4" ] || { echo "KO   bin/node différent du sha256 de la pipeline signée"; exit 1; }
cp "$nb" arbre-node/usr/local/bin/node
chmod 0755 arbre-node/usr/local/bin/node
tar -C arbre-node --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf "$3" ./usr/local/bin/node
EOI
[ $? = 0 ] || { echo "KO   ajout de Go ou de Node"; ko=1; }
chmod 0644 "$S"
ok "chroot avec Go et Node" "$(sha256sum < "$S" | cut -c1-64)" "${10}"
echo "taille : $(stat -c %s "$S") octets"
echo "## rangé comme dans l'image de build, comparé à sa couche"
mkdir -p "$D/racine/cc/opt/sbuild" && chmod 0755 "$D/racine/cc/opt" "$D/racine/cc/opt/sbuild"
cp "$S" "$D/racine/cc/opt/sbuild/noble-amd64.tar" && chmod 0644 "$D/racine/cc/opt/sbuild/noble-amd64.tar"
ok "couche du chroot" "sha256:$(tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 \
  --owner=0 --group=0 --numeric-owner -C "$D/racine/cc" -cf - opt | sha256sum | cut -c1-64)" "${11}"
chmod -R u+w /home/replay/u24rv/racine && rm -rf -- /home/replay/u24rv/racine
echo "gardés : $(ls -A "$D" | paste -sd' ') ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
if [ $ko = 0 ]; then echo "bilan : tout OK"; else echo "bilan : au moins un KO"; exit 1; fi
