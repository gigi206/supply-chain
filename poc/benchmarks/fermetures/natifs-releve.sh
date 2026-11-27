#!/usr/bin/env bash
# Colonne Natifs, à sec (27/11/2026) : sources des outils natifs lues sur le poste, sans lancer aucun outil (ni go, ni npm, ni pnpm,
# ni pip, ni bundle) ; rien n'est téléchargé ni installé. Questions fixées avant lecture (README, « Natifs sur les mêmes critères… ») :
#   Q1 dépendance sans empreinte ; Q2 contrôle quand elle est là ; Q3 fichiers du projet lus ou exécutés, GOTOOLCHAIN ;
#   Q4 forme de la sortie (Go, npm) ; Q5 commande qui écrit un SBOM (présente ou absente).
# Go : mode par défaut seulement. Les lignes de Hermeto citées passent par un filtre qui écarte tout autre mode.
set -uo pipefail
F=$(cd "$(dirname "$0")" && pwd)
D=$(cd "$F/../../.." && pwd)
M=claude/focused-fermi-ul5y20
GZ=/home/gigi/go/pkg/mod/cache/download/golang.org/toolchain/@v/v0.0.1-go1.26.0.linux-amd64
GP=golang.org/toolchain@v0.0.1-go1.26.0.linux-amd64/src/cmd/go/internal
NPM=/home/gigi/.local/share/mise/installs/node/22.22.0/lib/node_modules/npm
PNPM=/home/gigi/.local/share/mise/installs/pnpm/11.0.9/dist/pnpm.mjs
SP=/home/gigi/.local/share/mise/installs/python/3.13.12/lib/python3.13/site-packages
PIP=$SP/pip/_internal
BU=/usr/lib/ruby/3.3.0/bundler
HE=$HOME/.cache/supply-chain-argo-l3/hermeto/src/hermeto/core/package_managers
cd "$D" || exit 1
echo "## début : $(date -u +%FT%TZ) ; principale $(git rev-parse --short "$M") ; branche $(git rev-parse --short HEAD)"

zg() {  # zg <fichier sous cmd/go/internal> <motif> : lignes du fichier, lu dans le zip de Go 1.26.0
  python3 -I - "$GZ.zip" "$GP/$1" "$2" "$1" << 'FIN'
import re, sys, zipfile
t = zipfile.ZipFile(sys.argv[1]).read(sys.argv[2]).decode()
for i, l in enumerate(t.splitlines(), 1):
    if re.search(sys.argv[3], l):
        print(f"     {sys.argv[4]}:{i}: {l.strip()[:170]}")
FIN
}
fg() {  # fg <racine> <fichier relatif> <motif> : lignes d'un fichier ordinaire
  grep -n -E "$3" "$1/$2" 2> /dev/null | cut -c1-180 | sed "s|^|     $2:|"
}

zx() {  # zx <fichier sous cmd/go/internal> <début> <fin> : passage entier, lu dans le zip de Go 1.26.0
  python3 -I - "$GZ.zip" "$GP/$1" "$2" "$3" "$1" << 'FIN'
import sys, zipfile
t = zipfile.ZipFile(sys.argv[1]).read(sys.argv[2]).decode().splitlines()
a, b = int(sys.argv[3]), int(sys.argv[4])
for i in range(a, min(b, len(t)) + 1):
    print(f"     {sys.argv[5]}:{i}: {t[i - 1].rstrip()[:170]}")
FIN
}
fx() {  # fx <racine> <fichier relatif> <début> <fin> : passage entier d'un fichier ordinaire
  sed -n "$3,$4p" "$1/$2" | awk -v d="$3" -v f="$2" '{printf "     %s:%d: %s\n", f, d + NR - 1, $0}' | cut -c1-190
}

if [ "${1:-}" = complements5 ]; then  # version 7, seconde relecture du conseiller : chemins encore supposés
  echo "## H1. npm 10.9.4 : contrôle au téléchargement (make-fetch-happen), et type du spec nom@adresse (npm-package-arg)"
  fx "$NPM/node_modules/make-fetch-happen/lib" remote.js 34 82
  fx "$NPM/node_modules/npm-package-arg/lib" npa.js 400 425
  fx "$NPM/node_modules/pacote/lib" remote.js 20 30
  echo "## H2. bundler 2.5.22 : download_gem, empreinte venue de l'index, enregistrements"
  fx "$BU" rubygems_integration.rb 412 440
  fx "$BU" endpoint_specification.rb 128 146
  grep -rn -E 'checksum_store\.(register|replace)|\.checksum\b.*register|Checksum::Store' "$BU" --include='*.rb' | cut -c1-180 | sed "s|$BU/||;s|^|     |" | head -14
  echo "## H3. Go 1.26.0 : origine de infosErr dans go mod download"
  zx modcmd/download.go 126 194
  echo "## H4. pnpm 11.0.9 : appel de installConfigDepsAndLoadHooks"
  fx "$(dirname "$PNPM")" pnpm.mjs 271080 271110
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements4 ]; then  # version 6, après relecture du conseiller : chemins de la commande fixée, pas de l'outil
  echo "## G1. Go 1.26.0 : useSumDB entier, et changement de chaîne d'outils dans go mod download"
  zx modfetch/sumdb.go 35 80
  zx modcmd/download.go 195 224
  zx modcmd/download.go 276 302
  echo "## G2. npm 10.9.4 : ce que npm ci passe à pacote pour un paquet du verrou"
  fx "$NPM/node_modules/@npmcli/arborist/lib/arborist" reify.js 750 800
  fx "$NPM/node_modules/@npmcli/arborist/lib/arborist" reify.js 827 845
  fx "$NPM/node_modules/pacote/lib" fetcher.js 473 492
  echo "  -- contrôle de l'archive téléchargée"
  fx "$NPM/node_modules/pacote/lib" fetcher.js 185 240
  echo "## G3. bundler 2.5.22 : bundle cache --no-install, téléchargement et empreinte"
  fx "$BU" source/rubygems.rb 150 224
  fx "$BU" source/rubygems.rb 418 440
  fx "$BU" source/rubygems.rb 475 500
  fx "$BU" rubygems_gem_installer.rb 125 145
  fx "$BU" runtime.rb 103 135
  echo "## G4. Hermeto 0.64.0 (C) : yarn lancé, et ce qui alimente le cache de go (mode par défaut)"
  fx "$HE" javascript/yarn/utils.py 25 45
  sed -n '860,880p' "$HE/gomod/main.py" | awk '{printf "     gomod/main.py:%d: %s\n", 859 + NR, $0}' | grep -v -i 'vendor' | cut -c1-180
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements3 ]; then  # version 5 : condition du chargement du pnpmfile par la ligne de commande de pnpm
  echo "## F1. pnpm 11.0.9 : configDependencies, puis pnpmfile, au chargement de la configuration"
  fx "$(dirname "$PNPM")" pnpm.mjs 270686 270730
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements2 ]; then  # version 4 : trois passages coupés par le journal 3
  echo "## D1. npm 10.9.4 : fin des options passées à la préparation d'une dépendance git"
  fx "$NPM/node_modules/pacote/lib" fetcher.js 115 125
  echo "## D2. pnpm 11.0.9 : appels de requireHooks (lecture du pnpmfile)"
  grep -n -E 'requireHooks\(' "$PNPM" | cut -c1-180 | sed 's/^/     /'
  for n in $(grep -n -E 'requireHooks\(' "$PNPM" | cut -d: -f1 | head -6); do
    echo "  -- autour de la ligne $n"
    fx "$(dirname "$PNPM")" pnpm.mjs "$((n - 4))" "$((n + 2))"
  done
  echo "## D3. bundler 2.5.22 : où no_install agit"
  grep -rn -E 'no_install' "$BU" --include='*.rb' | cut -c1-180 | sed "s|$BU/||;s|^|     |"
  echo "## D4. Go 1.26.0 : useSumDB"
  python3 -I - "$GZ.zip" "$GP/modfetch/" << 'FIN'
import re, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
for n in sorted(i for i in z.namelist() if i.startswith(sys.argv[2]) and i.endswith(".go") and not i.endswith("_test.go")):
    t = z.read(n).decode().splitlines()
    for i, l in enumerate(t, 1):
        if re.search(r"^func useSumDB", l):
            for j in range(i, min(i + 12, len(t)) + 1):
                print(f"     {n[len(sys.argv[2]):]}:{j}: {t[j - 1].rstrip()[:170]}")
FIN
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = complements ]; then  # version 3 : ce que le journal 2 laisse ouvert
  echo "## C1. Go 1.26.0 : useSumDB (GONOSUMDB, GOPRIVATE, GOSUMDB=off)"
  zg modfetch/fetch.go 'func useSumDB'
  n=$(zg modfetch/fetch.go 'func useSumDB' | head -1 | sed -E 's/.*fetch\.go:([0-9]+):.*/\1/')
  [ -n "$n" ] && zx modfetch/fetch.go "$n" "$((n + 12))"
  echo "## C2. Hermeto (C) : ce qu'il fait du cache de téléchargement de go (mode par défaut)"
  sed -n '545,560p' "$HE/gomod/main.py" | awk '{printf "     gomod/main.py:%d: %s\n", 544 + NR, $0}' | grep -v -i 'vendor' | cut -c1-180
  echo "## C3. npm 10.9.4 : préparation d'une dépendance git (commande et options passées)"
  fx "$NPM/node_modules/pacote/lib" fetcher.js 92 115
  fx "$NPM/node_modules/pacote/lib" dir.js 28 50
  grep -rn -E 'npmCliConfig|npmInstallCmd|ignore-scripts' "$NPM/node_modules/@npmcli/arborist/lib" "$NPM/lib" 2> /dev/null | grep -v -E 'definitions\.js|/commands/(ci|install|run|exec|explore|rebuild|pack|publish|version)' | cut -c1-180 | sed "s|$NPM/||;s|^|     |" | head -10
  echo "## C4. pnpm 11.0.9 : commande fetch (handler7)"
  fx "$(dirname "$PNPM")" pnpm.mjs 165331 165382
  echo "## C5. bundler 2.5.22 : --no-install"
  fx "$BU" cli/install.rb 165 180
  grep -n -E 'no_install' "$BU"/*.rb "$BU"/installer/*.rb 2> /dev/null | cut -c1-180 | sed "s|$BU/||;s|^|     |" | head -8
  echo "## C6. pip 26.0.1 : préparation appelée par le résolveur"
  fx "$PIP" resolution/resolvelib/candidates.py 315 332
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

if [ "${1:-}" = extraits ]; then  # version 2 : passages entiers aux lignes repérées par le journal 1
  echo "## E0. intégrité : voir le journal 1 (mêmes fichiers ; empreintes rappelées)"
  echo "     zip de Go $(sha256sum < "$GZ.zip" | cut -c1-16) ; pnpm.mjs $(sha256sum < "$PNPM" | cut -c1-16) ; registry.js $(sha256sum < "$NPM/node_modules/pacote/lib/registry.js" | cut -c1-16)"
  echo "## E1. Go 1.26.0"
  zx modfetch/fetch.go 758 836
  zx modfetch/fetch.go 850 872
  zx modfetch/fetch.go 1040 1080
  zx modcmd/download.go 110 125
  zx modcmd/download.go 225 240
  zx modcmd/download.go 330 360
  zx toolchain/select.go 174 248
  zx toolchain/select.go 300 375
  echo "## E2. npm 10.9.4"
  fx "$NPM/node_modules/pacote/lib" registry.js 140 180
  fx "$NPM/node_modules/pacote/lib" remote.js 25 72
  fx "$NPM/node_modules/pacote/lib" git.js 25 40
  fx "$NPM/node_modules/pacote/lib" git.js 150 200
  fg "$NPM/node_modules/pacote/lib" dir.js 'ignoreScripts|prepare|runScript|npm.*install|_prepareDir|#prepareDir'
  fx "$NPM/lib/commands" ci.js 95 125
  fx "$NPM/node_modules/@npmcli/config/lib" index.js 618 640
  fx "$NPM/node_modules/@npmcli/config/lib/definitions" definitions.js 303 316
  echo "## E3. pnpm 11.0.9 (dist/pnpm.mjs)"
  for r in 159418,159440 162420,162445 163610,163632 163975,163995 165300,165316 201670,201700 201780,201800; do
    echo "  -- lignes ${r%,*} à ${r#*,}"
    fx "$(dirname "$PNPM")" pnpm.mjs "${r%,*}" "${r#*,}"
  done
  echo "  -- appels de la lecture du pnpmfile depuis la commande fetch (noms relevés)"
  grep -n -E 'commandNames[0-9]* = \["fetch"\]' "$PNPM" | head -3 | sed 's/^/     /'
  echo "## E4. pip 26.0.1"
  fx "$PIP" req/req_file.py 225 241
  fx "$PIP" operations/prepare.py 338 369
  fx "$PIP" operations/prepare.py 574 600
  fx "$PIP" operations/prepare.py 640 668
  fx "$PIP" distributions/sdist.py 35 72
  fx "$PIP" build_env.py 180 260
  fx "$PIP" build_env.py 295 320
  fg "$PIP" cli/cmdoptions.py 'def no_build_isolation|build.isolation|dest="build_isolation"|default=True'
  echo "## E5. bundler 2.5.22"
  fx "$BU" cli/cache.rb 1 45
  fx "$BU" dsl.rb 40 75
  fx /usr/lib/ruby/3.3.0 bundler.rb 530 560
  fx /usr/lib/ruby/3.3.0 bundler.rb 655 680
  fx "$BU" checksum.rb 1 40
  fx "$BU" checksum.rb 166 260
  fx "$BU" errors.rb 50 80
  echo "## E6. principale : lignes des fichiers trouvés au point 7 du journal 1"
  for p in poc/bricks/03-deps-closure/bench.sh poc/bricks/08-trust-plane/politique.sh poc/bricks/13a-licences/bench.sh poc/bricks/03-deps-closure/Dockerfile.prefetch poc/bricks/03-deps-closure/traefik.sh; do
    echo "  -- $p (en-tête, puis lignes qui portent la commande)"
    git show "$M:$p" | grep -E '^#' | head -3 | cut -c1-170 | sed 's/^/     /'
    git show "$M:$p" | grep -n -E 'npm ci|npm install|go mod download|pip download|pip install|yarn install' | cut -c1-170 | head -4 | sed 's/^/     /'
  done
  echo "## fin : $(date -u +%FT%TZ)"
  exit 0
fi

echo "## 0. intégrité des sources"
python3 -I - "$GZ.zip" "$GZ.ziphash" << 'FIN'
import base64, hashlib, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
noms = sorted(i.filename for i in z.infolist() if not i.filename.endswith("/"))
s = hashlib.sha256()
for n in noms:
    s.update(f"{hashlib.sha256(z.read(n)).hexdigest()}  {n}\n".encode())
h = "h1:" + base64.b64encode(s.digest()).decode()
a = open(sys.argv[2]).read().strip()
print(f"  Go 1.26.0 : {len(noms)} fichiers ; h1 recalculé {h} ; .ziphash {a} ; {'ÉGAL' if h == a else 'DIFFÉRENT'}")
print("    (cohérence du cache de modules, pas un contrôle contre sum.golang.org : hors réseau)")
FIN
python3 -I - "$SP" << 'FIN'
import base64, csv, hashlib, pathlib, sys
r = pathlib.Path(sys.argv[1])
ok = ko = 0
for ligne in csv.reader(open(r / "pip-26.0.1.dist-info" / "RECORD")):
    if not ligne[0].startswith("pip/_internal/") or not ligne[1]:
        continue
    algo, attendu = ligne[1].split("=", 1)
    vu = base64.urlsafe_b64encode(hashlib.new(algo, (r / ligne[0]).read_bytes()).digest()).decode().rstrip("=")
    if vu == attendu:
        ok += 1
    else:
        ko += 1
        print(f"    DIFFÉRENT : {ligne[0]}")
print(f"  pip 26.0.1 : fichiers de pip/_internal contrôlés contre RECORD : {ok} égaux, {ko} différents")
FIN
r=0; v=$(dpkg -V libruby3.3 2>&1) || r=$?
echo "  bundler 2.5.22 (libruby3.3) : dpkg -V code $r, $(printf '%s' "$v" | grep -c .) ligne(s) d'écart"
printf '%s\n' "$v" | grep -E 'bundler' | head -5 | sed 's/^/    /'
echo "  npm 10.9.4 et pnpm 11.0.9 : source NON CONTRÔLÉE (aucun fichier d'empreintes relevé) ; empreintes des fichiers lus, pour trace :"
for f in "$NPM/node_modules/pacote/lib/fetcher.js" "$NPM/node_modules/pacote/lib/git.js" "$NPM/lib/commands/ci.js" "$NPM/lib/commands/sbom.js" "$PNPM"; do
  echo "    $(sha256sum < "$f" | cut -c1-16) ${f#/home/gigi/.local/share/mise/installs/}"
done
echo "  version de npm lue : $(grep -m1 -E '"version"' "$NPM/package.json" | tr -d ' ,')"

echo "## 1. gomod, Go 1.26.0 (commande de Hermeto : go mod download -json, GOFLAGS vide, GOTOOLCHAIN=auto)"
echo "  -- Q1, Q2 : contrôle contre go.sum, module absent, sum.golang.org"
zg modfetch/fetch.go 'func (checkModSum|checkGoMod|checkZip|checkSumDB|HaveSum|addModSumLocked|useSumDB)|missing go.sum|SECURITY ERROR|verifying|GONOSUMCHECK|GONOSUMDB|GOFLAGS|ErrGoSumDirty|WriteGoSum'
echo "  -- Q1 : go mod download sans argument, et go.sum"
zg modcmd/download.go 'go.sum|WriteGoMod|keepSums|AllowMissing|mod=|toolchain|missing|Sum'
zg modload/init.go 'missing go.sum entry|mod=readonly|readonly|ErrNoModRoot|func WriteGoMod'
echo "  -- Q3 : GOTOOLCHAIN=auto"
zg toolchain/select.go 'GOTOOLCHAIN|"auto"|"local"|golang.org/toolchain|func (Select|Exec)|gotoolchain.module|Download|go.sum|sumdb|PATH'
zg toolchain/switch.go 'func |Download|auto|local'
echo "  -- Q4 : fichiers écrits sous GOMODCACHE"
zg modfetch/fetch.go '\.ziphash|\.partial|\.lock"|cache/download|"\.zip"|"\.mod"|"\.info"'
echo "  -- Q4 : ce que Hermeto fait de GOMODCACHE (C, mode par défaut)"
grep -n -E 'cache/download|gomod_cache|GOMODCACHE|deps/gomod|sumdb' "$HE/gomod/main.py" | grep -v -i 'vendor' | cut -c1-170 | sed 's/^/     gomod\/main.py:/'
echo "  -- Q5 : SBOM dans cmd/go"
python3 -I - "$GZ.zip" "$GP/" << 'FIN'
import re, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
n = [i for i in z.namelist() if i.startswith(sys.argv[2]) and i.endswith(".go") and re.search(rb"(?i)sbom|cyclonedx|spdx", z.read(i))]
print(f"     fichiers de cmd/go/internal qui nomment sbom, cyclonedx ou spdx : {len(n)}")
for i in n[:5]:
    print(f"       {i[len(sys.argv[2]):]}")
FIN

echo "## 2. npm 10.9.4 (npm ci --ignore-scripts --cache <dossier neuf>)"
echo "  -- Q1, Q2 : integrity"
fg "$NPM/node_modules/pacote/lib" fetcher.js 'integrity|EINTEGRITY|ssri|defaultIntegrityAlgorithm'
fg "$NPM/node_modules/pacote/lib" remote.js 'integrity'
fg "$NPM/node_modules/pacote/lib" registry.js 'integrity|EINTEGRITY'
echo "  -- Q1 : dépendances git"
fg "$NPM/node_modules/pacote/lib" git.js 'integrity|codeload|prepare|ignoreScripts|npm.*install|run-script|#prepareDir|spawn'
echo "  -- Q3 : npm ci, scripts, configuration du projet"
fg "$NPM/lib/commands" ci.js 'ignoreScripts|ignore-scripts|lockfile|package-lock|shrinkwrap|cache|runScript|run\('
fg "$NPM/node_modules/@npmcli/arborist/lib/arborist" rebuild.js 'ignoreScripts|binLinks|preinstall|install|postinstall|prepare'
fg "$NPM/node_modules/@npmcli/arborist/lib/arborist" reify.js 'ignoreScripts|rebuild|lockfile|integrity'
fg "$NPM/node_modules/@npmcli/config/lib" index.js "'project'|localPrefix.*npmrc|\.npmrc|workspace"
echo "  -- Q4 : forme du cache"
fg "$NPM/node_modules/@npmcli/config/lib/definitions" definitions.js '_cacache|cache:|cacache'
echo "  -- Q5 : npm sbom"
fg "$NPM/lib/commands" sbom.js 'cyclonedx|spdx|sbom-format|sbom-type|omit|package-lock-only'

echo "## 3. pnpm 11.0.9 (pnpm fetch --ignore-scripts), dist/pnpm.mjs ($(wc -l < "$PNPM") lignes)"
for m in 'ERR_PNPM_TARBALL_INTEGRITY' 'MISSING_INTEGRITY|missing integrity|without integrity' 'ignorePnpmfile|ignore-pnpmfile' 'pnpmfile\.cjs' 'Fetch packages from a lockfile' 'ignoreScripts' 'trustLockfile' 'cyclonedx|CycloneDX|spdx|SPDX' '"sbom"|sbom:'; do
  echo "  -- $m : $(grep -c -E "$m" "$PNPM") ligne(s)"
  grep -n -o -E ".{0,70}($m).{0,70}" "$PNPM" | head -4 | cut -c1-200 | sed 's/^/     /'
done

echo "## 4. pip 26.0.1 (pip download --require-hashes --no-deps -r requirements.txt -d <dossier>)"
echo "  -- Q1, Q2 : --require-hashes, --hash"
fg "$PIP" req/req_file.py 'require.hashes|--hash|hashes'
fg "$PIP" commands/download.py 'require_hashes|no_deps|only_binary|build_isolation|prepare|check_build_deps'
fg "$PIP" operations/prepare.py 'require_hashes|HashMissing|HashErrors|hashes|def prepare_linked_requirement|def _prepare_linked|_get_prepared_distribution|metadata|build_isolation'
fg "$PIP" resolution/resolvelib/factory.py 'HashMissing|require_hashes|hashes'
echo "  -- Q3 : sdist, métadonnées, backend de construction, dépendances de construction"
fg "$PIP" distributions/sdist.py 'def |build_env|install_requirements|prepare_metadata|isolat|setup.py|_prepare_build_backend'
fg "$PIP" build_env.py 'def install_requirements|require.hashes|--hash|hashes|args.extend|index|_install_requirements|subprocess|call_subprocess'
echo "  -- Q5"
echo "     fichiers de pip/_internal qui nomment sbom, cyclonedx : $(grep -rl -i -E 'sbom|cyclonedx' "$PIP" --include='*.py' | wc -l)"
fg "$PIP" commands/lock.py 'pylock|class |summary|usage'

echo "## 5. bundler 2.5.22 (bundle cache --all --no-install, BUNDLE_FROZEN=true)"
echo "  -- Q3 : Gemfile, gemspec"
fg "$BU" dsl.rb 'def eval_gemfile|instance_eval|def gemspec|load_gemspec|eval'
fg "$BU" cli/cache.rb 'def |no_install|all|resolve|setup_cache_all|install|definition'
grep -n -E 'def (load_gemspec|eval_gemspec|load_gemspec_uncached)' "$BU.rb" "$BU"/*.rb 2> /dev/null | cut -c1-180 | sed "s|$BU|bundler|;s|^|     |"
echo "  -- Q1, Q2 : CHECKSUMS"
fg "$BU" checksum.rb 'class |def |ChecksumMismatchError|missing|empty|raise|warn'
fg "$BU" lockfile_parser.rb 'CHECKSUMS|checksum'
grep -rn -E 'ChecksumMismatchError|checksums_enabled|disable_checksum|lockfile_checksums' "$BU" --include='*.rb' | cut -c1-180 | sed "s|$BU/||;s|^|     |" | head -14
echo "  -- Q5"
echo "     fichiers de bundler qui nomment sbom, cyclonedx : $(grep -rl -i -E 'sbom|cyclonedx' "$BU" --include='*.rb' | wc -l)"

echo "## 6. Hermeto 0.64.0 : outils qu'il lance, par backend (C, pour KT3 et KT6)"
grep -rn -E 'run_cmd\(|run_yarn_cmd\(|= go\(|go\(\[' "$HE" --include='*.py' | grep -v -i 'vendor' | grep -v -E '^\S+:[0-9]+:\s*#|def run_' | cut -c1-170 | sed "s|$HE/||;s|^|     |"

echo "## 7. principale : prefetch par un outil natif de langage (tâches et scripts, hors résultats et README)"
for m in 'npm ci|npm install' 'go mod download' 'pip download|pip install' 'bundle (cache|package|install)' 'cargo vendor|cargo fetch' 'pnpm (fetch|install)' 'yarn install'; do
  n=$(git grep -l -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | wc -l)
  echo "     $m : $n fichier(s)"
  git grep -l -E "$m" "$M" -- ':/poc/bricks' 2> /dev/null | grep -v -E '/resultats/|README\.md' | sed "s|^$M:|        |" | head -5
done
echo "## fin : $(date -u +%FT%TZ)"
