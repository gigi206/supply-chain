#!/usr/bin/env bash
# Auto-amorçage, pose : banc sur l'hôte seul (ni cluster, ni Zot, ni Grafana), demandé par le conseiller après la relecture de
# f25bece9, avant tout lancement de pose.sh. Journal : pose-banc.log (jamais réécrit). Dossier de travail sous
# ~/.cache/supply-chain-poc/16/pose-banc, effacé à la fin.
#   B-1  squelette de pose.sh : étape dans { …; } 2>&1 | sed -u | sed -u | tee, piège EXIT posé dans une fonction, exit 1 venu
#        d'une fonction appelée ; le piège s'exécute, ses lignes sont dans le journal, le code est non nul, la ligne « # fin »
#        est écrite (set +e autour du tube)
#   B-1b même squelette, sortie par une commande en échec (false) sous le set -e du groupe : piège exécuté, code non nul
#   B-2  même squelette, sortie conforme : piège retiré, code 0, pas de ligne du piège
#   B-3  tubes de P-2 (refs_cluster sur un fichier) : liste de c1342317^ (ajoutées 0 0, retirées 1 1, 21) et de HEAD (1 1, 0 0, 21)
#   B-4  aller-retour du patch : jq -n --rawfile puis jq -j, empreinte égale au fichier, pour les deux listes
set -euo pipefail
export LC_ALL=C
h=$(cd "$(dirname "$0")" && pwd)
repo=$(git -C "$h" rev-parse --show-toplevel)
B=$HOME/.cache/supply-chain-poc/16/pose-banc
J=$h/pose-banc.log
[ ! -e "$J" ] || { echo "KO   journal existant pose-banc.log : le renommer en -passageN d'abord" >&2; exit 1; }
[ ! -e "$B" ] || { echo "KO   dossier de banc existant" >&2; exit 1; }
mkdir -p "$B"
n=0; k=0
egal() { if [ "$2" = "$3" ]; then echo "OK   $1 : $2"; n=$((n + 1)); else echo "KO   $1 : $2 (attendu : $3)"; k=$((k + 1)); fi; }
empreinte() { sha256sum | cut -c1-16; }

# squelette : mêmes formes que pose.sh (piège dans la fonction d'étape, exit d'une fonction appelée, tube journalisé)
cat > "$B/squelette.sh" <<'SQ'
set -euo pipefail
POSEE=0; CONFORME=0
attendu() { [ "$2" = "$3" ] && echo "OK   $1 : $2" || { echo "KO   $1 : $2 (attendu : $3)" >&2; exit 1; }; }
retour_auto() {
  local rc=$?
  trap - EXIT
  if [ "$POSEE" = 1 ] && [ "$CONFORME" != 1 ]; then
    set +e
    echo "## sortie après le patch sans comparaison conforme (code $rc) : retour automatique"
    echo "RETOUR fait ; décision avec le propriétaire"
    exit 1
  fi
  exit "$rc"
}
etape_pose() {
  trap retour_auto EXIT
  POSEE=1
  echo "patch simulé"
  [ "$1" != faux ] || false   # commande en échec, sans exit explicite : errexit du groupe
  attendu "mesure simulée" "$1" ok
  CONFORME=1
  trap - EXIT
  echo "liste posée"
}
j=$2
set +e
{ set -e; echo "# squelette $1"; etape_pose "$1"; } 2>&1 | sed -u -E 's/.*([Jj][Ee][Tt][Oo][Nn]|[Tt][Oo][Kk][Ee][Nn]).*/[ligne masquée]/' | sed -u "s#$HOME#~#g" | tee "$j" > /dev/null
rc=${PIPESTATUS[0]}
set -e
echo "# fin, code $rc" >> "$j"
[ "$rc" = 0 ] || exit 1
SQ

{
  echo "# pose-banc.sh, $(date -u +%FT%TZ), $(git -C "$repo" rev-parse --short=8 HEAD)"
  set +e; bash "$B/squelette.sh" ko "$B/b1.log"; c=$?; set -e
  egal "B-1 code de sortie, mesure en KO" "$c" 1
  egal "B-1 lignes du piège dans le journal" "$(grep -c '^## sortie après le patch\|^RETOUR fait' "$B/b1.log")" 2
  egal "B-1 ligne KO dans le journal (stderr)" "$(grep -c '^KO   mesure simulée' "$B/b1.log")" 1
  egal "B-1 ligne de fin, code du sous-shell" "$(tail -1 "$B/b1.log")" "# fin, code 1"
  egal "B-1 « liste posée » absente" "$(grep -c '^liste posée' "$B/b1.log" || true)" 0
  set +e; bash "$B/squelette.sh" faux "$B/b1b.log"; c=$?; set -e
  egal "B-1b code de sortie, commande en échec" "$c" 1
  egal "B-1b lignes du piège, fin" "$(grep -c '^## sortie après le patch\|^RETOUR fait' "$B/b1b.log") $(tail -1 "$B/b1b.log")" "2 # fin, code 1"
  set +e; bash "$B/squelette.sh" ok "$B/b2.log"; c=$?; set -e
  egal "B-2 code de sortie, mesure conforme" "$c" 0
  egal "B-2 lignes du piège" "$(grep -c '^## sortie\|^RETOUR' "$B/b2.log" || true)" 0
  egal "B-2 « liste posée » et fin" "$(grep -c '^liste posée' "$B/b2.log") $(tail -1 "$B/b2.log")" "1 # fin, code 0"
  git -C "$repo" show c1342317^:poc/bricks/08-trust-plane/politique/porte/taches.yml > "$B/avant.yml"
  git -C "$repo" show HEAD:poc/bricks/08-trust-plane/politique/porte/taches.yml > "$B/apres.yml"
  for l in avant apres; do
    r() { grep -o 'ref: sha256:[0-9a-f]*' "$B/$l.yml" | cut -c13-20; }
    egal "B-3 $l : ajoutées 0af5fd86 4a50d537, retirées 4dac0609 ee7e49ac, total" \
      "$(r | grep -c '^0af5fd86' || true) $(r | grep -c '^4a50d537' || true), $(r | grep -c '^4dac0609' || true) $(r | grep -c '^ee7e49ac' || true), $(r | wc -l)" \
      "$([ $l = avant ] && echo '0 0, 1 1, 21' || echo '1 1, 0 0, 21')"
    jq -n --rawfile t "$B/$l.yml" '{data: {"taches.yml": $t}}' > "$B/$l.patch.json"
    egal "B-4 $l : aller-retour jq --rawfile / jq -j" "$(jq -j '.data["taches.yml"]' "$B/$l.patch.json" | empreinte)" "$(empreinte < "$B/$l.yml")"
  done
  egal "B-4 empreintes des deux listes" "$(empreinte < "$B/avant.yml") $(empreinte < "$B/apres.yml")" "f21ec945501be82d 8951cb81a52b01aa"
  find "$HOME/.cache/supply-chain-poc/16/pose-banc" -delete
  echo "dossier de banc effacé : $([ -e "$B" ] && echo non || echo oui)"
  echo "# fin $(date -u +%FT%TZ) ; bilan : $n OK, $k KO"
  [ "$k" = 0 ]
} 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
