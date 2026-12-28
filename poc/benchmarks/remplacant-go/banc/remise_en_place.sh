#!/usr/bin/env bash
# Remise en place des entrées de l'hôte perdues, lues par le rejeu de zéro (08-trust-plane/rejeu.sh). Cadrage, sources et
# prédictions : cadrage-remise-en-place.md. Rien n'est écrasé : un fichier présent et différent arrête l'étape.
# Usage (racine du dépôt) : mise exec -- bash poc/benchmarks/remplacant-go/banc/remise_en_place.sh <étape>…
#   controle  lecture seule : toutes les entrées ; code 0 seulement si elles sont présentes et conformes
#   hote      app-layout, trois arbres de la 03, layout de M4a, banc-digest, racines Nix ; ni VM ni réseau
#   zot       graine : lecture anonyme de Zot (VM allumées), en-têtes d'abord ; EN DERNIER, refusée tant que A est incomplet :
#             sans la graine, rejeu.sh s'arrête avant de démonter les VM ; avec elle seule, il s'arrêterait après
#   amont     image Debian (cloud.debian.org) et archives de Cilium (quay.io) : téléchargements
#   secrets   mots de passe neufs de « proprietaire » et de poc-vex, ligne htpasswd ; jamais affichés ; sans effet sur le cluster
# Écrire dans le vrai cache exige ACCORD=<réponse du propriétaire>. BASE=<dossier> : cache jetable ; là seulement, REG, CA,
# SRC, GRAINE, SIG, ATT, DEB_*, CIL_* et CILIUM_DIR peuvent être remplacés (répétition).
set -euo pipefail
export LC_ALL=C
VRAI=$HOME/.cache/supply-chain-poc
BASE=${BASE:-$VRAI}
PRINC=${PRINC:-claude/focused-fermi-ul5y20}
repo=$(git rev-parse --show-toplevel)
if [ "$(realpath -m "$BASE")" = "$(realpath -m "$VRAI")" ]; then
  BASE=$VRAI; reel=1; unset SRC REG CA GRAINE SIG ATT DEB_URL DEB_SHA512 PROTO CILIUM_DIR CIL_CHART CIL_AGENT CIL_OP
else reel=0; fi
SRC=${SRC:-$VRAI/08/travail}   # copies trouvées sur l'hôte ; vm.sh detruire les efface

APP=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7                     # APP_REF de voie-d.sh
A_SRC=24e5e080c90471d67a7e745035b3dbb00c9e975ac21514b3e641cb31217f70b0                   # ARBRE_SRC, ARBRE_DIST, ARBRE_DEPS
A_DIST=f6e8170f1a1a04b589d7a30e07c1effb99973bb6625c4457df435c3c1710910a
A_DEPS=51ccd0964bea8a2065dfda803dad14b5c6246ad712c55bbccc1005c54cd7b10b
M4A=41c639b7f0f283cb245c61b315cc6f7842a00dc5d7a6819d5b96d08b3db3a5b8                     # M4A_MANIFESTE de m5b-rejeu.sh
BD_O=sha256:70f8c41245321494bb48ebc423514c72659dfb0f6cbeb8f6d797a41ebaf472ae             # m1b-pipeline.sh
BD_B=sha256:6de899ac5da41852c5d8518abdb3785eabf41a379bd267ae61bb4db4e8dae6f3
GRAINE=${GRAINE:-627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e}       # rejeu-bloc.sh
SIG=${SIG:-c940f8099b2b3159b4eac938e184335e3610afac304a90534ce9ec0a46fb2467}               # manifestes .sig et .att : c1-graine.log de la 16
ATT=${ATT:-dd970e4bb84fb295c88535d54574e02748ba75cbcc3299a3c10eff4ed98f80f8}
REG=${REG:-192.168.161.13:5000}; CA=${CA:-$VRAI/08/pki/ca-poc.crt}
DEB_IMG=debian-13-generic-amd64-20261026-2643.qcow2                                       # preparer.sh, vm.sh
DEB_URL=${DEB_URL:-https://cloud.debian.org/images/cloud/trixie/20261026-2643}
DEB_SHA512=${DEB_SHA512:-5bd891c6e62d01639f52a5587b72a4607421e445732214be787dba6043cf9797a6ff90bed982aada6a6c7e619f1f956d961c4fad76757171abd607920aac098a}
CIL_CHART=${CIL_CHART:-505abff8385811df1a949776fc42e9f10697989a332acc86d6e8933efcb855ed}                # CHART_TGZ de cilium.sh
CIL_AGENT=${CIL_AGENT:-7d5d82c892510d7c17251c207259d4822c9f71c5613d3cab74a32ddd091f2b37}                # cilium-telecharger.log
CIL_OP=${CIL_OP:-01fbcd5456b4bb5d83408d82447f552fa9e5d96fd44a710269514bf5bf742c2e}

LAY=$BASE/w/b04-1.26.11/app-layout; B03=$BASE/w/b03; E05=$BASE/05/rejeu-entrees
OCI=$BASE/08/telechargements/oci/graines/builds/builders/sbuild-debian13
DEB=$BASE/08/telechargements/debian; CIL=$BASE/08/telechargements/cilium; S7=$BASE/07a/secrets; F2=$BASE/03/f2
tmp=$(mktemp -d -p "$(dirname "$VRAI")" remise.XXXXXX)
trap 'chmod -R u+w -- "$tmp"; rm -r -f --one-file-system -- "$tmp"' EXIT
ko=0
ok() { echo "OK   $*"; }
non() { echo "KO   $*"; ko=$((ko + 1)); }
arret() { echo "ARRÊT $*" >&2; exit 1; }
juge() { if [ "$2" = "$3" ]; then ok "$1 : ${2:0:23}"; else non "$1 : ${2:-absent} (attendu ${3:0:23})"; fi; }
sha() { [ ! -f "$1" ] || sha256sum < "$1" | cut -c1-64; }
accord() { [ "$reel" = 0 ] || [ -n "${ACCORD:-}" ] || arret "écriture dans le vrai cache sans ACCORD : rien n'est écrit"; }
git -C "$repo" show "$PRINC:poc/bricks/08-trust-plane/commun.sh" | sed -n '/^arbre() {/,/^}/p' > "$tmp/arbre.sh"
. "$tmp/arbre.sh"
declare -F arbre > /dev/null || arret "fonction arbre() introuvable dans commun.sh ($PRINC)"

layout() { # disposition digest [début du .sig, début du .att] : manifeste, configuration, couches, oci-layout, index
  python3 -I - "$@" <<'P'
import hashlib, json, os, sys
o, d = sys.argv[1], sys.argv[2]
def blob(x, taille=None):
    p = f"{o}/blobs/sha256/{x}"
    if not os.path.isfile(p): sys.exit(f"blob {x[:12]} absent")
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
    if h.hexdigest() != x: sys.exit(f"blob {x[:12]} altéré")
    if taille is not None and os.path.getsize(p) != taille: sys.exit(f"blob {x[:12]} : taille")
    return p
def manifeste(x):
    m = json.load(open(blob(x)))
    for y in [m["config"]] + m["layers"]: blob(y["digest"][7:], y["size"])
manifeste(d)
try: assert json.load(open(f"{o}/oci-layout"))["imageLayoutVersion"] == "1.0.0"
except Exception: sys.exit("oci-layout absent ou différent")
try: idx = json.load(open(f"{o}/index.json"))["manifests"]
except Exception: sys.exit("index.json absent ou illisible")
if not any(e["digest"] == "sha256:" + d for e in idx): sys.exit("index.json ne cite pas le manifeste")
noms = {(e.get("annotations") or {}).get("org.opencontainers.image.ref.name"): e["digest"][7:] for e in idx}
for ext, debut in zip(("sig", "att"), sys.argv[3:5]):
    x = noms.get(f"sha256-{d}.{ext}")
    if not x: sys.exit(f".{ext} absent de index.json")
    if not x.startswith(debut): sys.exit(f".{ext} : {x[:12]}")
    manifeste(x)
print("conforme")
P
}
etat_layout() { layout "$@" 2>&1 | tail -1 || true; }
arbre_src() { # canon/source et web/dist, assemblés comme voie-d.sh compiler (umask 022)
  local t; t=$(mktemp -d -p "$tmp")
  ( umask 022; mkdir "$t/s"; cd "$B03/canon/source" 2> /dev/null && tar --exclude=./.git --exclude=./web/node_modules -cf - . | tar -xf - -C "$t/s"
    [ ! -d "$B03/build-apres/web/dist" ] || { mkdir -p "$t/s/web"; cp -a "$B03/build-apres/web/dist" "$t/s/web/"; }
    arbre "$t/s" )
}
arbre_de() { [ ! -d "$1" ] || arbre "$1"; }
valeur() { [ ! -f "$1" ] || cat "$1"; }

controle_a() {
  echo "## A. lues après le démontage, contrôlées par rien d'autre"
  juge "image Debian (sha512)" "$([ ! -f "$DEB/$DEB_IMG" ] || sha512sum < "$DEB/$DEB_IMG" | cut -c1-128)" "$DEB_SHA512"
  juge "Cilium, chart" "$(sha "$CIL/cilium-1.20.4.tgz")" "$CIL_CHART"
  juge "Cilium, archive de l'agent" "$(sha "$CIL/cilium-amd64.tar")" "$CIL_AGENT"
  juge "Cilium, archive de l'opérateur" "$(sha "$CIL/operator-generic-amd64.tar")" "$CIL_OP"
  juge "Cilium, sums.txt (trois lignes vérifiées)" "$( (cd "$CIL" 2> /dev/null && sha256sum -c sums.txt 2> /dev/null | grep -c ': OK$') || true)" 3
  juge "sample-app, app-layout" "$(etat_layout "$LAY" "$APP")" conforme
  juge "03, canon/deps (arbre)" "$(arbre_de "$B03/canon/deps")" "$A_DEPS"
  juge "03, build-apres/web/dist (arbre)" "$(arbre_de "$B03/build-apres/web/dist")" "$A_DIST"
  juge "03, canon/source avec web/dist (arbre)" "$(arbre_src)" "$A_SRC"
  juge "mot de passe de « proprietaire » (présent, 0600)" "$([ ! -s "$S7/openbao-proprietaire.password" ] || stat -c %a "$S7/openbao-proprietaire.password")" 600
}
etape_controle() {
  ko=0; controle_a
  echo "## B. contrôlées aussi par le rejeu, avant le démontage"
  juge "graine, .sig et .att" "$(etat_layout "$OCI" "$GRAINE" "$SIG" "$ATT")" conforme
  juge "layout de M4a" "$(etat_layout "$E05/m4a-05/layout-1" "$M4A")" conforme
  juge "banc-digest-o" "$(valeur "$E05/m1bt-20-05/banc-digest-o")" "$BD_O"
  juge "banc-digest-b" "$(valeur "$E05/m1bt-20-05/banc-digest-b")" "$BD_B"
  echo "## C. utiles"
  juge "image d'outils de F2, chemins Nix présents dans le magasin" "$(while read -r p; do [ ! -e "$p" ] || echo x; done < "$VRAI/03/f2/cloture.txt" | wc -l)" 45
  juge "racines Nix de F2" "$(for n in python313 gitMinimal cacert; do [ ! -e "$F2/racines/$n" ] || echo x; done | wc -l)" 3
  juge "ligne htpasswd de poc-vex" "$(grep -cxE 'poc-vex:\$2b\$12\$[./A-Za-z0-9]{53}' "$S7/zot-poc-vex.htpasswd" 2> /dev/null || true)" 1
  echo "bilan : $ko entrée(s) absente(s) ou différente(s)"
  [ "$ko" = 0 ]
}

completer() { # source destination : copie seulement ce qui manque ; un fichier présent et différent arrête, avant toute copie
  local s=$1 d=$2 f n=0
  while IFS= read -r -d '' f; do
    [ ! -e "$d/$f" ] && [ ! -L "$d/$f" ] || { [ -f "$d/$f" ] && cmp -s "$s/$f" "$d/$f"; } || arret "présent et différent, non écrasé : ${d/#$HOME/\~}/$f"
  done < <(cd "$s" && find . -type f -printf '%P\0')
  while IFS= read -r -d '' f; do
    [ -e "$d/$f" ] || { mkdir -p "$d/$f"; chmod --reference="$s/$f" "$d/$f"; }
  done < <(cd "$s" && find . -type d -printf '%P\0')
  while IFS= read -r -d '' f; do
    [ ! -e "$d/$f" ] || continue
    cp -p "$s/$f" "$d/$f"; n=$((n + 1))
  done < <(cd "$s" && find . -type f -printf '%P\0')
  echo "     ${d/#$HOME/\~} : $n fichier(s) remis"
}
ecrire() { # valeur fichier, sans saut de ligne final
  if [ -e "$2" ]; then [ "$(cat "$2")" = "$1" ] || arret "présent et différent, non écrasé : ${2##*/}"
  else printf '%s' "$1" > "$2"; fi
}

etape_hote() {
  local x v=$SRC/voie-d/entrees p n
  accord
  echo "## sources, contrôlées avant toute écriture"
  ko=0
  juge "app-layout" "$(etat_layout "$SRC/buildkit/app-layout" "$APP")" conforme
  juge "canon/deps" "$(arbre_de "$v/deps")" "$A_DEPS"
  juge "web/dist" "$(arbre_de "$v/src/web/dist")" "$A_DIST"
  juge "sources avec web/dist" "$(arbre_de "$v/src")" "$A_SRC"
  juge "M4a" "$(etat_layout "$SRC/m5b-8-artefact-05/layout-temoin" "$M4A")" conforme
  [ "$ko" = 0 ] || arret "source absente ou altérée : rien n'est écrit"
  mkdir -p "$tmp/app" "$tmp/src" "$tmp/m4a"
  for x in app:buildkit/app-layout m4a:m5b-8-artefact-05/layout-temoin; do   # sans index.json : celui du cache est gardé
    cp -R "$SRC/${x#*:}/blobs" "$SRC/${x#*:}/oci-layout" "$tmp/${x%%:*}/"
  done
  [ -e "$LAY/index.json" ] || cp "$SRC/buildkit/app-layout/index.json" "$tmp/app/"
  [ -e "$E05/m4a-05/layout-1/index.json" ] || arret "index.json de M4a absent : son étiquette « m4a » n'est pas dans la copie"
  cp -a "$v/src/." "$tmp/src/"; rm -r -- "$tmp/src/web/dist"
  echo "## remise"
  mkdir -p "$LAY" "$B03/canon/source" "$B03/canon/deps" "$B03/build-apres/web/dist" "$E05/m1bt-20-05"
  completer "$tmp/app" "$LAY"
  completer "$v/deps" "$B03/canon/deps"
  completer "$tmp/src" "$B03/canon/source"
  completer "$v/src/web/dist" "$B03/build-apres/web/dist"
  chmod --reference="$v/deps" "$B03/canon/deps"; chmod --reference="$v/src/web/dist" "$B03/build-apres/web/dist"   # modes comptés par arbre()
  completer "$tmp/m4a" "$E05/m4a-05/layout-1"
  ecrire "$BD_O" "$E05/m1bt-20-05/banc-digest-o"; ecrire "$BD_B" "$E05/m1bt-20-05/banc-digest-b"
  echo "## racines Nix de l'image d'outils de F2 (protègent du ramasse-miettes)"
  mkdir -p "$F2/racines"
  for x in python313:python3-3 gitMinimal:git-minimal cacert:nss-cacert; do
    p=$(grep -E "^/nix/store/[a-z0-9]{32}-${x#*:}[0-9.-]*\$" "$VRAI/03/f2/cloture.txt" || true); n=${x%%:*}
    [ "$(wc -l <<< "$p")" = 1 ] && [ -e "$p" ] || arret "chemin Nix de $n introuvable ou ambigu"
    if [ -e "$F2/racines/$n" ]; then juge "racine $n" "$(readlink -f "$F2/racines/$n")" "$p"
    else nix-store --add-root "$F2/racines/$n" --realise "$p" > /dev/null && ok "racine $n : ${p#/nix/store/}"; fi
  done
  echo "## relecture"
  juge "app-layout" "$(etat_layout "$LAY" "$APP")" conforme
  juge "canon/deps" "$(arbre_de "$B03/canon/deps")" "$A_DEPS"
  juge "web/dist" "$(arbre_de "$B03/build-apres/web/dist")" "$A_DIST"
  juge "sources avec web/dist" "$(arbre_src)" "$A_SRC"
  juge "M4a" "$(etat_layout "$E05/m4a-05/layout-1" "$M4A")" conforme
  [ "$ko" = 0 ]
}

etape_zot() {
  local d c e t=$OCI.partiel src=
  accord; ko=0
  if [ -e "$OCI" ]; then juge "graine déjà présente, relue" "$(etat_layout "$OCI" "$GRAINE" "$SIG" "$ATT")" conforme; [ "$ko" = 0 ]; return; fi
  controle_a   # la graine absente est ce qui empêche rejeu.sh de démonter les VM : elle se remet en dernier
  [ "$ko" = 0 ] || arret "$ko entrée(s) de A manquante(s) : la graine se remet en dernier, rien n'est écrit"
  [ ! -e "$t" ] || arret "reste d'un passage arrêté, à regarder : ${t/#$HOME/\~}"
  mkdir -p "$tmp/vide"; export DOCKER_CONFIG=$tmp/vide   # aucun identifiant : lecture anonyme
  export NO_PROXY=${REG%%:*} no_proxy=${REG%%:*} HTTPS_PROXY=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9   # rien d'autre que Zot n'est joignable
  c=$(curl -sS --cacert "$CA" --max-time 20 -o /dev/null -w '%{http_code}' "https://$REG/v2/" 2>&1) || arret "Zot injoignable ($REG) : ${c//$'\n'/ } ; cela ne dit rien de la graine ; rien n'est écrit"
  echo "## en-têtes (rien n'est copié avant)"
  for d in plateforme/graines/sbuild-debian13 builds/builders/sbuild-debian13; do
    c=
    for e in "sha256:$GRAINE" "sha256-$GRAINE.sig" "sha256-$GRAINE.att"; do
      c="$c $(curl -sS -I --cacert "$CA" --max-time 20 -o /dev/null -w '%{http_code}' -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG/v2/$d/manifests/$e" 2> /dev/null || true)"
    done
    echo "     $d :$c"
    if [ -z "$src" ] && [ "$c" = " 200 200 200" ]; then src=$d; fi
  done
  [ -n "$src" ] || arret "Zot répond, mais aucun dépôt ne sert la graine, .sig et .att (codes ci-dessus) : rien n'est écrit ; aucun repli décidé"
  mkdir -p "$(dirname "$OCI")"
  if oras cp --no-tty --from-ca-file "$CA" "$REG/$src@sha256:$GRAINE" --to-oci-layout "$t@sha256:$GRAINE" > /dev/null \
    && oras cp --no-tty --from-ca-file "$CA" "$REG/$src:sha256-$GRAINE.sig" --to-oci-layout "$t:sha256-$GRAINE.sig" > /dev/null \
    && oras cp --no-tty --from-ca-file "$CA" "$REG/$src:sha256-$GRAINE.att" --to-oci-layout "$t:sha256-$GRAINE.att" > /dev/null \
    && [ "$(etat_layout "$t" "$GRAINE" "$SIG" "$ATT")" = conforme ]; then
    mv -T "$t" "$OCI"; ok "graine copiée de $src, conforme"
  else arret "copie incomplète ou différente, gardée pour lecture : ${t/#$HOME/\~}"; fi
}

etape_amont() {
  local f x d=${CILIUM_DIR:-}
  accord
  echo "## image Debian"
  mkdir -p "$DEB" "$CIL"
  if [ -e "$DEB/$DEB_IMG" ]; then
    [ "$(sha512sum < "$DEB/$DEB_IMG" | cut -c1-128)" = "$DEB_SHA512" ] || arret "image Debian présente et différente, non écrasée"
    ok "image Debian déjà présente et conforme"
  else
    f=$DEB/$DEB_IMG.partiel
    curl -fsSL --proto "${PROTO:-=https}" -o "$f" "$DEB_URL/$DEB_IMG" || { rm -f -- "$f"; arret "téléchargement de l'image Debian"; }
    if [ "$(sha512sum < "$f" | cut -c1-128)" = "$DEB_SHA512" ]; then mv -T "$f" "$DEB/$DEB_IMG"; ok "image Debian posée, sha512 conforme"
    else rm -f -- "$f"; arret "image Debian : sha512 différent, non posée"; fi
  fi
  echo "## archives de Cilium"
  if [ -z "$d" ]; then   # script de la principale, dans un clone jetable : signatures vérifiées, journaux hors de la principale
    git clone -q --shared "$repo" "$tmp/clone" && git -C "$tmp/clone" checkout -q --detach "$(git -C "$repo" rev-parse "$PRINC")"
    (cd "$tmp/clone" && CONFIANCE_DIR=$tmp/08 bash poc/bricks/08-trust-plane/cilium.sh telecharger) || arret "cilium.sh telecharger"
    d=$tmp/08/telechargements/cilium
  fi
  ko=0
  juge "chart" "$(sha "$d/cilium-1.20.4.tgz")" "$CIL_CHART"
  juge "archive de l'agent" "$(sha "$d/cilium-amd64.tar")" "$CIL_AGENT"
  juge "archive de l'opérateur" "$(sha "$d/operator-generic-amd64.tar")" "$CIL_OP"
  [ "$ko" = 0 ] || arret "archives de Cilium différentes : rien n'est posé"
  mkdir "$tmp/cil"; for x in cilium-1.20.4.tgz cilium-amd64.tar operator-generic-amd64.tar; do cp "$d/$x" "$tmp/cil/"; done
  (cd "$tmp/cil" && sha256sum cilium-amd64.tar operator-generic-amd64.tar cilium-1.20.4.tgz > sums.txt)
  completer "$tmp/cil" "$CIL"
}

etape_secrets() { # valeurs neuves : les anciennes ne se retrouvent pas ; formes de piece4-vex-zot.sh compte et de la 07b
  local b=$S7/openbao-proprietaire.password m=$S7/zot-poc-vex.password h=$S7/zot-poc-vex.htpasswd f
  accord
  for f in "$b" "$m" "$h"; do [ ! -e "$f" ] || arret "déjà présent, jamais réécrit : ${f##*/}"; done
  (umask 077; mkdir -p "$S7"
    openssl rand -base64 18 | tr -d '\n' > "$b"
    openssl rand -hex 24 | tr -d '\n' > "$m"
    printf 'poc-vex:%s\n' "$(mkpasswd -m bcrypt -R 12 -s < "$m")" > "$h")
  ko=0
  juge "proprietaire : 24 caractères, 0600" "$(grep -cxE '[A-Za-z0-9+/]{24}' "$b") $(stat -c %a "$b")" "1 600"
  juge "poc-vex : 48 hexadécimaux, 0600" "$(grep -cxE '[0-9a-f]{48}' "$m") $(stat -c %a "$m")" "1 600"
  juge "poc-vex : ligne htpasswd, 0600" "$(grep -cxE 'poc-vex:\$2b\$12\$[./A-Za-z0-9]{53}' "$h") $(stat -c %a "$h")" "1 600"
  echo "     valeurs neuves : le cluster en service garde les anciennes jusqu'au prochain rejeu"
  [ "$ko" = 0 ]
}

[ $# -gt 0 ] || { sed -n '4,13p' "$0"; exit 2; }
for e in "$@"; do case $e in controle|hote|zot|amont|secrets) ;; *) echo "étape inconnue : $e" >&2; exit 2 ;; esac; done
for e in "$@"; do
  echo "# remise_en_place.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ), cache ${BASE/#$HOME/\~}${ACCORD:+, accord : $ACCORD}"
  "etape_$e"
done
