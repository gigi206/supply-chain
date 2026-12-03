#!/usr/bin/env bash
# Brique 14, J3 : relecture hors ligne du cache de pip du premier passage du verrou (« Lance le verrouillage », 2026-12-03T10:09:42Z).
# Les corps de réponse sont décompressés (brut, gzip ou zlib). Pour chaque page d'index (JSON « simple » de PyPI) : nom, nombre de
# roues et de sources, dernière version et date de son dépôt, requires-python. Rien n'est téléchargé.
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-verrou-cache.sh > poc/bricks/14-snapshots-distro/resultats/j3-verrou-cache.log 2>&1
set -euo pipefail
export LC_ALL=C
O=$(find "$HOME/.cache/supply-chain-poc/14/j3" -maxdepth 1 -type d -name 'verrou-2*' | sort | tail -1)
echo "# j3-verrou-cache.sh, début $(date -u +%FT%TZ)"
echo "cache relu : ~/${O#"$HOME"/}/cache"
python3 -I - "$O/cache" <<'PY'
import glob, gzip, json, os, sys, zlib
pages, meta, autres = [], 0, 0
for f in sorted(glob.glob(os.path.join(sys.argv[1], '**', '*.body'), recursive=True)):
    b = open(f, 'rb').read(); d = None; m = False
    for dec in (lambda x: x, gzip.decompress, zlib.decompress):
        try: t = dec(b)
        except Exception: continue
        if t.startswith(b'Metadata-Version'): m = True; break
        try: d = json.loads(t); break
        except Exception: pass
    if d is not None: pages.append(d)
    elif m: meta += 1
    else: autres += 1
print(f"corps : {len(pages) + meta + autres} ; pages d'index : {len(pages)} ; métadonnées de roue : {meta} ; autres : {autres}")
for d in sorted(pages, key=lambda d: d.get('name', '')):
    fs = [f for f in d.get('files', []) if not f.get('yanked')]
    w = sum(f['filename'].endswith('.whl') for f in fs); s = sum(f['filename'].endswith(('.tar.gz', '.zip')) for f in fs)
    up = max((f.get('upload-time') or '')[:10] for f in fs) if fs else '-'
    print(f"  {d.get('name')} : {w} roue(s), {s} source(s) ; dernière version {(d.get('versions') or ['-'])[-1]} ; dernier dépôt {up}")
PY
echo "# fin $(date -u +%FT%TZ)"
