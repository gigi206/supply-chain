#!/usr/bin/env bash
# Répétition de scan-ponctuel.sh, VM éteintes (N-1 en partie, N-5). Faux kubectl, ssh et curl : un cluster et un Zot de papier, chaque appel noté. Vrais :
# le modèle du Job (dépôt), jq, cosign (clé jetable, bundle signé puis vérifié). Non exercés : admission du Job et de son pod, base du jour, OpenBao, écriture dans Zot.
# Usage : bash <ce fichier> <journal neuf>
set -uo pipefail
export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain R=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12
[ -z "$(virsh -c qemu:///system list --name | tr -d '\n')" ] || { echo "une VM est allumée"; exit 1; }
W=$(mktemp -d -p "$R" rep-scan.XXXXXX); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT; mkdir "$W/bin" "$W/z" "$W/k"
VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv") REG=sc-stockage.poc.test:5000
M=$(find "$R" -path "*app-layout/blobs/sha256/$NI" 2> /dev/null | head -1); [ -s "$M" ] || { echo "manifeste de l'image neuve absent de l'hôte"; exit 1; }
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
cs() { (cd "$W" && COSIGN_PASSWORD='' mise -C "$PR" exec -- bash -c 'cd "$0" && exec cosign "$@"' "$W" "$@"); }

cat > "$W/bin/kubectl" <<'K'
#!/bin/bash
echo "kubectl $*" >> "$FAUX/appels"; [ ! -e "$FAUX/panne" ] || { echo "connexion refusée" >&2; exit 1; }
a=" $* "
case $a in
  *" get nodes "*) echo '{"items":[1,2,3]}' | jq '.items |= map({status:{conditions:[{type:"Ready",status:"True"}]}})' ;;
  *" get ds "*) echo '{"status":{"numberReady":3,"desiredNumberScheduled":3}}' ;;
  *" bao status "*) echo '{"sealed":false}' ;;
  *" get jobs "*) if [ -e "$FAUX/actif" ]; then echo '{"items":[{"status":{"active":1}}]}'; else echo '{"items":[]}'; fi ;;
  *" get pipelineruns"*) echo '{"items":[]}' ;;
  *" get cronjob "*) cat "$FAUX/k/cron.json" ;;
  *" create "*) f=${*: -1}; n=$(jq -r .metadata.name "$f"); case $a in *--dry-run=server*) echo "job.batch/$n" ;; *) cp "$f" "$FAUX/k/cree.json"; touch "$FAUX/publie"; echo "job.batch/$n created" ;; esac ;;
  *" get job "*) echo '{"status":{"conditions":[{"type":"Complete","status":"True"}]}}' ;;
  *" logs "*) cat "$FAUX/k/journal" ;;
  *) echo "appel imprévu" >&2; exit 1 ;;
esac
K
cat > "$W/bin/curl" <<'K'
#!/bin/bash
echo "curl $*" >> "$FAUX/appels"; [ ! -e "$FAUX/panne" ] || exit 7
u=${*: -1}; p=${u#*/v2/}
case $p in
  */referrers/*) if [ -e "$FAUX/publie" ]; then cat "$FAUX/z/referrers"; else echo '{"manifests":[]}'; fi ;;
  vulndb/grype/tags/list) printf '{"tags":["%s","2026-12-01"]}' "$(cat "$FAUX/z/base")" ;;
  builds/sample-app/manifests/*) cat "$FAUX/z/image" ;;
  builds/scan/sample-app/manifests/*) cat "$FAUX/z/manifeste" ;;
  builds/scan/sample-app/blobs/*) cat "$FAUX/z/bundle" ;;
  *) exit 22 ;;
esac
K
printf '#!/bin/sh\necho "ssh $*" >> "$FAUX/appels"\necho '"'"'{"data":{"alerts":[]}}'"'"'\n' > "$W/bin/ssh"; chmod 755 "$W"/bin/*
cp "$M" "$W/z/image"; date -u +%F > "$W/z/base"
cron() { # image visée ; comme plateforme.sh (ligne 1532), sans ttlSecondsAfterFinished
  git -C "$PR" show claude/focused-fermi-ul5y20:poc/bricks/07a-sbom-grype/politique/scan-job.yaml | sed -e "s#@NOM@#x#; s#@IMAGE@#$REG/builds/sample-app@sha256:$1#; s#@NOM_IMAGE@#sample-app#; s#@DEPOT@#$REG/builds/scan/sample-app#; s#@COMMIT@#6391fd437f26696847041be3226bbbf633f55a2f#; s#: @\([A-Z]*\)@#: \"\1\"#" \
    | /usr/bin/python3 -I -c 'import json, sys, yaml; print(json.dumps({"spec": {"schedule": "30 9 * * *", "jobTemplate": {"spec": {k: v for k, v in yaml.safe_load(sys.stdin)["spec"].items() if k != "ttlSecondsAfterFinished"}}}}))' > "$W/k/cron.json"; }
publie() { # entrées du scan de papier, puis KEV (true ou false) de la première : prédicat signé, manifeste, référents, journal
  local d kev=$1; shift
  printf '%s\n' "$@" | jq -R . | jq -s --argjson k "$kev" '{scannedAt: "2026-12-30T16:30:00.5Z", scanner: {db: {built: "2026-12-30T06:20:21Z"}}, malicious: [], vulnerabilities: (to_entries | map({id: .value, kev: ($k and .key == 0), package: "pkg:golang/github.com/go-chi/chi@v5.2.3#v5"}))}' > "$W/scan.json"
  cs attest-blob --key s.key --signing-config vide.json --predicate scan.json --type https://supply-chain.example/scan/v1 --bundle z/bundle --hash "$NI" --yes sample-app > "$W/cosign.log" 2>&1 || { tail -2 "$W/cosign.log"; exit 1; }
  jq -n --arg d "sha256:$(sha256sum < "$W/z/bundle" | cut -c1-64)" '{layers: [{digest: $d}]}' > "$W/z/manifeste"; d=sha256:$(sha256sum < "$W/z/manifeste" | cut -c1-64)
  jq -n --arg d "$d" '{manifests: [{digest: $d}]}' > "$W/z/referrers"
  { echo "VEX|0 énoncé(s) vérifié(s), 0 retenu(s), 0 rejeté(s)|$REG/builds/vex/sample-app|cosign code 1"; echo "SCAN|$REG/builds/sample-app@sha256:$NI, $# vulnérabilités, 0 KEV, 0 écartée(s) par un VEX, 1 s"; echo "PUBLIE|$REG/builds/scan/sample-app@$d, referrer de sha256:$NI"; } > "$W/k/journal"; }
jouer() { : > "$W/appels"; X=0; mise -C "$PR" exec -- env FAUX="$W" KUBECONFIG_ESSAI=/dev/null PAUSE_ESSAI=0 CLE_ESSAI="$W/s.pub" SORTIE_ESSAI="$W/sortie" "${@:2}" bash -c 'export PATH=$FAUX/bin:$PATH; exec bash "$0" $1' "$h/scan-ponctuel.sh" "$1" > "$W/s" 2>&1 < /dev/null || X=$?; }
neuf() { rm -r -f -- "$W/sortie" "$W/publie" "$W/k/cree.json" "$W/actif" "$W/panne"; cron "$VI"; date -u +%F > "$W/z/base"; }
crees() { grep '^kubectl .* create ' "$W/appels" | grep -vc -- '--dry-run=server'; }
ko() { grep '^KO' "$W/s" | cut -d: -f1 | sed 's/^KO  *//; s/ *$//' | paste -sd'|'; }
SIX=(GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3 GHSA-mqqf-5wvp-8fh8 GHSA-rjr7-jggh-pgcp GO-2026-5775 GO-2026-6824)
{
echo "# répétition de scan-ponctuel.sh, $(date -u +%FT%TZ), script $(sha256sum < "$h/scan-ponctuel.sh" | cut -c1-12)"
cs generate-key-pair --output-key-prefix s > /dev/null 2>&1; cs signing-config create --out vide.json > /dev/null 2>&1; publie false "${SIX[@]}"; P=(ACCORD=essai CILIUM_PRET="$(date -u -d '-20 min' +%FT%TZ)")
neuf; jouer scanner; attendu "sans accord : code, motif, appels" "$X $(grep -c '^ACCORD absent' "$W/s") $(wc -l < "$W/appels")" "2 1 0"
jouer scanner ACCORD=essai CILIUM_PRET="$(date -u +%FT%TZ)"; attendu "trop tôt : code, motif, appels" "$X $(grep -c 'moins de dix minutes' "$W/s") $(wc -l < "$W/appels")" "1 1 0"
touch "$W/panne"; jouer scanner "${P[@]}"; attendu "cluster absent : code, motif, contrôles conformes, créations" "$X $(grep -c "relevé en écart : rien n'est créé" "$W/s") $(grep -c '^OK' "$W/s") $(crees)" "1 1 0 0"; grep '^OK' "$W/s"
neuf; cron "$NI"; jouer scanner "${P[@]}"; attendu "CronJob sur une autre image : code, motif, créations" "$X $(ko) $(crees)" "1 CronJob|Job 0"
neuf; touch "$W/actif"; jouer scanner "${P[@]}"; attendu "scan déjà en cours : code, motif, créations" "$X $(ko) $(crees)" "1 Jobs de scan actifs, runs Tekton en cours 0"
neuf; date -u -d '-5 days' +%F > "$W/z/base"; jouer scanner "${P[@]}"; attendu "base de cinq jours : code, créations" "$X $(crees) $(grep -c '^KO   base Grype' "$W/s")" "1 0 1"
neuf; jouer scanner "${P[@]}"; sed 's/^/  /' "$W/s"; attendu "cas nominal : code, créations" "$X $(crees)" "0 1"
jq '.spec.template.spec.containers[0].image = "autre"' "$W/k/cree.json" > "$W/k/altere.json"
attendu "   témoin : une image de conteneur changée est vue" "$(diff <(jq -S '[.spec.jobTemplate.spec | .. | objects | .image? // empty] | sort' "$W/k/cron.json") <(jq -S '[.spec | .. | objects | .image? // empty] | sort' "$W/k/altere.json") > /dev/null && echo non || echo oui)" oui
attendu "   Job créé : lien de propriété, durée de vie, image des conteneurs inchangée" "$(jq -r '"\(.metadata.ownerReferences // "aucun") \(.spec.ttlSecondsAfterFinished)"' "$W/k/cree.json") $(diff <(jq -S '[.spec.jobTemplate.spec | .. | objects | .image? // empty] | sort' "$W/k/cron.json") <(jq -S '[.spec | .. | objects | .image? // empty] | sort' "$W/k/cree.json") > /dev/null && echo oui)" "aucun 3600 oui"
jouer controle; attendu "controle rejoué : code, créations" "$X $(crees)" "0 0"
jouer scanner "${P[@]}"; attendu "scanner rejoué : refus, créations" "$X $(grep -c 'existe déjà' "$W/s") $(crees)" "1 1 0"
neuf; publie false "${SIX[@]}" GO-2026-9999; jouer scanner "${P[@]}"; attendu "une entrée de plus : code, motif" "$X $(grep '^KO' "$W/s")" "1 KO   entrées en plus : GO-2026-9999 (attendu aucune)"
neuf; publie false "${SIX[@]:1}"; jouer scanner "${P[@]}"; attendu "une entrée de moins : code, motif" "$X $(grep '^KO' "$W/s")" "1 KO   entrées en moins : GHSA-3fxj-6jh8-hvhx (attendu aucune)"
neuf; publie true "${SIX[@]}"; jouer scanner "${P[@]}"; attendu "une KEV : code, motif" "$X $(ko)" "1 KEV, écartées par un VEX, malveillants"
neuf; publie false "${SIX[@]}"; jouer scanner "${P[@]}" CLE_ESSAI="$PR/poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem"; attendu "signé par une autre clé : code, écart" "$X $(grep -c '^KO .*signature du scanner : refusées' "$W/s")" "1 1"
jouer inconnue; attendu "étape inconnue : refus" "$X" 64
attendu "dossiers de travail restants" "$(find "$R" -maxdepth 1 -name 'scan-w.*' | wc -l)" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
