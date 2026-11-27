#!/usr/bin/env bash
# Brique 07d, révision 1.0.0-4 (27/11/2026), pas R5 et R6 : COPIE de construction-go.sh (sur avis du conseiller), qui reste figé sur
# la 1.0.0-3. Seul le packaging change (d4b7f14c, R3) : fermeture e47f8719 et construire-deb fc29f221 inchangées (R4,
# r4-inchanges-2.log) ; signer_tache et bundle_tache retirés. Changements : dossier 07d/construction-go-4 (construction-go.sh efface
# 07d/construction-go par des find à racine littérale) ; rendu de construire-deb lu dans 07d/deb-go-4 ; pipeline signée versionnée
# dans deb/sample-app-deb-4.signee.yaml (celle de la 1.0.0-3 reste à sa place) ; bundle sous le tag neuf :07d-4 ; PipelineRuns
# s6-07d-deb4-1 et -2 ; digests attendus de l'essai de la 1.0.0-4 ; témoin C5 (rendu 1.0.0-4 contre pipeline signée de la 1.0.0-3) ;
# TriggerTemplate attendu sur 517161f1 (étape 7) ; PIPEGO rempli après bundle_pipeline (étapes suivantes bloquées avant) ;
# journaux construction-go-4-<étape>.log.
# Brique 07d, étape 6 de la carte, troisième partie : construire-deb re-signée sur l'image de builder 627a3614 (seule la ligne image
# change, deb-go.sh P3), puis pipeline sample-app-deb de la 06 (gabarit inchangé) rendue avec construire-deb 07d, le packaging
# corrigé (b11c99a9, deb-go-publier.log) et la fermeture à 158 paquets (fermeture-go.sh) ; preparer-deb@588617b8,
# publier-image@d21931f3 et la fermeture applicative 50dc73f7 inchangées. Écrit à sec le 26/11/2026 ; s4d.sh n'est pas modifié et
# son cache (s4d-06) est lu sans y écrire. Les déclencheurs (TriggerTemplate declencheurs/sample-app-deb, CronJob rattrapage-deb)
# ne sont pas touchés : les PipelineRuns de ce script portent leur propre nom (s6-07d-deb-1, -2).
#   prealables  hôte, Zot JETABLE (127.0.0.1:5080) : références de la liste revue ; témoins de la 06 (construire-deb et
#               preparer-deb versionnées : bundles 3726ff0b et 588617b8 reproduits ; pipeline du cache de s4d : rendu identique,
#               signature vérifiée, contenu = rendu, bundle ed471138 reproduit) ; construire-deb 07d = rendu de deb-go.sh ;
#               pipeline 07d rendue (construire-deb factice) : écart avec la 06 limité aux lignes attendues
#   signer_tache  hôte seul, ACCORD NOMMÉ : construire-deb 07d signée une fois (reprise si signée), vérifiée, contenu = rendu,
#               négatif, bundle prédit (Zot jetable, deux poussées), signature versionnée deb/construire-deb.signee.yaml
#   bundle_tache  ÉCRITURE dans le vrai Zot, ACCORD NOMMÉ : tekton/tasks/construire-deb:07d, deux poussées, digest prédit
#   signer_pipeline  hôte seul, ACCORD NOMMÉ : pipeline rendue avec le bundle de construire-deb 07d, signée une fois, contrôles,
#               bundle prédit, signature versionnée deb/sample-app-deb.signee.yaml
#   bundle_pipeline  ÉCRITURE dans le vrai Zot, ACCORD NOMMÉ : tekton/pipelines/sample-app-deb:07d, deux poussées, digest prédit
#   preparer    hôte seul, lecture anonyme de Zot : sections de preparer-deb (inchangée) jouées sur le packaging b11c99a9, la fermeture
#               à 158 et la fermeture applicative tirés par digest ; arbre comparé aux entrées du pod d'essai (deb-go.sh)
#   admission   cluster, dry-run serveur (rien créé) du premier PipelineRun ; bundles publiés relus ; déclencheurs inchangés
#   pipeline    cluster et Zot, ACCORD NOMMÉ : deux PipelineRuns l'un après l'autre (s6-07d-deb-1, -2 ; podTemplate de s4d.sh, Kata
#               pour construire) ; artefact égal au digest attendu de l'essai, deux fois ; Chains
#   comparaison lecture dans Zot, puis hôte : deb des deux artefacts égal à celui de l'essai ; Installed-Build-Depends = verrou de la variante
#   provenance  lecture dans Zot : provenance du premier PipelineRun vérifiée (clé de Chains), source, entrées, image, tâches, Kata ;
#               clé des tâches refusée La liste revue (08) reçoit la référence de
# construire-deb 07d à la main, après signer_tache et avant bundle_pipeline (commit relu par le propriétaire).
# Prédictions : resultats/construction-go-predictions.md, commitées avant tout lancement.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/construction-go-4.sh <étape>   (journal : resultats/construction-go-4-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, W, S, P, bundle, listee, auth_zot
R=$h/resultats
D06=$h/../06-deb-sbuild/deb
S4D=$W/s4d-06                                       # cache de s4d (reprise du 23/11) : lu, jamais écrit
TD=$HOME/.cache/supply-chain-poc/07d/deb-go-4        # deb-go-4.sh : rendu de construire-deb 07d, entrées de l'essai
TF=$HOME/.cache/supply-chain-poc/07d/fermeture-go    # fermeture-go.sh : fermeture publiée
T=$HOME/.cache/supply-chain-poc/07d/construction-go-4
SIG_CD=$h/deb/construire-deb.signee.yaml
SIG_PIPE=$h/deb/sample-app-deb-4.signee.yaml
SIG_PIPE3=$h/deb/sample-app-deb.signee.yaml   # pipeline signée de la 1.0.0-3 (lue seulement, témoin C5)
mkdir -p "$T" "$R" "$h/deb"

PREPARER=$REG/tekton/tasks/preparer-deb@sha256:588617b8382513c3aa5b2d79de8f45324ab6cfdc2b6009664ab0a50e1123c492
CD06=$REG/tekton/tasks/construire-deb@sha256:3726ff0b116cb6f4e13a44de69ca7a9be84061f4f70585783932f2685c79d10a
PUBLIER=$REG/tekton/tasks/publier-image@sha256:d21931f3807b4306a55a20488c9c6db1ef33613fa3143207f95fd7428c16b36b
FERM06=$REG/builds/fermetures/sample-app-deb@sha256:bb7599a2e1cde30770fdb4405a5f9cce94de5ea5b12c358e512dfbe7d5b9f290
SOURCES=$REG/builds/fermetures/sample-app-sources@sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
PKG06=$REG/entrees/sample-app/packaging-deb@sha256:f0ed7a71cfcc72e15f2c91d0ec6d81f4452bf6627d3dec40a5a7ceac6dcfe88f
PKGGO=$REG/entrees/sample-app/packaging-deb@sha256:d4b7f14ce56bd01f8ad9c198646e449b9383fa4f99e561a4de03613e2bdfe5d3   # R3, deb-go-4-publier.log
IMAGE=$REG/builds/sample-app-deb
PIPE06=sha256:ed471138e467430295079b4cbbafbc9213626d0c4804f34c6e329763122ccda6   # TriggerTemplate declencheurs/sample-app-deb
FACTICE=sha256:$(printf '0%.0s' {1..64})
# Publiés par la 07d (constantes, pas lectures du cache : date_conf de la 20 ne voit que git)
FERMGO=$REG/builds/fermetures/sample-app-deb@sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7   # fermeture-go-pipeline.log
CDGO=$REG/tekton/tasks/construire-deb@sha256:fc29f22135579b10b6f725118106dde69d0d10a0624d97784e60c68de49bfbcb          # construction-go-bundle_tache.log
PIPEGO3=sha256:517161f10f779091f26f010b62b007e7472ac5ebd4339c26ad1fd2835e2b3e9b   # pipeline 1.0.0-3 (TriggerTemplate depuis l'étape 7)
PIPEGO=$REG/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af   # pipeline 1.0.0-4 (construction-go-4-bundle_pipeline.log)
pipego_rempli() { case $PIPEGO in *A_REMPLIR*) echo "KO   PIPEGO à remplir après bundle_pipeline" >&2; exit 1 ;; esac; }
BUILDER=$REG/builds/builders/sbuild-debian13@sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e   # étape 5
DIGEST_ATTENDU=sha256:17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6   # manifeste du pod d'essai (deb-go-4-analyse.log)
DEB_ATTENDU=b87f58bde5308977bc4ef4f3aebd05c9ab14cfa4626fe2b3ecd669a6acd347cf            # deb du pod d'essai (1.0.0-4)
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f   # s4d.sh : main de workspace/sample-app (arbre 30e808ff = poc/sample-app)
DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
PRS="s6-07d-deb4-1 s6-07d-deb4-2"
ECARTS=0
CLE=$S/taches.key   # jamais lue ni affichée : passée à tkn
PUB=$P/taches.pub
ZJ=127.0.0.1:5080

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
sha() { sha256sum < "$1" | cut -c1-64; }
remplacer() { # source destination clé=valeur… : comme s4d.sh
  python3 -I - "$@" <<'FIN'
import sys
src, dst, *kv = sys.argv[1:]
paires = [a.split('=', 1) for a in kv]
r = []
for ligne in open(src, encoding='utf-8').read().split('\n'):
    if not ligne.lstrip().startswith('#'):
        for k, v in paires:
            ligne = ligne.replace(f'@{k}@', v)
    r.append(ligne)
open(dst, 'w', encoding='utf-8').write('\n'.join(r))
FIN
  ! grep -n '@[A-Z_]*@' "$2" | grep -v '^[0-9]*:#' || { echo "KO   variable non rendue dans ${2##*/}" >&2; exit 1; }
}
rendre_pipeline() { # destination construire fermeture packaging
  remplacer "$D06/sample-app-deb.yaml" "$1" "PREPARER=$PREPARER" "CONSTRUIRE=$2" "PUBLIER=$PUBLIER" \
    "FERMETURE_DEB=$3" "FERMETURE_SOURCES=$SOURCES" "PACKAGING=$4" "IMAGE=$IMAGE"
}
fermeture() { # fermeture à 158 publiée deux fois par fermeture-go.sh, égale à la prédite
  local a b c
  a=$(cat "$TF/fermeture-predite"); b=$(cat "$TF/s6-07d-fermeture-1.digest"); c=$(cat "$TF/s6-07d-fermeture-2.digest")
  [ "$a" = "$b" ] && [ "$a" = "$c" ] || { echo "KO   fermeture à 158 non publiée ou différente de la prédite ($a $b $c)" >&2; exit 1; }
  echo "$REG/builds/fermetures/sample-app-deb@$a"
}
verifie() { tkn "$1" verify "$2" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
norme() { # comme pipeline-go.sh et builder-go.sh
  yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
    | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)
    | if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'
}
egal() { if cmp -s <(norme "$1") <(norme "$2"); then echo égal; else diff <(norme "$1") <(norme "$2") | head -n 10 | sed 's/^/     /' >&2; echo différent; fi; }
negatif() { # genre nom fichier-signé motif remplacement : copie altérée, refusée
  sed "0,/$4/s//$5/" "$3" > "$T/alteree.yaml"
  attendu "$2 : la copie altérée diffère" "$(cmp -s "$3" "$T/alteree.yaml" && echo non || echo oui)" oui
  case $(verifie "$1" "$T/alteree.yaml") in refusée*) attendu "$2 : négatif, copie altérée" refusée refusée ;;
    *) attendu "$2 : négatif, copie altérée" acceptée refusée ;; esac
}
ZJPID=""
zj_demarrer() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/07d/construction-go-4/zot -delete
  mkdir -p "$T/zot/data"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5080" | .http.compat = ["docker2s2"]' "$repo/poc/bricks/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  trap 'kill $ZJPID 2> /dev/null || true' EXIT
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_arreter() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; find ~/.cache/supply-chain-poc/07d/construction-go-4/zot -delete; }
zj_pousser() { # fichier dépôt étiquette : digest du bundle dans le Zot jetable
  tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out" >&2
  crane digest --insecure "$ZJ/$2:$3"
}

etape_prealables() {
  local d f
  echo "$(tkn version | head -1)"
  for t in "$PREPARER" "$CD06" "$PUBLIER"; do listee "$t" && echo "OK   dans la liste revue : ${t#"$REG"/}" || { echo "KO   absente de la liste revue : $t" >&2; exit 1; }; done
  f=$(fermeture); echo "fermeture à 158 (fermeture-go.sh, deux passages) : $f"
  # C1 : témoins des tâches de la 06 (signatures versionnées)
  attendu "C1 06 : rendu de construire-deb (749d746c) du cache de s4d = signature versionnée de la 06, signature exceptée" \
    "$(egal "$D06/construire-deb.signee.yaml" "$S4D/construire-deb.yaml")" égal
  attendu "C1 06 : construire-deb versionnée vérifiée" "$(verifie task "$D06/construire-deb.signee.yaml")" acceptée
  attendu "C1 06 : preparer-deb versionnée vérifiée" "$(verifie task "$D06/preparer-deb.signee.yaml")" acceptée
  zj_demarrer
  attendu "C1 06 : bundle de construire-deb versionnée (Zot jetable)" "$(zj_pousser "$D06/construire-deb.signee.yaml" tekton/tasks/construire-deb temoin)" "${CD06#*@}"
  attendu "C1 06 : bundle de preparer-deb versionnée (Zot jetable)" "$(zj_pousser "$D06/preparer-deb.signee.yaml" tekton/tasks/preparer-deb temoin)" "${PREPARER#*@}"
  # C2 : témoin de la pipeline de la 06
  rendre_pipeline "$T/sample-app-deb-06.yaml" "$CD06" "$FERM06" "$PKG06"
  attendu "C2 06 : pipeline rendue identique au rendu du cache de s4d" "$(cmp -s "$T/sample-app-deb-06.yaml" "$S4D/sample-app-deb.yaml" && echo identique || echo différent)" identique
  attendu "C2 06 : pipeline.ref du cache = bundle du TriggerTemplate" "$(cut -d@ -f2 "$S4D/pipeline.ref")" "$PIPE06"
  attendu "C2 06 : signature du cache vérifiée" "$(verifie pipeline "$S4D/sample-app-deb-signee.yaml")" acceptée
  attendu "C2 06 : contenu signé = rendu" "$(egal "$S4D/sample-app-deb-signee.yaml" "$T/sample-app-deb-06.yaml")" égal
  negatif pipeline "C2 06" "$S4D/sample-app-deb-signee.yaml" 'f0ed7a71' '00ed7a71'
  attendu "C2 06 : bundle de la pipeline du cache (Zot jetable)" "$(zj_pousser "$S4D/sample-app-deb-signee.yaml" tekton/pipelines/sample-app-deb temoin)" "$PIPE06"
  zj_arreter
  # C3 : construire-deb 07d
  cp "$TD/construire-deb.yaml" "$T/construire-deb.yaml"
  attendu "C3 construire-deb 07d : image" "$(yq '.spec.steps[0].image' "$T/construire-deb.yaml")" "$REG/builds/builders/sbuild-debian13@sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e"
  d=$(diff "$S4D/construire-deb.yaml" "$T/construire-deb.yaml" | grep -c '^[<>]' || true)
  attendu "C3 construire-deb 07d contre 06 : lignes différentes" "$d" 2
  # C4 : pipeline 07d (construire-deb factice)
  rendre_pipeline "$T/sample-app-deb-factice.yaml" "$REG/tekton/tasks/construire-deb@$FACTICE" "$f" "$PKGGO"
  d=$({ diff "$T/sample-app-deb-06.yaml" "$T/sample-app-deb-factice.yaml" || true; } | grep '^[<>]' | sed 's/^\([<>]\) *value: .*\/\([a-z-]*\)@sha256:\(.\{8\}\).*/\1 \2@\3/' | paste -sd' ')
  attendu "C4 pipeline 07d contre 06 : lignes changées" "$d" \
    "< sample-app-deb@bb7599a2 > sample-app-deb@$(cut -c1-8 <<< "${f##*sha256:}") < packaging-deb@f0ed7a71 > packaging-deb@d4b7f14c < construire-deb@3726ff0b > construire-deb@00000000"
  echo "pipeline 07d (factice) : $(sha "$T/sample-app-deb-factice.yaml")"
  # C5 : pipeline 1.0.0-4 rendue avec construire-deb fc29f221 contre la pipeline signée de la 1.0.0-3 (signature exceptée)
  rendre_pipeline "$T/sample-app-deb-c5.yaml" "$CDGO" "$f" "$PKGGO"
  attendu "C5 pipeline signée de la 1.0.0-3 vérifiée" "$(verifie pipeline "$SIG_PIPE3")" acceptée
  d=$({ diff <(norme "$SIG_PIPE3") <(norme "$T/sample-app-deb-c5.yaml") || true; } | grep '^[<>]' | sed 's/^\([<>]\).*packaging-deb@sha256:\(.\{8\}\).*/\1 packaging-deb@\2/' | paste -sd' ')
  attendu "C5 rendu 1.0.0-4 contre pipeline signée 1.0.0-3 : lignes changées" "$d" "< packaging-deb@b11c99a9 > packaging-deb@d4b7f14c"
}

etape_signer_tache() {
  local s d1 d2
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/construire-deb.yaml" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  if [ -s "$SIG_CD" ]; then echo "signature versionnée présente : reprise, non refaite"; s=$SIG_CD
  elif [ -s "$T/construire-deb-candidate.yaml" ]; then echo "signature du cache (passage arrêté) : reprise, non refaite"; s=$T/construire-deb-candidate.yaml
  else
    [ -s "$CLE" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
    tkn task sign "$T/construire-deb.yaml" -K "$CLE" -f "$T/construire-deb-candidate.yaml" > /dev/null
    echo "signée une fois à $(date -u +%H:%M:%S)"; s=$T/construire-deb-candidate.yaml
  fi
  attendu "T1 signature vérifiée" "$(verifie task "$s")" acceptée
  attendu "T2 contenu signé = rendu" "$(egal "$s" "$T/construire-deb.yaml")" égal
  negatif task T3 "$s" '627a3614' '027a3614'
  zj_demarrer
  d1=$(zj_pousser "$s" tekton/tasks/construire-deb 07d-1); d2=$(zj_pousser "$s" tekton/tasks/construire-deb 07d-2)
  zj_arreter
  attendu "T4 deux poussées dans le Zot jetable, même digest" "$d1" "$d2"
  [ -s "$SIG_CD" ] || cp "$s" "$SIG_CD"
  echo "signature versionnée : ${SIG_CD#"$repo"/}, sha256 $(sha "$SIG_CD")"
  echo "$d1" > "$T/construire-deb-predit"
  echo "BUNDLE PRÉDIT : $REG/tekton/tasks/construire-deb@$d1"
}

etape_bundle_tache() {
  local d1 d2
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$SIG_CD" ] && [ -s "$T/construire-deb-predit" ] || { echo "KO   lancer d'abord signer_tache" >&2; exit 1; }
  attendu "U1 signature versionnée vérifiée, égale au rendu" "$(verifie task "$SIG_CD") $(egal "$SIG_CD" "$T/construire-deb.yaml")" "acceptée égal"
  find ~/.cache/supply-chain-poc/07d/construction-go-4/auth -delete 2> /dev/null || true
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/construction-go-4/auth -delete 2> /dev/null || true' EXIT
  auth_zot "$T/auth/docker/config.json"
  d1=$(bundle "$SIG_CD" tekton/tasks/construire-deb 07d); d2=$(bundle "$SIG_CD" tekton/tasks/construire-deb 07d)
  attendu "U2 deux poussées sous :07d, digest prédit" "$d1 $d2" "$(cat "$T/construire-deb-predit") $(cat "$T/construire-deb-predit")"
  echo "$REG/tekton/tasks/construire-deb@$d1" | tee "$T/construire-deb.ref"
}

etape_signer_pipeline() {
  local s d1 d2 cd f
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$T/sample-app-deb-factice.yaml" ] || { echo "KO   lancer d'abord prealables" >&2; exit 1; }
  cd=$CDGO; f=$(fermeture)   # 1.0.0-4 : construire-deb inchangée (R4)
  listee "$cd" && echo "OK   construire-deb 07d dans la liste revue : $cd" || { echo "KO   construire-deb 07d absente de la liste revue : $cd" >&2; exit 1; }
  rendre_pipeline "$T/sample-app-deb.yaml" "$cd" "$f" "$PKGGO"
  attendu "Q0 rendu = rendu factice au bundle de construire-deb près" \
    "$({ diff "$T/sample-app-deb-factice.yaml" "$T/sample-app-deb.yaml" || true; } | grep -c '^[<>]')" 2
  if [ -s "$SIG_PIPE" ]; then echo "signature versionnée présente : reprise, non refaite"; s=$SIG_PIPE
  elif [ -s "$T/sample-app-deb-candidate.yaml" ]; then echo "signature du cache (passage arrêté) : reprise, non refaite"; s=$T/sample-app-deb-candidate.yaml
  else
    [ -s "$CLE" ] || { echo "KO   clé des tâches absente" >&2; exit 1; }
    tkn pipeline sign "$T/sample-app-deb.yaml" -K "$CLE" -f "$T/sample-app-deb-candidate.yaml" > /dev/null
    echo "signée une fois à $(date -u +%H:%M:%S)"; s=$T/sample-app-deb-candidate.yaml
  fi
  attendu "Q1 signature vérifiée" "$(verifie pipeline "$s")" acceptée
  attendu "Q2 contenu signé = rendu" "$(egal "$s" "$T/sample-app-deb.yaml")" égal
  negatif pipeline Q3 "$s" 'd4b7f14c' '04b7f14c'
  zj_demarrer
  d1=$(zj_pousser "$s" tekton/pipelines/sample-app-deb 07d-1); d2=$(zj_pousser "$s" tekton/pipelines/sample-app-deb 07d-2)
  zj_arreter
  attendu "Q4 deux poussées dans le Zot jetable, même digest" "$d1" "$d2"
  [ -s "$SIG_PIPE" ] || cp "$s" "$SIG_PIPE"
  echo "signature versionnée : ${SIG_PIPE#"$repo"/}, sha256 $(sha "$SIG_PIPE")"
  echo "$d1" > "$T/pipeline-predit"
  echo "BUNDLE PRÉDIT : $REG/tekton/pipelines/sample-app-deb@$d1"
}

etape_bundle_pipeline() {
  local d1 d2
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  [ -s "$SIG_PIPE" ] && [ -s "$T/pipeline-predit" ] || { echo "KO   lancer d'abord signer_pipeline" >&2; exit 1; }
  attendu "V1 signature versionnée vérifiée, égale au rendu" "$(verifie pipeline "$SIG_PIPE") $(egal "$SIG_PIPE" "$T/sample-app-deb.yaml")" "acceptée égal"
  find ~/.cache/supply-chain-poc/07d/construction-go-4/auth -delete 2> /dev/null || true
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/construction-go-4/auth -delete 2> /dev/null || true' EXIT
  auth_zot "$T/auth/docker/config.json"
  attendu "V0 tag :07d-4 absent avant" "$(SSL_CERT_FILE=$P/ca-poc.crt crane ls "$REG_HOTE/tekton/pipelines/sample-app-deb" < /dev/null | grep -cx 07d-4 || true)" 0
  attendu "V0 tag :07d avant (pipeline 1.0.0-3)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/pipelines/sample-app-deb:07d" < /dev/null)" "$PIPEGO3"
  d1=$(bundle "$SIG_PIPE" tekton/pipelines/sample-app-deb 07d-4); d2=$(bundle "$SIG_PIPE" tekton/pipelines/sample-app-deb 07d-4)
  attendu "V3 tag :07d après (inchangé)" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/pipelines/sample-app-deb:07d" < /dev/null)" "$PIPEGO3"
  attendu "V2 deux poussées sous :07d-4, digest prédit" "$d1 $d2" "$(cat "$T/pipeline-predit") $(cat "$T/pipeline-predit")"
  echo "$REG/tekton/pipelines/sample-app-deb@$d1" | tee "$T/pipeline.ref"
}

etape_preparer() { # hôte seul, lecture anonyme de Zot : sections de preparer-deb (inchangée) jouées sur les artefacts publiés
  local x=$T/preparer e r GO=$HOME/.cache/supply-chain-poc/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.10.linux-amd64/bin f a
  chmod -R u+w "$x" 2> /dev/null || true   # cache de modules de go en lecture seule
  find ~/.cache/supply-chain-poc/07d/construction-go-4/preparer -delete 2> /dev/null || true
  mkdir -p "$x/tmp" "$x/essai"; e=$x/ws/entrees; f=$(fermeture)
  # R1 : preparer-deb de la liste revue = celle de la 06 (gabarit et cache), aucune constante de la 06 dans le gabarit
  attendu "R1 preparer-deb versionnée = rendu du cache de s4d" "$(egal "$D06/preparer-deb.signee.yaml" "$S4D/preparer-deb.yaml")" égal
  attendu "R1 constantes de la 06 dans le gabarit (162, bb7599a2, f0ed7a71, 1.0.0-2)" "$(grep -cE '162|bb7599a2|f0ed7a71|1\.0\.0-2' "$D06/preparer-deb.yaml" || true)" 0
  for a in sources entrees assemblage; do yq ".spec.steps[] | select(.name == \"$a\") | .script" "$S4D/preparer-deb.yaml" > "$x/preparer-$a.sh"; done
  # R2 : entrées comme les tirerait l'étape entrees (s4d.sh entrees_hote), mais par digest depuis le vrai Zot (lecture anonyme)
  mkdir -p "$e/src"
  git -C "$repo" archive HEAD:poc/sample-app | tar -x -C "$e/src"
  attendu "R2 arbre de poc/sample-app (commit 6391fd43)" "$(git -C "$repo" rev-parse HEAD:poc/sample-app)" 30e808ffa327288c656ddda7b6fafe4005234b77
  for a in "fermeture|$f" "sources|$SOURCES" "packaging|$PKGGO"; do
    oras pull --no-tty --ca-file "$P/ca-poc.crt" -o "$e/${a%%|*}" "$REG_HOTE/${a#*|"$REG"/}" > /dev/null
    echo "tiré par digest : ${a#*|}"
  done
  attendu "R2 fermeture tirée : fichiers, .deb" "$(find "$e/fermeture" -type f | wc -l) $(find "$e/fermeture/miroir/pool" -type f -name '*.deb' | wc -l)" "163 158"
  # R3 : confrontation (section de l'étape entrees, outils de l'hôte), comme s4d.sh
  { echo 'set -eu'; echo 'e=$1'
    sed -n '/^# Confrontation de la fermeture deb au verrou/,/^echo "fermeture deb confrontée/p' "$x/preparer-entrees.sh"
  } | sed "s#/tmp/verrou#\$e/../verrou.tmp#g" > "$x/confrontation.sh"
  attendu "R3 section de confrontation extraite (début, boucle, fin)" "$(grep -c '^# Confrontation\|^while read\|^echo "fermeture deb confrontée' "$x/confrontation.sh")" 3
  r=$(sh "$x/confrontation.sh" "$e")
  attendu "R3 confrontation" "$r" "fermeture deb confrontée au verrou : 158 paquets, sha256, taille et chemin identiques, aucun autre fichier dans le pool"
  # R4 : assemblage sous unshare -rn (go 1.26.10, celui de l'image de prefetch), umask 022 comme dans le pod
  sed -e "s#\$(workspaces.sortie.path)#$x/ws#g" -e "s#/tmp/#$x/tmp/#g" "$x/preparer-assemblage.sh" > "$x/assemblage.sh"
  attendu "R4 assemblage : variables Tekton restantes" "$(grep -c '\$(\(params\|workspaces\|results\)\.' "$x/assemblage.sh" || true)" 0
  (umask 022 && unshare -rn env -i HOME="$x/tmp" PATH="$GO:$(dirname "$(command -v python3)"):/usr/bin:/bin" sh "$x/assemblage.sh" 2>&1 | sed 's/^/     /')
  attendu "R4 entrees : contenu de premier niveau" "$(ls "$e" | paste -sd' ')" "debian fermeture src verrou-deb.txt"
  # R5 : comparaison avec les entrées du pod d'essai (deb-go.sh)
  tar -xf "$TD/entrees.tar" -C "$x/essai"
  # Corrigé après le premier passage (construction-go-preparer.log, écart consigné) : les entrées de l'essai gardaient deux dossiers
  # vides (pool/main/g/golang-1.24 et golang-defaults) ; construire-deb ne compte que les fichiers du pool
  attendu "R5 fichiers et sha256 égaux à ceux des entrées du pod d'essai" \
    "$(cd "$x/essai" && find . -type f | sort | xargs sha256sum | sha256sum | cut -c1-64)" "$(cd "$e" && find . -type f | sort | xargs sha256sum | sha256sum | cut -c1-64)"
  echo "R5 dossiers vides : essai $(find "$x/essai" -type d -empty | sed "s#$x/essai/##" | paste -sd' ') ; entrées $(find "$e" -type d -empty | wc -l)"
  attendu "R5 fichiers de debian/ : modes" "$(cd "$e/debian" && find . -type f -printf '%P %m\n' | sort | paste -sd,)" \
    "changelog 644,control 644,copyright 644,rules 755,sample-app.lintian-overrides 644,source/format 644"
  echo "R5 entrées obtenues, tar trié : $(tar -C "$e" --sort=name -cf - debian fermeture src verrou-deb.txt | sha256sum | cut -c1-64) (essai 1.0.0-4 : e65df18d…, modes et dates non comparés)"
  chmod -R u+w "$x" 2> /dev/null || true
  find ~/.cache/supply-chain-poc/07d/construction-go-4/preparer -delete
}

pr_json() { # nom : PipelineRun de s4d.sh (podTemplate du gabarit sample-app, Kata pour la seule tâche construire), bundle 07d
  jq -n --arg n "$1" --arg b "$PIPEGO" --arg c "$COMMIT" --arg u "$DEPOT_GIT" '
    {nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}} as $z
    | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"},
      spec: {pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: "sample-app-deb"}, {name: "kind", value: "pipeline"}]},
        params: [{name: "commit", value: $c}, {name: "depot", value: $u}],
        workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "1Gi"}}}}}],
        taskRunTemplate: {serviceAccountName: "build", podTemplate: $z},
        taskRunSpecs: [{pipelineTaskName: "construire", podTemplate: ($z + {runtimeClassName: "kata"})}]}}' > "$T/pr-$1.json"
}
fin_pr() { # nom : attend la fin (3600 s) ; « statut|raison|message »
  local st=""
  for _ in $(seq 1800); do
    st=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}' < /dev/null)
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kubectl get pipelinerun -n builds "$1" -o json < /dev/null | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)|\(.message | gsub("\n"; " ") | .[0:300])"'
}

etape_admission() { # dry-run serveur du premier PipelineRun (rien créé), bundles publiés relus, déclencheurs inchangés
  pipego_rempli
  attendu "A1 fermeture publiée = constante" "$(fermeture)" "$FERMGO"
  attendu "A1 bundles publiés : construire-deb, pipeline" "$(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/tasks/construire-deb:07d") $(SSL_CERT_FILE=$P/ca-poc.crt crane digest "$REG_HOTE/tekton/pipelines/sample-app-deb:07d-4")" "${CDGO#*@} ${PIPEGO#*@}"
  listee "$CDGO" && echo "OK   A1 construire-deb 07d dans la liste revue" || { echo "KO   construire-deb 07d absente de la liste revue" >&2; exit 1; }
  attendu "A2 TriggerTemplate des déclencheurs (inchangé)" "$(kubectl get triggertemplate -n declencheurs sample-app-deb -o json < /dev/null | jq -r '[.. | objects | select(.name? == "bundle") | .value] | .[0]' | cut -d@ -f2)" "$PIPEGO3"
  for pr in $PRS; do attendu "A3 $pr absent" "$(kubectl get pipelinerun -n builds "$pr" -o name --ignore-not-found < /dev/null)" ""; done
  pr_json s6-07d-deb4-1
  attendu "A4 dry-run serveur du PipelineRun" "$(kubectl create --dry-run=server -f "$T/pr-s6-07d-deb4-1.json" -o name < /dev/null)" "pipelinerun.tekton.dev/s6-07d-deb4-1"
  attendu "A4 s6-07d-deb4-1 absent après" "$(kubectl get pipelinerun -n builds s6-07d-deb4-1 -o name --ignore-not-found < /dev/null)" ""
}

etape_pipeline() {
  local i=0 pr r t p d k
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD='…')" >&2; exit 1; }
  echo "accord du propriétaire, recopié : « $ACCORD »"
  pipego_rempli
  for pr in $PRS; do
    i=$((i + 1))
    attendu "$pr absent avant" "$(kubectl get pipelinerun -n builds "$pr" -o name --ignore-not-found < /dev/null)" ""
    pr_json "$pr"
    kubectl create -f "$T/pr-$pr.json" < /dev/null > /dev/null
    echo "## $pr créé à $(date -u +%H:%M:%S) ($PIPEGO)"
    r=$(fin_pr "$pr")
    echo "fin à $(date -u +%H:%M:%S) : $(cut -d'|' -f1,2 <<< "$r")"
    for t in $(kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$pr" -o jsonpath='{.items[*].metadata.name}' < /dev/null); do
      p=$(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.podName}' < /dev/null)
      kubectl logs -n builds "$p" --all-containers < /dev/null 2>&1 | grep -viE 'jeton|token' > "$T/$t.log" || true
      k=$(kubectl get pod -n builds "$p" -o jsonpath='{.metadata.labels.tekton\.dev/task}' < /dev/null)
      echo "### TaskRun $t ($(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.conditions[0].reason}' < /dev/null)), pod $p, tâche $k"
      grep -vE '^\s*$' "$T/$t.log" | grep -v -e '^Installed-Build-Depends:' -e '^ [a-z0-9]' | grep -vE '^(Package|Source|Binary|Architecture|Version|Checksums|Build-|Environment|Format|  )' | tail -n 14 | cut -c1-220 | sed 's/^/     /'
      [ "$k" != construire-deb ] || cp "$T/$t.log" "$R/construction-go-4-pipeline$SUF-$i-construire.log"
      case $k in
        construire-deb) mesure "E1 $t : runtimeClassName" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.runtimeClassName}' < /dev/null)" kata ;;
        *) mesure "E1 $t : runtimeClassName" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.runtimeClassName}' < /dev/null)" "" ;;
      esac
      mesure "E1 $t : nœud" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}' < /dev/null)" sc-build
    done
    mesure "E2 $pr réussi" "$(cut -d'|' -f1,2 <<< "$r")" "True|Succeeded"
    d=$(kubectl get pipelinerun -n builds "$pr" -o json < /dev/null | jq -r '.status.results[]? | select(.name == "IMAGE_DIGEST") | .value')
    echo "$d" > "$T/$pr.digest"
    mesure "E3 $pr : artefact égal au digest attendu (pod d'essai)" "$d" "$DIGEST_ATTENDU"
    mesure "E4 $pr signé par Chains" "$(signe pipelinerun "$pr")" true
    grep -h '^sbuild : rc' "$R/construction-go-4-pipeline$SUF-$i-construire.log" | sed 's/^/     /' || true
  done
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_comparaison() {
  local c=$T/comparaison d m l i=0 pr
  find ~/.cache/supply-chain-poc/07d/construction-go-4/comparaison -delete 2> /dev/null || true; mkdir -p "$c"
  for pr in $PRS; do
    i=$((i + 1)); d=$(cat "$T/$pr.digest")
    oras cp --no-tty --from-ca-file "$P/ca-poc.crt" "$REG_HOTE/builds/sample-app-deb@$d" --to-oci-layout "$c/layout-$i:a" > /dev/null
    m=$c/layout-$i/blobs/sha256/${d#sha256:}
    mesure "K1 $pr : manifeste relu au digest publié" "$(sha "$m")" "${d#sha256:}"
    l=$c/layout-$i/blobs/sha256/$(jq -r '.layers[0].digest' "$m" | cut -d: -f2)
    mesure "K1 $pr : une couche, le deb seul" "$(jq '.layers | length' "$m") $(tar -tf "$l")" "1 sample-app_1.0.0-4_amd64.deb"
    mkdir -p "$c/deb-$i"; tar -xf "$l" -C "$c/deb-$i"
    mesure "K2 $pr : deb égal à celui du pod d'essai" "$(sha "$c/deb-$i/sample-app_1.0.0-4_amd64.deb")" "$DEB_ATTENDU"
    sed -n '/^----- .*\.buildinfo -----$/,/^----- fin du .buildinfo -----$/p' "$(ls "$R"/construction-go-4-pipeline*-"$i"-construire.log | tail -1)" \
      | awk '/^Installed-Build-Depends:/ {b = 1; next} b && /^[^ ]/ {b = 0} b' | sed -E 's/^ *([^ ]+) \(= ([^)]+)\),?$/\1=\2/' | sort > "$c/ibd-$i.v"
    mesure "K3 $pr : Installed-Build-Depends (nombre, lignes d'écart avec le verrou de la variante)" \
      "$(wc -l < "$c/ibd-$i.v") $(diff "$c/ibd-$i.v" <(grep -v '^#' "$h/packaging/verrou-deb.txt" | awk 'NF {print $1 "=" $2}' | sort) | grep -c '^[<>]' || true)" "158 0"
  done
  find ~/.cache/supply-chain-poc/07d/construction-go-4/comparaison -delete
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_provenance() {
  local d uid pr=s6-07d-deb4-1 f=$T/prov.json a r
  pipego_rempli
  d=$(cat "$T/$pr.digest")
  uid=$(kubectl get pipelinerun -n builds "$pr" -o jsonpath='{.metadata.uid}' < /dev/null)
  cosign verify-attestation --key "$here/resultats/chains-cle-publique.pem" --type slsaprovenance1 --insecure-ignore-tlog=true \
    --registry-cacert "$P/ca-poc.crt" "$REG_HOTE/builds/sample-app-deb@$d" > "$T/att.json" 2> "$T/cosign.err" || { cat "$T/cosign.err" >&2; exit 1; }
  echo "cosign verify-attestation : $(wc -l < "$T/att.json") enveloppe(s) valide(s) sur $d"
  jq -c --arg u "$uid" '.payload | @base64d | fromjson | select(.predicate.runDetails.metadata.invocationId == $u)' "$T/att.json" > "$f"
  mesure "V1 enveloppes du PipelineRun $pr" "$(wc -l < "$f")" 1
  jq -r '.predicate.buildDefinition.resolvedDependencies[] | "  \(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200
  mesure "V2 sujet" "$(jq -r '.subject | map("\(.name)@sha256:\(.digest.sha256)") | join(",")' "$f")" "$IMAGE@$d"
  mesure "V2 source" "$(jq -r --arg u "git+$DEPOT_GIT" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | "sha1:" + .digest.sha1' "$f")" "sha1:$COMMIT"
  for a in "$FERMGO" "$SOURCES" "$PKGGO" "$BUILDER" "$PIPEGO" "$CDGO" "$PREPARER" "$PUBLIER"; do
    mesure "V3 dépendance ${a#"$REG"/}" "$(jq -r --arg u "oci://${a%@*}" --arg v "${a%@*}" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u or .uri == $v) | "sha256:" + .digest.sha256' "$f" | sort -u | paste -sd' ')" "${a#*@}"
  done
  mesure "V4 TaskRun de construire-deb : runtimeClassName kata dans la spec signée" "$(jq -r '.predicate.buildDefinition.resolvedDependencies[] | select((.name // "") | startswith("pipelineTask")) | .content | @base64d | fromjson
    | select(.spec.taskRef.params[]? | .name == "name" and .value == "construire-deb") | .spec.podTemplate.runtimeClassName' "$f")" kata
  cosign verify-attestation --key "$P/taches.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$P/ca-poc.crt" \
    "$REG_HOTE/builds/sample-app-deb@$d" > /dev/null 2>&1 && r=acceptée || r=refusée
  mesure "V5 autre clé (clé des tâches) refusée" "$r" refusée
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  j=$R/construction-go-4-$e.log; k=2; SUF=
  while [ -e "$j" ]; do j=$R/construction-go-4-$e-$k.log; SUF=-$k; k=$((k + 1)); done
  case $e in
    prealables|signer_pipeline|bundle_pipeline|preparer|admission|pipeline|comparaison|provenance) { echo "# construction-go-4.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
