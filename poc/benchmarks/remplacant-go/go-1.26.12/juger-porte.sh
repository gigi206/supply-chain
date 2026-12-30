#!/usr/bin/env bash
# Passage à Go 1.26.12, C-7 : ce que dirait la porte (ec validate image, politique et règles du Job) de l'image neuve et de celle en service, avec
# la liste revue posée dans le cluster et avec celle du dépôt. LECTURE SEULE : ConfigMap porte, Zot en anonyme. Ne pose rien, n'émet aucune VSA ;
# le scan et les VEX ne sont pas jugés ici. Recopie de politique et juger (banc/publication_cluster.sh) ; bibliothèque lue dans un dépôt local.
# Usage : mise -C <principale> exec -- bash <chemin absolu> <journal neuf>
set -uo pipefail
export LC_ALL=C KUBECONFIG=$HOME/.kube/supply-chain-poc.yaml; umask 077
J=${1:?journal}; test ! -e "$J" || { echo "existe déjà : $J"; exit 1; }
h=$(cd "$(dirname "$0")" && pwd); PR=/home/gigi/Documents/git/github/gigi206/supply-chain REF=claude/focused-fermi-ul5y20 B=poc/bricks/08-trust-plane
CPOL=$HOME/.cache/supply-chain-poc/16/u24-q-cpol/depot CA=$HOME/.cache/supply-chain-poc/08/pki/ca-poc.crt REG=sc-stockage.poc.test:5000
COMMIT=6391fd437f26696847041be3226bbbf633f55a2f GIT=https://sc-stockage.poc.test:3000/workspace/sample-app.git
VI=f5e6bcb0e0fb4c88608f5d6148b2825c970184537b2a0f622fead335cfe7e7c7 NI=$(awk -F'\t' '$1 == "image" {print $2}' "$h/predits.tsv")
W=$(mktemp -d "$HOME/.cache/supply-chain-argo-l3/remplacant-go/go-1.26.12/juger.XXXXXX"); trap 'rm -r -f --one-file-system -- "${W:?}"' EXIT
N=0 KO=0
attendu() { N=$((N + 1)); if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; else echo "KO   $1 : $2 (attendu $3)"; KO=$((KO + 1)); fi; }
cm() { kubectl --request-timeout=20s get cm -n porte porte -o json < /dev/null | jq -j --arg c "$1" '.data[$c]'; }
juger() { # digest liste [commit] : refus (codes), ou « aucun refus » si les règles attendues ont été évaluées
  local s=$W/ec.json; rm -f -- "$s"
  timeout 280 unshare -rm sh -c 'mount --bind "$1" /etc/hosts && shift && exec "$@"' sh "$W/hosts" env HOME="$W/home" DOCKER_CONFIG="$W/anonyme" SSL_CERT_FILE="$CA" SIGSTORE_REKOR_PUBLIC_KEY="$W/chains.pub" \
    ec validate image --images "$(jq -nc --arg i "$REG/builds/sample-app@sha256:$1" --arg u "$GIT" --arg r "${3:-$COMMIT}" '{components: [{name: "sample-app", containerImage: $i, source: {git: {url: $u, revision: $r}}}]}')" \
    --public-key "$W/chains.pub" --policy "$W/$2/policy.yaml" --ignore-rekor --info --show-successes --output "json=$s" --strict=false < /dev/null > "$W/ec.out" 2> "$W/ec.err"
  [ -s "$s" ] || { echo "ec sans verdict : $(tail -1 "$W/ec.err" | cut -c1-200)"; return; }
  jq -r '.components | if length != 1 then "composants : \(length)" else .[0] | if (.violations // []) != [] then [.violations[].metadata.code] | unique | join(" ")
    elif .success and ((.successes // []) | map(.metadata.code) | (index("trusted_task.trusted") and index("porte.fermeture_plateforme") and index("porte.image_signature"))) then "aucun refus" else "évaluation incomplète" end end' "$s"; }
{
C=$(git -C "$PR" rev-parse --verify "$REF^{commit}")
echo "# porte jouée depuis l'hôte, $(date -u +%FT%TZ), $(git -C "$h" rev-parse --short=8 HEAD), principale ${C:0:8}, ec $(ec version 2> /dev/null | sed -n 's/^Version *//p')"
mkdir "$W/anonyme" "$W/home" "$W/biblio"; echo '{}' > "$W/anonyme/config.json"; printf '192.168.161.13 sc-stockage.poc.test\n127.0.0.1 localhost\n' > "$W/hosts"
arbre=$(git -C "$PR" show "$C:$B/politique.sh" | sed -n 's/^CPOL_ARBRE=\([0-9a-f]\{40\}\).*/\1/p'); git -C "$CPOL" archive "$arbre" policy/release policy/lib | tar -x -C "$W/biblio"; find "$W/biblio" -name '*_test.rego' -delete
for x in policy.yaml porte.rego; do cm $x > "$W/$x"; attendu "$x : cluster = dépôt" "$(git -C "$PR" show "$C:$B/politique/porte/$x" | cmp -s - "$W/$x" && echo oui || echo non)" oui; done; cm chains.pub > "$W/chains.pub"
for l in cluster depot; do mkdir -p "$W/$l/regles" "$W/$l/donnees"; cp "$W/porte.rego" "$W/$l/regles/"; sed "s#/politique/policy/#$W/biblio/policy/#; s#/etc/porte/#$W/$l/#" "$W/policy.yaml" > "$W/$l/policy.yaml"; done
cm taches.yml > "$W/cluster/donnees/taches.yml"; git -C "$PR" show "$C:$B/politique/porte/taches.yml" > "$W/depot/donnees/taches.yml"
for l in cluster depot; do echo "     liste $l : $(sha256sum < "$W/$l/donnees/taches.yml" | cut -c1-8), $(grep -c '^    - ref: ' "$W/$l/donnees/taches.yml") références"; done
echo "     ajoutées dans le dépôt : $(diff "$W/cluster/donnees/taches.yml" "$W/depot/donnees/taches.yml" | sed -n 's/^> *- ref: sha256:\(.\{8\}\).*/\1/p' | paste -sd' ') ; retirées : $(diff "$W/cluster/donnees/taches.yml" "$W/depot/donnees/taches.yml" | grep -c '^< *- ref:')"
for l in cluster depot; do attendu "témoin, image en service ${VI:0:8}, liste $l" "$(juger "$VI" $l)" "aucun refus"; done
attendu "témoin, autre commit annoncé : refusé" "$(juger "$VI" depot 0000000000000000000000000000000000000000 | sed 's/^aucun refus$/admis/; t; s/.*/refusé/')" refusé
# LISTE_POSEE=non : attendu d'avant la pose du 30/12/2026, 16:44Z (seul refus : la tâche construire-image absente de la liste du cluster)
[ "${LISTE_POSEE:-oui}" = oui ] && { attendu "liste du cluster = liste du dépôt" "$(cmp -s "$W/cluster/donnees/taches.yml" "$W/depot/donnees/taches.yml" && echo oui || echo non)" oui; a="aucun refus"; } || a=trusted_task.trusted
attendu "image neuve ${NI:0:8}, liste du cluster" "$(juger "$NI" cluster)" "$a"
jq -r '.components[0].violations[]?.msg' "$W/ec.json" 2> /dev/null | cut -c1-260 | sed 's/^/     /'
attendu "image neuve ${NI:0:8}, liste du dépôt" "$(juger "$NI" depot)" "aucun refus"
echo "## bilan : $N contrôles, $KO écart(s), $(date -u +%FT%TZ)"
} > "$J" 2>&1
sed -i "s#$HOME#~#g" "$J"; cat "$J"
grep -q ' contrôles, 0 écart(s), 20' <(tail -1 "$J")
