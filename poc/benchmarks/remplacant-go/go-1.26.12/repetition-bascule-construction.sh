#!/usr/bin/env bash
# Répétition de basculer-construction.sh, VM du cluster éteintes (B-9). Faux kubectl, curl et ssh ; preuves.sh est un BOUCHON qui rend le vrai gabarit de la
# principale avec pipeline.ref et note APP_REEL, RESULTATS. Vrais : jq, le gabarit, le clone de la principale, et le chargement du vrai preuves.sh (seule l'étape « bascule » va au bouchon).
# Non exercés : preuves.sh lui-même (joué en vrai le 24/11 et le 01/12), Tekton, Zot, Forgejo. Usage : bash <ce fichier> <journal neuf>
set -uo pipefail; export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain R=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12
[ -z "$(virsh -c qemu:///system list --name | grep -v -x sc-replay | tr -d '\n')" ] || { echo "une VM du cluster est allumée"; exit 1; }
W=$(mktemp -d -p "$R" rep-construction.XXXXXX); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT; mkdir "$W"/{bin,k,journaux}; N=0 KO=0
PIPE=sc-stockage.poc.test:5000/tekton/pipelines/sample-app; VPL=2f0961fecca9324345bda393e3f46e39ebd931869a4116f722f7b0c8cd8cf64f NPL=$(awk -F'\t' '$1 == "sample-app" {sub("sha256:", "", $3); print $3}' "$h/signees/refs.tsv")
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
cat > "$W/bin/kubectl" <<'K'
#!/bin/bash
echo "kubectl $*" >> "$FAUX/appels"; a=" $* "; f=${*: -1}
case $a in
  *" get triggertemplate "*) cat "$FAUX/k/tt.json" ;;
  *" get cronjob "*) jq -n --argjson s "$(cat "$FAUX/k/suspendu")" '{spec: {suspend: $s}}' ;;
  *" get pipelinerun -n builds j7-sample-app "*) echo pipelinerun.tekton.dev/j7-sample-app ;;
  *" get pipelinerun,taskrun,pvc "*) cat "$FAUX/k/builds.json" ;;
  *" delete pipelinerun "*) echo '5214M 30033M' > "$FAUX/k/place"; jq '["go-1-26-12-sample-app-1","j7-sample-app-etiquette","j7-sample-app-sans-kata"] as $r | .items |= map(select((.metadata.name | IN($r[])) or any(.metadata.ownerReferences[]?; .name | IN($r[])) | not))' "$FAUX/k/builds.json" > "$FAUX/k/n"; mv "$FAUX/k/n" "$FAUX/k/builds.json"
     [ "${CAS:-}" != trop ] || { jq '.items |= .[1:]' "$FAUX/k/builds.json" > "$FAUX/k/n"; mv "$FAUX/k/n" "$FAUX/k/builds.json"; } ;;
  *" delete taskrun "*) ;;
  *" get pipelineruns"*) if [ -e "$FAUX/actif" ]; then echo '{"items":[{"status":{}}]}'; else echo '{"items":[]}'; fi ;;
  *" replace "*) cp "$f" "$FAUX/k/tt.json" ;;
  *" patch cronjob "*false*) echo false > "$FAUX/k/suspendu" ;;
  *) echo "appel imprévu : $*" >&2; exit 1 ;;
esac
K
cat > "$W/bin/curl" <<'K'
#!/bin/bash
u=${*: -1}; case ${u#*/v2/} in
  tekton/pipelines/*) cat "$FAUX/k/pipeline" ;;
  */referrers/*) cat "$FAUX/k/referrers" ;;
  builds/scan/sample-app/manifests/sha256:*) echo '{"layers":[{"digest":"sha256:c"}]}' ;;
  builds/scan/sample-app/blobs/sha256:c) cat "$FAUX/k/bundle" ;;
  *) echo '{}' ;;
esac
K
printf '#!/bin/bash\necho "ssh" >> "$FAUX/appels"; cat "$FAUX/k/place"\n' > "$W/bin/ssh"
cat > "$W/bin/sha256sum" <<'K'
#!/bin/bash
x=$(cat "$@"; echo .); [ "$x" = $'PIPELINE NEUVE\n.' ] && echo "$NPL  -" || printf '%s' "${x%.}" | /usr/bin/sha256sum
K
cat > "$W/bouchon" <<'K'
#!/bin/bash
[ "$1" = bascule ] || { [ "${CAS:-}" != casse ] || exit 128; CONFIANCE_DIR=$FAUX/c exec bash "$(dirname "$0")/preuves-vrai.sh" "$@"; }
echo "bouchon $* $APP_REEL $DISTRO" >> "$FAUX/appels"; here=$(dirname "$0"); j=$RESULTATS/preuves-bascule.log; echo true > "$FAUX/k/suspendu"
[ "${CAS:-}" != refus ] || { echo "KO   autre digest" | tee "$j"; exit 1; }
sed "s#@PIPELINE@#$(cat "$CACHE_ESSAI")#" "$here/politique/gabarit-sample-app.yaml" | /usr/bin/python3 -I -c 'import json, sys, yaml; print(json.dumps(yaml.safe_load(sys.stdin)))' > "$FAUX/k/tt.json"
echo "OK   bascule" | tee "$j"; [ "${CAS:-}" = tardif ] && { echo "KO   posture" | tee -a "$j"; exit 1; }; echo false > "$FAUX/k/suspendu"
K
cat > "$W/bin/git" <<'K'
#!/bin/bash
case " $* " in *" clone "*) /usr/bin/git "$@" || exit; t=${*: -1}/poc/bricks/08-trust-plane; mv "$t/preuves.sh" "$t/preuves-vrai.sh"; cp "$FAUX/bouchon" "$t/preuves.sh" ;; *) exec /usr/bin/git "$@" ;; esac
K
chmod 755 "$W"/bin/* "$W/bouchon"
scan() { # jours, écartées, KEV
  jq -n --arg t "$(date -u -d "-$1 days" +%FT%T.5Z)" --argjson v "$2" --argjson q "$3" '{predicate: {scannedAt: $t, vulnerabilities: [range(6) | {kev: (. < $q)} + (if . < $v then {vex: {}} else {} end)]}}' | base64 -w0 | jq -R '{dsseEnvelope: {payload: .}}' > "$W/k/bundle"
  echo '{"manifests":[{"digest":"sha256:a","annotations":{"dev.sigstore.bundle.predicateType":"https://supply-chain.example/scan/v1","org.opencontainers.image.created":"x"}}]}' > "$W/k/referrers"; }
builds() { jq -n '[("j7-sample-app","go-1-26-12-sample-app-1","j7-sample-app-etiquette","j7-sample-app-sans-kata") as $r | {kind: "PipelineRun", metadata: {name: $r}, status: {completionTime: "x"}}, {kind: "TaskRun", metadata: {name: "\($r)-construire", labels: {"tekton.dev/pipelineRun": $r}, ownerReferences: [{kind: "PipelineRun", name: $r}]}}, {kind: "PersistentVolumeClaim", metadata: {name: "pvc-\($r)", ownerReferences: [{kind: "PipelineRun", name: $r}]}}] | {items: .}' > "$W/k/builds.json"; }
neuf() { builds; rm -r -f -- "$W/sortie-liberation" "$W/sortie" "$W/actif"; echo "$PIPE@sha256:$VPL" > "$W/pipeline.ref"; echo false > "$W/k/suspendu"; echo 'PIPELINE NEUVE' > "$W/k/pipeline"; echo '5400M 30033M' > "$W/k/place"; scan 1 5 0
  git -C "$PR" show claude/focused-fermi-ul5y20:poc/bricks/08-trust-plane/politique/gabarit-sample-app.yaml | sed "s#@PIPELINE@#$PIPE@sha256:$VPL#" | /usr/bin/python3 -I -c 'import json, sys, yaml; d = yaml.safe_load(sys.stdin); d["metadata"]["resourceVersion"] = "7"; print(json.dumps(d))' > "$W/k/tt.json"; }
jouer() { : > "$W/appels"; X=0; mise -C "$PR" exec -- env FAUX="$W" NPL="$NPL" KUBECONFIG_ESSAI=/dev/null CACHE_ESSAI="$W/pipeline.ref" PAUSE_ESSAI=0 SORTIE_ESSAI="$W/sortie" JOURNAUX_ESSAI="$W/journaux" "${@:2}" bash -c 'export PATH=$FAUX/bin:$PATH; exec bash "$0" $1' "$h/basculer-construction.sh" "$1" > "$W/s" 2>&1 < /dev/null || X=$?; }
etat() { { jq -S .spec "$W/k/tt.json"; cat "$W/pipeline.ref" "$W/k/suspendu"; } | /usr/bin/sha256sum | cut -c1-12; }
ecrits() { echo "$(grep -c -E 'replace|patch|bouchon' "$W/appels") $([ "$(etat)" = "$E0" ] && echo intact || echo changé)"; }
ko() { grep '^KO' "$W/s" | cut -d: -f1 | sed 's/^KO  *//; s/ *$//' | paste -sd'|'; }
P=(ACCORD=essai CILIUM_PRET="$(date -u -d '-20 min' +%FT%TZ)")
{
echo "# répétition de basculer-construction.sh, $(date -u +%FT%TZ), script $(/usr/bin/sha256sum < "$h/basculer-construction.sh" | cut -c1-12)"; neuf; E0=$(etat)
for e in liberer basculer retour; do jouer $e; attendu "$e sans accord : code, appels" "$X $(wc -l < "$W/appels")" "2 0"; done
jouer basculer ACCORD=essai CILIUM_PRET="$(date -u +%FT%TZ)"; attendu "trop tôt : code, écritures" "$X $(ecrits)" "1 0 intact"
jouer retour "${P[@]}"; attendu "retour sans état d'avant : code, écritures" "$X $(ecrits)" "1 0 intact"
jouer releve; attendu "releve seul : code, écritures, écarts" "$X $(ecrits) $(ko)" "0 0 intact "
refus() { jouer basculer "${P[@]}"; attendu "$1 : code, écritures, motif" "$X $(ecrits) $(ko)" "1 0 intact $2"; neuf; }
echo '{"manifests":[]}' > "$W/k/referrers"; refus "partie A non faite" "dernier scan de l'image neuve"
scan 1 0 0; refus "scan sans VEX retenu" "dernier scan de l'image neuve"; scan 7 5 0; refus "scan de sept jours" "dernier scan de l'image neuve"
echo '4992M 30033M' > "$W/k/place"; refus "place du 30/12" "place sur sc-build"; : > "$W/k/place"; refus "place illisible" "place sur sc-build"
echo autre > "$W/k/pipeline"; refus "pipeline neuve absente" "pipeline neuve dans Zot"; touch "$W/actif"; refus "run en cours" "runs Tekton en cours"
sed -i "s/$VPL/$NPL/" "$W/k/tt.json"; jouer basculer "${P[@]}"; attendu "gabarit inattendu : code, écritures, motif" "$X $(ecrits | cut -d' ' -f1) $(ko)" "1 0 gabarit en service"; neuf
jouer basculer "${P[@]}" CAS=casse; attendu "preuves.sh ne se charge pas : code, écritures, motif" "$X $(ecrits) $(ko)" "1 0 intact preuves.sh se charge depuis le clone"; neuf
echo "## parcours"; jouer basculer "${P[@]}"; sed 's/^/  /' "$W/s"; attendu "basculer : code, image et distribution données à preuves.sh" "$X $(grep '^bouchon' "$W/appels")" "0 bouchon bascule sha256:$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv") rke2"
attendu "journal de preuves.sh gardé" "$(ls "$W/sortie/resultats")" preuves-bascule.log
jouer basculer "${P[@]}"; attendu "rejoué : code, refus" "$X $(grep -c 'existe déjà' "$W/s")" "1 1"
jouer retour "${P[@]}"; attendu "retour : code, état" "$X $(ecrits | cut -d' ' -f2)" "0 intact"
echo "## échecs de preuves.sh"
for c in refus tardif; do neuf; jouer basculer "${P[@]}" CAS=$c; attendu "$c : code, rien n'est défait" "$X $(grep -c "^rien n'est défait" "$W/s") $(ecrits | cut -d' ' -f2)" "1 1 changé"; jouer retour "${P[@]}"; attendu "   retour : code, état" "$X $(ecrits | cut -d' ' -f2)" "0 intact"; done
echo "## libération"; sup() { grep -c ' delete ' "$W/appels"; }
neuf; jq '(.items[] | select(.kind == "PipelineRun" and .metadata.name == "j7-sample-app-etiquette") | .status) = {}' "$W/k/builds.json" > "$W/n"; mv "$W/n" "$W/k/builds.json"; jouer liberer "${P[@]}"; attendu "exécution en cours : code, suppressions, motif" "$X $(sup) $(ko)" "1 0 j7-sample-app-etiquette"
neuf; jq '(.items[] | select(.metadata.name == "pvc-j7-sample-app-sans-kata") | .metadata.ownerReferences[0].name) = "autre"' "$W/k/builds.json" > "$W/n"; mv "$W/n" "$W/k/builds.json"; jouer liberer "${P[@]}"; attendu "volume d'un autre : code, suppressions, motif" "$X $(sup) $(ko)" "1 0 j7-sample-app-sans-kata"
neuf; echo '4990M 30033M' > "$W/k/place"; jouer liberer "${P[@]}"; sed 's/^/  /' "$W/s"; attendu "liberer : code ; reste, copie" "$X $(jq -r '[.items[].metadata.name] | join(",")' "$W/k/builds.json") $(ls "$W/sortie-liberation")" "0 j7-sample-app,j7-sample-app-construire,pvc-j7-sample-app avant.json"
jouer releve; attendu "releve ensuite : code" "$X" 0; jouer liberer "${P[@]}"; attendu "liberer rejoué : code, suppressions" "$X $(sup)" "1 0"
neuf; jouer liberer "${P[@]}" CAS=trop; attendu "un objet de trop disparaît : code, motif" "$X $(ko)" "1 objets disparus = objets voulus"
jouer inconnue; attendu "étape inconnue" "$X" 64; attendu "dossiers de travail restants" "$(find "$R" -maxdepth 1 -name 'construction-w.*' | wc -l)" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
