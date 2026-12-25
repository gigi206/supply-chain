#!/usr/bin/env bash
# Brique 16, Ubuntu 24.04 : relevé de santé de dumb-init (amont Yelp/dumb-init). Prédictions DI-1 à DI-4 :
# resultats/u24-dumb-init-predictions.md. Accord nommé « Lancer relevé (Reco.) » (heures dans les prédictions).
# Sept requêtes anonymes en lecture vers api.github.com et api.securityscorecards.dev, une reprise au plus par requête sur
#   5xx ou 000 ; arrêt des requêtes vers le même hôte sur 403, 429, ou 5xx et 000 après la reprise. Redirection non suivie,
#   404 ou autre code : écart « n/d », sans arrêt (404 de Scorecard : n/d attendu). Rien n'est exécuté.
# Les corps restent dans ~/.cache/supply-chain-poc/16/u24-dumb-init (jamais dans git) ; le journal ne porte que des dates,
#   des étiquettes et des nombres (auteurs : un compte, aucun nom).
# Usage (racine du dépôt) : ACCORD="Lancer relevé (Reco.)" bash poc/bricks/16-matrice-complete/u24-dumb-init.sh
set -uo pipefail
export LC_ALL=C
umask 077
R=poc/bricks/16-matrice-complete
W=$HOME/.cache/supply-chain-poc/16/u24-dumb-init
J=$R/resultats/u24-dumb-init.log
[ "${ACCORD:-}" = "Lancer relevé (Reco.)" ] || { echo "REFUS : ACCORD absent ou différent"; exit 1; }
for x in "$J" "$W"; do test ! -e "$x" || { echo "existe déjà : $x"; exit 1; }; done
mkdir "$W"
GH=https://api.github.com/repos/Yelp/dumb-init
N=0; ECARTS=0; ARRETS=
lire() { # nom URL : une requête, une reprise au plus sur 5xx ou 000 ; corps dans $W/<nom>.json
  local nom=$1 u=$2 c l essai h
  h=${u#https://}; h=${h%%/*}
  case " $ARRETS " in *" $h "*) echo "$nom : non tenté (arrêt sur $h)"; return 1 ;; esac
  for essai in 1 2; do
    N=$((N + 1)); c=000; l=
    read -r c l < <(curl -q -sS --proto '=https' --max-time 30 -H 'User-Agent: releve-sante-poc' -o "$W/$nom.json" \
      -w '%{http_code} %{redirect_url}\n' "$u" < /dev/null 2>> "$W/curl-err.txt" || true)
    echo "$nom : essai $essai, code ${c:-000}, $(date -u +%FT%TZ)${l:+, redirection non suivie vers $l}"
    case ${c:-000} in 5?? | 000) [ "$essai" = 2 ] || { sleep 5; continue; } ;; esac
    break
  done
  case ${c:-000} in
    200) ;;
    403 | 429 | 5?? | 000) echo "ARRÊT $nom : code ${c:-000}, plus de requête vers $h"; ARRETS="$ARRETS $h"; return 1 ;;
    404) if [ "$nom" = scorecard ]; then echo "  n/d (404, admis)"; else echo "ÉCART $nom : n/d (404)"; ECARTS=$((ECARTS + 1)); fi; return 2 ;;
    *) echo "ÉCART $nom : n/d (code $c)"; ECARTS=$((ECARTS + 1)); return 2 ;;
  esac
  jq -e . "$W/$nom.json" > /dev/null 2>&1 || { echo "ÉCART $nom : JSON illisible"; ECARTS=$((ECARTS + 1)); return 2; }
}
age() { echo "$((($(date -u +%s) - $(date -u -d "$1" +%s)) / 86400)) jours"; }
principal() {
  local d depuis
  echo "# Brique 16, Ubuntu 24.04, santé de dumb-init : $(date -u +%FT%TZ), $(git rev-parse --short=8 HEAD)"
  depuis=$(date -u -d '90 days ago' +%FT00:00:00Z)
  if lire depot "$GH"; then
    jq -r '"  archivé : \(.archived) ; désactivé : \(.disabled) ; dernier push : \(.pushed_at) ; tickets et PR ouverts : \(.open_issues_count) ; étoiles : \(.stargazers_count) ; licence : \(.license.spdx_id) ; propriétaire : \(.owner.type)"' "$W/depot.json"
  fi
  if lire releases "$GH/releases?per_page=5"; then
    echo "  releases lues : $(jq length "$W/releases.json")"
    jq -r '.[] | "  release \(.tag_name) : \(.published_at), préversion \(.prerelease), fichiers \(.assets | length), dont signature ou provenance \([.assets[].name | select(test("\\.(asc|sig|sigstore|intoto.*|pem|bundle)$"))] | length)"' "$W/releases.json"
    d=$(jq -r '[.[] | select(.prerelease | not) | .published_at] | max // empty' "$W/releases.json")
    [ -z "$d" ] || echo "  dernière release : $d, il y a $(age "$d")"
  fi
  if lire etiquettes "$GH/tags?per_page=5"; then
    echo "  étiquettes lues : $(jq -r '[.[].name] | join(" ")' "$W/etiquettes.json")"
  fi
  if lire commits "$GH/commits?per_page=100"; then
    d=$(jq -r '[.[].commit.committer.date] | max // empty' "$W/commits.json")
    echo "  commits lus : $(jq length "$W/commits.json")"
    [ -z "$d" ] || echo "  du $(jq -r '[.[].commit.committer.date] | min' "$W/commits.json") au $d (il y a $(age "$d"))"
    echo "  auteurs distincts sur ces commits : $(jq '[.[] | .author.login // .commit.author.email] | unique | length' "$W/commits.json"), dont robots $(jq '[.[] | select(.author.type == "Bot") | .author.login] | unique | length' "$W/commits.json")"
    jq -r '[.[].commit.committer.date[0:4]] | group_by(.) | map("\(.[0]) : \(length)") | "  commits par année : " + join(" ; ")' "$W/commits.json"
    jq -r 'group_by(.commit.committer.date[0:4]) | map("\(.[0].commit.committer.date[0:4]) : \([.[] | .author.login // .commit.author.email] | unique | length)") | "  auteurs distincts par année (robots compris) : " + join(" ; ")' "$W/commits.json"
    if [ -s "$W/etiquettes.json" ] && jq -e 'type == "array"' "$W/etiquettes.json" > /dev/null 2>&1; then
      jq -r --slurpfile c "$W/commits.json" '.[] | . as $t | "  étiquette \(.name) : commit du \([$c[0][] | select(.sha == $t.commit.sha) | .commit.committer.date][0] // "hors des 100 derniers commits")"' "$W/etiquettes.json"
      [ ! -s "$W/releases.json" ] || echo "  première étiquette égale à la première release : $(jq -rn --slurpfile t "$W/etiquettes.json" --slurpfile r "$W/releases.json" 'try (if ($t[0][0].name != null) and ($t[0][0].name == $r[0][0].tag_name) then "oui" else "non" end) catch "n/d"')"
    fi
  fi
  if lire recents "$GH/commits?since=$depuis&per_page=100"; then
    echo "  commits depuis $depuis : $(jq length "$W/recents.json")"
  fi
  if lire avis "$GH/security-advisories"; then
    echo "  avis de sécurité publiés : $(jq length "$W/avis.json")"
  fi
  if lire scorecard "https://api.securityscorecards.dev/projects/github.com/Yelp/dumb-init"; then
    jq -r '"  Scorecard : \(.score), relevé du \(.date)", (.checks[] | "  \(.name) : \(.score)")' "$W/scorecard.json"
  fi
  echo "# fin $(date -u +%FT%TZ) : $N requêtes ; écarts : $ECARTS ; arrêt : ${ARRETS:-aucun} ; lignes d'erreur de curl : $(wc -l < "$W/curl-err.txt")"
}
principal 2>&1 | sed -u "s#$HOME#~#g" | tee "$J"
! grep -q '^ARRÊT ' "$J"
