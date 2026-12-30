#!/usr/bin/env bash
# Répétition de basculer-scan.sh, VM éteintes (B-1 à B-3, B-5). Faux kubectl, curl, ssh, sudo et systemctl : cluster, Zot et sc-stockage de papier.
# Vrais : la spec du CronJob en service (lue le 30/12), jq, cosign (clé jetable), la forme du drop-in de s6a.sh. entrees-scan.sh est remplacé par un bouchon.
# Non exercés : admission réelle, base du jour, OpenBao, écriture dans Zot, sudo et systemd réels, entrees-scan.sh. Usage : bash <ce fichier> <journal neuf>
set -uo pipefail; export LC_ALL=C
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain R=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12
[ -z "$(virsh -c qemu:///system list --name | grep -v -x sc-replay | tr -d '\n')" ] || { echo "une VM du cluster est allumée"; exit 1; }
W=$(mktemp -d -p "$R" rep-bascule.XXXXXX); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT; mkdir -p "$W"/{bin,z,k,journaux,bouchon/poc/bricks/07a-sbom-grype}; U=etc/systemd/system
VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv") REG=sc-stockage.poc.test:5000
DEB=17cc214b1e0f956962e8d2f45f2abeaf416845469261bdb8a25da30a59e933f6 AVANT=2026-12-29T17:28:44Z NEUF=2026-12-31T16:30:01Z; N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
cs() { COSIGN_PASSWORD='' mise -C "$PR" exec -- bash -c 'cd "$0" && exec cosign "$@"' "$W" "$@"; }
cat > "$W/bin/kubectl" <<'K'
#!/bin/bash
echo "kubectl $*" >> "$FAUX/appels"; a=" $* "; f=${*: -1}
case $a in
  *" get nodes "*) echo '{"items":[1,2,3]}' | jq '.items |= map({status:{conditions:[{type:"Ready",status:"True"}]}})' ;;
  *" bao status "*) echo '{"sealed":false}' ;;
  *" get jobs "*) if [ -e "$FAUX/actif" ]; then echo '{"items":[{"status":{"active":1}}]}'; else echo '{"items":[]}'; fi ;;
  *" get pipelineruns"*) echo '{"items":[]}' ;;
  *" get cronjob "*) cat "$FAUX/k/cron.json" ;;
  *" replace --dry-run=server "*) echo cronjob.batch/scan-sample-app ;;
  *" replace "*) v=$(jq -r '.metadata.resourceVersion // "-"' "$f"); [ "$v" = - ] || [ "$v" = "$(jq -r .metadata.resourceVersion "$FAUX/k/cron.json")" ] || { echo "conflit de version" >&2; exit 1; }
     r=$(($(jq -r .metadata.resourceVersion "$FAUX/k/cron.json") + 1)); jq --arg r "$r" '.metadata.resourceVersion = $r' "$f" > "$FAUX/k/n" && mv "$FAUX/k/n" "$FAUX/k/cron.json" ;;
  *" create job "*) touch "$FAUX/publie" ;;
  *" get job "*) echo '{"status":{"conditions":[{"type":"Complete","status":"True"}]}}' ;;
  *" logs "*) cat "$FAUX/k/journal" ;;
  *) echo "appel imprévu : $*" >&2; exit 1 ;;
esac
K
cat > "$W/bin/curl" <<'K'
#!/bin/bash
u=${*: -1}; p=${u#*/v2/}
case $p in
  builds/scan/sample-app/referrers/sha256:96f*) if [ -e "$FAUX/publie" ]; then cat "$FAUX/z/neufs"; else echo '{"manifests":[]}'; fi ;;
  builds/scan/sample-app/referrers/*) cat "$FAUX/z/anciens" ;;
  builds/vex/sample-app/referrers/*) cat "$FAUX/z/vex" ;;
  vulndb/grype/tags/list) printf '{"tags":["%s"]}' "$(date -u +%F)" ;;
  builds/scan/sample-app/manifests/*) cat "$FAUX/z/manifeste" ;;
  builds/scan/sample-app/blobs/*) cat "$FAUX/z/bundle" ;;
  *) exit 22 ;;
esac
K
cat > "$W/bin/ssh" <<'K'
#!/bin/bash
c=${*: -1}; echo "ssh $c" >> "$FAUX/appels"; V=$FAUX/vm; r() { sed "s#/etc/#$V/etc/#g; s#/tmp/basculer#$V/tmp/basculer#g"; }
if [ "$c" = 'sudo bash -s' ]; then r | bash; else bash -c "$(r <<< "$c")"; fi
K
cat > "$W/bin/systemctl" <<'K'
#!/bin/bash
echo "systemctl $*" >> "$FAUX/appels"; V=$FAUX/vm; P=$V/etc/fichiers-metriques/fraicheur-scan.prom
case "$*" in
  *Environment*fraicheur-scan*) sed -n 's/^Environment=//p' "$V/etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf" | sed 's/^/DIGEST=x /' ;;
  *Environment*entrees-scan*) sed -n 's/^Environment=//p' "$V/etc/systemd/system/entrees-scan.service" ;;
  *Result*) echo success ;; "is-active "*) echo active ;; daemon-reload) ;;
  "start fraicheur-scan.service") if grep -q 'sample-app@sha256:96f' "$V/etc/systemd/system/fraicheur-scan.service.d/s6a-deb.conf"; then d=$NEUF; else d=$AVANT; fi; printf 'scan_dernier_referrer_timestamp_seconds{depot="builds/scan/sample-app"} %s.0\n' "$(date -u -d "$d" +%s)" > "$P" ;;
  *) exit 1 ;;
esac
K
cat > "$W/bin/git" <<'K'
#!/bin/bash
case " $* " in *" archive "*) echo "git archive" >> "$FAUX/appels"; tar -c -C "$FAUX/bouchon" poc ;; *) exec /usr/bin/git "$@" ;; esac
K
printf '#!/bin/bash\nexec "$@"\n' > "$W/bin/sudo"; chmod 755 "$W"/bin/*
cat > "$W/bouchon/poc/bricks/07a-sbom-grype/entrees-scan.sh" <<'K'
echo "bouchon $1" >> "$FAUX/appels"; S=$FAUX/vm/etc/systemd/system; [ "$1" = verif ] && { [ ! -e "$FAUX/verif-ko" ] || { echo "KO   séries différentes"; exit 1; }; echo "OK   verif"; exit 0; }
sed -n 's/^Environment=/Environment=REG=x /p' "$S/fraicheur-scan.service.d/s6a-deb.conf" > "$S/entrees-scan.service"; echo "OK   pose"
K
ref() { jq -n --arg d "$1" --arg t "$2" --arg c "$3" '{manifests: [{digest: $d, annotations: {"dev.sigstore.bundle.predicateType": $t, "org.opencontainers.image.created": $c}}]}'; }
publie() { # énoncés retenus, entrées… : prédicat signé, référent, journal ; les cinq premières entrées sont écartées si un VEX est retenu
  local d r=$1 e; shift; printf '%s\n' "$@" | jq -R . | jq -s --argjson r "$r" '{scannedAt: "2026-12-31T16:29:55Z", vulnerabilities: (to_entries | map({id: .value, kev: false} + (if $r > 0 and .key < 5 then {vex: {status: "not_affected"}} else {} end)))}' > "$W/scan.json"; e=$(jq '[.vulnerabilities[] | select(.vex)] | length' "$W/scan.json")
  cs attest-blob --key s.key --signing-config vide.json --predicate scan.json --type https://supply-chain.example/scan/v1 --bundle z/bundle --hash "$NI" --yes sample-app > "$W/cosign.log" 2>&1 || tail -2 "$W/cosign.log"
  jq -n --arg d "sha256:$(sha256sum < "$W/z/bundle" | cut -c1-64)" '{layers: [{digest: $d}]}' > "$W/z/manifeste"; d=sha256:$(sha256sum < "$W/z/manifeste" | cut -c1-64); ref "$d" https://supply-chain.example/scan/v1 $NEUF > "$W/z/neufs"
  { echo "jeton caché, ligne hors filtre"; echo "BASE|2026-12-31"; echo "VEX|$r énoncé(s) vérifié(s), $r retenu(s), 0 rejeté(s)|$REG/builds/vex/sample-app|cosign code 0"; echo "SCAN|$REG/builds/sample-app@sha256:$NI, $# vulnérabilités, 0 KEV, $e écartée(s) par un VEX, 2 s"; echo "PUBLIE|$REG/builds/scan/sample-app@$d, referrer de sha256:$NI"; } > "$W/k/journal"; }
neuf() { rm -r -f -- "$W/sortie" "$W/publie" "$W/actif" "$W/verif-ko" "$W/vm"; mkdir -p "$W/vm/$U/fraicheur-scan.service.d" "$W/vm/etc/fichiers-metriques" "$W/vm/tmp"
  jq '{apiVersion: "batch/v1", kind: "CronJob", metadata: {name: "scan-sample-app", namespace: "scan", resourceVersion: "7", uid: "u"}, spec: .}' "$R/scan/cron.json" > "$W/k/cron.json"
  printf '# Brique 06, S6a\n[Service]\nEnvironment="SCANS=builds/scan/sample-app@sha256:%s builds/scan/sample-app-deb@sha256:%s"\n' "$VI" "$DEB" > "$W/vm/$U/fraicheur-scan.service.d/s6a-deb.conf"
  sed -n 's/^Environment=/Environment=REG=x /p' "$W/vm/$U/fraicheur-scan.service.d/s6a-deb.conf" > "$W/vm/$U/entrees-scan.service"; ref sha256:a https://supply-chain.example/scan/v1 $AVANT > "$W/z/anciens"; ref sha256:b https://openvex.dev/ns/v0.2.0 2026-12-30T20:52:30Z > "$W/z/vex"; }
jouer() { : > "$W/appels"; X=0; mise -C "$PR" exec -- env FAUX="$W" NEUF=$NEUF AVANT=$AVANT KUBECONFIG_ESSAI=/dev/null PAUSE_ESSAI=0 CLE_ESSAI="$W/s.pub" SORTIE_ESSAI="$W/sortie" JOURNAUX_ESSAI="$W/journaux" "${@:2}" bash -c 'export PATH=$FAUX/bin:$PATH; exec bash "$0" $1' "$h/basculer-scan.sh" "$1" > "$W/s" 2>&1 < /dev/null || X=$?; }
ecrits() { grep -c -E '^kubectl .* (replace -f|create job)|^ssh sudo|^ssh if ' "$W/appels"; }
ko() { grep '^KO' "$W/s" | cut -d: -f1 | sed 's/^KO  *//; s/ *$//' | paste -sd'|'; }
etat() { { jq -S .spec "$W/k/cron.json"; cat "$W/vm/$U/fraicheur-scan.service.d/s6a-deb.conf" "$W/vm/$U/entrees-scan.service"; } | sha256sum | cut -c1-16; }
SIX=(GHSA-3fxj-6jh8-hvhx GHSA-j6qf-3m9c-vwj3 GHSA-mqqf-5wvp-8fh8 GHSA-rjr7-jggh-pgcp GO-2026-5775 GO-2026-6824)
{
echo "# répétition de basculer-scan.sh, $(date -u +%FT%TZ), script $(sha256sum < "$h/basculer-scan.sh" | cut -c1-12)"
cs generate-key-pair --output-key-prefix s > /dev/null 2>&1; cs signing-config create --out vide.json > /dev/null 2>&1; publie 1 "${SIX[@]}"; P=(ACCORD=essai CILIUM_PRET="$(date -u -d '-20 min' +%FT%TZ)"); neuf; E0=$(etat)
for e in cible fraicheur entrees retour; do jouer $e; attendu "$e sans accord : code, motif, appels" "$X $(grep -c '^ACCORD absent' "$W/s") $(wc -l < "$W/appels")" "2 1 0"; done
jouer cible ACCORD=essai CILIUM_PRET="$(date -u +%FT%TZ)"; attendu "cible trop tôt : code, motif, écritures" "$X $(grep -c 'moins de dix minutes' "$W/s") $(ecrits)" "1 1 0"
jouer fraicheur "${P[@]}"; attendu "fraicheur avant cible : code, motif, écritures" "$X $(grep -c 'étape « cible » non faite' "$W/s") $(ecrits)" "1 1 0"
touch "$W/actif"; jouer cible "${P[@]}"; attendu "scan en cours : code, motif, écritures" "$X $(ko) $(ecrits)" "1 Jobs de scan actifs, runs Tekton en cours 0"
neuf; echo '{"manifests":[]}' > "$W/z/vex"; jouer cible "${P[@]}"; attendu "VEX absent : code, motif, écritures" "$X $(ko) $(ecrits)" "1 VEX publiés pour l'image neuve 0"
neuf; sed -i "s/$VI/$DEB/g" "$W/k/cron.json"; jouer cible "${P[@]}"; attendu "CronJob sur une autre image : code, écritures" "$X $(ecrits)" "1 0"
neuf; sed -i "s/$DEB/$VI/" "$W/vm/$U/entrees-scan.service"; jouer cible "${P[@]}"; attendu "unité inattendue : code, motif, écritures" "$X $(ko) $(ecrits)" "1 entrees-scan, SCANS en place 0"
neuf; jouer releve; attendu "releve seul : code, écritures" "$X $(ecrits)" "0 0"
echo "## parcours complet"; for e in cible fraicheur entrees; do jouer $e "${P[@]}"; sed 's/^/  /' "$W/s"; attendu "$e : code" "$X" 0; done
attendu "digests d'avant restants dans le CronJob et les deux unités" "$(cat "$W/k/cron.json" "$W/vm/$U/fraicheur-scan.service.d/s6a-deb.conf" "$W/vm/$U/entrees-scan.service" | grep -c "$VI")" 0
jouer cible "${P[@]}"; attendu "cible rejouée : refus, écritures" "$X $(grep -c 'existe déjà' "$W/s") $(ecrits)" "1 1 0"
jouer "retour entrees" "${P[@]}"; attendu "retour puis entrees : code, état de départ retrouvé" "$X $([ "$(etat)" = "$E0" ] && echo oui || echo non)" "0 oui"
echo "## écarts au scan"; neuf; publie 0 "${SIX[@]}"; jouer cible "${P[@]}"; attendu "VEX non retenu : code, motifs" "$X $(ko)" "1 VEX vérifiés, retenus, rejetés ; replis|entrées, KEV, écartées|entrées sans VEX"
jouer retour "${P[@]}"; attendu "   retour après cet écart : code, état de départ" "$X $([ "$(etat)" = "$E0" ] && echo oui || echo non)" "0 oui"
neuf; publie 1 "${SIX[@]}" GO-2026-9999; jouer cible "${P[@]}"; attendu "une entrée de plus : code, nommée" "$X $(grep -c '^KO   entrées sans VEX : GO-2026-6824 GO-2026-9999' "$W/s")" "1 1"
neuf; publie 1 "${SIX[@]}"; jouer cible "${P[@]}" CLE_ESSAI="$PR/poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem"; attendu "autre clé : code, motif" "$X $(ko)" "1 scan"
neuf; jouer "cible fraicheur" "${P[@]}"; touch "$W/verif-ko"; jouer entrees "${P[@]}"; attendu "verif en écart : code, vu" "$X $(grep -c '^KO   entrees-scan.sh verif' "$W/s")" "1 1"
attendu "journaux : cible, nombre ; dernier = sortie" "$(ls "$W/journaux" | grep -c -E '^bascule-scan-cible(-[0-9]+)?\.log$') $(jouer releve; cmp -s "$W/s" "$(ls -t "$W"/journaux/bascule-scan-releve* | head -1)" && echo oui || echo non)" "11 oui"
attendu "étape inconnue" "$(jouer inconnue; echo $X)" 64; attendu "dossiers de travail restants" "$(find "$R" -maxdepth 1 -name 'bascule-w.*' | wc -l)" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"; grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
