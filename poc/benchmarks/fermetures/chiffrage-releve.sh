#!/usr/bin/env bash
# Chiffrage de « Hermeto + contrôles », à sec (27/11/2026). Lecture seule : copie de Hermeto 0.64.0 (archive contrôlée),
# corpus, principale (git show, git log), cette branche. Rien n'est exécuté de Hermeto, rien n'est téléchargé. Go : mode par défaut.
#   1. propriété missing_hash:in_file : backends qui l'écrivent, composants qui la portent dans les SBOM attendus ; réglage fatal ;
#   2. inventaire de la principale autour de Hermeto, avec tailles ;
#   3. formats de verrou que lirait le code de la branche pour K3 à K5 ;
#   4. épinglage de Hermeto sur la principale et historique ;
#   5. cycle de mise à jour d'une tâche joué par cette branche : sections, scripts, journaux.
set -uo pipefail
F=$(cd "$(dirname "$0")" && pwd)
D=$(cd "$F/../../.." && pwd)
R=$HOME/.cache/supply-chain-argo-l3/hermeto
P=$R/src/hermeto
M=claude/focused-fermi-ul5y20
cd "$D" || exit 1
echo "## début : $(date -u +%FT%TZ) ; principale $(git rev-parse --short "$M") ; branche $(git rev-parse --short HEAD)"

if [ "${1:-}" = go-et-mode ]; then  # version 4, après relecture du conseiller
  G=$P/core/package_managers/gomod/main.py
  echo "## E1. gomod (mode par défaut) : module absent de go.sum (sha256 $(sha256sum < "$G" | cut -c1-16))"
  for r in 118,172 312,350; do
    echo "  -- gomod/main.py, lignes ${r%,*} à ${r#*,}"
    sed -n "${r}p" "$G" | awk -v d="${r%,*}" '{printf "     %d: %s\n", d + NR - 1, $0}' | grep -v -i 'vendor' | cut -c1-180
  done
  echo "## E2. mode permissif"
  echo "  -- interface/logging.py, lignes 78 à 100"
  sed -n '78,100p' "$P/interface/logging.py" | awk '{printf "     %d: %s\n", 77 + NR, $0}' | cut -c1-180
  echo "  -- interface/cli.py, lignes 185 à 205"
  sed -n '185,205p' "$P/interface/cli.py" | awk '{printf "     %d: %s\n", 184 + NR, $0}' | cut -c1-180
  echo "  -- docs/design/permissive-mode.md : lignes qui nomment une empreinte"
  grep -n -i -E 'checksum|hash|integrity|missing' "$R/src/docs/design/permissive-mode.md" | cut -c1-200 | head -20 | sed 's/^/     /'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = fichiers ]; then  # version 3 : fichiers des traces de 2b, lignes Hermeto de l'image de prefetch
  for m in 'pnpm-lock' 'require-hashes' 'h1:'; do
    echo "## $m"
    git grep -n -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | sed "s|^$M:|     |" | cut -c1-190 | head -8
  done
  echo "## Dockerfile.prefetch (03) : lignes qui nomment Hermeto"
  git show "$M:poc/bricks/03-deps-closure/Dockerfile.prefetch" | grep -n -i -E 'hermeto|FROM' | cut -c1-190 | head -10 | sed 's/^/     /'
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements ]; then  # version 2
  echo "## 2b. principale : traces de K2 à K6 dans les tâches et politiques (hors résultats et README)"
  for m in 'missing_hash' 'pnpm-lock' 'Gemfile\.lock' 'require-hashes' 'workspaces focus' 'h1:'; do
    n=$(git grep -l -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | wc -l)
    echo "     $m : $n fichier(s)"
  done
  echo "## 4b. principale : installation de Hermeto"
  git grep -n -i -E 'hermeto' "$M" -- '*Dockerfile*' '*requirements*' ':/mise.toml' ':/poc/infra/*.sh' 2> /dev/null | grep -v -E '/resultats/' | sed "s|^$M:|     |" | cut -c1-170 | head -12
  for p in $(git grep -l -i -E 'hermeto' "$M" -- '*Dockerfile*' '*requirements*' 2> /dev/null | sed "s|^$M:||" | sort -u | head -4); do
    echo "  -- historique de $p (commits qui changent une version 0.x.y)"
    git log "$M" --format='%h %cs %s' -G '0\.[0-9]+\.[0-9]+' -- "$p" | cut -c1-140 | head -6 | sed 's/^/     /'
  done
  echo "## 3b. gel du code et vérificateurs Go de la branche"
  grep -n -i -o -E '.{0,40}gel[ée].{0,60}' "$F/README.md" | head -4 | sed 's/^/     /'
  python3 -I - "$F" << 'FIN'
import ast, pathlib, sys
t = ast.parse((pathlib.Path(sys.argv[1]) / "fermer.py").read_text())
for n in t.body:
    if isinstance(n, ast.FunctionDef) and n.name in ("h1_zip", "h1_mod", "verifier", "verifier_parmi"):
        print(f"     fermer.py:{n.name} : lignes {n.lineno} à {n.end_lineno}, {n.end_lineno - n.lineno + 1} lignes")
FIN
  echo "## 5b. journaux du cycle de la branche"
  for g in 'pod-' 'signature' 'bundles' 'pipeline-' 'bundle-pipeline' 'pipelinerun' 'liste-revue'; do
    echo "     $g : $(ls "$F/resultats" | grep -c "^$g")"
  done
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi
echo "## 0. archive : $(sha256sum < "$R/src.tgz" | cut -c1-64) (attendue : $(sed -n 's/^ARCHIVE = "\([0-9a-f]*\)".*/\1/p' "$F/corpus.py"))"

echo "## 1. missing_hash:in_file"
echo "  fichiers des backends qui la nomment :"
grep -rl -E 'missing_hash' "$P/core/package_managers" --include='*.py' | sed "s|$P/core/package_managers/||" | sort | sed 's/^/     /'
echo "  nom de la propriété : $(grep -rh -o -E 'missing_hash:in_file' "$P/core/models" --include='*.py' | sort -u | head -1)"
python3 -I - "$F" "$R" << 'FIN'
import collections, re, sys
sys.path.insert(0, sys.argv[1])
import pathlib, corpus
racine = pathlib.Path(sys.argv[2])
corpus.controler(racine)
avec, comp, sboms = collections.Counter(), collections.Counter(), collections.Counter()
for fam, nom, _, _, b in corpus.scenarios(racine):
    if not b:
        continue
    vu = False
    for c in b["components"]:
        m = re.match(r"^pkg:([^/]+)/", c.get("purl", ""))
        t = m.group(1) if m else "?"
        comp[t] += 1
        if any(p.get("name", "").endswith("missing_hash:in_file") for p in c.get("properties", [])):
            avec[t] += 1
            vu = True
    if vu:
        sboms[fam] += 1
print("  composants qui la portent, par type de PURL : " + (", ".join(f"{t} {avec[t]} sur {comp[t]}" for t in sorted(avec)) or "aucun"))
print("  SBOM attendus qui en ont au moins un, par famille de scénarios : " + (", ".join(f"{k} {v}" for k, v in sorted(sboms.items())) or "aucun"))
FIN
echo "  mode par défaut : $(grep -n -E '^\s*mode: Mode = ' "$P/core/config.py" | sed 's/^ *//')"
echo "  réglages qui nommeraient une absence d'empreinte fatale (config.py, models/) : $(grep -rn -i -E 'require[_a-z]*(hash|checksum)|fail[_a-z]*missing|missing[_a-z]*(fatal|error)' "$P/core/config.py" "$P/core/models" --include='*.py' | wc -l)"

echo "## 2. principale : pièces autour de Hermeto"
pc() {  # pc <chemin> <motif> : taille, et lignes qui portent le motif
  echo "  -- $1 ($(git show "$M:$1" | wc -l) lignes)"
  [ -n "${2:-}" ] && git show "$M:$1" | grep -n -E "$2" | cut -c1-170 | head -6 | sed 's/^/     /'
}
pc poc/bricks/08-trust-plane/politique/taches/prefetch-gomod.yaml 'HERMETO_GOMOD__PROXY_URL|value: https'
f=poc/bricks/06-deb-sbuild/fermetures/prefetch-gomod.yaml
pc "$f" ''
git show "$M:$f" | awk '/python3 -I - \/tmp\/depot/{d=NR} d && /^ *FIN$/ && NR>d {print "     contrôle du verrou npm : lignes " d " à " NR ", soit " NR-d-1 " lignes de Python"; exit}'
pc poc/bricks/08-trust-plane/politique/prefetch-sortie.yaml 'tekton.dev/task|port'
pc poc/bricks/08c-durcissement/politiques/cilium-sortie/builds-sans-internet.yaml 'prefetch'
pc poc/bricks/08-trust-plane/politique/porte/porte.rego 'prefetch-(gomod|deb)'
pc poc/bricks/08-trust-plane/politique/taches/publier-fermeture.yaml ''

echo "## 3. formats de verrou lus par le code de la branche (verrous/), taille des fonctions"
python3 -I - "$F" << 'FIN'
import ast, pathlib, sys
d = pathlib.Path(sys.argv[1]) / "verrous"
cibles = {"pnpm": "K3", "bundler": "K3", "requirements": "K4", "pip": "K4", "yarn1": "K5", "yarn2": "K5", "yarn": "K5",
          "cargo": "K5", "cargo_texte": "K5", "_gosum": "K2/K5", "npm": "K1", "uv": "K2"}
for f in ("javascript.py", "python.py", "autres.py"):
    t = ast.parse((d / f).read_text())
    for n in t.body:
        if isinstance(n, ast.FunctionDef) and n.name in cibles:
            print(f"     {f}:{n.name} ({cibles[n.name]}) : lignes {n.lineno} à {n.end_lineno}, {n.end_lineno - n.lineno + 1} lignes")
for f in ("commun.py", "yaml_strict.py"):
    print(f"     {f} (commun) : {len((d / f).read_text().splitlines())} lignes")
FIN
echo "  gel du code de la branche (README) : $(grep -n -m1 -o -E 'code gelé [0-9a-f]{8}' "$F/README.md" | head -1)"

echo "## 4. épinglage de Hermeto sur la principale"
git grep -n -E 'hermeto[=@: -]+v?0\.[0-9]+\.[0-9]+|HERMETO_VERSION|hermeto==' "$M" -- ':/poc' ':/tools' ':/mise.toml' 2> /dev/null \
  | grep -v -E '/resultats/|README\.md|/benchmarks/' | sed "s|^$M:|     |" | cut -c1-170 | head -12
for p in $(git grep -l -E 'hermeto==|HERMETO_VERSION' "$M" -- ':/poc' ':/tools' 2> /dev/null | grep -v -E '/resultats/|README\.md|/benchmarks/' | sed "s|^$M:||" | sort -u | head -4); do
  echo "  -- historique de $p sur la principale (versions de Hermeto ajoutées) :"
  git log "$M" --format='%h %cs' -G 'hermeto==|HERMETO_VERSION' -- "$p" | head -8 | sed 's/^/     /'
done

echo "## 5. cycle de mise à jour joué par cette branche"
echo "  sections du README :"
grep -n -E '^## (Pod d.essai|Second pod|Signature locale|Bundles des deux|Pipeline vers|Bundle de la pipeline|PipelineRun d.essai|Liste revue).*(résultats|prédictions)' "$F/README.md" | cut -c1-150 | sed 's/^/     /'
echo "  scripts du cycle (lignes) :"
for s in pod.sh signature.sh bundles.sh pipeline.sh bundle-pipeline.sh pipelinerun-essai.sh liste-revue.sh; do
  [ -f "$F/$s" ] && echo "     $s : $(wc -l < "$F/$s")"
done
echo "## fin : $(date -u +%FT%TZ)"
