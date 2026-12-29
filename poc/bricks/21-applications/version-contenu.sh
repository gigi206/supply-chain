#!/usr/bin/env bash
# Brique 21, avant le choix « recette ou scanner » : l'option de Syft qui cherche la version dans le contenu du binaire
# (SYFT_GOLANG_MAIN_MODULE_VERSION_FROM_CONTENTS) rend-elle la bonne version pour d'autres binaires Go que caddy ?
# Cas : l'image sample-app, et les binaires Go des outils de mise. Seuls ceux dont Go dit « (devel) » ou rien comptent : pour les
# autres, Syft lit la version inscrite par Go. Lecture seule, sans réseau. Attendu, écrit avant : au moins une version fausse ou absente
# (Syft cherche une forme de version, sans savoir à quoi elle appartient). Confiance moyenne.
# Usage (racine du dépôt) : mise exec -- bash poc/bricks/21-applications/version-contenu.sh
set -uo pipefail
export LC_ALL=C
C=$HOME/.cache/supply-chain-poc
W=$C/21/version-contenu
LOG=$PWD/poc/bricks/21-applications/resultats/version-contenu.log
[ ! -e "$LOG" ] && [ ! -e "$W" ] || { echo "journal ou dossier déjà présent" >&2; exit 2; }
exec > >(sed -u "s#$HOME#~#g" | tee "$LOG") 2>&1
mkdir -p "$W/maison"
SYFT=$(mise which syft) GO=$C/outils/gomodcache/golang.org/toolchain@v0.0.1-go1.26.11.linux-amd64/bin/go
echo "# version-contenu.sh, $(date -u +%Y-%m-%dT%H:%M:%SZ), dépôt $(git rev-parse --short=8 HEAD), $("$SYFT" --version)"
lire() { # source, module principal, réglage
  unshare -rn env -i PATH=/usr/bin:/bin HOME="$W/maison" SYFT_CHECK_FOR_APP_UPDATE=false ${3:+"$3"} "$SYFT" scan "$1" -q -o json 2> /dev/null \
    | jq -r --arg m "$2" '[.artifacts[] | select(.name == $m) | .version] | unique | join(",")'
}
X=SYFT_GOLANG_MAIN_MODULE_VERSION_FROM_CONTENTS=true
s="oci-dir:$C/w/b04-1.26.11/app-layout"; m=example.com/supply-chain/sample-app
echo "sample-app (recette : main.Version=1.0.0) | défaut : $(lire "$s" "$m" "") | contenu : $(lire "$s" "$m" "$X")"
vus=0
while read -r o v; do
  b=$(mise which "$o" 2> /dev/null) || continue
  b=$(readlink -f "$b")
  i=$("$GO" version -m "$b" 2> /dev/null) || continue
  m=$(awk -F'\t' '$2 == "mod" {print $3; exit}' <<< "$i"); g=$(awk -F'\t' '$2 == "mod" {print $4; exit}' <<< "$i")
  [ -n "$m" ] || continue
  case $g in ''|'(devel)') ;; *) echo "$o | Go inscrit $g : non concerné"; continue ;; esac
  d="$W/$o"; mkdir "$d"; cp "$b" "$d/"
  echo "$o | mise : $v | module $m | défaut : $(lire "dir:$d" "$m" "") | contenu : $(lire "dir:$d" "$m" "$X")"; vus=$((vus + 1))
done < <(for p in $(mise ls --current --json 2> /dev/null | jq -r 'to_entries[] | "\(.key)|\(.value[0].version)"'); do n=${p%|*}; n=${n##*/}; echo "$n ${p##*|}"; done)
echo "binaires concernés : $vus"
echo "# fin $(date -u +%Y-%m-%dT%H:%M:%SZ)"
