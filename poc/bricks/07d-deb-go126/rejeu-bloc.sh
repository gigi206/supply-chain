#!/usr/bin/env bash
# SPDX-FileCopyrightText: 2026 Ghislain LE MEUR
# SPDX-License-Identifier: Apache-2.0
# Brique 07d dans le rejeu de zéro « go-amont » (option (b) du propriétaire, 01/12/2026 ; protocole
# 08-trust-plane/resultats/rejeu-go-amont-protocole.md) : script frère de rejeu.sh, appelé par lui à la place des étapes S4c à
# S6b de la 06 (deb 1.0.0-2 60f25f5c, remplacé par le deb 1.0.0-4 17cc214b de la 07d). Écrit à sec le 01/12/2026, PAS ENCORE
# LANCÉ. Modèle : 05-rpm-mock/m5b-rejeu.sh et m5b-republier.sh.
# Les scripts de mesure de la 07d ne sont ni appelés ni sourcés : ils écrivent sous ~/.cache/supply-chain-poc/07d, que ce
# script ne lit pas. Leurs fonctions et leurs constantes sont extraites par texte (lignes exactes), comme dans les bancs B4, B7,
# B8, B10 et B13 ; les variantes de s4d3.sh, s6a.sh et porte-go-9.sh sont produites par les substitutions et retraits mesurés
# par les bancs B11, B12 et B14, plus la redirection des chemins (dossier et journaux de ce TAG). Attendus : constantes tirées
# de git ; un digest différent arrête l'étape.
# Étapes (une par appel, dans l'ordre du rejeu ; Bn = étape du protocole) :
#   entree           AVANT LE DÉMONTAGE, hôte seul (G2) : TAG, journaux et dossiers du TAG absents, fuseau, SOURCE_DATE_EPOCH,
#                    tkn, crane, oras, clé des tâches présente (test -s), archive Go (sha256), les 8 fichiers signés (sha256,
#                    tkn verify contre taches.pub), poc/packaging et les scripts repris sans modification hors commit, type de
#                    l'artefact de packaging, ordre des références des fichiers signés, ACCORD présent.
#   graine           B1 (C5 de la 16, à la place de « 06 (S1, amorce) ») : graine 627a3614 copiée sous plateforme/graines depuis
#                    la disposition de G1 (commandes d'oras de C1), relue anonymement avec .sig et .att.
#   sources          B3 : après « s4b.sh taches_sources sources », fermeture des sources = 50dc73f7 ($W/s4b-06/sources-1.digest).
#   reseau           B6 : après « s4a.sh reseau » et « s4d.sh reseau », lecture seule : politiques qui sélectionnent les tâches
#                    de la 07d (requêtes de pipeline-go.sh reseau, étendues aux tâches du deb), coschedule, VerificationPolicy.
#   taches           B5a : republication sans signature de prefetch-deb, preparer-deb, construire-builder et preparer-builder
#                    (TZ=Europe/Paris, compte poc-ecriture).
#   pipeline_fermeture  B5a : pipeline prefetch-deb-sample-app (5cdee245 depuis C5 de la 16), qui cite prefetch-deb@0af5fd86 : après taches.
#   go               B4 : archive Go amont publiée (entrees/builders/go@2dfbca42), logique d'entree-go.sh local et publier.
#   pipeline_builder B5b : pipeline builder-sbuild (4e91e6d9 depuis C5 de la 16).
#   builder          B7 : PipelineRun s5-07d-builder-1 (etape_pipeline de pipeline-go.sh sans E12) : image 627a3614.
#   tache_deb        B5c : tâche construire-deb (fc29f221), qui cite l'image 627a3614.
#   fermeture        B8 : deux PipelineRuns de fermeture (etape_pipeline de fermeture-go.sh) : fermeture e47f8719.
#   packaging        B9 : artefact de packaging depuis poc/packaging (après D1) : d4b7f14c, deux poussées.
#   pipeline_deb     B5d : pipeline sample-app-deb (8ca3739a).
#   deb              B10 : deux PipelineRuns du deb (etape_pipeline de construction-go-4.sh) : deb 17cc214b.
#   declencheurs     B11 : variante de s4d3.sh (retirer prealables deployer chemins) sur la pipeline 8ca3739a.
#   scan_periodique  B12 : variante de s6a.sh periodique, après attente hors de 09:00-12:59 UTC.
#   scan_fraicheur   B12 : variante de s6a.sh fraicheur.
#   scan_grafana     B12 : variante de s6a.sh grafana (après entrees-scan.sh pose, appelée par rejeu.sh).
#   pousser_vsa      B13, ACCORD NOMMÉ (POUSSER_VSA=1 dans rejeu.sh) : VSA 5bca79d7 re-poussée sans être refaite.
#   lire_vsa         B13 : relecture anonyme de la VSA.
#   porte            B14 : variante de porte-go-9.sh juger sans le témoin 60f25f5c : deb 17cc214b admis.
# La 09 dans le rejeu (choix du propriétaire « L'intégrer au rejeu », 2026-12-01T20:51:59Z ; cadrage
# 08-trust-plane/resultats/rejeu-go-amont-09-cadrage.md), REJOUER_09=1 dans rejeu.sh, après porte : variantes par le texte
# d'openbao-lien-go.sh, openpgp-go-4.sh, signes-go-4.sh et lien-go-4.py (07d, non modifiés) ; travail sous $TD, journaux et clé
# publique lien sous $RB, secret lien dans 07d/secrets-rejeu-<TAG> (jamais lu par la session). ACCORD NOMMÉ pour lien_cle,
# lien_acces, openpgp_signer, signes_publier et signes_attester.
#   lien_cle         clé Transit lien (openbao-lien-go.sh cle_lien) ; clé publique $RB/lien-cle-publique.pem.
#   lien_acces       politique lien-signature et secret lien 72 h (openbao-lien-go.sh acces_lien).
#   openpgp_prealables  deb 17cc214b tiré de Zot en anonyme (openpgp-go-4.sh prealables).
#   openpgp_signer   dépôt apt signé par la clé OpenPGP du PoC (openpgp-go-4.sh signer).
#   signes_construire  layout depot-apt, hôte, sans réseau (signes-go-4.sh construire).
#   signes_publier   signes/sample-app-deb et signes/depot-apt par poc-lien (signes-go-4.sh publier ; refus de 23:30 à 08:00 UTC).
#   signes_attester  deux attestations de lien par hashivault://lien (signes-go-4.sh attester).
#   signes_verifier  lecture anonyme et témoin de clé jetable (signes-go-4.sh verifier).
# TAG obligatoire, sans défaut, neuf à chaque tentative : un journal n'est jamais réécrit. Les étapes de PipelineRun, la
# publication et la porte exigent ACCORD='…' (accord nommé du propriétaire, recopié dans le journal).
# Aucun secret en argument ; les authentifications de Zot sont écrites sous un dossier auth (0700) retiré à la sortie.
# Usage (racine du dépôt) : TAG=<tag> [ACCORD='…'] DISTRO=rke2 mise exec -- poc/bricks/07d-deb-go126/rejeu-bloc.sh <étape>
#         (journaux : 07d-deb-go126/resultats/rejeu-bloc-<tag>/<étape>.log ; travail : $W/rejeu-bloc-<tag>)
# shellcheck disable=SC2329,SC2154,SC2034,SC1091,SC2153,SC2016,SC2088  # étapes appelées par leur nom ; repo, RJ (lue par chrono), DEPOT,
# SUF : commun.sh et fichiers extraits, chargés à l'exécution ; motifs littéraux entre apostrophes (texte des scripts repris)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (B5, 01/12/2026 ; RE5 à RE7 de M5b)
unset SOURCE_DATE_EPOCH  # lue par tkn bundle push

h=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)   # 07d-deb-go126
here=$h/../08-trust-plane
# shellcheck disable=SC1091  # chemin calculé
. "$here/commun.sh"   # repo, REG, REG_HOTE, W, S, P, auth_zot, bundle, listee, signe, purger_pr, sur
b=$(cd "$h/.." && pwd)   # poc/bricks
h06=$b/06-deb-sbuild
TAG=${TAG:-}
case $TAG in
  ''|*[!a-z0-9-]*) echo "TAG absent ou invalide : « $TAG » (un TAG neuf par tentative)" >&2; exit 2 ;;
esac
RB=$h/resultats/rejeu-bloc-$TAG   # journaux de ce TAG
TD=$W/rejeu-bloc-$TAG             # travail de ce TAG ($W est effacé au démontage : rien n'y est créé avant)
RESULTATS=$RB                     # lancer et chrono de commun.sh (RJ figé au chargement de commun.sh : réaffecté ci-dessous)
RJ=$RB   # lue par chrono et lancer de commun.sh
export RESULTATS
TKN_VERSION=0.46.2
DECALAGE=+01:00
GO_ARCHIVE_FICHIER=$HOME/.cache/supply-chain-poc/10/telechargements/go1.26.11.linux-amd64.tar.gz
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec   # entree-go.sh, pipeline-go.sh
GO_ARCHIVE=sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399   # entree-go-publier.log, B4
SOURCES_ATTENDUES=sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21   # rejeu-06-reprise-a.log l. 438, B3
PIPE_BUILDER=$REG/tekton/pipelines/builder-sbuild@sha256:4e91e6d97fc550dcbd98e88c7caa8174fec3cc35ea65480b98434c8c91cb6577   # C5 de la 16 (C3)
PIPE_FERMETURE=$REG/tekton/pipelines/prefetch-deb-sample-app@sha256:5cdee245ca95196f403df857f41de18b4f5ad965e1c7be50f68f49b9dcf07c1f   # C5 de la 16 (C3)
PIPE_DEB=$REG/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af
FERMETURE_ATTENDUE=sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7
# Auto-amorçage de la 16, C5 : graine sbuild-debian13 (disposition gardée par G1, hors de $W que le démontage efface), copiée par
# l'étape graine (B1) sous plateforme/graines à la place de l'amorce ; RACINE_GRAINE : première couche, contrôlée par entree et graine
GRAINE_OCI=$HOME/.cache/supply-chain-poc/08/telechargements/oci/graines/builds/builders/sbuild-debian13
GRAINE=sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e   # E6 du rejeu du 01/12 (rejeu-go-amont-1-reprise-2.log), G1, C1
DEPOT_GRAINE=plateforme/graines/sbuild-debian13   # C1 (question 3 du cadrage de C, « Dépôt à part »)
RACINE_GRAINE=sha256:999a0ae4593639e7a46e9290911151704588b9086a625d1659f0d35c397bd242   # E3 du rejeu du 01/12 : couche racine, première couche de la graine
PACKAGING_ATTENDU=sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3   # R2, R3 de la 07d ; B9
DEB_ATTENDU=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6
DEB_FICHIER_SHA=b87f58bde5308977bc4ef4f3aebd05c9ab14cfa4626fe2b3ecd669a6acd347cf   # fichier sample-app_1.0.0-4_amd64.deb (construction-go-4.sh, DEB_ATTENDU)
VSA_ATTENDUE=sha256:5bca79d7   # préfixe du manifeste de la VSA (e9-pousser_vsa.log) ; comparé à l'archive de git, octet par octet
TYPE_PKG=application/vnd.supply-chain.packaging-deb.v1   # TYPE de deb-go-4.sh (l. 50) et de s4c.sh ; relu par entree
LIBRE_MIN=1073741824   # m4b.sh, m5b-republier.sh
S09=$HOME/.cache/supply-chain-poc/07d/secrets-rejeu-$TAG   # 09 : secret lien de ce TAG (écrit et lu par les variantes, jamais par la session)
# Fichiers signés : chemin (relatif à poc/bricks) | dépôt | sha256 du fichier | digest attendu | tag (lisibilité seulement :
# tout est relu par digest en aval, additif B11 du protocole)
F_TACHES="16-matrice-complete/auto-amorcage/taches/prefetch-deb.signee.yaml|tekton/tasks/prefetch-deb|37dbfb8fcbbd779955e011f13a702be5b5d19964ca641333165f976207b41459|sha256:0af5fd8641265ca53919ae84ca38786ba63ba440de66947bd2af2b9d7025308a|16
06-deb-sbuild/deb/preparer-deb.signee.yaml|tekton/tasks/preparer-deb|5d8afd769eb6736d9ffb5548e031ab545da610828b50f7f3bf2cc780788c8a2f|sha256:588617b8382513c3aa5b2d79de8f45324ab6cfdc2b6009664ab0a50e1123c492|07d
16-matrice-complete/auto-amorcage/taches/construire-builder.signee.yaml|tekton/tasks/construire-builder|3a864cbf671d501d21dc0268259f8efafe83657cc18a0e0da51e556d23e183cf|sha256:4a50d53749f569abbea916ee6220fedbd102a236b9fccccd60695f339b1820a5|16
07d-deb-go126/builder/preparer-builder.signee.yaml|tekton/tasks/preparer-builder|8fc4c421bbb58e091c7a19081c43991577bcff37b506f1423c67bea67440b9ce|sha256:b4635986e675e01bb82ce5f5e4cf817febac797356b12eb97ecd2496998cf347|07d"
# La pipeline de fermeture cite prefetch-deb@0af5fd86 : groupe à part, après les tâches (republier contrôle avant de pousser)
F_PIPE_FERMETURE="16-matrice-complete/auto-amorcage/pipelines/prefetch-deb-sample-app.signee.yaml|tekton/pipelines/prefetch-deb-sample-app|06304bd08066f3adce33827b6d1a64ccf56213e74197ebbfc77596ceea7b4473|sha256:5cdee245ca95196f403df857f41de18b4f5ad965e1c7be50f68f49b9dcf07c1f|16"
F_PIPE_BUILDER="16-matrice-complete/auto-amorcage/pipelines/builder-sbuild.signee.yaml|tekton/pipelines/builder-sbuild|1daea0081edc2784e5adcf83b9e8f58510a8af836af40a9e5a2adc625167e4f0|sha256:4e91e6d97fc550dcbd98e88c7caa8174fec3cc35ea65480b98434c8c91cb6577|16"
F_TACHE_DEB="07d-deb-go126/deb/construire-deb.signee.yaml|tekton/tasks/construire-deb|73ca03a568fc117febd7c46b035104c4a19119d51de5cc0af0d2ed85dbafe2c0|sha256:fc29f22135579b10b6f725118106dde69d0d10a0624d97784e60c68de49bfbcb|07d"
F_PIPE_DEB="07d-deb-go126/deb/sample-app-deb-4.signee.yaml|tekton/pipelines/sample-app-deb|c5680efe4bdf67cfb8644fc1e80a190c83fe105c429b4dceed1429d720046033|sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af|07d-4"
# Scripts dont ce script extrait du texte ou tire une variante : sha256 au commit d'écriture (entree les relit ; une
# modification demande de refaire le banc du script frère)
REPRIS="07d-deb-go126/pipeline-go.sh 07d-deb-go126/fermeture-go.sh 07d-deb-go126/construction-go-4.sh 07d-deb-go126/rejeu-go-4.sh
07d-deb-go126/porte-go-9.sh 07d-deb-go126/entree-go.sh 07d-deb-go126/deb-go-4.sh 06-deb-sbuild/s4d3.sh 06-deb-sbuild/s6a.sh
07d-deb-go126/openbao-lien-go.sh 07d-deb-go126/openpgp-go-4.sh 07d-deb-go126/signes-go-4.sh 07d-deb-go126/lien-go-4.py"

echec() { echo "KO   $*" >&2; exit 1; }
attendu() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echec "$1 : $2 (attendu : $3)"; fi; }
accord() { [ -n "${ACCORD:-}" ] || echec "accord nommé absent (ACCORD='…')"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
neuf() { [ ! -e "$1" ] || echec "déjà présent, jamais réécrit : ${1/#$HOME/\~}"; }
auth_ouvrir() { # dossier auth de ce TAG (0700), compte poc-ecriture ; retiré à la sortie, même en échec (sans rm)
  (umask 077 && mkdir -p "$TD/auth/docker")
  trap 'find "$TD/auth" -mindepth 1 -delete 2> /dev/null || true' EXIT
  auth_zot "$TD/auth/docker/config.json"
}
present() { # référence-sans-registre : digest si présente dans Zot, « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls (anonyme)
  local d
  mkdir -p "$TD/anonyme" && echo '{}' > "$TD/anonyme/config.json"
  if d=$(DOCKER_CONFIG=$TD/anonyme SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/$1" < /dev/null 2> "$TD/crane.err"); then
    echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$TD/crane.err"; then echo absent
  else echec "$1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$TD/crane.err" | head -c 160 | tr '\n' ' ')"; fi
}

# --- extraction par texte (méthode des bancs : de « nom() » à la ligne « } », ou la seule ligne si elle finit par « ; } ») ---
extraire() { # script destination fonction… : fonctions copiées telles quelles, refus si l'une manque
  python3 -I - "$@" <<'PY'
import re, sys
n = open(sys.argv[1], encoding='utf-8').read()
out = ''
for f in sys.argv[3:]:
    i = n.index('\n' + f + '() ') + 1
    l = n[i:n.index('\n', i)]
    j = (n.index('\n', i) + 1) if re.search(r';\s*}\s*(#.*)?$', l) else n.index('\n}\n', i) + 3
    out += n[i:j]
open(sys.argv[2], 'w', encoding='utf-8').write(out)
PY
}
constantes() { # script destination NOM… : la première ligne « NOM=… » de chacun, telle quelle ; refus si l'une manque
  local s=$1 d=$2 c; shift 2
  : > "$d"
  for c in "$@"; do grep -m1 "^$c=" "$s" >> "$d" || echec "constante $c absente de ${s#"$b"/}"; done
}
remplacer_texte() { # fichier ancien nouveau nombre-attendu : remplacement littéral, compté
  python3 -I - "$@" <<'PY'
import sys
f, a, n, k = sys.argv[1:]
t = open(f, encoding='utf-8').read()
if t.count(a) != int(k):
    sys.exit(f'KO   {f} : {t.count(a)} occurrence(s) de « {a[:60]} » (attendu : {k})')
open(f, 'w', encoding='utf-8').write(t.replace(a, n))
PY
}

# --- republication sans signature (m5b-republier.sh) ---
refs_signees() { grep -v 'tekton.dev/signature:' "$1" | grep -o "$REG/[a-z0-9._/-]*@sha256:[0-9a-f]\{64\}" | sort -u || true; }
republier() { # lignes du tableau F_* : contrôles de tous les fichiers, puis poussées ; arrêt au premier digest différent
  local f depot sha att tag r d libre n=0
  while IFS='|' read -r f depot sha att tag; do
    echo "## $f"
    attendu "sha256 du fichier" "$(sha256sum < "$b/$f" | cut -c1-64)" "$sha"
    while read -r r; do
      [ -n "$r" ] || continue
      attendu "référence du contenu signé présente dans Zot : ${r#"$REG"/}" "$(present "${r#"$REG"/}")" "${r##*@}"
    done < <(refs_signees "$b/$f")
    case $depot in
      tekton/tasks/*) if listee "$REG/$depot@$att"; then echo "OK   dans la liste revue : $depot@$att"; else echec "absente de la liste revue : $depot@$att"; fi ;;
    esac
    d=$(present "$depot:$tag")
    [ "$d" = absent ] || [ "$d" = "$att" ] || echec "$depot:$tag déjà sur $d (attendu : absent ou $att) ; jamais déplacé ici"
  done <<< "$1"
  libre=$(sur sc-stockage 'df -B1 --output=avail / | tail -n 1' < /dev/null | tr -d ' ')
  [ "$libre" -ge "$LIBRE_MIN" ] 2> /dev/null || echec "octets libres sur / de sc-stockage sous $LIBRE_MIN : $libre"
  echo "octets libres sur / de sc-stockage avant les poussées : $libre"
  auth_ouvrir
  T=$TD   # bundle (commun.sh) écrit $T/tkn.out et lit $T/auth/docker
  while IFS='|' read -r f depot sha att tag; do
    d=$(bundle "$b/$f" "$depot" "$tag")
    n=$((n + 1))
    attendu "poussée $n, $depot:$tag (TZ=$TZ)" "$d" "$att"
    attendu "$depot:$tag relu (anonyme)" "$(present "$depot:$tag")" "$att"
  done <<< "$1"
}

# --- ordre des références (contrôle statique, entree) : chaque référence citée par un fichier signé est produite avant le
# groupe qui la contrôle, par la plateforme (avant le bloc), par une étape antérieure du bloc ou par un groupe antérieur ---
PLATEFORME_AVANT="plateforme/graines/sbuild-debian13@sha256:627a3614   B1 (graine, C5 de la 16)
plateforme/outils-horodatage@sha256:c7bebae2   J5
plateforme/outils-prefetch@sha256:68e0ae70   F2 de la 03
tekton/tasks/publier-fermeture@sha256:7fa92ad3   F2 de la 03
tekton/tasks/publier-image@sha256:d21931f3   J7 (construction)
builds/fermetures/sample-app-sources@sha256:50dc73f7   B3 (sources)"
ordre_references() { # groupes dans l'ordre du rejeu, avec les produits des étapes qui les précèdent
  local dispo g f depot sha att tag r k=0
  dispo=$(cut -d' ' -f1 <<< "$PLATEFORME_AVANT")
  for g in "F_TACHES|" "F_PIPE_FERMETURE|" "|entrees/builders/go@${GO_ARCHIVE:0:15}" "F_PIPE_BUILDER|" \
           "|builds/builders/sbuild-debian13@sha256:627a3614" "F_TACHE_DEB|" "|builds/fermetures/sample-app-deb@${FERMETURE_ATTENDUE:0:15}" \
           "|entrees/sample-app/packaging-deb@${PACKAGING_ATTENDU:0:15}" "F_PIPE_DEB|"; do
    case $g in
      \|*) dispo=$(printf '%s\n%s' "$dispo" "${g#|}"); continue ;;   # produit d'une étape du bloc (B4, B7, B8, B9)
    esac
    g=${g%|}
    while IFS='|' read -r f depot sha att tag; do
      while read -r r; do
        [ -n "$r" ] || continue
        r=${r#"$REG"/}; r=${r:0:$(( ${#r} - 56 ))}
        if grep -qxF "$r" <<< "$dispo"; then :; else echo "     $g : ${f##*/} cite $r, produit après"; k=$((k + 1)); fi
      done < <(refs_signees "$b/$f")
    done <<< "${!g}"
    while IFS='|' read -r f depot sha att tag; do dispo=$(printf '%s\n%s' "$dispo" "$depot@${att:0:15}"); done <<< "${!g}"
  done
  attendu "références citées avant d'être produites" "$k" 0
}

# --- étapes ---
etape_entree() { # hôte seul, avant le démontage
  local f depot sha att tag s c n=0
  echo "## TAG $TAG"
  attendu "dossier de travail du TAG absent" "$([ -e "$TD" ] && echo présent || echo absent)" absent
  attendu "journaux du TAG : seul celui de cette étape" "$(find "$RB" -mindepth 1 ! -name entree.log ! -name chrono.tsv | wc -l)" 0
  echo "## outils et environnement"
  attendu "fuseau : décalage de l'époque 0 (TZ=$TZ)" "$(date -d @0 +%:z)" "$DECALAGE"
  attendu "SOURCE_DATE_EPOCH" "${SOURCE_DATE_EPOCH-absente}" absente
  attendu "tkn (client)" "$(tkn version --component client)" "$TKN_VERSION"
  attendu "oras" "$(oras version | awk '$1 == "Version:" {print $2}')" 1.3.6
  command -v crane > /dev/null || echec "crane absent"
  attendu "clé des tâches présente (test -s, jamais lue ici)" "$([ -s "$S/taches.key" ] && echo présente || echo absente)" présente
  echo "## entrées hors de git (hors de \$W, que le démontage efface)"
  attendu "archive Go amont (sha256)" "$(sha256sum < "$GO_ARCHIVE_FICHIER" | cut -c1-64)" "$GO_SHA"
  read -r s c f depot < <(graine_disposition) || echec "disposition de la graine (${GRAINE_OCI/#$HOME/\~})"
  attendu "graine ${GRAINE:0:15} (disposition de G1, sha256 contrôlés) : couches ; couche racine" "$s $c" "2 $RACINE_GRAINE"
  echo "## fichiers signés, vérifiés contre la clé publique des tâches"
  while IFS='|' read -r f depot sha att tag; do
    attendu "${f##*/} (sha256)" "$(sha256sum < "$b/$f" | cut -c1-64)" "$sha"
    case $depot in tekton/tasks/*) c=task ;; *) c=pipeline ;; esac
    if tkn "$c" verify "$b/$f" -K "$P/taches.pub" > "$RB/verif.out" 2>&1; then echo "OK   ${f##*/} : signature acceptée"
    else echec "${f##*/} : signature refusée ($(grep -m1 '^Error' "$RB/verif.out" | cut -c1-120))"; fi
    n=$((n + 1))
  done <<< "$F_TACHES
$F_PIPE_FERMETURE
$F_PIPE_BUILDER
$F_TACHE_DEB
$F_PIPE_DEB"
  find "$RB/verif.out" -delete
  attendu "fichiers signés contrôlés" "$n" 8
  echo "## dépôt : scripts repris et poc/packaging sans modification hors commit"
  for s in $REPRIS; do
    attendu "${s} égal à HEAD" "$(git -C "$repo" status --porcelain -- "poc/bricks/$s" | wc -l)" 0
  done
  attendu "poc/packaging égal à HEAD" "$(git -C "$repo" status --porcelain -- poc/packaging | wc -l)" 0
  attendu "liste revue égale à HEAD" "$(git -C "$repo" status --porcelain -- poc/bricks/08-trust-plane/politique/porte/taches.yml | wc -l)" 0
  attendu "type de l'artefact de packaging (TYPE de deb-go-4.sh)" "$(sed -n 's/^TYPE=\([^ ]*\).*/\1/p' "$h/deb-go-4.sh")" "$TYPE_PKG"
  echo "## ordre des références des fichiers signés (chaque référence produite avant l'étape qui la contrôle)"
  ordre_references
  echo "## accord"
  accord
  echo "HEAD $(git -C "$repo" rev-parse --short=8 HEAD)"
}

graine_disposition() { # hôte seul : manifeste, configuration et couches de la graine, puis .sig et .att, contrôlés par sha256
  python3 -I - "$GRAINE_OCI" "${GRAINE#sha256:}" <<'PYG'
import hashlib, json, sys
o, d = sys.argv[1], sys.argv[2]
b = lambda x: f"{o}/blobs/sha256/{x}"
h = lambda x: hashlib.sha256(open(b(x), "rb").read()).hexdigest()
def manifeste(x):
    assert h(x) == x, x
    m = json.load(open(b(x)))
    for y in [m["config"]] + m["layers"]:
        assert h(y["digest"][7:]) == y["digest"][7:], y["digest"]
    return m
m = manifeste(d)
idx = {(e.get("annotations") or {}).get("org.opencontainers.image.ref.name"): e["digest"][7:] for e in json.load(open(f"{o}/index.json"))["manifests"]}
s, a = idx[f"sha256-{d}.sig"], idx[f"sha256-{d}.att"]
manifeste(s); manifeste(a)
print(len(m["layers"]), m["layers"][0]["digest"], s, a)
PYG
}
etape_graine() { # B1 (C5 de la 16, à la place de « 06 (S1, amorce) ») : commandes d'oras de C1 (c1-graine.sh, copie), compte poc-ecriture
  local c r s a e
  read -r c r s a < <(graine_disposition) || echec "disposition de la graine (${GRAINE_OCI/#$HOME/\~})"
  attendu "graine : couches ; couche racine (disposition de G1)" "$c $r" "2 $RACINE_GRAINE"
  auth_ouvrir
  oras cp --from-oci-layout "$GRAINE_OCI@$GRAINE" "$REG_HOTE/$DEPOT_GRAINE@$GRAINE" --to-ca-file "$P/ca-poc.crt" --to-registry-config "$TD/auth/docker/config.json" \
    > "$TD/oras-graine.out" 2>&1 < /dev/null || echec "oras cp de la graine : $(tail -n 2 "$TD/oras-graine.out" | tr '\n' ' ')"
  for e in sig att; do
    oras cp --from-oci-layout "$GRAINE_OCI:sha256-${GRAINE#sha256:}.$e" "$REG_HOTE/$DEPOT_GRAINE:sha256-${GRAINE#sha256:}.$e" --to-ca-file "$P/ca-poc.crt" --to-registry-config "$TD/auth/docker/config.json" \
      > "$TD/oras-graine-$e.out" 2>&1 < /dev/null || echec "oras cp de .$e : $(tail -n 2 "$TD/oras-graine-$e.out" | tr '\n' ' ')"
  done
  attendu "graine relue (anonyme)" "$(present "$DEPOT_GRAINE@$GRAINE")" "$GRAINE"
  attendu ".sig relue (anonyme)" "$(present "$DEPOT_GRAINE:sha256-${GRAINE#sha256:}.sig")" "sha256:$s"
  attendu ".att relue (anonyme)" "$(present "$DEPOT_GRAINE:sha256-${GRAINE#sha256:}.att")" "sha256:$a"
}

etape_sources() { # B3, après s4b.sh taches_sources sources
  attendu "fermeture des sources ($W/s4b-06/sources-1.digest)" "$(cat "$W/s4b-06/sources-1.digest")" "$SOURCES_ATTENDUES"
  attendu "fermeture des sources présente dans Zot" "$(present "builds/fermetures/sample-app-sources@$SOURCES_ATTENDUES")" "$SOURCES_ATTENDUES"
}

charger_reseau() { # B6 : etape_reseau de pipeline-go.sh, liste des tâches et des dépôts étendue au deb (banc du script frère)
  mkdir -p "$TD/reseau"
  extraire "$h/pipeline-go.sh" "$TD/reseau/fonctions.sh" etape_reseau
  remplacer_texte "$TD/reseau/fonctions.sh" \
    'for t in preparer-builder:"builds-sans-internet":"" construire-builder:"builds-sans-internet":"builder-sans-sortie"; do' \
    'for t in preparer-builder:"builds-sans-internet":"" construire-builder:"builds-sans-internet":"builder-sans-sortie" preparer-deb:"builds-sans-internet":"" construire-deb:"builds-sans-internet":"construction-deb-sans-sortie" prefetch-deb:"prefetch-deb-sortie":""; do' 1
  remplacer_texte "$TD/reseau/fonctions.sh" \
    'for t in tekton/pipelines/builder-sbuild tekton/tasks/preparer-builder tekton/tasks/construire-builder; do' \
    'for t in tekton/pipelines/builder-sbuild tekton/tasks/preparer-builder tekton/tasks/construire-builder tekton/pipelines/prefetch-deb-sample-app tekton/pipelines/sample-app-deb tekton/tasks/prefetch-deb tekton/tasks/preparer-deb tekton/tasks/construire-deb; do' 1
}
etape_reseau() { # B6, lecture seule
  charger_reseau
  ( T=$TD/reseau
    . "$T/fonctions.sh"
    etape_reseau )
}

etape_taches() { republier "$F_TACHES"; }            # B5a
etape_pipeline_fermeture() { republier "$F_PIPE_FERMETURE"; }   # B5a, après les tâches
etape_pipeline_builder() { republier "$F_PIPE_BUILDER"; }   # B5b
etape_tache_deb() { republier "$F_TACHE_DEB"; }      # B5c
etape_pipeline_deb() { republier "$F_PIPE_DEB"; }    # B5d

charger_go() { # B4 : fonction pousser et constantes d'entree-go.sh
  mkdir -p "$TD/go"
  extraire "$h/entree-go.sh" "$TD/go/fonctions.sh" pousser
  constantes "$h/entree-go.sh" "$TD/go/constantes.sh" V SRC DEPOT TAG TYPE CREE
}
go_local() { # B4, hôte seul : deux layouts OCI locaux (étape local d'entree-go.sh), digest égal à l'attendu ; dans un sous-shell chargé
  local d1 d2
  attendu "archive (sha256)" "$(sha256sum < "$SRC/$V" | cut -c1-64)" "$GO_SHA"
  d1=$(pousser "$TD/go/l1:$TAG" --oci-layout); d2=$(pousser "$TD/go/l2:$TAG" --oci-layout)
  attendu "deux layouts locaux, même digest, égal à l'attendu" "$d1 $d2" "$GO_ARCHIVE $GO_ARCHIVE"
}
etape_go() { # B4 : logique d'entree-go.sh local et publier (fonction pousser extraite), dans le dossier de ce TAG
  local d1 d2 a
  accord
  charger_go
  ( . "$TD/go/constantes.sh"; . "$TD/go/fonctions.sh"
    go_local
    d1=$(present "$DEPOT:$TAG")
    [ "$d1" != "$GO_ARCHIVE" ] || { echo "OK   $DEPOT:$TAG déjà présent sur $d1 (reprise) : rien n'est poussé"; exit 0; }
    attendu "$DEPOT:$TAG avant" "$d1" absent
    auth_ouvrir
    a=(--ca-file "$P/ca-poc.crt" --registry-config "$TD/auth/docker/config.json")
    d1=$(pousser "$REG_HOTE/$DEPOT:$TAG" "${a[@]}"); d2=$(pousser "$REG_HOTE/$DEPOT:$TAG" "${a[@]}")
    attendu "deux poussées dans Zot, même digest, égal à l'attendu" "$d1 $d2" "$GO_ARCHIVE $GO_ARCHIVE"
    mkdir "$TD/go/tire"
    (cd "$TD/go/tire" && oras pull "${a[@]}" --no-tty "$REG_HOTE/$DEPOT@$d1" > /dev/null)
    attendu "archive tirée par digest égale à l'originale" "$(sha256sum < "$TD/go/tire/$V" | cut -c1-64)" "$GO_SHA" )
}

charger_builder() { # B7 : etape_pipeline de pipeline-go.sh sans E12 (749d746c, builder de S4a, que (b) ne reconstruit plus)
  mkdir -p "$TD/builder"
  extraire "$h/pipeline-go.sh" "$TD/builder/fonctions.sh" pr_json fin_pr val mesure borne attendu etape_pipeline
  constantes "$h/pipeline-go.sh" "$TD/builder/constantes.sh" IMAGE GO_SHA PVC PR ECARTS
  python3 -I - "$TD/builder/fonctions.sh" <<'PY'
import sys
f = sys.argv[1]; l = open(f, encoding='utf-8').read().split('\n')
i = [k for k, x in enumerate(l) if 'mesure "E12 ' in x]
if len(i) != 1 or not l[i[0]].rstrip().endswith('\\'):
    sys.exit('KO   E12 : forme inattendue dans etape_pipeline')
del l[i[0]:i[0] + 2]
open(f, 'w', encoding='utf-8').write('\n'.join(l))
PY
  echo "${PIPE_BUILDER}" > "$TD/builder/pipeline.ref"
  echo "${PIPE_BUILDER#*@}" > "$TD/builder/builder-sbuild.bundle-predit"
}
etape_builder() {
  charger_builder
  ( T=$TD/builder
    . "$T/constantes.sh"; . "$T/fonctions.sh"
    etape_pipeline )
}

charger_fermeture() { # B8 : etape_pipeline de fermeture-go.sh, sans ligne retirée
  mkdir -p "$TD/fermeture"
  extraire "$h/fermeture-go.sh" "$TD/fermeture/fonctions.sh" pr_json fin_pr attendu mesure etape_pipeline
  constantes "$h/fermeture-go.sh" "$TD/fermeture/constantes.sh" PRS ECARTS
  echo "$PIPE_FERMETURE" > "$TD/fermeture/pipeline.ref"
  echo "$FERMETURE_ATTENDUE" > "$TD/fermeture/fermeture-predite"
}
etape_fermeture() {
  charger_fermeture
  ( T=$TD/fermeture
    . "$T/constantes.sh"; . "$T/fonctions.sh"
    etape_pipeline )
}

etape_packaging() { # B9 : poc/packaging (après D1), commande de deb-go-4.sh publier ; d4b7f14c exigé, deux poussées
  local d1 d2 a
  accord
  d1=$(present entrees/sample-app/packaging-deb:07d-4)
  [ "$d1" != "$PACKAGING_ATTENDU" ] || { echo "OK   packaging-deb:07d-4 déjà présent sur $d1 (reprise) : rien n'est poussé"; return 0; }
  attendu "entrees/sample-app/packaging-deb:07d-4 avant" "$d1" absent
  auth_ouvrir
  a=(--ca-file "$P/ca-poc.crt" --registry-config "$TD/auth/docker/config.json")
  publier_une() {
    local f=() x
    while IFS= read -r x; do f+=("$x:$TYPE_PKG.file"); done < <(cd "$repo/poc/packaging" && { find debian -type f; echo verrou-deb.txt; } | sort)
    (cd "$repo/poc/packaging" && oras push "${a[@]}" --no-tty --format go-template='{{.digest}}' --artifact-type "$TYPE_PKG" \
      --annotation "org.opencontainers.image.created=1970-01-01T00:00:00Z" "$REG_HOTE/entrees/sample-app/packaging-deb:07d-4" "${f[@]}")
  }
  d1=$(publier_une); d2=$(publier_une)
  attendu "deux poussées sous :07d-4, même digest, égal à l'attendu" "$d1 $d2" "$PACKAGING_ATTENDU $PACKAGING_ATTENDU"
  mkdir "$TD/packaging-tire"
  (cd "$TD/packaging-tire" && oras pull "${a[@]}" --no-tty "$REG_HOTE/entrees/sample-app/packaging-deb@$d1" > /dev/null)
  attendu "fichiers tirés par digest égaux à poc/packaging" \
    "$(cd "$TD/packaging-tire" && find . -type f -printf '%P\n' | sort | xargs sha256sum | sha256sum | cut -c1-64)" \
    "$(cd "$repo/poc/packaging" && { find debian -type f; echo verrou-deb.txt; } | sort | xargs sha256sum | sha256sum | cut -c1-64)"
}

charger_deb() { # B10 : etape_pipeline de construction-go-4.sh, sans ligne retirée ; R et SUF sur ce TAG
  mkdir -p "$TD/deb"
  extraire "$h/construction-go-4.sh" "$TD/deb/fonctions.sh" pr_json fin_pr attendu mesure pipego_rempli etape_pipeline
  constantes "$h/construction-go-4.sh" "$TD/deb/constantes.sh" PIPEGO DIGEST_ATTENDU COMMIT DEPOT_GIT PRS ECARTS
}
etape_deb() {
  charger_deb
  ( T=$TD/deb R=$RB SUF=
    . "$T/constantes.sh"; . "$T/fonctions.sh"
    attendu "PIPEGO de construction-go-4.sh" "$PIPEGO" "$PIPE_DEB"
    attendu "DIGEST_ATTENDU de construction-go-4.sh" "$DIGEST_ATTENDU" "$DEB_ATTENDU"
    etape_pipeline )
}

# --- variantes (bancs B11, B12, B14), plus les chemins : script relu dans le dépôt, écrit sous $TD/variantes, journaux dans $RB ---
variante_s4d3() { # B11 : trois substitutions (PIPE_DEB, DEB_DIGEST, s4d-deb-1) ; h06 en clair ; journaux par RESULTATS
  local v=$TD/variantes/s4d3.sh
  mkdir -p "$TD/variantes"; cp "$h06/s4d3.sh" "$v"
  remplacer_texte "$v" 'PIPE_DEB=$(cat "$W/s4d-06/pipeline.ref" 2>/dev/null || true)' \
    "PIPE_DEB=$PIPE_DEB   # rejeu go-amont, B11 : pipeline 1.0.0-4 (construction-go-4-bundle_pipeline.log)" 1
  remplacer_texte "$v" 'DEB_DIGEST=sha256:60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e ' "DEB_DIGEST=$DEB_ATTENDU " 1
  remplacer_texte "$v" 's4d-deb-1' 's6-07d-deb4-1' 11
  remplacer_texte "$v" 'h06=$(cd "$(dirname "$0")" && pwd)' "h06=$h06   # rejeu go-amont : variante hors de 06-deb-sbuild" 1
  if bash -n "$v"; then echo "OK   variante de s4d3.sh : syntaxe"; else echec "variante de s4d3.sh : syntaxe"; fi
}
variante_s6a() { # B12 : DEB_REF de 60f25f5c à 17cc214b ; h06 en clair ; R (journaux, relus par grafana) dans $RB
  local v=$TD/variantes/s6a.sh
  mkdir -p "$TD/variantes"; cp "$h06/s6a.sh" "$v"
  remplacer_texte "$v" 60f25f5c3fb58b7c4be625c4e20222aeef35b1490f18af4f58cadc1e27f8279e "${DEB_ATTENDU#sha256:}" 1
  # Rejeu go-amont-1-reprise-2 (01/12, arrêt à « 07d (scan_periodique) ») : nom et sha256 du fichier deb, cherchés en dur dans
  # analyser.log (periodique l. 367, grafana l. 503) ; le deb 1.0.0-4 est celui de construction-go-4.sh (DEB_ATTENDU, l. 71).
  remplacer_texte "$v" sample-app_1.0.0-2_amd64.deb sample-app_1.0.0-4_amd64.deb 3
  remplacer_texte "$v" f66bbeb2aba31e5220b332ff3941697dce7660259aa182047a58e77f4f51892b "$DEB_FICHIER_SHA" 1
  remplacer_texte "$v" 'h06=$(cd "$(dirname "$0")" && pwd)' "h06=$h06   # rejeu go-amont : variante hors de 06-deb-sbuild" 1
  remplacer_texte "$v" 'R=$h06/resultats' "R=$RB   # rejeu go-amont : journaux de ce TAG" 1
  if bash -n "$v"; then echo "OK   variante de s6a.sh : syntaxe"; else echec "variante de s6a.sh : syntaxe"; fi
}
variante_porte() { # B14 : DEB06 et le bloc J3 retirés (awk du banc) ; h en clair ; T et R sur ce TAG
  local v=$TD/variantes/porte-go-9.sh
  mkdir -p "$TD/variantes"
  awk '/^DEB06=/ {next} /echo "## deb en service \$DEB06/ {s = 1} s && /^  echo "écarts : / {s = 0} s {next} {print}' "$h/porte-go-9.sh" > "$v"
  attendu "variante de porte-go-9.sh : lignes retirées, ajoutées" "$(diff "$h/porte-go-9.sh" "$v" | grep -c '^<') $(diff "$h/porte-go-9.sh" "$v" | grep -c '^>')" "6 0"
  remplacer_texte "$v" 'h=$(cd "$(dirname "$0")" && pwd)' "h=$h   # rejeu go-amont : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$h/resultats' "R=$RB   # rejeu go-amont : journaux de ce TAG" 1
  remplacer_texte "$v" 'T=$HOME/.cache/supply-chain-poc/07d/porte-go-9' "T=$TD/porte   # rejeu go-amont : dossier de ce TAG" 1
  if bash -n "$v"; then echo "OK   variante de porte-go-9.sh : syntaxe"; else echec "variante de porte-go-9.sh : syntaxe"; fi
}

etape_declencheurs() { # B11 : variante de s4d3.sh ; porte de s4d3.sh relève de B14
  variante_s4d3
  bash "$TD/variantes/s4d3.sh" retirer prealables deployer chemins
}

etape_scan_periodique() { # B12 : attente hors de la fenêtre des passages planifiés (hors_fenetre de s6a.sh), puis periodique
  local hh a
  variante_s6a
  hh=$(date -u +%H)
  case $hh in
    09|10|11|12) a=$(( $(date -u -d 'today 13:00' +%s) - $(date +%s) ))
      echo "## fenêtre des passages planifiés ($hh h UTC) : attente de $a s, jusqu'à 13:00 UTC"
      sleep "$a" ;;
  esac
  bash "$TD/variantes/s6a.sh" periodique
}
etape_scan_fraicheur() { variante_s6a; bash "$TD/variantes/s6a.sh" fraicheur; }
etape_scan_grafana() { variante_s6a; bash "$TD/variantes/s6a.sh" grafana; }

charger_vsa() { # B13 : fonctions et constantes de rejeu-go-4.sh, chemins 07d/e9 sur ce TAG, copie du manifeste sous $T
  mkdir -p "$TD/e9"
  extraire "$h/rejeu-go-4.sh" "$TD/e9/fonctions.sh" vider hors_zot connexions anon etape_pousser_vsa etape_lire_vsa
  constantes "$h/rejeu-go-4.sh" "$TD/e9/constantes.sh" DEB_DIGEST DEB_SUJET ZOT CA R08 TYPE_VSA DEPOT_VSA TYPE_BUNDLE R10 SECRETS10
  remplacer_texte "$TD/e9/fonctions.sh" '"$HOME"/.cache/supply-chain-poc/07d/e9/?*' '"$TD"/e9/?*' 1
  remplacer_texte "$TD/e9/fonctions.sh" '~/.cache/supply-chain-poc/07d/e9' '"$TD"/e9' 7
  remplacer_texte "$TD/e9/fonctions.sh" '  cp "$x/manifeste.json" "$R/e9-vsa-manifeste.json"' '  cp "$x/manifeste.json" "$T/e9-vsa-manifeste.json"
  cmp -s "$x/manifeste.json" "$R/e9-vsa-manifeste.json" || { echo "REFUS : manifeste reconstruit différent de resultats/e9-vsa-manifeste.json (git) ; rien poussé"; exit 1; }
  echo "OK   manifeste reconstruit égal à resultats/e9-vsa-manifeste.json (git), avant le push"' 1
}
etape_pousser_vsa() { # B13, ACCORD NOMMÉ : push par poc-replay ; manifeste égal à l'octet à celui de git (5bca79d7)
  accord
  charger_vsa
  ( T=$TD/e9 R=$h/resultats
    . "$TD/e9/constantes.sh"; . "$TD/e9/fonctions.sh"
    attendu "DEB_DIGEST de rejeu-go-4.sh" "$DEB_DIGEST" "$DEB_ATTENDU"
    etape_pousser_vsa
    attendu "digest du manifeste" "sha256:$(sha256sum < "$T/e9-vsa-manifeste.json" | cut -c1-8)" "$VSA_ATTENDUE" )
}
etape_lire_vsa() {
  charger_vsa
  ( T=$TD/e9 R=$h/resultats
    . "$TD/e9/constantes.sh"; . "$TD/e9/fonctions.sh"
    etape_lire_vsa )
}

etape_porte() { # B14 : variante de porte-go-9.sh juger (J0, J1, J2) ; après J6 (liste revue sans 746c2e11 ni 3726ff0b), B12, B13
  accord
  variante_porte
  bash "$TD/variantes/porte-go-9.sh" juger
}

# --- la 09 dans le rejeu (cadrage rejeu-go-amont-09-cadrage.md) ---
variante_openbao() { # 09 : chemins de ce TAG ; secret lien dans $S09 ; clé publique et journaux dans $RB
  local v=$TD/variantes/openbao-lien-go.sh
  mkdir -p "$TD/variantes"; cp "$h/openbao-lien-go.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$h   # rejeu go-amont : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # rejeu go-amont : journaux et clé publique lien de ce TAG" 1
  remplacer_texte "$v" 'S9=$HOME/.cache/supply-chain-poc/07d/secrets' "S9=$S09   # rejeu go-amont : secret lien de ce TAG" 1
  remplacer_texte "$v" 'ESSAI=$HOME/.cache/supply-chain-poc/07d/openbao-essai-signature' "ESSAI=$TD/openbao-essai-signature" 1
  if bash -n "$v"; then echo "OK   variante d'openbao-lien-go.sh : syntaxe"; else echec "variante d'openbao-lien-go.sh : syntaxe"; fi
}
variante_openpgp() { # 09 : dossiers de travail et journaux de ce TAG ; clé du PoC et racines de la 09 inchangées
  local v=$TD/variantes/openpgp-go-4.sh
  mkdir -p "$TD/variantes"; cp "$h/openpgp-go-4.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$h   # rejeu go-amont : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # rejeu go-amont : journaux de ce TAG" 1
  remplacer_texte "$v" 'O4=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4' "O4=$TD/openpgp-go-4" 1
  remplacer_texte "$v" 'ENTREE=$HOME/.cache/supply-chain-poc/07d/openpgp-go-4-entree' "ENTREE=$TD/openpgp-go-4-entree" 1
  # C5 de la 16 (décision O, « Graine (Reco.) ») : second passage dans la couche racine de la graine, à la place de l'amorce ;
  # les noms de la couche racine commencent par ./ (tar -t) : retirés de la liste lue par les préalables (openpgp-predictions.md)
  remplacer_texte "$v" 'OCI=$HOME/.cache/supply-chain-poc/08/telechargements/oci/amont' "OCI=${GRAINE_OCI%/*}" 1
  remplacer_texte "$v" 'DEB_M=7378260c0a098d27ac206225db5e7d92b8c7c84ea7afccc86eeb513756bbd392' "DEB_M=${GRAINE#sha256:}" 1
  remplacer_texte "$v" '$OCI/library/debian' '$OCI/sbuild-debian13' 3
  remplacer_texte "$v" 'assert len(j["layers"]) == 1, "une seule couche attendue"' "assert (len(j[\"layers\"]) == 2 and j[\"layers\"][0][\"digest\"] == \"$RACINE_GRAINE\") if m == \"${GRAINE#sha256:}\" else len(j[\"layers\"]) == 1, \"couche racine en tête pour la graine, couche unique sinon\"" 1
  remplacer_texte "$v" 't=$(tar -tf "$OCI/sbuild-debian13/blobs/sha256/$l")' 't=$(tar -tf "$OCI/sbuild-debian13/blobs/sha256/$l" | sed "s#^[.]/##")' 1
  if bash -n "$v"; then echo "OK   variante d'openpgp-go-4.sh : syntaxe"; else echec "variante d'openpgp-go-4.sh : syntaxe"; fi
}
variante_lien_py() { # 09 : H09 en clair ; dépôt signé et journaux relus de ce TAG (deb.log : lignes E3 s6-07d-deb4-N de B10)
  local v=$TD/variantes/lien-go-4.py
  mkdir -p "$TD/variantes"; cp "$h/lien-go-4.py" "$v"
  remplacer_texte "$v" 'H09 = os.path.join(os.path.dirname(ICI), "09-openpgp-signing")' "H09 = \"$b/09-openpgp-signing\"  # rejeu go-amont" 1
  remplacer_texte "$v" 'O4 = os.path.expanduser("~/.cache/supply-chain-poc/07d/openpgp-go-4/signer")' "O4 = \"$TD/openpgp-go-4/signer\"  # rejeu go-amont" 1
  remplacer_texte "$v" '"07d-deb-go126/resultats/construction-go-4-pipeline.log"' "\"07d-deb-go126/resultats/rejeu-bloc-$TAG/deb.log\"" 1
  remplacer_texte "$v" '"07d-deb-go126/resultats/openpgp-go-4-signer.log"' "\"07d-deb-go126/resultats/rejeu-bloc-$TAG/openpgp-go-4-signer.log\"" 1
  # syntaxe par ast.parse : rien n'est écrit à côté de la variante (py_compile écrirait __pycache__)
  if python3 -I -c 'import ast, sys; ast.parse(open(sys.argv[1], encoding="utf-8").read())' "$v"; then
    echo "OK   variante de lien-go-4.py : syntaxe"; else echec "variante de lien-go-4.py : syntaxe"; fi
}
variante_signes() { # 09 : chemins de ce TAG ; SPKI de la clé lien relue dans le journal cle_lien de ce TAG ; clé de Chains de l'arbre
  local v=$TD/variantes/signes-go-4.sh s
  # || true : sous set -e, l'affectation s'arrêterait en silence sur un journal absent (mesuré, banc -2 de la 09)
  s=$(sed -n -E 's/.*clé publique exportée : .* SPKI sha256 ([0-9a-f]{64})\)$/\1/p' "$RB/openbao-lien-go-cle_lien.log" 2> /dev/null || true)
  [ "$(grep -c . <<<"$s")" = 1 ] && [ -n "$s" ] || echec "SPKI de la clé lien absente ou ambiguë dans $RB/openbao-lien-go-cle_lien.log (lien_cle d'abord)"
  echo "OK   SPKI de la clé lien relue dans le journal cle_lien de ce TAG : ${s:0:16}…"
  variante_lien_py
  cp "$h/signes-go-4.sh" "$v"
  remplacer_texte "$v" 'here=$(cd "$(dirname "$0")" && pwd)' "here=$h   # rejeu go-amont : variante hors de 07d-deb-go126" 1
  remplacer_texte "$v" 'R=$here/resultats' "R=$RB   # rejeu go-amont : journaux, prédicats et énoncés de ce TAG" 1
  remplacer_texte "$v" 'PY=$here/lien-go-4.py' "PY=$TD/variantes/lien-go-4.py" 1
  remplacer_texte "$v" 'S7=$HOME/.cache/supply-chain-poc/07d/secrets ' "S7=$S09 " 1
  remplacer_texte "$v" 'W=$HOME/.cache/supply-chain-poc/07d/signes-go-4' "W=$TD/signes-go-4" 1
  remplacer_texte "$v" 'SPKI_LIEN=b253b5cad8a16b052b63cd3d248009118d9a30a9eb408c92f7c5415ac0b0bda4' "SPKI_LIEN=$s" 1
  # Réserve écrite au cadrage : le rejeu réécrit la clé publique de Chains sans la commiter ; elle n'est pas comparée à un commit.
  # La vérification réelle reste cosign verify-attestation des enveloppes de Chains avec cette clé (fonction chains).
  remplacer_texte "$v" 'm=$(git -C "$TOP" show "$CHAINS_REF:poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem" | sha256sum | cut -c1-64)' \
    'm=$(sha256sum < "$CLE_CHAINS" | cut -c1-64)   # rejeu go-amont : clé de l'"'"'arbre, réécrite par le rejeu' 1
  remplacer_texte "$v" 'égal au fichier du commit $CHAINS_REF (rejeu)' "clé de l'arbre de travail (rejeu go-amont, non comparée à un commit)" 1
  if bash -n "$v"; then echo "OK   variante de signes-go-4.sh : syntaxe"; else echec "variante de signes-go-4.sh : syntaxe"; fi
}
etape_lien_cle() { accord; variante_openbao; ACCORD=$ACCORD bash "$TD/variantes/openbao-lien-go.sh" cle_lien; }
etape_lien_acces() { accord; variante_openbao; ACCORD=$ACCORD bash "$TD/variantes/openbao-lien-go.sh" acces_lien; }
etape_openpgp_prealables() { variante_openpgp; bash "$TD/variantes/openpgp-go-4.sh" prealables; }
etape_openpgp_signer() { accord; variante_openpgp; ACCORD=$ACCORD bash "$TD/variantes/openpgp-go-4.sh" signer; }
etape_signes_construire() { variante_signes; bash "$TD/variantes/signes-go-4.sh" construire; }
etape_signes_publier() { accord; variante_signes; ACCORD=$ACCORD bash "$TD/variantes/signes-go-4.sh" publier; }
etape_signes_attester() { accord; variante_signes; ACCORD=$ACCORD bash "$TD/variantes/signes-go-4.sh" attester; }
etape_signes_verifier() { variante_signes; bash "$TD/variantes/signes-go-4.sh" verifier; }

E="entree graine sources reseau taches pipeline_fermeture go pipeline_builder builder tache_deb fermeture packaging pipeline_deb deb declencheurs
scan_periodique scan_fraicheur scan_grafana pousser_vsa lire_vsa porte
lien_cle lien_acces openpgp_prealables openpgp_signer signes_construire signes_publier signes_attester signes_verifier"
[ $# = 1 ] && [[ " ${E//$'\n'/ } " == *" $1 "* ]] || { echo "usage : TAG=<tag> $0 ${E//[$'\n ']/|}" >&2; exit 2; }
J=$RB/$1.log
[ ! -e "$J" ] || { echo "journal déjà présent, jamais réécrit : ${J/#$HOME/\~} (un TAG neuf par tentative)" >&2; exit 2; }
[ "$1" = entree ] || [ -s "$RB/entree.log" ] || { echo "étape entree absente pour ce TAG (avant le démontage)" >&2; exit 2; }
mkdir -p "$RB"
chrono "07d rejeu-bloc $TAG $1"
{ echo "# ${0##*/} $1, TAG $TAG, $(date -u +%Y-%m-%dT%H:%M:%SZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_$1"; echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"; } 2>&1 \
  | sed -u -e '/jeton\|token/I c\[ligne masquée : motif jeton|token]' -e "s#$HOME#~#g" | tee "$J"
rc=${PIPESTATUS[0]}
chrono "07d rejeu-bloc $TAG $1 fait" "code $rc"
exit "$rc"
