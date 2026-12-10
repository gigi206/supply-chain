#!/usr/bin/env bash
# Brique 16, Debian 12, RV, envoi 2 : corps de l'étape racine, exécuté DANS sc-replay en compte replay, SANS sudo, par
# d12-rv-envoi2.sh (ssh, bash -s). Modèle : etape_racine de poc/bricks/07d-deb-go126/rejeu-go-4.sh (lignes 104 à 157), noms
# bookworm. Arguments : nom de l'archive Go, son sha256, empreintes de la clé de Google (séparées par des virgules), sha256 du
# chroot sans Go, sha256 du chroot avec Go, digest de la couche du chroot (sha256:…). L'archive, son .asc et google.asc sont
# dans /home/replay/d12rv/racine/racine.tar (scp de l'hôte). Sort avant toute copie si le chroot sans Go diffère.
# Écritures : /home/replay/d12rv/bookworm-amd64-go.tar ; /home/replay/d12rv/racine effacé à la fin. Aucun réseau.
set -uo pipefail
export LC_ALL=C
umask 022
ko=0
ok() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu : $3)"; ko=1; fi; }
D=/home/replay/d12rv
trap 'chmod -R u+w /home/replay/d12rv/racine 2> /dev/null; rm -rf -- /home/replay/d12rv/racine' EXIT
cd "$D/racine" && tar -xf racine.tar && rm racine.tar || { echo "KO   racine.tar illisible"; exit 1; }
echo "$(tar --version | head -1) ; $(gzip --version | head -1) ; $(sqv --version 2>&1 | head -1) ; compte $(id -un)"
echo "## chroot sans Go (envoi 2, étape chroot)"
ok "chroot sans Go" "$(sha256sum < "$D/bookworm-amd64.tar" | cut -c1-64)" "$4"
[ $ko = 0 ] || { echo "bilan : chroot sans Go différent, racine non construite"; exit 1; }
echo "## archive Go amont, vérifiée dans la VM"
ok "sha256 (publié par go.dev)" "$(sha256sum < "$1" | cut -c1-64)" "$2"
s=$(sqv --keyring google.asc --signature-file "$1.asc" "$1" 2>&1); r=$?
echo "sqv : code $r ; sortie : $(echo "$s" | paste -sd' ')"
e=0; for f in ${3//,/ }; do grep -qx "$f" <<< "$s" && e=1; done
if [ $r = 0 ] && [ $e = 1 ]; then echo "OK   signature .asc acceptée par sqv, empreinte de la clé de Google"; else echo "KO   signature .asc"; ko=1; fi
[ $ko = 0 ] || { echo "bilan : archive refusée, racine non construite"; exit 1; }
[ ! -e "$D/bookworm-amd64-go.tar" ] || { echo "REFUS : $D/bookworm-amd64-go.tar existe déjà"; exit 1; }
cp "$D/bookworm-amd64.tar" "$D/bookworm-amd64-go.tar"
echo "## ajout de Go, commandes de la plateforme, sous unshare -r"
unshare -r bash -s "$D/racine" "$1" "$D/bookworm-amd64-go.tar" <<'EOI'
set -euo pipefail
cd "$1"
echo "dans l'espace de noms : uid $(id -u), umask $(umask)"
mkdir -p arbre-go/usr/local
tar -xzf "$2" -C arbre-go/usr/local
tar -C arbre-go --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf "$3" ./usr/local/go
echo "$(arbre-go/usr/local/go/bin/go version)"
EOI
[ $? = 0 ] || { echo "KO   ajout de Go"; ko=1; }
chmod 0644 "$D/bookworm-amd64-go.tar"
ok "chroot avec Go" "$(sha256sum < "$D/bookworm-amd64-go.tar" | cut -c1-64)" "$5"
echo "taille : $(stat -c %s "$D/bookworm-amd64-go.tar") octets"
echo "## rangé comme dans la tâche de la plateforme, comparé à la couche du chroot de sbuild-debian12@5b257f00"
mkdir -p "$D/racine/cc/opt/sbuild" && chmod 0755 "$D/racine/cc/opt" "$D/racine/cc/opt/sbuild"
cp "$D/bookworm-amd64-go.tar" "$D/racine/cc/opt/sbuild/bookworm-amd64.tar" && chmod 0644 "$D/racine/cc/opt/sbuild/bookworm-amd64.tar"
ok "couche du chroot avec Go" "sha256:$(tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 \
  --owner=0 --group=0 --numeric-owner -C "$D/racine/cc" -cf - opt | sha256sum | cut -c1-64)" "$6"
chmod -R u+w /home/replay/d12rv/racine && rm -rf -- /home/replay/d12rv/racine
echo "gardés : $(ls -A "$D" | paste -sd' ') ; disque libre : $(df -BM --output=avail "$D" | tail -1)"
if [ $ko = 0 ]; then echo "bilan : tout OK"; else echo "bilan : au moins un KO"; exit 1; fi
