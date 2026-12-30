#!/usr/bin/env bash
# Répétition de signer-taches.sh, pousser-taches.sh et correctif-liste.py : clé jetable, Zot jetable à comptes (127.0.0.1:5083, TLS non
# exercé) qui contient les trois bundles en service sous j7. Rien n'est lu sous un dossier secrets.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C; umask 022
J=${1:?journal}; h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
W=$(mktemp -d -p "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12" rep-taches.XXXXXX); H=127.0.0.1:5083 B=poc/bricks/08-trust-plane
TKN=$(mise -C "$PR" which tkn) CR=$(mise -C "$PR" which crane) ZO=$(mise -C "$PR" which zot)
mkdir -p "$W/data" "$W/doc" "$W/vide" "$W/j"; pid=; trap '[ -z "$pid" ] || kill $pid 2>/dev/null; rm -r -f --one-file-system -- "${W:?}"' EXIT
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
cle() { openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "$W/$1.key" 2>/dev/null; openssl pkey -in "$W/$1.key" -pubout -out "$W/$1.pub"; }
cle bonne; cle autre
printf 'fictif-%s' "$RANDOM" > "$W/mdp"; printf faux > "$W/mdp-faux"
printf 'poc-ecriture:%s\n' "$(mkpasswd -m bcrypt -R 5 -s < "$W/mdp")" > "$W/htpasswd"
jq -n --arg d "$W/data" --arg h "$W/htpasswd" '{distSpecVersion: "1.1.1", storage: {rootDirectory: $d}, log: {level: "error"}, http: {address: "127.0.0.1", port: "5083", compat: ["docker2s2"],
  auth: {htpasswd: {path: $h}}, accessControl: {repositories: {"**": {anonymousPolicy: ["read"], policies: [{users: ["poc-ecriture"], actions: ["read", "create", "update"]}]}}}}}' > "$W/conf.json"
"$ZO" serve "$W/conf.json" > "$W/log" 2>&1 & pid=$!
for _ in $(seq 1 30); do curl -fsS "http://$H/v2/" >/dev/null 2>&1 && break; sleep 1; done
printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$H" "$(printf 'poc-ecriture:%s' "$(cat "$W/mdp")" | base64 -w0)" > "$W/doc/config.json"
signer() { local n=$1; shift; env REPETITION=1 CLE_REP="$W/bonne.key" PUB_REP="$W/bonne.pub" ACCORD=répétition "$@" bash "$h/signer-taches.sh" "$W/$n" "$W/j/s-$n" > "$W/j/s-$n.out" 2>&1; X=$?; }
pousser() { local n=$1 e=$2; shift 2; env REPETITION=1 Z_REP=$H MDP_REP="$W/mdp" PUB_REP="$W/bonne.pub" ACCORD=répétition "$@" bash "$h/pousser-taches.sh" "$e" "$W/j/p-$n" > "$W/j/p-$n.out" 2>&1; X=$?; }
neufs() { local d n=0; for d in tekton/tasks/construire-image tekton/tasks/publier-essai tekton/pipelines/sample-app; do DOCKER_CONFIG=$W/vide "$CR" ls --insecure "$H/$d" 2>/dev/null | grep -qx go1.26.12 && n=$((n + 1)); done; echo $n; }
corriger() { python3 -I "$h/correctif-liste.py" "$@" > "$W/c.out" 2>&1; X=$?; }
{
echo "# répétition de l'étape I4, $(date -u +%FT%TZ), signer $(sha256sum < "$h/signer-taches.sh" | cut -c1-12), pousser $(sha256sum < "$h/pousser-taches.sh" | cut -c1-12), correctif $(sha256sum < "$h/correctif-liste.py" | cut -c1-12)"
echo "## signature"
env -u ACCORD bash "$h/signer-taches.sh" "$W/x" "$W/j/x" > "$W/x.out" 2>&1; attendu "sans accord : refus" "$? $(grep -c 'accord du propriétaire requis' "$W/x.out")" "1 1"
signer reelle CLE_REP="$HOME/.cache/supply-chain-poc/08/secrets/taches.key"; attendu "répétition avec la vraie clé : refus" "$X $(cat "$W/j/s-reelle.out")" "1 répétition : clé jetable seulement"
signer mauvaise CLE_REP="$W/autre.key"; attendu "signée par une autre clé : rien écrit" "$X $(grep -c '^KO   construire-image : signature, clé publique : refusée' "$W/j/s-mauvaise") $(grep -c '^RIEN ÉCRIT' "$W/j/s-mauvaise") $(test -e "$W/mauvaise" && echo sortie || echo rien)" "1 1 1 rien"
signer saine; sed 's/^/  /' "$W/j/s-saine"; attendu "saine" "$X $(ls "$W/saine" | wc -l)" "0 4"
signer saine; attendu "sortie déjà là : refus" "$X $(grep -c 'existe déjà' "$W/j/s-saine.out")" "1 1"
echo "## poussée"
pousser vide "$W/saine"; attendu "dépôts absents de Zot : arrêt" "$X $(grep -c '^KO   .*dépôt déjà présent' "$W/j/p-vide") $(grep -c '^RIEN POUSSÉ' "$W/j/p-vide")" "1 3 1"
git show "$REF:$B/politique/taches/construire-image.signee.yaml" > "$W/v1"; git show "$REF:$B/politique/taches/publier-essai.signee.yaml" > "$W/v2"; cp "$HOME/.cache/supply-chain-poc/08/travail/construction/sample-app-signee.yaml" "$W/v3"
export DOCKER_CONFIG=$W/doc; i=0; for d in tekton/tasks/construire-image tekton/tasks/publier-essai tekton/pipelines/sample-app; do i=$((i + 1)); "$TKN" bundle push "$H/$d:j7" -f "$W/v$i" > /dev/null 2>&1 < /dev/null; done; unset DOCKER_CONFIG
cp -r "$W/saine" "$W/touchee"; echo '# ' >> "$W/touchee/publier-essai.signee.yaml"
pousser touchee "$W/touchee"; attendu "fichier modifié après signature : rien poussé" "$X $(grep -c '^KO   publier-essai : fichier signé intact' "$W/j/p-touchee") $(neufs)" "1 1 0"
pousser cle "$W/saine" PUB_REP="$W/autre.pub"; attendu "autre clé publique : rien poussé" "$X $(grep -c '^KO   .*signature, clé publique' "$W/j/p-cle") $(neufs)" "1 3 0"
pousser mdp "$W/saine" MDP_REP="$W/mdp-faux"; attendu "mauvais mot de passe : arrêt au premier, rien dans Zot" "$X $(grep -c '^KO   construire-image : poussée' "$W/j/p-mdp") $(grep -c '^ARRÊT avant sample-app' "$W/j/p-mdp") $(neufs)" "1 1 1 0"
pousser saine "$W/saine"; sed 's/^/  /' "$W/j/p-saine"; attendu "saine : deux bundles, publier-essai non poussée" "$X $(neufs) $(DOCKER_CONFIG=$W/vide "$CR" ls --insecure "$H/tekton/tasks/publier-essai" | paste -sd" ")" "0 2 j7"
pousser deux "$W/saine"; attendu "étiquettes déjà prises : arrêt" "$X $(grep -c '^KO   .*étiquette go1.26.12 absente' "$W/j/p-deux") $(grep -c '^RIEN POUSSÉ' "$W/j/p-deux")" "1 2 1"
echo "## correctif de la liste"
for c in "construire-image 1" "publier-essai 1" "construire-image+publier-essai 2"; do o=${c% *}
  corriger "$W/saine" "$REF" "Accord fictif." "$W/$o.patch" ${o//+/ }; sed 's/^/  /' "$W/c.out"
  attendu "$o : code, références ajoutées, fichiers, lignes retirées de la liste" "$X $(grep -c '^+    - ref: ' "$W/$o.patch") $(grep -c '^+++ ' "$W/$o.patch") $(awk '/^--- /{f = /taches.yml/} f && /^-[^-]/' "$W/$o.patch" | wc -l)" "0 ${c#* } $((${c#* } + 1)) 0"
done
attendu "construire-image seule : publier-essai non touchée" "$(grep -c '^[-+].*publier-essai' "$W/construire-image.patch")" 0
corriger "$W/saine" "$REF" "Accord fictif." "$W/x.patch" sample-app; attendu "objet inconnu : refus" "$X $(grep -c '^ARRÊT : objets' "$W/c.out") $(test -e "$W/x.patch" && echo écrit || echo rien)" "1 1 rien"
corriger "$W/touchee" "$REF" "Accord fictif." "$W/x.patch" publier-essai; attendu "fichier modifié : refus" "$X $(grep -c 'fichier signé modifié' "$W/c.out") $(test -e "$W/x.patch" && echo écrit || echo rien)" "1 1 rien"
corriger "$W/saine" "$REF" "" "$W/x.patch" construire-image; attendu "sans accord : refus" "$X $(grep -c '^ARRÊT : accord' "$W/c.out") $(test -e "$W/x.patch" && echo écrit || echo rien)" "1 1 rien"
echo "## à la fin"
attendu "mot de passe absent des journaux" "$(grep -rlF -e "$(cat "$W/mdp")" "$W/j" | wc -l)" 0
attendu "clé absente des journaux et de la sortie" "$(grep -rl 'PRIVATE KEY' "$W/j" "$W/saine" | wc -l)" 0
attendu "dossiers de travail effacés" "$(find "$(dirname "$W")" -maxdepth 1 \( -name 'signer.*' -o -name 'pousser.*' \) | wc -l)" 0
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
