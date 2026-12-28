#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Brique 08 : entrées de l'hôte lues par le rejeu de zéro APRÈS la destruction des VM, relues AVANT elle (appelé par rejeu.sh juste
# avant « démontage », sous toutes les distributions). Lecture seule du cache. Code 0 seulement si tout est présent et conforme.
# Les empreintes sont lues dans les scripts qui les épinglent, jamais recopiées ici ; une épingle introuvable est un écart.
# Graine et M4a sont exigées dans tous les modes : la destruction efface leur autre copie (Zot, 08/travail).
# Liste tirée d'un relevé statique des scripts (28/12/2026) : un fichier que ce relevé n'a pas vu n'est pas contrôlé.
# Usage (racine du dépôt) : [DISTRO=rke2] [RESEAU=flannel] poc/bricks/08-trust-plane/entrees-hote.sh
set -uo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
b=$here/..
. "$here/distro.sh"
RESEAU=${RESEAU:-cilium}
C=$HOME/.cache/supply-chain-poc
O=${CONFIANCE_DIR:-$C/08}
B03=${B03:-$C/w/b03}
APP_LAYOUT=${APP_LAYOUT:-$C/w/b04-1.26.11/app-layout}
E05=${E05:-$C/05/rejeu-entrees}
tmp=$(mktemp -d) || exit 1
trap 'chmod -R u+w -- "$tmp"; rm -rf -- "$tmp"' EXIT
n=0; ko=0

juge() { # libellé obtenu attendu ; un attendu vide (épingle introuvable) est un écart
  n=$((n + 1))
  if [ -z "$3" ]; then echo "KO   $1 : épingle introuvable dans son script"; ko=$((ko + 1))
  elif [ "$2" = "$3" ]; then echo "OK   $1 : ${2:0:23}"
  else echo "KO   $1 : ${2:-absent} (attendu ${3:0:23})"; ko=$((ko + 1)); fi
}
epingle() { sed -nE "s/^ *$2=\"?([^\" ]+).*/\1/p" "$b/$1" 2> /dev/null | head -n 1 | sed 's/^sha256://'; }   # script NOM
sha() { [ ! -f "$1" ] || sha256sum < "$1" | cut -c1-64; }
archive() { juge "$1" "$(sha "$2")" "$3"; }   # libellé fichier attendu
sommes() { # libellé dossier lignes : sums.txt a ce nombre de lignes, toutes vérifiées
  juge "$1" "$(cd "$2" 2> /dev/null && [ -f sums.txt ] && echo "$(grep -c . sums.txt) $(sha256sum -c sums.txt 2> /dev/null | grep -c ': OK$')")" "$3 $3"
}
layout() { # disposition digest [suffixe…] : manifeste, configuration, couches, oci-layout, index ; puis les objets sha256-<digest>.<suffixe>
  [ -n "$2" ] || return 0
  python3 -I - "$@" 2>&1 <<'PY' | tail -n 1
import hashlib, json, os, sys
o, d = sys.argv[1], sys.argv[2]
def blob(x, taille=None):
    p = f"{o}/blobs/sha256/{x}"
    if not os.path.isfile(p): sys.exit(f"blob {x[:12]} absent")
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for m in iter(lambda: f.read(1 << 20), b""): h.update(m)
    if h.hexdigest() != x or taille not in (None, os.path.getsize(p)): sys.exit(f"blob {x[:12]} altéré")
    return p
def manifeste(x):
    m = json.load(open(blob(x)))
    for y in [m["config"]] + m["layers"]: blob(y["digest"][7:], y["size"])
manifeste(d)
try:
    assert json.load(open(f"{o}/oci-layout"))["imageLayoutVersion"] == "1.0.0"
    idx = json.load(open(f"{o}/index.json"))["manifests"]
except Exception: sys.exit("oci-layout ou index.json absent ou illisible")
if not any(e["digest"] == "sha256:" + d for e in idx): sys.exit("index.json ne cite pas le manifeste")
noms = {(e.get("annotations") or {}).get("org.opencontainers.image.ref.name"): e["digest"][7:] for e in idx}
for s in sys.argv[3:]:
    x = noms.get(f"sha256-{d}.{s}")
    if not x: sys.exit(f".{s} absent de index.json")
    manifeste(x)
print("conforme")
PY
}
image() { local a=$2; [ -n "$a" ] && a=conforme; juge "$1" "$(layout "${@:3}")" "$a"; }   # libellé digest arguments de layout
# shellcheck disable=SC1090  # texte extrait
. <(sed -n '/^arbre() {/,/^}/p' "$here/commun.sh")   # la fonction seule : commun.sh crée des dossiers
arbre_de() { [ ! -d "$1" ] || ! declare -F arbre > /dev/null || arbre "$1"; }
sources() { # canon/source et web/dist, assemblés comme voie-d.sh compiler
  [ -d "$B03/canon/source" ] && [ -d "$B03/build-apres/web/dist" ] || return 0
  ( umask 022; mkdir "$tmp/src"; cd "$B03/canon/source" && tar --exclude=./.git --exclude=./web/node_modules -cf - . | tar -xf - -C "$tmp/src"
    mkdir -p "$tmp/src/web"; cp -a "$B03/build-apres/web/dist" "$tmp/src/web/" ) && arbre_de "$tmp/src"
}
prive() { # fichier motif : une ligne conforme, 0600 ; la valeur n'est jamais affichée
  [ ! -f "$1" ] || echo "$(grep -cxE "$2" "$1") $(stat -c %a "$1")"
}

echo "# entrees-hote.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), DISTRO=$DISTRO, RESEAU=$RESEAU"
echo "## VM et distribution"
i=$O/telechargements/debian/$(sed -nE 's#^IMG=.*/##p' "$here/vm.sh")
juge "image Debian des VM" "$([ ! -f "$i" ] || sha512sum < "$i" | cut -c1-128)" "$(epingle 08-trust-plane/vm.sh SHA512)"
if [ "$DISTRO" = k3s ]; then
  s=08-trust-plane/k3s.sh; a=$O/telechargements/k3s
  archive "k3s, binaire" "$a/k3s" "$(epingle $s K3S_SHA)"
  archive "k3s, images" "$a/$(epingle $s K3S_IMG)" "$(epingle $s K3S_IMG_SHA)"
else
  s=08b-rke2/rke2.sh; a=$C/08b/telechargements
  archive "RKE2, archive" "$a/$(epingle $s RKE2_TGZ)" "$(epingle $s RKE2_TGZ_SHA)"
  archive "RKE2, images" "$a/$(epingle $s RKE2_IMG)" "$(epingle $s RKE2_IMG_SHA)"
  archive "RKE2, CoreDNS" "$a/$(epingle $s COREDNS).tgz" "$(epingle $s COREDNS_SHA)"
  archive "RKE2, metrics-server" "$a/$(epingle $s METRICS).tgz" "$(epingle $s METRICS_SHA)"
  archive "RKE2, manifeste de local-path" "$a/local-path-storage.yaml" "$(epingle $s LP_MANIFESTE_SHA)"
  archive "RKE2, kube-bench" "$a/$(epingle $s KB)" "$(epingle $s KB_SHA)"
  sommes "RKE2, local-path et busybox (sums.txt)" "$a" 2
fi
if [ "$RESEAU" = cilium ] || [ "$DISTRO" != k3s ]; then
  s=08-trust-plane/cilium.sh; a=$O/telechargements/cilium
  archive "Cilium, chart" "$a/cilium-$(epingle $s CILIUM_VER).tgz" "$(epingle $s CHART_TGZ)"
  sommes "Cilium, chart et deux images (sums.txt)" "$a" 3
fi
echo "## sample-app et bancs de la 03"
d=$(epingle 08-trust-plane/voie-d.sh APP_REF)
image "image de sample-app (app-layout)" "$d" "$APP_LAYOUT" "$d"
juge "03, canon/deps" "$(arbre_de "$B03/canon/deps")" "$(epingle 08-trust-plane/voie-d.sh ARBRE_DEPS)"
juge "03, web/dist" "$(arbre_de "$B03/build-apres/web/dist")" "$(epingle 08-trust-plane/voie-d.sh ARBRE_DIST)"
juge "03, sources avec web/dist" "$(sources)" "$(epingle 08-trust-plane/voie-d.sh ARBRE_SRC)"
f=$C/03/f2/cloture.txt
juge "03, chemins Nix de l'image d'outils" "$([ ! -s "$f" ] || { while read -r p; do [ -e "$p" ] || echo x; done < "$f"; } | wc -l) absent(s)$([ -s "$f" ] || echo ', liste absente')" "0 absent(s)"
echo "## observation et journalisation"
s=19-observabilite/observabilite.sh; a=$C/19/amont
v=$(epingle $s PROM_VERSION); archive "19, Prometheus" "$a/prometheus-$v.linux-amd64.tar.gz" "$(epingle $s PROM_SHA)"
v=$(epingle $s AM_VERSION); archive "19, Alertmanager" "$a/alertmanager-$v.linux-amd64.tar.gz" "$(epingle $s AM_SHA)"
s=19b-journalisation/journalisation.sh; a=$C/19b/amont
for v in LOKI ALLOY GRAFANA; do archive "19b, $v" "$a/$(epingle $s ${v}_ARCHIVE)" "$(epingle $s ${v}_SHA)"; done
echo "## comptes (valeurs jamais affichées)"
a=$C/07a/secrets
juge "OpenBao, mot de passe de proprietaire : 12 caractères ou plus, 0600" "$(prive "$a/openbao-proprietaire.password" '.{12,}')" "1 600"
juge "Zot, ligne htpasswd de poc-vex, 0600" "$(prive "$a/zot-poc-vex.htpasswd" 'poc-vex:\$2b\$12\$[./A-Za-z0-9]{53}')" "1 600"
echo "## copies uniques après la destruction"
d=$(epingle 07d-deb-go126/rejeu-bloc.sh GRAINE)
image "graine sbuild-debian13, .sig et .att" "$d" "$O/telechargements/oci/graines/builds/builders/sbuild-debian13" "$d" sig att
d=$(epingle 05-rpm-mock/m5b-rejeu.sh M4A_MANIFESTE)
image "layout de M4a" "$d" "$E05/m4a-05/layout-1" "$d"
for v in o b; do
  juge "banc-digest-$v" "$(cat "$E05/m1bt-20-05/banc-digest-$v" 2> /dev/null | sed 's/^sha256://')" "$(epingle 05-rpm-mock/m1b-pipeline.sh DIGEST_$v)"
done
echo "bilan : $n entrées contrôlées, $ko écart(s)"
[ "$ko" = 0 ]
