#!/usr/bin/env bash
# Brique 16, Debian 12, jalon D, envoi 2 : signatures de construire-deb et de sample-app-deb, bundles 16-d12, PipelineRun
# d-16-d12-deb-1 (prédictions D2-1 à D2-36 : resultats/d12-d2-predictions.md, f608f7fb et c6aaa953 ; accord « Tout lancer
# (Reco.) », 2026-12-08T09:06:09Z, question posée à 09:05:53Z). Script écrit après l'accord, commité, relu par le conseiller,
# recommité, puis lancé. Modèles : d12-t2.sh (signatures, poussées) et d12-b.sh (PipelineRun), sans modifier ces fichiers.
#   sec              hôte seul : valeurs, copies, ancres de la 07d, diffs fermés, répétition sans clé, témoins dans un Zot
#                    jetable local (127.0.0.1:5078, effacé), PipelineRun rendu sans appel au cluster (D2-1 à D2-5)
#   admission        ACCORD : lectures anonymes du vrai Zot (références épinglées D2-35, dépôt neuf absent, témoin sur 17cc214b
#                    D2-19 et D2-20), cluster (PipelineRun absent, Task et Pipeline absentes, deux dry-run serveur) ; rien créé
#   signer-tache     ACCORD : tkn task sign de la copie, contrôles, digest prédit dans le Zot jetable (D2-9)
#   bundle-tache     ACCORD : deux poussées sous tekton/tasks/construire-deb:16-d12 par poc-ecriture (D2-10 à D2-12)
#   signer-pipeline  ACCORD : rendu (bundle neuf de construire), tkn pipeline sign, contrôles, digest prédit (D2-13, D2-14)
#   bundle-pipeline  ACCORD : deux poussées sous tekton/pipelines/sample-app-deb:16-d12 (D2-15 à D2-17)
#   build            ACCORD : dry-run et create du PipelineRun, attente, lectures get et logs, critère ca044da7, provenance,
#                    horodatage, Grafana (D2-18, D2-21 à D2-34). Aucun delete, aucun Event, aucune couche tirée.
# Toute mesure en écart arrête avant l'écriture qui suit ; après le create, tout est mesuré. taches.yml n'est pas modifié.
# Usage (racine du dépôt) : [ACCORD='…'] DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/d12-d2.sh <étape>
#   (journal resultats/d12-d2-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61), comme en T2 et en P
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG, auth_zot, bundle, signe
B=$repo/poc/bricks
RES=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/d2/travail   # zot/ et auth/ effacés à la sortie ; le reste gardé jusqu'à la fin de build
CA=$P/ca-poc.crt
PUB=$P/taches.pub
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ETIQ=16-d12
PR='d-16-d12-deb-1'
PR_07=s6-07d-deb4-1
DEPOT_N=builds/sample-app-deb12
DEPOT_T=builds/sample-app-deb
COP_T=$h/debian12/taches/construire-deb.yaml
SIG_T=$h/debian12/taches/construire-deb.signee.yaml
COP_P=$h/debian12/pipelines/sample-app-deb.yaml
SIG_P=$h/debian12/pipelines/sample-app-deb.signee.yaml
SRC_T=$B/07d-deb-go126/deb/construire-deb.signee.yaml
SRC_P=$B/07d-deb-go126/deb/sample-app-deb-4.signee.yaml
RJ=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3
CG4=$B/07d-deb-go126/construction-go-4.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
TACHES=$here/politique/porte/taches.yml
VERROU=$h/debian12/packaging/verrou-deb.txt
KB=$HOME/.cache/supply-chain-poc/16/d/banc   # sorties du banc (envoi 1), lues seulement
J_B=$RES/d12-b-build.log
J_PF=$RES/d12-p-fermeture.log
J_PP=$RES/d12-p-publier.log
J_DSEC=$RES/d12-d-sec.log
J_BANC=$RES/d12-d-banc.log
J_ADM=$RES/d12-d2-admission.log
J_ST=$RES/d12-d2-signer-tache.log
J_BT=$RES/d12-d2-bundle-tache.log
J_SP=$RES/d12-d2-signer-pipeline.log
J_BP=$RES/d12-d2-bundle-pipeline.log
BOUCHE=$REG/tekton/pipelines/sample-app-deb@sha256:A_REMPLIR
ZJPID=""
ECARTS=0

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
releve() { echo "relevé (non compté) $1 : $2 (prédit : $3)"; }
sans_ecart() { [ "$ECARTS" = 0 ] || { echo "KO   $ECARTS écart(s) mesuré(s) avant $1 : arrêt fermé, décision du propriétaire" >&2; exit 1; }; }
sha() { sha256sum < "$1" | cut -c1-64; }
kc() { env -u HTTPS_PROXY -u HTTP_PROXY -u https_proxy -u http_proxy kubectl "$@" < /dev/null; }
fin() { echo "# fin de l'étape $1 : $(date -u +%FT%TZ)"; }
accord() { : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"; echo "accord du propriétaire, recopié : « $ACCORD »"; }
une() { # libellé fichier motif-sed : valeur unique (lignes identiques fusionnées), arrêt sinon
  local v; v=$(sed -n "$3" "$2" | sort -u)
  [ -n "$v" ] && [ "$(grep -c . <<< "$v")" = 1 ] || { echo "KO   $1 : $(grep -c . <<< "$v") valeur(s) dans ${2##*/}" >&2; exit 1; }
  printf '%s' "$v"
}
suivi_git() { # fichier : « suivi et égal à HEAD » ou la raison
  git -C "$repo" ls-files --error-unmatch "$1" > /dev/null 2>&1 || { echo "non suivi"; return; }
  git -C "$repo" diff --quiet HEAD -- "$1" && echo "suivi et égal à HEAD" || echo "différent de HEAD"
}
precedent() { # étape… : journal de chaque étape précédente suivi, égal à HEAD et terminé (ligne de fin, écrite seulement sans écart)
  local x f
  for x in "$@"; do
    f=$RES/d12-d2-$x.log
    attendu "étape $x : journal" "$(suivi_git "$f")" "suivi et égal à HEAD"
    attendu "étape $x : ligne de fin" "$(grep -c "^# fin de l'étape $x : " "$f" || true)" 1
  done
}
verifie() { tkn "$1" verify "$2" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# norme de C2 (builder-go.sh de la 07d) ; normep de C3 (plus les « description: "" » de spec.results) ; stricte : annotation seule retirée
norme() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
  | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)'; }
normep() { norme "$1" | jq -S 'if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'; }
stricte() { yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end'; }
chemins() { # norme a b : chemins (scalaires) dont la valeur diffère, ou présents d'un seul côté, joints par une espace
  comm -3 <("$1" "$2" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) <("$1" "$3" | jq -c 'paths(scalars) as $p | [$p, getpath($p)]' | sort) \
    | sed 's/^\t//' | jq -r '.[0] | map(tostring) | join(".")' | sort -u | paste -sd' '
}
noms() { # a b : chemins qui diffèrent, éléments de liste désignés par leur nom (jamais par indice), joints par « ; »
  python3 -I - <(yq -o=json '.' "$1") <(yq -o=json '.' "$2") << 'PY'
import json, sys
def plat(o, p=""):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, f"{p}.{k}")
    elif isinstance(o, list):
        for x in o:
            n = x.get("name") if isinstance(x, dict) else None
            yield from plat(x, f"{p}[{n}]" if n else f"{p}[{x!r}]")
    else: yield p, o
a, b = (dict(plat(json.load(open(f)))) for f in sys.argv[1:3])
print(" ; ".join(sorted(k for k in a.keys() | b.keys() if a.get(k, None) != b.get(k, None))))
PY
}
structure() { "$1" "$2" | jq -c '[paths] | map(map(tostring) | join(".")) | sort' | sha256sum | cut -c1-16; }
egal() { cmp -s <("$1" "$2") <("$1" "$3") && echo égal || echo différent; }
releve_strict() { # libellé a b : comparaison stricte relevée sans être comptée (D2-9, D2-14)
  local c; c=$(chemins stricte "$2" "$3")
  echo "relevé (non compté) $1, comparaison stricte : $([ -z "$c" ] && echo égal || echo "chemins différents : $c")"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
param() { N=$2 M=$3 yq '.spec.tasks[] | select(.name == strenv(N)) | .params[] | select(.name == strenv(M)) | .value' "$1"; }
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/d2/travail/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/d2/travail/auth -mindepth 1 -delete
}
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/d2/travail/zot -delete
  ! curl -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/d2/travail/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoins() { # D2-2 : fichiers signés de la 07d redonnent leurs bundles ; Zot jetable ouvert
  attendu "D2-2 construire-deb 07d : bundle du fichier signé" "$(zj_digest "$SRC_T" tekton/tasks/construire-deb temoin)" "$CD07"
  attendu "D2-2 sample-app-deb 07d-4 : bundle du fichier signé" "$(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb temoin)" "$P07"
}

# --- valeurs, lues dans les fichiers, jamais recopiées ---
valeurs() {
  echo "## valeurs lues dans les fichiers"
  IMG=$(une "image de B" "$J_B" 's#^image publiée : \(sc-stockage\.poc\.test:5000/builds/builders/sbuild-debian12@sha256:[0-9a-f]\{64\}\)$#\1#p')
  FERM=$(une "fermeture de P" "$J_PF" 's#^ *publiée : \(sc-stockage\.poc\.test:5000/builds/fermetures/sample-app-deb12@sha256:[0-9a-f]\{64\}\) (177 couches.*#\1#p')
  PKGREF=$REG/entrees/sample-app/packaging-deb@$(une "packaging de P" "$J_PP" 's#^OK   P-11 packaging : première poussée = digest prédit (arrêt fermé sinon) : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  SOURCES=$REG/builds/fermetures/sample-app-sources@$(une "fermeture applicative" "$RB" 's#^SOURCES_ATTENDUES=\(sha256:[0-9a-f]\{64\}\) .*#\1#p')
  COMMIT=$(une "commit du rejeu" "$RJ/deb.log" 's#^ *git version [^;]* ; commit \([0-9a-f]\{40\}\), arbre [0-9a-f]\{40\}$#\1#p')
  DEPOT_GIT=$(une "dépôt Forgejo" "$CG4" 's#^DEPOT_GIT=\(https://sc-stockage\.poc\.test:3000/[^ ]*\.git\)$#\1#p')
  BPR=$(yq '.trusted_tasks."oci://sc-stockage.poc.test:5000/tekton/tasks/preparer-deb"[].ref' "$TACHES")
  PU=$(une "publier-image (PUBLIER de construction-go-4.sh)" "$CG4" 's#^PUBLIER=\$REG/tekton/tasks/publier-image@\(sha256:[0-9a-f]\{64\}\)$#\1#p')
  CD07=$(une "construire-deb:07d (rejeu, tache_deb.log)" "$RJ/tache_deb.log" 's#^OK   poussée 1, tekton/tasks/construire-deb:07d (TZ=Europe/Paris) : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  P07=$(une "sample-app-deb:07d-4 (rejeu, pipeline_deb.log)" "$RJ/pipeline_deb.log" 's#^OK   poussée 1, tekton/pipelines/sample-app-deb:07d-4 (TZ=Europe/Paris) : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  SHA_T07=$(une "sha256 de construire-deb signée (tache_deb.log)" "$RJ/tache_deb.log" 's#^OK   sha256 du fichier : \([0-9a-f]\{64\}\)$#\1#p')
  SHA_P07=$(une "sha256 de sample-app-deb-4 signée (pipeline_deb.log)" "$RJ/pipeline_deb.log" 's#^OK   sha256 du fichier : \([0-9a-f]\{64\}\)$#\1#p')
  MANIF_T=$(une "deb en service (deb.log du rejeu)" "$RJ/deb.log" 's#^OK   DIGEST_ATTENDU de construction-go-4.sh : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  SHA_COP=$(une "sha256 de la copie de la tâche (d12-d-sec.log)" "$J_DSEC" 's#^copie : \([0-9a-f]\{64\}\)$#\1#p')
  MANIF=$(une "manifeste du banc (d12-d-banc.log)" "$J_BANC" 's#^D_ATTENDU : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  L_COUCHE=$(une "ligne couche du banc" "$J_BANC" 's#^     \(couche sha256:[0-9a-f]\{64\} ([0-9]* octets) ; configuration sha256:[0-9a-f]\{64\} ; manifeste sha256:[0-9a-f]\{64\}\)$#\1#p')
  L_DEB=$(une "ligne deb du banc" "$J_BANC" 's#^     \(deb produit : .*\)$#\1#p')
  L_SRC=$(une "ligne paquet source du banc" "$J_BANC" 's#^     \(paquet source .*\)$#\1#p')
  L_FERM=$(une "ligne fermeture du banc" "$J_BANC" 's#^     \(fermeture revérifiée contre le verrou : .*\)$#\1#p')
  IMG07=$(yq '.spec.steps[0].image' "$SRC_T")
  FERM07=$(param "$SRC_P" preparer fermeture-deb)
  PKG07=$(param "$SRC_P" preparer packaging)
  for v in IMG FERM PKGREF SOURCES COMMIT DEPOT_GIT BPR PU CD07 P07 SHA_T07 SHA_P07 MANIF_T SHA_COP MANIF L_COUCHE L_DEB L_SRC L_FERM IMG07 FERM07 PKG07; do
    [ -n "${!v}" ] && [ "${!v}" != null ] || { echo "KO   valeur vide : $v" >&2; exit 1; }
  done
  attendu "un seul digest listé pour preparer-deb (taches.yml)" "$(grep -c . <<< "$BPR")" 1
  attendu "preparer-deb : taches.yml = PREPARER de construction-go-4.sh" "$REG/tekton/tasks/preparer-deb@$BPR" "$(une PREPARER "$CG4" 's#^PREPARER=\$REG\(.*\)$#\1#p' | sed "s#^#$REG#")"
  attendu "commit du rejeu = COMMIT de construction-go-4.sh" "$COMMIT" "$(une COMMIT "$CG4" 's#^COMMIT=\([0-9a-f]\{40\}\) .*#\1#p')"
  attendu "manifeste du banc = celui de la ligne couche" "$MANIF" "${L_COUCHE##* }"
  cat << FIN
  image       $IMG
  fermeture   $FERM
  packaging   $PKGREF
  sources     $SOURCES
  commit      $COMMIT, dépôt $DEPOT_GIT
  tâches      preparer-deb $BPR ; publier-image $PU
  07d         construire-deb $CD07 (sha256 $SHA_T07) ; sample-app-deb:07d-4 $P07 (sha256 $SHA_P07) ; deb en service $MANIF_T
  07d (lus)   image $IMG07 ; fermeture $FERM07 ; packaging $PKG07
  critère     $MANIF ; $L_COUCHE
FIN
}
sources() { # D2-1
  attendu "D2-1 copie de la tâche : sha256 = d12-d-sec.log" "$(sha "$COP_T")" "$SHA_COP"
  attendu "D2-1 copie de la tâche" "$(suivi_git "$COP_T")" "suivi et égal à HEAD"
  attendu "D2-1 copie de la pipeline" "$(suivi_git "$COP_P")" "suivi et égal à HEAD"
  echo "     copie de la pipeline : $(wc -l < "$COP_P") lignes, sha256 $(sha "$COP_P")"
  attendu "D2-2 construire-deb 07d : sha256 du fichier signé" "$(sha "$SRC_T")" "$SHA_T07"
  attendu "D2-2 sample-app-deb 07d-4 : sha256 du fichier signé" "$(sha "$SRC_P")" "$SHA_P07"
}
diffs() { # D2-3
  attendu "D2-3 tâche : chemins qui diffèrent entre la 07d signée et la copie (norme de C2)" "$(chemins norme "$SRC_T" "$COP_T")" "spec.steps.0.image spec.steps.0.script"
  attendu "D2-3 tâche : image de la copie = image de B" "$(yq '.spec.steps[0].image' "$COP_T")" "$IMG"
  attendu "D2-3 pipeline : chemins qui diffèrent, par nom" "$(noms "$SRC_P" "$COP_P")" \
    ".metadata.annotations.tekton.dev/signature ; .spec.tasks[preparer].params[fermeture-deb].value ; .spec.tasks[preparer].params[packaging].value ; .spec.tasks[publier].params[image].value"
  attendu "D2-3 pipeline : fermeture-deb" "$(param "$COP_P" preparer fermeture-deb)" "$FERM"
  attendu "D2-3 pipeline : packaging" "$(param "$COP_P" preparer packaging)" "$PKGREF"
  attendu "D2-3 pipeline : fermeture-sources" "$(param "$COP_P" preparer fermeture-sources)" "$SOURCES"
  attendu "D2-3 pipeline : image de publier" "$(param "$COP_P" publier image)" "$REG/$DEPOT_N"
  attendu "D2-3 pipeline : épingles preparer, construire (provisoire), publier" "$(bref "$COP_P" preparer) $(bref "$COP_P" construire) $(bref "$COP_P" publier)" \
    "$REG/tekton/tasks/preparer-deb@$BPR $REG/tekton/tasks/construire-deb@$CD07 $REG/tekton/tasks/publier-image@$PU"
}
pr_rendu() { # nom bundle fichier : PipelineRun rendu par pr_json de construction-go-4.sh (extrait tel quel)
  ( PIPEGO=$2; T=$T/pr; export PIPEGO; mkdir -p "$T"; . "$T/../pr_json.sh"; pr_json "$1"; cp "$T/pr-$1.json" "$3" )
}
rendre_prs() { # D2-5 : rendu de la 07d (témoin) et rendu neuf, bundle neuf ou bouche-trou
  python3 -I - "$CG4" "$T/pr_json.sh" << 'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "D2-5 pr_json extrait : ni purger_pr ni kubectl" "$(grep -c -e purger_pr -e kubectl "$T/pr_json.sh" || true)" 0
  echo "     pr_json extrait : $(grep -c . "$T/pr_json.sh") lignes, sha256 $(sha "$T/pr_json.sh")"
  pr_rendu "$PR_07" "$REG/tekton/pipelines/sample-app-deb@$P07" "$T/pr-07d.json"
  pr_rendu "$PR" "$1" "$T/pr.json"
  attendu "D2-5 chemins qui diffèrent entre le rendu de la 07d et le rendu neuf" "$(python3 -I - "$T/pr-07d.json" "$T/pr.json" << 'PY'
import json, sys
def plat(o, p=()):
    if isinstance(o, dict):
        for k, v in o.items(): yield from plat(v, p + (k,))
    elif isinstance(o, list):
        for k, v in enumerate(o): yield from plat(v, p + (str(k),))
    else: yield '.'.join(p), o
a, b = (dict(plat(json.load(open(f)))) for f in sys.argv[1:3])
print(' '.join(sorted(k for k in a.keys() | b.keys() if a.get(k, None) != b.get(k, None))))
PY
)" "metadata.name spec.pipelineRef.params.0.value"
  attendu "D2-5 nom et bundle du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $1"
  attendu "D2-5 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  attendu "D2-5 PVC, compte, nœud" "$(jq -r '[.spec.workspaces[0].volumeClaimTemplate.spec.resources.requests.storage, .spec.taskRunTemplate.serviceAccountName, .spec.taskRunTemplate.podTemplate.nodeSelector.zone] | join(" ")' "$T/pr.json")" "1Gi build build"
  attendu "D2-5 paramètres commit et depot" "$(jq -r '[.spec.params[] | .name + "=" + .value] | join(" ")' "$T/pr.json")" "commit=$COMMIT depot=$DEPOT_GIT"
  echo "PipelineRun rendu : sha256 $(sha "$T/pr.json") (bundle ${1##*@})"
}
alterer_tache() { sed '0,/set -euo pipefail/s//set -eo pipefail/' "$1" > "$2"; }
controles_tache() { # libellé signé référence : signature, copie altérée, contenu (norme bloquante, stricte relevée), script au bit près
  attendu "$1 : signature vérifiée par la clé publique" "$(verifie task "$2")" acceptée
  alterer_tache "$2" "$T/alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "$1 : copie altérée (set -euo pipefail → set -eo pipefail) refusée" "$(verifie task "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "$1 : contenu signé = référence (norme de C2)" "$(egal norme "$2" "$3")" égal
  attendu "$1 : chemins qui diffèrent (norme de C2)" "$(chemins norme "$2" "$3")" ""
  attendu "$1 : script au bit près" "$(cmp -s <(yq '.spec.steps[0].script' "$2") <(yq '.spec.steps[0].script' "$3") && echo égal || echo différent)" égal
  releve_strict "$1" "$2" "$3"
}
controles_pipeline() { # libellé signé référence hex-présent hex-remplaçant : signature, copie qui ré-épingle, contenu
  attendu "$1 : signature vérifiée par la clé publique" "$(verifie pipeline "$2")" acceptée
  attendu "$1 : occurrences de ${4:0:8} à remplacer" "$(grep -c "$4" "$2" || true)" 1
  sed "s/$4/$5/" "$2" > "$T/alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  attendu "$1 : copie qui ré-épingle ${5:0:8} refusée" "$(verifie pipeline "$T/alteree.yaml" | sed 's/ .*//')" refusée
  attendu "$1 : contenu signé = référence (norme des pipelines)" "$(egal normep "$2" "$3")" égal
  attendu "$1 : structure du signé = structure de la référence" "$(structure normep "$2")" "$(structure normep "$3")"
  releve_strict "$1" "$2" "$3"
}

etape_sec() {
  valeurs; sources; diffs
  trap nettoyer EXIT
  echo "## D2-4 répétition du chemin de signature, sans la clé, sur les fichiers de la 07d"
  yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$SRC_T" > "$T/t07.yaml"
  controles_tache "D2-4 construire-deb 07d" "$SRC_T" "$T/t07.yaml"
  yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$SRC_P" > "$T/p07.yaml"
  controles_pipeline "D2-4 sample-app-deb 07d-4" "$SRC_P" "$T/p07.yaml" "${CD07#sha256:}" "${BPR#sha256:}"
  zj_ouvrir; zj_temoins
  attendu "D2-4 rodage construire-deb : deux poussées, même digest" "$(zj_digest "$SRC_T" tekton/tasks/construire-deb a) $(zj_digest "$SRC_T" tekton/tasks/construire-deb b)" "$CD07 $CD07"
  attendu "D2-4 rodage sample-app-deb : deux poussées, même digest" "$(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb a) $(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb b)" "$P07 $P07"
  zj_fermer
  rendre_prs "$BOUCHE"
  echo "sec : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  [ "$ECARTS" = 0 ]
}

# --- vrai Zot (lectures anonymes) et Grafana ---
anon() { DOCKER_CONFIG=$T/anonyme SSL_CERT_FILE=$CA "$@" < /dev/null; }
present() { # dépôt:étiquette ou dépôt@digest : digest si servi (anonyme), « absent » sur MANIFEST_UNKNOWN ou NAME_UNKNOWN seuls
  local d
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if d=$(anon crane digest "$REG_HOTE/$1" 2> "$T/crane.err"); then echo "$d"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo absent
  else echo "KO   $1 : lecture NON CONCLUANTE, $(grep -v 'falling back on GET' "$T/crane.err" | head -c 160 | tr '\n' ' ')" >&2; exit 1; fi
}
etiquettes() { # dépôt : étiquettes hors sha256-* (signatures, attestations), triées, jointes ; « aucune » si le dépôt est vide ou absent
  local l
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if l=$(anon crane ls "$REG_HOTE/$1" 2> "$T/crane.err"); then l=$(grep -v '^sha256-' <<< "$l" | sort | paste -sd' '); echo "${l:-aucune}"
  elif grep -q -E 'NAME_UNKNOWN' "$T/crane.err"; then echo aucune
  else echo "KO   $1 : liste NON CONCLUANTE" >&2; exit 1; fi
}
couches() { # dépôt digest étiquette(att|sig) : couches du manifeste sha256-<h>.<étiquette>, 0 si absent
  local m
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if m=$(anon crane manifest "$REG_HOTE/$1:sha256-${2#sha256:}.$3" 2> "$T/crane.err"); then jq '.layers | length' <<< "$m"
  elif grep -q -E 'MANIFEST_UNKNOWN|NAME_UNKNOWN' "$T/crane.err"; then echo 0
  else echo "KO   $1 .$3 : lecture NON CONCLUANTE" >&2; exit 1; fi
}
enveloppes() { # clé dépôt digest fichier : énoncés vérifiés (un JSON par ligne) ; nombre en sortie, « refusée » sinon
  mkdir -p "$T/anonyme" && echo '{}' > "$T/anonyme/config.json"
  if anon cosign verify-attestation --key "$1" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$CA" \
    "$REG_HOTE/$2@$3" > "$T/att.json" 2> "$T/cosign.err"; then
    jq -c '.payload | @base64d | fromjson' "$T/att.json" > "$4"; grep -c . "$4"
  else : > "$4"; echo refusée; fi
}
referrers() { # digest : bundles d'horodatage (referrers, anonyme) ; 404 lu comme 0, « illisible » sinon
  local c
  c=$(curl -sS --noproxy '*' --max-time 30 --cacert "$CA" -o "$T/ref.json" -w '%{http_code}' "https://$REG_HOTE/v2/horodatage/bundles/referrers/$1" 2> /dev/null || true)
  case $c in
    200) jq -e '.manifests | if type == "array" then length else error("sans tableau") end' "$T/ref.json" 2> /dev/null || echo illisible ;;
    404) echo 0 ;;
    *) echo illisible ;;
  esac
}
catalogue() { # fichier : dépôts triés, lecture anonyme ; arrêt si illisible ou vide
  curl -sS --noproxy '*' --cacert "$CA" --max-time 30 "https://$REG_HOTE/v2/_catalog?n=10000" > "$T/catalogue.json" 2> /dev/null || { echo "KO   catalogue illisible" >&2; exit 1; }
  jq -r '.repositories[]' "$T/catalogue.json" | sort > "$1"
  [ -s "$1" ] || { echo "KO   catalogue vide" >&2; exit 1; }
}
graf() { # source expression : réponse dans $T/r.json, code HTTP en sortie (compte auditeur)
  jq -nc --arg s "$1" --arg e "$2" --arg t "$(date -u +%s)000" '{from: $t, to: $t, queries: [{refId: "A", datasource: {uid: $s}, expr: $e, instant: true, range: false, queryType: "instant"}]} | if $s == "loki" then .queries[0].maxLines = 1 else . end' > "$T/q.json"
  printf 'user = "auditeur:%s"\n' "$(cat "$S/grafana-auditeur.password")" | curl -sS -K - --max-time 30 --cacert "$CA" -o "$T/r.json" -w '%{http_code}' \
    -X POST -H 'Content-Type: application/json' -d @"$T/q.json" "$GRAF/api/ds/query" 2> /dev/null || true
}
nombre() { # source expression : somme des valeurs (0 si aucune série), « illisible » sinon
  [ "$(graf "$1" "$2")" = 200 ] || { echo illisible; return; }
  jq -r '[.results.A.frames[]?.data.values[1][0]?] | map(select(. != null)) | if length == 0 then "0" else (add | tostring) end' "$T/r.json" 2> /dev/null || echo illisible
}
audit() { nombre loki "sum(count_over_time({noeud=\"sc-stockage\", source=\"audit-zot\"} |= \"$1\" [$(( $(date -u +%s) - $2 ))s]))"; }
ratio() { nombre prometheus 'disque_utilise_ratio{point="/"}'; }
controle_prov() { # mode libellé fichier sujet bundle-construire « hex présents » « hex absents »
  local m=$1 l=$2 f=$3 v
  "$m" "$l sujet" "$(jq -r '[.subject[] | .name + "@sha256:" + .digest.sha256] | join(" ")' "$f")" "$4"
  "$m" "$l source" "$(jq -r --arg u "git+$DEPOT_GIT" '[.predicate.buildDefinition.resolvedDependencies[]? | select(.uri == $u) | "sha1:" + .digest.sha1] | unique | join(" ")' "$f")" "sha1:$COMMIT"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | select((.name // "") | startswith("pipelineTask")) | (.content // empty) | @base64d | fromjson
    | "\([.spec.taskRef.params[]? | select(.name == "name") | .value] | join(","))|\([.spec.taskRef.params[]? | select(.name == "bundle") | .value] | join(","))|\(.spec.podTemplate.runtimeClassName // "")|\([.status.results[]? | select(.name == "IMAGE_URL" or .name == "IMAGE_DIGEST") | .name + "=" + .value] | sort | join(","))"' "$f" 2> /dev/null | sort > "$T/taches" || true
  sed 's/^/     tâche : /' "$T/taches" | cut -c1-260
  "$m" "$l tâches de la provenance" "$(cut -d'|' -f1 "$T/taches" | paste -sd' ')" "construire-deb preparer-deb publier-image"
  "$m" "$l construire-deb : bundle et runtimeClassName dans la spec signée" "$(grep '^construire-deb|' "$T/taches" | cut -d'|' -f2,3)" "$5|kata"
  "$m" "$l publier-image : IMAGE_DIGEST et IMAGE_URL" "$(grep '^publier-image|' "$T/taches" | cut -d'|' -f4)" "IMAGE_DIGEST=${4#*@},IMAGE_URL=${4%@*}"
  jq -r '.predicate.buildDefinition.resolvedDependencies[]? | "  \(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))"' "$f" | cut -c1-200 || true
  for v in $6; do
    "$m" "$l dépendance résolue ${v:0:8}" "$(jq --arg d "$v" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d)] | length > 0' "$f")" true
  done
  { cat "$f"; jq -r '.predicate.buildDefinition.resolvedDependencies[]? | (.content // empty) | @base64d' "$f" 2> /dev/null || true; } > "$T/texte"
  for v in $7; do
    "$m" "$l occurrences de ${v:0:8} (énoncé et contenus décodés)" "$(grep -o "$v" "$T/texte" | grep -c . || true)" 0
  done
}
pr_lu() { # nom du PipelineRun s'il existe, vide s'il n'existe pas, « illisible (code n) » si le get échoue
  local o c=0
  o=$(kc get pipelinerun -n "$NS" "$PR" --ignore-not-found -o name 2> /dev/null) || c=$?
  [ "$c" = 0 ] && echo "$o" || echo "illisible (code $c)"
}
objets() { # Task construire-deb et Pipeline sample-app-deb dans builds, triés (vide si aucun) ; « illisible » si un get échoue
  local a b c1=0 c2=0
  a=$(kc get task construire-deb -n "$NS" --ignore-not-found -o name 2> "$T/get.err") || c1=$?
  b=$(kc get pipeline sample-app-deb -n "$NS" --ignore-not-found -o name 2>> "$T/get.err") || c2=$?
  [ "$c1" = 0 ] && [ "$c2" = 0 ] || { echo "illisible (codes $c1 $c2 : $(head -c 160 "$T/get.err" | tr '\n' ' '))"; return; }
  printf '%s\n%s\n' "$a" "$b" | grep . | sort | paste -sd' ' || true
}
dry_run() { # fichier attendu : stdout jugé, stderr (avertissements) journalisé à part
  local o c=0
  o=$(kc create --dry-run=server -n "$NS" -f "$1" -o name 2> "$T/dry.err") || c=$?
  sed 's/^/     stderr | /' "$T/dry.err" | cut -c1-220
  attendu "D2-7 dry-run serveur ${1##*/}" "$o (code $c)" "$2 (code 0)"
}

etape_admission() {
  local r a e
  accord
  precedent sec
  valeurs; sources; diffs
  trap nettoyer EXIT
  echo "## D2-35 références épinglées présentes dans le vrai Zot (anonyme, arrêt fermé)"
  for r in "$IMG" "$FERM" "$SOURCES" "$PKGREF" "$REG/tekton/tasks/preparer-deb@$BPR" "$REG/tekton/tasks/publier-image@$PU"; do
    attendu "D2-35 ${r#"$REG"/}" "$(present "${r#"$REG"/}")" "${r#*@}"
  done
  echo "relevé (non compté) ancres de la 07d : construire-deb@${CD07:7:8} $(present "tekton/tasks/construire-deb@$CD07") ; sample-app-deb@${P07:7:8} $(present "tekton/pipelines/sample-app-deb@$P07")"
  echo "## D2-36 absences (arrêt fermé)"
  attendu "D2-36 PipelineRun $PR absent" "$(pr_lu)" ""
  catalogue "$T/cat-adm"
  attendu "D2-36 $DEPOT_N absent du catalogue" "$(grep -c -x -F "$DEPOT_N" "$T/cat-adm" || true)" 0
  attendu "D2-36 $DEPOT_N@$MANIF (anonyme)" "$(present "$DEPOT_N@$MANIF")" absent
  echo "relevé (non compté) dépôts au catalogue : $(grep -c . "$T/cat-adm")"
  echo "## D2-19 et D2-20 témoin sur le deb en service $MANIF_T (arrêt fermé avant toute signature)"
  attendu "D2-19 $DEPOT_T@$MANIF_T servi (anonyme)" "$(present "$DEPOT_T@$MANIF_T")" "$MANIF_T"
  a=$(couches "$DEPOT_T" "$MANIF_T" att)
  releve "D2-19 couches .att de ${MANIF_T:7:8}" "$a" 4
  echo "D2-19 couches .att de ${MANIF_T:7:8} : $a"
  e=$(enveloppes "$CLE_CHAINS" "$DEPOT_T" "$MANIF_T" "$T/temoin-tout.json")
  attendu "D2-19 enveloppes vérifiées par la clé de Chains = couches .att" "$e" "$a"
  r=$(referrers "$MANIF_T")
  [ "$r" != illisible ] || { echo "KO   referrers de $MANIF_T illisibles" >&2; exit 1; }
  releve "D2-19 referrers d'horodatage de ${MANIF_T:7:8}" "$r" 4
  echo "D2-19 referrers de ${MANIF_T:7:8} : $r"
  jq -c 'select(any(.predicate.buildDefinition.resolvedDependencies[]?; (.name // "") | startswith("pipelineTask")))' "$T/temoin-tout.json" > "$T/temoin-pt.json"
  jq -c --arg d "${P07#sha256:}" 'select(any(.predicate.buildDefinition.resolvedDependencies[]?; (.digest.sha256 // "") == $d))' "$T/temoin-pt.json" > "$T/temoin.json"
  releve "D2-20 enveloppes à entrées pipelineTask" "$(grep -c . "$T/temoin-pt.json" || true)" 2
  releve "D2-20 dont celles qui citent ${P07:7:8}" "$(grep -c . "$T/temoin.json" || true)" 2
  attendu "D2-20 au moins une enveloppe témoin" "$([ "$(grep -c . "$T/temoin.json" || true)" -ge 1 ] && echo oui || echo non)" oui
  while IFS= read -r e; do
    printf '%s\n' "$e" > "$T/une.json"
    echo "### enveloppe témoin, invocationId $(jq -r '.predicate.runDetails.metadata.invocationId' "$T/une.json")"
    controle_prov attendu "D2-20" "$T/une.json" "$REG/$DEPOT_T@$MANIF_T" "$REG/tekton/tasks/construire-deb@$CD07" \
      "${FERM07##*:} ${SOURCES##*:} ${PKG07##*:} ${IMG07##*:} ${P07#sha256:} ${CD07#sha256:} ${BPR#sha256:} ${PU#sha256:}" \
      "${FERM#*@sha256:} ${PKGREF#*@sha256:} ${IMG#*@sha256:}"
  done < "$T/temoin.json"
  head -1 "$T/temoin.json" > "$T/temoin-champs.json"
  echo "D2-20 champs du témoin : $(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/temoin-champs.json")"
  echo "## D2-6 à D2-8 dry-run serveur (rien créé)"
  attendu "D2-6 Task construire-deb et Pipeline sample-app-deb dans $NS, avant" "$(objets)" ""
  dry_run "$COP_T" task.tekton.dev/construire-deb
  dry_run "$COP_P" pipeline.tekton.dev/sample-app-deb
  attendu "D2-8 mêmes objets dans $NS, après" "$(objets)" ""
  echo "admission : rien créé ; écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_signer_tache() {
  local s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  [ ! -e "$SIG_T" ] || { echo "KO   déjà écrit (jamais refait) : ${SIG_T#"$repo"/}" >&2; exit 1; }
  precedent sec admission
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  s=$T/t-signee.yaml
  if [ -s "$s" ]; then
    echo "D2-9 construire-deb : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  else
    timeout 120 tkn task sign "$COP_T" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn task sign" >&2; exit 1; }
    echo "D2-9 construire-deb : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  fi
  controles_tache "D2-9 construire-deb" "$s" "$COP_T"
  zj_ouvrir; zj_temoins
  a=$(zj_digest "$s" tekton/tasks/construire-deb a); b=$(zj_digest "$s" tekton/tasks/construire-deb b)
  attendu "D2-9 deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT construire-deb : $REG/tekton/tasks/construire-deb@$a"
  zj_fermer
  cp "$s" "$SIG_T"
  attendu "D2-9 fichier signé écrit sous debian12/taches/" "$(cmp -s "$s" "$SIG_T" && echo oui)" oui
  echo "debian12/taches/construire-deb.signee.yaml : sha256 $(sha "$SIG_T")"
  echo "écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
}

predit_de() { # journal nom : digest de la ligne BUNDLE PRÉDIT (une seule exigée)
  local l; l=$(sed -n "s#^BUNDLE PRÉDIT $2 : .*@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$1")
  attendu "$2 : une ligne BUNDLE PRÉDIT dans ${1##*/}" "$(grep -c . <<< "$l")" 1 > /dev/null; echo "$l"
}
pousse_de() { # journal nom : digest de la ligne BUNDLE POUSSÉ (une seule exigée)
  local l; l=$(sed -n "s#^BUNDLE POUSSÉ $2 : .*@\(sha256:[0-9a-f]\{64\}\)\$#\1#p" "$1")
  attendu "$2 : une ligne BUNDLE POUSSÉ dans ${1##*/}" "$(grep -c . <<< "$l")" 1 > /dev/null; echo "$l"
}
pousser() { # fichier dépôt prédit libellé : deux poussées (première égale au prédit, arrêt fermé sinon) ; ligne BUNDLE POUSSÉ
  local d1 d2
  d1=$(bundle "$1" "$2" "$ETIQ")
  attendu "$4 $2 : première poussée, digest égal au digest prédit (arrêt fermé sinon)" "$d1" "$3"
  d2=$(bundle "$1" "$2" "$ETIQ")
  mesure "$4 $2 : seconde poussée, même digest" "$d2" "$d1"
  echo "BUNDLE POUSSÉ ${2##*/} : $REG/$2@$d1"
}
pousser_bundle() { # fichier dépôt prédit libellé : poussées sous 16-d12, authentification créée puis effacée
  (umask 077 && mkdir -p "$T/auth/docker")
  auth_zot "$T/auth/docker/config.json"
  pousser "$@"
  find ~/.cache/supply-chain-poc/16/d2/travail/auth -mindepth 1 -delete
  attendu "authentification effacée" "$(find "$T/auth" -mindepth 1 | grep -c . || true)" 0
}

etape_bundle_tache() {
  local p d e0 c f0
  accord
  precedent sec admission signer-tache
  [ ! -e "$RES/d12-d2-bundle-tache-passage1.log" ] || { echo "KO   bundle-tache déjà passé une fois : une nouvelle poussée dépasse l'accord, question au propriétaire" >&2; exit 1; }
  valeurs; sources
  trap nettoyer EXIT
  attendu "D2-10 fichier signé" "$(suivi_git "$SIG_T")" "suivi et égal à HEAD"
  controles_tache "D2-10 construire-deb" "$SIG_T" "$COP_T"
  p=$(predit_de "$J_ST" construire-deb)
  zj_ouvrir; zj_temoins
  attendu "D2-10 digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIG_T" tekton/tasks/construire-deb c)" "$p"
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot, Grafana)"
  d=$(present "tekton/tasks/construire-deb:$ETIQ")
  [ "$d" = absent ] || [ "$d" = "$p" ] || { echo "KO   tekton/tasks/construire-deb:$ETIQ déjà sur $d (attendu : absent ou $p) ; jamais déplacé" >&2; exit 1; }
  echo "D2-10 tekton/tasks/construire-deb:$ETIQ avant : $d"
  e0=$(etiquettes tekton/tasks/construire-deb); echo "$e0" > "$T/etiq-t-avant"
  echo "D2-10 étiquettes de tekton/tasks/construire-deb avant : $e0"
  c=$(present tekton/tasks/construire-deb:07d); echo "$c" > "$T/t07d-avant"
  releve "D2-10 tekton/tasks/construire-deb:07d" "$c" "$CD07"
  # état initial, relu par build (D2-33) dans ce journal
  f0=$(( $(date -u +%s) - 600 ))
  echo "fenêtre initiale : $f0"
  for c in tekton/tasks/construire-deb tekton/pipelines/sample-app-deb; do
    d=$(audit "$c" "$f0")
    [ "$d" != illisible ] || { echo "KO   Loki illisible avant les poussées" >&2; exit 1; }
    echo "audit initial $c : $d"
  done
  d=$(ratio); [ "$d" != illisible ] || { echo "KO   disque illisible avant les poussées" >&2; exit 1; }
  echo "disque initial : $d"
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  pousser_bundle "$SIG_T" tekton/tasks/construire-deb "$p" D2-11
  echo "## après"
  mesure "D2-12 tekton/tasks/construire-deb:$ETIQ (anonyme)" "$(present "tekton/tasks/construire-deb:$ETIQ")" "$p"
  mesure "D2-12 tekton/tasks/construire-deb:07d inchangée" "$(present tekton/tasks/construire-deb:07d)" "$(cat "$T/t07d-avant")"
  mesure "D2-12 étiquettes : celles d'avant plus $ETIQ" "$(etiquettes tekton/tasks/construire-deb)" "$( { tr ' ' '\n' < "$T/etiq-t-avant" | grep -vx aucune; echo "$ETIQ"; } | sort -u | paste -sd' ')"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

copie_admise() { # la copie de la pipeline est celle que le dry-run a jugée (sha256 du journal d'admission)
  attendu "copie de la pipeline : sha256 = celui du journal d'admission" "$(sha "$COP_P")" \
    "$(une "copie de la pipeline (admission)" "$J_ADM" 's/^     copie de la pipeline : [0-9]* lignes, sha256 \([0-9a-f]\{64\}\)$/\1/p')"
}
rendre_pipeline() { # D2-13 : copie dont seule l'épingle de construire change (ligne exacte, une occurrence)
  local n v
  attendu "D2-13 journal de bundle-tache" "$(suivi_git "$J_BT")" "suivi et égal à HEAD"
  n=$(pousse_de "$J_BT" construire-deb)
  attendu "D2-13 construire-deb : poussé = prédit (journal de signer-tache)" "$n" "$(predit_de "$J_ST" construire-deb)"
  CD_N=$REG/tekton/tasks/construire-deb@$n
  python3 -I - "$COP_P" "$T/pi.yaml" "$REG/tekton/tasks/construire-deb@$CD07" "$CD_N" << 'PY'
import sys
src, dst, a, b = sys.argv[1:5]
t = open(src, encoding='utf-8').read()
l = "        value: " + a + "\n"
assert t.count(l) == 1, "ligne de l'épingle provisoire : " + str(t.count(l))
open(dst, 'w', encoding='utf-8').write(t.replace(l, "        value: " + b + "\n"))
PY
  attendu "D2-13 épingle de construire" "$(bref "$T/pi.yaml" construire)" "$CD_N"
  attendu "D2-13 chemins qui diffèrent entre copie et rendu, par nom" "$(noms "$COP_P" "$T/pi.yaml")" ".spec.tasks[construire].taskRef.params[bundle].value"
  for v in "${CD07#sha256:}" "${FERM07##*:}" "${PKG07##*:}"; do attendu "D2-13 occurrences de ${v:0:8} dans le rendu" "$(grep -c "$v" "$T/pi.yaml" || true)" 0; done
  for v in "${n#sha256:}" "${FERM##*:}" "${PKGREF##*:}" "${SOURCES##*:}" "${BPR#sha256:}" "${PU#sha256:}"; do attendu "D2-13 occurrences de ${v:0:8} dans le rendu" "$(grep -c "$v" "$T/pi.yaml" || true)" 1; done
  attendu "D2-13 valeurs exactement « $REG/$DEPOT_T »" "$(grep -c -x -F "      value: $REG/$DEPOT_T" "$T/pi.yaml" || true)" 0
  echo "rendu sample-app-deb : $(wc -l < "$T/pi.yaml") lignes, sha256 $(sha "$T/pi.yaml")"
}

etape_signer_pipeline() {
  local s a b
  accord
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  [ ! -e "$SIG_P" ] || { echo "KO   déjà écrit (jamais refait) : ${SIG_P#"$repo"/}" >&2; exit 1; }
  precedent sec admission signer-tache bundle-tache
  copie_admise
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  valeurs; sources
  trap nettoyer EXIT
  rendre_pipeline
  attendu "D2-13 tekton/tasks/construire-deb:$ETIQ servie (anonyme)" "$(present "tekton/tasks/construire-deb:$ETIQ")" "${CD_N#*@}"
  s=$T/p-signee.yaml
  if [ -s "$s" ]; then
    echo "D2-14 sample-app-deb : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  else
    timeout 120 tkn pipeline sign "$T/pi.yaml" -K "$CLE" -f "$s" < /dev/null > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "D2-14 sample-app-deb : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  fi
  controles_pipeline "D2-14 sample-app-deb" "$s" "$T/pi.yaml" "${CD_N##*:}" "${CD07#sha256:}"
  attendu "D2-14 contenu signé et copie, chemins qui diffèrent par nom" "$(noms "$s" "$COP_P")" ".metadata.annotations.tekton.dev/signature ; .spec.tasks[construire].taskRef.params[bundle].value"
  zj_ouvrir; zj_temoins
  attendu "D2-14 bundle de construire-deb redonné dans le Zot jetable" "$(zj_digest "$SIG_T" tekton/tasks/construire-deb temoin)" "${CD_N#*@}"
  a=$(zj_digest "$s" tekton/pipelines/sample-app-deb a); b=$(zj_digest "$s" tekton/pipelines/sample-app-deb b)
  attendu "D2-14 deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  echo "BUNDLE PRÉDIT sample-app-deb : $REG/tekton/pipelines/sample-app-deb@$a"
  zj_fermer
  cp "$s" "$SIG_P"
  attendu "D2-14 fichier signé écrit sous debian12/pipelines/" "$(cmp -s "$s" "$SIG_P" && echo oui)" oui
  echo "debian12/pipelines/sample-app-deb.signee.yaml : sha256 $(sha "$SIG_P")"
  echo "écarts mesurés : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_bundle_pipeline() {
  local p d e0 c
  accord
  precedent sec admission signer-tache bundle-tache signer-pipeline
  [ ! -e "$RES/d12-d2-bundle-pipeline-passage1.log" ] || { echo "KO   bundle-pipeline déjà passé une fois : une nouvelle poussée dépasse l'accord, question au propriétaire" >&2; exit 1; }
  copie_admise
  valeurs; sources
  trap nettoyer EXIT
  attendu "D2-15 journal de signer-pipeline" "$(suivi_git "$J_SP")" "suivi et égal à HEAD"
  rendre_pipeline
  attendu "D2-15 fichier signé" "$(suivi_git "$SIG_P")" "suivi et égal à HEAD"
  controles_pipeline "D2-15 sample-app-deb" "$SIG_P" "$T/pi.yaml" "${CD_N##*:}" "${CD07#sha256:}"
  p=$(predit_de "$J_SP" sample-app-deb)
  zj_ouvrir; zj_temoins
  zj_digest "$SIG_T" tekton/tasks/construire-deb temoin > /dev/null
  attendu "D2-15 digest recalculé dans le Zot jetable = digest prédit" "$(zj_digest "$SIG_P" tekton/pipelines/sample-app-deb c)" "$p"
  zj_fermer
  echo "## avant les poussées (lectures anonymes de Zot)"
  d=$(present "tekton/pipelines/sample-app-deb:$ETIQ")
  [ "$d" = absent ] || [ "$d" = "$p" ] || { echo "KO   tekton/pipelines/sample-app-deb:$ETIQ déjà sur $d (attendu : absent ou $p) ; jamais déplacé" >&2; exit 1; }
  echo "D2-15 tekton/pipelines/sample-app-deb:$ETIQ avant : $d"
  e0=$(etiquettes tekton/pipelines/sample-app-deb); echo "$e0" > "$T/etiq-p-avant"
  echo "D2-15 étiquettes de tekton/pipelines/sample-app-deb avant : $e0"
  c=$(present tekton/pipelines/sample-app-deb:07d-4); echo "$c" > "$T/p07d4-avant"
  releve "D2-15 tekton/pipelines/sample-app-deb:07d-4" "$c" "$P07"
  sans_ecart "les poussées"
  echo "## poussées par poc-ecriture (TZ=$TZ)"
  pousser_bundle "$SIG_P" tekton/pipelines/sample-app-deb "$p" D2-16
  echo "## après"
  mesure "D2-17 tekton/pipelines/sample-app-deb:$ETIQ (anonyme)" "$(present "tekton/pipelines/sample-app-deb:$ETIQ")" "$p"
  mesure "D2-17 tekton/pipelines/sample-app-deb:07d-4 inchangée" "$(present tekton/pipelines/sample-app-deb:07d-4)" "$(cat "$T/p07d4-avant")"
  mesure "D2-17 étiquettes : celles d'avant plus $ETIQ" "$(etiquettes tekton/pipelines/sample-app-deb)" "$( { tr ' ' '\n' < "$T/etiq-p-avant" | grep -vx aucune; echo "$ETIQ"; } | sort -u | paste -sd' ')"
  echo "aucun appel au cluster dans cette étape"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

# --- build ---
fin_pr() { # attend la fin (3600 s au plus) ; « statut|raison »
  local st=""
  for _ in $(seq 1800); do
    st=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}')
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)"'
}
IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")   # adresse du registre, points échappés pour sed
masque() { sed "s#$IP_RE#[adresse du registre]#g" "$1"; }

etape_build() {
  local a0 r0 hn0 hn1 au0 au1 ra0 ra1 r uid d dc t p pt img v fin_s c x fen debut ib
  accord
  precedent sec admission signer-tache bundle-tache signer-pipeline bundle-pipeline
  valeurs
  trap nettoyer EXIT
  PIPE_N=$REG/tekton/pipelines/sample-app-deb@$(pousse_de "$J_BP" sample-app-deb)
  CD_N=$REG/tekton/tasks/construire-deb@$(pousse_de "$J_BT" construire-deb)
  rendre_prs "$PIPE_N"
  attendu "D2-18 aucun bouche-trou dans le PipelineRun rendu" "$(grep -c A_REMPLIR "$T/pr.json" || true)" 0
  DEBUT=$(( $(date -u +%s) - 300 ))
  echo "## D2-18 avant (lectures, arrêt fermé)"
  attendu "D2-18 tekton/pipelines/sample-app-deb:$ETIQ" "$(present "tekton/pipelines/sample-app-deb:$ETIQ")" "${PIPE_N#*@}"
  attendu "D2-18 tekton/tasks/construire-deb:$ETIQ" "$(present "tekton/tasks/construire-deb:$ETIQ")" "${CD_N#*@}"
  attendu "D2-18 $PR absent" "$(pr_lu)" ""
  catalogue "$T/cat-avant"
  attendu "D2-18 $DEPOT_N absent du catalogue" "$(grep -c -x -F "$DEPOT_N" "$T/cat-avant" || true)" 0
  echo "relevé (non compté) dépôts au catalogue : $(grep -c . "$T/cat-avant")"
  a0=$(une "D2-19 couches (admission)" "$J_ADM" "s/^D2-19 couches .att de ${MANIF_T:7:8} : \([0-9]*\)$/\1/p")
  r0=$(une "D2-19 referrers (admission)" "$J_ADM" "s/^D2-19 referrers de ${MANIF_T:7:8} : \([0-9]*\)$/\1/p")
  hn0=$(referrers "$MANIF"); au0=$(audit "$DEPOT_N" "$DEBUT"); ra0=$(ratio)
  echo "avant : referrers de ${MANIF:7:8} : $hn0 ; audit de Zot ($DEPOT_N) : $au0 ; disque_utilise_ratio : $ra0"
  [ "$hn0" != illisible ] && [ "$au0" != illisible ] && [ "$ra0" != illisible ] || { echo "KO   lecture illisible avant le PipelineRun" >&2; exit 1; }
  echo "## D2-21 dry-run serveur"
  kc create --dry-run=server -f "$T/pr.json" > "$T/dry.out" 2>&1 && r=admis || r="refusé ($(head -c 200 "$T/dry.out" | tr '\n' ' '))"
  attendu "D2-21 dry-run serveur du PipelineRun" "$r" admis
  sans_ecart "le create"
  echo "## PipelineRun"
  kc create -f "$T/pr.json" > /dev/null
  set +e   # après le create, plus rien n'arrête le script : tout est en mesure
  echo "$PR créé à $(date -u +%TZ) ($PIPE_N)"
  uid=$(kc get pipelinerun -n "$NS" "$PR" -o jsonpath='{.metadata.uid}')
  echo "uid du PipelineRun : $uid"
  r=$(fin_pr)
  fin_s=$(date -u +%s)
  echo "fin à $(date -u +%TZ) : $r"
  mesure "D2-22 $PR réussi" "$r" "True|Succeeded"
  [ "$r" = "True|Succeeded" ] || echo "     message du PipelineRun : $(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.conditions[]? | select(.type == "Succeeded") | .message // "-"] | join(" ")' | tr '\n' ' ' | cut -c1-300)"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '(.status.completionTime | fromdate) - (.status.startTime | fromdate)' 2> /dev/null || echo -)
  mesure "D2-22 durée sous 900 s ($d s)" "$([ "$d" -lt 900 ] 2> /dev/null && echo oui || echo non)" oui
  mesure "D2-24 TaskRuns du PipelineRun" "$(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o name | grep -c . || true)" 3
  : > "$T/pods"
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do
    kc get taskrun -n "$NS" "$t" -o json > "$T/tr-$t.json"
    pt=$(jq -r '.metadata.labels["tekton.dev/pipelineTask"] // "-"' "$T/tr-$t.json")
    cp "$T/tr-$t.json" "$T/tr-$pt.json"
    p=$(jq -r '.status.podName // ""' "$T/tr-$t.json")
    mesure "D2-23/D2-24 TaskRun $pt : raison" "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" Succeeded
    [ "$(jq -r '.status.conditions[0].reason // "-"' "$T/tr-$t.json")" = Succeeded ] || echo "     message du TaskRun $pt : $(jq -r '.status.conditions[0].message // "-"' "$T/tr-$t.json" | tr '\n' ' ' | cut -c1-300)"
    [ -n "$p" ] || { echo "     TaskRun $t sans pod"; continue; }
    kc get pod -n "$NS" "$p" -o json > "$T/pod-$pt.json"
    img=$(jq -r '[.spec.containers[] | select(.name | startswith("step-")) | .image] | unique | join(" ")' "$T/pod-$pt.json")
    echo "### TaskRun $t ($(jq -r '"\(.status.startTime) → \(.status.completionTime)"' "$T/tr-$t.json")), pod $p sur $(jq -r '.spec.nodeName' "$T/pod-$pt.json"), runtimeClassName « $(jq -r '.spec.runtimeClassName // ""' "$T/pod-$pt.json") », tekton.dev/task=$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod-$pt.json"), tekton.dev/pipelineTask=$pt"
    echo "     image : $img"
    v=$(jq -r '[.status.containerStatuses[]? | select(.name | startswith("step-")) | .imageID] | unique | join(" ")' "$T/pod-$pt.json")
    echo "     imageID (rapporté par le nœud) : $v"
    kc logs -n "$NS" "$p" --all-containers 2>&1 | grep -viE 'jeton|token' > "$T/log-$pt" || true
    grep -vE '^\s*$' "$T/log-$pt" | grep -vE '^ [a-z0-9]|^(Package|Source|Binary|Architecture|Version|Checksums|Build-|Environment|Format|Installed-Build-Depends|  )' | tail -n 16 | cut -c1-240 | sed 's/^/     /'
    case $pt in construire) x=kata ;; *) x="" ;; esac
    mesure "D2-24 $pt : nœud et runtimeClassName" "$(jq -r '.spec.nodeName + "|" + (.spec.runtimeClassName // "")' "$T/pod-$pt.json")" "sc-build|$x"
    echo "$p" >> "$T/pods"
    if [ "$pt" = construire ]; then
      mesure "D2-24 construire : image de l'étape = image de B" "$img" "$IMG"
      mesure "D2-24 construire : imageID (prédit)" "$v" "$IMG"
      mesure "D2-24 construire : étiquette tekton.dev/task (NetworkPolicy)" "$(jq -r '.metadata.labels["tekton.dev/task"] // "-"' "$T/pod-$pt.json")" construire-deb
    fi
  done
  mesure "D2-24 pods de tâches lus" "$(grep -c . "$T/pods" || true)" 3
  echo "## D2-25 journal de construire comparé au banc (d12-d-banc.log)"
  touch "$T/log-construire"; masque "$T/log-construire" > "$T/lc"
  mesure "D2-25 témoins réseau (4 lignes, égales au banc)" "$(grep -E '^témoin ' "$T/lc" | sha256sum | cut -c1-16)" "$(sed -n 's/^     \(témoin .*\)$/\1/p' "$J_BANC" | sha256sum | cut -c1-16)"
  mesure "D2-25 nombre de témoins réseau" "$(grep -c -E '^témoin .*: échec, code 124 \(attendu\)$' "$T/lc" || true)" 4
  mesure "D2-25 fermeture revérifiée" "$(grep -c -x -F "$L_FERM" "$T/lc" || true)" 1
  mesure "D2-25 paquet source (trois sha256)" "$(grep -c -x -F "$L_SRC" "$T/lc" || true)" 1
  mesure "D2-25 sbuild rc 0, aucune ligne apt en http(s)" "$(grep -c -E '^sbuild : rc 0 en [0-9]+ s ; lignes apt Get, Hit, Ign ou Err en http\(s\) : 0$' "$T/lc" || true)" 1
  echo "     $(grep -E '^sbuild : rc' "$T/lc" | head -1)"
  mesure "D2-25 deb produit (sha256, octets)" "$(grep -c -x -F "$L_DEB" "$T/lc" || true)" 1
  awk '/^Installed-Build-Depends:/ {b = 1; next} b && /^[^ ]/ {b = 0} b' "$T/lc" | sed -E 's/^ *([^ ]+) \(= ([^)]+)\),?$/\1=\2/' | sort > "$T/ibd"
  grep -v '^#' "$VERROU" | awk 'NF {print $1 "=" $2}' | sort | grep -vE '^(lib)?fakeroot=' > "$T/ibd-attendu"
  mesure "D2-25 Installed-Build-Depends (nombre, différences avec le verrou hors fakeroot)" "$(wc -l < "$T/ibd") $(comm -3 "$T/ibd" "$T/ibd-attendu" | wc -l)" "165 0"
  if [ -s "$KB/ibd.txt" ]; then mesure "D2-25 Installed-Build-Depends = ceux du banc" "$(cmp -s "$T/ibd" "$KB/ibd.txt" && echo égaux || echo différents)" égaux
  else echo "relevé (non compté) ibd.txt du banc absent : comparaison non faite"; fi
  mesure "D2-26 ligne couche, configuration, manifeste = banc" "$(grep -c -x -F "$L_COUCHE" "$T/lc" || true)" 1
  echo "     $(grep -E '^couche sha256:' "$T/lc" | head -1 | cut -c1-240)"
  echo "## D2-26 critère"
  dc=$(jq -r '[.status.results[]? | select(.name == "DIGEST_CONSTRUIT") | .value] | join(" ")' "$T/tr-construire.json" 2> /dev/null)
  mesure "D2-26 DIGEST_CONSTRUIT du TaskRun construire (même si publier échoue) = manifeste du banc" "$dc" "$MANIF"
  d=$(kc get pipelinerun -n "$NS" "$PR" -o json | jq -r '[.status.results[]? | select(.name == "IMAGE_DIGEST") | .value] | join(" ")')
  echo "image publiée : $REG/$DEPOT_N@$d"
  mesure "D2-26 CRITÈRE : IMAGE_DIGEST = manifeste du banc" "$d" "$MANIF"
  [ -n "$d" ] || d=$MANIF
  mesure "D2-26 publier-image : publiée et relue" "$(grep -c -F "publiée : $REG/$DEPOT_N@$d (relue en lecture anonyme)" "$T/log-publier" 2> /dev/null || true)" 1
  mesure "D2-26 $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  for t in $(kc get taskrun -n "$NS" -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}'); do echo "TaskRun $t : uid $(kc get taskrun -n "$NS" "$t" -o jsonpath='{.metadata.uid}')"; mesure "D2-26 TaskRun $t signé par Chains" "$(signe taskrun "$t")" true; done
  c=$(jq -r '[.spec.volumes[]? | select(.persistentVolumeClaim) | .persistentVolumeClaim.claimName] | unique | join(" ")' "$T/pod-construire.json" 2> /dev/null)
  for v in $c; do kc get pvc -n "$NS" "$v" -o json | jq -r --arg u "$uid" '"PVC \(.metadata.name), uid \(.metadata.uid), \(.status.phase), classe \(.spec.storageClassName), \(.spec.resources.requests.storage), propriétaire = PipelineRun : \(any(.metadata.ownerReferences[]?; .uid == $u))"'; done > "$T/pvc"
  cat "$T/pvc"
  echo "## après (lectures)"
  ( catalogue "$T/cat-apres" ) || { echo "ÉCART D2-27 : catalogue illisible après le create"; ECARTS=$((ECARTS + 1)); : > "$T/cat-apres"; }
  echo "noms neufs au catalogue : $(comm -13 "$T/cat-avant" "$T/cat-apres" | paste -sd' ')"
  mesure "D2-27 $DEPOT_N parmi les noms neufs" "$(comm -13 "$T/cat-avant" "$T/cat-apres" | grep -c -x -F "$DEPOT_N" || true)" 1
  mesure "D2-27 noms retirés du catalogue" "$(comm -23 "$T/cat-avant" "$T/cat-apres" | grep -c . || true)" 0
  mesure "D2-27 $d servi sous $DEPOT_N (anonyme)" "$(present "$DEPOT_N@$d")" "$d"
  mesure "D2-27 étiquettes de version sous $DEPOT_N" "$(etiquettes "$DEPOT_N")" aucune
  for _ in $(seq 12); do [ "$(couches "$DEPOT_N" "$d" att)" -ge 2 ] 2> /dev/null && break; sleep 5; done
  mesure "D2-28 couches .att sous $DEPOT_N" "$(couches "$DEPOT_N" "$d" att)" 2
  mesure "D2-28 enveloppes vérifiées par la clé de Chains" "$(enveloppes "$CLE_CHAINS" "$DEPOT_N" "$d" "$T/apres.json")" 2
  echo "couches .sig sous $DEPOT_N : $(couches "$DEPOT_N" "$d" sig) (relevé, non jugé)"
  jq -c --arg u "$uid" 'select(.predicate.runDetails.metadata.invocationId == $u)' "$T/apres.json" > "$T/prov.json"
  mesure "D2-28 enveloppes du PipelineRun $PR (invocationId)" "$(grep -c . "$T/prov.json" || true)" 1
  head -1 "$T/prov.json" > "$T/neuve.json"
  if [ -s "$T/neuve.json" ]; then
    mesure "D2-28 predicateType, buildType, builder.id = ceux du témoin" \
      "$(jq -r '[.predicateType, .predicate.buildDefinition.buildType, .predicate.runDetails.builder.id] | join("|")' "$T/neuve.json")" \
      "$(sed -n 's/^D2-20 champs du témoin : //p' "$J_ADM")"
    controle_prov mesure "D2-29" "$T/neuve.json" "$REG/$DEPOT_N@$MANIF" "$CD_N" \
      "${FERM##*:} ${SOURCES##*:} ${PKGREF##*:} ${IMG##*:} ${PIPE_N##*:} ${CD_N##*:} ${BPR#sha256:} ${PU#sha256:}" \
      "${FERM07##*:} ${PKG07##*:} ${CD07#sha256:} ${P07#sha256:} ${IMG07##*:}"
    v=$(jq -r --arg d "${IMG##*:}" '[.predicate.buildDefinition.resolvedDependencies[]? | select((.digest.sha256 // "") == $d) | .uri] | unique | join(" ")' "$T/neuve.json")
    echo "     nom(s) sous lesquels l'image de B (${IMG##*:}) est citée : $v"
  else echo "ÉCART D2-28/D2-29 : aucune provenance du PipelineRun à contrôler"; ECARTS=$((ECARTS + 1)); fi
  mesure "D2-30 clé des tâches refusée" "$(enveloppes "$PUB" "$DEPOT_N" "$d" "$T/autre.json")" refusée
  echo "## D2-32 horodatage automatique (relevé toutes les 15 s, 300 s au plus)"
  for _ in $(seq 20); do hn1=$(referrers "$d"); [ "$hn1" != illisible ] && [ "$hn1" -ge $((hn0 + 2)) ] 2> /dev/null && break; sleep 15; done
  echo "horodatage de $d : $hn0 → $hn1 referrer(s) à $(date -u +%TZ)"
  mesure "D2-32 referrers de $d avant le PipelineRun" "$hn0" 0
  mesure "D2-32 bundles d'horodatage ajoutés" "$([ "$hn1" != illisible ] && echo $((hn1 - hn0)) || echo illisible)" 2
  echo "## D2-31 deb en service ${MANIF_T:7:8} (mesuré, non bloquant)"
  mesure "D2-31 couches .att de ${MANIF_T:7:8} = admission" "$(couches "$DEPOT_T" "$MANIF_T" att)" "$a0"
  mesure "D2-31 referrers de ${MANIF_T:7:8} = admission" "$(referrers "$MANIF_T")" "$r0"
  x=$(( 180 - ( $(date -u +%s) - fin_s ) ))
  [ "$x" -le 0 ] || { echo "attente de $x s : Grafana relevé au moins 180 s après la fin du PipelineRun (délai d'ingestion)"; sleep "$x"; }
  echo "## D2-33 Grafana ($(date -u +%TZ))"
  while read -r p; do
    v=$(nombre loki "sum(count_over_time({espace=\"$NS\", pod=\"$p\"}[1h]))")
    echo "Loki, pod $p : $v ligne(s)"
    mesure "D2-33 lignes du pod $p dans Loki" "$([ "$v" != illisible ] && [ "$v" -gt 0 ] 2> /dev/null && echo oui || echo non)" oui
  done < "$T/pods"
  au1=$(audit "$DEPOT_N" "$DEBUT")
  echo "audit de Zot ($DEPOT_N, fenêtre depuis $(date -u -d @"$DEBUT" +%TZ)) : $au0 → $au1"
  mesure "D2-33 audit de Zot ($DEPOT_N) en hausse" "$([ "$au1" != illisible ] && [ "$au1" -gt "$au0" ] 2> /dev/null && echo oui || echo non)" oui
  fen=$(une "fenêtre initiale (bundle-tache)" "$J_BT" 's/^fenêtre initiale : \([0-9]*\)$/\1/p')
  for c in tekton/tasks/construire-deb tekton/pipelines/sample-app-deb; do
    debut=$(une "audit initial $c" "$J_BT" "s#^audit initial $c : \([0-9]*\)\$#\1#p")
    v=$(audit "$c" "$fen")
    echo "audit de Zot ($c, fenêtre depuis $(date -u -d @"$fen" +%TZ)) : $debut → $v"
    mesure "D2-33 audit de Zot ($c) en hausse" "$([ "$v" != illisible ] && [ "$v" -gt "$debut" ] 2> /dev/null && echo oui || echo non)" oui
  done
  ra1=$(ratio); ib=$(une "disque initial (bundle-tache)" "$J_BT" 's/^disque initial : \(.*\)$/\1/p')
  echo "disque_utilise_ratio : $ib (avant bundle-tache) → $ra0 (avant le PipelineRun) → $ra1"
  mesure "D2-33 hausse du disque depuis bundle-tache sous 0,001 (extrapolation)" "$(python3 -I -c 'import sys; a, b = map(float, sys.argv[1:3]); print("oui" if b - a < 0.001 else "non (%.4f)" % (b - a))' "$ib" "$ra1" 2> /dev/null || echo illisible)" oui
  echo "## D2-34 objets laissés (gardés)"
  echo "PipelineRun $PR, uid $uid ; $(cat "$T/pvc")"
  mesure "D2-34 taches.yml et rejeu-bloc.sh inchangés (git diff)" "$(git -C "$repo" diff --quiet HEAD -- "$TACHES" "$RB" && echo inchangés || echo modifiés)" inchangés
  echo "ConfigMap de la porte : non lue, non touchée"
  if [ "$ECARTS" -gt 0 ]; then
    mkdir -p ~/.cache/supply-chain-poc/16/d2/pieces
    cp "$T"/log-* "$T"/tr-*.json "$T"/neuve.json "$T"/prov.json "$T"/apres.json ~/.cache/supply-chain-poc/16/d2/pieces/ 2> /dev/null
    echo "pièces gardées pour lecture (écarts) : ~/.cache/supply-chain-poc/16/d2/pieces ($(find ~/.cache/supply-chain-poc/16/d2/pieces -type f | wc -l) fichiers)"
  fi
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ] || exit 1
  find ~/.cache/supply-chain-poc/16/d2/travail -delete
  echo "dossier de travail effacé"
}

[ "$#" = 1 ] || { echo "usage : $0 sec|admission|signer-tache|bundle-tache|signer-pipeline|bundle-pipeline|build" >&2; exit 2; }
case $1 in sec|admission|signer-tache|bundle-tache|signer-pipeline|bundle-pipeline|build) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$RES/d12-d2-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
mkdir -p "$T"
{ set -e; trap nettoyer EXIT
  echo "# d12-d2.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${1//-/_}"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
