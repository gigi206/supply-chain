#!/usr/bin/env bash
# Bancs légers : la part de rejeu_final.sh qui tient en peu de place, jouée avec deux binaires de closure (avant, après) pour les
# comparer. Ne remplace pas rejeu_final.sh. Usage : bash banc/bancs_legers.sh <binaire avant> <binaire après> <dossier neuf>
set -u
BANC=$(cd "$(dirname "$0")" && pwd); W=$(git -C "$BANC" rev-parse --show-toplevel); M=$BANC/../fermeture
R=$HOME/.cache/supply-chain-argo-l3/remplacant-go; D=$3
if [ -e "$D" ]; then echo "ARRÊT : $D existe déjà"; exit 1; fi
mkdir -p "$D/bin"
GO=$(. "$BANC/go_closure.sh"; echo "$GO_CLOSURE")
# les mêmes outils que rejeu_final.sh : ses affectations *_FERMETURE et ses export, lues dans le script
eval "$(grep -E '^([A-Z]+_FERMETURE=|export (JAVA_HOME|CLOSURE_MAVEN_PLUGINS|PATH)=)' "$BANC/rejeu_final.sh")"
echo "début $(date -u +%FT%TZ) ; commit $(git -C "$W" rev-parse --short HEAD)"
for p in yaml toml ini xz; do (cd "$M" && env -u GOROOT GOTOOLCHAIN=local CGO_ENABLED=0 GOPROXY=off GOFLAGS=-mod=mod "$GO" build -buildvcs=false -o "$D/bin/probe-$p" ./bench/probe-$p); done
echo "sondes yaml, toml, ini (code présent) :"
python3 -I "$BANC/diff_yaml.py" "$D/bin/probe-yaml" "$D/yaml" | tail -n 1
python3 -I "$BANC/diff_toml.py" "$D/bin/probe-toml" | tail -n 1
python3 -I "$BANC/diff_ini.py" "$D/bin/probe-ini" | tail -n 1
passer() {
  local n=$1 B=$2 d=$D/$1; mkdir -p "$d"
  echo "== $n : $(sha256sum "$B" | cut -c1-64) ; $(date -u +%FT%TZ)"
  python3 -I "$BANC/diff_lecteurs.py" "$B" "$d/lecteurs.txt" | tail -n 1
  python3 -I "$BANC/diff_lecteurs.py" "$B" "$d/lecteurs-alt.txt" --alterations 60 "$d/alt" | tail -n 1
  for t in deb rpm; do
    "$B" fetch "$R/$t/src" "$d/$t" "[{\"type\": \"$t\"}]" --settings "$R/$t/settings.json" --cache "$R/$t/cache" > "$d/$t.log" 2>&1
    echo "fermeture $t : code $? ; $(find "$d/$t" -type f | wc -l) fichiers"
  done
  python3 -I "$BANC/temoins_debrpm.py" "$B" "$R/deb" "$R/rpm" "$d/temoins-debrpm" "$d/temoins-debrpm.txt" | tail -n 1
  python3 -I "$BANC/temoins.py" "$B" "$W/poc/sample-app" "$R/e2e-1/sortie" "$d/temoins" "$d/temoins.txt" | tail -n 1
  python3 -I "$BANC/temoins_suite.py" "$B" "$W/poc/sample-app" "$d/temoins-suite" "$d/temoins-suite.txt" > /dev/null
  echo "témoins, suite : $(grep -c '^OK' "$d/temoins-suite.txt") OK, $(grep -c '^KO' "$d/temoins-suite.txt") KO"; grep -E '^KO|N-Go-1|N-TOFU' "$d/temoins-suite.txt" | cut -c1-330
  python3 -I "$BANC/gomod_corpus.py" "$B" "$d/gomod-corpus" > "$d/gomod-corpus.txt" 2>&1
  echo "corpus gomod de Hermeto : $(grep -c '^== ' "$d/gomod-corpus.txt") scénarios ; $(grep -c 'égaux True' "$d/gomod-corpus.txt") égaux à Hermeto"
  (cd "$W" && bash "$BANC/gomod_temoins.sh" "$B" "$d/gomod-temoins") > "$d/gomod-temoins.txt" 2>&1
  echo "témoins gomod : $(grep -c '^OK' "$d/gomod-temoins.txt") OK, $(grep -c '^KO' "$d/gomod-temoins.txt") KO"; grep '^KO' "$d/gomod-temoins.txt"
}
passer avant "$1"; passer apres "$2"
echo "== comparaison"
for t in deb rpm; do diff -rq "$D/avant/$t" "$D/apres/$t" && echo "fermetures $t : identiques, fichier par fichier"; done
cmp "$D/avant/lecteurs.txt" "$D/apres/lecteurs.txt" && echo "journal des lecteurs, vrais verrous : identique"
echo "lecteurs, verrous altérés : $(diff "$D/avant/lecteurs-alt.txt" "$D/apres/lecteurs-alt.txt" | grep -c '^[<>]') lignes de journal différentes"
echo "fin $(date -u +%FT%TZ) ; $(du -sh "$D" | cut -f1) écrits"
