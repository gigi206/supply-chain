#!/usr/bin/env bash
# Brique 07d, étape 9 (rejeu de la 10 sur le deb 1.0.0-4 17cc214b), mesure à sec SUR L'HÔTE, avant toute action dans la VM :
# la racine de sbuild avec Go amont, refaite hors de la plateforme, donne-t-elle la couche de l'image de builder déclarée ?
#   1. chroot sans Go (aec1c7a9) tiré de la couche 2 de l'image de builder de la 06 (749d746c), en lecture anonyme de Zot ;
#   2. archive Go amont du cache de l'hôte : sha256 publié par go.dev (9849f4e0) et signature .asc (gpgv, clé Linux de Google) ;
#   3. ajout de Go avec les commandes de construire-builder 07d (tar -xzf, puis tar -r), sous unshare -r : en root d'un espace de
#      noms, comme le pod (sans umask à l'extraction) ;
#   4. chroot avec Go comparé à 6e91a3c7 (étape 5), puis rangé comme dans verifier_deb.py (06, contrôle 7) et comparé à la
#      couche 2 de l'image de builder 627a3614.
# Rien n'est écrit dans Zot, rien dans la VM. Dossier de travail : ~/.cache/supply-chain-poc/07d/e9-sec, vidé à la fin.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/07d-deb-go126/racine-go-sec.sh   (journal : resultats/e9-racine-sec.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
J=$h/resultats/e9-racine-sec.log
[ ! -e "$J" ] || { echo "existe déjà : $J" >&2; exit 1; }
ZOT=192.168.161.13:5000
CA=$HOME/.cache/supply-chain-poc/10/ca-poc.crt
W=$HOME/.cache/supply-chain-poc/07d/e9-sec
B06=builds/builders/sbuild-debian13@sha256:749d746cc9e1a9cfa8c80feac8ff68eae96bd6752c73ae9e46b304c38ad0c590
B07D=builds/builders/sbuild-debian13@sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e
SANS_GO=aec1c7a98b80772e032da0d54a622f6b42728069bf4cc36292c346a1e078d086
AVEC_GO=6e91a3c72bcf2c633231215b68d94799f104403db15e4e0e5a83ae8a711e7ff8
GA=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec
ASC=$HOME/.cache/supply-chain-poc/07d/asc/go1.26.11.linux-amd64.tar.gz.asc
CLE=$HOME/.cache/supply-chain-poc/07d/asc-cle/google.gpg
SOUS_CLE=0E225917414670F4442C250DFD533C07C264648F
ko=0
ok() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)"; ko=1; }; }
couche2() { oras manifest fetch --ca-file "$CA" "$ZOT/$1" | python3 -I -c 'import json,sys; c=json.load(sys.stdin)["layers"][-1]; print(c["digest"], c["size"])'; }
{
echo "# racine-go-sec.sh, $(date -u +%FT%TZ), HEAD $(git -C "$h" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
echo "$(tar --version | head -1) ; $(gzip --version | head -1) ; $(gpgv --version | head -1) ; $(oras version | head -1)"
[ ! -e "$W" ] || find ~/.cache/supply-chain-poc/07d/e9-sec -delete
mkdir -p "$W/cc/opt/sbuild" && chmod 0755 "$W/cc/opt" "$W/cc/opt/sbuild"
echo "## 1. chroot sans Go, depuis l'image de builder de la 06"
read -r d06 t06 < <(couche2 "$B06")
read -r d07 t07 < <(couche2 "$B07D")
echo "couche 2 de 749d746c : $d06 ($t06 octets) ; couche 2 de 627a3614 : $d07 ($t07 octets)"
oras blob fetch --ca-file "$CA" --output "$W/couche06.tar" "$ZOT/${B06%@*}@$d06"
ok "digest de la couche tirée (06)" "sha256:$(sha256sum < "$W/couche06.tar" | cut -c1-64)" "$d06"
tar -tvf "$W/couche06.tar" --numeric-owner --full-time | sed 's/^/  /'
tar -xf "$W/couche06.tar" -C "$W" opt/sbuild/trixie-amd64.tar
mv "$W/opt/sbuild/trixie-amd64.tar" "$W/chroot.tar" && find ~/.cache/supply-chain-poc/07d/e9-sec/opt ~/.cache/supply-chain-poc/07d/e9-sec/couche06.tar -delete
ok "chroot sans Go" "$(sha256sum < "$W/chroot.tar" | cut -c1-64)" "$SANS_GO"
echo "## 2. archive Go amont (cache de l'hôte)"
ok "sha256 de l'archive (go.dev)" "$(sha256sum < "$GA" | cut -c1-64)" "$GO_SHA"
echo "taille : $(stat -c %s "$GA") octets"
ok "signature .asc (gpgv, clé Linux de Google)" \
  "$(gpgv --keyring "$CLE" --status-fd 1 "$ASC" "$GA" 2>/dev/null | awk '$2 == "VALIDSIG" {print $3}')" "$SOUS_CLE"
echo "## 3. ajout de Go, commandes de construire-builder 07d, sous unshare -r"
unshare -r bash -s "$W" "$GA" <<'EOS'
set -euo pipefail
cd "$1"
echo "dans l'espace de noms : uid $(id -u), umask $(umask)"
mkdir -p arbre-go/usr/local
tar -xzf "$2" -C arbre-go/usr/local
tar -C arbre-go --owner=0 --group=0 --numeric-owner --sort=name --mtime=@0 -rf chroot.tar ./usr/local/go
echo "$(arbre-go/usr/local/go/bin/go version)"
EOS
chmod -R u+w "$W/arbre-go" && find ~/.cache/supply-chain-poc/07d/e9-sec/arbre-go -delete
ok "chroot avec Go (étape 5 : 6e91a3c7)" "$(sha256sum < "$W/chroot.tar" | cut -c1-64)" "$AVEC_GO"
echo "taille : $(stat -c %s "$W/chroot.tar") octets ; membres sous usr/local/go : $(tar -tf "$W/chroot.tar" | grep -c '^\./usr/local/go' || true)"
echo "## 4. rangé comme dans verifier_deb.py (06), comparé à la couche 2 de 627a3614"
mv "$W/chroot.tar" "$W/cc/opt/sbuild/trixie-amd64.tar" && chmod 0644 "$W/cc/opt/sbuild/trixie-amd64.tar"
dc=$(tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 \
  --owner=0 --group=0 --numeric-owner -C "$W/cc" -cf - opt | sha256sum | cut -c1-64)
ok "couche du chroot avec Go" "sha256:$dc" "$d07"
find ~/.cache/supply-chain-poc/07d/e9-sec -delete
echo "dossier de travail vidé : $(test -e "$W" && echo NON || echo oui)"
[ $ko = 0 ] && echo "bilan : tout OK" || echo "bilan : au moins un KO"
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
