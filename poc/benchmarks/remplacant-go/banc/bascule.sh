#!/usr/bin/env bash
# Bascule de Hermeto vers closure : préparation à sec (cadrage-bascule.md, BA-1 à BA-10). Aucune vraie clé, aucun cluster, aucun vrai Zot ;
# la branche principale est lue par git et clonée dans un dossier temporaire, jamais modifiée.
#   rendre       écrit bascule/ : cinq pipelines non signées et principale.patch
#   publier      BA-1 à BA-3    pipelines  BA-4    correctif  BA-5, BA-6    bloc  BA-11, BA-12    porte  BA-7    lecteurs  BA-8, BA-9    declencheur  BA-10
# Usage (racine du worktree) : mise exec -- bash poc/benchmarks/remplacant-go/banc/bascule.sh <étape>…
# shellcheck disable=SC2016,SC2329,SC2015  # motifs littéraux ; étapes appelées par leur nom ; « A && B || C » voulu
set -uo pipefail
export LC_ALL=C KUBECONFIG=/dev/null TZ=Europe/Paris   # tkn bundle push : digest dépendant du fuseau
unset SOURCE_DATE_EPOCH
ici=$(cd "$(dirname "$0")/.." && pwd); D=$(git -C "$ici" rev-parse --show-toplevel); cd "$D" || exit 1
C=$HOME/.cache/supply-chain-argo-l3; P=$HOME/.cache/supply-chain-poc; S=$ici/bascule; PRINCIPALE=${PRINCIPALE:-claude/focused-fermi-ul5y20}
REG=sc-stockage.poc.test:5000; PUB=$P/08/pki/taches.pub; BR=poc/bricks; PORT=5083; ZJ=localhost:$PORT
H=50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21; F=7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
T1=6a97118d4241c997e8246c649fbf43422b185d3ee168067b16e0679a225e71ff; T2=0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0
IMAGE=6f9359b159527b146504c7c85b33801ec0532607f332eb0979e1a1ce426eb265; OUTILS=c7bebae2bd33e57792988b8ba215536dd9360a9871ec0bdf807ee94d4c1f4ca0
SG1=$ici/pod/prefetch-gomod.closure-da50a7cc.signee.yaml; SG2=$ici/pod/publier-fermeture.closure.signee.yaml
OCI_CLOSURE=$C/remplacant-go/pod-da50a7cc/layout; OCI_OUTILS=$C/tache/pod2/image-etape/l; F_CLOSURE=$C/remplacant-go/pod-publier/f/saine
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
LISTE=$BR/08-trust-plane/politique/porte/taches.yml
# nom | pipeline en service (principale) | nom du bundle | tâche sous Kata
PIPES="deb|07d-deb-go126/deb/sample-app-deb-4.signee.yaml|sample-app-deb|construire
rpm|05-rpm-mock/construction/sample-app-rpm.m1b.signee.yaml|sample-app-rpm|construire
debian12|16-matrice-complete/debian12/pipelines/sample-app-deb.signee.yaml|sample-app-deb|construire
ubuntu2404|16-matrice-complete/ubuntu2404/pipelines/sample-app-deb.signee.yaml|sample-app-deb|construire"
N=0; KO=0; ZPID=""; ZE=""; e=""
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
principale() { git show "$PRINCIPALE:$1"; }
corr() { /usr/bin/python3 -I -B "$ici/banc/bascule.py" "$@"; }
sha() { sha256sum < "$1" | cut -c1-64; }
zot_arret() { [ -z "$ZPID" ] || { kill "$ZPID" 2> /dev/null; wait "$ZPID" 2> /dev/null; }; ZPID=""; }
zot_jetable() { # un registre vide par étape : Zot en clair sur la boucle locale, compatible Docker v2 comme celui du service
  [ "$ZE" != "$e" ] || return 0; zot_arret; ZE=$e; mkdir -p "$W/zot-$e"
  jq -n --arg d "$W/zot-$e" --arg p "$PORT" '{storage: {rootDirectory: $d, gc: false}, http: {address: "127.0.0.1", port: $p, compat: ["docker2s2"]}, log: {level: "error"}}' > "$W/zot-$e.json"
  [ "$(ss -ltn | grep -c ":$PORT ")" = 0 ] || { echo "port $PORT occupé"; exit 1; }
  zot serve "$W/zot-$e.json" > "$W/zot-$e.log" 2>&1 & ZPID=$!
  for _ in {1..60}; do curl -sf "http://$ZJ/v2/" > /dev/null && return; sleep 0.2; done; echo "Zot jetable muet"; exit 1; }
cles() { local x; [ ! -s "$W/a.key" ] || return 0; for x in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$x.key" 2> /dev/null; openssl pkey -in "$W/$x.key" -pubout -out "$W/$x.pub"; done; }
extraire() { sed -n "/^$2()/,/${3:-^\}}/p" "$1"; }   # fichier fonction [motif de la dernière ligne] : texte exact
cloner() { # dossier : clone local de la principale, tête détachée
  git clone -q --shared --no-checkout "$(git rev-parse --path-format=absolute --git-common-dir)" "$1" && git -C "$1" checkout -q --detach "$(git rev-parse "$PRINCIPALE")"
  git -C "$1" config user.name banc; git -C "$1" config user.email banc@example.invalid; git -C "$1" config commit.gpgsign false; }

etape_rendre() {
  local n f x; mkdir -p "$S"
  while IFS='|' read -r n f x x; do principale "$BR/$f" > "$W/s.yaml"; corr pipeline "$W/s.yaml" "$S/sample-app-$n.yaml" "sample-app-sources@sha256:$H=>sample-app-sources@sha256:$F" || exit 1; done <<< "$PIPES"
  corr pipeline "$ici/pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml" "$S/prefetch-sources-sample-app.yaml" "value: $REG/builds/fermetures/essai=>value: $REG/builds/fermetures/sample-app-sources" || exit 1
  cloner "$W/p"; mkdir -p "$W/p/$BR/06-deb-sbuild/fermetures/closure"
  cp "$SG1" "$W/p/$BR/06-deb-sbuild/fermetures/closure/prefetch-gomod.signee.yaml"; cp "$SG2" "$W/p/$BR/06-deb-sbuild/fermetures/closure/publier-fermeture.signee.yaml"
  corr corriger "$W/p" || exit 1; git -C "$W/p" add -A; git -C "$W/p" diff --cached --no-color > "$S/principale.patch"
  echo "principale : $(git rev-parse --short=8 "$PRINCIPALE")"; git -C "$W/p" diff --cached --stat | sed 's/^/     /'; (cd "$S" && sha256sum -- * | cut -c1-16,65-)
}

etape_publier() {
  local x d d2 s t f bb; zot_jetable; principale $BR/08-trust-plane/commun.sh > "$W/commun.sh"
  for x in "Europe/Paris" UTC; do for t in "prefetch-gomod|$SG1|$T1" "publier-fermeture|$SG2|$T2"; do IFS='|' read -r s f d <<< "$t"
      d2=$( export TZ=$x T=$W/t P=$P/08/pki REG_HOTE=$ZJ; mkdir -p "$T/auth/docker"; echo '{}' > "$T/auth/docker/config.json"; . <(extraire "$W/commun.sh" bundle); bundle "$f" "tekton/tasks/$s" "essai-${x%%/*}" )
      if [ "$x" = UTC ]; then attendu "BA-1 $s, TZ=$x (témoin)" "$([[ $d2 == sha256:* ]] && [ "$d2" != "sha256:$d" ] && echo "autre digest" || echo "$d2")" "autre digest"
      else attendu "BA-1 $s, fichier signé, TZ=$x" "$d2" "sha256:$d"; fi; done; done
  attendu "BA-1 tâches signées, clé de la plateforme" "$(for f in "$SG1" "$SG2"; do tkn task verify "$f" -K "$PUB" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée; done | paste -sd' ')" "acceptée acceptée"
  oras cp --no-tty --from-oci-layout "$OCI_CLOSURE@sha256:$IMAGE" "$ZJ/plateforme/outils-prefetch-closure@sha256:$IMAGE" > /dev/null 2>&1
  attendu "BA-2 image de closure relue" "$(crane digest "$ZJ/plateforme/outils-prefetch-closure@sha256:$IMAGE" 2> /dev/null)" "sha256:$IMAGE"
  # BA-3 : script de la tâche signée ; seuls changent les chemins du pod, l'adresse du registre et le transport (http local)
  bb=$W/bb; mkdir -p "$bb" "$W/pf" "$W/layout"; install -m 0755 "$P/outils/busybox/bin/busybox" "$bb/busybox"; for x in $("$bb/busybox" --list); do [ "$x" = busybox ] || ln -s busybox "$bb/$x"; done
  ln -s "$(mise which oras)" "$bb/oras"; cp -r "$F_CLOSURE" "$W/pf/fermeture"; yq '.spec.steps[0].script' "$SG2" > "$W/pf-origine.sh"
  sed -e "s#\$(workspaces.sortie.path)#$W/pf#" -e "s#$REG/builds#$ZJ/builds#" -e "s#/layout/f#$W/layout/f#g" -e 's# --to-ca-file /etc/ca-poc/ca.crt --to-registry-config /etc/zot/config.json# --to-plain-http#' \
    -e 's# --ca-file /etc/ca-poc/ca.crt# --plain-http#' -e "s#\$(results.\([A-Z_]*\).path)#$W/r-\1#" "$W/pf-origine.sh" > "$W/pf.sh"
  attendu "BA-3 lignes du script changées pour le banc" "$(diff "$W/pf-origine.sh" "$W/pf.sh" | grep -c '^>')" 7
  for x in sample-app-sources essai; do rm -rf -- "${W:?}/layout/f"; DEPOT=$ZJ/builds/fermetures/$x PATH=$bb "$bb/busybox" sh "$W/pf.sh" > "$W/pf-$x.txt" 2>&1; attendu "BA-3 publier-fermeture v3, dépôt $x" "$(cat "$W/r-IMAGE_URL" 2> /dev/null)@$(cat "$W/r-IMAGE_DIGEST" 2> /dev/null)" "$ZJ/builds/fermetures/$x@sha256:$F"; done
  sed 's/^/     /' "$W/pf-sample-app-sources.txt" | cut -c1-200
}

ecart_pipeline() { # source rendue : valeurs qui diffèrent, par nom
  /usr/bin/python3 -I - "$1" "$2" <<'P'
import sys, yaml
a, b = (yaml.safe_load(open(f, encoding="utf-8")) for f in sys.argv[1:])
def plat(x, p=""):
    if isinstance(x, dict): return {k: v for c, y in x.items() for k, v in plat(y, f"{p}.{c}").items()}
    if isinstance(x, list): return {k: v for i, y in enumerate(x) for k, v in plat(y, f"{p}[{y['name'] if isinstance(y, dict) and 'name' in y else i}]").items()}
    return {p: x}
a, b = plat(a), plat(b); print(" ; ".join(f"{k.replace('.spec.tasks', '').replace('.value', '').replace('.metadata.annotations.', '')}={str(b.get(k, 'absente')).split('/', 1)[-1].replace('sha256:', '')[:60]}" for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)))
P
}
signer() { tkn pipeline sign "$S/$1.yaml" -K "$W/a.key" -f "$W/$1.signee.yaml" < /dev/null > "$W/sign.out" 2>&1; }
verif() { tkn pipeline verify "$1" -K "$2" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée; }
etape_pipelines() {
  local n f b k x r q; zot_jetable; cles
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  principale $BR/08-trust-plane/politique/admission.yaml > "$W/admission.yaml"; principale $BR/08c-durcissement/politiques/kyverno/durcissement.yaml > "$W/durcissement.yaml"
  while IFS='|' read -r n f b k; do echo "== $n"
    if [ "$n" = fermeture ]; then cp "$f" "$W/s.yaml"; q=prefetch-sources-sample-app; else principale "$BR/$f" > "$W/s.yaml"; q=sample-app-$n; fi
    attendu "BA-4 $n : pipeline source, clé de la plateforme" "$(verif "$W/s.yaml" "$PUB")" acceptée
    if [ "$n" = fermeture ]; then x="tekton.dev/signature=absente ; [prefetch].taskRef.params[bundle]=tekton/tasks/prefetch-gomod@${T1:0:32} ; [publier].taskRef.params[bundle]=tekton/tasks/publier-fermeture@${T2:0:29}"
    else x="tekton.dev/signature=absente ; [preparer].params[fermeture-sources]=builds/fermetures/sample-app-sources@${F:0:23}"; fi
    attendu "BA-4 $n : écarts avec la version en service" "$(ecart_pipeline "$W/s.yaml" "$S/$q.yaml")" "$x"
    signer "$q"; attendu "BA-4 $n : signature jetable (sa clé, autre clé, plateforme)" "$(for x in "$W/a.pub" "$W/b.pub" "$PUB"; do verif "$W/$q.signee.yaml" "$x"; done | paste -sd' ')" "acceptée refusée refusée"
    sed "s#${F:0:12}#${H:0:12}#; s#sample-app-sources\$#sample-app-autres#" "$W/$q.signee.yaml" > "$W/alteree.yaml"
    attendu "BA-4 $n : copie altérée" "$(cmp -s "$W/alteree.yaml" "$W/$q.signee.yaml" && echo identique || verif "$W/alteree.yaml" "$W/a.pub")" refusée
    for x in 1 2; do tkn bundle push "$ZJ/tekton/pipelines/$q:$x" -f "$W/$q.signee.yaml" < /dev/null > /dev/null 2>&1; done
    r=$(crane digest "$ZJ/tekton/pipelines/$q:1"); attendu "BA-4 $n : deux poussées" "$([[ $r == sha256:* ]] && [ "$r" = "$(crane digest "$ZJ/tekton/pipelines/$q:2")" ] && echo "même digest" || echo "digests différents")" "même digest"
    for x in "digest|@sha256:$(printf '0%.0s' {1..64})" "étiquette|:bascule"; do
      jq -n --arg n "bascule-$n" --arg p "$b" --arg b "$REG/tekton/pipelines/$b${x#*|}" --arg k "$k" --arg c "$COMMIT" --arg u "$DEPOT_GIT" '{nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
          securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}} as $z
        | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: $n, namespace: "builds"}, spec: ({
          pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: $p}, {name: "kind", value: "pipeline"}]}, params: [{name: "commit", value: $c}, {name: "depot", value: $u}],
          workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}}],
          taskRunTemplate: {serviceAccountName: "build", podTemplate: $z}} + (if $k == "" then {} else {taskRunSpecs: [{pipelineTaskName: $k, podTemplate: ($z + {runtimeClassName: "kata"})}]} end))}' > "$W/pr.json"
      kyverno apply "$W/admission.yaml" "$W/durcissement.yaml" --resource "$W/pr.json" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/ky.txt" 2>&1
      r=$(grep -E '^pass: ' "$W/ky.txt" | sed 's/.*fail: \([0-9]*\).*error: \([0-9]*\).*/\1 \2/'); attendu "BA-4 $n : PipelineRun par ${x%%|*}, Kyverno" "$(case $r in "0 0") echo admis ;; [1-9]*" 0") echo refusé ;; *) echo "illisible : $r" ;; esac)" "$([ "${x%%|*}" = digest ] && echo admis || echo refusé)"; done
  done <<< "fermeture|$P/08/travail/s4b-06/prefetch-sources-sample-app-signee.yaml|prefetch-sources-sample-app|
$PIPES"
}

banc_bloc() { # clone fonctions… : rejeu-bloc.sh du clone, sans son répartiteur, registre et dossiers jetables ; code de sortie rendu
  local c=$1 b=$1/$BR/07d-deb-go126; shift
  # La graine sbuild-debian13 n'est plus sur l'hôte (constat du cadrage) : graine_disposition rend les valeurs attendues, le reste est exécuté
  { sed -n '1,/^E="entree /p' "$b/rejeu-bloc.sh" | sed -e '$d' -e 's#^\. "\$here/commun.sh".*#. "$BANC_COMMUN"#'
    echo 'graine_disposition() { echo "2 $RACINE_GRAINE bouchon bouchon"; }'
    echo 'mkdir -p "$RB"; [ "$1" = etape_entree ] || mkdir -p "$TD"; for e in "$@"; do "$e"; done'; } > "$b/banc-bloc.sh"
  cat > "$W/commun-banc.sh" <<FIN
repo=$c; REG=$REG; REG_HOTE=$ZJ; W=$W/travail; S=$W/s; P=$W/pki; O=$W; mkdir -p "\$W" "\$S" "\$P"; cp "$P/08/pki/ca-poc.crt" "$PUB" "\$P/"; echo jetable > "\$S/taches.key"
sur() { echo 99999999999; }; auth_zot() { echo '{}' > "\$1"; }; chrono() { :; }
tkn() { if [ "\$2" = verify ]; then case \$3 in *closure/prefetch-sources*|*closure.signee*) command tkn "\$1" verify "\$3" -K "$W/a.pub"; return ;; esac; fi; command tkn "\$@"; }
$(extraire "$c/$BR/08-trust-plane/commun.sh" bundle)
$(extraire "$c/$BR/08-trust-plane/commun.sh" listee)
FIN
  (cd "$c" && TAG=${TAGB:-banc-$(date +%s%N)} ACCORD='banc à sec' CLOSURE_OCI=$OCI_CLOSURE BANC_COMMUN=$W/commun-banc.sh bash "$b/banc-bloc.sh" "$@") 2>&1; }
constats() { local f; for f in $2; do shellcheck -f gcc "$1/$f"; done | wc -l; }   # clone fichiers
poser_signees() { # clone : trois pipelines signées par la clé jetable, commitées dans le clone
  local c=$1 x
  for x in prefetch-sources-sample-app sample-app-deb sample-app-rpm; do signer "$x"; done
  cp "$W/prefetch-sources-sample-app.signee.yaml" "$c/$BR/06-deb-sbuild/fermetures/closure/"; cp "$W/sample-app-deb.signee.yaml" "$c/$BR/07d-deb-go126/deb/sample-app-deb-4.closure.signee.yaml"; cp "$W/sample-app-rpm.signee.yaml" "$c/$BR/05-rpm-mock/construction/sample-app-rpm.closure.signee.yaml"
  git -C "$c" add -A; git -C "$c" commit -qm banc
}
valeurs_jetables() { # v : digests et sha256 des trois pipelines jetables, relevés dans le Zot jetable
  local x r q
  v=(); for x in "SOURCES|prefetch-sources-sample-app" "DEB|sample-app-deb" "RPM|sample-app-rpm"; do IFS='|' read -r r q <<< "$x"
    tkn bundle push "$ZJ/predit/$q:x" -f "$W/$q.signee.yaml" < /dev/null > /dev/null 2>&1; v+=("$r=$(crane digest "$ZJ/predit/$q:x" | cut -d: -f2)" "${r}_SHA=$(sha "$W/$q.signee.yaml")"); done
}
etape_correctif() {
  local c=$W/c f r x v q l n; zot_jetable; cles; cloner "$c"
  l=$(sed -n 's#^+++ b/\(.*\.sh\)$#\1#p' "$S/principale.patch"); n=$(constats "$c" "$l")
  attendu "BA-5 correctif sur la tête $(git rev-parse --short=8 "$PRINCIPALE")" "$(git -C "$c" apply --index "$S/principale.patch" 2>&1 && echo "s'applique")" "s'applique"
  attendu "BA-5 fichiers ajoutés, modifiés" "$(git -C "$c" diff --cached --name-status | cut -f1 | sort | uniq -c | awk '{print $2 $1}' | paste -sd' ')" "A2 M6"
  attendu "BA-5 bash -n, scripts en erreur" "$(for f in $l; do bash -n "$c/$f" 2> /dev/null || echo "$f"; done | wc -l)" 0
  attendu "BA-5 shellcheck, constats ajoutés (avant : $n)" "$(($(constats "$c" "$l") - n))" 0
  attendu "BA-5 emplacements A_REMPLIR" "$(git -C "$c" diff --cached -U0 | grep -o 'A_REMPLIR_[A-Z_]*' | sort | uniq -c | awk '{print $2 ":" $1}' | paste -sd' ')" "A_REMPLIR_DEB:3 A_REMPLIR_DEB_SHA:1 A_REMPLIR_RPM:3 A_REMPLIR_RPM_SHA:1 A_REMPLIR_SOURCES:2 A_REMPLIR_SOURCES_SHA:1"
  attendu "BA-5 ancienne fermeture encore citée dans les scripts corrigés" "$(for f in $l; do cat "$c/$f"; done | grep -c "$H")" 0
  poser_signees "$c"
  banc_bloc "$c" etape_entree > "$W/entree-1.txt"; attendu "BA-5 entree sans remplir : arrêt, motif" "$(tail -1 "$W/entree-1.txt" | grep -oE '^KO .*sha256\)|A_REMPLIR_[A-Z_]*' | paste -sd' ')" "KO   prefetch-sources-sample-app.signee.yaml (sha256) A_REMPLIR_SOURCES_SHA"
  valeurs_jetables
  attendu "BA-6 emplacements remplis (valeurs jetables)" "$(corr remplir "$c" "${v[@]}" 2>&1)" "SOURCES:2 SOURCES_SHA:1 DEB:3 DEB_SHA:1 RPM:3 RPM_SHA:1"
  git -C "$c" commit -qam rempli
  banc_bloc "$c" etape_entree > "$W/entree-2.txt"; attendu "BA-6 entree après remplissage" "$(grep -c '^KO' "$W/entree-2.txt") $(grep -o 'fichiers signés contrôlés : .*' "$W/entree-2.txt") ; $(grep -o "références citées avant d'être produites : .*" "$W/entree-2.txt")" "0 fichiers signés contrôlés : 11 ; références citées avant d'être produites : 0"
  cp "$c/$BR/07d-deb-go126/rejeu-bloc.sh" "$W/garde.sh"; sed -i 's#for g in "|$DEPOT_CLOSURE@${CLOSURE_IMAGE:0:15}" #for g in #' "$c/$BR/07d-deb-go126/rejeu-bloc.sh"
  attendu "BA-6 témoin, image de closure jamais produite : lignes d'alerte" "$(banc_bloc "$c" ordre_references | grep -cE "F_TACHES_CLOSURE : .*outils-prefetch-closure|^KO .*: 1 \(attendu : 0\)")" 2; cp "$W/garde.sh" "$c/$BR/07d-deb-go126/rejeu-bloc.sh"
  attendu "BA-6 témoin, tâches poussées avant leur image : arrêt, motif" "$(crane catalog "$ZJ" | grep -c outils-prefetch-closure) $(banc_bloc "$c" etape_closure_taches | tail -1 | grep -oE '^KO .*Zot : plateforme/outils-prefetch-closure|: absent' | paste -sd' ')" "0 KO   référence du contenu signé présente dans Zot : plateforme/outils-prefetch-closure : absent"
  oras cp --no-tty --from-oci-layout "$OCI_OUTILS@sha256:$OUTILS" "$ZJ/plateforme/outils-horodatage@sha256:$OUTILS" > /dev/null 2>&1   # J5 : présente avant ce bloc
  banc_bloc "$c" etape_closure_image etape_closure_taches etape_closure_pipeline > "$W/publie.txt"; r=$?; attendu "BA-6 trois étapes neuves : code, KO, poussées" "$r $(grep -c '^KO' "$W/publie.txt") $(grep -c '^OK   poussée' "$W/publie.txt")" "0 0 3"
  attendu "BA-6 relu au Zot jetable" "$(for x in tasks/prefetch-gomod tasks/publier-fermeture pipelines/prefetch-sources-sample-app; do crane digest "$ZJ/tekton/$x:bascule" | cut -d: -f2; done | paste -sd' ')" "$T1 $T2 ${v[0]#*=}"
  attendu "BA-6 référence lue par s4b.sh sources" "$(cat "$W/travail/s4b-06/prefetch-sources-sample-app.ref")" "$REG/tekton/pipelines/prefetch-sources-sample-app@sha256:${v[0]#*=}"
  attendu "BA-6 tâches republiées une seconde fois : poussées identiques" "$(banc_bloc "$c" etape_closure_taches | grep -c '^OK   poussée')" 2
  f=$c/$BR/05-rpm-mock; attendu "BA-6 rpm : fichier, digest relu par pipeline_ref, m5b-rejeu" "$( h05=$f; . <(extraire "$f/m5b-republier.sh" pipeline_ref); eval "$(grep '^PIPE_CONSTRUCTION=' "$f/m5b-republier.sh")"
    read -r x q n r l <<< "$PIPE_CONSTRUCTION"; [ "$(sha "$f/$x")" = "$n" ] && echo -n "sha256 égal ; "; [ "sha256:${v[4]#*=}" = "$r" ] && [ "$(pipeline_ref "$l" "$q")" = "$r" ] && grep -q "^PIPE_CONSTRUCTION=$q@$r " "$f/m5b-rejeu.sh" && echo "digests égaux")" "sha256 égal ; digests égaux"
  attendu "BA-6 rejeu.sh : étapes de B3 dans l'ordre ; appels restants de taches_sources" "$(sed -n 's/^  etape "\([^"]*\)".*# B3$/\1/p' "$c/$BR/08-trust-plane/rejeu.sh" | paste -sd'|') $(grep -c 'taches_sources' "$c/$BR/08-trust-plane/rejeu.sh")" "07d (closure_image)|07d (closure_taches)|07d (closure_pipeline)|06 (S4b, sources) 0"
}

etape_bloc() {
  local a=$W/avant c=$W/apres v f x o; zot_jetable; cles; cloner "$a"; cloner "$c"; git -C "$c" apply --index "$S/principale.patch"; poser_signees "$c"; valeurs_jetables; corr remplir "$c" "${v[@]}" > /dev/null; git -C "$c" commit -qam rempli
  f=$(grep -oE '^(charger|variante)_[a-z0-9_]+' "$c/$BR/07d-deb-go126/rejeu-bloc.sh" | paste -sd' ')
  attendu "BA-11 fonctions de chargement et variantes jouées" "$(wc -w <<< "$f")" 13
  for x in avant apres; do TAGB=rendu; o=$W/$x/$BR/07d-deb-go126/resultats   # journal de lien_cle : produit par le rejeu avant variante_signes ; ici, celui du 01/12
    mkdir -p "$o/rejeu-bloc-rendu"; cp "$o/rejeu-bloc-go-amont-3/openbao-lien-go-cle_lien.log" "$o/rejeu-bloc-rendu/"
    # shellcheck disable=SC2086  # liste de noms de fonctions
    banc_bloc "$W/$x" $f > "$W/bloc-$x.txt"; o=$?; attendu "BA-11 $x : code, KO, syntaxes" "$o $(grep -c '^KO' "$W/bloc-$x.txt") $(grep -c ' : syntaxe$' "$W/bloc-$x.txt")" "0 0 8"   # sept variantes, dont variante_signes qui écrit deux fichiers
    grep -E '^KO|rror' "$W/bloc-$x.txt" | head -3 | cut -c1-300; mv "$W/travail/rejeu-bloc-rendu" "$W/rendu-$x"; done; unset TAGB
  find "$W/rendu-avant" "$W/rendu-apres" -type f -exec sed -i -e "s#$a#CLONE#g" -e "s#$c#CLONE#g" {} +
  attendu "BA-11 fichiers rendus, mêmes noms" "$(diff <(cd "$W/rendu-avant" && find . -type f | sort) <(cd "$W/rendu-apres" && find . -type f | sort) > /dev/null && echo égaux)" égaux
  diff -r "$W/rendu-avant" "$W/rendu-apres" | grep '^[<>]' > "$W/rendu.diff"; sed 's/^/     /' "$W/rendu.diff" | cut -c1-200
  attendu "BA-11 lignes rendues qui changent : pipeline du deb seule" "$(grep -c '^>' "$W/rendu.diff") $(grep '^>' "$W/rendu.diff" | grep -c "sample-app-deb@sha256:${v[2]#*=}")" "2 2"
  # BA-12 : m5b-rejeu.sh entree, réellement joué dans le clone ; commun.sh y garde son texte, travail et clé jetables
  # banc-digest-o et -b ont disparu de l'hôte : refaits dans une copie jetable depuis les valeurs de m1b-pipeline.sh (contrôle circulaire, à dire)
  mkdir -p "$W/m5b"; cp -r "$P/05/rejeu-entrees" "$W/e05"; for x in o b; do [ -e "$W/e05/m1bt-20-05/banc-digest-$x" ] || sed -n "s/^  DIGEST_$x=\(sha256:[0-9a-f]*\).*/\1/p" "$c/$BR/05-rpm-mock/m1b-pipeline.sh" > "$W/e05/m1bt-20-05/banc-digest-$x"; done
  # Le manifeste du layout de M4a a disparu aussi : bouchon, un blob neuf et son sha256 dans les deux clones ; ce contrôle n'est PAS joué
  echo bouchon > "$W/bouchon"; o=$(sha "$W/bouchon"); mkdir -p "$W/e05/m4a-05/layout-1/blobs/sha256"; cp "$W/bouchon" "$W/e05/m4a-05/layout-1/blobs/sha256/$o"
  for x in avant apres; do sed -i "s/^M4A_MANIFESTE=sha256:[0-9a-f]*/M4A_MANIFESTE=sha256:$o/" "$W/$x/$BR/05-rpm-mock/m5b-rejeu.sh"; printf 'W=%s; S=%s; mkdir -p "$W"\n' "$W/m5b/$x" "$W/s" >> "$W/$x/$BR/08-trust-plane/commun.sh"
    (cd "$W/$x" && TAG=banc-bascule DISTRO=rke2 E05=$W/e05 bash "$BR/05-rpm-mock/m5b-rejeu.sh" entree) > "$W/m5b-$x.txt" 2>&1; attendu "BA-12 m5b-rejeu.sh entree, $x : code, KO, fichiers signés" "$? $(grep -c '^KO' "$W/m5b-$x.txt") $(grep -c '^OK   fichiers signés contrôlés : 5' "$W/m5b-$x.txt")" "0 0 1"; grep '^KO' "$W/m5b-$x.txt" | cut -c1-300; done
  attendu "BA-12 PIPELINE_REF de m1b-construction.sh = PIPE_CONSTRUCTION de m5b-rejeu.sh" "$(grep -m1 '^PIPELINE_REF=' "$c/$BR/05-rpm-mock/m1b-construction.sh" | grep -oE '[0-9a-f]{64}')" "$(grep -m1 '^PIPE_CONSTRUCTION=' "$c/$BR/05-rpm-mock/m5b-rejeu.sh" | grep -oE '[0-9a-f]{64}')"
}

etape_porte() {
  local h d s x l m CLOSURE; mkdir -p "$W/r" "$W/cpol"; . <(for x in juge remplace; do extraire "$ici/banc/suite_closure.sh" $x '; }$'; done); m=ebd3fbd270297c15f590f4023360465ffb41d4fe
  DONNEES=$P/chains-v0300/regles/donnees.json; git -C "$W/cpol" init -q; git -C "$W/cpol" fetch -q --depth 1 https://github.com/conforma/policy.git $m; attendu "bibliothèque conforma/policy, commit de la porte" "$(git -C "$W/cpol" rev-parse FETCH_HEAD)" $m
  git -C "$W/cpol" archive FETCH_HEAD policy/lib policy/release/lib | tar -x -C "$W/r"; find "$W/r/policy" -name '*_test.rego' -delete; principale $BR/08-trust-plane/politique/porte/porte.rego > "$W/r/porte.rego"
  printf '%s\n' 'package reel' '' 'import rego.v1' '' 'verif(ref, _) := data.verifs[ref]' > "$W/r/reel.rego"
  git show "dbe91b51:$LISTE" > "$W/avant.yml"; git show "4d10f2b7:$LISTE" > "$W/cluster.yml"; principale "$LISTE" > "$W/tete.yml"
  attendu "BA-7 listes : avant, cluster, tête" "$(for x in avant cluster tete; do sha "$W/$x.yml" | cut -c1-16; done | paste -sd' ')" "f09d666e844b98f6 1dbe9f5bb4c0e1c6 2a44a9dd6e01fb6a"
  for x in avant cluster tete; do sed 's#^\(  oci://.*/prefetch-deb:\)$#\1\n    - ref: sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5#' "$W/$x.yml" > "$W/$x-deb.yml"; done   # provenance de la fermeture deb du 26/11
  h=$(jq -r 'select([.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length == 2) | "\(.subject[0].name)@sha256:\(.subject[0].digest.sha256)"' "$P/03/f2/prov.json" | sort -u)
  d=$REG/builds/fermetures/sample-app-deb@sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7; CLOSURE=$REG/builds/fermetures/sample-app-sources@sha256:$F
  jq -c '.payload | @base64d | fromjson | select(.predicate.runDetails.metadata.invocationId == "b71736c5-8c22-4e0b-afde-4af3d990e7fd") | walk(if type == "string" then gsub("builds/fermetures/essai"; "builds/fermetures/sample-app-sources") else . end)
    | .predicate.buildDefinition.resolvedDependencies |= map(if .content then .content |= (@base64d | gsub("builds/fermetures/essai"; "builds/fermetures/sample-app-sources") | @base64) else . end)' "$C/remplacant-go/tekton-reel-2/att.json" > "$W/reel.jsonl"
  attendu "BA-7 provenance du 28/12, dépôt renommé : énoncés, sujet" "$(wc -l < "$W/reel.jsonl") $(jq -r '.subject[] | "\(.name)@sha256:\(.digest.sha256)"' "$W/reel.jsonl" | sort -u)" "1 $CLOSURE"
  jq -n --arg d "$d" --arg c "$CLOSURE" --arg h "$h" --slurpfile g "$P/03/f2/prov.json" --slurpfile f "$P/07d/fermeture-go/prov.json" --slurpfile e "$W/reel.jsonl" 'def a($l): {success: true, errors: [], attestations: [$l[] | {statement: .}]}; {($d): a($f), ($c): a($e), ($h): a($g)}' > "$W/v.json"
  jq -c . "$P/07d/construction-go-4/prov.json" | sed -n 1p > "$W/deb.jsonl"; attendu "BA-7 sujet jugé" "$(jq -r '"\(.subject[0].name | split("/")[-1])@\(.subject[0].digest.sha256[0:8])"' "$W/deb.jsonl")" sample-app-deb@17cc214b
  remplace "$W/deb.jsonl" FERMETURE_SOURCES_ARTIFACT_INPUTS "$h" > "$W/hermeto.jsonl"; remplace "$W/deb.jsonl" FERMETURE_SOURCES_ARTIFACT_INPUTS "$CLOSURE" > "$W/closure.jsonl"; cat "$W/hermeto.jsonl" "$W/closure.jsonl" > "$W/deux.jsonl"
  s=porte.image_signature; for l in avant cluster tete; do for x in hermeto closure deux; do attendu "BA-7 deb, liste $l, provenance $x" "$(juge "$W/$x.jsonl" "$W/$l-deb.yml")" "$([ $l = avant ] && [ $x != hermeto ] && echo "porte.fermeture_plateforme(FERMETURE_SOURCES_ARTIFACT_INPUTS) $s" || echo $s)"; done; done
}

banc_lecteur() { # clone script : valeurs, sources, diffs du script du clone, dossier de travail jetable ; dernière ligne
  local c=$1 h=$1/$BR/16-matrice-complete t; t=$W/lecteur-$(basename "$2" .sh); mkdir -p "$t"
  { sed '/^\[ "\$#" = 1 \]/,$d' "$h/$2" | sed -e 's#^\. "\$here/commun.sh".*#repo='"$c"'; REG='"$REG"'; REG_HOTE='"$ZJ"'; S=/nonexistent; P='"$P/08/pki"'#' -e "s#^T=.*#T=$t#"; echo 'valeurs; sources; diffs; echo "FIN conforme"'; } > "$h/banc-$2"
  (cd "$c" && bash "$h/banc-$2") > "$t.txt" 2>&1; tail -1 "$t.txt" | sed -E 's/([0-9a-f]{8})[0-9a-f]{56}/\1/g' | cut -c1-300; }
etape_lecteurs() {
  local c=$W/l x k; cloner "$c"; k=$REG/builds/fermetures/sample-app-sources@sha256
  for x in d12-d2.sh u24-d2.sh; do attendu "BA-8 $x avant le correctif" "$(banc_lecteur "$c" "$x")" "FIN conforme"; done
  git -C "$c" apply "$S/principale.patch"
  for x in "d12-d2.sh|D2-3" "u24-d2.sh|UE-3"; do attendu "BA-8 ${x%|*} après le correctif" "$(banc_lecteur "$c" "${x%|*}")" "KO   ${x#*|} pipeline : fermeture-sources : $k:${H:0:8} (attendu : $k:${F:0:8})"; done
  attendu "BA-9 fichiers de closure (total, gomod, npm)" "$(find "$F_CLOSURE" -type f | wc -l) $(find "$F_CLOSURE/deps/gomod" -type f | wc -l) $(find "$F_CLOSURE/deps/npm" -type f | wc -l)" "7 3 1"
  attendu "BA-9 attendu de s4b.sh comparaison ; appels dans rejeu.sh" "$(sed -n 's/.*attendu "fichiers (6 gomod, 1 npm.*" "\([0-9 ]*\)"$/\1/p' "$c/$BR/06-deb-sbuild/s4b.sh") ; $(grep -cE '^ *etape .*s4b\.sh.*comparaison' "$c/$BR/08-trust-plane/rejeu.sh")" "8 6 1 ; 0"
}

etape_declencheur() {
  local g=$W/d a b n; principale $BR/06-deb-sbuild/deb/declencheur.yaml > "$g.yaml"; a=$REG/tekton/pipelines/sample-app-deb@sha256:8ca3739a22dcf7d9f10f505cb872738b917e6a6ae7f99025e44b95712c7d34af
  b=$REG/tekton/pipelines/sample-app-deb@sha256:$(printf '1%.0s' {1..64})   # bouche-trou : digest connu après la vraie signature
  for n in "avant|$a" "apres|$b" "retour|$a"; do sed -e "s#@PIPELINE@#${n#*|}#" -e "s#@RATTRAPAGE@#$REG/plateforme/rattrapage@sha256:c3992728ff77d2d7b412626ab2c34de8d84154bb384aae572042b9aabe0e3c03#" "$g.yaml" > "$g-${n%%|*}.yaml"; done
  attendu "BA-10 lignes changées (hors commentaires) ; dont valeurs du TriggerTemplate" "$(diff <(grep -v '^#' "$g-avant.yaml") <(grep -v '^#' "$g-apres.yaml") | grep -c '^>') $(diff <(yq 'select(.kind == "TriggerTemplate")' "$g-avant.yaml") <(yq 'select(.kind == "TriggerTemplate")' "$g-apres.yaml") | grep -c '^> *value: ')" "1 1"
  attendu "BA-10 retour" "$(cmp -s "$g-avant.yaml" "$g-retour.yaml" && echo "octet pour octet")" "octet pour octet"
}

[ $# -gt 0 ] || { sed -n 2,7p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
W=$(mktemp -d "$C/remplacant-go/bascule.XXXXXX")
fin() { zot_arret; [ -z "${GARDER:-}" ] || { echo "gardé : ${W/#$HOME/\~}"; return; }; chmod -R u+w -- "$W" 2> /dev/null; rm -r -f --one-file-system -- "${W:?}"; }
trap fin EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD), principale $(git rev-parse --short=8 "$PRINCIPALE")"; n0=$N; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $((N - n0)) contrôles, $KO écart(s) en tout"; done
[ "$KO" = 0 ]
