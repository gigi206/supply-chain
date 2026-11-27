#!/usr/bin/env bash
# Relevé à sec pour le tableau des candidats (27/11/2026), lecture seule : rien n'est écrit, installé ni lancé hors de ce poste,
# sauf des lectures de métadonnées publiques du dépôt amont de Hermeto par gh (numéro, titre, état, dates, plages de versions).
#   1. copie locale de Hermeto 0.64.0 (archive contrôlée par corpus.py) : licence, intendance, types d'entrée, backends,
#      modèle du verrou generic, option SPDX ;
#   2. corpus (SBOM attendus, oracle de corpus.py) : composants par type de PURL, avec et sans version, qualificatifs des rpm ;
#   3. types que les tâches de la principale demandent à Hermeto ;
#   4. amont : versions publiées, ticket deb, PR de conception deb, PR 692, avis cités par 0.65.1.
set -uo pipefail
F=$(cd "$(dirname "$0")" && pwd)
D=$(cd "$F/../../.." && pwd)
R=$HOME/.cache/supply-chain-argo-l3/hermeto
H=$R/src
M=claude/focused-fermi-ul5y20
AMONT=hermetoproject/hermeto
cd "$D" || exit 1
echo "## début : $(date -u +%FT%TZ)"

# 7. (version 4, mode « paquets », après « Image et construction ») : paquets deb et rpm installés dans une image sur la principale,
#    chaînes de racine de la 05 et de la 06 : listes, entrées, contrôles, installation hors ligne, SBOM, porte, appelants.
paquets() {
  echo "## 7. paquets deb et rpm en image, sur la principale ($(git rev-parse --short "$M"))"
  for l in poc/bricks/05-rpm-mock/builders/bootstrap-liste.txt poc/bricks/06-deb-sbuild/builder/paquets.txt; do
    echo "  liste $l : $(git show "$M:$l" | grep -c -v -E '^(#|$)') lignes utiles ; deux premières :"
    git show "$M:$l" | grep -v -E '^(#|$)' | head -2 | cut -c1-200 | sed 's/^/    /'
  done
  for f in poc/bricks/05-rpm-mock/builders/prefetch-racine-rpm.signee.yaml poc/bricks/05-rpm-mock/builders/construire-racine-rpm.signee.yaml \
           poc/bricks/06-deb-sbuild/builder/prefetch-deb.signee.yaml poc/bricks/06-deb-sbuild/builder/construire-builder.signee.yaml; do
    echo "  == $f"
    echo "    paramètres : $(git show "$M:$f" | awk '/^  params:/{p=1; next} p && /^  [a-z]/{p=0} p && /^  - name:/{print $3}' | tr '\n' ' ')"
    echo "    résultats : $(git show "$M:$f" | awk '/^  results:/{p=1; next} p && /^  [a-z]/{p=0} p && /^  - name:/{print $3}' | tr '\n' ' ')"
    echo "    mentions de SBOM, CycloneDX, SPDX ou PURL : $(git show "$M:$f" | grep -c -i -E 'sbom|cyclonedx|spdx|purl')"
    git show "$M:$f" | grep -n -E 'gpgv --keyring|rpm --dbpath "\$B" -K|--installroot=|apt-get install -y|mmdebstrap --mode|download-file "\$INSTANTANE|InRelease "\$INRELEASE"|repomd\.xml : |image\.tar : ' \
      | sed 's/^ */    /' | cut -c1-190 | head -6
  done
  echo "  appelants hors résultats (pipelines, scripts ; version 5 : par brique, sans les tâches elles-mêmes) :"
  for b in 05-rpm-mock 06-deb-sbuild 07d-deb-go126 08-trust-plane; do
    echo "    -- $b"
    git grep -n -E 'value: (prefetch-racine-rpm|construire-racine-rpm|prefetch-deb|construire-builder)$|name: (prefetch-racine-rpm|construire-racine-rpm|prefetch-deb|construire-builder)$' "$M" -- ":/poc/bricks/$b" 2> /dev/null \
      | grep -v -E '/resultats/|\.signee\.yaml:|/builders?/(prefetch-racine-rpm|construire-racine-rpm|prefetch-deb|construire-builder)\.yaml:' \
      | sed "s|^$M:|       |" | cut -c1-170 | head -10
  done
  echo "  (version 6) en-tête de 06-deb-sbuild/fermetures/prefetch-deb-sample-app.yaml :"
  git show "$M:poc/bricks/06-deb-sbuild/fermetures/prefetch-deb-sample-app.yaml" | grep -E '^#' | head -12 | cut -c1-200 | sed 's/^/    /'
  echo "  (version 6) qui écrit les listes : commentaires des listes, puis fichiers qui les nomment (hors résultats) :"
  for l in poc/bricks/05-rpm-mock/builders/bootstrap-liste.txt poc/bricks/06-deb-sbuild/builder/paquets.txt; do
    echo "    -- $l : $(git show "$M:$l" | grep -c '^#') ligne(s) de commentaire"
    git show "$M:$l" | grep '^#' | head -4 | cut -c1-200 | sed 's/^/       /'
    git grep -l -F "${l##*/}" "$M" -- ":/poc/bricks/${l#poc/bricks/}" ':/poc' 2> /dev/null | sed "s|^$M:||" | grep -v -E '/resultats/' | sort -u | head -8 | sed 's/^/       nommée par : /'
  done
  echo "## fin : $(date -u +%FT%TZ)"
}
[ "${1:-}" != paquets ] || { paquets; exit 0; }

echo "## 1. copie de Hermeto"
echo "  archive : $(sha256sum < "$R/src.tgz" | cut -c1-64) (attendue par corpus.py : $(sed -n 's/^ARCHIVE = "\([0-9a-f]*\)".*/\1/p' "$F/corpus.py"))"
echo "  licence (pyproject.toml) : $(grep -n '^license = ' "$H/pyproject.toml")"
echo "  LICENSE, ligne 1 : $(head -1 "$H/LICENSE" | sed 's/^ *//')"
echo "  intendance : $(grep -rn 'stewarded by' "$H" --include='*.md' --exclude-dir=tests | sed "s|$H/||" | cut -c1-120)"
echo "  types d'entrée (models/input.py) :"
awk '/^PackageManagerType = Literal\[/{p=1; next} p && /^\]/{exit} p' "$H/hermeto/core/models/input.py" | sed 's/^ */    /'
echo "  backends (core/package_managers) : $(ls "$H/hermeto/core/package_managers" | grep -v -E '^__|\.py$' | tr '\n' ' ')"
echo "  backends javascript et python : $(ls "$H/hermeto/core/package_managers/javascript" "$H/hermeto/core/package_managers/python" | grep -v -E '^__|\.py$|:$|^$' | tr '\n' ' ')"
echo "  deb, apt, dpkg dans les backends : $(grep -rl -i -E '\b(dpkg|apt-get|debian)\b' "$H/hermeto/core/package_managers" | wc -l) fichier(s)"
G=$H/hermeto/core/package_managers/generic/models.py
echo "  verrou generic, artefact par URL (generic/models.py) :"
grep -n -E '^class LockfileArtifact(Base|Url|Maven)\b|^    (filename|checksum|download_url): |model_config = ConfigDict\(extra="forbid"\)|type="(generic|file|maven|library)"' "$G" | sed 's/^/    /'
echo "  option SPDX (interface/cli.py) :"
grep -n -E 'spdx = "spdx"|"--sbom-output-type"' "$H/hermeto/interface/cli.py" | sed 's/^/    /'

echo "## 2. corpus : SBOM attendus (oracle de corpus.py)"
python3 -I - "$F" "$R" << 'FIN'
import collections, re, sys
sys.path.insert(0, sys.argv[1])
import pathlib, corpus
racine = pathlib.Path(sys.argv[2])
corpus.controler(racine)
sc = corpus.scenarios(racine)
oracles = [b for *_, b in sc if b]
print(f"  scénarios : {len(sc)} ; avec SBOM attendu (oracle) : {len(oracles)} ; dont rpm : {sum(1 for f, _, _, _, b in sc if b and f == 'rpm')}")
par, sans, typ, qual = collections.Counter(), collections.Counter(), collections.Counter(), collections.Counter()
for b in oracles:
    for c in b["components"]:
        typ[c.get("type")] += 1
        p = c.get("purl", "")
        m = re.match(r"^pkg:([^/]+)/", p)
        if not m:
            continue
        t = m.group(1)
        par[t] += 1
        if "@" not in p.split("?")[0]:
            sans[t] += 1
        if t == "rpm":
            for q in (p.split("?", 1)[1] if "?" in p else "").split("&"):
                qual[q.split("=")[0]] += 1
for t in sorted(par):
    print(f"  pkg:{t} : {par[t]} composants, {sans[t]} sans version")
print("  types CycloneDX : " + ", ".join(f"{k} {v}" for k, v in sorted(typ.items())))
print("  qualificatifs des pkg:rpm : " + ", ".join(f"{k} {v}" for k, v in sorted(qual.items())) + f" ; distro {qual['distro']} ; upstream {qual['upstream']}")
FIN

echo "## 3. types demandés à Hermeto par les tâches de la principale ($(git rev-parse --short "$M"))"
for f in poc/bricks/08-trust-plane/politique/taches/prefetch-gomod.yaml poc/bricks/06-deb-sbuild/fermetures/prefetch-gomod.yaml; do
  echo "  $f :"
  git show "$M:$f" | grep -n -E "hermeto fetch-deps|types admis|if t not in" | sed 's/^ */    /' | cut -c1-200
done

echo "## 4. amont ($AMONT), métadonnées publiques"
echo "  versions publiées :"
gh release list --repo "$AMONT" --limit 5 --json tagName,publishedAt < /dev/null | jq -r '.[] | "    \(.tagName) \(.publishedAt)"'
for n in 1393 1459; do
  gh api "repos/$AMONT/issues/$n" < /dev/null | jq -r '"  #\(.number) \(if .pull_request then "PR" else "ticket" end) : \(.title) | \(.state) | créé \(.created_at) | fermé \(.closed_at // "-") | fusion \(.pull_request.merged_at // "-")"'
done
gh api "repos/$AMONT/pulls/692" < /dev/null 2> /dev/null | jq -r '"  #692 PR : \(.title) | \(.state) | auteur \(.author_association) | créé \(.created_at) | fermé \(.closed_at) | fusion \(.merged_at // "aucune") | fichiers \(.changed_files)"'
echo "  #692, revues par état : $(gh api "repos/$AMONT/pulls/692/reviews" --paginate < /dev/null 2> /dev/null | jq -s -r 'add | group_by(.state) | map("\(.[0].state) \(length)") | join(", ")')"
echo "  avis cités par 0.65.1 :"
for g in $(gh release view 0.65.1 --repo "$AMONT" --json body < /dev/null | jq -r '.body' | grep -o 'GHSA-[a-z0-9-]*' | sort -u); do
  gh api "repos/$AMONT/security-advisories/$g" < /dev/null | jq -r '"    \(.ghsa_id) | \(.severity) | publié \(.published_at) | \(.summary) | " + ([.vulnerabilities[] | "vulnérable \(.vulnerable_version_range), corrigé \(.patched_versions)"] | join(" ; "))'
done
echo "## 5. compléments (version 2 du relevé)"
echo "  verrou du backend rpm : $(grep -n 'DEFAULT_LOCKFILE_NAME = ' "$H/hermeto/core/package_managers/rpm/main.py")"
N=claude/nix-flake-s3-cache-b7dd5c
for b in b15 b18; do
  echo "  constructeurs de $N:poc/benchmarks/nix/$b/flake.nix ($(git log -1 --format=%h "$N" -- "poc/benchmarks/nix/$b/flake.nix")) :"
  git show "$N:poc/benchmarks/nix/$b/flake.nix" | grep -n -E 'pkgs\.(buildGoModule|buildNpmPackage|importNpmLock) ' | sed 's/^ */    /'
done
python3 -I - "$F" "$R" << 'FIN'
import collections, sys
sys.path.insert(0, sys.argv[1])
import pathlib, corpus
c = collections.Counter()
for *_, b in corpus.scenarios(pathlib.Path(sys.argv[2])):
    for x in (b or {}).get("components", []):
        p = x.get("purl", "")
        if p.startswith("pkg:golang/") and "@" not in p.split("?")[0]:
            c["?type=package" if "type=package" in p else "autre"] += 1
print("  pkg:golang sans version : " + ", ".join(f"{k} {v}" for k, v in sorted(c.items())))
FIN
echo "## 6. compléments (version 3 du relevé, après relecture du conseiller)"
echo "  forme exacte des PURL npm et golang versionnés au corpus (qualificatifs comptés, un exemple) :"
python3 -I - "$F" "$R" << 'FIN'
import collections, sys
sys.path.insert(0, sys.argv[1])
import pathlib, corpus
for t in ("npm", "golang"):
    n, q, ex = 0, collections.Counter(), None
    for *_, b in corpus.scenarios(pathlib.Path(sys.argv[2])):
        for x in (b or {}).get("components", []):
            p = x.get("purl", "")
            if not p.startswith(f"pkg:{t}/") or "@" not in p.split("?")[0]:
                continue
            n += 1
            ks = sorted(k.split("=")[0] for k in p.split("?", 1)[1].split("&")) if "?" in p else []
            q[",".join(ks) or "aucun"] += 1
            ex = ex or p
    print(f"    pkg:{t} versionnés : {n} ; qualificatifs : " + " ; ".join(f"{k} {v}" for k, v in q.most_common()))
    print(f"    exemple : {ex[:160]}")
FIN
echo "  appels de Hermeto sur la principale ($(git rev-parse --short "$M")), hors résultats :"
git grep -n -E 'hermeto" (fetch-deps|generate-env)|hermeto (fetch-deps|generate-env)|HERMETO" (fetch-deps|generate-env)' "$M" -- ':/poc' ':/tools' 2> /dev/null \
  | grep -v -E '/resultats/|README\.md|/benchmarks/' | sed "s|^$M:|    |" | cut -c1-200
echo "  traefik.sh (03), types demandés :"
git show "$M:poc/bricks/03-deps-closure/traefik.sh" | grep -n -E '"type": "(gomod|yarn)"' | sed 's/^ */    /' | cut -c1-160
echo "  README de la 03, F1 et version du prefetch :"
git show "$M:poc/bricks/03-deps-closure/README.md" | grep -n -E '^\| F1 \| \*\*Traefik sur l|^\| Prefetch \(Hermeto' | cut -c1-200 | sed 's/^/    /'
echo "  tâches signées de la 05 et de la 06 (principale) :"
git ls-tree --full-tree -r --name-only "$M" poc/bricks/05-rpm-mock poc/bricks/06-deb-sbuild | grep -E '/(builder|builders|fermeture|construction|deb)/[^/]*\.signee\.yaml$' | sed 's/^/    /'
echo "  porte : tâches de prefetch nommées dans les .rego (principale) :"
git grep -n -o -E 'prefetch-(deb|rpm|racine-rpm|gomod)' "$M" -- '*.rego' 2> /dev/null | sed "s|^$M:|    |" | sort -u | head -12
echo "## fin : $(date -u +%FT%TZ)"
