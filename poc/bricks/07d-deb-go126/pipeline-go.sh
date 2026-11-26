#!/usr/bin/env bash
# Brique 07d, étape 5 de la carte : pipeline builder-sbuild, variante Go amont (builder/builder-sbuild.yaml), rendue avec les
# tâches signées à l'étape 4 (preparer-builder@b4635986, construire-builder@ee7e49ac) et celles de la 06 (prefetch-deb@4dac0609,
# publier-image@d21931f3). Écrit à sec le 26/11/2026 ; builder-go.sh (étape 4) n'est pas modifié, s4a.sh (06) non plus.
#   prealables  hôte seul, plus un Zot JETABLE (127.0.0.1:5078) : références des quatre tâches relues dans la liste revue ;
#               témoin de la 06 (pipeline signée en service, cache de s4a : bundle 5b9ca419 reproduit dans le Zot jetable,
#               signature vérifiée, contenu = gabarit de la 06 rendu ici, même rendu que s4a.sh octet pour octet) ; gabarit 07d
#               rendu sans variable restante ; écart avec le rendu de la 06 : lignes ajoutées, plus deux lignes modifiées
#               (runAfter de construire, bundle de construire-builder) ; contrôles par nom de tâche (paramètres et workspaces
#               égaux aux déclarations des tâches signées, go-sha256 identique dans preparer et construire, go-archive, liste) ;
#               place sur le PVC de 2 Gi
#   reseau      cluster, LECTURE SEULE : politiques qui sélectionnent preparer-builder (builds-sans-internet seule) et
#               construire-builder (builder-sans-sortie et builds-sans-internet) ; coschedule de Tekton (affinity assistant :
#               prefetch et preparer en parallèle sur le même PVC) ; VerificationPolicy qui couvre pipeline et tâches
#   admission   cluster, dry-run serveur (rien créé) : pipeline rendue acceptée par le webhook de Tekton
#   signer      hôte seul, ACCORD NOMMÉ (ACCORD='<réponse>') : pipeline 07d signée une seule fois par la clé des tâches (lue par
#               tkn, jamais affichée), reprise du cache si elle existe ; vérifiée par la clé publique, témoin négatif ;
#               contenu signé = gabarit rendu ; digest du bundle prédit dans le Zot jetable ; signature versionnée
#               (builder/builder-sbuild.signee.yaml) écrite seulement sans écart, jamais refaite
#   bundle      ÉCRITURE dans le vrai Zot (compte poc-ecriture), ACCORD NOMMÉ : tekton/pipelines/builder-sbuild:07d, deux
#               poussées, digest égal au digest prédit
#   pipeline    cluster et Zot, ACCORD NOMMÉ (écrit à sec le 26/11/2026, prédictions E1 à E12 commitées avant) : un PipelineRun
#               (s5-07d-builder-1, podTemplate de s4a.sh, Kata pour construire seule) ; journaux des TaskRuns ; runtime et nœud ;
#               prefetch et preparer en parallèle ; valeurs des journaux comparées aux prédictions (écarts comptés, non
#               bloquants, KO à la fin) ; digest publié ; signature de Chains ; image en service 749d746c toujours servie
#   provenance  lecture dans Zot : provenance vérifiée par cosign (clé de Chains), sujet, archive Go, amorce, InRelease et
#               bundles dans resolvedDependencies ; autre clé refusée
#   comparaison lecture dans Zot, puis hôte (cache de la 07d) : manifeste, configuration et couches tirées par digest, égales
#               aux prédictions ; chroot intérieur égal au journal de construire et à l'essai ; Go du chroot (VERSION, go)
# Prédictions : resultats/pipeline-go-predictions.md.
# Usage (racine du dépôt) : DISTRO=rke2 mise exec -- bash poc/bricks/07d-deb-go126/pipeline-go.sh <étape>   (journal : resultats/pipeline-go-<étape>.log)
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
here=$h/../08-trust-plane
. "$here/commun.sh"   # repo, REG, W, S, P, bundle, listee, auth_zot
R=$h/resultats
G=$h/builder
D06=$h/../06-deb-sbuild
B06=$D06/builder
T=$HOME/.cache/supply-chain-poc/07d/pipeline-go
T4=$HOME/.cache/supply-chain-poc/07d/builder-go   # cache de l'étape 4 (références des bundles poussés)
A06=$W/s4a-06                                      # cache de s4a (06) : lu, jamais écrit
mkdir -p "$T" "$R"

# Valeurs de s4a.sh (06), inchangées
SNAP=20261105T000000Z
INSTANTANE=http://snapshot.debian.org/archive/debian/$SNAP
INRELEASE=0584fba32e13e0ab8285fb16c27adea1ec03a73669c18702821094fd6ca86675
SDE=1789199741
INCLURE=sbuild=0.89.3+deb13u4,libsbuild-perl=0.89.3+deb13u4,mmdebstrap=1.5.7-1+deb13u1,uidmap=1:4.17.4-2,iproute2=6.15.0-1
IMAGE=$REG/builds/builders/sbuild-debian13
# Tâches : 06 (liste revue) et 07d (étape 4, builder-go-bundles.log)
PF=$REG/tekton/tasks/prefetch-deb@sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5
PU=$REG/tekton/tasks/publier-image@sha256:d21931f3807b4306a55a20488c9c6db1ef33613fa3143207f95fd7428c16b36b
CB06=$REG/tekton/tasks/construire-builder@sha256:746c2e11858d37ae9a449e22dbd085986ddcdba7c01f3b2708d9b6d70d1198ce
CB=$REG/tekton/tasks/construire-builder@sha256:ee7e49ac874057de91de7dbf22615980a09747e22f945529a59c52b979f8c6ed
PB=$REG/tekton/tasks/preparer-builder@sha256:b4635986e675e01bb82ce5f5e4cf817febac797356b12eb97ecd2496998cf347
GO_SHA=9849f4e04ee35303714e34fbc3ac8ab44ea3e448a95aa182f91e3b9b79c710ec   # go.dev (07c) ; .asc vérifié (07d)
GO_ARCHIVE=$REG/entrees/builders/go@sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399   # entree-go-publier.log
PIPE06=sha256:5b9ca419d228eb67810528205313d448b6a71e23441a0284feb31fdff0e2e39e   # s4a-taches.log, pipeline en service
CLE=$S/taches.key   # jamais lue ni affichée : passée à tkn
PUB=$P/taches.pub
ZJ=127.0.0.1:5078
PVC=2147483648   # 2Gi, volumeClaimTemplate de s4a.sh (pr_json), repris tel quel

attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
sha() { sha256sum < "$1" | cut -c1-64; }

rendre() { # gabarit destination construire-builder [preparer-builder] : rendu de s4a.sh (lignes de commentaire non rendues)
  local src=$1 dst=$2
  python3 -I - "$src" "$dst" "$T/liste-indentee.txt" "$PF" "$3" "$PU" "$INSTANTANE" "$INRELEASE" \
    "$(tr '\n' ' ' < "$T/amorce.txt" | sed 's/ $//')" "$SDE" "$INCLURE" "$IMAGE" "${4:--}" "$GO_ARCHIVE" "$GO_SHA" <<'FIN'
import sys
src, dst, liste, pf, cb, pu, inst, inr, amorce, sde, incl, img, pb, ga, gs = sys.argv[1:]
l = open(liste, encoding='utf-8').read().rstrip('\n')
r = []
for ligne in open(src, encoding='utf-8').read().split('\n'):
    if not ligne.lstrip().startswith('#'):
        for k, v in (('@LISTE@', l), ('@PREFETCH_DEB@', pf), ('@CONSTRUIRE_BUILDER@', cb), ('@PUBLIER@', pu), ('@INSTANTANE@', inst),
                     ('@INRELEASE@', inr), ('@AMORCE_PAQUETS@', '"' + amorce + '"'), ('@SDE@', sde), ('@INCLURE@', incl), ('@IMAGE@', img),
                     ('@PREPARER_BUILDER@', pb), ('@GO_ARCHIVE@', ga), ('@GO_SHA256@', gs)):
            ligne = ligne.replace(k, v)
    r.append(ligne)
open(dst, 'w', encoding='utf-8').write('\n'.join(r))
FIN
  attendu "${dst##*/} : variables @…@ restantes hors commentaires" "$(grep -n '@[A-Z_0-9]*@' "$dst" | grep -vc '^[0-9]*:#' || true)" 0
}
entrees() { # liste et paquets de l'amorce, comme s4a.sh prealables, comparés au cache de s4a
  awk '{print $4, $5, $6}' "$B06/paquets.txt" > "$T/liste.txt"
  sed 's/^/        /' "$T/liste.txt" > "$T/liste-indentee.txt"
  sed -n 's/^ *deb amorce \S* \([0-9a-f]\{64\}\)$/\1/p' "$D06/resultats/s1c-racine.log" | while read -r s; do
    awk -v s="$s" '$4 == s {print $6}' "$B06/paquets.txt"
  done > "$T/amorce.txt"
  attendu "paquets de la liste, de l'amorce" "$(grep -c . "$T/liste.txt") $(grep -c . "$T/amorce.txt")" "199 20"
  attendu "liste et amorce égales au cache de s4a" "$(cmp -s "$T/liste.txt" "$A06/liste.txt" && cmp -s "$T/amorce.txt" "$A06/amorce.txt" && echo égales)" égales
}
verifie() { tkn pipeline verify "$1" -K "$PUB" > "$T/verif.out" 2>&1 && echo acceptée || echo "refusée ($(grep -m1 '^Error' "$T/verif.out" | cut -c1-120))"; }
# Comparaison sémantique des pipelines : comme norme de builder-go.sh, plus les seules « description: "" » que tkn pipeline sign
# ajoute aux résultats de la pipeline (relevé sur la paire de la 06 le 26/11/2026 : spec.results[0] et [1], rien d'autre)
norme() {
  yq -o=json '.' "$1" | jq -S 'del(.metadata.annotations["tekton.dev/signature"]) | if (.metadata.annotations // {}) == {} then del(.metadata.annotations) else . end
    | walk(if type == "object" and has("resources") and .resources == {} then del(.resources) else . end)
    | if .spec.results then .spec.results |= map(if .description == "" then del(.description) else . end) else . end'
}
egal() { if cmp -s <(norme "$1") <(norme "$2"); then echo égal; else diff <(norme "$1") <(norme "$2") | head -n 10 | sed 's/^/     /' >&2; echo différent; fi; }
negatif() { # nom fichier-signé : copie altérée (première valeur de sde), qui doit différer et être refusée
  sed '0,/value: "'"$SDE"'"/s//value: "1"/' "$2" > "$T/alteree.yaml"
  attendu "$1 : la copie altérée diffère" "$(cmp -s "$2" "$T/alteree.yaml" && echo non || echo oui)" oui
  case $(verifie "$T/alteree.yaml") in refusée*) attendu "$1 : négatif, copie altérée (sde)" refusée refusée ;;
    *) attendu "$1 : négatif, copie altérée (sde)" acceptée refusée ;; esac
}
ZJPID=""
zj_demarrer() { # Zot jetable (méthode de builder-go.sh, autre port et autre dossier), arrêté et effacé par zj_arreter
  [ ! -e "$T/zot" ] || find ~/.cache/supply-chain-poc/07d/pipeline-go/zot -delete
  mkdir -p "$T/zot/data"
  jq --arg d "$T/zot/data" '.storage.rootDirectory = $d | .http.port = "5078" | .http.compat = ["docker2s2"]' "$repo/poc/bricks/03-deps-closure/zot-config.json" > "$T/zot/config.json"
  zot serve "$T/zot/config.json" > "$T/zot/zot.log" 2>&1 &
  ZJPID=$!
  trap 'kill $ZJPID 2> /dev/null || true' EXIT
  for _ in $(seq 1 30); do curl -fsS "http://$ZJ/v2/" > /dev/null 2>&1 && break; sleep 1; done
}
zj_arreter() { kill "$ZJPID" 2> /dev/null || true; wait "$ZJPID" 2> /dev/null || true; find ~/.cache/supply-chain-poc/07d/pipeline-go/zot -delete; }
zj_pousser() { # fichier étiquette : digest du bundle dans le Zot jetable
  tkn bundle push "$ZJ/tekton/pipelines/builder-sbuild:$2" -f "$1" > "$T/tkn.out" 2>&1 || cat "$T/tkn.out" >&2
  crane digest --insecure "$ZJ/tekton/pipelines/builder-sbuild:$2"
}
tache() { yq -o=json ".spec.tasks[] | select(.name == \"$2\")" "$1"; }
temoin06() { # la pipeline signée du cache de s4a est celle en service : bundle reproduit, signature et contenu
  attendu "06 : pipeline.ref du cache de s4a" "$(cut -d@ -f2 "$A06/pipeline.ref")" "$PIPE06"
  attendu "06 : bundle de la pipeline signée du cache, poussé dans le Zot jetable" "$(zj_pousser "$A06/builder-sbuild-signee.yaml" temoin)" "$PIPE06"
  attendu "06 : signature vérifiée par la clé publique" "$(verifie "$A06/builder-sbuild-signee.yaml")" acceptée
}

etape_prealables() {
  local d n t a b
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  for t in "$PF" "$PU" "$CB06" "$CB" "$PB"; do listee "$t" && echo "OK   dans la liste revue : ${t#"$REG"/}" || { echo "KO   absente de la liste revue : $t" >&2; exit 1; }; done
  attendu "construire-builder 07d : bundle poussé à l'étape 4" "$(cat "$T4/construire-builder.ref")" "$CB"
  attendu "preparer-builder : bundle poussé à l'étape 4" "$(cat "$T4/preparer-builder.ref")" "$PB"
  entrees
  rendre "$B06/builder-sbuild.yaml" "$T/builder-sbuild-06.yaml" "$CB06"
  attendu "06 : rendu identique, octet pour octet, au rendu de s4a.sh (cache)" "$(cmp -s "$T/builder-sbuild-06.yaml" "$A06/builder-sbuild.yaml" && echo identique)" identique
  attendu "06 : description vide ajoutée par tkn (signature, rendu)" "$(yq -o=json . "$A06/builder-sbuild-signee.yaml" | jq '[.. | objects | select(has("description") and .description == "")] | length') $(yq -o=json . "$T/builder-sbuild-06.yaml" | jq '[.. | objects | select(has("description"))] | length')" "2 0"
  attendu "06 : contenu signé = gabarit de la 06 rendu (comparaison sémantique)" "$(egal "$A06/builder-sbuild-signee.yaml" "$T/builder-sbuild-06.yaml")" égal
  negatif 06 "$A06/builder-sbuild-signee.yaml"
  zj_demarrer; temoin06; zj_arreter
  rendre "$G/builder-sbuild.yaml" "$T/builder-sbuild.yaml" "$CB" "$PB"
  attendu "07d : YAML lisible" "$(yq '.kind + " " + .metadata.name' "$T/builder-sbuild.yaml")" "Pipeline builder-sbuild"
  d=$(diff "$T/builder-sbuild-06.yaml" "$T/builder-sbuild.yaml" || true)
  echo "07d contre 06 rendus : $(grep -c '^>' <<< "$d") lignes ajoutées, $(grep -c '^<' <<< "$d") retirées, en $(grep -c '^[0-9]' <<< "$d") blocs"
  grep '^[0-9]' <<< "$d" | sed 's/^/     bloc /'
  attendu "lignes de la 06 retirées ou modifiées" "$(grep '^<' <<< "$d" | paste -sd'|')" "<     runAfter: [prefetch]|<         value: $CB06"
  attendu "lignes qui les remplacent" "$(grep -A2 '^---' <<< "$d" | grep '^>' | paste -sd'|')" ">     runAfter: [prefetch, preparer]|>         value: $CB"
  attendu "tâches de la pipeline (par nom)" "$(yq '[.spec.tasks[].name] | join(" ")' "$T/builder-sbuild.yaml")" "prefetch preparer construire publier"
  attendu "runAfter de construire" "$(tache "$T/builder-sbuild.yaml" construire | jq -r '.runAfter | join(" ")')" "prefetch preparer"
  # Séparateur « | » (corrigé après le premier passage, pipeline-go-prealables.log : « : » coupait aussi sha256:<digest>)
  for n in "prefetch|prefetch-deb|$PF|$B06/prefetch-deb.signee.yaml" "preparer|preparer-builder|$PB|$G/preparer-builder.signee.yaml" \
      "construire|construire-builder|$CB|$G/construire-builder.signee.yaml" "publier|publier-image|$PU|$here/politique/taches/publier-image.signee.yaml"; do
    IFS='|' read -r t a b f <<< "$n"
    attendu "$t : bundle, nom, genre" "$(tache "$T/builder-sbuild.yaml" "$t" | jq -r '[.taskRef.resolver, (.taskRef.params[] | .value)] | join(" ")')" "bundles $b $a task"
    attendu "$t : paramètres passés = paramètres déclarés par $a signée" "$(tache "$T/builder-sbuild.yaml" "$t" | jq -r '[.params[]?.name] | sort | join(" ")')" "$(yq -o=json '[.spec.params[]?.name] | sort | join(" ")' "$f" | tr -d '"')"
    attendu "$t : workspaces passés = workspaces déclarés par $a signée" "$(tache "$T/builder-sbuild.yaml" "$t" | jq -r '[.workspaces[]?.name] | sort | join(" ")')" "$(yq -o=json '[.spec.workspaces[]?.name] | sort | join(" ")' "$f" | tr -d '"')"
  done
  attendu "go-sha256 de preparer et de construire (chaînes)" "$(yq '[.spec.tasks[].params[]? | select(.name == "go-sha256") | (.value | tag) + "=" + .value] | join(" ")' "$T/builder-sbuild.yaml")" "!!str=$GO_SHA !!str=$GO_SHA"
  attendu "go-archive de preparer" "$(tache "$T/builder-sbuild.yaml" preparer | jq -r '.params[] | select(.name == "go-archive") | .value')" "$GO_ARCHIVE"
  attendu "workspaces de construire (sous-chemins du PVC)" "$(tache "$T/builder-sbuild.yaml" construire | jq -r '[.workspaces[] | .name + "=" + .workspace + "/" + .subPath] | join(" ")')" "entrees=sortie/miroir go=sortie/go sortie=sortie/image"
  attendu "workspace de preparer (racine du PVC)" "$(tache "$T/builder-sbuild.yaml" preparer | jq -r '[.workspaces[] | .name + "=" + .workspace + "/" + (.subPath // "")] | join(" ")')" "sortie=sortie/"
  for t in prefetch construire; do
    attendu "$t : liste rendue identique à la liste" "$(tache "$T/builder-sbuild.yaml" $t | jq -r '.params[] | select(.name == "liste") | .value' | sed '/^$/d' | cmp - "$T/liste.txt" && echo identique)" identique
  done
  # Place sur le PVC : miroir (s4a-pipeline.log) + archive Go + image.tar (06 : 739676160 octets pour des couches de 287874560 et
  # 451788800 ; 07d : couche du chroot de 696924160 octets, builder-go-essai-construire.log ; même surcoût de 12800 octets)
  a=$((133065812 + 66999944 + 287874560 + 696924160 + 739676160 - 287874560 - 451788800))
  echo "PVC : miroir + archive Go + image.tar ≈ $a octets sur $PVC ($((a * 100 / PVC)) %)"
  [ "$a" -lt "$PVC" ] && echo "OK   place sur le PVC" || { echo "KO   PVC trop petit" >&2; exit 1; }
  echo "pipeline 07d rendue : sha256 $(sha "$T/builder-sbuild.yaml"), $(wc -c < "$T/builder-sbuild.yaml") octets"
}

etape_reseau() { # lecture seule
  local np cnp t
  kubectl get netpol -n builds -o json < /dev/null > "$T/netpol.json"
  kubectl get ciliumnetworkpolicy -n builds -o json < /dev/null > "$T/cnp.json"
  for t in preparer-builder:"builds-sans-internet":"" construire-builder:"builds-sans-internet":"builder-sans-sortie"; do
    IFS=: read -r n cnp np <<< "$t"
    attendu "$n : CiliumNetworkPolicy qui le sélectionnent" "$(jq -r -L "$here" --arg n "$n" 'include "selecteurs"; [.items[] | .kind = "CiliumNetworkPolicy" | select(selectionne({"tekton.dev/task": $n})) | .metadata.name] | join(",")' "$T/cnp.json")" "$cnp"
    attendu "$n : NetworkPolicy qui le sélectionnent" "$(jq -r -L "$here" --arg n "$n" 'include "selecteurs"; [.items[] | .kind = "NetworkPolicy" | select(selectionne({"tekton.dev/task": $n})) | .metadata.name] | join(",")' "$T/netpol.json")" "$np"
  done
  attendu "Tekton : coschedule (affinity assistant par workspace)" "$(kubectl get cm -n tekton-pipelines feature-flags -o jsonpath='{.data.coschedule}' < /dev/null)" workspaces
  kubectl get verificationpolicy -n builds -o json < /dev/null > "$T/vp.json"
  for t in tekton/pipelines/builder-sbuild tekton/tasks/preparer-builder tekton/tasks/construire-builder; do
    attendu "VerificationPolicy qui couvrent $t" "$(jq -r --arg u "$REG/$t" '[.items[] | select(any(.spec.resources[]; .pattern as $p | $u | test("^" + $p + "$"))) | .metadata.name + "/" + (.spec.mode // "enforce")] | join(",")' "$T/vp.json")" "taches-plateforme/enforce"
  done
}

etape_admission() { # ajoutée le 26/11/2026 avant signature (avis du conseiller) : pipeline rendue passée au webhook de Tekton en
  # dry-run serveur, rien créé ; aucune Pipeline builder-sbuild dans builds avant ni après
  entrees
  rendre "$G/builder-sbuild.yaml" "$T/builder-sbuild.yaml" "$CB" "$PB"
  attendu "Pipeline builder-sbuild dans builds, avant" "$(kubectl get pipeline -n builds builder-sbuild -o name --ignore-not-found < /dev/null)" ""
  attendu "dry-run serveur (webhook de Tekton)" "$(kubectl create --dry-run=server -n builds -f "$T/builder-sbuild.yaml" -o name < /dev/null 2>&1)" "pipeline.tekton.dev/builder-sbuild"
  attendu "Pipeline builder-sbuild dans builds, après" "$(kubectl get pipeline -n builds builder-sbuild -o name --ignore-not-found < /dev/null)" ""
}

etape_signer() {
  local s a b
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  test -s "$CLE" || { echo "KO   clé des tâches absente" >&2; exit 1; }
  [ ! -e "$G/builder-sbuild.signee.yaml" ] || { echo "KO   signature versionnée déjà présente : builder/builder-sbuild.signee.yaml (jamais refaite)" >&2; exit 1; }
  echo "$(tkn version | head -1) ; clé publique des tâches : sha256 $(openssl pkey -pubin -in "$PUB" -outform DER | sha256sum | cut -c1-16)… (DER)"
  entrees
  rendre "$G/builder-sbuild.yaml" "$T/builder-sbuild.yaml" "$CB" "$PB"
  attendu "témoin : pipeline signée de la 06 vérifiée" "$(verifie "$A06/builder-sbuild-signee.yaml")" acceptée
  s=$T/builder-sbuild-signee.yaml
  if [ -s "$s" ]; then
    echo "builder-sbuild : signature REPRISE (non refaite) du $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  else
    tkn pipeline sign "$T/builder-sbuild.yaml" -K "$CLE" -f "$s" > "$T/sign.out" 2>&1 || { sed 's/^/  /' "$T/sign.out" >&2; echo "KO   tkn pipeline sign" >&2; exit 1; }
    echo "builder-sbuild : signée à $(date -u -r "$s" +%FT%TZ), sha256 $(sha "$s")"
  fi
  attendu "builder-sbuild : signature vérifiée par la clé publique" "$(verifie "$s")" acceptée
  attendu "builder-sbuild : contenu signé = gabarit rendu (comparaison sémantique)" "$(egal "$s" "$T/builder-sbuild.yaml")" égal
  negatif builder-sbuild "$s"
  zj_demarrer; temoin06
  a=$(zj_pousser "$s" a); b=$(zj_pousser "$s" b)
  attendu "builder-sbuild : bundle, deux poussées dans le Zot jetable, même digest" "$b" "${a:-vide}"
  zj_arreter
  echo "$a" > "$T/builder-sbuild.bundle-predit"
  echo "BUNDLE PRÉDIT : $REG/tekton/pipelines/builder-sbuild@$a"
  cp "$s" "$G/builder-sbuild.signee.yaml"
  attendu "signature versionnée écrite" "$(cmp -s "$s" "$G/builder-sbuild.signee.yaml" && echo oui)" oui
}

etape_bundle() {
  local d1 d2
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  [ -s "$G/builder-sbuild.signee.yaml" ] && [ -s "$T/builder-sbuild.bundle-predit" ] || { echo "KO   lancer d'abord signer" >&2; exit 1; }
  entrees
  rendre "$G/builder-sbuild.yaml" "$T/builder-sbuild.yaml" "$CB" "$PB"
  attendu "signature versionnée = gabarit rendu (comparaison sémantique)" "$(egal "$G/builder-sbuild.signee.yaml" "$T/builder-sbuild.yaml")" égal
  attendu "signature versionnée vérifiée" "$(verifie "$G/builder-sbuild.signee.yaml")" acceptée
  (umask 077 && mkdir -p "$T/auth/docker")
  trap 'find ~/.cache/supply-chain-poc/07d/pipeline-go/auth -mindepth 1 -delete 2> /dev/null || true' EXIT
  auth_zot "$T/auth/docker/config.json"
  d1=$(bundle "$G/builder-sbuild.signee.yaml" tekton/pipelines/builder-sbuild 07d); d2=$(bundle "$G/builder-sbuild.signee.yaml" tekton/pipelines/builder-sbuild 07d)
  attendu "deux poussées dans Zot, même digest" "$d2" "$d1"
  attendu "digest égal au digest prédit" "$d1" "$(cat "$T/builder-sbuild.bundle-predit")"
  echo "$REG/tekton/pipelines/builder-sbuild@$d1" | tee "$T/pipeline.ref"
}

# --- PipelineRun, provenance et comparaison (écrits à sec le 26/11/2026, pendant kata.sh reseau ; prédictions E1 à E12)
PR=s5-07d-builder-1
L1=999a0ae4593639e7a46e9290911151704588b9086a625d1659f0d35c397bd242   # couche racine de 749d746c (s4a-pipeline.log), inchangée (E3)
IMAGE_HOTE=${IMAGE/$REG/$REG_HOTE}
ECARTS=0
mesure() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "ÉCART $1 : $2 (attendu : $3)"; ECARTS=$((ECARTS + 1)); }; }
borne() { # libellé valeur min max (entiers)
  if [ -n "$2" ] && [ "$2" -ge "$3" ] && [ "$2" -le "$4" ]; then echo "OK   $1 : $2 (entre $3 et $4)"
  else echo "ÉCART $1 : ${2:-absent} (attendu entre $3 et $4)"; ECARTS=$((ECARTS + 1)); fi
}
pr_json() { # nom : PipelineRun de builder-sbuild 07d, même podTemplate que s4a.sh (pr_json), Kata pour la seule tâche construire
  jq -n --arg n "$1" --arg b "$(cat "$T/pipeline.ref")" '
    {zone: {nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
      securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}}} as $g
    | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"},
      spec: {pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: "builder-sbuild"}, {name: "kind", value: "pipeline"}]},
        workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}}],
        taskRunTemplate: {serviceAccountName: "build", podTemplate: $g.zone},
        taskRunSpecs: [{pipelineTaskName: "construire", podTemplate: ($g.zone + {runtimeClassName: "kata"})}]}}' > "$T/pr-$1.json"
}
fin_pr() { # nom : attend la fin (3600 s) ; « statut|raison|message » (s4a.sh)
  local st=""
  for _ in $(seq 1800); do
    st=$(kubectl get pipelinerun -n builds "$1" -o jsonpath='{.status.conditions[?(@.type=="Succeeded")].status}' < /dev/null)
    [ -n "$st" ] && [ "$st" != Unknown ] && break; sleep 2
  done
  kubectl get pipelinerun -n builds "$1" -o json < /dev/null | jq -r '.status.conditions[] | select(.type == "Succeeded") | "\(.status)|\(.reason)|\(.message | gsub("\n"; " ") | .[0:300])"'
}
val() { sed -n "$2" "$T/$PR-$1.log" | head -n 1; }   # tâche expression-sed : première valeur extraite du journal du TaskRun

etape_pipeline() {
  local r t p d a b
  : "${ACCORD:?accord nommé du propriétaire requis (ACCORD=…)}"
  echo "accord du propriétaire (verbatim) : « $ACCORD »"
  [ -s "$T/pipeline.ref" ] || { echo "KO   pipeline absente (étape bundle)" >&2; exit 1; }
  attendu "pipeline : bundle poussé = bundle prédit" "$(cut -d@ -f2 "$T/pipeline.ref")" "$(cat "$T/builder-sbuild.bundle-predit")"
  pr_json "$PR"; purger_pr "$PR"
  kubectl create -f "$T/pr-$PR.json" < /dev/null > /dev/null
  echo "## $PR créé à $(date -u +%H:%M:%S) ($(cat "$T/pipeline.ref"))"
  r=$(fin_pr "$PR")
  echo "## $PR terminé à $(date -u +%H:%M:%S) : $r"
  for t in $(kubectl get taskrun -n builds -l "tekton.dev/pipelineRun=$PR" -o jsonpath='{.items[*].metadata.name}' < /dev/null); do
    p=$(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.podName}' < /dev/null)
    kubectl logs -n builds "$p" --all-containers < /dev/null 2>&1 | grep -viE 'jeton|token' > "$T/$t.log" || true
    echo "### TaskRun $t ($(kubectl get taskrun -n builds "$t" -o jsonpath='{.status.conditions[0].reason}, {.status.startTime} → {.status.completionTime}' < /dev/null)), pod $p"
    grep -vE '^\s*$' "$T/$t.log" | tail -n 18 | sed 's/^/     /'
    case $(kubectl get pod -n builds "$p" -o jsonpath='{.metadata.labels.tekton\.dev/task}' < /dev/null) in
      construire-builder) attendu "E1 $t : runtimeClassName" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.runtimeClassName}' < /dev/null)" kata ;;
      *) attendu "E1 $t : runtimeClassName" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.runtimeClassName}' < /dev/null)" "" ;;
    esac
    attendu "E1 $t : nœud" "$(kubectl get pod -n builds "$p" -o jsonpath='{.spec.nodeName}' < /dev/null)" sc-build
  done
  attendu "E1 PipelineRun $PR" "$(cut -d'|' -f1,2 <<< "$r")" "True|Succeeded"
  # E1 : prefetch et preparer en parallèle (chacun commence avant la fin de l'autre)
  a=$(kubectl get taskrun -n builds "$PR-prefetch" -o json < /dev/null | jq -r '[.status.startTime, .status.completionTime] | join(" ")')
  b=$(kubectl get taskrun -n builds "$PR-preparer" -o json < /dev/null | jq -r '[.status.startTime, .status.completionTime] | join(" ")')
  mesure "E1 prefetch ($a) et preparer ($b) en parallèle" "$([[ ${a% *} < ${b#* } && ${b% *} < ${a#* } ]] && echo oui || echo non)" oui
  mesure "E2 archive tirée par preparer" "$(val preparer 's/^archive Go tirée par digest : \([^,]*\), \([0-9]*\) octets, sha256 \([0-9a-f]*\) .*/\1 \2 \3/p')" "go1.26.11.linux-amd64.tar.gz 66999944 $GO_SHA"
  mesure "E3 mmdebstrap racine" "$(val construire 's/.*mmdebstrap racine : rc 0 en [0-9]* s, \([0-9]*\) octets, sha256 \([0-9a-f]*\).*/\1 \2/p')" "287874560 999a0ae4593639e7a46e9290911151704588b9086a625d1659f0d35c397bd242"
  mesure "E3 chroot sans Go amont" "$(val construire 's/^chroot sans Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets.*/\2 \1/p')" "451786240 aec1c7a98b80772e032da0d54a622f6b42728069bf4cc36292c346a1e078d086"
  mesure "E4 chroot avec Go amont" "$(val construire 's/^chroot avec Go amont : sha256 \([0-9a-f]*\), \([0-9]*\) octets ; \(go version [^;]*\) ; \(.*\)$/\2 \1 \3 ; \4/p')" \
    "696913920 6e91a3c72bcf2c633231215b68d94799f104403db15e4e0e5a83ae8a711e7ff8 go version go1.26.11 linux/amd64 ; tar (GNU tar) 1.35"
  mesure "E5 couche du chroot, configuration" "$(val construire 's/.*couche du chroot sha256:\([0-9a-f]*\) (\([0-9]*\) octets).*configuration sha256:\([0-9a-f]*\).*/\1 \2 \3/p')" \
    "afb007093f154a7f40a77cd00cc51937a3d69476921f766999461ac0426edb66 696924160 ff14a1923654ab119eec0f5b7699cec024d672a1cea149ae0cf2fd2dbd8f4eac"
  d=$(kubectl get pipelinerun -n builds "$PR" -o json < /dev/null | jq -r '.status.results[] | select(.name == "IMAGE_DIGEST") | .value')
  echo "$d" > "$T/digest"
  echo "image publiée : $IMAGE@$d"
  mesure "E6 digest publié" "$d" sha256:627a3614d734941c33108f0936edc5b3ee8029f1dd04bd270b70d2339569726e
  mesure "E7 image.tar" "$(val construire 's/^image.tar : \([0-9]*\) octets.*/\1/p')" 984811520
  borne "E8 tmpfs /w, Go amont ajouté au chroot (Mo)" "$(val construire 's/^tmpfs \/w : \([0-9]*\) Mo (Go amont ajouté au chroot)/\1/p')" 1198 1208
  borne "E8 tmpfs /w, couche du chroot écrite (Mo)" "$(val construire 's/^tmpfs \/w : \([0-9]*\) Mo (couche du chroot écrite)/\1/p')" 1599 1609
  borne "E8 memory.peak (octets)" "$(val construire 's/.*memory.peak du cgroup : \([0-9]*\).*/\1/p')" 1800613889 6442450944
  echo "E8 pour mémoire, échantillonneur : $(val construire 's/^pic du tmpfs \/w : \([0-9]*\) Mo sur \([0-9]*\) relevés.*/\1 Mo sur \2 relevés/p')"
  attendu "E9 PipelineRun $PR signé par Chains" "$(signe pipelinerun "$PR")" true
  mesure "E12 image en service 749d746c toujours servie (HTTP)" "$(curl -s -o /dev/null -w '%{http_code}' -I --cacert "$P/ca-poc.crt" -H 'Accept: application/vnd.oci.image.manifest.v1+json' \
    "https://$REG_HOTE/v2/builds/builders/sbuild-debian13/manifests/sha256:749d746cc9e1a9cfa8c80feac8ff68eae96bd6752c73ae9e46b304c38ad0c590" )" 200
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_provenance() {
  local d uid t
  [ -s "$T/digest" ] || { echo "KO   lancer d'abord pipeline" >&2; exit 1; }
  d=$(cat "$T/digest"); uid=$(kubectl get pipelinerun -n builds "$PR" -o jsonpath='{.metadata.uid}' < /dev/null)
  cosign verify-attestation --key "$here/resultats/chains-cle-publique.pem" --type slsaprovenance1 --insecure-ignore-tlog=true \
    --registry-cacert "$P/ca-poc.crt" "$IMAGE_HOTE@$d" > "$T/att.json" 2> "$T/cosign.err" || { cat "$T/cosign.err" >&2; exit 1; }
  echo "OK   E10 cosign verify-attestation : $(wc -l < "$T/att.json") enveloppe(s) valide(s) sur $d"
  jq -c --arg u "$uid" '.payload | @base64d | fromjson | select(.predicate.runDetails.metadata.invocationId == $u)' "$T/att.json" > "$T/prov.json"
  attendu "E10 enveloppes du PipelineRun $PR" "$(wc -l < "$T/prov.json")" 1
  jq -r '"buildType : \(.predicate.buildDefinition.buildType)", "resolvedDependencies :",
    (.predicate.buildDefinition.resolvedDependencies[] | "  \(.name // "-") \(.uri // "-") \(.digest // {} | to_entries | map(.key + ":" + .value) | join(","))")' "$T/prov.json"
  mesure "E10 sujet" "$(jq -r '.subject | map("\(.name)@sha256:\(.digest.sha256)") | join(",")' "$T/prov.json")" "$IMAGE@$d"
  mesure "E10 buildType" "$(jq -r '.predicate.buildDefinition.buildType' "$T/prov.json")" https://tekton.dev/chains/v2/slsa-tekton
  mesure "E11 archive Go" "$(jq -r --arg u "oci://${GO_ARCHIVE%@*}" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | "sha256:" + .digest.sha256' "$T/prov.json" | sort -u)" "${GO_ARCHIVE#*@}"
  mesure "E11 amorce" "$(jq -r --arg u "oci://$REG/amont/library/debian" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | "sha256:" + .digest.sha256' "$T/prov.json" | sort -u)" \
    sha256:7378260c0a098d27ac206225db5e7d92b8c7c84ea7afccc86eeb513756bbd392
  mesure "E11 InRelease" "$(jq -r --arg u "$INSTANTANE/dists/trixie/InRelease" '.predicate.buildDefinition.resolvedDependencies[] | select(.uri == $u) | .digest.sha256' "$T/prov.json")" "$INRELEASE"
  for t in "preparer-builder|$PB" "construire-builder|$CB" "prefetch-deb|$PF" "publier-image|$PU"; do
    mesure "E11 tâche ${t%%|*} (bundle)" "$(jq -r --arg u "$REG/tekton/tasks/${t%%|*}" '.predicate.buildDefinition.resolvedDependencies[]
      | select(.name == "pipelineTask" and .uri == $u) | "sha256:" + .digest.sha256' "$T/prov.json")" "${t#*@}"
  done
  openssl ecparam -genkey -name prime256v1 2> /dev/null | openssl ec -pubout -out "$T/autre.pub" 2> /dev/null
  refus "E10 provenance vérifiée avec une autre clé" "no matching attestations|invalid signature|signature" \
    cosign verify-attestation --key "$T/autre.pub" --type slsaprovenance1 --insecure-ignore-tlog=true --registry-cacert "$P/ca-poc.crt" "$IMAGE_HOTE@$d"
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

etape_comparaison() {
  local d c l1 l2
  [ -s "$T/digest" ] || { echo "KO   lancer d'abord pipeline" >&2; exit 1; }
  d=$(cat "$T/digest"); c=$T/comparaison
  [ ! -e "$c" ] || find ~/.cache/supply-chain-poc/07d/pipeline-go/comparaison -delete
  mkdir -p "$c/couche2"
  SSL_CERT_FILE=$P/ca-poc.crt crane manifest "$IMAGE_HOTE@$d" > "$c/manifeste.json"
  attendu "digest du manifeste relu" "sha256:$(sha "$c/manifeste.json")" "$d"
  SSL_CERT_FILE=$P/ca-poc.crt crane config "$IMAGE_HOTE@$d" > "$c/config.json"
  mesure "E5 configuration (digest)" "sha256:$(sha "$c/config.json")" sha256:ff14a1923654ab119eec0f5b7699cec024d672a1cea149ae0cf2fd2dbd8f4eac
  mesure "configuration (contenu)" "$(jq -c '{architecture, os, env: .config.Env}' "$c/config.json")" '{"architecture":"amd64","os":"linux","env":["PATH=/usr/sbin:/usr/bin:/sbin:/bin","HOME=/w/home"]}'
  mesure "diff_ids égaux aux digests des couches" "$(jq -c '.rootfs.diff_ids' "$c/config.json")" "$(jq -c '[.layers[].digest]' "$c/manifeste.json")"
  l1=$(jq -r '.layers[0].digest' "$c/manifeste.json"); l2=$(jq -r '.layers[1].digest' "$c/manifeste.json")
  mesure "couches du manifeste" "$l1 $l2" "sha256:$L1 sha256:afb007093f154a7f40a77cd00cc51937a3d69476921f766999461ac0426edb66"
  SSL_CERT_FILE=$P/ca-poc.crt crane blob "$IMAGE_HOTE@$l2" > "$c/couche2.tar"
  attendu "couche du chroot : sha256 de l'archive" "sha256:$(sha "$c/couche2.tar")" "$l2"
  tar -xf "$c/couche2.tar" -C "$c/couche2" opt/sbuild/trixie-amd64.tar
  mesure "E4 chroot intérieur (journal de construire, essai)" "$(sha "$c/couche2/opt/sbuild/trixie-amd64.tar")" 6e91a3c72bcf2c633231215b68d94799f104403db15e4e0e5a83ae8a711e7ff8
  mesure "E4 Go du chroot (VERSION)" "$(tar -xOf "$c/couche2/opt/sbuild/trixie-amd64.tar" ./usr/local/go/VERSION | head -n 1)" go1.26.11
  mesure "E4 Go du chroot : propriétaires des entrées de usr/local/go" "$(tar --numeric-owner -tvf "$c/couche2/opt/sbuild/trixie-amd64.tar" ./usr/local/go | awk '{print $2}' | sort -u | paste -sd' ')" "0/0"
  find ~/.cache/supply-chain-poc/07d/pipeline-go/comparaison -name '*.tar' -delete   # 1,4 Go : archives relues, non gardées
  echo "écarts : $ECARTS"
  [ "$ECARTS" = 0 ]
}

for e in "$@"; do
  j=$R/pipeline-go-$e.log; k=2
  while [ -e "$j" ]; do j=$R/pipeline-go-$e-$k.log; k=$((k + 1)); done
  case $e in
    prealables|reseau|admission|signer|bundle|pipeline|provenance|comparaison) { echo "# pipeline-go.sh $e, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD), journal ${j##*/}"; "etape_$e"; } 2>&1 \
      | sed -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée : motif jeton|token]/' | tee "$j"
      rc=${PIPESTATUS[0]}; sed -i "s#$HOME#~#g" "$j"; [ "$rc" = 0 ] || exit 1 ;;
    *) echo "étape inconnue : $e" >&2; exit 2 ;;
  esac
done
