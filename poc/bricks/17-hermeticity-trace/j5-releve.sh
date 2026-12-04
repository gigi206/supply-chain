#!/usr/bin/env bash
# Brique 17, jalon J5 : relevé à distance, en lecture seule. Accord du propriétaire : « Lance J5 (Recommandé) », 03/12/2026 (23:57:29Z).
#   verify     docs/content/en/docs/installation/verify.md à v1.8.0 : titres et blocs de commande entiers, avec leurs numéros
#              de ligne (pas la prose)
#   chart      chemin du chart, version et appVersion de Chart.yaml (rien d'autre : mainteneurs), lignes de values.yaml et des
#              gabarits qui citent l'image, un digest, host*, privileged, montages, arguments, BTF, bpf ou procfs
#   options    lignes des pages de docs/ (procfs, BTF, bpffs, hostPID, API de Kubernetes, CRI, montages), repli sur les fichiers
#              de l'arbre dont le nom contient « flags »
#   manifeste  seulement si verify.md et values.yaml nomment quay.io/cilium/tetragon : manifeste de l'image en anonyme
#              (configuration de registre vide), digest de l'index, digest amd64, somme des couches ; aucune couche tirée
#   Hôtes : api.github.com (gh, sans GITHUB_TOKEN : gh sert les identifiants enregistrés du propriétaire) et quay.io
#   (manifeste). Rien n'est téléchargé ni vérifié. Adresses électroniques masquées à l'écriture. Réponses brutes sous
#   ~/.cache (hors git), effacées après lecture.
#
# Usage (racine du dépôt) : mise exec -- poc/bricks/17-hermeticity-trace/j5-releve.sh verify chart options manifeste
set -uo pipefail
export LC_ALL=C

here=$(cd "$(dirname "$0")" && pwd)
R=$here/resultats
T=$HOME/.cache/supply-chain-poc/17/j5
DEPOT=cilium/tetragon
ETIQUETTE=v1.8.0
IMAGE_PREDITE=quay.io/cilium/tetragon
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
mkdir -p "$R" "$T"

lire() { # $1 = chemin, $2 = fichier de sortie ; code 1 s'il manque
  gh api "repos/$DEPOT/contents/$1?ref=$ETIQUETTE" --jq .content 2>/dev/null | base64 -d > "$2" 2>/dev/null && [ -s "$2" ]
}

arbre() { # liste des fichiers à l'étiquette, une fois
  [ -s "$T/arbre.txt" ] && return 0
  local s
  s=$(gh api "repos/$DEPOT/commits/$ETIQUETTE" --jq .sha) || { echo "KO   étiquette $ETIQUETTE illisible"; return 1; }
  gh api "repos/$DEPOT/git/trees/$s?recursive=1" --jq '(.truncated | tostring), (.tree[] | select(.type == "blob") | .path)' > "$T/arbre.txt" || return 1
  echo "arbre à $ETIQUETTE (commit ${s:0:12}) : $(($(wc -l < "$T/arbre.txt") - 1)) fichiers ; tronqué : $(head -1 "$T/arbre.txt")"
  sed -i 1d "$T/arbre.txt"
}

etape_verify() {
  local p=docs/content/en/docs/installation/verify.md
  lire "$p" "$T/verify.md" || { echo "KO   $p illisible"; return; }
  echo "$p : $(wc -l < "$T/verify.md") lignes ; titres et blocs de commande, entiers :"
  tr -d '\r' < "$T/verify.md" | awk '
    /^```/ { dans = !dans; printf "  %d : %s\n", NR, $0; next }
    dans || /^#/ { printf "  %d : %s\n", NR, $0 }'
  echo "images nommées dans la page : $(grep -oE '[a-z0-9.-]+\.[a-z]{2,}/[a-z0-9._/-]+tetragon[a-z0-9._-]*' "$T/verify.md" | sort -u | tr '\n' ' ')"
}

etape_chart() {
  local c g
  arbre || return
  c=$(grep -E '(^|/)Chart\.yaml$' "$T/arbre.txt" | grep -E 'tetragon/Chart\.yaml$' | grep -v -i operator | head -1)
  [ -n "$c" ] || { echo "KO   aucun Chart.yaml de tetragon dans l'arbre"; grep -E 'Chart\.yaml$' "$T/arbre.txt" | sed 's/^/  Chart.yaml : /'; return; }
  c=${c%/Chart.yaml}
  echo "chart : $c ; autres Chart.yaml : $(grep -E 'Chart\.yaml$' "$T/arbre.txt" | grep -vx "$c/Chart.yaml" | tr '\n' ' ')"
  lire "$c/Chart.yaml" "$T/Chart.yaml" && grep -nE '^(version|appVersion):' "$T/Chart.yaml" | sed 's/^/  Chart.yaml:/'
  lire "$c/values.yaml" "$T/values.yaml" || { echo "KO   values.yaml illisible"; return; }
  echo "## values.yaml ($(wc -l < "$T/values.yaml") lignes) : image, digest, host*, privileged, BTF, bpf, procfs"
  grep -n -iE 'image|repository|registry|tag:|digest|hostNetwork|hostPID|privileged|btf|bpf|procfs|mountPath|hostPath' "$T/values.yaml" | sed 's/^/  /'
  echo "## gabarits"
  grep -E "^$c/templates/" "$T/arbre.txt" > "$T/gabarits.txt"
  echo "fichiers : $(wc -l < "$T/gabarits.txt")"
  while read -r g; do
    lire "$g" "$T/g" || { echo "KO   $g illisible"; continue; }
    if grep -q -iE 'hostPath|hostNetwork|hostPID|privileged|mountPath|- --|args:' "$T/g"; then
      echo "### $g"
      grep -n -iE 'hostPath|hostNetwork|hostPID|privileged|mountPath|path:|- --|args:' "$T/g" | sed 's/^/  /'
    else
      echo "### $g : aucune ligne retenue"
    fi
  done < "$T/gabarits.txt"
}

motif() { # $1 = libellé, $2 = motif (grep -E, sans casse), sur $T/lignes.txt
  echo "## $1 : $(grep -ciE -- "$2" "$T/lignes.txt") lignes, dans $(grep -iE -- "$2" "$T/lignes.txt" | cut -f1 | sort -u | wc -l) fichiers"
  grep -iE -- "$2" "$T/lignes.txt" | head -25 | awk -F'\t' '{t = $0; sub(/^[^\t]*\t[^\t]*\t/, "", t); gsub(/\t/, " ", t); printf "  %s:%s : %s\n", $1, $2, t}'
}

etape_options() {
  local p m='procfs|btf|/sys/fs/bpf|bpffs|hostpid|host-pid|k8s-api|kubeconfig|enable-k8s|cri-endpoint|enable-cri|tracefs|cgroup.*mount|mount.*(bpf|cgroup|tracefs)'
  arbre || return
  grep -E '^docs/.*\.(md|mdx)$' "$T/arbre.txt" > "$T/docs.txt"
  echo "cherché dans : $(wc -l < "$T/docs.txt") pages de docs/ (.md, .mdx) ; motif : $m"
  : > "$T/lignes.txt"
  while read -r p; do
    lire "$p" "$T/f" || { echo "KO   $p illisible"; continue; }
    grep -n -iE "$m" "$T/f" | tr -d '\r' \
      | awk -v p="$p" '{i = index($0, ":"); printf "%s\t%s\t%s\n", p, substr($0, 1, i - 1), substr($0, i + 1)}' >> "$T/lignes.txt"
  done < "$T/docs.txt"
  echo "lignes retenues dans docs/ : $(wc -l < "$T/lignes.txt")"
  grep -iE 'flags' "$T/arbre.txt" | grep -vE '^(vendor|docs)/|_test\.go$' > "$T/flags.txt"
  echo "repli : fichiers de l'arbre dont le nom contient « flags » (hors vendor/, docs/ et tests) : $(wc -l < "$T/flags.txt")"
  sed 's/^/  /' "$T/flags.txt" | head -20
  while read -r p; do
    lire "$p" "$T/f" || { echo "KO   $p illisible"; continue; }
    grep -n -iE "$m" "$T/f" | tr -d '\r' \
      | awk -v p="$p" '{i = index($0, ":"); printf "%s\t%s\t%s\n", p, substr($0, 1, i - 1), substr($0, i + 1)}' >> "$T/lignes.txt"
  done < "$T/flags.txt"
  echo "lignes retenues en tout : $(wc -l < "$T/lignes.txt")"
  motif "procfs" 'procfs'
  motif "BTF" 'btf'
  motif "bpffs ou /sys/fs/bpf" 'bpffs|/sys/fs/bpf'
  motif "hostPID" 'hostpid|host-pid'
  motif "API de Kubernetes" 'k8s-api|kubeconfig|enable-k8s'
  motif "CRI" 'cri-endpoint|enable-cri'
  motif "tracefs, cgroup et montages" 'tracefs|cgroup.*mount|mount.*(bpf|cgroup|tracefs)'
}

etape_manifeste() {
  local v i d
  [ -s "$T/verify.md" ] && [ -s "$T/values.yaml" ] || { echo "KO   verify et chart d'abord"; return; }
  # Correction du 04/12 après le premier passage : verify.md n'écrit que « <Image URL> », sans registre. La garde porte
  # désormais sur le seul bloc de l'agent dans values.yaml (lignes 43 à 46 au passage) : dépôt et étiquette exacts.
  v=$(grep -c '<Image URL>' "$T/verify.md")
  i=$(awk '/^  image:/ {b = 1} b && /repository:/ {r = $2} b && /tag:/ {print r ":" $2; exit}' "$T/values.yaml")
  echo "« <Image URL> » dans verify.md : $v ligne(s) ; image de l'agent dans values.yaml : $i"
  [ "$i" = "$IMAGE_PREDITE:$ETIQUETTE" ] || { echo "ARRÊT : image de values.yaml différente de $IMAGE_PREDITE:$ETIQUETTE, aucune requête vers un registre"; return; }
  mkdir -p "$T/vide" && echo '{}' > "$T/vide/config.json"
  DOCKER_CONFIG=$T/vide crane manifest "$IMAGE_PREDITE:$ETIQUETTE" > "$T/index.json" || { echo "KO   manifeste de $IMAGE_PREDITE:$ETIQUETTE illisible"; return; }
  echo "$IMAGE_PREDITE:$ETIQUETTE : $(jq -r '.mediaType // "sans mediaType"' "$T/index.json") ; digest sha256:$(sha256sum < "$T/index.json" | cut -c1-64)"
  jq -r '.manifests[]? | "  variante \(.platform.os // "?")/\(.platform.architecture // "?") \(.digest) \(.size) octets \(.annotations["vnd.docker.reference.type"] // "")"' "$T/index.json"
  d=$(jq -r '[.manifests[]? | select(.platform.os == "linux" and .platform.architecture == "amd64")][0].digest // empty' "$T/index.json")
  [ -n "$d" ] || { echo "KO   aucune variante linux/amd64"; return; }
  DOCKER_CONFIG=$T/vide crane manifest "$IMAGE_PREDITE@$d" > "$T/amd64.json" || { echo "KO   manifeste amd64 illisible"; return; }
  echo "amd64 : $d ; contrôle : sha256:$(sha256sum < "$T/amd64.json" | cut -c1-64)"
  echo "couches : $(jq '.layers | length' "$T/amd64.json") ; somme : $(jq '[.layers[].size] | add' "$T/amd64.json") octets compressés ; configuration $(jq -r '.config.digest' "$T/amd64.json")"
}

for e in "$@"; do
  echo "# j5-releve.sh $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee "$R/j5-$e.log"
  "etape_$e" 2>&1 | sed -e "s#$HOME#~#g" -E -e 's#[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}#[adresse masquée]#g' | tee -a "$R/j5-$e.log"
  echo "# fin $e, $(date -u +%Y-%m-%dT%H:%M:%SZ)" | tee -a "$R/j5-$e.log"
done
