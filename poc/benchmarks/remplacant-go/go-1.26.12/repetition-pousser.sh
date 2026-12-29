#!/usr/bin/env bash
# Répétition de pousser-builder.sh sur un Zot jetable (127.0.0.1:5083) avec comptes : lecture anonyme, écriture au seul poc-ecriture
# (mot de passe fictif). Il reçoit d'abord l'image de build de Go 1.26.11, refaite ici,
# sous les étiquettes « a » et « b », comme voie-d.sh. Limite : pas de TLS, droits simplifiés.
# Usage (racine du dépôt) : bash <ce fichier> <journal>
set -uo pipefail
export LC_ALL=C; umask 022   # les modes entrent dans le digest
J=${1:?journal}; h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain
test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
B=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12 W=$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/rep-pousser
test ! -e "$W" || { echo "existe déjà : $W"; exit 1; }
O=$HOME/.cache/supply-chain-poc/outils BB=$HOME/.cache/supply-chain-poc/outils/busybox/bin/busybox
CR=$(mise -C "$PR" which crane) ZO=$(mise -C "$PR" which zot) H=127.0.0.1:5083 Z=127.0.0.1:5083/plateforme/builder-go-voie-d
mkdir -p "$W/data" "$W/doc" "$W/j" "$W/vide"
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
printf 'fictif-%s' "$RANDOM" > "$W/mdp"; printf 'faux' > "$W/mdp-faux"
printf 'poc-ecriture:%s\n' "$(mkpasswd -m bcrypt -R 5 -s < "$W/mdp")" > "$W/htpasswd"; grep -q '^poc-ecriture:\$2' "$W/htpasswd" || { echo "mkpasswd en échec"; exit 1; }
jq -n --arg d "$W/data" --arg h "$W/htpasswd" '{distSpecVersion: "1.1.1", storage: {rootDirectory: $d}, log: {level: "error"}, http: {address: "127.0.0.1", port: "5083",
  auth: {htpasswd: {path: $h}}, accessControl: {repositories: {"**": {anonymousPolicy: ["read"], policies: [{users: ["poc-ecriture"], actions: ["read", "create", "update"]}]}}}}}' > "$W/conf.json"
"$ZO" serve "$W/conf.json" > "$W/log" 2>&1 & pid=$!; trap 'kill $pid 2>/dev/null' EXIT
for _ in $(seq 1 30); do curl -fsS "http://$H/v2/" >/dev/null 2>&1 && break; sleep 1; done
printf '{"auths":{"%s":{"auth":"%s"}}}\n' "$H" "$(printf 'poc-ecriture:%s' "$(cat "$W/mdp")" | base64 -w0)" > "$W/doc/config.json"
jouer() { env REPETITION=1 Z_REP="$H" MDP_REP="${M:-$W/mdp}" ACCORD="répétition" PREDITS="${PRE:-$h/predits.tsv}" bash "$h/pousser-builder.sh" "$W/j/$1" > "$W/j/$1.out" 2>&1; CODE=$?; }
dig() { DOCKER_CONFIG=$W/vide "$CR" digest --insecure "$Z:$1" 2>/dev/null || echo absente; }
{
echo "# répétition de pousser-builder.sh, $(date -u +%FT%TZ), script $(sha256sum < "$h/pousser-builder.sh" | cut -c1-16)"
env -u ACCORD bash "$h/pousser-builder.sh" "$W/j/sans" > "$W/j/sans.out" 2>&1; attendu "sans accord : refus" "$? $(grep -c 'accord du propriétaire requis' "$W/j/sans.out")" "1 1"
PREDITS=/dev/null ACCORD=x bash "$h/pousser-builder.sh" "$W/j/pre" > "$W/j/pre.out" 2>&1; attendu "PREDITS hors répétition : refus" "$? $(cat "$W/j/pre.out")" "1 PREDITS : répétition seulement"
jouer vide; attendu "Zot sans l'image de build de Go 1.26.11 : arrêt" "$CODE $(grep -c '^KO   image de build de Go 1.26.11 présente' "$W/j/vide") $(grep -c '^RIEN POUSSÉ' "$W/j/vide")" "1 1 1"
r=$W/v/racine; mkdir -p "$r/bin" "$r/usr/local" "$r/tmp"; install -m 0755 "$BB" "$r/bin/busybox"
for a in $("$BB" --list); do [ "$a" = busybox ] || ln -s busybox "$r/bin/$a"; done
cp -a "$O/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64" "$r/usr/local/go"; chmod -R u+w "$r/usr/local/go"; chmod 1777 "$r/tmp"
tar --sort=name --format=posix --pax-option=exthdr.name=%d/PaxHeaders/%f,delete=atime,delete=ctime --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$r" -cf "$W/v.tar" bin tmp usr
export DOCKER_CONFIG=$W/doc
"$CR" append --insecure --oci-empty-base -f "$W/v.tar" -t "$Z:a" >/dev/null 2>&1
"$CR" mutate --insecure "$Z:a" --set-platform linux/amd64 -t "$Z:a" -e PATH=/usr/local/go/bin:/bin -e HOME=/tmp -e CGO_ENABLED=0 -e GOTOOLCHAIN=local -e GOFLAGS=-mod=readonly -e GOSUMDB=off >/dev/null 2>&1
"$CR" tag --insecure "$Z:a" b >/dev/null 2>&1; unset DOCKER_CONFIG; V=$(dig a); attendu "départ : 1.26.11 dans le Zot jetable" "${V:0:15}" sha256:8c11e856
echo "## refus"
sed 's/^image_de_build\t...../image_de_build\t00000/' "$h/predits.tsv" > "$W/pre.tsv"; PRE=$W/pre.tsv; jouer predit; unset PRE
attendu "digest prédit différent : arrêt, rien poussé" "$CODE $(grep -c '^RIEN POUSSÉ' "$W/j/predit") $(dig go1.26.12)" "1 1 absente"
M=$W/mdp-faux; jouer mdp; unset M; attendu "mauvais mot de passe : échec dit, rien dans Zot" "$CODE $(grep -c '^KO   poussée' "$W/j/mdp") $(dig go1.26.12)" "1 1 absente"
echo "## sain"; jouer sain; sed 's/^/  /' "$W/j/sain"; attendu "sain" "$CODE" 0
echo "## refus après coup"; jouer deux; attendu "étiquette déjà prise : arrêt" "$CODE $(grep -c '^KO   étiquette go1.26.12 absente avant' "$W/j/deux") $(grep -c '^RIEN POUSSÉ' "$W/j/deux")" "1 1 1"
attendu "à la fin : les anciennes étiquettes intactes" "$(DOCKER_CONFIG=$W/vide "$CR" ls --insecure "$Z" | sort | tr '\n' ' ')$(dig a) $(dig b)" "a b go1.26.12 $V $V"
attendu "mot de passe absent des journaux" "$(grep -rlF -e "$(cat "$W/mdp")" -e "$(printf 'poc-ecriture:%s' "$(cat "$W/mdp")" | base64 -w0)" "$W/j" | wc -l)" 0
attendu "dossier de travail effacé" "$(test -e "$B/pousser-builder" && echo non || echo oui)" oui
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
kill $pid; chmod -R u+w "$W"; rm -r -f --one-file-system -- "${W:?}"; sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
