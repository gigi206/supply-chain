#!/usr/bin/env bash
# shellcheck disable=SC2154   # repo, here, REG, REG_HOTE, SAMPLE_APP, TETE_J2, DEPOT_BUNDLES : définis par politique.sh et commun.sh
# Brique 16, Ubuntu 24.04, S : signature OpenPGP du deb noble 9a39e898, signes et attestations de lien, scan par un CronJob neuf,
# Job de la porte, Grafana. Dérivé de d12-s.sh. Prédictions : resultats/u24-s-predictions.md (US-1 à US-14 ; VM : u24-s-vm.sh).
# Écarts avec d12-s.sh : deb lu dans le layout local du banc de D (digest publié), sans Zot ; seconde vérification d'apt dans l'image
# amont ubuntu:24.04 (gpgv) et non dans la graine trixie (sqv), disparue du cache ; âge de la base de Grype contrôlé avant toute
# écriture ; absence des dépôts de signes relevée avant publication ; CronJob à 15:00 UTC ; un seul script à la fois (verrou de la cible).
# Variantes hors git, sous ~/.cache/supply-chain-poc/16/u24-s/variantes, par remplacements comptés ; journaux sous resultats/u24-s/.
# Étapes, dans l'ordre :
#   variantes openpgp_prealables openpgp_repetition    hôte, sans réseau
#   openpgp_signer       ACCORD : clé OpenPGP du PoC, hôte, sans réseau
#   signes_banc          hôte, sans réseau (Zot et OpenBao simulés)
#   scan_sec             lectures du cluster et de Zot, --dry-run=server
#   lien_acces           ACCORD : OpenBao, secret neuf de 72 h, une signature d'essai
#   signes_construire    hôte, sans réseau
#   signes_publier       ACCORD : Zot (poc-lien), définitif ; refusé de 23:30 à 08:00 UTC
#   signes_attester      ACCORD : deux signatures « lien », Zot, définitif ; même fenêtre
#   signes_verifier      Zot en anonyme
#   scan_cible           ACCORD : CronJob créé, un Job lancé, une signature du scanner, Zot, définitif ; refusé de 09:00 à 16:59 UTC
#   porte                ACCORD : un Job de la porte
#   grafana              lectures par l'auditeur, comptes seulement, au moins 5 min après
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-s.sh <étape>…
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
. "$h/../08-trust-plane/politique.sh"   # here (08), repo, commun.sh, juger
for f in $(declare -F | awk '$3 ~ /^etape_/ {print $3}'); do unset -f "$f"; done   # seules les étapes de ce script sont appelables
export KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml
b=$repo/poc/bricks
H07D=$b/07d-deb-go126
H09=$b/09-openpgp-signing
P07=$b/07a-sbom-grype
RB=$h/resultats/u24-s                                  # journaux des variantes
TD=$HOME/.cache/supply-chain-poc/16/u24-s                  # travail (variantes, dossiers des variantes, scan)
S16=$HOME/.cache/supply-chain-poc/16/secrets-u24-s         # secret lien de S (écrit et lu par la variante, jamais par la session)
RJEU=$H07D/resultats/rejeu-bloc-go-amont-3             # clé lien du rejeu du 01/12 (clé publique, journal cle_lien)
O8=$HOME/.cache/supply-chain-poc/08
CA=$O8/pki/ca-poc.crt
GRAF=https://${REG_HOTE%:*}:3001
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")
BANC_D=$HOME/.cache/supply-chain-poc/16/u24-d/banc/image   # layout du deb publié (banc de D, UE-26 : manifeste égal à celui de Zot)
NOBLE_OCI=$HOME/.cache/supply-chain-poc/16/u24-i/oci        # image amont ubuntu:24.04, amd64 (jalon I)
# Valeurs lues dans les fichiers, jamais recopiées
NOBLE_M=$(sed -n 's/^amd64 : \(sha256:b7521181[0-9a-f]\{56\}\)$/\1/p' "$h/resultats/j1-images.log")
DEB=$(sed -n 's#^DEB=\(builds/sample-app-deb@sha256:[0-9a-f]\{64\}\) .*#\1#p' "$h/auto-amorcage/pose.sh")   # deb trixie en service
NOBLE=$(sed -n "s#^image publiée : $REG/\(builds/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/u24-d2-build.log")
NOBLE_SUJET=$(sed -n "s#^OK   UE-29 sujet : $REG/\(builds/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\)\$#\1#p" "$h/resultats/u24-d2-build.log")
read -r NOBLE_NOM NOBLE_SHA < <(sed -n -E 's/^ +deb produit : (sample-app_[^ ]+_amd64\.deb) ([0-9a-f]{64}) \(.*/\1 \2/p' "$h/resultats/u24-d2-build.log")
DEB_SHA_TRIXIE=$(sed -n 's/^DEB_SHA=\([0-9a-f]\{64\}\)$/\1/p' "$H07D/openpgp-go-4.sh")
SPKI=$(sed -n -E 's/.*clé publique exportée : .* SPKI sha256 ([0-9a-f]{64})\)$/\1/p' "$RJEU/openbao-lien-go-cle_lien.log")
NOM_NOBLE=sample-app-ubuntu2404
CRON=scan-sample-app-ubuntu2404
CRON_TRIXIE=scan-sample-app-deb
CRON_BOOKWORM=scan-sample-app-deb12
HORAIRE='0 15 * * *'         # après la fenêtre du deb bookworm (13:15, fin au plus tard 14:45)
JOB=s-16-u24-manuel
DEPOT_SCAN=builds/scan/sample-app-ubuntu2404
PREDICAT_SCAN=https://supply-chain.example/scan/v1
SRC=$(jq -nc --arg u "https://sc-stockage.poc.test:3000/$SAMPLE_APP.git" --arg r "$TETE_J2" '{git: {url: $u, revision: $r}}')   # d12-q-pose.sh
ECARTS=0
SC=$TD/scan-sec   # dossier du scan : scan-sec (scan_sec) ou scan (scan_cible)

echec() { echo "KO   $*" >&2; exit 1; }
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || echec "$1 : $2 (attendu : $3)"; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
accord() { [ -n "${ACCORD:-}" ] || echec "accord nommé absent (ACCORD='…')"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
anon() { curl -q -fsS --cacert "$CA" "$@" < /dev/null; }
remplacer_texte() { # fichier ancien nouveau nombre-attendu : remplacement littéral, compté (copie de rejeu-bloc.sh)
  python3 -I - "$@" <<'PY'
import sys
f, a, n, k = sys.argv[1:]
t = open(f, encoding='utf-8').read()
if t.count(a) != int(k):
    sys.exit(f'KO   {f} : {t.count(a)} occurrence(s) de « {a[:60]} » (attendu : {k})')
open(f, 'w', encoding='utf-8').write(t.replace(a, n))
PY
}
ecart_lignes() { echo "     écart avec l'original ${1#"$b"/} : $(diff "$1" "$2" | grep -c '^[<>]' || true) ligne(s) < et > ; variante ${2##*/} sha256 $(sha256sum < "$2" | cut -c1-16)…"; }

valeurs() {
  attendu "image amont ubuntu:24.04 lue dans j1-images.log" "${NOBLE_M:0:15}" "sha256:b7521181"
  attendu "deb trixie lu dans pose.sh" "$(grep -c . <<< "$DEB")|${DEB:21:15}" "1|@sha256:17cc214"
  attendu "deb noble lu dans u24-d2-build.log (image publiée)" "$(grep -c . <<< "$NOBLE")|${NOBLE#*@}" "1|sha256:9a39e898b5dfe5b0cb1f28d2be348b57b613ad77358f420ddb7c7b3a4d0a2b0d"
  attendu "deb noble : image publiée = sujet de la provenance (UE-29)" "$NOBLE_SUJET" "$NOBLE"
  attendu "fichier deb noble (deb produit)" "$NOBLE_NOM|${NOBLE_SHA:0:8}" "sample-app_1.0.0-4~ubuntu2404u1_amd64.deb|89aa7ad0"
  attendu "sha256 du deb trixie lu dans openpgp-go-4.sh" "${DEB_SHA_TRIXIE:0:8}" b87f58bd
  attendu "SPKI de la clé lien lue dans le journal cle_lien du rejeu" "$(grep -c . <<< "$SPKI")|${SPKI:0:8}" "1|813fa149"
  attendu "SPKI du fichier de clé publique du rejeu" "$(openssl pkey -pubin -in "$RJEU/lien-cle-publique.pem" -outform DER | sha256sum | cut -c1-64)" "$SPKI"
}
cle_publique() { # clé publique lien du rejeu recopiée dans RB (lue par les variantes sous ce nom), SPKI contrôlée
  mkdir -p "$RB"
  [ -e "$RB/lien-cle-publique.pem" ] || cp "$RJEU/lien-cle-publique.pem" "$RB/lien-cle-publique.pem"
  attendu "clé publique lien de RB égale à celle du rejeu" "$(sha256sum < "$RB/lien-cle-publique.pem" | cut -c1-64)" "$(sha256sum < "$RJEU/lien-cle-publique.pem" | cut -c1-64)"
}

# --- variantes -----------------------------------------------------------------------------------------------------------------
variante_openpgp() { # openpgp-go-4.sh : deb noble du layout local, dossiers de S, seconde vérification dans l'image Ubuntu 24.04
  local v=$TD/variantes/openpgp-go-4.sh i=$TD/variantes/openpgp-interne-4.sh
  mkdir -p "$TD/variantes"; cp "$H07D/openpgp-go-4.sh" "$v"; cp "$H07D/openpgp-interne-4.sh" "$i"
  remplacer_texte "$i" 'DEB=sample-app_1.0.0-4_amd64.deb   #' "DEB='$NOBLE_NOM'   # brique 16, S ;" 1
  # l'apt 2.8 de noble vérifie par gpgv : motifs de refus propres à ce lieu, et vérificateur contrôlé sans sqv
  remplacer_texte "$i" "autre-cle|sans-signed-by) MOTIF='Missing key' code" 'autre-cle|sans-signed-by) if [ "$lieu" = noble ]; then MOTIF=NO_PUBKEY; else MOTIF="Missing key"; fi; code' 1
  remplacer_texte "$i" "release-modifie) MOTIF='manipulated' code" 'release-modifie) if [ "$lieu" = noble ]; then MOTIF=BADSIG; else MOTIF=manipulated; fi; code' 1
  remplacer_texte "$i" '      if [ "$c" = autre-cle ]; then' '      if [ "$c" = autre-cle ] && [ "$lieu" = noble ]; then
        [ -x /usr/bin/gpgv ] && [ ! -e /usr/bin/sqv ] && [[ $DERNIERE == *NO_PUBKEY* ]] && echo "OK   P5 (noble) : gpgv, seul vérificateur présent ; refus NO_PUBKEY" || echo "KO   P5 (noble) : vérificateur inattendu"
      elif [ "$c" = autre-cle ]; then' 1
  bash -n "$i" && echo "OK   variante d'openpgp-interne-4.sh : syntaxe" || echec "variante d'openpgp-interne-4.sh : syntaxe"
  ecart_lignes "$H07D/openpgp-interne-4.sh" "$i"
  remplacer_texte "$v" 'I4=$here/openpgp-interne-4.sh' "I4=$i" 1
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$H07D   # brique 16, S : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # brique 16, S" 1
  remplacer_texte "$v" 'O4=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4' "O4=$TD/openpgp" 1
  remplacer_texte "$v" 'ENTREE=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4-entree' "ENTREE=$TD/openpgp-entree" 1
  remplacer_texte "$v" 'DEB=sample-app_1.0.0-4_amd64.deb' "DEB='$NOBLE_NOM'" 1
  remplacer_texte "$v" "DEB_SHA=$DEB_SHA_TRIXIE" "DEB_SHA=$NOBLE_SHA" 1
  remplacer_texte "$v" "ARTEFACT=$REG_HOTE/$DEB" "ARTEFACT=$REG_HOTE/$NOBLE" 1
  remplacer_texte "$v" 'OCI=$HOME/.cache/supply-chain-poc/08/telechargements/oci/amont' "OCI=$NOBLE_OCI" 1
  remplacer_texte "$v" 'DEB_M=7378260c0a098d27ac206225db5e7d92b8c7c84ea7afccc86eeb513756bbd392' "DEB_M=${NOBLE_M#sha256:}" 1
  remplacer_texte "$v" '$OCI/library/debian' '$OCI' 3
  remplacer_texte "$v" 'oras cp --no-tty --from-ca-file "$CA" "$ARTEFACT" --to-oci-layout' "oras cp --no-tty --from-oci-layout \"$BANC_D@${NOBLE#*@}\" --to-oci-layout" 1
  remplacer_texte "$v" 'deb tiré de Zot' 'deb du layout local' 3
  remplacer_texte "$v" 'tiré de ${ARTEFACT##*@sha256:} aux préalables' 'layout local de ${ARTEFACT##*@sha256:}' 1
  remplacer_texte "$v" '### vérifier (amorce Debian 13 neuve, sans réseau)' '### vérifier (image amont Ubuntu 24.04 neuve, sans réseau)' 1
  remplacer_texte "$v" '/o2/t /var/tmp/o4 amorce' '/o2/t /var/tmp/o4 noble' 1
  remplacer_texte "$v" '"amorce:$V/var/tmp/o4"' '"noble:$V/var/tmp/o4"' 1
  remplacer_texte "$v" "l'amorce Debian 13" "l'image Ubuntu 24.04" 2
  remplacer_texte "$v" "l'amorce Debian\"" "l'image Ubuntu 24.04\"" 1
  remplacer_texte "$v" 'amorce Debian 13, entrées' 'image Ubuntu 24.04, entrées' 1
  bash -n "$v" && echo "OK   variante d'openpgp-go-4.sh : syntaxe" || echec "variante d'openpgp-go-4.sh : syntaxe"
  ecart_lignes "$H07D/openpgp-go-4.sh" "$v"
}
variante_lien_py() { # lien-go-4.py : deb noble, dépôts ubuntu2404, valeurs relues dans u24-d2-build.log et le signer de S
  local v=$TD/variantes/lien-go-4.py
  mkdir -p "$TD/variantes"; cp "$H07D/lien-go-4.py" "$v"
  remplacer_texte "$v" 'H09 = os.path.join(os.path.dirname(ICI), "09-openpgp-signing")' "H09 = \"$H09\"  # brique 16, S" 1
  remplacer_texte "$v" 'DEB = "sample-app_1.0.0-4_amd64.deb"' "DEB = \"$NOBLE_NOM\"" 1
  remplacer_texte "$v" 'O4 = os.path.expanduser("~/.cache/supply-chain-poc/07d/openpgp-go-4/signer")' "O4 = \"$TD/openpgp/signer\"  # brique 16, S" 1
  remplacer_texte "$v" '"07d-deb-go126/resultats/construction-go-4-pipeline.log"' '"16-matrice-complete/resultats/u24-d2-build.log"' 1
  remplacer_texte "$v" 'rf"^OK   E3 s6-07d-deb4-\d : artefact égal au digest attendu \(pod d'"'"'essai\) : (sha256:{H64})$"' \
    'rf"^OK   UE-26 CRITÈRE : IMAGE_DIGEST = manifeste du banc : (sha256:{H64})$"' 1
  remplacer_texte "$v" '"07d-deb-go126/resultats/openpgp-go-4-signer.log"' '"16-matrice-complete/resultats/u24-s/openpgp-go-4-signer.log"' 1
  remplacer_texte "$v" 'L.DEB = S.DEB = DEB' 'L.DEB = S.DEB = DEB
# brique 16, S : dépôts noble (rangement de Debian 12)
S.DEPOTS = dict(S.DEPOTS, deb="signes/sample-app-ubuntu2404", **{"depot-apt": "signes/depot-apt-ubuntu2404"})
S.ORIGINES = dict(S.ORIGINES, deb="builds/sample-app-ubuntu2404", **{"depot-apt": "builds/sample-app-ubuntu2404"})' 1
  python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$v" \
    && echo "OK   variante de lien-go-4.py : syntaxe (ast.parse)" || echec "variante de lien-go-4.py : syntaxe"
  ecart_lignes "$H07D/lien-go-4.py" "$v"
}
variante_signes() { # signes-go-4.sh : dossiers et secret de S, SPKI du rejeu, clé de Chains de l'arbre (variante_signes du rejeu)
  local v=$TD/variantes/signes-go-4.sh
  variante_lien_py
  cp "$H07D/signes-go-4.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$H07D   # brique 16, S : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # brique 16, S : journaux, prédicats et énoncés" 1
  remplacer_texte "$v" 'PY=$here/lien-go-4.py' "PY=$TD/variantes/lien-go-4.py" 1
  remplacer_texte "$v" 'S7=$HOME/.cache/supply-chain-poc/07d/secrets ' "S7=$S16 " 1
  remplacer_texte "$v" 'W=$HOME/.cache/supply-chain-poc/07d/signes-go-4' "W=$TD/signes" 1
  remplacer_texte "$v" 'SPKI_LIEN=b253b5cad8a16b052b63cd3d248009118d9a30a9eb408c92f7c5415ac0b0bda4' "SPKI_LIEN=$SPKI" 1
  remplacer_texte "$v" 'm=$(git -C "$TOP" show "$CHAINS_REF:poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem" | sha256sum | cut -c1-64)' \
    'm=$(sha256sum < "$CLE_CHAINS" | cut -c1-64)   # brique 16, S : clé de l'"'"'arbre, réécrite par le rejeu du 01/12' 1
  remplacer_texte "$v" 'égal au fichier du commit $CHAINS_REF (rejeu)' "clé de l'arbre de travail (rejeu du 01/12, non comparée à un commit)" 1
  remplacer_texte "$v" 'DEB=sample-app_1.0.0-4_amd64.deb' "DEB='$NOBLE_NOM'" 1
  remplacer_texte "$v" 'declare -A DEPOT=([deb]=signes/sample-app-deb [depot-apt]=signes/depot-apt)' 'declare -A DEPOT=([deb]=signes/sample-app-ubuntu2404 [depot-apt]=signes/depot-apt-ubuntu2404)' 1
  remplacer_texte "$v" 'builds/sample-app-$a' 'builds/sample-app-ubuntu2404' 5
  bash -n "$v" && echo "OK   variante de signes-go-4.sh : syntaxe" || echec "variante de signes-go-4.sh : syntaxe"
  ecart_lignes "$H07D/signes-go-4.sh" "$v"
}
variante_banc() { # signes-go-4-banc.sh joué sur la variante de signes-go-4.sh (après variante_signes)
  local v=$TD/variantes/signes-go-4-banc.sh
  cp "$H07D/signes-go-4-banc.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$H07D   # brique 16, S" 1
  remplacer_texte "$v" 'B=$HOME/.cache/supply-chain-poc/07d/signes-go-4-banc' "B=$TD/signes-banc" 1
  remplacer_texte "$v" 'S=$here/signes-go-4.sh' "S=$TD/variantes/signes-go-4.sh" 1
  remplacer_texte "$v" '$here/lien-go-4.py' "$TD/variantes/lien-go-4.py" 2
  remplacer_texte "$v" '$here/resultats/signes-go-4-banc.log' "$RB/signes-go-4-banc.log" 2
  remplacer_texte "$v" 'builds/sample-app-deb' 'builds/sample-app-ubuntu2404' 1
  remplacer_texte "$v" 'signes/sample-app-deb' 'signes/sample-app-ubuntu2404' 2
  bash -n "$v" && echo "OK   variante de signes-go-4-banc.sh : syntaxe" || echec "variante de signes-go-4-banc.sh : syntaxe"
  ecart_lignes "$H07D/signes-go-4-banc.sh" "$v"
}
variante_openbao() { # openbao-lien-go.sh : secret de S ; politique lien-signature déjà posée par le rejeu du 01/12, relue sans réécriture
  local v=$TD/variantes/openbao-lien-go.sh
  mkdir -p "$TD/variantes"; cp "$H07D/openbao-lien-go.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$H07D   # brique 16, S : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # brique 16, S : journaux ; clé publique lien recopiée du rejeu" 1
  remplacer_texte "$v" 'S9=$HOME/.cache/supply-chain-poc/07d/secrets' "S9=$S16" 1
  remplacer_texte "$v" 'ESSAI=$HOME/.cache/supply-chain-poc/07d/openbao-essai-signature' "ESSAI=$TD/openbao-essai" 1
  remplacer_texte "$v" '  grep -qx "$NOM_POL" <<<"$avant" && { ko "politique $NOM_POL déjà présente : aucune écriture"; return 1; }
  echo "### écriture 1 : politique $NOM_POL"
  racine <<EOF 2>&1 | sed '"'s/^/     | /'"'
bao policy write $NOM_POL - <<'"'POL'"'
$(cat "$POL")
POL
EOF' '  grep -qx "$NOM_POL" <<<"$avant" || { ko "politique $NOM_POL absente (posée par le rejeu du 01/12) : aucune écriture"; return 1; }
  echo "### politique $NOM_POL déjà présente (rejeu du 01/12) : relue, non réécrite (brique 16, S)"' 1
  remplacer_texte "$v" '|| ko "politique $NOM_POL relue ($lu) différente du fichier ($(sans_commentaires < "$POL"))"' \
    '|| { ko "politique $NOM_POL relue ($lu) différente du fichier ($(sans_commentaires < "$POL")) : aucun secret créé"; return 1; }' 1
  remplacer_texte "$v" '[ "$(printf '"'%s\n%s\n'"' "$avant" "$NOM_POL" | sort)" = "$apres" ] && echo "OK   seule politique ajoutée : $NOM_POL" || ko "politiques : différence autre que l'"'"'ajout de $NOM_POL"' \
    '[ "$avant" = "$apres" ] && echo "OK   politiques inchangées pendant l'"'"'étape (aucune ajoutée)" || ko "politiques changées pendant l'"'"'étape"' 1
  remplacer_texte "$v" '-display-name=brique07d-lien' '-display-name=brique16-lien' 1
  remplacer_texte "$v" 'endswith("brique07d-lien")' 'endswith("brique16-lien")' 1
  bash -n "$v" && echo "OK   variante d'openbao-lien-go.sh : syntaxe" || echec "variante d'openbao-lien-go.sh : syntaxe"
  ecart_lignes "$H07D/openbao-lien-go.sh" "$v"
}

# --- scan (modèle : cronjob_deb, comparer_cronjobs et etape_periodique de 06-deb-sbuild/s6a.sh, lignes 276 à 388) ------------------
val07() { sed -n "s/^$1=\([^ ]*\).*/\1/p" "$P07/plateforme.sh"; }
rendre_noble() { # politique/scan-job.yaml (07a) rendu sur le deb noble (rendre_deb de s6a.sh, nom, image, sujet et dépôt changés)
  sed -e "s#@NOM@#$CRON#" -e "s#@IMAGE@#$REG/$NOBLE#g" -e "s#@NOM_IMAGE@#$NOM_NOBLE#" -e "s#@DEPOT@#$REG/$DEPOT_SCAN#" \
    -e "s#@BASES@#$REG/vulndb/grype#" -e "s#@SOURCE@#https://sc-stockage.poc.test:3000/workspace/sample-app.git#" -e "s#@COMMIT@#$(val07 COMMIT)#" \
    -e "s#@OUTILS@#$REG/$(val07 OUTILS_SCAN)@$(val07 OUTILS_SCAN_DIGEST)#g" -e "s#@BAO@#$REG/$(val07 BAO_IMAGE)#g" \
    -e "s#@BUILDKIT@#$REG/$(val07 BUILDKIT_IMAGE)#g" "$P07/politique/scan-job.yaml"
}
cronjob_noble() { # CronJob de S dans $TD/scan/cronjob.json (enveloppe de cronjob_deb de s6a.sh, limites de revocation de limites.tsv)
  local rc rm lc lm
  read -r rc rm lc lm < <(awk -F'\t' '$1 == "CronJob" && $2 == "scan" && $3 == "scan-sample-app" && $4 == "revocation" && $5 == "containers" {print $6, $7, $8, $9}' "$b/08c-durcissement/politiques/limites.tsv")
  [ -n "${lm:-}" ] || echec "limites de revocation absentes de limites.tsv"
  echo "limites de revocation (limites.tsv) : requêtes $rc et $rm, limites $lc et $lm"
  rendre_noble | kubectl create --dry-run=client -o json -f - | jq --arg h "$HORAIRE" --arg rc "$rc" --arg rm "$rm" --arg lc "$lc" --arg lm "$lm" '
    {apiVersion: "batch/v1", kind: "CronJob", metadata: {name: .metadata.name, namespace: .metadata.namespace},
     spec: {schedule: $h, timeZone: "Etc/UTC", concurrencyPolicy: "Forbid", startingDeadlineSeconds: 3600, successfulJobsHistoryLimit: 3, failedJobsHistoryLimit: 3,
       jobTemplate: {spec: (.spec | del(.ttlSecondsAfterFinished)
         | .template.spec.initContainers |= map(if .name == "analyser" then .env += [{name: "NATURE", value: "deb"}] else . end)
         | .template.spec.containers |= map(if .name == "revocation" then .resources = {requests: {cpu: $rc, memory: $rm}, limits: {cpu: $lc, memory: $lm}} else . end))}}}' \
    > "$SC/cronjob.json"
}
nb_referrers() { # dépôt digest : nombre de referrers (0 si le dépôt n'existe pas encore : 404)
  local c
  c=$(curl -q -sS --cacert "$CA" -o "$SC/referrers.json" -w '%{http_code}' "https://$REG_HOTE/v2/$1/referrers/$2" < /dev/null)
  case $c in 200) jq '.manifests | length' "$SC/referrers.json" ;; 404) echo 0 ;; *) echec "referrers de $1 : HTTP $c" ;; esac
}
env_val() { jq -r --arg n "$2" '[.spec.jobTemplate.spec.template.spec.initContainers[]?, .spec.jobTemplate.spec.template.spec.containers[]?
  | .env[]? | select(.name == $n) | .value] | unique | join(",")' "$1"; }
spec_autres() { local c; for c in "$CRON_TRIXIE" "$CRON_BOOKWORM"; do kubectl get cronjob -n scan "$c" -o json < /dev/null | jq -S .spec | sha256sum | cut -c1-16; done | paste -sd' '; }
verifier_scan() { # US-9 : rendu, dry-run serveur, comparaison au CronJob du deb trixie en service ; rien d'écrit
  local d=${NOBLE##*@} ii id in base
  mkdir -p "$SC"
  curl -q -fsS -o /dev/null --head --cacert "$CA" -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/${NOBLE%@*}/manifests/$d" < /dev/null \
    && echo "OK   ${NOBLE:0:40}… présent dans Zot (anonyme)" || echec "$NOBLE absent de Zot"
  [ -s "$P07/resultats/scanner-cle-publique.pem" ] || echec "clé publique du scanner absente (07a)"
  [ -z "$(kubectl get cronjob -n scan "$CRON" -o name --ignore-not-found < /dev/null)" ] || echec "CronJob $CRON déjà présent"
  echo "OK   CronJob $CRON absent"
  cronjob_noble
  kubectl apply --dry-run=server -o json -f "$SC/cronjob.json" < /dev/null > "$SC/serveur.json"
  kubectl get cronjob -n scan "$CRON_TRIXIE" -o json < /dev/null > "$SC/trixie.json"
  ii=$(env_val "$SC/trixie.json" IMAGE); id=$(env_val "$SC/trixie.json" DEPOT); in=$(env_val "$SC/trixie.json" NOM)
  echo "CronJob $CRON_TRIXIE en service : IMAGE ${ii##*@sha256:} (${ii%%@*}), DEPOT $id, NOM $in, horaire $(jq -r .spec.schedule "$SC/trixie.json")"
  mesure "IMAGE du CronJob trixie = deb en service" "${ii##*/}" "${DEB##*/}"
  jq -S --arg di "$REG/$NOBLE" --arg ii "$ii" --arg dd "$REG/$DEPOT_SCAN" --arg id "$id" --arg dn "$NOM_NOBLE" --arg in "$in" '.spec.jobTemplate.spec
    | (.template.spec.initContainers, .template.spec.containers) |= map(.env |= map(
        if .value == $di then .value = $ii elif .value == $dd then .value = $id elif .value == $dn then .value = $in else . end))' \
    "$SC/serveur.json" > "$SC/ramene.json"
  jq -S '.spec.jobTemplate.spec' "$SC/trixie.json" > "$SC/trixie-gabarit.json"
  if cmp -s "$SC/ramene.json" "$SC/trixie-gabarit.json"; then echo "OK   US-9 gabarit du Job de $CRON égal à celui de $CRON_TRIXIE, hors image, sujet et dépôt"
  else echo "ÉCART US-9 gabarit du Job, ramené au deb trixie, différent de celui en service :"; diff "$SC/trixie-gabarit.json" "$SC/ramene.json" | head -40; ECARTS=$((ECARTS + 1)); fi
  mesure "US-9 NATURE dans analyser" "$(jq -r '.spec.jobTemplate.spec.template.spec.initContainers[] | select(.name == "analyser") | .env[] | select(.name == "NATURE") | .value' "$SC/serveur.json")" deb
  mesure "US-9 horaire, fuseau, concurrence" "$(jq -r '.spec | "\(.schedule) \(.timeZone) \(.concurrencyPolicy)"' "$SC/serveur.json")" "$HORAIRE Etc/UTC Forbid"
  mesure "US-9 autres champs de la spec du CronJob égaux à ceux du deb trixie" \
    "$(jq -S '.spec | del(.jobTemplate, .schedule)' "$SC/serveur.json" | sha256sum | cut -c1-16)" "$(jq -S '.spec | del(.jobTemplate, .schedule)' "$SC/trixie.json" | sha256sum | cut -c1-16)"
  mesure "US-9 scanner.sh de scan-config égal à l'arbre (lu, non réappliqué)" \
    "$(kubectl get configmap -n scan scan-config -o json < /dev/null | jq -j '.data["scanner.sh"]' | sha256sum | cut -c1-64)" "$(sha256sum < "$P07/politique/scanner.sh" | cut -c1-64)"
  base=$(curl -q -fsS --cacert "$CA" "https://$REG_HOTE/v2/vulndb/grype/tags/list" < /dev/null | jq -r '.tags[]' | grep -E '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' | sort | tail -1)
  mesure "US-9 base de Grype la plus récente ($base) : 3 jours au plus" "$([ -n "$base" ] && [ $(( ($(date -u +%s) - $(date -u -d "$base" +%s)) / 86400 )) -le 2 ] && echo oui || echo non)" oui
  mesure "referrers de ${d:0:19}… sous $DEPOT_SCAN avant" "$(nb_referrers "$DEPOT_SCAN" "$d")" 0
}
verifier_trixie() { # US-9 : chemin d'après-Job de scan_cible rejoué sur le dernier referrer de scan du deb trixie (lecture anonyme)
  local dt=${DEB##*@} m couche in
  in=$(env_val "$SC/trixie.json" NOM)
  anon "https://$REG_HOTE/v2/builds/scan/sample-app-deb/referrers/$dt" > "$SC/t-referrers.json"
  m=$(jq -r '.manifests | sort_by(.annotations["org.opencontainers.image.created"] // "") | last | .digest' "$SC/t-referrers.json")
  echo "dernier referrer de scan du deb trixie : ${m:0:19}… ($(jq '.manifests | length' "$SC/t-referrers.json") au total)"
  anon -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/builds/scan/sample-app-deb/manifests/$m" > "$SC/t-manifeste.json"
  mesure "US-9 répétition : sujet du referrer trixie" "$(jq -r .subject.digest "$SC/t-manifeste.json")" "$dt"
  couche=$(jq -r '.layers[0].digest' "$SC/t-manifeste.json")
  mkdir -p "$SC/docker-vide"
  env DOCKER_CONFIG="$SC/docker-vide" oras blob fetch --ca-file "$CA" --output "$SC/t-bundle.json" "$REG_HOTE/builds/scan/sample-app-deb@$couche" < /dev/null
  if cosign verify-blob-attestation --bundle "$SC/t-bundle.json" --new-bundle-format --key "$P07/resultats/scanner-cle-publique.pem" --insecure-ignore-tlog \
    --type "$PREDICAT_SCAN" --digest "${dt#sha256:}" --digestAlg sha256 > "$SC/t-v.out" 2>&1; then echo "OK   US-9 répétition : bundle trixie vérifié sur l'hôte (oras blob fetch, clé du scanner)"
  else sed 's/^/  /' "$SC/t-v.out"; echo "ÉCART US-9 répétition : bundle trixie non vérifié"; ECARTS=$((ECARTS + 1)); fi
  jq -r .dsseEnvelope.payload "$SC/t-bundle.json" | base64 -d > "$SC/t-enonce.json"
  jq -c '{sujet: [.subject[].name], scannedAt: .predicate.scannedAt, vulnerabilites: (.predicate.vulnerabilities | length), kev: ([.predicate.vulnerabilities[] | select(.kev)] | length)}' "$SC/t-enonce.json"
  mesure "US-9 répétition : nom du sujet signé = NOM du CronJob trixie" "$(jq -r '[.subject[].name] | join(",")' "$SC/t-enonce.json")" "$in"
}
hors_fenetre() { # passages de l'image (09:30), du deb trixie (11:15), du deb bookworm (13:15) et de S (15:00, fin au plus tard 16:30) ; pod actif
  local hh actifs
  hh=$(date -u +%H)
  case $hh in 09|10|11|12|13|14|15|16) echec "$hh h UTC : fenêtre des passages planifiés (09:00 à 16:59), étape remise" ;; esac
  actifs=$(kubectl get pods -n scan --no-headers -o custom-columns=N:.metadata.name,P:.status.phase < /dev/null | awk '$2 == "Running" || $2 == "Pending" {print $1}')
  [ -z "$actifs" ] || echec "pod(s) actif(s) dans scan, étape remise : $actifs"
  echo "OK   hors des fenêtres planifiées ($hh h UTC), aucun pod actif dans scan"
}

# --- étapes --------------------------------------------------------------------------------------------------------------------
etape_variantes() {
  valeurs
  [ ! -e "$TD/variantes" ] || echec "${TD/#$HOME/\~}/variantes existe déjà : l'effacer d'abord (find <chemin littéral> -delete)"
  variante_openpgp
  variante_signes
  variante_banc
  variante_openbao
  echo "variantes : $(ls "$TD/variantes" | paste -sd' ')"
  grep -c -E '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' "$0" > /dev/null && echec "adresse IP littérale dans ${0##*/}" || echo "OK   aucune adresse IP littérale dans ${0##*/}"
}
etape_openpgp_prealables() {
  local m
  valeurs; cle_publique
  bash "$TD/variantes/openpgp-go-4.sh" prealables
  m=$(cd "$TD/openpgp-entree/deb" && ar t "$NOBLE_NOM" | paste -sd' ')
  mesure "US-1 membres du deb (ar t, sur l'hôte)" "$m" "debian-binary control.tar.xz data.tar.xz"
  [ "$ECARTS" = 0 ] || echec "US-1 : membres du deb inattendus ; le scan ne se lancera pas"
}
effacer_cle() { # piège de sortie : la clé privée jetable n'est jamais laissée sur le disque (openpgp-repetition.sh de l'auto-amorçage)
  if [ -e "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition-secrets" ]; then
    unshare --map-auto --map-root-user find "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition-secrets" -delete || echo "KO   effacement de repetition-secrets : code $?"
    echo "piège : repetition-secrets $([ -e "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition-secrets" ] && echo PRÉSENT || echo effacé)"
  fi
}
etape_openpgp_repetition() { # US-2, US-3 ; clé jetable effacée dans tous les cas ; dossiers de la répétition effacés si 0 KO
  local rc=0 x
  [ ! -e "$TD/openpgp/repetition" ] || echec "répétition déjà jouée (dossier présent)"
  trap effacer_cle EXIT
  trap 'exit 143' TERM INT
  bash "$TD/variantes/openpgp-go-4.sh" repetition || rc=$?
  effacer_cle
  [ "$rc" = 0 ] || echec "répétition en échec (code $rc) : dossiers gardés pour le diagnostic"
  for x in "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition" "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition-vierge" "$HOME/.cache/supply-chain-poc/16/u24-s/openpgp/repetition-racine-apt"; do
    [ ! -e "$x" ] || unshare --map-auto --map-root-user find "$x" -delete || echo "KO   effacement de ${x/#$HOME/\~} : code $?"
    mesure "dossier de répétition ${x##*/} effacé" "$([ -e "$x" ] && echo présent || echo absent)" absent
  done
  [ "$ECARTS" = 0 ] || echec "$ECARTS écart(s)"
}
etape_openpgp_signer() { accord; ACCORD=$ACCORD bash "$TD/variantes/openpgp-go-4.sh" signer; }
etape_signes_banc() { [ -s "$TD/openpgp/signer/depot/dists/poc/InRelease" ] || echec "dépôt signé absent : openpgp_signer d'abord"; bash "$TD/variantes/signes-go-4-banc.sh"; }
etape_lien_acces() { accord; valeurs; cle_publique; ACCORD=$ACCORD bash "$TD/variantes/openbao-lien-go.sh" acces_lien; }
etape_signes_construire() { bash "$TD/variantes/signes-go-4.sh" construire; }
etape_signes_publier() {
  local x
  accord
  for x in signes/sample-app-ubuntu2404 signes/depot-apt-ubuntu2404; do   # non mesuré pour Debian 12 ; relevé, sans arrêt (reprise possible)
    mesure "US-7 $x avant la publication (code HTTP des tags)" "$(curl -q -sS --cacert "$CA" -o /dev/null -w '%{http_code}' "https://$REG_HOTE/v2/$x/tags/list" < /dev/null)" 404
  done
  ACCORD=$ACCORD bash "$TD/variantes/signes-go-4.sh" publier
}
etape_signes_attester() { accord; ACCORD=$ACCORD bash "$TD/variantes/signes-go-4.sh" attester; }
etape_signes_verifier() { bash "$TD/variantes/signes-go-4.sh" verifier; }
etape_scan_sec() {
  SC=$TD/scan-sec
  valeurs
  [ ! -e "$SC" ] || echec "${SC/#$HOME/\~} existe déjà : l'effacer d'abord"
  verifier_scan
  verifier_trixie
  echo "specs des CronJobs $CRON_TRIXIE et $CRON_BOOKWORM (sha256, 16) : $(spec_autres)"
  echo "fenêtre : $(date -u +%H) h UTC ; scan_cible refusé de 09:00 à 16:59 UTC"
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK, rien d'écrit" || echec "$ECARTS écart(s)"
}
etape_scan_cible() {
  local d=${NOBLE##*@} avant apres etat debut m couche s0 c
  SC=$TD/scan
  accord; valeurs
  [ ! -e "$SC" ] || echec "${SC/#$HOME/\~} existe déjà : l'effacer d'abord"
  verifier_scan
  [ "$ECARTS" = 0 ] || echec "écart(s) avant toute écriture"
  hors_fenetre
  [ -z "$(kubectl get job -n scan "$JOB" -o name --ignore-not-found < /dev/null)" ] || echec "Job $JOB déjà présent"
  s0=$(spec_autres)
  echo "## CronJob $CRON (seule création de configuration) et un passage lancé depuis lui"
  kubectl apply --server-side -f "$SC/cronjob.json" < /dev/null
  avant=$(nb_referrers "$DEPOT_SCAN" "$d")
  kubectl create job -n scan "$JOB" --from="cronjob/$CRON" < /dev/null
  debut=$(date +%s)
  for _ in $(seq 380); do
    etat=$(kubectl get job -n scan "$JOB" -o jsonpath='{.status.succeeded}/{.status.failed}' < /dev/null || true)
    case $etat in 1/*|*/1) break ;; esac
    sleep 5
  done
  echo "Job $etat après $(( $(date +%s) - debut )) s"
  for c in source analyser jetons attester publier revocation; do
    kubectl logs -n scan "job/$JOB" -c "$c" < /dev/null > "$SC/$c.log" 2>&1 || true
    echo "### $c ($(grep -ciE 'jeton|token' "$SC/$c.log" || true) ligne(s) filtrée(s), jeton|token)"
    grep -viE 'jeton|token' "$SC/$c.log" | sed 's/^/  /' || true
  done
  mesure "US-10 Job" "${etat%%/*}" 1
  mesure "US-10 deb extrait dans analyser" "$(grep -c -F "DEB|$NOBLE_NOM, sha256 $NOBLE_SHA, " "$SC/analyser.log" || true)" 1
  m=$(sed -n 's/^ARTEFACT|deb, \([0-9]*\) PURL versionnées.*/\1/p' "$SC/analyser.log")
  mesure "US-10 plancher de l'artefact seul (PURL versionnées > 0)" "$([ "${m:-0}" -gt 0 ] && echo oui || echo "non (${m:-absent})")" oui
  apres=$(nb_referrers "$DEPOT_SCAN" "$d")
  mesure "US-10 referrers de ${d:0:19}… sous $DEPOT_SCAN (avant $avant)" "$apres" "$((avant + 1))"
  m=$(sed -n 's/^PUBLIE|[^@]*@\(sha256:[0-9a-f]*\),.*/\1/p' "$SC/publier.log")
  [ -n "$m" ] || echec "aucune ligne PUBLIE"
  anon -H 'Accept: application/vnd.oci.image.manifest.v1+json' "https://$REG_HOTE/v2/$DEPOT_SCAN/manifests/$m" > "$SC/manifeste.json"
  mesure "US-10 sujet du referrer publié" "$(jq -r .subject.digest "$SC/manifeste.json")" "$d"
  couche=$(jq -r '.layers[0].digest' "$SC/manifeste.json")
  mkdir -p "$SC/docker-vide"
  env DOCKER_CONFIG="$SC/docker-vide" oras blob fetch --ca-file "$CA" --output "$SC/bundle.json" "$REG_HOTE/$DEPOT_SCAN@$couche" < /dev/null   # anonyme, sans curl -L
  if cosign verify-blob-attestation --bundle "$SC/bundle.json" --new-bundle-format --key "$P07/resultats/scanner-cle-publique.pem" --insecure-ignore-tlog \
    --type "$PREDICAT_SCAN" --digest "${d#sha256:}" --digestAlg sha256 > "$SC/v.out" 2>&1; then echo "OK   US-10 bundle vérifié sur l'hôte : clé du scanner, sujet $d"
  else sed 's/^/  /' "$SC/v.out"; echo "ÉCART US-10 bundle non vérifié"; ECARTS=$((ECARTS + 1)); fi
  jq -r .dsseEnvelope.payload "$SC/bundle.json" | base64 -d > "$SC/enonce.json"
  jq -c '{sujet: [.subject[].name], scannedAt: .predicate.scannedAt, base: .predicate.scanner.db, vulnerabilites: (.predicate.vulnerabilities | length),
    kev: ([.predicate.vulnerabilities[] | select(.kev)] | length)}' "$SC/enonce.json"
  mesure "US-10 nom du sujet signé" "$(jq -r '[.subject[].name] | join(",")' "$SC/enonce.json")" "$NOM_NOBLE"
  echo "RELEVÉ US-11 KEV : $(jq '[.predicate.vulnerabilities[] | select(.kev)] | length' "$SC/enonce.json") (prédit : 0 ; une KEV ferait refuser la porte par scan.kev_without_vex, sans arrêter l'étape)"
  mesure "US-12 specs de $CRON_TRIXIE et $CRON_BOOKWORM inchangées" "$(spec_autres)" "$s0"
  cp "$SC/bundle.json" "$RB/scan-bundle.json"
  echo "gardés : CronJob $CRON et Job $JOB dans l'espace scan ; ${SC/#$HOME/\~}"
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echec "$ECARTS écart(s)"
}
etape_porte() { # US-13 : Job porte-16-s-noble-HHMMSS, gardé (juger de politique.sh : delete --ignore-not-found du même nom, puis create)
  local v nom
  accord; valeurs
  T=$TD/porte; mkdir -p "$T"   # dossier de juger (politique.sh) : journaux des conteneurs du Job
  nom=16-s-noble-$(date -u +%H%M%S)
  juger "$nom" "$REG/$NOBLE" policy.yaml porte "$SRC" "$REG/$DEPOT_BUNDLES" > "$T/$nom.out" 2>&1 || true   # Job en échec prédit (VSA)
  cat "$T/$nom.out"
  v=$(grep '^VERDICT|' "$T/$nom.out" | tail -1)
  [ -n "$v" ] || echec "aucune ligne VERDICT"
  mesure "US-13 ec : succès" "$(cut -d'|' -f3 <<< "$v")" true
  mesure "US-13 ec : violations" "$(cut -d'|' -f4 <<< "$v")" ""
  mesure "US-13 horodatage" "$(cut -d'|' -f7 <<< "$v")" ok
  mesure "US-13 VSA (absente)" "$(cut -d'|' -f9 <<< "$v")" refus
  mesure "US-13 scan" "$(cut -d'|' -f11 <<< "$v")" ok
  echo "gardé : Job porte-$nom dans l'espace porte"
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK (Job en échec par la seule VSA, prédit)" || echec "$ECARTS écart(s)"
}
graf() { # expression début fin (secondes) : nombre de lignes dans la fenêtre de l'étape (jamais de corps de réponse)
  printf 'user = "auditeur:%s"\n' "$(cat "$O8/secrets/grafana-auditeur.password")" \
    | curl -q -sS -K - --max-time 30 --cacert "$CA" "$GRAF/api/ds/query" -H 'Content-Type: application/json' \
      -d "$(jq -nc --arg e "sum(count_over_time($1 [$(( $3 - $2 + 60 ))s]))" --arg f "$(( ($2 - 60) * 1000 ))" --arg t "$(( ($3 + 60) * 1000 ))" \
        '{queries:[{refId:"A",datasource:{uid:"loki"},expr:$e,queryType:"instant"}],from:$f,to:$t}')" \
    | jq -r 'if .results.A.frames == null then "illisible" else ([.results.A.frames[]? | (.data.values[1] // [])[-1]] | add // 0) end'
}
compte() { # libellé étape expression : fenêtre de l'étape relue dans fenetres.tsv (début et fin du dernier passage, quel que soit son code)
  local d f n
  local c
  read -r d f c < <(awk -F'\t' -v e="$2" '$1 == e {d = $2; f = $3; c = $4} END {print d, f, c}' "$TD/fenetres.tsv" 2> /dev/null)
  [ -n "${f:-}" ] || { echo "ÉCART US-14 $1 : étape $2 sans passage consigné"; ECARTS=$((ECARTS + 1)); return 0; }
  [ "${c:-1}" = 0 ] || echo "     dernier passage de $2 en code $c : fenêtre comptée quand même"
  n=$(graf "$3" "$d" "$f")
  mesure "US-14 $1, au moins une ligne (fenêtre de $2, $(date -u -d "@$d" +%H:%M:%S) à $(date -u -d "@$f" +%H:%M:%S) UTC, + 60 s)" \
    "$([ "${n:-0}" -gt 0 ] 2> /dev/null && echo oui || echo "non (${n:-0})")" oui
  echo "     $n ligne(s)"
}
etape_grafana() {
  compte "journaux du Job de scan $JOB" scan_cible "{espace=\"scan\", pod=~\"$JOB-.*\"}"
  compte "signature du scanner dans l'audit d'OpenBao" scan_cible '{espace="openbao"} |= "transit/sign/scanner"'
  compte "signature d'essai lien dans l'audit d'OpenBao" lien_acces '{espace="openbao"} |= "transit/sign/lien"'
  compte "signatures lien dans l'audit d'OpenBao" signes_attester '{espace="openbao"} |= "transit/sign/lien"'
  compte "écritures de poc-scan sous $DEPOT_SCAN (audit de Zot)" scan_cible "{noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$DEPOT_SCAN\" |= \"poc-scan\""
  compte "écritures de poc-lien sous signes/sample-app-ubuntu2404 (audit de Zot)" signes_publier '{noeud="sc-stockage", source="audit-zot"} |= "signes/sample-app-ubuntu2404" |= "poc-lien"'
  compte "écritures de poc-lien sous signes/depot-apt-ubuntu2404 (audit de Zot)" signes_publier '{noeud="sc-stockage", source="audit-zot"} |= "signes/depot-apt-ubuntu2404" |= "poc-lien"'
  compte "attestations de lien sous signes/*-ubuntu2404 (audit de Zot)" signes_attester '{noeud="sc-stockage", source="audit-zot"} |= "signes/" |= "-ubuntu2404" |= "poc-lien"'
  compte "Job de la porte (sélecteur de Q, G-1)" porte '{job=~".+"} |= "porte-16-s-noble-"'
  [ "$ECARTS" = 0 ] && echo "bilan : tout OK" || echo "bilan : $ECARTS écart(s)"
}

mkdir -p "$TD"
exec 9> "$HOME/.cache/supply-chain-poc/16/u24-p-d.verrou"
flock -n 9 || { echo "KO   une autre étape de la cible tourne déjà" >&2; exit 1; }
for e in "$@"; do
  j=$h/resultats/u24-s-$e.log
  [ ! -e "$j" ] || { echo "KO   journal existant ${j##*/} : le renommer en -passageN d'abord" >&2; exit 1; }
  case $e in
    variantes|openpgp_prealables|openpgp_repetition|openpgp_signer|signes_banc|lien_acces|signes_construire|signes_publier|signes_attester|signes_verifier|scan_sec|scan_cible|porte|grafana)
      mkdir -p "$TD" "$RB"
      t0=$(date -u +%s); : > "$TD/.debut-$e"
      set +e   # la ligne « # fin » est écrite même si l'étape échoue
      { set -e; echo "# u24-s.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16), journal ${j##*/}"; "etape_$e"; } 2>&1 \
        | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
        | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
      rc=${PIPESTATUS[0]}; echo "# fin $(date -u +%FT%TZ), code $rc" | tee -a "$j"
      printf '%s\t%s\t%s\t%s\n' "$e" "$t0" "$(date -u +%s)" "$rc" >> "$TD/fenetres.tsv"
      # fichiers texte écrits par les variantes pendant l'étape (journaux, prédicats, énoncés) : mêmes masques que ce journal
      find "$RB" -type f \( -name '*.log' -o -name '*.json' \) ! -name scan-bundle.json -newer "$TD/.debut-$e" -print0 \
        | xargs -0 -r sed -i -e "s#$HOME#~#g" -e "s#$IP_RE#[adresse du registre]#g" -e 's#[A-Za-z0-9._%+-]\+@[A-Za-z0-9.-]\+\.[A-Za-z]\{2,\}#[adresse masquée]#g'
      [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
