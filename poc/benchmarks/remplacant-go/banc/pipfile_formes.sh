#!/usr/bin/env bash
# Formes d'entrée de Pipfile.lock (cadrage-pipfile-formes.md, F1-F7). Projets minimaux de pipfile_formes.py, une seule entrée.
# closure read puis closure fetch ; fetch sous unshare -rn, sauf file-pypi et file-pypi-faux (réseau réel, files.pythonhosted.org).
# Sources en dépôt git avec « origin » ; SOURCE_DATE_EPOCH fixe la date du SPDX. closure read appelle le lecteur seul : un refus du
# lecteur y sort en JSON (« kind »: « refusal ») avec le code 0, et les contrôles de checkFile n'ont lieu qu'au fetch.
#   path-dev (cadrage-local-dev.md, D4) : entrée local portant dev ; fetch code 0, composant x de portée excluded avec
#     supply-chain:dev ;
#   témoins (F1) : version, path, git, git-sans-ref : si un dossier de référence est donné (même banc joué avec le
#     binaire d'avant), read.json identique (cmp), même code de fetch, et bom.json identique quand il existe ;
#   formes refusées à la lecture (F2) : hg, vide, markers, index, file-et-path (« unexpected form »), file-double (« several
#     digests »), sans bom.json ;
#   file servi (F3, F4) : file-https, file-https-nu, file-http → entrée url ; file-relatif, file-relatif-faux, file-fileurl →
#     entrée file ; aucune n'est plus un composant interne (supply-chain:internal) ; raison du refus vérifiée ;
#   file-pypi (F5) : code 0, fichier pip/cfgv-3.5.0.tar.gz de sha256 d5b10343… dans closure.json ; file-pypi-faux : refusé
#     (« digest mismatch »), sans fichier.
# Usage : bash pipfile_formes.sh <binaire closure> <dossier de travail neuf> [dossier de référence]
set -u
B=$1; W=$2; REF=${3:-}
BANC=$(cd "$(dirname "$0")" && pwd)
if [ -e "$W" ]; then echo "ARRÊT : $W existe déjà"; exit 1; fi
mkdir -p "$W"
interne() {  # $1 bom.json : « interne » si un composant porte supply-chain:internal
  python3 -I -c 'import json,sys; b=json.load(open(sys.argv[1])); print("interne" if any(p["name"]=="supply-chain:internal" for c in b.get("components",[]) for p in c.get("properties",[])) else "non interne")' "$1"
}
source_de() {  # $1 read.json : genre de source et URL de l'entrée unique
  python3 -I -c 'import json,sys; e=[e for p in json.load(open(sys.argv[1])) for e in p["entries"]]; print(" ".join(str(x.get("source"))+" "+str(x.get("url")) for x in e))' "$1"
}
for f in version path path-dev git git-sans-ref hg vide markers index file-et-path file-double file-https file-https-nu file-http \
  file-relatif file-relatif-faux file-fileurl file-pypi file-pypi-faux; do
  d=$W/$f; python3 -I "$BANC/pipfile_formes.py" "$d" "$f" || exit 1
  (cd "$d/source" && git init -q && git add -A && GIT_AUTHOR_DATE=2026-12-01T00:00:00Z GIT_COMMITTER_DATE=2026-12-01T00:00:00Z \
    git -c user.name=banc -c user.email=banc@example.org commit -q -m p && git remote add origin https://example.org/p.git)
  "$B" read "$d/source" '[{"type": "pipfile"}]' > "$d/read.json" 2> "$d/read.err"; rr=$?
  case $f in file-pypi|file-pypi-faux) pre="" ;; *) pre="unshare -rn" ;; esac
  SOURCE_DATE_EPOCH=1764547200 timeout 300 $pre "$B" fetch "$d/source" "$d/closure" '[{"type": "pipfile"}]' > "$d/fetch.log" 2>&1; rf=$?
  echo "$rr $rf" > "$d/codes"
  raison=$(grep -h -m1 -oE '(REFUSED|Error).{0,170}' "$d/read.err" "$d/fetch.log" | head -1)
  bom=non; [ -f "$d/closure/bom.json" ] && bom=oui
  case $f in
    path-dev)
      dv=$(python3 -I -c 'import json,sys; print(" ".join(str(e.get("props")) for p in json.load(open(sys.argv[1])) for e in p.get("entries",[])))' "$d/read.json")
      sc=$(python3 -I -c 'import json,sys; b=json.load(open(sys.argv[1])); print(" ".join(str(c.get("scope"))+" "+str(sorted(p["name"] for p in c.get("properties",[]))) for c in b.get("components",[]) if c.get("name")=="x"))' "$d/closure/bom.json" 2>/dev/null)
      [ $rr = 0 ] && [ $rf = 0 ] && [ "$dv" = "['dev']" ] && [ "$sc" = "excluded ['supply-chain:dev', 'supply-chain:internal']" ] \
        && echo "OK $f : entrée local avec dev, fetch code 0, composant x de portée excluded (supply-chain:dev, supply-chain:internal)" \
        || echo "KO $f : codes $rr $rf ; props $dv ; composant x : ${sc:-absent}" ;;
    version|path|git|git-sans-ref)
      if [ -n "$REF" ]; then
        cmp -s "$d/read.json" "$REF/$f/read.json" && [ "$(cat "$d/codes")" = "$(cat "$REF/$f/codes")" ] \
          && { [ $bom = non ] && [ ! -e "$REF/$f/closure/bom.json" ] || cmp -s "$d/closure/bom.json" "$REF/$f/closure/bom.json"; } \
          && echo "OK $f : témoin identique à la référence (codes $(cat "$d/codes"), bom.json $bom)" \
          || echo "KO $f : témoin différent de la référence (codes $(cat "$d/codes") contre $(cat "$REF/$f/codes"))"
      else
        echo "INFO $f : codes $rr $rf ; bom.json $bom"
      fi ;;
    hg|vide|markers|index|file-et-path|file-double)
      a="unexpected form"; [ $f = file-double ] && a="several digests"
      [ $rr = 0 ] && grep -q "\"refusal\": .*$a" "$d/read.json" && [ $rf != 0 ] && [ $bom = non ] && grep -q "$a" "$d/fetch.log" \
        && echo "OK $f : refusé par le lecteur ($a), fetch code $rf, sans bom.json" \
        || echo "KO $f : codes $rr $rf, bom.json $bom ; attendu « $a » ; $raison" ;;
    file-https|file-https-nu|file-http)
      s=$(source_de "$d/read.json"); i=-; [ $bom = oui ] && i=$(interne "$d/closure/bom.json")
      case $f in file-https) a="URL outside the reviewed list" ;; file-https-nu) a="no digest in the lockfile" ;; file-http) a="" ;; esac
      if [ $f = file-http ]; then
        echo "INFO $f : read $rr ($s) ; fetch $rf ; bom.json $bom ($i) ; $raison"
      else
        [ $rr = 0 ] && [ "${s%% *}" = url ] && [ "$i" != interne ] && grep -q "$a" "$d/fetch.log" && echo "OK $f : entrée url, refusée au fetch ($a), $i" \
          || echo "KO $f : read $rr ($s) ; fetch $rf ; bom.json $bom ($i) ; attendu url et « $a » ; $raison"
      fi ;;
    file-relatif|file-relatif-faux|file-fileurl)
      s=$(source_de "$d/read.json"); i=-; [ $bom = oui ] && i=$(interne "$d/closure/bom.json")
      if [ $f = file-relatif ]; then
        [ $rr = 0 ] && [ $rf = 0 ] && [ "${s%% *}" = file ] && [ "$i" = "non interne" ] && echo "OK $f : entrée file, admise (code 0), non interne" \
          || echo "KO $f : read $rr ($s) ; fetch $rf ; bom.json $bom ($i) ; $raison"
      else
        a="digest mismatch"; [ $f = file-fileurl ] && a="plain relative form"
        [ $rr = 0 ] && [ "${s%% *}" = file ] && [ $rf != 0 ] && [ $bom = non ] && grep -q "$a" "$d/fetch.log" \
          && echo "OK $f : entrée file, refusée au fetch ($a), sans bom.json" \
          || echo "KO $f : read $rr ($s) ; fetch $rf ; bom.json $bom ; attendu « $a » ; $raison"
      fi ;;
    file-pypi)
      n=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(sum(1 for x in d["files"] if x["path"]=="pip/cfgv-3.5.0.tar.gz" and x["sha256"].startswith("d5b1034354820651")))' "$d/closure/closure.json" 2>/dev/null)
      i=-; [ $bom = oui ] && i=$(interne "$d/closure/bom.json")
      [ $rf = 0 ] && [ "$n" = 1 ] && [ "$i" = "non interne" ] && echo "OK $f : code 0, pip/cfgv-3.5.0.tar.gz de sha256 d5b10343… téléchargé, non interne" \
        || echo "KO $f : fetch $rf ; fichier ${n:-absent} ; bom.json $bom ($i) ; $raison" ;;
    file-pypi-faux)
      n=$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(sum(1 for x in d["files"] if x["path"].startswith("pip/")))' "$d/closure/closure.json" 2>/dev/null)
      [ $rf != 0 ] && [ "${n:-0}" = 0 ] && grep -q "digest mismatch" "$d/fetch.log" && echo "OK $f : refusé au fetch (digest mismatch), aucun fichier pip/" \
        || echo "KO $f : fetch $rf ; fichiers pip/ ${n:-absent} ; $raison" ;;
  esac
done
