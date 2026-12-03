#!/usr/bin/env bash
# Brique 14, J3 (« Mesurer Pulp quand même », 2026-12-03T09:37:56Z) : ce qu'il faut pour installer Pulp sans son image (écartée,
# « Risqué »), lu avant toute installation ; rien n'est installé ni téléchargé d'autre que des réponses d'API et des pages de texte.
#   banc     hors ligne, à jouer sous « unshare --map-auto --map-root-user --net » : gh et curl remplacés par des doublures ; vérifie
#            les codes HTTP (200, 404 notés ; redirection suivie seulement vers le même hôte ; tout autre code arrête), le tri de la
#            documentation, le choix de version dans une plage, la lecture des étiquettes de roue, les relevés de PostgreSQL.
#   lecture  REQUÊTES EXTERNES, ACCORD NOMMÉ (ACCORD='<réponse>'), trois hôtes, HTTPS seul (curl --proto =https, sans -L) :
#            - api.github.com (gh sans GITHUB_TOKEN, avec l'identifiant GitHub enregistré du propriétaire) : arbres de pulp/pulpcore
#              à 3.125.1 et de pulp/pulp_rpm à 3.39.5 ; fichiers sous docs/ dont le chemin cite l'installation, les réglages, le
#              cache, le serveur web, la synchronisation, le miroir ou la signature (au plus 15 par dépôt, le nombre écarté est noté) ;
#              module de réglages par défaut de pulpcore (pulpcore/app/settings.py) : lignes CACHE, REDIS, DATABASES, ENGINE ;
#              comptes et lignes courtes (au plus trois par mot) ;
#            - pypi.org (API JSON) : pour pulpcore 3.125.1, pulp-rpm 3.39.5 et douze dépendances à code natif choisies à la main
#              (un INDICE : les dépendances transitives ne sont pas suivies ; le résolveur de pip le dira plus tard, sous accord),
#              la plus haute version admise par la plage déclarée dans les pyproject lus à 08:56 (comparateur minimal : >=, <, <=,
#              !=, ~= sur des versions numériques, préversions écartées), puis une roue utilisable pour CPython 3.13 sur Linux
#              x86_64 (étiquettes lues champ par champ : cp313-cp313, cp3X-abi3 avec X ≤ 13, ou py3-none-any) ; en dernier,
#              l'attestation de provenance PyPI des roues de pulpcore et de pulp-rpm (code noté, jamais bloquant) ;
#            - www.postgresql.org : licence, liste des versions (versions.json, si servie), sécurité (CVE citées), politique de
#              versions, contributeurs. On juge le projet amont, comme le doc 04 pour curl ; le paquet qui tournerait serait celui de
#              Debian 13 (postgresql-17 17.11), dont le suivi de sécurité n'est pas lu ici.
#   Les textes lus restent dans ~/.cache/supply-chain-poc/14/pulp-lecture-<horodatage>/ ; le journal ne garde que des codes, des
#   comptes, des noms et des lignes courtes.
# Usage (racine du dépôt) : [ACCORD='…'] mise exec -- bash poc/bricks/14-snapshots-distro/j3-pulp-lecture.sh <banc|lecture> > poc/bricks/14-snapshots-distro/resultats/j3-pulp-lecture-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
C=$HOME/.cache/supply-chain-poc/14
PF=$(find "$C" -maxdepth 1 -type d -name 'pulp-forme-*' | sort | tail -1)   # pyproject lus à 08:56
court() { echo "~/${1#"$HOME"/}"; }
GH=$(command -v gh)
gh() { env -u GITHUB_TOKEN "$GH" "$@"; }
CURL=$(command -v curl)
toile() { "$CURL" "$@"; }   # remplacée par une doublure dans le banc
# paquet PyPI (nom normalisé) <TAB> plage déclarée (pulpcore 3.125.1 ou pulp_rpm 3.39.5), lue dans les pyproject au lancement
DEPS="cryptography jq psycopg-binary pysequoia uuid-utils pyyaml aiohttp yarl protobuf createrepo-c solv rpm-rs rpmrepo-metadata"

appel() { # $1 = chemin d'API GitHub, $2 = filtre jq (ou vide), $3 = sortie ; 0 si 200, 1 si 404, arrêt sinon
  local e=$W/gh-erreur.txt c
  if [ -n "$2" ]; then gh api "$1" --jq "$2" > "$3" 2> "$e" && return 0
  else gh api "$1" > "$3" 2> "$e" && return 0; fi
  c=$(grep -o -m1 -E 'HTTP [0-9]{3}' "$e" | awk '{print $2}' || true)
  [ "${c:-}" = 404 ] && return 1
  echo "KO   $1 : HTTP ${c:-sans-code}, arrêt"; exit 1
}

web() { # $1 = URL, $2 = sortie, $3 = bloquant (oui|non) ; CODE ; 0 si 200, 1 sinon ; redirection suivie une fois, même hôte seul
  local u=$1 r h n=0
  while :; do
    r=$(toile -sS --proto '=https' --max-time 60 --max-filesize 20000000 -o "$2" -w '%{http_code} %{redirect_url}' "$u") || r="erreur -"
    CODE=${r%% *}
    case $CODE in
      200) return 0 ;;
      404) return 1 ;;
      301|302|307|308)
        h=${r#* }
        if [ "$n" = 0 ] && [ "${h%%://*}" = https ] && [ "$(echo "$h" | cut -d/ -f3)" = "$(echo "$u" | cut -d/ -f3)" ]; then
          echo "  redirection $CODE de $u vers $h (même hôte, suivie)"; u=$h; n=1; continue
        fi ;;
    esac
    [ "$3" = non ] && return 1
    echo "KO   $u : HTTP $CODE ${r#* }, arrêt"; exit 1
  done
}

docs() { # $1 = dépôt, $2 = étiquette, $3 = motif des chemins
  local r=$1 e=$2 f n=0 k m t
  echo "## $r à $e : documentation"
  appel "repos/$r/git/trees/$e?recursive=1" '.tree[] | select(.type == "blob") | .path' "$W/arbre-${r#*/}.txt" || { echo "  arbre : HTTP 404"; return 0; }
  grep -E '^docs/.*\.(md|rst|txt)$' "$W/arbre-${r#*/}.txt" | grep -i -E "$3" > "$W/docs-tous-${r#*/}.txt" || true
  t=$(wc -l < "$W/docs-tous-${r#*/}.txt")
  head -15 "$W/docs-tous-${r#*/}.txt" > "$W/docs-${r#*/}.txt"
  echo "  arbre : HTTP 200, $(wc -l < "$W/arbre-${r#*/}.txt") fichiers ; sous docs/ et retenus par le motif : $t ; lus : $(wc -l < "$W/docs-${r#*/}.txt") ; écartés : $((t > 15 ? t - 15 : 0))"
  [ "$t" -gt 15 ] && tail -n +16 "$W/docs-tous-${r#*/}.txt" | sed 's/^/    écarté : /'
  while read -r f; do
    [ -n "$f" ] || continue
    n=$((n + 1))
    lire "$r" "$f" "$e" "$W/doc-${r#*/}-$n.txt" 'postgres redis valkey nginx apache required optional CACHE_ENABLED REDIS mirror_complete signing_service signature'
  done < "$W/docs-${r#*/}.txt"
}

lire() { # $1 = dépôt, $2 = chemin, $3 = étiquette, $4 = sortie, $5 = mots
  local k m
  if appel "repos/$1/contents/$2?ref=$3" .content "$W/d.b64"; then
    base64 -d < "$W/d.b64" > "$4"
    echo "  $2 : HTTP 200, $(wc -l < "$4") lignes"
    for k in $5; do
      m=$(grep -c -i -- "$k" "$4" || true)
      [ "$m" = 0 ] && continue
      echo "    « $k » : $m ligne(s)"
      grep -i -- "$k" "$4" | sed 's/^[[:space:]]*//' | cut -c1-150 | head -3 | sed 's/^/      /'
    done
  else echo "  $2 : HTTP 404"; fi
}

reglages() {
  echo "## pulp/pulpcore à 3.125.1 : réglages par défaut"
  local f=pulpcore/app/settings.py
  if grep -qx "$f" "$W/arbre-pulpcore.txt"; then lire pulp/pulpcore "$f" 3.125.1 "$W/settings.py" 'CACHE_ENABLED REDIS_URL REDIS_HOST DATABASES ENGINE WORKER_TYPE'
  else echo "  $f absent de l'arbre"; fi
}

roues() {
  echo "## pypi.org : version admise par la plage déclarée, puis roue pour CPython 3.13 sur Linux x86_64 (indice)"
  python3 -I - "$PF/pulpcore-pyproject.toml" "$PF/pulp_rpm-pyproject.toml" $DEPS > "$W/plages.tsv" <<'PY'
import re, sys, tomllib
deps = {}
for f in sys.argv[1:3]:
    for x in tomllib.load(open(f, 'rb'))['project'].get('dependencies', []):
        m = re.match(r'\s*([A-Za-z0-9_.\-]+)(\[[^\]]*\])?\s*(.*)$', x)
        n = re.sub(r'[-_.]+', '-', m.group(1)).lower()
        deps[n] = m.group(3).strip()
deps['psycopg-binary'] = deps.get('psycopg', '')
for n in sys.argv[3:]:
    print(f"{n}\t{deps.get(n, '?')}")
print("pulpcore\t==3.125.1"); print("pulp-rpm\t==3.39.5")
PY
  local n s
  while IFS=$'\t' read -r n s; do
    if web "https://pypi.org/pypi/$n/json" "$W/pypi-$n.json" oui; then
      python3 -I - "$W/pypi-$n.json" "$n" "$s" <<'PY'
import json, re, sys
d = json.load(open(sys.argv[1])); n, spec = sys.argv[2], sys.argv[3]
def num(v):
    return tuple(int(x) for x in v.split('.')) if re.fullmatch(r'\d+(\.\d+)*', v) else None
def cmp(a, b):
    l = max(len(a), len(b)); a = a + (0,) * (l - len(a)); b = b + (0,) * (l - len(b))
    return (a > b) - (a < b)
def admis(v, spec):
    for c in [c.strip() for c in spec.split(',') if c.strip()]:
        m = re.match(r'(~=|==|!=|>=|<=|>|<)\s*(\S+)$', c)
        if not m: return None
        op, w = m.groups(); wv = num(w)
        if wv is None: return None
        r = cmp(v, wv)
        if op == '>=' and r < 0 or op == '>' and r <= 0 or op == '<=' and r > 0 or op == '<' and r >= 0: return False
        if op == '==' and r != 0 or op == '!=' and r == 0: return False
        if op == '~=' and (r < 0 or v[:len(wv) - 1] != wv[:len(wv) - 1]): return False
    return True
vs = [(num(v), v) for v in d['releases'] if num(v) and d['releases'][v]]
bons = [x for x in vs if admis(x[0], spec)]
if spec == '?' or any(admis(x[0], spec) is None for x in vs[:1]):
    print(f"  {n} : plage « {spec} » non comprise par le comparateur minimal"); sys.exit(0)
if not bons:
    print(f"  {n} : aucune version publiée dans « {spec} »"); sys.exit(0)
v = max(bons, key=lambda x: x[0])[1]
def utilisable(f):
    if not f.endswith('.whl'): return None
    p = f[:-4].split('-')
    py, abi, plat = p[-3], p[-2], p[-1]
    if abi == 'none' and plat == 'any' and any(t.startswith('py3') for t in py.split('.')): return 'pure Python'
    if not ('x86_64' in plat and ('manylinux' in plat or 'musllinux' not in plat and 'linux' in plat)): return None
    if 'manylinux' not in plat: return None
    if abi == 'cp313' and 'cp313' in py.split('.'): return 'roue cp313'
    if abi == 'abi3' and any(re.fullmatch(r'cp3(\d+)', t) and int(t[3:]) <= 13 for t in py.split('.')): return 'roue abi3'
    return None
def genre(v):
    fs = [u['filename'] for u in d['releases'][v]]
    k = sorted({utilisable(f) for f in fs} - {None})
    return fs, k
fs, k = genre(v)
avec = [x for x in sorted(bons, key=lambda x: x[0], reverse=True) if genre(x[1])[1]]
lic = (d['info'].get('license_expression') or d['info'].get('license') or '-').replace('\n', ' ')[:40]
print(f"  {n} {v} (plage « {spec} ») : {len(fs)} fichier(s) ; {', '.join(k) if k else ('source seule' if fs and all(f.endswith(('.tar.gz', '.zip')) for f in fs) else 'aucune roue utilisable')} ; "
      f"plus haute version admise avec roue utilisable : {avec[0][1] + ' (' + ', '.join(genre(avec[0][1])[1]) + ')' if avec else 'AUCUNE (compilation depuis la source)'} ; licence de la dernière version : {lic}")
PY
    else echo "  $n : HTTP $CODE"; fi
  done < "$W/plages.tsv"
}

provenance() {
  echo "## pypi.org : attestations de provenance (API d'intégrité ; code noté, jamais bloquant)"
  local p v f
  for p in "pulpcore 3.125.1" "pulp-rpm 3.39.5"; do
    set -- $p
    [ -s "$W/pypi-$1.json" ] || { echo "  $1 : JSON absent"; continue; }
    for f in $(python3 -I -c 'import json, sys; print(" ".join(u["filename"] for u in json.load(open(sys.argv[1]))["releases"].get(sys.argv[2], []) if u["filename"].endswith(".whl")))' "$W/pypi-$1.json" "$2"); do
      if web "https://pypi.org/integrity/$1/$2/$f/provenance" "$W/prov-$f.json" non; then
        echo "  $1 $2 $f : provenance HTTP 200 ($(python3 -I -c 'import json, sys; print(len(json.load(open(sys.argv[1])).get("attestation_bundles", [])), "lot(s)")' "$W/prov-$f.json" 2>/dev/null || echo 'JSON illisible'))"
      else echo "  $1 $2 $f : provenance HTTP $CODE"; fi
    done
  done
}

postgresql() {
  echo "## www.postgresql.org : projet amont (le paquet qui tournerait serait postgresql-17 17.11 de Debian 13)"
  local u n
  for u in about/licence/ versions.json support/security/ support/versioning/ community/contributors/; do
    n=$(echo "$u" | tr '/.' '__')
    if web "https://www.postgresql.org/$u" "$W/pg-$n" oui; then
      echo "  /$u : HTTP 200, $(wc -c < "$W/pg-$n") octets"
      case $u in
        about/licence/) echo "    lignes citant « PostgreSQL License » : $(grep -ci 'postgresql licen' "$W/pg-$n" || true) ; « permission to use, copy, modify » : $(grep -ci 'permission to use, copy, modify' "$W/pg-$n" || true)" ;;
        versions.json) python3 -I - "$W/pg-$n" <<'PY' || echo "    versions.json illisible"
import json, sys
d = json.load(open(sys.argv[1]))
s = [v for v in d if v.get('supported')]
print(f"    branches : {len(d)} ; maintenues : {len(s)} ; " + "; ".join(f"{v.get('major')}.{v.get('latestMinor')} du {v.get('relDate', '?')}" for v in s[:6]))
PY
          ;;
        support/security/) echo "    CVE distinctes citées : $(grep -o -E 'CVE-[0-9]{4}-[0-9]+' "$W/pg-$n" | sort -u | wc -l) ; de 2026 : $(grep -o -E 'CVE-2026-[0-9]+' "$W/pg-$n" | sort -u | wc -l) ; de 2025 : $(grep -o -E 'CVE-2025-[0-9]+' "$W/pg-$n" | sort -u | wc -l) (délai de correction : non mesuré par ce compte)" ;;
        support/versioning/) echo "    lignes citant « minor » : $(grep -ci minor "$W/pg-$n" || true) ; « five years » : $(grep -ci 'five years' "$W/pg-$n" || true) ; « quarter » : $(grep -ci quarter "$W/pg-$n" || true)" ;;
        community/contributors/) echo "    lignes citant « Core Team » : $(grep -ci 'core team' "$W/pg-$n" || true) (employeurs : à lire dans la page, non comptés ici)" ;;
      esac
    else echo "  /$u : HTTP $CODE"; fi
  done
}

releve() {
  docs pulp/pulpcore 3.125.1 'install|setting|configur|cache|redis|webserver|nginx|deploy'
  reglages
  docs pulp/pulp_rpm 3.39.5 'install|setting|configur|sync|mirror|sign|publish'
  roues
  postgresql
  provenance
}

etape_lecture() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  W=$C/pulp-lecture-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$W"
  echo "dossier : $(court "$W") ; pyproject lus dans $(court "$PF")"
  releve
}

etape_banc() {
  local i; i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')
  [ "$i" = 'lo ' ] || { echo "KO   le banc doit tourner sans réseau (interfaces : $i)"; exit 1; }
  W=$C/j3/pulp-lecture-banc-$(date -u +%Y%m%dT%H%M%SZ); local F=$W/doublure; mkdir -p "$F"
  echo "sortie du banc : $(court "$W") ; interfaces : $i"
  printf 'PostgreSQL is required.\nRedis is optional, see CACHE_ENABLED.\n' > "$F/install.md"
  printf 'CACHE_ENABLED = False\nREDIS_URL = None\n' > "$F/settings.py"
  python3 -I - "$F" <<'PY'
import json, os, sys
f = sys.argv[1]
def w(n, d): json.dump(d, open(os.path.join(f, n), 'w'))
w('solv.json', {'info': {'version': '0.8.0', 'license': 'BSD'}, 'releases': {
    '0.7.30': [{'filename': 'solv-0.7.30-cp313-cp313-manylinux_2_28_x86_64.whl'}],
    '0.7.35': [{'filename': 'solv-0.7.35-cp313t-cp313t-manylinux_2_28_x86_64.whl'}],
    '0.8.0': [{'filename': 'solv-0.8.0-cp313-cp313-manylinux_2_28_x86_64.whl'}]}})
w('jq.json', {'info': {'version': '1.13', 'license': 'BSD'}, 'releases': {
    '1.10.0': [{'filename': 'jq-1.10.0-cp314-abi3-manylinux_2_28_x86_64.whl'}], '1.13.1': [{'filename': 'jq-1.13.1.tar.gz'}]}})
w('pulpcore.json', {'info': {'version': '3.126.0', 'license': 'GPL-2.0-or-later'}, 'releases': {
    '3.125.1': [{'filename': 'pulpcore-3.125.1-py3-none-any.whl'}], '3.126.0': [{'filename': 'pulpcore-3.126.0-py3-none-any.whl'}]}})
w('prov.json', {'attestation_bundles': [{}]})
w('versions.json', [{'major': '18', 'latestMinor': '1', 'relDate': '2026-11-13', 'supported': True}, {'major': '12', 'latestMinor': '22', 'relDate': '2024-11-21', 'supported': False}])
PY
  printf '<p>CVE-2026-0001 CVE-2026-0001 CVE-2025-0002</p>' > "$F/pg.html"
  PF=$F; printf '[project]\ndependencies = ["jq>=1.6.0,<1.14.0"]\n' > "$F/pulpcore-pyproject.toml"; printf '[project]\ndependencies = ["solv~=0.7.21"]\n' > "$F/pulp_rpm-pyproject.toml"
  gh() {
    case $2 in
      repos/pulp/pulpcore/git/trees/*) printf 'docs/admin/install.md\nrequirements.txt\npulpcore/app/settings.py\n' ;;
      repos/pulp/pulpcore/contents/docs/admin/install.md*) base64 -w0 < "$F/install.md" ;;
      repos/pulp/pulpcore/contents/pulpcore/app/settings.py*) base64 -w0 < "$F/settings.py" ;;
      repos/pulp/pulp_rpm/git/trees/*) echo "gh: Not Found (HTTP 404)" >&2; return 1 ;;
      *) echo "gh: chemin imprévu (HTTP 599)" >&2; return 1 ;;
    esac
  }
  toile() {
    local o="" u=""; while [ $# -gt 0 ]; do case $1 in -o) o=$2; shift 2 ;; -w|--max-time|--max-filesize|--proto) shift 2 ;; *) u=$1; shift ;; esac; done
    case $u in
      https://pypi.org/pypi/solv/json) cp "$F/solv.json" "$o"; printf '200 ' ;;
      https://pypi.org/pypi/jq/json) printf '301 https://pypi.org/pypi/JQ/json' ;;
      https://pypi.org/pypi/JQ/json) cp "$F/jq.json" "$o"; printf '200 ' ;;
      https://pypi.org/pypi/pulpcore/json) cp "$F/pulpcore.json" "$o"; printf '200 ' ;;
      https://pypi.org/integrity/pulpcore/*) cp "$F/prov.json" "$o"; printf '200 ' ;;
      https://pypi.org/integrity/*) printf '406 ' ;;
      https://pypi.org/pypi/ailleurs/json) printf '302 https://exemple.invalid/x' ;;
      https://pypi.org/pypi/*) printf '404 ' ;;
      https://www.postgresql.org/versions.json) cp "$F/versions.json" "$o"; printf '200 ' ;;
      https://www.postgresql.org/support/security/) cp "$F/pg.html" "$o"; printf '200 ' ;;
      *) printf '404 ' ;;
    esac
  }
  local ok=0
  DEPS="solv jq"
  releve | tee "$W/releve.out"
  grep -q 'retenus par le motif : 1 ; lus : 1' "$W/releve.out" && echo "OK   documentation : docs/ seul (requirements.txt écarté par le chemin)" || ok=1
  grep -q '« CACHE_ENABLED » : 1' "$W/releve.out" && grep -q 'settings.py : HTTP 200' "$W/releve.out" && echo "OK   réglages par défaut lus" || ok=1
  grep -q 'solv 0.7.35 (plage « ~=0.7.21 ») : 1 fichier(s) ; aucune roue utilisable ; plus haute version admise avec roue utilisable : 0.7.30 (roue cp313)' "$W/releve.out" && echo "OK   plage ~= : 0.8.0 exclu ; 0.7.35 (cp313t seul) sans roue, 0.7.30 retenue avec roue" || ok=1
  grep -q 'redirection 301 de https://pypi.org/pypi/jq/json' "$W/releve.out" && grep -q 'jq 1.13.1 (plage « >=1.6.0,<1.14.0 ») : 1 fichier(s) ; source seule ; plus haute version admise avec roue utilisable : AUCUNE' "$W/releve.out" && echo "OK   redirection même hôte suivie ; cp314-abi3 refusée pour CPython 3.13 ; source seule" || ok=1
  grep -q 'pulpcore 3.125.1 (plage « ==3.125.1 ») : 1 fichier(s) ; pure Python' "$W/releve.out" && echo "OK   version épinglée retenue, pas la dernière" || ok=1
  grep -q 'provenance HTTP 200 (1 lot(s))' "$W/releve.out" && echo "OK   provenance lue" || ok=1
  grep -q 'branches : 2 ; maintenues : 1 ; 18.1 du 2026-11-13' "$W/releve.out" && grep -q '/about/licence/ : HTTP 404' "$W/releve.out" && echo "OK   versions.json lu, 404 noté" || ok=1
  DEPS="ailleurs"
  if ( roues ) > "$W/ailleurs.out" 2>&1; then ok=1; echo "KO   redirection vers un autre hôte admise"; else grep '^KO' "$W/ailleurs.out"; fi
  [ "$ok" = 0 ] && echo "OK   banc tenu" || { echo "KO   banc non tenu"; exit 1; }
}

for e in "$@"; do
  echo "# j3-pulp-lecture.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  echo "# fin $(date -u +%FT%TZ)"
done
