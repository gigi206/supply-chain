#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04, jalon D, envoi 2 : signatures de construire-deb et de sample-app-deb, bundles 16-u24, PipelineRun
# d-16-u24-deb-1 (prédictions UE-1 à UE-43 : resultats/u24-d2-predictions.md). Dérivé de d12-d2.sh, sans modifier ce fichier.
#   sec   hôte seul : valeurs, copies, ancres de la 07d, diffs fermés, répétition sans clé, témoins dans un Zot jetable local
#         (127.0.0.1:5078, effacé), PipelineRun rendu sans appel au cluster (UE-1 à UE-5). Accord : celui du 18/11.
#   Les autres étapes sont écrites après l'accord.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/16-matrice-complete/u24-d2.sh sec
#   (journal resultats/u24-d2-<étape>.log ; refuse de tourner s'il existe : le renommer en -passageN.log avant de repasser)
# shellcheck disable=SC2034   # valeurs des étapes écrites après l'accord
set -euo pipefail
export LC_ALL=C
export TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau (07d/rejeu-bloc.sh, ligne 61), comme en T2 et en P
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, REG_HOTE, S, P, KUBECONFIG, auth_zot, bundle, signe
B=$repo/poc/bricks
RES=$h/resultats
T=$HOME/.cache/supply-chain-poc/16/u24-d2/travail   # zot/ et auth/ effacés à la sortie ; le reste gardé jusqu'à la fin de build
CA=$P/ca-poc.crt
PUB=$P/taches.pub
CLE=$S/taches.key   # jamais lue ni affichée par la session : passée à tkn
CLE_CHAINS=$here/resultats/chains-cle-publique.pem
GRAF=https://${REG_HOTE%:*}:3001
NS=builds
ZJ=127.0.0.1:5078
ETIQ=16-u24
PR='d-16-u24-deb-1'
PR_07=s6-07d-deb4-1
DEPOT_N=builds/sample-app-ubuntu2404
DEPOT_T=builds/sample-app-deb
COP_T=$h/ubuntu2404/racine-debian13/taches/construire-deb.yaml
SIG_T=$h/ubuntu2404/racine-debian13/taches/construire-deb.signee.yaml
COP_P=$h/ubuntu2404/pipelines/sample-app-deb.yaml
SIG_P=$h/ubuntu2404/pipelines/sample-app-deb.signee.yaml
SRC_T=$B/07d-deb-go126/deb/construire-deb.signee.yaml
SRC_P=$B/07d-deb-go126/deb/sample-app-deb-4.signee.yaml
RJ=$B/07d-deb-go126/resultats/rejeu-bloc-go-amont-3
CG4=$B/07d-deb-go126/construction-go-4.sh
RB=$B/07d-deb-go126/rejeu-bloc.sh
TACHES=$here/politique/porte/taches.yml
VERROU=$h/ubuntu2404/packaging/verrou-deb.txt
KB=$HOME/.cache/supply-chain-poc/16/u24-d/banc   # sorties du banc (envoi 1), lues seulement
J_B=$RES/u24-r13-b-build.log
J_PF=$RES/u24-p-fermeture.log
J_PP=$RES/u24-p-publier.log
J_DSEC=$RES/u24-d-sec.log
J_BANC=$RES/u24-d-banc.log
J_ADM=$RES/u24-d2-admission.log
J_ST=$RES/u24-d2-signer-tache.log
J_BT=$RES/u24-d2-bundle-tache.log
J_SP=$RES/u24-d2-signer-pipeline.log
J_BP=$RES/u24-d2-bundle-pipeline.log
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
    f=$RES/u24-d2-$x.log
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
releve_strict() { # libellé a b : comparaison stricte relevée sans être comptée (UE-9, UE-14)
  local c; c=$(chemins stricte "$2" "$3")
  echo "relevé (non compté) $1, comparaison stricte : $([ -z "$c" ] && echo égal || echo "chemins différents : $c")"
}
bref() { N=$2 yq '.spec.tasks[] | select(.name == strenv(N)) | .taskRef.params[] | select(.name == "bundle") | .value' "$1"; }
param() { N=$2 M=$3 yq '.spec.tasks[] | select(.name == strenv(N)) | .params[] | select(.name == strenv(M)) | .value' "$1"; }
nettoyer() { # Zot jetable arrêté et effacé, authentification effacée ; appelé à la sortie, même en échec
  [ -z "$ZJPID" ] || { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; }
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-d2/travail/zot -delete
  [ ! -e "$T/auth" ] || find ~/.cache/supply-chain-poc/16/u24-d2/travail/auth -mindepth 1 -delete
}
zj_ouvrir() {
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/16/u24-d2/travail/zot -delete
  ! curl -q -s --max-time 2 "http://$ZJ/v2/" > /dev/null 2>&1 || { echo "KO   port de $ZJ déjà pris" >&2; exit 1; }
  mkdir -p "$T/zot/data" "$T/vide"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$B/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  for _ in $(seq 1 30); do curl -q -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
  echo "Zot jetable : $ZJ (TZ=$TZ, décalage de l'époque 0 : $(date -d @0 +%:z))"
}
zj_fermer() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; ZJPID=""; find ~/.cache/supply-chain-poc/16/u24-d2/travail/zot -delete; echo "Zot jetable arrêté et effacé"; }
zj_digest() { # fichier dépôt étiquette : poussée dans le Zot jetable, digest relu
  DOCKER_CONFIG=$T/vide tkn bundle push "$ZJ/$2:$3" -f "$1" > "$T/tkn.out" 2>&1 || { cat "$T/tkn.out" >&2; echo "KO   tkn bundle push $2:$3 (Zot jetable)" >&2; exit 1; }
  DOCKER_CONFIG=$T/vide crane digest --insecure "$ZJ/$2:$3"
}
zj_temoins() { # UE-2 : fichiers signés de la 07d redonnent leurs bundles ; Zot jetable ouvert
  attendu "UE-2 construire-deb 07d : bundle du fichier signé" "$(zj_digest "$SRC_T" tekton/tasks/construire-deb temoin)" "$CD07"
  attendu "UE-2 sample-app-deb 07d-4 : bundle du fichier signé" "$(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb temoin)" "$P07"
}

# --- valeurs, lues dans les fichiers, jamais recopiées ---
valeurs() {
  echo "## valeurs lues dans les fichiers"
  IMG=$(une "image de B" "$J_B" 's#^image publiée : \(sc-stockage\.poc\.test:5000/builds/builders/sbuild-ubuntu2404@sha256:[0-9a-f]\{64\}\)$#\1#p')
  FERM=$(une "fermeture de P" "$J_PF" 's#^ *publiée : \(sc-stockage\.poc\.test:5000/builds/fermetures/sample-app-ubuntu2404@sha256:[0-9a-f]\{64\}\) (162 couches.*#\1#p')
  PKGREF=$REG/entrees/sample-app/packaging-deb@$(une "packaging de P" "$J_PP" 's#^OK   UP-8 packaging : première poussée = digest prédit (arrêt fermé sinon) : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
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
  SHA_COP=$(une "sha256 de la copie de la tâche (u24-d-sec.log)" "$J_DSEC" 's#^copie : \([0-9a-f]\{64\}\)$#\1#p')
  MANIF=$(une "manifeste du banc (u24-d-banc.log)" "$J_BANC" 's#^D_ATTENDU : \(sha256:[0-9a-f]\{64\}\)$#\1#p')
  L_COUCHE=$(une "ligne couche du banc" "$J_BANC" 's#^     \(couche sha256:[0-9a-f]\{64\} ([0-9]* octets) ; configuration sha256:[0-9a-f]\{64\} ; manifeste sha256:[0-9a-f]\{64\}\)$#\1#p')
  L_DEB=$(une "ligne deb du banc" "$J_BANC" 's#^     \(deb produit : .*\)$#\1#p')
  L_SRC=$(une "ligne paquet source du banc" "$J_BANC" 's#^     \(paquet source .*\)$#\1#p')
  L_FERM=$(une "ligne fermeture du banc" "$J_BANC" 's#^     \(fermeture revérifiée contre le verrou : .*\)$#\1#p')
  IMG_D=$(une "image de B, Debian 12" "$RES/d12-b-build.log" 's#^image publiée : \(sc-stockage\.poc\.test:5000/builds/builders/sbuild-debian12@sha256:[0-9a-f]\{64\}\)$#\1#p')
  FERM_D=$(param "$h/debian12/pipelines/sample-app-deb.signee.yaml" preparer fermeture-deb)
  PKG_D=$(param "$h/debian12/pipelines/sample-app-deb.signee.yaml" preparer packaging)
  CD_D=$(une "construire-deb:16-d12" "$RES/d12-d2-bundle-tache.log" 's#^BUNDLE POUSSÉ construire-deb : .*@\(sha256:[0-9a-f]\{64\}\)$#\1#p')
  P_D=$(une "sample-app-deb:16-d12" "$RES/d12-d2-bundle-pipeline.log" 's#^BUNDLE POUSSÉ sample-app-deb : .*@\(sha256:[0-9a-f]\{64\}\)$#\1#p')
  IMG07=$(yq '.spec.steps[0].image' "$SRC_T")
  FERM07=$(param "$SRC_P" preparer fermeture-deb)
  PKG07=$(param "$SRC_P" preparer packaging)
  for v in IMG FERM PKGREF SOURCES COMMIT DEPOT_GIT BPR PU CD07 P07 SHA_T07 SHA_P07 MANIF_T SHA_COP MANIF L_COUCHE L_DEB L_SRC L_FERM IMG07 FERM07 PKG07 IMG_D FERM_D PKG_D CD_D P_D; do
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
  Debian 12   image $IMG_D ; fermeture $FERM_D ; packaging $PKG_D ; construire-deb $CD_D ; sample-app-deb $P_D
  critère     $MANIF ; $L_COUCHE
FIN
}
sources() { # UE-1
  attendu "UE-1 copie de la tâche : sha256 = u24-d-sec.log" "$(sha "$COP_T")" "$SHA_COP"
  attendu "UE-1 copie de la tâche" "$(suivi_git "$COP_T")" "suivi et égal à HEAD"
  attendu "UE-1 copie de la pipeline" "$(suivi_git "$COP_P")" "suivi et égal à HEAD"
  attendu "UE-1 verrou du packaging = verrou du banc (u24-d-sec.log)" "$(sha "$VERROU")" "$(une verrou "$J_DSEC" 's#^  verrou  *\([0-9a-f]\{64\}\)$#\1#p')"
  echo "     copie de la pipeline : $(wc -l < "$COP_P") lignes, sha256 $(sha "$COP_P")"
  attendu "UE-2 construire-deb 07d : sha256 du fichier signé" "$(sha "$SRC_T")" "$SHA_T07"
  attendu "UE-2 sample-app-deb 07d-4 : sha256 du fichier signé" "$(sha "$SRC_P")" "$SHA_P07"
}
diffs() { # UE-3
  attendu "UE-3 tâche : chemins qui diffèrent entre la 07d signée et la copie (norme de C2)" "$(chemins norme "$SRC_T" "$COP_T")" "spec.steps.0.image spec.steps.0.script"
  attendu "UE-3 tâche : image de la copie = image de B" "$(yq '.spec.steps[0].image' "$COP_T")" "$IMG"
  attendu "UE-3 pipeline : chemins qui diffèrent, par nom" "$(noms "$SRC_P" "$COP_P")" \
    ".metadata.annotations.tekton.dev/signature ; .spec.tasks[preparer].params[fermeture-deb].value ; .spec.tasks[preparer].params[packaging].value ; .spec.tasks[publier].params[image].value"
  attendu "UE-3 copies : valeurs de Debian 13 et 12 (épingle provisoire de construire à part)" "$(for v in "$IMG07" "$FERM07" "$PKG07" "$IMG_D" "$FERM_D" "$PKG_D" "$CD_D" "$P_D"; do cat "$COP_T" "$COP_P" | grep -c "${v##*:}" || true; done | paste -sd' ')" "0 0 0 0 0 0 0 0"
  attendu "UE-3 pipeline : fermeture-deb" "$(param "$COP_P" preparer fermeture-deb)" "$FERM"
  attendu "UE-3 pipeline : packaging" "$(param "$COP_P" preparer packaging)" "$PKGREF"
  attendu "UE-3 pipeline : fermeture-sources" "$(param "$COP_P" preparer fermeture-sources)" "$SOURCES"
  attendu "UE-3 pipeline : image de publier" "$(param "$COP_P" publier image)" "$REG/$DEPOT_N"
  attendu "UE-3 pipeline : épingles preparer, construire (provisoire), publier" "$(bref "$COP_P" preparer) $(bref "$COP_P" construire) $(bref "$COP_P" publier)" \
    "$REG/tekton/tasks/preparer-deb@$BPR $REG/tekton/tasks/construire-deb@$CD07 $REG/tekton/tasks/publier-image@$PU"
}
pr_rendu() { # nom bundle fichier : PipelineRun rendu par pr_json de construction-go-4.sh (extrait tel quel)
  ( PIPEGO=$2; T=$T/pr; export PIPEGO; mkdir -p "$T"; . "$T/../pr_json.sh"; pr_json "$1"; cp "$T/pr-$1.json" "$3" )
}
rendre_prs() { # UE-5 : rendu de la 07d (témoin) et rendu neuf, bundle neuf ou bouche-trou
  python3 -I - "$CG4" "$T/pr_json.sh" << 'PY'
import sys
n = open(sys.argv[1], encoding='utf-8').read()
i = n.index('\npr_json() ') + 1
j = n.index('\n}\n', i) + 3
open(sys.argv[2], 'w', encoding='utf-8').write(n[i:j])
PY
  attendu "UE-5 pr_json extrait : ni purger_pr ni kubectl" "$(grep -c -e purger_pr -e kubectl "$T/pr_json.sh" || true)" 0
  echo "     pr_json extrait : $(grep -c . "$T/pr_json.sh") lignes, sha256 $(sha "$T/pr_json.sh")"
  pr_rendu "$PR_07" "$REG/tekton/pipelines/sample-app-deb@$P07" "$T/pr-07d.json"
  pr_rendu "$PR" "$1" "$T/pr.json"
  attendu "UE-5 chemins qui diffèrent entre le rendu de la 07d et le rendu neuf" "$(python3 -I - "$T/pr-07d.json" "$T/pr.json" << 'PY'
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
  attendu "UE-5 nom et bundle du rendu" "$(jq -r '.metadata.name + " " + .spec.pipelineRef.params[0].value' "$T/pr.json")" "$PR $1"
  attendu "UE-5 Kata pour la seule tâche construire" "$(jq -c '[.spec.taskRunSpecs[] | .pipelineTaskName + "=" + (.podTemplate.runtimeClassName // "")]' "$T/pr.json")" '["construire=kata"]'
  attendu "UE-5 PVC, compte, nœud" "$(jq -r '[.spec.workspaces[0].volumeClaimTemplate.spec.resources.requests.storage, .spec.taskRunTemplate.serviceAccountName, .spec.taskRunTemplate.podTemplate.nodeSelector.zone] | join(" ")' "$T/pr.json")" "1Gi build build"
  attendu "UE-5 paramètres commit et depot" "$(jq -r '[.spec.params[] | .name + "=" + .value] | join(" ")' "$T/pr.json")" "commit=$COMMIT depot=$DEPOT_GIT"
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
  echo "## UE-4 répétition du chemin de signature, sans la clé, sur les fichiers de la 07d"
  yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$SRC_T" > "$T/t07.yaml"
  controles_tache "UE-4 construire-deb 07d" "$SRC_T" "$T/t07.yaml"
  yq 'del(.metadata.annotations."tekton.dev/signature") | del(.metadata.annotations | select(length == 0))' "$SRC_P" > "$T/p07.yaml"
  controles_pipeline "UE-4 sample-app-deb 07d-4" "$SRC_P" "$T/p07.yaml" "${CD07#sha256:}" "${BPR#sha256:}"
  zj_ouvrir; zj_temoins
  attendu "UE-4 rodage construire-deb : deux poussées, même digest" "$(zj_digest "$SRC_T" tekton/tasks/construire-deb a) $(zj_digest "$SRC_T" tekton/tasks/construire-deb b)" "$CD07 $CD07"
  attendu "UE-4 rodage sample-app-deb : deux poussées, même digest" "$(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb a) $(zj_digest "$SRC_P" tekton/pipelines/sample-app-deb b)" "$P07 $P07"
  zj_fermer
  rendre_prs "$BOUCHE"
  echo "sec : conforme ; aucune signature, aucune requête vers Zot ou le cluster"
  [ "$ECARTS" = 0 ]
}

IP_RE=$(sed 's/\./\\./g' <<< "${REG_HOTE%:*}")   # adresse du registre, points échappés pour sed

[ "$#" = 1 ] || { echo "usage : $0 sec" >&2; exit 2; }
case $1 in sec) ;; *) echo "étape inconnue : $1" >&2; exit 2 ;; esac
j=$RES/u24-d2-$1.log
[ ! -e "$j" ] || { echo "journal présent : $j ; le renommer en -passageN.log avant de repasser" >&2; exit 1; }
exec 9> "$HOME/.cache/supply-chain-poc/16/u24-p-d.verrou"   # une seule étape à la fois, P et D confondus
flock -n 9 || { echo "une étape de P ou de D tourne déjà" >&2; exit 1; }
mkdir -p "$T"
{ set -e; trap nettoyer EXIT
  echo "# u24-d2.sh $1, $(date -u +%FT%TZ), HEAD $(git -C "$repo" rev-parse --short=8 HEAD), script $(sha256sum < "$0" | cut -c1-16)"
  "etape_${1//-/_}"; fin "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | sed -u "s#$HOME#~#g" \
  | sed -u "s#$IP_RE#[adresse du registre]#g" | sed -u -E 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee "$j"
exit "${PIPESTATUS[0]}"
