#!/usr/bin/env bash
# Brique 14, J3 (« Sur l'hôte », 2026-12-03T10:02:49Z) : verrou des dépendances Python de Pulp (pulpcore 3.125.1, pulp-rpm 3.39.5)
# par le résolveur de pip, sans rien installer : pip install --dry-run --report, roues seules (--only-binary=:all:, aucune
# compilation), puis un fichier de verrou « nom==version --hash=sha256:… » tiré du rapport.
# L'outil : un venv sous ~/.cache/supply-chain-poc/14/j3/pip-outil, créé avec le pip 25.3 embarqué par le CPython 3.13.12 de mise
# (ensurepip, sans réseau). pip tourne isolé (--isolated : ni fichier de configuration ni variable d'environnement ; --no-input,
# --disable-pip-version-check en options), avec un index explicite (https://pypi.org/simple) et un cache sous le dossier de sortie
# (pas ~/.cache/pip) ; « pip config debug » est archivé. timeout de 1800 s.
#   banc   hors ligne, à jouer sous « unshare --map-auto --map-root-user --net » : création du venv ; témoin, la résolution échoue
#          sans index ; un VRAI rapport de pip, produit hors ligne sur la roue de pip embarquée (--find-links), lu par la même
#          fonction (hôte admis : file) ; rapports fabriqués fautifs refusés (sans sha256, autre hôte, non-roue).
#   verrou REQUÊTES EXTERNES, ACCORD NOMMÉ (ACCORD='<réponse>') : pypi.org (pages d'index) et files.pythonhosted.org (métadonnées
#          des roues ; pip tire la roue entière quand l'index ne sert pas ses métadonnées à part, sans plafond). Aucun paquet
#          installé ; le rapport et le verrou vont dans ~/.cache/supply-chain-poc/14/j3/verrou-<horodatage>/, le verrou est
#          recopié dans resultats/ pour être commité.
# Usage (racine du dépôt) : [ACCORD='…'] bash poc/bricks/14-snapshots-distro/j3-pulp-verrou.sh <banc|verrou> > poc/bricks/14-snapshots-distro/resultats/j3-pulp-verrou-<étape>.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
J=$HOME/.cache/supply-chain-poc/14/j3
court() { echo "~/${1#"$HOME"/}"; }

outil() { # $1 = dossier du venv
  [ -x "$1/bin/pip" ] || python3 -m venv "$1"
  echo "venv : $(court "$1") ; $("$1/bin/python" --version) ; $("$1/bin/pip" --version | cut -d' ' -f1-2)"
}

PIPO=(--isolated --no-input --disable-pip-version-check)

verrou_de() { # $1 = rapport JSON de pip, $2 = verrou à écrire, $3 = hôte admis (files.pythonhosted.org, ou « file » au banc)
  python3 -I - "$1" "$2" "$3" <<'PY'
import json, sys, urllib.parse
r = json.load(open(sys.argv[1]))
l, ko, hotes = [], 0, set()
for x in r.get('install', []):
    m = x.get('metadata', {}); n, v = m.get('name'), m.get('version')
    di = x.get('download_info', {}); u = di.get('url', '')
    h = di.get('archive_info', {}).get('hashes', {}).get('sha256')
    pu = urllib.parse.urlparse(u); hote = pu.hostname if pu.scheme == 'https' else pu.scheme; hotes.add(hote)
    if not h: print(f"KO   {n} {v} : pas de sha256"); ko = 1; continue
    if hote != sys.argv[3]: print(f"KO   {n} {v} : adresse {u}"); ko = 1; continue
    if not u.endswith('.whl'): print(f"KO   {n} {v} : pas une roue ({u.rsplit('/', 1)[-1]})"); ko = 1; continue
    l.append(f"{n}=={v} --hash=sha256:{h}")
open(sys.argv[2], 'w').write('\n'.join(sorted(l, key=str.lower)) + '\n')
print(f"rapport : pip {r.get('pip_version')} ; {len(r.get('install', []))} paquets ; hôtes : {' '.join(sorted(h or '-' for h in hotes))}")
print(f"verrou : {len(l)} lignes")
sys.exit(ko)
PY
}

etape_banc() {
  local i; i=$(awk 'NR > 2 {sub(":", "", $1); print $1}' /proc/self/net/dev | tr '\n' ' ')
  [ "$i" = 'lo ' ] || { echo "KO   le banc doit tourner sans réseau (interfaces : $i)"; exit 1; }
  local B=$J/verrou-banc-$(date -u +%Y%m%dT%H%M%SZ); mkdir -p "$B/vide"
  echo "sortie du banc : $(court "$B") ; interfaces : $i"
  outil "$J/pip-outil"
  "$J/pip-outil/bin/pip" "${PIPO[@]}" config debug > "$B/config.txt" 2>&1; echo "pip config debug : $(grep -c 'exists: True' "$B/config.txt" || true) fichier(s) de configuration présent(s)"
  echo "## témoin : sans index, la résolution échoue"
  if "$J/pip-outil/bin/pip" "${PIPO[@]}" install --dry-run --ignore-installed --only-binary=:all: --no-index --find-links "$B/vide" \
       --report "$B/rapport.json" pulpcore==3.125.1 > "$B/pip.out" 2>&1; then echo "KO   résolution passée sans index"; exit 1; fi
  echo "OK   résolution sans index refusée : $(grep -m1 -i -E 'error|no matching' "$B/pip.out" | cut -c1-120)"
  echo "## vrai rapport de pip, hors ligne, sur la roue de pip embarquée"
  local E; E=$("$J/pip-outil/bin/python" -I -c 'import ensurepip, os; print(os.path.join(os.path.dirname(ensurepip.__file__), "_bundled"))')
  echo "roues embarquées : $(ls "$E" | tr '\n' ' ')"
  "$J/pip-outil/bin/pip" "${PIPO[@]}" install --dry-run --ignore-installed --only-binary=:all: --no-index --find-links "$E" \
    --cache-dir "$B/cache" --report "$B/vrai.json" pip==25.3 > "$B/vrai.out" 2>&1 || { echo "KO   rapport réel non produit"; tail -3 "$B/vrai.out"; exit 1; }
  verrou_de "$B/vrai.json" "$B/vrai.txt" file && grep -q '^pip==25.3 --hash=sha256:[0-9a-f]\{64\}$' "$B/vrai.txt" && echo "OK   rapport réel de pip 25.3 : sha256 lu sous archive_info.hashes ($(cat "$B/vrai.txt" | cut -c1-40)…)" || { echo "KO   rapport réel illisible"; exit 1; }
  echo "## lecture de rapports fabriqués"
  python3 -I - "$B" <<'PY'
import json, os, sys
b = sys.argv[1]
def e(n, v, u, h): return {'metadata': {'name': n, 'version': v}, 'download_info': {'url': u, 'archive_info': ({'hashes': {'sha256': h}} if h else {})}}
ok = {'pip_version': '25.3', 'install': [e('a', '1', 'https://files.pythonhosted.org/x/a-1-py3-none-any.whl', '0' * 64)]}
json.dump(ok, open(os.path.join(b, 'ok.json'), 'w'))
json.dump({'pip_version': '25.3', 'install': ok['install'] + [e('b', '2', 'https://files.pythonhosted.org/x/b-2-py3-none-any.whl', None)]}, open(os.path.join(b, 'sans-hash.json'), 'w'))
json.dump({'pip_version': '25.3', 'install': ok['install'] + [e('c', '3', 'https://ailleurs.example/c-3-py3-none-any.whl', '1' * 64)]}, open(os.path.join(b, 'ailleurs.json'), 'w'))
json.dump({'pip_version': '25.3', 'install': ok['install'] + [e('d', '4', 'https://files.pythonhosted.org/x/d-4.tar.gz', '2' * 64)]}, open(os.path.join(b, 'source.json'), 'w'))
PY
  verrou_de "$B/ok.json" "$B/ok.txt" files.pythonhosted.org && grep -qx "a==1 --hash=sha256:$(printf '0%.0s' $(seq 64))" "$B/ok.txt" && echo "OK   rapport valide : verrou écrit" || { echo "KO   rapport valide"; exit 1; }
  local f
  for f in sans-hash ailleurs source; do
    if verrou_de "$B/$f.json" "$B/$f.txt" files.pythonhosted.org > "$B/$f.out"; then echo "KO   $f admis"; exit 1; else echo "OK   $f refusé : $(grep '^KO' "$B/$f.out")"; fi
  done
  echo "OK   banc tenu"
}

etape_verrou() {
  [ -n "${ACCORD:-}" ] || { echo "KO   accord nommé absent (ACCORD)"; exit 1; }
  echo "accord : « $ACCORD »"
  local O=$J/verrou-$(date -u +%Y%m%dT%H%M%SZ) t0 rc=0; mkdir -p "$O"
  echo "sortie : $(court "$O")"
  outil "$J/pip-outil"
  "$J/pip-outil/bin/pip" "${PIPO[@]}" config debug > "$O/config.txt" 2>&1; echo "pip config debug : $(grep -c 'exists: True' "$O/config.txt" || true) fichier(s) de configuration présent(s)"
  t0=$(date +%s)
  timeout 1800 "$J/pip-outil/bin/pip" "${PIPO[@]}" -v install --dry-run --ignore-installed --only-binary=:all: --index-url https://pypi.org/simple \
    --cache-dir "$O/cache" --report "$O/rapport.json" pulpcore==3.125.1 pulp-rpm==3.39.5 > "$O/pip.out" 2>&1 || rc=$?
  echo "pip : code $rc en $(( $(date +%s) - t0 )) s"
  echo "roues entières tirées (métadonnées non servies à part) : $(grep -c -E '^ *Downloading .*\.whl ' "$O/pip.out" || true) ; métadonnées seules : $(grep -c -i 'metadata' "$O/pip.out" || true) ligne(s)"
  grep -E '^ *Downloading .*\.whl ' "$O/pip.out" | sed 's/^ */  /' | cut -c1-150 | head -10 || true
  echo "cache de pip après la résolution : $(find "$O/cache" -type f -printf '%s\n' 2>/dev/null | awk '{s += $1} END {print s + 0}') octets"
  [ "$rc" = 0 ] || { grep -i -E 'error' "$O/pip.out" | head -5 | sed 's/^/  /'; exit 1; }
  verrou_de "$O/rapport.json" "$O/verrou.txt" files.pythonhosted.org
  cp "$O/verrou.txt" "$here/resultats/j3-pulp-verrou.txt"
  echo "verrou recopié : resultats/j3-pulp-verrou.txt, sha256 $(sha256sum "$O/verrou.txt" | cut -c1-64)"
  grep -i -E '^(pulpcore|pulp-rpm|psycopg|createrepo|solv|rpm-rs|pysequoia|django|cryptography)[-_a-z]*==' "$O/verrou.txt" | cut -d' ' -f1 | sed 's/^/  /'
}

for e in "$@"; do
  echo "# j3-pulp-verrou.sh $e, début $(date -u +%FT%TZ)"
  "etape_$e"
  echo "# fin $(date -u +%FT%TZ)"
done
