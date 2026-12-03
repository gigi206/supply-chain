#!/usr/bin/env bash
# Brique 14, J3 : lectures locales avant la question du lieu du banc de Pulp, sans accord (aucune requête réseau, rien d'installé).
#   1. Installation documentée sans image : chemins de l'arbre de pulpcore 3.125.1 (lu à 09:45) qui citent l'installation ;
#      points d'entrée de pulpcore ; réglage requis ; version minimale de PostgreSQL citée dans la documentation lue.
#   2. PostgreSQL de l'hôte : apt-get -s install postgresql, sur les listes locales, sans réseau ni privilège réel (unshare --net
#      --map-root-user) ; version proposée, paquets ajoutés, taille ; comparée à versions.json (lu à 09:45).
#   3. sc-stockage : sources apt et sortie réseau d'après le dépôt (aucune connexion à la VM).
#   4. Provenance PyPI de pulpcore et pulp-rpm : identité attestée (éditeur de confiance) lue dans les fichiers en cache.
#   5. systemd-run --user : une unité bornée à 2 CPU et 6 Gi couvre-t-elle tout un arbre de processus ? (unité éphémère, sans réseau
#      requis, retirée à la fin.)
#   6. pulp_rpm : politiques de téléchargement citées dans create_sync_publish.md (lu à 09:45).
# Usage (racine du dépôt) : bash poc/bricks/14-snapshots-distro/j3-forme-lectures.sh > poc/bricks/14-snapshots-distro/resultats/j3-forme-lectures.log 2>&1
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
repo=$(cd "$here/../../.." && pwd)
C=$HOME/.cache/supply-chain-poc/14
L=$(find "$C" -maxdepth 1 -type d -name 'pulp-lecture-2*' | sort | tail -1)
PF=$(find "$C" -maxdepth 1 -type d -name 'pulp-forme-*' | sort | tail -1)
court() { echo "~/${1#"$HOME"/}"; }
echo "# j3-forme-lectures.sh, début $(date -u +%FT%TZ)"
echo "lectures en cache : $(court "$L") ; $(court "$PF")"

echo "## 1. installation documentée sans image (pulpcore 3.125.1)"
echo "chemins sous docs/ citant install, pypi, systemd, quickstart, deploy ou service : $(grep -E '^docs/' "$L/arbre-pulpcore.txt" | grep -c -i -E 'install|pypi|systemd|quickstart|deploy|service' || true)"
grep -E '^docs/' "$L/arbre-pulpcore.txt" | grep -i -E 'install|pypi|systemd|quickstart|deploy|service' | sed 's/^/  /' || true
echo "points d'entrée de pulpcore (pyproject) :"
sed -n '/^\[project.scripts\]/,/^\[/p' "$PF/pulpcore-pyproject.toml" | grep '=' | sed 's/^/  /'
echo "réglage requis (docs/admin/reference/settings.md) :"
f=$(grep -l 'one required setting' "$L"/doc-pulpcore-*.txt | head -1)
grep -A2 'one required setting' "$f" | grep -o '`[A-Z_]*' | tr -d '`' | sed 's/^/  /'
echo "clé de chiffrement de la base (db-encryption.md) : lignes citant DB_ENCRYPTION_KEY : $(cat "$L"/doc-pulpcore-*.txt | grep -c DB_ENCRYPTION_KEY || true)"
echo "version minimale de PostgreSQL citée dans la documentation et les réglages lus : $(cat "$L"/doc-pulpcore-*.txt "$L/settings.py" | grep -c -i -E 'postgres(ql)? *(version)? *[>=]* *1[0-9]' || true) ligne(s)"

echo "## 2. PostgreSQL pour l'hôte (apt-get -s, listes locales, sans réseau)"
. /etc/os-release; echo "hôte : $PRETTY_NAME ; listes apt modifiées le $(stat -c %y /var/lib/apt/lists/ 2>/dev/null | cut -c1-19)"
unshare --map-auto --map-root-user --net apt-get -s -o Debug::NoLocking=1 install postgresql > "$C/j2/apt-postgresql.txt" 2>&1 || true
echo "paquets ajoutés : $(grep -c '^Inst ' "$C/j2/apt-postgresql.txt" || true)"
grep -E '^Inst (postgresql|postgresql-[0-9]+|libpq5|postgresql-common) ' "$C/j2/apt-postgresql.txt" | sed 's/^/  /' || true
v=$(grep -E '^Inst postgresql-[0-9]+ ' "$C/j2/apt-postgresql.txt" | head -1 | grep -o '([^ ]*' | tr -d '(' || true)
am=$(python3 -I - "$L/pg-versions_json" <<'PY'
import json, sys
print("; ".join(str(v["major"]) + "." + str(v["latestMinor"]) for v in json.load(open(sys.argv[1])) if v.get("supported")))
PY
)
echo "version proposée : ${v:-non lue} ; amont (versions.json du 03/12) : $am ; taille : non annoncée par la simulation"

echo "## 3. sc-stockage (dépôt seulement)"
grep -n -E 'apt-get (update|install)' "$repo/poc/bricks/08-trust-plane/stockage.sh" | sed 's/^/  stockage.sh:/' | cut -c1-160
grep -n 'sortie NAT' "$repo/poc/bricks/08-trust-plane/controles.sh" | sed 's/^/  controles.sh:/' | cut -c1-160
echo "  sources apt de la VM (dépôt) : $(grep -rl -E 'sources.list|deb.debian.org' "$repo/poc/bricks/08-trust-plane/cloud-init" 2>/dev/null | wc -l) fichier(s) de cloud-init les citant"
echo "  sortie de la VM vers pypi.org et dl.rockylinux.org : non lue (Cilium et pare-feu d'hôte posés par une autre session) ; mémoire occupée par Forgejo et Zot : non trouvée dans les journaux archivés"

echo "## 4. provenance PyPI : identité attestée"
for f in "$L"/prov-*.json; do
  python3 -I - "$f" <<'PY'
import json, os, sys
d = json.load(open(sys.argv[1]))
for b in d.get('attestation_bundles', []):
    p = b.get('publisher', {})
    print(f"  {os.path.basename(sys.argv[1])[5:-5]} : éditeur {p.get('kind')} {p.get('repository')} {p.get('workflow')} {p.get('environment') or ''} ; attestations : {len(b.get('attestations', []))}")
PY
done
echo "  vérification cryptographique : non faite (outil pypi-attestations non installé)"

echo "## 5. systemd-run --user : un arbre de processus sous une seule borne"
u=banc14-borne-$$
systemd-run --user --quiet --unit="$u" -p CPUQuota=200% -p MemoryMax=6G --collect --wait sh -c '
  sleep 3 & sh -c "sleep 3" &
  g=$(cut -d: -f3 /proc/self/cgroup); echo "  cgroup : $g"
  echo "  memory.max : $(cat /sys/fs/cgroup$g/memory.max) ; cpu.max : $(cat /sys/fs/cgroup$g/cpu.max)"
  echo "  processus dans le cgroup : $(wc -l < /sys/fs/cgroup$g/cgroup.procs) (shell, deux enfants, petit-enfant)"
  wait' > "$C/j2/systemd-run.txt" 2>&1 || echo "  systemd-run en échec : $(tail -1 "$C/j2/systemd-run.txt")"
cat "$C/j2/systemd-run.txt"
journalctl --user -u "$u" -o cat --no-pager 2>/dev/null | grep '^  ' | sed 's/^//' || true

echo "## 6. pulp_rpm : politiques de téléchargement"
f=$(grep -l 'sync-policy' "$L"/doc-pulp_rpm-*.txt | head -1)
for k in on_demand streamed immediate policy; do echo "  « $k » : $(grep -c -- "$k" "$f" || true) ligne(s)"; done
grep -n -E 'on_demand|streamed' "$f" | cut -c1-150 | head -4 | sed 's/^/    /' || true
echo "# fin $(date -u +%FT%TZ)"
