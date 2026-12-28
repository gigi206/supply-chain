#!/usr/bin/env bash
# Publier avec la fermeture de closure : préparation à sec (cadrage-suite.md, SU-1 à SU-7 ; cadrage-mise-en-service.md, MS-1 à MS-6). Rien n'est signé avec une vraie clé, rien n'est écrit
# hors de ce dépôt et d'un dossier temporaire ; Zot et clés sont jetables. La branche principale est lue par git, jamais modifiée.
#   rendre     écrit suite/ : deux pipelines d'essai non signées et le correctif de la liste revue
#   pipelines  SU-1, SU-2   liste  SU-3   porte  SU-4, SU-5 (télécharge conforma/policy au commit de la porte)   image  SU-6, SU-7
# Usage (racine du worktree) : mise exec -- bash poc/benchmarks/remplacant-go/banc/suite_closure.sh <étape>…
set -uo pipefail
export LC_ALL=C; export KUBECONFIG=/dev/null
ici=$(cd "$(dirname "$0")/.." && pwd); D=$(git -C "$ici" rev-parse --show-toplevel); cd "$D" || exit 1
C=$HOME/.cache/supply-chain-argo-l3; P=$HOME/.cache/supply-chain-poc; O=$P/outils; S=$ici/suite; PRINCIPALE=claude/focused-fermi-ul5y20
REG=sc-stockage.poc.test:5000; PUB=$P/08/pki/taches.pub
CLOSURE=$REG/builds/fermetures/essai@sha256:7959d4bb52cb0c46adca732dfef29b425142e21d069c293ea6a945e31f4a6372
HERMETO=$REG/builds/fermetures/sample-app-sources@sha256:50dc73f72d04be852a04f5de86683f4afee9ffdc78144124cbfbb7dbf454bd21
T1=6a97118d4241c997e8246c649fbf43422b185d3ee168067b16e0679a225e71ff; T1_ANCIENNE=fc02f34e5c76131c124e5a9e9eeca6a3cbe400c4ec4bc26b2ec1a541f874dcd7;   # 28/12 ; 25/12, retirée du correctif
T2=0765bf9886388b8e7929238f53e80486ea7bc38b574de8846f639723c47e2db0
LISTE=poc/bricks/08-trust-plane/politique/porte/taches.yml; BASE_LISTE=dbe91b51; INSCRITE=4d10f2b7;   # liste d'avant, puis avec closure (28/12, « Oui »)
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f; DEPOT_GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
F_CLOSURE=$C/remplacant-go/pod-publier/f/saine; F_HERMETO=$P/08/travail/construction/relu-fermeture; DIST=$P/08/travail/voie-d/entrees/src/web/dist; MIROIR=$C/tache/forgejo/sample-app.git
REEL=$C/remplacant-go/tekton-reel-2/att.json; RUN1=2142d52c-92f3-447b-b33b-b7f950af00d9; RUN2=b71736c5-8c22-4e0b-afde-4af3d990e7fd; DEB4=$P/07d/construction-go-4/prov.json; FDEB=$P/07d/fermeture-go/prov.json; F2=$P/03/f2/prov.json; IMG=$P/08/travail/construction/prov.json
DONNEES=$P/chains-v0300/regles/donnees.json; CPOL_COMMIT=ebd3fbd270297c15f590f4023360465ffb41d4fe
N=0; KO=0; pids=()
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
principale() { git show "$PRINCIPALE:$1"; }
liste_avant() { git show "$BASE_LISTE:$LISTE"; }
pipe_de() { [ "$1" = deb ] && echo poc/bricks/07d-deb-go126/deb/sample-app-deb-4.signee.yaml || echo poc/bricks/05-rpm-mock/construction/sample-app-rpm.m1b.signee.yaml; }
zot_jetable() { # port : Zot en clair, compatible Docker v2 comme celui du service
  mkdir -p "$W/zot-$1"; jq -n --arg d "$W/zot-$1" --arg p "$1" '{storage: {rootDirectory: $d, gc: false}, http: {address: "127.0.0.1", port: $p, compat: ["docker2s2"]}, log: {level: "error"}}' > "$W/zot-$1.json"
  [ "$(ss -ltn | grep -c ":$1 ")" = 0 ] || { echo "port $1 occupé"; exit 1; }
  zot serve "$W/zot-$1.json" > "$W/zot-$1.log" 2>&1 & pids+=($!); for _ in {1..60}; do curl -sf "http://127.0.0.1:$1/v2/" > /dev/null && return; sleep 0.2; done; echo "Zot jetable muet"; exit 1; }

corriger() { # liste d'entrée, liste de sortie : deux références ajoutées après les existantes, chacune une seule fois
  /usr/bin/python3 -I - "$1" "$2" "$T1" "$T2" <<'P'
import sys
src, dst, t1, t2 = sys.argv[1:]; s = open(src, encoding="utf-8").read()
def apres(s, ancre, bloc):
    assert s.count(ancre) == 1, (s.count(ancre), ancre); return s.replace(ancre, ancre + bloc)
s = apres(s, "    - ref: sha256:170bef538a89e585326a64618a443460e88d663b2d3a761b535daf531bafa00f\n", f"""\
    # closure, remplaçant de Hermeto (ADR 0009 ; inscription : accord du propriétaire « Oui », 28/12/2026, 20:03:38 UTC). ADR et fichiers sur
    # la branche claude/hermeto-go-replacement-eval-959d59 : poc/benchmarks/remplacant-go/pod/prefetch-gomod.closure-da50a7cc.signee.yaml,
    # signée le 27/12/2026, image plateforme/outils-prefetch-closure@6f9359b1 ; types gomod et npm. Jouée dans un pod d'essai (27/12) puis
    # dans Tekton (28/12, run closure-prefetch-2). La version du 24/12 (fc02f34e) n'est pas inscrite. Hors service : aucune pipeline de
    # service ne l'emploie, mais la porte l'accepterait pour toute fermeture applicative, pas seulement celle de l'essai
    - ref: sha256:{t1}
""")
s = apres(s, "    - ref: sha256:7fa92ad3e4adb0d4b9bc4209ee04096d476dee5ffa173fc08b9cac0614e2b135\n", f"""\
    # closure (ADR 0009, même accord, même branche) : poc/benchmarks/remplacant-go/pod/publier-fermeture.closure.signee.yaml (version 3),
    # signée le 25/12/2026 ; refuse de publier une fermeture dont closure.json porte un refus, et publie tous les fichiers de la fermeture.
    # Mêmes runs d'essai
    - ref: sha256:{t2}
""")
open(dst, "w", encoding="utf-8").write(s)
P
}
etape_rendre() {
  local g; for g in deb rpm; do principale "$(pipe_de $g)" > "$W/s.yaml"
    /usr/bin/python3 -I - "$W/s.yaml" "$S/sample-app-$g.closure.yaml" "$HERMETO" "$CLOSURE" "$REG/builds/sample-app-$g" "$REG/builds/essai-closure-$g" <<'P' || exit 1
import re, sys
src, dst, h, c, i, e = sys.argv[1:]; s = open(src, encoding="utf-8").read()
s, n = re.subn(r"  annotations:\n    tekton\.dev/signature: \S+\n", "", s); assert n == 1, "signature"
for a, b in ((f"value: {h}\n", f"value: {c}\n"), (f"value: {i}\n", f"value: {e}\n")):
    assert s.count(a) == 1, (s.count(a), a); s = s.replace(a, b)
open(dst, "w", encoding="utf-8").write(s)
P
  done
  mkdir -p "$W/a/$(dirname $LISTE)" "$W/b/$(dirname $LISTE)"; liste_avant > "$W/a/$LISTE"; corriger "$W/a/$LISTE" "$W/b/$LISTE" || exit 1
  (cd "$W" && diff -u "a/$LISTE" "b/$LISTE" | sed -E 's/^((---|\+\+\+) [^\t]*)\t.*/\1/') > "$S/taches-closure.patch"
  sha256sum "$S"/* | sed "s#$S/##"
}

etape_pipelines() {
  local g f r; for x in a b; do openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$x.key" 2> /dev/null; openssl pkey -in "$W/$x.key" -pubout -out "$W/$x.pub"; done; zot_jetable 5081
  printf 'apiVersion: v1\nkind: Namespace\nmetadata:\n  name: builds\n  labels:\n    kubernetes.io/metadata.name: builds\n' > "$W/ns.yaml"
  for g in deb rpm; do f=$S/sample-app-$g.closure.yaml; echo "== $g"; principale "$(pipe_de $g)" > "$W/s.yaml"
    attendu "SU-1 pipeline source, signature du service" "$(tkn pipeline verify "$W/s.yaml" -K "$PUB" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée)" acceptée
    attendu "SU-1 valeurs changées" "$(/usr/bin/python3 -I - "$W/s.yaml" "$f" <<'P'
import sys, yaml
a, b = (yaml.safe_load(open(f, encoding="utf-8")) for f in sys.argv[1:])
def plat(x, p=""):
    if isinstance(x, dict): return {k: v for c, y in x.items() for k, v in plat(y, f"{p}.{c}").items()}
    if isinstance(x, list): return {k: v for i, y in enumerate(x) for k, v in plat(y, f"{p}[{y['name'] if isinstance(y, dict) and 'name' in y else i}]").items()}
    return {p: x}
a, b = plat(a), plat(b); print(" ; ".join(f"{k.split('.')[-2] if k.endswith('.value') else k.split('.')[-1]}={str(b.get(k, 'absent')).split('/', 1)[-1]}" for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)))
P
)" "dev/signature=absent ; params[fermeture-sources]=${CLOSURE#*/} ; params[image]=builds/essai-closure-$g"
    tkn pipeline sign "$f" -K "$W/a.key" -f "$W/$g.signee.yaml" < /dev/null > "$W/sign.out" 2>&1; attendu "SU-2 signature jetable : sa clé, autre clé, clé de la plateforme" "$(for x in "$W/a.pub" "$W/b.pub" "$PUB"; do tkn pipeline verify "$W/$g.signee.yaml" -K "$x" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée; done | paste -sd' ')" "acceptée refusée refusée"
    sed "s#builds/essai-closure-$g#builds/sample-app-$g#" "$W/$g.signee.yaml" > "$W/alteree.yaml"; attendu "SU-2 copie altérée" "$(cmp -s "$W/alteree.yaml" "$W/$g.signee.yaml" && echo identique || { tkn pipeline verify "$W/alteree.yaml" -K "$W/a.pub" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée; })" refusée
    for x in 1 2; do tkn bundle push "127.0.0.1:5081/tekton/pipelines/sample-app-$g:$x" -f "$W/$g.signee.yaml" < /dev/null > /dev/null 2>&1; done
    r=$(crane digest --insecure "127.0.0.1:5081/tekton/pipelines/sample-app-$g:1"); attendu "SU-2 deux poussées, même digest" "$([[ $r == sha256:* ]] && [ "$r" = "$(crane digest --insecure "127.0.0.1:5081/tekton/pipelines/sample-app-$g:2")" ] && echo oui || echo non)" oui
    for x in "digest|@sha256:$(printf '0%.0s' {1..64})" "tag|:closure"; do
      jq -n --arg g "$g" --arg b "$REG/tekton/pipelines/sample-app-$g${x#*|}" --arg c "$COMMIT" --arg u "$DEPOT_GIT" '{nodeSelector: {zone: "build"}, tolerations: [{key: "zone", operator: "Equal", value: "build", effect: "NoSchedule"}],
          securityContext: {runAsNonRoot: true, runAsUser: 65532, seccompProfile: {type: "RuntimeDefault"}}} as $z
        | {apiVersion: "tekton.dev/v1", kind: "PipelineRun", metadata: {name: ("closure-publie-" + $g), namespace: "builds"}, spec: {
          pipelineRef: {resolver: "bundles", params: [{name: "bundle", value: $b}, {name: "name", value: ("sample-app-" + $g)}, {name: "kind", value: "pipeline"}]}, params: [{name: "commit", value: $c}, {name: "depot", value: $u}],
          workspaces: [{name: "sortie", volumeClaimTemplate: {spec: {accessModes: ["ReadWriteOnce"], resources: {requests: {storage: "2Gi"}}}}}],
          taskRunTemplate: {serviceAccountName: "build", podTemplate: $z}, taskRunSpecs: [{pipelineTaskName: "construire", podTemplate: ($z + {runtimeClassName: "kata"})}]}}' > "$W/pr.json"
      kyverno apply poc/bricks/08-trust-plane/politique/admission.yaml poc/bricks/08c-durcissement/politiques/kyverno/durcissement.yaml --resource "$W/pr.json" --resource "$W/ns.yaml" -n builds --detailed-results < /dev/null > "$W/ky.txt" 2>&1 && r=admis || r=refusé
      attendu "SU-2 PipelineRun par ${x%%|*}, règles Kyverno" "$r" "$([ "${x%%|*}" = digest ] && echo admis || echo refusé)"; done
  done
}

bib() { # bibliothèque de la porte dans $W/r, une fois
  [ ! -d "$W/r" ] || return 0; mkdir "$W/r" "$W/cpol"; git -C "$W/cpol" init -q; git -C "$W/cpol" fetch -q --depth 1 https://github.com/conforma/policy.git "$CPOL_COMMIT"
  attendu "bibliothèque conforma/policy, commit de la porte" "$(git -C "$W/cpol" rev-parse FETCH_HEAD)" "$CPOL_COMMIT"
  git -C "$W/cpol" archive FETCH_HEAD policy/lib policy/release/lib | tar -x -C "$W/r"; find "$W/r/policy" -name '*_test.rego' -delete
  for x in porte.rego porte_test.rego; do principale "poc/bricks/08-trust-plane/politique/porte/$x" > "$W/$x"; done; cp "$W/porte.rego" "$W/r/"
  liste_avant > "$W/service.yml"; attendu "liste revue = celle lue en service le 25/12" "$(sha256sum < "$W/service.yml" | cut -c1-16)" f09d666e844b98f6
  mkdir -p "$W/arbre/$(dirname $LISTE)"; cp "$W/service.yml" "$W/arbre/$LISTE"; (cd "$W/arbre" && git init -q . && git apply "$S/taches-closure.patch"); cp "$W/arbre/$LISTE" "$W/corrigee.yml"
  printf '%s\n' 'package reel' '' 'import rego.v1' '' 'verif(ref, _) := data.verifs[ref]' > "$W/r/reel.rego"; }
refs() { awk -v d="oci://$REG/tekton/tasks/$2:" '$1 == d {b = 1; next} b && /^  [^ ]/ {b = 0} b && $1 == "-" && $2 == "ref:" {print substr($3, 8, 8)}' "$1" | paste -sd' '; }   # lecture de ref_revue
etape_liste() {
  local x a b; bib
  attendu "inscription : liste du commit $INSCRITE = liste corrigée jugée ici" "$(git show "$INSCRITE:$LISTE" | sha256sum | cut -c1-16)" "$(sha256sum < "$W/corrigee.yml" | cut -c1-16)"
  attendu "inscription : closure toujours dans la liste de la principale ($(git rev-parse --short=8 $PRINCIPALE))" "$(principale $LISTE | grep -cE "^ +- ref: sha256:($T1|$T2)\$")" 2
  GIT_INDEX_FILE=$W/index git read-tree "$BASE_LISTE"; attendu "SU-3 correctif sur la liste d'avant ($BASE_LISTE)" "$(GIT_INDEX_FILE=$W/index git apply --cached --check "$S/taches-closure.patch" > /dev/null 2>&1 && echo "s'applique" || echo conflit)" "s'applique"
  attendu "SU-3 lignes retirées, références ajoutées" "$(grep -cE '^-[^-]' "$S/taches-closure.patch") $(grep -cE '^\+ +- ref: ' "$S/taches-closure.patch")" "0 2"
  attendu "SU-3 prefetch-gomod, dans l'ordre" "$(refs "$W/corrigee.yml" prefetch-gomod)" "$(refs "$W/service.yml" prefetch-gomod) ${T1:0:8}"; attendu "SU-3 publier-fermeture, dans l'ordre" "$(refs "$W/corrigee.yml" publier-fermeture)" "$(refs "$W/service.yml" publier-fermeture) ${T2:0:8}"
  attendu "SU-3 données YAML : écart" "$(/usr/bin/python3 -I -c 'import sys, yaml
a, b = (yaml.safe_load(open(f))["trusted_tasks"] for f in sys.argv[1:]); print(" ".join(f"{k.split(chr(47))[-1]}:{len(b[k]) - len(a.get(k, []))}" for k in b if a.get(k) != b[k]), len(set(a) ^ set(b)))' "$W/service.yml" "$W/corrigee.yml")" "prefetch-gomod:1 publier-fermeture:1 0"
  for x in service corrigee; do cp "$W/$x.yml" "$W/r/taches.yml"; cp "$W/porte_test.rego" "$W/r/"; (cd "$W/r" && ec opa test -v policy porte.rego porte_test.rego taches.yml) > "$W/test-$x.txt" 2>&1; rm -f "$W/r/taches.yml" "$W/r/porte_test.rego"; done
  a=$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$W/test-service.txt"); b=$(grep -cE '^data\.porte_test\.test_[a-z0-9_]*: PASS' "$W/test-corrigee.txt"); attendu "SU-3 tests de la porte réussis, liste corrigée (sur $(grep -c '^test_' "$W/porte_test.rego"))" "$b" "$a"; attendu "SU-3 tests en échec" "$(grep -cE ': (FAIL|ERROR)' "$W/test-corrigee.txt")" 0; [ "$a" -gt 0 ] || attendu "tests lus" 0 "plus de 0"
}

juge() { # construction(jsonl) liste(yml) [image, défaut {} : sans signature] : tous les refus de porte.rego, codes et résultat visé (trusted_task lit les bundles dans Zot : pas jugé ici)
  jq -sc --argjson i "${3:-{\}}" '{image: $i, attestations: [.[] | {statement: .}]}' "$1" > "$W/entree.json"; jq -c '{verifs: .}' "$W/v.json" > "$W/verifs.json"
  (cd "$W/r" && ec opa eval -f json -d policy -d porte.rego -d "$2" -d "$DONNEES" -d "$W/verifs.json" -d reel.rego -i "$W/entree.json" \
    'd := data.porte.deny with ec.sigstore.verify_attestation as data.reel.verif') > "$W/deny.json" 2> "$W/deny.err"
  jq -r 'if (.result | length) != 1 then "évaluation vide" elif (.result[0].bindings.d | length) == 0 then "aucun refus" else (.result[0].bindings | .d[] | "\(.code)\(.msg | capture("\\((?<r>[A-Z_]*ARTIFACT_INPUTS)\\)")? // {} | if .r then "(" + .r + ")" else "" end)") end' "$W/deny.json" | sort | paste -sd' ' | grep . || echo "évaluation en échec"; }
remplace() { # énoncé résultat référence@digest
  jq -c --arg r "$2" --arg u "oci://${3%@*}" --arg d "${3#*@}" '.predicate.buildDefinition.resolvedDependencies |= map(if .name == "pipelineTask" then .content |= (@base64d | fromjson
    | if .status.results then .status.results |= map(if .name == $r then .value = {uri: $u, digest: $d} else . end) else . end | tojson | @base64) else . end)' "$1"; }
etape_porte() {
  local h d s; bib; h=$(jq -r 'select([.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length == 2) | "\(.subject[0].name)@sha256:\(.subject[0].digest.sha256)"' "$F2" | sort -u)
  d=$REG/builds/fermetures/sample-app-deb@sha256:e47f8719bf358ce1288539a5f8947d35f6809123f48006f38334e9a5e77768c7
  jq -c '.payload | @base64d | fromjson' "$REEL" > "$W/reel.jsonl"
  jq -n --arg d "$d" --arg c "$CLOSURE" --arg h "$h" --slurpfile g "$F2" --slurpfile f "$FDEB" --slurpfile e "$W/reel.jsonl" 'def a($l): {success: true, errors: [], attestations: [$l[] | {statement: .}]}; {($d): a($f), ($c): a($e), ($h): a($g)}' > "$W/v.json"
  for x in "run1|$RUN1" "run2|$RUN2"; do jq --arg c "$CLOSURE" --arg r "${x#*|}" '(.[$c].attestations) |= map(select(.statement.predicate.runDetails.metadata.invocationId == $r))' "$W/v.json" > "$W/v-${x%%|*}.json"; done; cp "$W/v.json" "$W/v-tous.json"
  attendu "MS-3 énoncés de la fermeture closure : tous, run 1, run 2" "$(for x in tous run1 run2; do jq --arg c "$CLOSURE" '.[$c].attestations | length' "$W/v-$x.json"; done | paste -sd' ')" "4 1 1"
  attendu "MS-3 tâche de prefetch citée : run 1, run 2" "$(for x in run1 run2; do jq -r --arg c "$CLOSURE" '.[$c].attestations[].statement.predicate.buildDefinition.resolvedDependencies[] | select((.uri // "") | endswith("tekton/tasks/prefetch-gomod")) | .digest.sha256[0:8]' "$W/v-$x.json" | sort -u; done | paste -sd' ')" "${T1_ANCIENNE:0:8} ${T1:0:8}"
  for x in service corrigee; do sed 's#^\(  oci://.*/prefetch-deb:\)$#\1\n    - ref: sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5#' "$W/$x.yml" > "$W/$x-deb.yml"; done
  attendu "liste de base du deb : référence ajoutée" "$(diff "$W/service.yml" "$W/service-deb.yml" | grep -c '^>')" 1
  jq -c . "$DEB4" | sed -n 1p > "$W/deb.jsonl"; jq -c 'select([.predicate.buildDefinition.resolvedDependencies[] | select(.name == "pipelineTask")] | length == 3)' "$IMG" | sed -n 1p > "$W/image.jsonl"
  attendu "sujets jugés" "$(jq -r '"\(.subject[0].name | split("/")[-1])@\(.subject[0].digest.sha256[0:8])"' "$W/deb.jsonl" "$W/image.jsonl" | paste -sd' ')" "sample-app-deb@17cc214b sample-app@f5e6bcb0"
  attendu "fermeture de Hermeto de l'image en service = énoncé de la brique 03" "$(jq -r '.predicate.buildDefinition.resolvedDependencies[] | select((.uri // "") | endswith("builds/fermetures/sample-app")) | .digest.sha256' "$W/image.jsonl")" "${h#*@sha256:}"
  remplace "$W/deb.jsonl" FERMETURE_SOURCES_ARTIFACT_INPUTS "$h" > "$W/deb-h.jsonl"; remplace "$W/deb.jsonl" FERMETURE_SOURCES_ARTIFACT_INPUTS "$CLOSURE" > "$W/deb-c.jsonl"; remplace "$W/image.jsonl" FERMETURE_ARTIFACT_INPUTS "$CLOSURE" > "$W/image-c.jsonl"
  s=porte.image_signature
  attendu "SU-4 deb, Hermeto, liste en service" "$(juge "$W/deb-h.jsonl" "$W/service-deb.yml")" "$s"; attendu "SU-4 deb, closure, liste en service" "$(juge "$W/deb-c.jsonl" "$W/service-deb.yml")" "porte.fermeture_plateforme(FERMETURE_SOURCES_ARTIFACT_INPUTS) $s"
  attendu "SU-4 deb, Hermeto, liste corrigée" "$(juge "$W/deb-h.jsonl" "$W/corrigee-deb.yml")" "$s"; attendu "SU-4 deb, closure, liste corrigée" "$(juge "$W/deb-c.jsonl" "$W/corrigee-deb.yml")" "$s"
  attendu "SU-5 image réelle, Hermeto, liste en service" "$(juge "$W/image.jsonl" "$W/service.yml")" "$s"; attendu "SU-5 image, closure, liste en service" "$(juge "$W/image-c.jsonl" "$W/service.yml")" "porte.fermeture_plateforme(FERMETURE_ARTIFACT_INPUTS) $s"
  attendu "SU-5 image réelle, Hermeto, liste corrigée" "$(juge "$W/image.jsonl" "$W/corrigee.yml")" "$s"; attendu "SU-5 image, closure, liste corrigée" "$(juge "$W/image-c.jsonl" "$W/corrigee.yml")" "$s"
  attendu "témoin : entrée avec une signature, deb, closure, liste corrigée" "$(juge "$W/deb-c.jsonl" "$W/corrigee-deb.yml" '{"signatures": [{}]}')" "aucun refus"
  # deux générations de preuves sur la même fermeture : la porte juge-t-elle la tâche de prefetch, ou seulement la fermeture ?
  for x in service corrigee; do sed "s#^    - ref: sha256:$T1\$#    - ref: sha256:$T1_ANCIENNE#" "$W/$x.yml" > "$W/ancienne.yml"; [ "$x" = corrigee ] && attendu "MS-3 liste témoin : référence du 25/12 à la place" "$(refs "$W/ancienne.yml" prefetch-gomod)" "$(refs "$W/service.yml" prefetch-gomod) ${T1_ANCIENNE:0:8}"; done
  sed 's#^\(  oci://.*/prefetch-deb:\)$#\1\n    - ref: sha256:4dac0609a5d1d980501f4f08cdeb0916912b4f3accd9cf56fea456a399e793a5#' "$W/ancienne.yml" > "$W/ancienne-deb.yml"
  for x in "service|run1|non" "service|run2|non" "service|tous|non" "corrigee|run1|non" "corrigee|run2|oui" "corrigee|tous|oui" "ancienne|run1|oui" "ancienne|run2|non"; do IFS='|' read -r l g a <<< "$x"; cp "$W/v-$g.json" "$W/v.json"
    attendu "MS-3 deb, liste $l, preuves $g" "$(juge "$W/deb-c.jsonl" "$W/$l-deb.yml")" "$([ $a = oui ] && echo "$s" || echo "porte.fermeture_plateforme(FERMETURE_SOURCES_ARTIFACT_INPUTS) $s")"
    attendu "MS-3 image, liste $l, preuves $g" "$(juge "$W/image-c.jsonl" "$W/$l.yml")" "$([ $a = oui ] && echo "$s" || echo "porte.fermeture_plateforme(FERMETURE_ARTIFACT_INPUTS) $s")"; done; cp "$W/v-tous.json" "$W/v.json"
  # artefact en service qui recevrait une seconde provenance, celle d'une construction avec closure : même digest, deux énoncés
  cat "$W/deb-h.jsonl" "$W/deb-c.jsonl" > "$W/deb-2.jsonl"; cat "$W/image.jsonl" "$W/image-c.jsonl" > "$W/image-2.jsonl"
  attendu "MS-4 deb à deux provenances, liste en service" "$(juge "$W/deb-2.jsonl" "$W/service-deb.yml")" "porte.fermeture_plateforme(FERMETURE_SOURCES_ARTIFACT_INPUTS) $s"; attendu "MS-4 deb à deux provenances, liste corrigée" "$(juge "$W/deb-2.jsonl" "$W/corrigee-deb.yml")" "$s"
  attendu "MS-4 image à deux provenances, liste en service" "$(juge "$W/image-2.jsonl" "$W/service.yml")" "porte.fermeture_plateforme(FERMETURE_ARTIFACT_INPUTS) $s"; attendu "MS-4 image à deux provenances, liste corrigée" "$(juge "$W/image-2.jsonl" "$W/corrigee.yml")" "$s"
  printf 'trusted_tasks: {}\n' > "$W/vide.yml"; echo "     témoin, liste vide : $(juge "$W/image.jsonl" "$W/vide.yml" | cut -c1-200)"
}

digest_oci() { local d=$1 t=$2 a=$3 l=(); while IFS= read -r f; do l+=("$f:$t"); done < <(cd "$d" && find . -type f -printf '%P\n' | sort)
  (cd "$d" && oras push --no-tty --oci-layout --format go-template='{{.digest}}' --artifact-type "$a" --annotation org.opencontainers.image.created=1970-01-01T00:00:00Z "$W/oci-$((++K)):x" "${l[@]}"); }
construire() { # nom fermeture : options de la tâche signée ; digest ou « échec »
  buildctl_ build --frontend dockerfile.v0 --no-cache --opt build-arg:SOURCE_DATE_EPOCH=0 --local context="$W/src" --local dockerfile="$W/df" --opt filename=Dockerfile \
    --oci-layout magasin="$W/builder" --opt "context:builder=oci-layout://magasin@$BD" --local deps="$2" --opt context:deps=local:deps --output "type=oci,dest=$W/$1.tar,rewrite-timestamp=true" > "$W/$1.log" 2>&1 \
    && tar -xOf "$W/$1.tar" index.json | jq -r '.manifests[0].digest' || echo échec; }
buildctl_() { "$O/buildkit-nix/bin/buildctl" --addr "unix://$W/bk/s.sock" "$@"; }
etape_image() {
  local t G r x z; K=0; BD=sha256:8c11e856b10fcc3dce8d22815b803d95e2f643cda265cfd3ebdaed8615b2edf7; t=$W/construire-image.yaml; principale poc/bricks/08-trust-plane/politique/taches/construire-image.signee.yaml > "$t"
  attendu "tâche construire-image du dépôt, clé de la plateforme" "$(tkn task verify "$t" -K "$PUB" < /dev/null > /dev/null 2>&1 && echo acceptée || echo refusée)" acceptée
  mkdir -p "$W/df" "$W/src/web/dist" "$W/bk"; yq '.spec.steps[0].script' "$t" | sed -n "/<<'FIN'/,/^FIN\$/p" | sed '1d;$d' > "$W/df/Dockerfile"; attendu "SU-6 Dockerfile de la tâche signée" "$(sha256sum < "$W/df/Dockerfile" | cut -c1-8)" d56985c1; attendu "image de build citée par la tâche" "$(grep -oE "magasin@sha256:[0-9a-f]{64}" "$t")" "magasin@$BD"
  git --git-dir="$MIROIR" archive "$COMMIT" | tar -x -C "$W/src"; attendu "sources : arbre git du commit" "$(git --git-dir="$MIROIR" rev-parse "$COMMIT^{tree}")" 30e808ffa327288c656ddda7b6fafe4005234b77
  cp "$DIST"/* "$W/src/web/dist/"; attendu "web/dist, digest du service" "$(digest_oci "$W/src/web/dist" application/vnd.supply-chain.web-dist.v1.file application/vnd.supply-chain.web-dist.v1 | cut -c1-15)" sha256:47f72275
  attendu "fermetures : closure, puis Hermeto (hôte, J7)" "$(for x in "$F_CLOSURE" "$F_HERMETO"; do digest_oci "$x" application/vnd.supply-chain.deps-closure.file.v1 application/vnd.supply-chain.deps-closure.v1 | cut -c1-15; done | paste -sd' ')" "sha256:7959d4bb sha256:0ab5a507"
  echo "== image de build (predire-builder.sh)"; zot_jetable 5082; G=$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64; r=$W/racine; umask 022; mkdir -p "$r/bin" "$r/usr/local" "$r/tmp"; install -m 0755 "$O/busybox/bin/busybox" "$r/bin/busybox"
  for x in $("$O/busybox/bin/busybox" --list); do [ "$x" = busybox ] || ln -s busybox "$r/bin/$x"; done; cp -a "$G" "$r/usr/local/go"; chmod -R u+w "$r/usr/local/go"; chmod 755 "$r" "$r/bin" "$r/usr" "$r/usr/local"; chmod 1777 "$r/tmp"
  tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$r" -cf "$W/couche.tar" bin tmp usr
  crane append --insecure --oci-empty-base -f "$W/couche.tar" -t 127.0.0.1:5082/banc/builder:a > /dev/null 2>&1; crane mutate --insecure 127.0.0.1:5082/banc/builder:a --set-platform linux/amd64 -t 127.0.0.1:5082/banc/builder:a -e PATH=/usr/local/go/bin:/bin -e HOME=/tmp -e CGO_ENABLED=0 -e GOTOOLCHAIN=local -e GOFLAGS=-mod=readonly -e GOSUMDB=off > /dev/null 2>&1
  attendu "SU-6 image de build réassemblée" "$(crane digest --insecure 127.0.0.1:5082/banc/builder:a)" "$BD"; oras cp --no-tty --from-plain-http "127.0.0.1:5082/banc/builder@$BD" --to-oci-layout "$W/builder:builder" > /dev/null; attendu "   en layout OCI" "$(jq -r '.manifests[0].digest' "$W/builder/index.json")" "$BD"
  "$(mise which rootlesskit)" --state-dir="$W/bk/rk" --net=host "$O/buildkit-nix/bin/buildkitd" --rootless --root "$W/bk/root" --addr "unix://$W/bk/s.sock" --oci-worker=true --containerd-worker=false --oci-worker-snapshotter=native \
    --oci-worker-binary="$O/runc-nix/bin/runc" > "$W/bk.log" 2>&1 & pids+=($!); for _ in {1..40}; do buildctl_ debug workers > /dev/null 2>&1 && break; sleep 1; done; echo "     $("$O/buildkit-nix/bin/buildkitd" --version | cut -c1-80)"
  x=sha256:f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7
  attendu "SU-6 image avec la fermeture de Hermeto (témoin)" "$(construire hermeto "$F_HERMETO")" "$x"; attendu "SU-6 image avec la fermeture de closure" "$(construire closure "$F_CLOSURE")" "$x"; attendu "SU-6 seconde construction avec closure" "$(construire closure-2 "$F_CLOSURE")" "$x"
  z=deps/gomod/pkg/mod/cache/download/github.com/go-chi/chi/v5/@v/v5.2.3.zip; cp -r "$F_CLOSURE" "$W/octet"; cp -r "$F_CLOSURE" "$W/valide"; cp -r "$F_CLOSURE" "$W/milieu"; chmod -R u+w "$W/octet" "$W/valide" "$W/milieu"
  /usr/bin/python3 -I - "$W/octet/$z" "$W/valide/$z" "$W/milieu/$z" <<'P'
import sys, zipfile
o, v, m = sys.argv[1:]; c = bytearray(open(m, "rb").read()); c[len(c) // 2] ^= 1; open(m, "wb").write(c)   # milieu : altération de T12
b = bytearray(open(o, "rb").read()); i = zipfile.ZipFile(o).infolist()[3]; b[i.header_offset + 30 + len(i.filename) + 40] ^= 1; open(o, "wb").write(b)
z = zipfile.ZipFile(v); m = [(e, z.read(e)) for e in z.infolist()]; z.close()
with zipfile.ZipFile(v, "w", zipfile.ZIP_DEFLATED) as s:
    for e, d in m: s.writestr(e.filename, d + b"\n// change\n" if e.filename.endswith("/chi.go") else d)
P
  for x in "milieu|zip: checksum error" "octet|flate: corrupt input" "valide|SECURITY ERROR"; do attendu "SU-7 zip altéré (${x%%|*})" "$(construire "${x%%|*}" "$W/${x%%|*}") $(grep -qE "${x#*|}" "$W/${x%%|*}.log" && echo "${x#*|}" || echo "autre motif")" "échec ${x#*|}"; grep -E '^#[0-9]+ [0-9.]+ ' "$W/${x%%|*}.log" | tail -4 | cut -c1-260 | sed 's/^/     /'; done
}

[ $# -gt 0 ] || { sed -n 2,7p "$0"; exit 64; }
for e in "$@"; do declare -F "etape_$e" > /dev/null || { echo "étape inconnue : $e"; exit 64; }; done
W=$(mktemp -d "$C/remplacant-go/suite.XXXXXX")
fin() { local p; for p in "${pids[@]}"; do kill "$p" 2> /dev/null; wait "$p" 2> /dev/null; done; chmod -R u+w -- "$W" 2> /dev/null; rm -r -f --one-file-system -- "${W:?}" 2> /dev/null || podman unshare rm -r -f --one-file-system -- "${W:?}"; }; trap fin EXIT
for e in "$@"; do echo "## $e, début $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"; "etape_$e"; echo "## $e, fin $(date -u +%FT%TZ) : $N contrôles, $KO écart(s)"; done
[ "$KO" = 0 ]
