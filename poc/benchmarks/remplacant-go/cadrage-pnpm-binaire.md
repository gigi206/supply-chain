# pnpm téléchargé par le vrai pnpm : cadrage et prédictions, à sec

Écrit le 2026-12-10, après la décision du propriétaire « pnpm » (réponse à « Quel chapitre « vrai binaire » ensuite ? » ;
relevé `date -u` au début du chapitre : 2026-12-10T15:50:33Z), avant tout code et avant toute mesure.

**pnpm a déjà été lancé une fois**, sans isolement : `pnpm --version` (réponse `12.26.0`), depuis le dossier de travail, sous le
vrai `HOME`, pendant les lectures. Relevé après coup (`find -newermt 2026-12-10T15:50:33Z`, relevé `date -u` 15:55:04Z, au
format ISO : un premier relevé dans un autre format avait été refusé par `bfs` et ne valait rien) : 0 fichier écrit sous
`~/.local/share/pnpm` (qui porte un magasin de mai 2026), `~/.cache/pnpm`, `~/.local/state/pnpm`, le dossier d'installation de
pnpm et `~/.cache/node` ; `~/.config/pnpm` et `~/.npmrc` absents.

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Chapitres clos : gomod, yarn 2+, npm,
  mandataires, cargo ([etat-en-vigueur.md](etat-en-vigueur.md)).
- **Pas un type du service** : sample-app n'utilise que gomod et npm (`banc/rejeu_final.sh`:43). Ce chapitre est de la
  complétude, comme cargo.
- **Code de Hermeto** (GPL) : lu, jamais copié ; seules des références fichier:ligne figurent ici (Hermeto 0.64.0,
  `hermeto/core/package_managers/javascript/pnpm/`).

## 1. Lectures préalables (non prédites)

### Ce que fait Hermeto

- **Il ne lance pas pnpm** (aucun `run_cmd`, déjà relevé dans le cadre général, section 2). Il télécharge lui-même chaque
  archive par son client (`main.py`:77-112), avec l'en-tête Basic du mandataire pour les seules archives du registre npm
  (`main.py`:85-106), et contrôle l'`integrity` quand elle est là (`main.py`:114-121).
- **Entrées sans `integrity`** admises pour les dépendances hors registre (`project.py`:91-98, commentaire qui renvoie à pnpm
  11.5.1) ; entrées `file:` non téléchargées (`main.py`:72).
- **Verrou** : `lockfileVersion` 9 seulement (`project.py`:127-139).
- **Sortie** : `deps/pnpm/npm/<archive>`, `deps/pnpm/jsr/<archive>`, ou `deps/pnpm/<archive>` (`main.py`:158-164) ; verrou
  réécrit (`tarball` vers ces fichiers, `main.py`:124-139) ; `.npmrc` du projet complété d'un registre `file://`
  (`main.py`:142-155) ; `PNPM_CONFIG_TRUST_LOCKFILE=true` (`main.py`:57-60).
- Pour pnpm, le vrai binaire au téléchargement va donc **plus loin que Hermeto**, comme pour npm.

### Ce que fait closure aujourd'hui

- **Lecteur** (`internal/lockfiles/pnpm.go`) : `lockfileVersion` 9.0 ; entrées de registre (`integrity` seule), `tarball`,
  `type: git` (commit), `directory` (confiné aux sources, `jsLocal`) ; catalogues de `pnpm-workspace.yaml` contrôlés
  (l. 318-360) ; verrou confronté à `package.json` (l. 149).
- **Téléchargement** : par le client de closure, comme les entrées de registre de npm, à plat dans
  `deps/npm/<nom>/-/<archive>.tgz` (relevé : `pnpm-ni/nous/deps/npm/confbox/-/confbox-0.2.2.tgz`), chaque archive contrôlée
  contre son `integrity`. Sous mandataire, le type pnpm a ses règles et ses identifiants (`internal/regproxy`, en-tête Basic,
  chapitre mandataires).
- **Façade** : un verrou pnpm qui a une entrée `tarball`, `repo` ou `directory` est refusé par son nom
  (`internal/hermeto/input.go`:170-175, 306-310).
- **Construction** (pièce E, mesurée le 04/12 avec pnpm 12.26.0, `verdicts-e-types.md`, section « pnpm servi par env ») :
  `closure env` écrit `pnpm_config_registry=file://<sortie>/deps/npm/` et `PNPM_CONFIG_TRUST_LOCKFILE=true` ; pnpm prend chaque
  archive de `deps/npm` et refuse une archive altérée (`ERR_PNPM_TARBALL_INTEGRITY`). **La construction a besoin des `.tgz`
  d'origine** à cette place. Aide du banc nommée alors : `pnpm_config_manage_package_manager_versions=false`, sinon pnpm 12
  bascule vers la version épinglée par le projet (11.20.0) et la télécharge.

### Cas pnpm du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel`)

- `pnpm-ni` (antfu/ni) : 522 entrées, toutes de registre avec `integrity` ; `pnpm-workspace.yaml` avec `catalogs`,
  `shellEmulator`, `trustPolicy: no-downgrade`, `trustPolicyIgnoreAfter` ; `packageManager: pnpm@11.20.0` ; 286 lignes
  `os`, `cpu` ou `libc` dans le verrou (paquets de plateforme) ; script `prepare`.
- `pnpm-defu` (unjs/defu) : 500 entrées de registre avec `integrity` ; `packageManager: pnpm@10.33.4` ; script `prepack`.
- **Aucune entrée `tarball`, git ni `directory`** dans le corpus : ces formes n'auront que des témoins de banc.
- L'oracle écrit les 522 archives de `pnpm-ni`, **toutes plateformes confondues**.

### pnpm sur l'hôte (relevé du 10/12)

- `command -v pnpm` donne la cale de mise (`~/.local/share/mise/shims/pnpm`).
- Le vrai binaire : `~/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0/pnpm`, `--version` : `12.26.0`. C'est un **exécutable
  ELF** de 61 Mo (pas un script node), avec un dossier `dist/` (5,7 Mo : `node_modules`, `node-gyp-bin`). Ce qu'il exécute
  ensuite (node embarqué, `node-gyp-bin`) : N.
- Chaînes relevées dans le binaire (`grep -a`, pas une mesure de comportement) : `pmOnFail` et le message « Set `pmOnFail` to
  `ignore` to skip the version switch » ; `devEngines` ; `ignore-pnpmfile` ; `configDependencies` ; `trustLockfile` ;
  `supportedArchitectures` ; `store-dir` ; `PNPM_CONFIG_MINIMUM_RELEASE_AGE`. Aucune chaîne `managePackageManagerVersions`,
  alors que le banc du 04/12 a coupé la bascule par `pnpm_config_manage_package_manager_versions=false` (à remesurer).

## 2. Risques d'exécution et de lecture à mesurer

- **Bascule de version** (le `GOTOOLCHAIN` de pnpm) : `packageManager` ou `devEngines.packageManager` fait télécharger et
  lancer une autre version de pnpm. Mesuré le 04/12 à la construction ; au téléchargement : N.
- **`.pnpmfile.cjs`** : du JavaScript du projet (`readPackage`, `afterAllResolved`…) chargé par pnpm ; `--ignore-pnpmfile` :
  N pour `fetch`.
- **`configDependencies`** (`pnpm-workspace.yaml`) : des paquets installés avant tout le reste, dont un `pnpmfile` peut être
  chargé : du code d'un paquet exécuté (N).
- **Scripts du cycle de vie** : `prepare` et les `postinstall` des dépendances ; `--ignore-scripts` (N pour `fetch`).
- **Réglages lus** : `.npmrc` (projet, racine de l'espace de travail, `~/.npmrc`), réglages globaux de pnpm (`XDG_CONFIG_HOME`),
  réglages de `pnpm-workspace.yaml` (registres, `overrides`, `patchedDependencies`, `trustPolicy`, `minimumReleaseAge`…),
  variables `npm_config_*` et `pnpm_config_*` (N).
- **Dossiers parents** : pnpm cherche la racine de l'espace de travail (`pnpm-workspace.yaml`) vers le haut (N), comme cargo et
  yarn.

## 3. Conception proposée (à sec, à revoir après les mesures)

1. **Binaire** : le vrai pnpm, jamais la cale de mise. `CLOSURE_PNPM` ou le `PATH`, chemin résolu, cale refusée (leçons de
   cargo : nom du chemin résolu, puis sonde `--version` sans réseau dans le même environnement que le téléchargement), version
   au journal.
2. **Bascule de version coupée** : pnpm de l'hôte, quelle que soit la version épinglée par le projet (journalisée), ou refus
   si elle diffère (D-P2).
3. **Copie** sous `<sortie>/tmp-pnpm`, sans `.pnpmfile.cjs`, sans `.npmrc`, sans `.git` ; `pnpm-workspace.yaml` réduit à ce
   que closure admet (catalogues, `packages`) ou refusé s'il porte autre chose (D-P4) ; `configDependencies` refusé.
4. **Environnement vidé** : `PATH` réduit à pnpm, `HOME`, `XDG_*` et magasin neufs, registre fixé (celui du mandataire pnpm ou
   `https://registry.npmjs.org/`), `--ignore-scripts`, `--ignore-pnpmfile`, `SSL_CERT_FILE` de l'appelant.
5. **Parents** : refus si un parent de la copie porte `pnpm-workspace.yaml` ou `.npmrc` (à régler par les mesures).
6. **Plateformes** : toutes celles du verrou, comme l'oracle (`supportedArchitectures` à tout, ou un passage par plateforme
   comme npm : N).
7. **Après pnpm** : closure contrôle chaque archive contre l'`integrity` du verrou et l'écrit à plat comme aujourd'hui (D-P3,
   « Remettre la forme »). **Condition** : que pnpm laisse les `.tgz` d'origine quelque part. Prédiction (faible) : il ne les
   laisse pas ; son magasin garde les fichiers dépaquetés et un index par paquet. Si la prédiction tient, D-P3 change de nature
   (section 4).
8. **Mandataire** : celui du type pnpm devient le registre de pnpm, identifiants dans un fichier de réglages de pnpm (0600),
   jamais journalisés, comme npm.

## 4. Décisions qui reviendront au propriétaire, après les mesures

- **D-P1, commande** : `pnpm fetch` (verrou seul) ou `pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile`.
- **D-P2, version** : pnpm de l'hôte avec bascule coupée, ou refus si la version épinglée diffère.
- **D-P3, forme** : si pnpm ne garde pas les `.tgz`, trois voies, chacune avec son prix :
  - (a) garder la forme : les `.tgz` ne peuvent venir que d'un téléchargement à part (le client de closure, comme Hermeto), et
    pnpm ne servirait plus qu'à vérifier ; c'est se substituer au binaire pour les octets ;
  - (b) prendre la forme de pnpm (son magasin) : construction par `pnpm install --offline` sur ce magasin, oracle, façade et
    `closure env` à refaire, contrôle de closure sur l'index du magasin (N : ce qu'il permet de recalculer). **Prix G3** : si
    rien de l'index ne se recalcule contre l'`integrity` du verrou, closure perd son propre contrôle et s'en remet à celui de
    pnpm ;
  - (c) closure garde le téléchargement de pnpm (comme generic, rpm et deb, D1), écart nommé avec le principe.
- **D-P4, `pnpm-workspace.yaml`** : liste de clés admises, comme `.yarnrc.yml`, ou refus de tout réglage.

## 5. Mesures avant le code, avec leurs prédictions

Script `banc/pnpm_binaire.sh` (à écrire), dossiers sous `~/.cache/supply-chain-argo-l3/remplacant-go/`, vrai pnpm 12.26.0
(chemin complet, jamais la cale), copies jetables des dépôts `pnpm-ni` et `pnpm-defu`. **Chaque lancement** : `env -i`, `HOME`,
`XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME`, `XDG_STATE_HOME`, `PNPM_HOME` et `--store-dir` explicites sous le dossier
du banc ; `strace -f -e trace=execve` ; le nombre d'`execve` de pnpm (et de tout autre binaire) est compté après chaque
lancement. Repère pris avant le script, et `find -newermt` des dossiers de pnpm de l'hôte à la fin (rien ne doit y être écrit).

### Phase 1, sans réseau (`unshare -rn`) ; le script s'arrête si aucune coupure de la bascule n'est prouvée

Sans cette preuve, un lancement réseau ouvert pourrait télécharger et lancer pnpm 11.20.0 ou 10.33.4 : une installation sans
accord.

| Mesure | Prédiction |
|---|---|
| PB-O : `pnpm help fetch`, `help install`, `help store`, `help config` dans un dossier vide | les noms d'options viennent de là, pas du binaire (`--ignore-scripts`, `--ignore-pnpmfile`, `--store-dir`, `--pm-on-fail` : N) |
| PB-V : `pnpm fetch` sur `pnpm-ni` (épingle 11.20.0), réglages par défaut | pnpm tente de basculer vers 11.20.0 et échoue sur le réseau (N sur le message) ; un seul `execve` de pnpm |
| PB-V2 : même chose avec `pnpm_config_manage_package_manager_versions=false`, puis avec `--pm-on-fail=ignore` | l'une des deux coupe la bascule : l'échec devient celui du registre (réseau), aucune trace de 11.20.0 (N sur laquelle) |
| PB-V3 : la coupure retenue, sur `pnpm-defu` (épingle 10.33.4) | même chose |

### Phase 2, réseau ouvert, bascule coupée par le réglage prouvé en phase 1

| Mesure | Prédiction |
|---|---|
| PB-F : `pnpm fetch --ignore-scripts`, magasin neuf, sur `pnpm-ni` puis `pnpm-defu` | code 0 ; le magasin compte une entrée par paquet de la plateforme courante (moins que 522 et 500 : N sur le nombre) ; **aucun `.tgz`** sous le magasin, `HOME` ni la copie (faible) |
| PB-F2 : PB-F avec `supportedArchitectures` à toutes les plateformes | le magasin couvre les 522 et 500 entrées (N sur la forme du réglage) |
| PB-TL : PB-F sur `pnpm-ni` sans puis avec `PNPM_CONFIG_TRUST_LOCKFILE=true`, demandes classées (archive ou métadonnées) par un mandataire de banc en relais | sans `trustLockfile`, des demandes de métadonnées (`trustPolicy`, comme à la construction du 04/12) ; avec, des archives seulement (N) |
| PB-I : `pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile` sur `pnpm-ni` | code 0 ; même magasin que PB-F ; `node_modules` écrit ; aucun `.tgz` |
| PB-R : copie réduite : sans `.npmrc`, puis `pnpm-workspace.yaml` retiré, puis réduit à `packages` et `catalogs` ; `fetch` et `install --frozen-lockfile` | `fetch` passe dans les trois cas ; `install` compare les `settings:` et `catalogs:` du verrou à la configuration et refuse quand elles diffèrent (N, faible) |
| PB-S : lecture du magasin après PB-F | des fichiers par contenu et un index par paquet ; un lien entre l'index et l'`integrity` du verrou : N |
| PB-B : magasin de PB-F déplacé ailleurs, `pnpm install --offline --frozen-lockfile` sous `unshare -rn` depuis ce magasin ; puis un fichier du magasin altéré | code 0 ; l'altération est refusée par pnpm (N : pnpm peut ne pas relire les fichiers du magasin) |
| PB-X : `execve` pendant PB-F et PB-I | pnpm seul (N : node embarqué, `node-gyp-bin`) |
| PB-H : `connect` et noms DNS (`strace -e trace=connect,sendto` ; les noms lus dans les requêtes DNS) pendant PB-F | `registry.npmjs.org` seulement |
| PB-K : `.pnpmfile.cjs` canari, **au niveau du module** (écrit un fichier dès le chargement) et dans `readPackage` ; `fetch`, `fetch --ignore-pnpmfile`, puis `install` avec et sans l'option | chargé sans l'option, pas avec (N) ; `readPackage` : N pour `fetch` |
| PB-G2 : témoin positif : `preinstall` canari à la racine ; `install` sans puis avec `--ignore-scripts` ; `fetch` | canari écrit sans l'option, pas avec ; `fetch` ne le lance pas (N) |
| PB-P1 : `pnpm-workspace.yaml` (`packages: ['**']`) dans un parent de la copie, sur `pnpm-ni` (qui a le sien) puis sur `pnpm-defu` (qui n'en a pas) | `pnpm-ni` : pnpm s'arrête à sa racine ; `pnpm-defu` : pnpm prend le parent pour racine (N sur la forme), comme CB-P2 et CB-P3 |
| PB-P2 : `.npmrc` (registre vers un port mort) seul dans un parent, sur les deux | lu ou non : N |
| PB-D : `pnpm-lock.yaml` désaccordé avec `package.json` (une version changée), `fetch` puis `install --frozen-lockfile` | `fetch` passe (il ignore `package.json`) ; `install` refuse (faible) |
| PB-A : altération : un `integrity` du verrou changé | pnpm refuse (`ERR_PNPM_TARBALL_INTEGRITY` ou équivalent) |

`configDependencies` demande un paquet canari servi par un registre de banc (`registre_banc.py`) : mesuré dans un second
passage, après lecture des résultats de celui-ci.

## 6. Prédictions générales du chapitre (à tenir au rejeu)

- `diff_fermetures.py` : 43 sur 43, les cas `pnpm-*` égaux à l'oracle (selon D-P3).
- `konflux_pnpm.sh` : construction par pnpm inchangée, témoin altéré refusé.
- Mandataires : **pas de prédiction** pour MT pnpm tant que PB-TL n'a pas dit si pnpm demande des métadonnées : les captures du
  vrai Nexus n'ont que les archives (comme celles de cargo n'avaient pas l'index).
- Canaris : `.pnpmfile.cjs`, scripts, `configDependencies`, bascule de version, parents : rien de lancé, refus nommés.

## 7. Ce que ce chapitre ne fait pas

- jsr (`@jsr/…`) : aucun cas, N.
- Autres versions de pnpm que 12.26.0.

## Phase 1, passage 1 (2026-12-10T15:56:21Z, arrêté à la main à 2026-12-10T16:32:22Z ; `banc/pnpm_binaire1.sh` sur `ab0beaa2`, journal `resultats/pnpm-binaire-1.txt`)

| Mesure | Prédiction | Passage 1 |
|---|---|---|
| PB-O | noms d'options lus dans l'aide | **fait** : `fetch` n'a **pas** `--ignore-scripts` (seulement `install`) ; `fetch` et `install` ont `--ignore-pnpmfile`, `--store-dir`, `--ignore-workspace`, `--registry` ; `install` a `--cpu`, `--os`, `--libc`, `--offline`, `--frozen-lockfile`, `--frozen-store`, `--ignore-manifest-check` ; `--pm-on-fail` n'apparaît dans aucune aide lue ; `--env-file` (fichier dotenv) existe |
| PB-V | bascule tentée vers 11.20.0, échec réseau | **tenue** : « resolve pnpm@11.20.0 … Failed to fetch metadata from https://registry.npmjs.org/pnpm », code 1. **En plus** : pnpm lance `node --version` par le `PATH` (ENOENT ici, `node` absent) |
| PB-V2a (`pnpm_config_manage_package_manager_versions=false`) | la bascule coupée | **tenue** : aucune mention de 11.20.0 ; pnpm passe aux archives, puis échoue au bout de 21 min : « Lockfile failed supply-chain policy check (0/522 entries) », `ERR_PNPM_META_FETCH_FAIL` sur des **métadonnées** (`@esbuild/openbsd-x64`). La politique (`trustPolicy` du projet) demande des métadonnées dès `fetch`, ce que PB-TL mesurera |
| PB-V2b, PB-V3 | — | **non faites** : chaque cas sans réseau dure de l'ordre de 30 min (relances à 1 min par archive, 27 200 `connect` pour PB-V2a) ; arrêt à la main pendant PB-V2b |

### Passage 2 (prédictions inchangées)

PB-V2b, PB-V3-0 (pnpm-defu sans réglage), PB-V3a et PB-V3b, avec `pnpm_config_fetch_retries=0` en plus (nom du réglage : N ; si
des relances restent, le journal le montrera). PB-V3-0 doit tenter la bascule vers 10.33.4.

## Phase 1, passage 2 (2026-12-10T16:32:37Z à 16:32:39Z, `banc/pnpm_binaire1.sh … 2` sur `f08b4ee9`, journal `resultats/pnpm-binaire-2.txt`)

| Mesure | Prédiction | Passage 2 |
|---|---|---|
| PB-V2b (`--pm-on-fail=ignore`, pnpm-ni) | la bascule coupée | **tenue** : aucune mention de 11.20.0 ; échec sur les métadonnées (« Lockfile failed supply-chain policy check (0/522 entries) ») |
| PB-V3-0 (pnpm-defu, sans réglage) | bascule tentée vers 10.33.4 | **tenue** : « resolve pnpm@10.33.4 », échec réseau |
| PB-V3a, PB-V3b (pnpm-defu, les deux coupures) | la bascule coupée | **tenues** : aucune mention de 10.33.4 ; même échec sur les métadonnées (0/500) |

- `pnpm_config_fetch_retries=0` coupe les relances (0 « Will retry » ; 2 s pour les quatre cas, contre 21 min pour PB-V2a).
- **Fait nouveau** : pnpm-defu n'a ni `pnpm-workspace.yaml` ni `trustPolicy`, et la « supply-chain policy check » demande quand
  même des métadonnées : elle est active **par défaut** dans pnpm 12.26.0 (N sur le réglage qui la porte). PB-TL dira si
  `trustLockfile` la coupe au téléchargement comme à la construction.
- Dans tous les cas, pnpm lance `node --version` par le `PATH` (ENOENT ici) ; aucun autre `execve` ; rien d'écrit sous les
  dossiers de pnpm de l'hôte.
- **Coupure retenue pour la phase 2** : `--pm-on-fail=ignore`, l'option que nomme le message du binaire. Les deux coupures
  sont prouvées : la phase 2, réseau ouvert, peut être lancée.

## Phase 2 (2026-12-10T16:35:17Z à 16:39:51Z, `banc/pnpm_binaire2.sh` sur `37804b3b`, journal `resultats/pnpm-binaire-3.txt`)

Réseau ouvert, bascule coupée (`--pm-on-fail=ignore`), relances coupées. Rien d'écrit sous les dossiers de pnpm de l'hôte.

| Mesure | Prédiction | Phase 2 |
|---|---|---|
| PB-F (`fetch`) | code 0 ; magasin de la plateforme courante ; aucun `.tgz` | **fausse sur le code** : code 1 pour les deux. pnpm-ni : `fetch` **lance le `postinstall` d'esbuild** (« `node install.js` exited with exit status: 127 » : seul `node` absent l'a empêché), esbuild étant autorisé par `allowBuilds` du projet ; pnpm-defu : `ERR_PNPM_IGNORED_BUILDS` (scripts de construction ignorés = échec par défaut). **Tenue** : 0 `.tgz` (magasin, `HOME`, copie) ; magasin de la plateforme courante (378 paquets pour defu) |
| PB-F2 (`install` à toutes les plateformes du verrou : `--os`, `--cpu`, `--libc`) | les 522 et 500 entrées | **tenue** : code 0 ; index du magasin à 522 entrées pour pnpm-ni (ses clés = les 522 `integrity` du verrou) |
| PB-TL | sans `trustLockfile` : métadonnées ; avec : archives seulement | **tenue** : sans, 981 demandes de métadonnées (25 en 404) et 396 archives, puis échec sur des métadonnées ; avec, **396 archives, aucune métadonnée** (puis l'échec du `postinstall` d'esbuild, comme PB-F). `SSL_CERT_FILE` suffit à pnpm pour l'autorité du banc |
| PB-I (`install --frozen-lockfile --ignore-scripts --ignore-pnpmfile`) | code 0, aucun `.tgz` | **tenue** : code 0, 398 paquets, 0 `.tgz` |
| PB-S | fichiers par contenu, un index par paquet ; lien avec le verrou : N | `v11/files/` (fichiers nommés par sha512) et **`v11/index.db`** (SQLite) : table `package_index` dont les clés sont **exactement les `integrity` du verrou** (522/522), chaque entrée portant `tarIntegrity`, le manifeste et la liste des fichiers avec leur `digest` sha512. Pas d'archive : l'empreinte de l'archive ne se recalcule pas ; le contenu de chaque fichier, oui |
| PB-B (install `--offline` depuis le magasin déplacé) | code 0 ; altération refusée | **fausse** : `ERR_PNPM_NO_OFFLINE_META` : hors ligne, pnpm exige aussi son **cache de métadonnées** (`XDG_CACHE_HOME/pnpm/v12/metadata-full`), absent du magasin. Le témoin d'altération n'a pas de sens (échec avant). Avec `trustLockfile` : N |
| PB-X | pnpm seul | **tenue hors scripts** : pnpm et `node --version` (ENOENT) ; avec `node` dans le `PATH`, `node` est lancé (PB-K, PB-G2) |
| PB-H | `registry.npmjs.org` seulement | **tenue** : seul nom demandé au DNS (88 et 66 requêtes) |
| PB-K (`.pnpmfile.cjs` canari) | chargé sans l'option, pas avec | **tenue** : avec `node`, `fetch` et `install` chargent le module et appellent `readPackage` (canaris écrits) ; `--ignore-pnpmfile` : rien ; sans `node` : `ERR_PNPM_PNPMFILE_FAIL`, rien d'écrit |
| PB-G2 (`preinstall` canari à la racine) | écrit sans `--ignore-scripts`, pas avec ; `fetch` ne le lance pas | **tenue** : canari écrit par `install` (sh et node lancés), pas avec `--ignore-scripts`, pas par `fetch` |
| PB-R | `fetch` passe ; `install` compare `catalogs:` | `fetch` : `ERR_PNPM_IGNORED_BUILDS` (code 1) dans les deux cas ; `install` : `pnpm-workspace.yaml` **retiré → refus** (« The current "catalogs" configuration doesn't match the value found in the lockfile ») ; **réduit à `packages` et `catalogs` → code 0** |
| PB-P1 (parent `pnpm-workspace.yaml`) | ni : s'arrête à sa racine ; defu : prend le parent | **tenue** : ni échoue plus loin (`postinstall` de simple-git-hooks, sa propre racine) ; defu prend le parent pour racine (« Headless installation requires a pnpm-lock.yaml file ») |
| PB-P2 (parent `.npmrc`, port mort) | N | **non lu** : 0 connexion au port 9, pour les deux |
| PB-D (`package.json` désaccordé) | `fetch` passe ; `install` refuse | **tenue** : `fetch` télécharge tout (puis `ERR_PNPM_IGNORED_BUILDS`) ; `install --frozen-lockfile` refuse (« @types/node (lockfile: ^25.8.0, manifest: 0.0.1-desaccord) ») |
| PB-A (un `integrity` changé) | pnpm refuse | **en partie** : `ERR_PNPM_TARBALL_INTEGRITY` détecté (« Wanted … Actual »), mais pnpm écrit « is an optional dependency that could not be fetched. Excluding it from installation » et **continue sans le paquet** (377 sur 378) ; le lancement finit sur `ERR_PNPM_IGNORED_BUILDS` |

**Défaut du banc** : pour PB-D `fetch` et PB-A, la ligne lisait `$?` après un `$(cat …)` : le « code 0 » imprimé est faux ; les
journaux finissent sur `ERR_PNPM_IGNORED_BUILDS` (`resultats/pnpm-binaire-3.txt`, relevés après coup).

### Ce que la phase 2 change

- **D-P1** : `pnpm fetch` exécute les scripts de construction que le projet autorise (`allowBuilds`) et n'a pas
  d'`--ignore-scripts` ; il échoue aussi quand il en ignore. La commande ne peut être que `pnpm install --frozen-lockfile
  --ignore-scripts --ignore-pnpmfile`, plateformes du verrou passées en `--os`, `--cpu`, `--libc`, `node` absent du `PATH`.
- **`trustLockfile`** est nécessaire sous mandataire (sinon environ 1000 demandes de métadonnées, absentes des captures du
  Nexus), et suffit (archives seulement).
- **D-P3** : la prédiction faible tient : **pnpm ne garde aucune archive**. Son magasin se contrôle par fichier contre son index,
  et l'index se rattache au verrou par l'`integrity` ; l'empreinte de l'archive, que le verrou porte, n'est vérifiée que par
  pnpm. La construction hors ligne depuis ce magasin demande en plus le cache de métadonnées (ou `trustLockfile` : N).
- **Archive refusée** : pnpm continue sans le paquet ; closure devra refuser le paquet entier si une entrée du verrou manque à
  l'index.
- **Copie** : `pnpm-workspace.yaml` réduit à `packages` et `catalogs` passe ; retiré, il fait refuser.
- **Parents** : `pnpm-workspace.yaml` dans un parent, pour un projet qui n'a pas le sien : refus à prévoir ; `.npmrc` d'un
  parent : non lu.

## Relecture du conseiller après la phase 2 (relevé `date -u` : 2026-12-10T16:44:43Z), corrections et prédictions de la phase 3

### Corrections de la section « Phase 2 »

- **esbuild** : `fetch` a **tenté** le `postinstall` d'esbuild (code 127, `node` absent) ; aucune mesure ne le montre s'exécuter
  avec `node` présent, et il n'en sera pas lancé.
- **D-P1** : « ne peut être que `install` » est trop fort : aucune variante de `fetch` avec scripts coupés par un réglage n'a été
  essayée. `install --frozen-lockfile --ignore-scripts --ignore-pnpmfile` est la commande **retenue**.
- **PB-F2** : seul l'index de pnpm-ni a été lu (522) ; celui de pnpm-defu : lu en phase 3.
- **PB-P2** (« non lu ») n'a pas de témoin positif : le même `.npmrc` à la racine du projet est mesuré en phase 3.
- **PB-R** : la partie « sans `.npmrc` » n'a pas été faite (aucun des deux projets n'en a).
- « Le contenu de chaque fichier se recalcule » : non vérifié ; mesuré en phase 3.

### Prédictions de la phase 3 (`banc/pnpm_binaire3.sh`, avant le script)

| Mesure | Prédiction |
|---|---|
| PB-B2 : copie du magasin intact de PB-F2-ni (toutes plateformes), `install` retenu `--offline` aux plateformes du verrou, `PNPM_CONFIG_TRUST_LOCKFILE=true`, `unshare -rn` | code 0 (faible : N) ; aucun `.tgz` |
| PB-B3 : PB-B2 après un octet ajouté à un fichier du magasin copié | N : pnpm refuse (contrôle du magasin) ou installe le fichier altéré ; le journal et `node_modules` le diront |
| PB-A2 : `install` retenu, `trustLockfile`, registre du mandataire de banc en mode amont, archive de `tinyexec` (dépendance de production) altérée (`--altere`) | `ERR_PNPM_TARBALL_INTEGRITY`, code non nul (code relevé juste après) ; l'`integrity` de `tinyexec` absente des clés de `index.db` (N si pnpm l'écarte comme « optionnelle ») |
| PB-C : sha512 de chaque fichier de `v11/files` (magasin de PB-F2-ni) contre son nom | égal pour tous (faible : suffixe éventuel des fichiers exécutables) |
| PB-P2b : `.npmrc` (`registry=http://127.0.0.1:9/`) à la racine du projet (pnpm-defu), `install` retenu | connexions au port 9 et échec : témoin positif de PB-P2 |
| PB-F2d : lecture de `index.db` de PB-F2-defu | 500 clés, toutes au verrou |

## Phase 3 (2026-12-10T16:45:27Z à 16:45:35Z, `banc/pnpm_binaire3.sh` sur `2c7dc646`, journal `resultats/pnpm-binaire-4.txt`)

| Mesure | Prédiction | Phase 3 |
|---|---|---|
| PB-F2d | 500 clés, toutes au verrou | **tenue** : 500 sur 500 |
| PB-C | sha512 = nom pour tous | **tenue** : 10 316 égaux, et 205 égaux une fois retiré le suffixe `-exec` ; aucun différent |
| PB-B2 (magasin copié, `install --offline`, `trustLockfile`, sans réseau) | code 0 (faible) | **tenue** : code 0, 524 entrées sous `node_modules/.pnpm`, aucun `.tgz`. Avec `trustLockfile`, le cache de métadonnées n'est pas nécessaire |
| PB-B3 (un octet ajouté au `package.json` de tinyexec dans le magasin) | N | pnpm **refuse** : il tient le paquet pour absent du magasin (« snapshot not present in local store »), code 1 ; le fichier altéré n'est pas installé |
| PB-A2 (archive de tinyexec altérée, commande retenue, `trustLockfile`) | `ERR_PNPM_TARBALL_INTEGRITY`, code non nul ; `integrity` absente de l'index | **tenue** : code 1, « Wanted … Actual … » ; 120 demandes puis arrêt ; index à 110 clés, tinyexec absent |
| PB-P2b (`.npmrc` à port mort à la racine du projet) | connexions au port 9 | **tenue** : 2 343 connexions, échec : le `.npmrc` du projet est lu, celui d'un parent ne l'est pas (PB-P2 valable) |

### Bilan pour D-P3

- **(b), la forme de pnpm, est faisable** : le vrai pnpm télécharge (commande retenue, toutes plateformes du verrou,
  `trustLockfile`) ; la fermeture est son magasin (`v11/files`, `v11/index.db`) ; closure peut contrôler que les clés de l'index
  sont **exactement** les `integrity` du verrou (tout ou rien) et que chaque fichier a le sha512 de son nom ; la construction se
  fait hors ligne par `pnpm install --offline --frozen-lockfile` sur ce magasin ; pnpm refuse un fichier altéré du magasin.
- **Prix de (b)** :
  - le contrôle de l'archive contre l'`integrity` du verrou est fait **par pnpm seul** (PB-A2) ; closure ne peut plus le refaire
    (aucune archive) ; il contrôle l'index et les fichiers ;
  - les cas pnpm ne peuvent plus être égaux à l'oracle gelé (`deps/npm/*.tgz`) ; `closure env`, la pièce E de pnpm et la façade
    (sortie façon Hermeto, `deps/pnpm/…`) changent ; le magasin (`v11`) lie la construction à pnpm 12 ;
  - `trustLockfile` au téléchargement coupe la vérification de politique par défaut de pnpm (Hermeto ne le pose qu'à la
    construction) ;
  - `pnpm-workspace.yaml` réduit à `packages` et `catalogs` : un projet dont le verrou porte d'autres réglages comparés
    (`overrides`, `patchedDependencies`) sera refusé (N).
- **(c), closure garde le téléchargement** (comme Hermeto, et comme generic, rpm et deb) : rien ne change, l'écart au principe est
  nommé. L'ancienne voie (a) donne les mêmes octets que (c) ; elle est fondue dans (c).
- **Sous (c), sans objet** (N, mesurés seulement si (b) est retenue) : identifiants sous le vrai pnpm, `devEngines.packageManager`,
  entrées git, `tarball` et `directory`, `configDependencies`.

## Décision du propriétaire (relevé `date -u` juste après la réponse : 2026-12-10T16:59:19Z)

- **D-P3 : « Forme de pnpm (Reco.) »** : le vrai pnpm télécharge, la fermeture des paquets pnpm devient son magasin, contrôlé par
  closure (clés de l'index = `integrity` du verrou, sha512 de chaque fichier) ; la construction se fait hors ligne sur ce magasin.
  Prix acceptés avec la question : contrôle de l'archive par pnpm seul ; cas pnpm hors de l'oracle gelé ; `closure env`,
  construction et façade à refaire ; magasin lié à pnpm 12 ; `trustLockfile` au téléchargement ; `pnpm-workspace.yaml` réduit.
- **Suite** : avant tout code, cadrage de la conception (forme de sortie, `closure env`, façade, oracle des cas pnpm, D-P2 et
  D-P4) et mesures des points restés N (identifiants sous le vrai pnpm, `devEngines.packageManager`, entrées git, `tarball` et
  `directory`, `configDependencies`, construction par `closure env`), prédits et commités avant leurs scripts.

## Conception sous D-P3 (b), à sec (relevé `date -u` : 2026-12-10T17:27:01Z), avant les mesures de la phase 4 et avant tout code

1. **Commande** (D-P1, retenue) : `pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore`, avec
   `--os`, `--cpu` et `--libc` à toutes les valeurs du verrou, `--store-dir <sortie>/deps/pnpm/store`,
   `PNPM_CONFIG_TRUST_LOCKFILE=true`, registre fixé (`--registry` : le mandataire pnpm ou `https://registry.npmjs.org/`), sur une
   copie sous `<sortie>/tmp-pnpm` ; `node_modules` de la copie jeté. Pas de relance.
2. **Binaire** : `CLOSURE_PNPM` ou `pnpm` du `PATH`, chemin résolu qui se nomme `pnpm` (la cale de mise est refusée), sonde
   `--version` dans le même environnement, version au journal. `PATH` réduit à un lien vers pnpm : ni `node` ni `sh` (scripts
   et `.pnpmfile.cjs` ne peuvent pas tourner, en plus des options).
3. **Environnement** : `env -i`, `HOME`, `XDG_*` et `PNPM_HOME` neufs sous `tmp-pnpm`, `SSL_CERT_FILE` de l'appelant, vidages
   limités.
4. **Copie** : tout l'arbre du paquet, sans `.npmrc` (le `.npmrc` du projet est lu, PB-P2b), `.pnpmfile.cjs`, `.git`,
   `node_modules` ; liens internes seulement. `pnpm-workspace.yaml` **réécrit** par closure dans la copie, toujours (même absent du
   projet), réduit aux clés admises (D-P4) : pnpm s'arrête alors à la racine de la copie (PB-P3), et aucun parent ne compte.
   `configDependencies` : refus avant pnpm.
5. **Version** (D-P2) : la bascule est coupée ; la version épinglée (`packageManager`, `devEngines.packageManager`) est
   journalisée.
6. **Entrées git, `tarball` et `directory` hors du paquet** (D-P5, nouvelle) : refus du paquet avant pnpm, comme la façade
   aujourd'hui (`internal/hermeto/input.go`:170-175) ; aucune dans le corpus. À rouvrir sur un cas réel.
7. **Mandataire** : `--registry` vers le mandataire pnpm ; identifiants dans un fichier d'authentification à part
   (`--npmrc-auth-file`, 0600, `//<hôte>/<chemin>/:_auth=<base64>`), jamais journalisés.
8. **Après pnpm, contrôles de closure**, tout ou rien par paquet :
   - chaque fichier de `v11/files` a le sha512 de son nom (suffixe `-exec` admis) ;
   - les clés de `package_index` dans `v11/index.db` sont **exactement** les `integrity` des entrées de registre du verrou
     (une absente : pnpm l'a écartée, PB-A ; une en plus : refus) ;
   - lecture de `index.db` par un lecteur SQLite **écrit dans closure** (lecture seule, clés de la table seulement), comme les
     autres formats de l'outil ; pas de bibliothèque tierce (N : taille du code, à juger au code).
9. **Sortie** : `deps/pnpm/store/v11/` (`files`, `index.db`) ; `v11/projects` retiré s'il ne porte que des liens vers la copie
   jetée (PB-PJ). `closure.json` : les entrées pnpm gardent leurs purls et leur preuve (`integrity` du verrou, contrôlée contre
   l'index) ; les fichiers du magasin y sont listés avec leur sha512. SBOM inchangés (tirés du verrou).
10. **Construction** (`closure env`) : pour les paquets pnpm, `pnpm_config_store_dir` vers le magasin, `pnpm_config_offline=true`,
    `PNPM_CONFIG_TRUST_LOCKFILE=true`, `pnpm_config_frozen_store=true` (magasin en lecture seule, N), bascule coupée ; le registre
    `file:` sur `deps/npm` reste pour les autres paquets npm.
11. **Oracle et bancs** : les cas `pnpm-*` de `diff_fermetures.py` sont comparés par leurs SBOM et par la couverture (clés de
    l'index = archives de l'oracle, par `integrity`), plus octet pour octet ; `konflux_pnpm.sh`, MT pnpm et MT-fetch-1 pnpm sont
    refaits sur la nouvelle forme.

### Décisions qui reviendront au propriétaire après la phase 4

- **D-P2** : version : pnpm de l'hôte (bascule coupée, version épinglée journalisée), ou refus si elle diffère (les deux cas du
  corpus seraient refusés : ils épinglent 11.20.0 et 10.33.4, l'hôte a 12.26.0).
- **D-P4** : `pnpm-workspace.yaml` : clés admises gardées et les autres retirées (journalisé), ou refus de toute clé hors liste
  (pnpm-ni serait refusé : `shellEmulator`, `trustPolicy`, `onlyBuiltDependencies`, `allowBuilds`, `update`).
- **D-P5** : entrées git, `tarball`, `directory` : refus, ou chapitre à part.

### Prédictions de la phase 4 (`banc/pnpm_binaire4.sh`, avant le script)

| Mesure | Prédiction |
|---|---|
| PB-RP : deux lancements de la commande retenue sur pnpm-ni, magasins neufs | `v11/files` identiques (noms et contenus) ; `index.db` différents octet pour octet (`checkedAt`, N) : **une fermeture pnpm ne se reproduit pas au bit près** (faible) |
| PB-PJ : contenu de `v11/projects` | des liens vers la copie (N) |
| PB-SS : `pnpm store status` sur un magasin sain, puis après un octet ajouté à un fichier | code 0, puis non nul (N) |
| PB-P3 : pnpm-defu sous un parent à `pnpm-workspace.yaml`, copie munie d'un `pnpm-workspace.yaml` réduit (`packages: []`) | code 0 : pnpm s'arrête à la copie (faible) |
| PB-IW : `--ignore-workspace` sur pnpm-defu sous ce parent, puis sur pnpm-ni (qui a le sien) | defu : code 0 (N) ; ni : N (catalogues perdus, refus possible) |
| PB-W4 : pnpm-ni, `pnpm-workspace.yaml` réduit à `packages` et `catalogs` | code 0 (comme PB-R1) |
| PB-DE : `devEngines.packageManager` (pnpm 11.20.0) ajouté à pnpm-defu, avec `--pm-on-fail=ignore`, sans réseau | aucune bascule (N) ; sans l'option : bascule tentée |
| PB-M : mandataire de banc en mode copie sur les captures du vrai Nexus (`npm-proxy`), `--exige-auth`, sans réseau, `--npmrc-auth-file` : juste, sans, faux | juste : code 0, 522 demandes « juste » ; sans et faux : refus au premier 401, quelques demandes (N sur le nombre) ; aucun canari dans le journal |
| PB-E : construction hors ligne (`unshare -rn`) depuis le magasin de PB-RP, sources d'origine (avec leur `pnpm-workspace.yaml`), variables du point 10, magasin en lecture seule | code 0 ; `index.db` inchangé ; puis un fichier altéré : refus |

## Additif après relecture de la conception (relevé `date -u` : 2026-12-10T17:31:39Z), avant `banc/pnpm_binaire4.sh`

### Corrections de la conception

- **Relances** (point 1, « pas de relance ») : pnpm relance lui-même (21 min pour PB-V2a hors réseau). L'outil gardera les
  réglages par défaut de pnpm (`fetch-retries`), mesurés en PB-M sous `timeout` ; si un mot de passe faux donne des centaines de
  401, une porte comme celle de cargo sera proposée au propriétaire, pas décidée ici (le mandataire de banc ne limite pas).
- **D-P5 est un recul pour `closure fetch`** : le cœur accepte aujourd'hui les entrées locales de pnpm ; seule la façade les
  refuse. Bancs validés concernés et prédictions :
  - `file_racine.sh` (`tarball: file:vendor/…tgz` dans le paquet ; closure : ok admis, absent, altéré et dossier refusés) et
    `local_racine.sh` (dedans admis, hors refusé) : les refus restent avant pnpm (lecteur et contrôle de l'empreinte locale,
    inchangés) ; les cas admis passent par pnpm, qui lit l'archive ou le dossier **dans la copie** (sans réseau) : mesuré en
    PB-LF et PB-LD ;
  - `chemins_file.sh` (lecture seule, sous `unshare -rn`) : refus inchangés, avant pnpm ;
  - `verrous_local_dev_js.sh` (`closure read`) : inchangé ;
  - `c2_backends.sh` et `c2_natif_identique.sh` (L8, « les octets natifs ne changent pas » entre deux binaires) : la partie pnpm
    changera de forme ; L8 ne tiendra plus pour elle (écart prévu, à dire au rejeu).
  D-P5 se réduit donc à : **entrées git et `tarball` distantes refusées** (aucune dans le corpus, refusées déjà par la façade) ;
  entrées locales dans le paquet admises par pnpm sur la copie ; entrées locales hors du paquet refusées (la copie ne porte que
  l'arbre du paquet).
- **D-P4** : la réduction garde `catalog` (au singulier) comme `catalogs`.
- **D-P2** : le téléchargement et la construction doivent employer le **même** pnpm (forme du magasin `v11`) : la version épinglée
  par le projet est ignorée aux deux bouts.
- **Espaces de travail à plusieurs projets** (`importers` multiples) : N, nommé ; aucun cas dans le corpus.

### Mesures ajoutées à la phase 4

| Mesure | Prédiction |
|---|---|
| PB-A3 : commande retenue, `trustLockfile`, mandataire de banc en mode amont, archive d'un paquet de plateforme (`@esbuild/linux-s390x`) altérée ; code relevé juste après | pnpm écarte le paquet comme « optionnel » et **finit en code 0** ; sa clé manque à l'index (faible) : la porte de clés de closure est alors la seule barrière |
| PB-M (complété) : en plus de juste, sans et faux, sous `timeout 900` : 302 hors du préfixe (`--redirige`) ; redirection vers un autre port avec identifiants (`--redirige-vers`) ; une archive en 403 (`--interdit`) | 302 suivi (N) : **recul** face à la règle validée X5 `redirige` du client de closure, comme le `dl` de cargo ; `Authorization` renvoyé à l'autre port : N ; 403 : échec, demandes après le 403 : N |
| PB-E (complété) : magasin tel que closure le livrerait (`projects` retiré, autre chemin, lecture seule), (a) dates neuves, (b) dates ramenées à `SOURCE_DATE_EPOCH` ; puis un fichier altéré **avec sa date remise** (`touch -r`) | (a) et (b) code 0 ; altération : N (si pnpm se fie aux dates, il ne la voit pas, et la limite sera nommée) |
| PB-L : `grep -a` de `index.db` et `projects` : chemin de la copie, du magasin, `HOME`, URL du mandataire, canaris | 0 dans `index.db` (faible) ; `projects` : des chemins de la copie (N) |
| PB-PK : champ `pnpm` de `package.json` avec un `overrides` absent du verrou ; puis un `.env` du projet (`pnpm_config_registry` vers un port mort) | `overrides` : refus de `--frozen-lockfile` (N) ; `.env` : non lu (N) |
| PB-LF : paquet à `tarball: file:vendor/<archive>` (forme de `file_racine.sh`), commande retenue, sans réseau | code 0 ; clé de l'archive locale dans l'index (N) |
| PB-LD : paquet à dépendance locale `directory` (forme de `verrous_local_dev_js.sh`), sans réseau | code 0 ; rien dans l'index pour elle (N) |

Le choix de lister ou non `index.db` dans `closure.json` attend PB-RP : s'il change d'un lancement à l'autre, ou bien
`closure.json` ne se reproduit pas, ou bien `index.db` n'est pas couvert ; et chaque « égal » des bancs (X1, MT-juste contre
MT-base, MT-fetch-1) devra être redéfini pour pnpm.

## Phase 4 (2026-12-10T17:33:45Z à 17:37:35Z, `banc/pnpm_binaire4.sh` sur `0b6d5753`, journal `resultats/pnpm-binaire-5.txt`)

Copies « comme closure » (sans `.npmrc`, `.pnpmfile.cjs`, `.git`, `node_modules` ; `pnpm-workspace.yaml` réduit). Rien d'écrit sous
les dossiers de pnpm de l'hôte.

| Mesure | Prédiction | Phase 4 |
|---|---|---|
| PB-RP | `files` identiques ; `index.db` différents (faible) | **tenue** : `v11/files` identiques ; `index.db` différents octet pour octet ; clés identiques (522, toutes au verrou) |
| PB-W4 (pnpm-ni, yaml réduit) | code 0 | **tenue** (PB-RP1 et 2, code 0 ; retirées : `shellEmulator`, `trustPolicy`, `trustPolicyIgnoreAfter`, `onlyBuiltDependencies`, `allowBuilds`, `update`) |
| PB-PJ | des liens vers la copie | **tenue** : un lien vers la copie jetée |
| PB-L | 0 dans `index.db` | **tenue** : chemin de la copie, du magasin, `HOME`, URL du mandataire : 0 dans `index.db` ; `projects` : le lien seul |
| PB-SS (`pnpm store status`) | code 0, puis non nul | **fausse** : code 0 et « Packages in the store are untouched » **même après un octet ajouté** : sans valeur comme contrôle |
| PB-P3 (defu, yaml réduit écrit, parent à yaml) | code 0 | **tenue** : pnpm s'arrête à la copie |
| PB-IW (`--ignore-workspace`) | defu : N ; ni : N | defu : code 0 ; **ni : refus** (catalogues ignorés : « catalogs configuration doesn't match ») : l'option n'est pas retenue ; le yaml écrit suffit |
| PB-DE (`devEngines.packageManager`) | coupé par `--pm-on-fail=ignore` | **tenue** : avec l'option, aucune mention de 11.20.0 ; sans, « resolve pnpm@11.20.0 » |
| PB-PK `pnpm.overrides` dans `package.json` | refus (N) | **non lu** : code 0 (pnpm 12 ne lit pas le champ `pnpm` ici, ou le tient pour accordé : N sur la cause) |
| PB-PK `.env` du projet | non lu (N) | **non lu** : 0 connexion au port 9 |
| PB-A3 (paquet de plateforme altéré) | code 0, clé absente (faible) | **tenue** : `ERR_PNPM_TARBALL_INTEGRITY`, « optional dependency … Excluding it », **code 0** ; index à 521 clés, celle du paquet absente. **La porte de clés de closure est la seule barrière** |
| PB-M juste | code 0, 522 « juste » | **tenue** : 522 « juste », index à 522 clés au verrou ; plus 1 demande `/repository/npm-proxy/pnpm` (métadonnées de pnpm lui-même, malgré `--pm-on-fail=ignore`) en 404 « juste », sans effet |
| PB-M sans, faux | refus au premier 401 (N sur le nombre) | **tenue** : 2 demandes (« sans », « fausse »), code 1 en 1 s : pas de relance sur 401 |
| PB-M 302 hors du préfixe | suivi (N) | **suivi** : la demande redirigée part **sans** `Authorization` (401 « sans » sur `/hors-prefixe/…`), code 1. Sur un mandataire qui servirait la cible sans identifiants, pnpm l'accepterait : **recul** face à X5 `redirige` |
| PB-M autre port | `Authorization` renvoyé : N | **suivi, sans identifiants** : 200 « sans » sur le port 18444, **code 0** : recul face à X5 ; l'archive reste contrôlée par pnpm contre le verrou |
| PB-M 403 | échec | **tenue** : code 1 au 403 (136 archives avant, en parallèle) |
| PB-M canaris | 0 | **tenue** : 0 dans le journal de pnpm, celui du mandataire et `index.db` |
| PB-E a (dates neuves) et b (dates à `SOURCE_DATE_EPOCH`) | code 0 | **tenues** : code 0, +396, `index.db` inchangé (magasin en lecture seule, `frozen_store`) |
| PB-E c (octet ajouté, **date remise**) | N | **le fichier altéré est installé**, code 0 : à la construction, pnpm ne relit pas un fichier dont la date n'a pas bougé (au passage 3, l'altération à date neuve était vue) |
| PB-LF (`tarball: file:vendor/…`) | code 0, clé dans l'index (N) | **tenue** : code 0 ; clé `integrity` + `file:vendor/…` dans l'index |
| PB-LD (`directory`) | code 0, rien dans l'index (N) | **tenue** : code 0 ; index vide |

### Ce que la phase 4 change

- **Reproductibilité** : `index.db` change à chaque lancement (même clés). Proposé : `closure.json` liste les fichiers de
  `v11/files` (reproductibles) et les **clés** de l'index, pas les octets d'`index.db` ; un « égal » des bancs se définit pour pnpm
  par les fichiers et les clés.
- **Contrôle à la construction** : pnpm ne recalcule pas un fichier du magasin dont la date n'a pas changé, et `pnpm store status`
  ne voit rien. Proposé : `closure env` recontrôle le sha512 de chaque fichier de `v11/files` contre son nom, et les clés de
  l'index contre le verrou, **avant** de rendre l'environnement (refus sinon).
- **Redirections** : pnpm suit un 302 hors du préfixe et vers un autre port (sans renvoyer les identifiants) : recul face à la
  règle X5 du client de closure ; l'archive reste contrôlée contre le verrou par pnpm, puis par closure (clés et fichiers).
- **Mot de passe faux** : 2 demandes, pas de flot de 401 : aucune porte à proposer.
- `v11/projects` retiré à la sortie ; `--ignore-workspace` écarté ; `.env` et `pnpm.overrides` non lus.
- **Entrées locales** dans le paquet : admises par pnpm sur la copie (archive : clé dans l'index ; dossier : rien).

## Relecture du conseiller après la phase 4 (relevé `date -u` : 2026-12-10T17:41:25Z) : corrections et prédictions de la phase 4b (hors ligne)

### Corrections

- **PB-L** : la ligne « URL du mandataire : 0 » ne prouve rien (S1 vient du vrai registre) ; relue en 4b sur le magasin de M-juste.
- **PB-E c** : elle change deux choses à la fois (magasin en lecture seule sous `frozen_store`, date remise) ; écrire « sous
  `frozen_store`, date remise, le fichier altéré est installé », pas « pnpm ne relit pas ». La case manquante est mesurée en 4b.
- **« Archives seulement »** (PB-TL) a été mesuré avec `fetch` ; la commande retenue demande aussi les métadonnées de `pnpm` ;
  « sans effet » n'est montré que pour un 404 : le cas 200 est relu dans le journal du mandataire de PB-A3 (mode amont).
- **Compte des `execve`** omis en phase 4 : relu dans les traces de PB-RP1 et PB-A3 (M-juste n'avait pas de trace).
- **`index.db` après le téléchargement** : la conception ne listait que les fichiers et les clés ; une liste de fichiers d'une
  entrée changée pour pointer vers d'autres fichiers valides du magasin passerait les deux contrôles. Choix à poser au
  propriétaire : empreinte d'`index.db` dans `closure.json` (différente à chaque lancement), ou limite nommée.
- **Chemin Konflux** : `konflux_pnpm.sh` lit `prefetch.env` et lance pnpm, sans closure à la construction : le recontrôle par
  `closure env` n'y tourne pas, et seul le contrôle de pnpm reste (limite de PB-E c).

### Prédictions de la phase 4b (`banc/pnpm_binaire4b.sh`, avant le script)

| Mesure | Prédiction |
|---|---|
| PB-L2 : `grep -a` de `127.0.0.1:18443` dans `index.db` de M-juste | 0 (faible) : X6 tient pour pnpm |
| PB-E d : magasin L-a (dates neuves, lecture seule), `frozen_store`, un fichier altéré avec une date **neuve** | refus, ou fichier altéré écarté (comme le passage 3) ; N sous `frozen_store` |
| PB-K4 : `overrides` dans `pnpm-workspace.yaml` (verrou écrit par pnpm hors ligne, dépendance locale) ; copie réduite, commande retenue | le verrou porte `overrides:` ; la copie réduite est **refusée** (« overrides … doesn't match », N sur le texte) |
| PB-K5 : `autoInstallPeers: false` dans `pnpm-workspace.yaml`, même chose | le verrou porte `settings: autoInstallPeers: false` ; copie réduite refusée (N) |
| PB-K6 : `pnpm.overrides` dans `package.json`, verrou écrit hors ligne | le verrou ne porte pas d'`overrides` (pnpm 12 ne lit pas ce champ) (N) : témoin positif de PB-PK |
| PB-X4 : `execve` de PB-RP1 et PB-A3 ; demandes `/pnpm` dans le journal de PB-A3 (amont, vrai registre) | pnpm seul et `node --version` (ENOENT) ; `/pnpm` en 200, puis **aucune** archive de pnpm demandée |

## Phase 4b (2026-12-10T17:41:55Z à 17:41:56Z, `banc/pnpm_binaire4b.sh` sur `019e13c5`, journal `resultats/pnpm-binaire-6.txt`)

| Mesure | Prédiction | Phase 4b |
|---|---|---|
| PB-L2 | 0 | **tenue** : ni `127.0.0.1:18443` ni `npm-proxy` dans l'index de M-juste : X6 tient pour pnpm |
| PB-E d (`frozen_store`, altération à date neuve) | refus ou fichier écarté (N) | **refus** : « snapshot not present in local store », code 1. Avec PB-E c : sous `frozen_store`, pnpm ne relit que les fichiers dont la date a changé ; une altération à **date remise** passe |
| PB-K4 (`overrides` du yaml) | le verrou le porte ; copie réduite refusée | **tenue** : `overrides:` au verrou ; « The current "overrides" configuration doesn't match » |
| PB-K5 (`autoInstallPeers: false`) | `settings` au verrou ; copie réduite refusée | **tenue** : « settings.autoInstallPeers … doesn't match » |
| PB-K6 (`pnpm.overrides` de `package.json`) | non lu | **tenue** : aucun verrou écrit (pnpm cherche \`lib2\` au registre, sans réseau) : le champ n'est pas lu, ce qui explique PB-PK |
| PB-X4 | pnpm et `node --version` ; `/pnpm` en 200 sans archive de pnpm | **tenue** : PB-RP1 et PB-A3 : pnpm et une tentative `node` (ENOENT) ; PB-A3 : 1 demande `/pnpm` en 200 au vrai registre, aucune archive de pnpm |

- **D-P4 précisé** : les réglages que pnpm compare au verrou (\`overrides\`, \`settings\` comme \`autoInstallPeers\` et
  \`excludeLinksFromLockfile\`, catalogues…) doivent être **gardés** dans la copie, sinon pnpm refuse ; seuls des réglages
  inertes (sans registre, ni crochet, ni script) peuvent l'être. La liste fermée sera fixée au code d'après les champs que le
  verrou porte.

## D-P3 reconfirmée (relevé `date -u` juste après la réponse : 2026-12-10T18:26:56Z)

- **« Garder forme pnpm »**, avec les prix mesurés après la première réponse : fermeture non reproductible au bit près
  (`index.db`) ; à la construction, un fichier altéré à date remise est installé par pnpm, et le chemin Konflux n'a pas de
  closure pour le recontrôler ; un paquet optionnel altéré finit en code 0 (porte de clés de closure seule barrière) ;
  redirections suivies sans identifiants ; lecteur SQLite propre à closure. pnpm n'est pas un type du service.

### Lectures pour les questions suivantes

- **Vérificateur** : `closure env` recontrôle chaque fichier qu'il emploie contre le sha256 de `closure.json`
  (`internal/environment/environment.go`:66-73) ; rien ne refuse un fichier non listé. `index.db` est inchangé par une
  construction sous `frozen_store` et en lecture seule (PB-E ; `frozen_store` seul : N).
- **Clés que pnpm 12 compare au verrou** (chaînes du binaire, `grep -a`, pas une mesure ; mesurées : `overrides` et
  `autoInstallPeers`, PB-K4 et PB-K5) : `settings.autoInstallPeers`, `excludeLinksFromLockfile`, `injectWorkspacePackages`,
  `dedupeInjectedDeps`, `addMissingPeerTypes`, `linkWorkspacePackages`, `integrityTarget` ; sections `catalogs`, `overrides`,
  `packageExtensionsChecksum`, `patchedDependencies`, `pnpmfileChecksum`, `ignoredOptionalDependencies`.
- **`local_racine.sh`** : le cas pnpm « dedans » met `lib` dans le paquet lui-même : il reste admis.

## Décisions D-P2, D-P4, D-P5 et D-P6 (relevé `date -u` juste après les réponses : 2026-12-10T18:27:52Z)

- **D-P2 : « pnpm de l'hôte (Reco.) »** : bascule coupée (`--pm-on-fail=ignore`) au téléchargement et à la construction, version
  épinglée journalisée ; même pnpm aux deux bouts.
- **D-P4 : « Liste + retrait (Reco.) »** : la copie garde `packages`, `catalog`, `catalogs`, `overrides`, `packageExtensions`,
  `ignoredOptionalDependencies`, `autoInstallPeers`, `excludeLinksFromLockfile`, `injectWorkspacePackages`,
  `dedupeInjectedDeps`, `dedupePeers`, `peersSuffixMaxLength`, `addMissingPeerTypes`, `linkWorkspacePackages` ; les autres
  clés sont retirées et journalisées ; `patchedDependencies` et `configDependencies` font refuser. Une clé comparée absente de la
  liste fait refuser pnpm (échec fermé).
- **D-P5 : « Refuser (Reco.) »** : entrées git et `tarball` distantes d'un verrou pnpm refusées avant pnpm (recul nommé pour
  `closure fetch`) ; entrées locales dans le paquet admises ; hors du paquet, refusées.
- **D-P6 : « sha256 d'index.db (Reco.) »** : `index.db` listé dans `closure.json` comme tout fichier, recontrôlé par `closure env` ;
  `closure.json` diffère d'un lancement à l'autre pour pnpm.
- **Suite** : prédictions du code et des témoins (bancs touchés : `diff_fermetures.py`, `konflux_pnpm.sh`, `pieces_e.sh` pour
  pnpm, `mandataires_temoins.sh` pnpm et MT-fetch-1 pnpm, `konflux_mandataire.sh`, `file_racine.sh`, `local_racine.sh`,
  `c2_backends.sh`, `c2_natif_identique.sh`), écrites et commitées avant le code.

## Conception du code et prédictions des témoins (relevé `date -u` : 2026-12-10T18:30:18Z), avant tout code

### Code

1. **`internal/sqlite`** (nouveau, écrit dans closure) : lecteur en lecture seule du format de fichier SQLite 3 (en-tête, pages de
   B-arbre de table et d'index, enregistrements, pages de débordement), qui rend les lignes de `sqlite_master` et la première
   colonne d'une table `WITHOUT ROWID`. Refus d'un fichier `-wal` ou `-journal` à côté, d'un en-tête inconnu, d'une page hors du
   fichier, d'une boucle. Tests : une base écrite par le `sqlite3` de Python dans les tests (donnée de test commitée, petite),
   et l'`index.db` réel relu dans un banc.
2. **`internal/closure/pnpm.go`** (nouveau), sur le modèle de `cargo.go` :
   - `FindPnpm` : `CLOSURE_PNPM` ou `pnpm` du `PATH`, chemin résolu qui se nomme `pnpm` (la cale de mise mène à `mise` :
     refus), sonde `--version` dans le même environnement que le téléchargement, version au journal ;
   - entrées : registre (avec `integrity`) et `tarball: file:` dans le paquet → pnpm ; `directory` dans le paquet → rien à
     télécharger ; git, `tarball` distant, chemin hors du paquet → refus du paquet avant pnpm (D-P5) ;
   - copie sous `<sortie>/tmp-pnpm/<n>/src` (sans `.npmrc`, `.pnpmfile.cjs`, `.git`, `node_modules` ; liens internes) ;
     `pnpm-workspace.yaml` lu par `yamlstrict` (illisible : refus), `patchedDependencies` ou `configDependencies` : refus,
     puis réécrit en ne gardant que les blocs de premier niveau de la liste D-P4 (« packages: [] » s'il manque), clés retirées
     au journal ;
   - lancement : `pnpm install --frozen-lockfile --ignore-scripts --ignore-pnpmfile --pm-on-fail=ignore`, `--os`, `--cpu`,
     `--libc` aux valeurs du verrou, `--registry`, `--store-dir <sortie>/deps/pnpm/store`, `PNPM_CONFIG_TRUST_LOCKFILE=true` ;
     `PATH` = un lien vers pnpm seul ; `HOME`, `XDG_*`, `PNPM_HOME` neufs ; `SSL_CERT_FILE` de l'appelant ; identifiants du
     mandataire pnpm dans un fichier `--npmrc-auth-file` (0600) ; vidages limités ; relances de pnpm par défaut ; pas de relance
     par closure ; échec = refus portant la fin de la sortie ;
   - après pnpm : `v11/projects` retiré ; le magasin ne doit contenir que `v11/files/**` et `v11/index.db` ; chaque fichier de
     `files` a le sha512 de son nom (suffixe `-exec` admis) ; les clés de `package_index` sont **exactement** les `integrity`
     attendues (registre et archives locales de tous les paquets pnpm de la demande) ;
   - **tous les paquets pnpm d'une demande partagent le magasin** : un refus de l'un fait refuser tous les paquets pnpm de la
     demande (tout ou rien pour la famille ; écart nommé, aucun cas à plusieurs paquets pnpm dans les bancs) ;
   - `closure.json` : chaque fichier du magasin et `index.db` avec `path`, `size`, `sha256`, sans `url` ; `proof` `["sha512"]`
     pour `files` (nom contrôlé), `["pnpm-index"]` pour `index.db`, qui porte les purls des entrées pnpm couvertes ;
   - `--cache` non lu pour pnpm (journal).
3. **`regproxy`** : le type pnpm passe du client de closure à pnpm (registre et fichier d'authentification) ; règles de
   mandataire inchangées avant pnpm (https, URL sans `@`, une seule URL).
4. **`closure env`** : magasin pnpm présent → `pnpm_config_store_dir`, `pnpm_config_offline=true`,
   `PNPM_CONFIG_TRUST_LOCKFILE=true`, `pnpm_config_frozen_store=true`, `pnpm_config_manage_package_manager_versions=false` ;
   **recontrôle du sha256 de chaque fichier du magasin et d'`index.db`** contre `closure.json` avant de rendre l'environnement.
5. **Façade** : inchangée dans ses refus (entrées pnpm hors registre : code 8) ; sa sortie pnpm devient le magasin.

### Prédictions des tests et de l'essai

- Tests go : 19 paquets (nouveau `internal/sqlite`), tous ok.
- Essai : `closure fetch` sur pnpm-ni et pnpm-defu : code 0, 0 refus, clés 522 et 500 = verrou, fichiers du magasin égaux à ceux
  de PB-RP (mêmes noms, nombre de PB-F2 : 10 522 et 8 737 fichiers en comptant `index.db`, N au fichier près).

### Prédictions du rejeu complet (rejeu 35)

| Banc | Prédiction |
|---|---|
| `diff_fermetures.py` | 43 sur 43 ; pnpm-ni et pnpm-defu comparés **au verrou** (nouvelle règle, comme gomod et yarn face à Hermeto) : code 0, 0 refus, rien hors de `deps/pnpm/store`, clés de l'index = `integrity` du verrou (522, 500), sha512 de chaque fichier = son nom, `bom.json` égal à l'oracle hors ajouts (faible) ; les autres cas inchangés |
| `pieces_e_types.sh` pnpm (env) | sain : construit par env seul (+396), typescript installé ; témoin réécrit : un fichier du magasin altéré **à date remise** : refus de `closure env` (« sha256 differs from closure.json »), pnpm non lancé |
| `konflux_pnpm.sh` | prefetch code 0 ; construction par `prefetch.env` : +396 ; témoins réécrits : fichier du magasin altéré à **date neuve** : refus de pnpm ; à **date remise** : **installé** (prix accepté du chemin Konflux, nommé) |
| `konflux_mandataire.sh` pnpm | X1 : code 0, « égal » redéfini pour pnpm (fichiers et clés ; `index.db` hors comparaison d'octets) ; X2 : 522 archives et 1 `/pnpm` (404 en mode copie) ; X5 `altere` : refus (`ERR_PNPM_TARBALL_INTEGRITY`, typescript n'est pas optionnel) ; X5 `redirige` : **KO** (pnpm suit le 302 hors du préfixe, code 0 : recul accepté) ; X5 `sans-repli` : refus (404, registre fixé) ; `identifiant`, `url-identifiants`, `http` : inchangés ; `pnpm SPDX` : 522 paquets avec `sourceInfo` |
| `mandataires_temoins.sh` pnpm | MT-base et MT-juste : code 0, 522 « juste » (+1 `/pnpm` 404), « égal » redéfini ; MT-sans : 2 demandes « sans » (au lieu de 522) ; MT-faux : 2 « fausse » (au lieu de 8) ; MT-403 : code non nul, la raison nomme l'archive et 403 par la sortie de pnpm (le motif du banc, propre au client de closure, est à réécrire), 0 qui accusent les identifiants ; MT-fetch-0, MT-fetch-1 pnpm, MT-fetch-2 : égal redéfini ; MT-url pnpm, MT-fetch-3 : inchangés ; canaris : 0 |
| `file_racine.sh` pnpm | closure : ok admis (pnpm lit l'archive locale de la copie), absent, altéré et dossier refusés avant pnpm ; façade : code 8 (inchangé) |
| `local_racine.sh` pnpm | dedans admis (dans le paquet), hors refusé (inchangé) |
| `chemins_file.sh` pnpm | refus avant pnpm (inchangé) |
| `c2_backends.sh` | annotations `hermeto:backend:pnpm` inchangées |
| `c2_natif_identique.sh` (L8) | **écart prévu** pour la partie pnpm : `closure.json` diffère entre les deux binaires (forme nouvelle, et `index.db` d'un lancement à l'autre) |
| `pnpm_temoins.sh` (nouveau) | cale de mise refusée ; `patchedDependencies` et `configDependencies` refusés ; entrée git et `tarball` distant refusés ; dépendance locale hors du paquet refusée ; `.pnpmfile.cjs` et `preinstall` canaris non lancés ; `.npmrc` du projet (port mort) non lu ; paquet optionnel altéré (mandataire de banc) : refus par la porte de clés ; pnpm de banc qui altère un fichier du magasin après le vrai pnpm : refus sha512 ; `index.db` altéré après `closure fetch` : refus de `closure env` |
| reste | identique au rejeu 34 aux écarts connus près |

## Additif après relecture des prédictions (relevé `date -u` : 2026-12-10T18:34:07Z), avant tout code

### Conception complétée

- **Fichiers non listés** : `closure env` refuse tout fichier sous `deps/pnpm/store` absent de `closure.json` (un `index.db-wal`
  ou `-journal` ajouté après coup serait appliqué par SQLite à l'ouverture, `index.db` gardant son sha256). Le mode de journal
  de l'`index.db` de l'essai est relu dans son en-tête (octets 18 et 19).
- **Relances** : closure pose `pnpm_config_fetch_retries=1` (une relance, borne connue ; 0 mesuré, 1 : N sur la durée).
- **Marque de mandataire** (`bom.json` de la façade, `sourceInfo` SPDX) : elle venait des URL des fichiers ; le magasin n'en a
  plus. Les entrées pnpm téléchargées par pnpm sous mandataire reçoivent la marque explicitement. Les SBOM propres de closure ne
  changent pas : l'URL d'un composant vient de l'entrée (`internal/sbom/model.go`:185), pas du fichier ; `?file_name=` ne
  concerne que les entrées locales.
- **Copie** : `.npmrc` et `.pnpmfile.cjs` retirés **à toute profondeur** ; motifs de `packages` avec `..` ou absolus : refus.
- **Sonde** : `pnpm --version` dans un dossier vide, même environnement, `--pm-on-fail=ignore` ; vérifiée sous `unshare -rn`
  sur un projet épinglé (aucune tentative).
- **Lecteur SQLite** : les cellules intérieures d'un B-arbre `WITHOUT ROWID` sont aussi des lignes ; test sur une base à plusieurs
  niveaux, et clés de l'`index.db` réel comparées à celles du `sqlite3` de Python dans un banc.
- **« Égal » pour pnpm, défini maintenant** : arbres égaux sauf les octets d'`index.db` ; clés de l'index égales ;
  `closure.json` égal une fois retirés la taille et le sha256 d'`index.db`. Appliqué à X1, MT-juste face à MT-base, MT-fetch-0,
  MT-fetch-1 et MT-fetch-2.

### Témoins du client de closure gardés

X5 `altere`, `redirige` et `sans-repli`, MT-403 et MT-faux (8 demandes) portaient sur des verrous pnpm mais éprouvent le client
de closure, qui sert encore pip et bundler. Ils passent sur **bundler** (captures `rubygems-proxy` du vrai Nexus présentes) avec
les mêmes prédictions qu'au rejeu 34 (refus : empreinte, redirection hors de la liste, 404 sans repli ; MT-403 : raisons qui
nomment l'archive et 403). Le comportement de pnpm sur ces cas devient des lignes à part : X5-pnpm `altere` refusé
(`ERR_PNPM_TARBALL_INTEGRITY`), `redirige` **code 0** (recul accepté), `sans-repli` refusé (404) ; MT-403 pnpm refusé, raison
de pnpm (« Tarball server returned HTTP 403 »).

### `PATH` des bancs et raisons attendues

Le dossier du vrai pnpm (`~/.local/share/mise/installs/aqua-pnpm-pnpm/12.26.0`) entre dans le `PATH` (ou `CLOSURE_PNPM`) de
`rejeu_final.sh`, `kbc` (`mandataire_commun.sh`), `CHEMIN` (`mandataires_temoins.sh`), `temoin()` (`konflux_mandataire.sh`),
`konflux_pnpm.sh`, `diff_fermetures.py` (côté go), `file_racine.sh`, `local_racine.sh`, `chemins_file.sh`, `c2_backends.sh`,
`c2_natif_identique.sh`. Sans lui, un refus « pnpm: not found » ferait passer les témoins de refus pour une mauvaise raison
(leçon de X5 cargo). Raisons attendues :
- `file_racine.sh` pnpm (closure) : ok admis ; absent « local file missing: 'vendor/is-number-7.0.0.tgz' » ; altéré « digest
  mismatch » ; dossier « is a directory, the lockfile's digest cannot be checked » (inchangées, avant pnpm) ;
- `local_racine.sh` : dedans admis ; hors « path outside the sources » ;
- `chemins_file.sh` : admis « lecture passée » puis code 2 **en moins de 2 minutes** (pnpm sans réseau, une relance ; N) ; refusé
  « path outside the sources » (inchangé).

### Autres prédictions

- `prefetch.env` de `konflux_pnpm.sh` : les variables pnpm deviennent `pnpm_config_store_dir`, `pnpm_config_offline`,
  `PNPM_CONFIG_TRUST_LOCKFILE`, `pnpm_config_frozen_store`, `pnpm_config_manage_package_manager_versions` ; plus de registre
  `file:` pour un projet pnpm seul.
- `konflux_mandataire.sh` X1 pnpm : 522 marqués avec mandataire (marque explicite) ; `pnpm SPDX` : 522 avec `sourceInfo`.
- `pnpm_temoins.sh`, témoins ajoutés : parent à `pnpm-workspace.yaml` (PB-P3, code 0) ; `overrides` gardé et accordé au verrou
  (code 0) ; projet épinglé (`packageManager`) : aucune demande `/pnpm/-/` ; `index.db-wal` ajouté après `closure fetch` : refus
  de `closure env` (fichier non listé).

## Additif avant le code : SBOM et mode de journal (relevé `date -u` : 2026-12-10T19:09:16Z)

### Constats en relisant le code (avant toute ligne écrite)

- **SBOM de closure** : l'additif de 18:34 disait « les SBOM propres de closure ne changent pas » en ne regardant que l'URL ;
  c'est **faux**. Aujourd'hui chaque composant pnpm porte le SHA-256 de son `.tgz` (`e.SHA256`, `internal/sbom/model.go`:196-197)
  et ses licences, lues dans le `package.json` de l'archive (`licenses.Declared`, `internal/closure/fetch.go`:333 ; rejeu 34 :
  522 composants à licence sur 523 pour pnpm-ni, l'oracle n'en a aucun). Sans archive gardée (D-P3), le SHA-256 de l'archive
  n'existe plus nulle part (à vérifier en PB-H2) et les licences ne sont plus lues : **522 et 500 composants perdent le
  SHA-256 et leurs licences** ; le SHA-512 du verrou reste. Les retrouver demanderait de décoder la colonne `data` de
  l'index (msgpack à extension d'enregistrements, octets de tête `d4 72`, lus sur une copie du magasin de l'hôte, effacée) :
  un second décodeur d'un format interne de pnpm, hors de la conception (« clés seulement »). **Prix nouveau, absent de la
  liste reconfirmée pour D-P3 : question au propriétaire après la phase 5.**
- **Bancs touchés** : `diff_fermetures.py` compare `bom.json` octet pour octet hors licences et portée (l. 11-12, 288-298) :
  pnpm-ni et pnpm-defu donneront « ÉCART bom.json (hors ajouts) » par le SHA-256. La prédiction « `bom.json` égal à l'oracle
  hors ajouts (faible) » est **remplacée** : écart prévu, limité aux SHA-256 des composants pnpm (522 et 500), à montrer par le
  banc ; licences perdues comptées à part. `spdx_controle.py` contrôle la forme seulement : inchangé (524 et 502 paquets).
- **Mode de journal** : le magasin de l'hôte (pnpm d'une autre version, sans `package_index_alias`, daté de novembre ; **pas
  une référence**) a les octets 18 et 19 de l'en-tête à 2 (WAL). Les journaux des phases 2 à 4 ne montrent ni `-wal` ni `-shm`
  après un téléchargement (« répartition : v11/files … ; v11 1 »), mais PB-E n'a mesuré qu'un magasin **en lecture seule** :
  sur un magasin inscriptible, SQLite en WAL peut créer `-wal` et `-shm` à la lecture ; la règle « fichier non listé : refus »
  ferait alors échouer tout second `closure env` sur la même fermeture.

### Corrections de la conception (code)

- **Repérage** : les entrées pnpm sont marquées par le type du paquet dans `Read` (comme `Flat` pour npm), jamais par leur forme
  (une entrée npm de registre sans URL n'est pas forcément de pnpm).
- **Enregistrement** : les fichiers du magasin sont inscrits **sur place** dans `closure.json`, sans passer par `Write` (qui
  réécrit en 0644 : bit exécutable et lecture seule perdus).
- **Lecteur SQLite** : versions 1 et 2 de l'en-tête (octets 18-19) admises ; refus des fichiers voisins (`-wal`, `-journal`,
  `-shm`) gardé.

### Phase 5 (`banc/pnpm_binaire5.sh`, prédictions avant le script)

Python ne lit l'`index.db` que sur une copie, ouverte `immutable=1` (aucun `-shm` créé dans le magasin mesuré).

| Mesure | Prédiction |
|---|---|
| PB-H1 : commande retenue sur pnpm-ni (réseau), magasin neuf ; contenu exact de `v11/` (fichiers cachés compris), octets 18-19 de `index.db`, schéma | `v11/` = `files`, `index.db`, `projects` ; ni `-wal` ni `-shm` (comme les phases 2 à 4) ; octets 18-19 : N (2 et 2 sur l'hôte, faible) ; tables `package_index` et `package_index_alias` `WITHOUT ROWID` (N pour la seconde) |
| PB-H2 : contenu de la colonne `data`, par motifs sur les octets | dans chaque ligne, la seule chaîne SRI est l'`integrity` de la clé (`tarIntegrity` = verrou, faible) ; aucune suite de 64 chiffres hexadécimaux (pas de SHA-256 de l'archive, faible) ; lignes contenant `license` : N |
| PB-H3 : construction (variables du point 10, `unshare -rn`, sources d'origine) sur une copie **inscriptible** du magasin, `projects` retiré ; puis une seconde construction sur le même magasin | code 0 deux fois ; après chacune, `-wal`, `-shm`, `projects` : N ; `index.db` inchangé (faible) |
| PB-H4 : même construction sur une copie **en lecture seule** | code 0 ; rien de neuf dans `v11/` (comme PB-E a) |

Selon PB-H3 : si pnpm laisse un fichier dans un magasin inscriptible, `closure fetch` livrera le magasin en lecture seule
(dossiers et fichiers), ou la règle des fichiers non listés sera revue ; choix écrit avant le code.

## Phase 5 (2026-12-10T19:10:09Z à 19:10:29Z, `banc/pnpm_binaire5.sh` sur `08af2e2b`, journal `resultats/pnpm-binaire-7.txt`)

| Mesure | Prédiction | Mesuré |
|---|---|---|
| PB-H1 | `files`, `index.db`, `projects`, ni `-wal` ni `-shm` ; octets 18-19 N ; deux tables `WITHOUT ROWID` | **tenue** : `files`, `index.db`, `projects` seuls ; octets 18-19 = **2 et 2 (WAL)**, page 4096, UTF-8 ; `package_index (key TEXT PRIMARY KEY, data BLOB)` et `package_index_alias (key TEXT PRIMARY KEY, target TEXT)`, toutes deux `WITHOUT ROWID` (522 lignes chacune) |
| PB-H2 | seule chaîne SRI = `integrity` de la clé ; aucune suite hexadécimale de 64 ; `license` N | **fausse sur le premier point** : chaque ligne porte **une** chaîne SRI sha512, **jamais** l'`integrity` de la clé (0 sur 522) : `tarIntegrity` est une autre empreinte (N sur ce qu'elle couvre) ; **tenue** : aucune suite de 64 (pas de SHA-256 de l'archive) ; `license` dans 114 lignes, dont 103 comme clé de manifeste ; `package.json` nommé dans les 522 |
| PB-H3 | code 0 deux fois ; `-wal`, `-shm`, `projects` N ; `index.db` inchangé | code 0 deux fois (+396) ; **rien de neuf** dans `v11/` (ni `-wal`, ni `-shm`, ni `projects`) ; `index.db` inchangé ; 10 521 fichiers avant et après |
| PB-H4 | code 0, rien de neuf | **tenue** |

Écrit sous les dossiers de pnpm de l'hôte : 0.

### Ce que la phase 5 change

- **Mode de journal** : l'`index.db` livré est en WAL (en-tête 2 et 2), mais pnpm ne laisse aucun fichier voisin, ni au
  téléchargement ni aux constructions, magasin inscriptible ou non. La règle « fichier non listé : refus » de `closure env`
  tient sans livrer le magasin en lecture seule ; le lecteur admet les versions 1 et 2 et refuse un voisin `-wal`, `-shm` ou
  `-journal` (un `-wal` non vide changerait le contenu lu par SQLite).
- **SHA-256** : absent de l'index (aucune suite de 64) ; il n'existe plus nulle part une fois l'archive jetée.
- **Licences** : le manifeste de l'index ne porte une licence que pour 103 paquets sur 522. Les retrouver toutes demanderait de
  décoder la liste des fichiers de chaque ligne (msgpack à enregistrements) pour trouver l'empreinte de `package.json`, puis
  de lire ce fichier dans le magasin.

### Retouches et relevés avant la question (prédictions avant les relevés)

- PB-H2, retouche : le seul fait mesuré est que la chaîne SRI de chaque ligne n'est pas l'`integrity` de la clé ; qu'elle soit
  la valeur de `tarIntegrity` est N.
- PB-H1, retouche : « journal_mode lu : delete » est la lecture de Python sous `immutable=1`, pas la vue de pnpm ; l'en-tête
  (2 et 2) dit WAL.
- **PB-H5** (relevé sur `pnpm-b5/H1`, le `node_modules` que pnpm a écrit dans la copie, que closure jetterait) : pour chaque
  entrée du verrou, un `package.json` sous `node_modules/.pnpm/*/node_modules/<nom>/` dont `name` et `version` s'accordent ;
  prédiction : 522 sur 522 (faible : toutes les plateformes ont été demandées, N pour les paquets de plateforme installés) ;
  le sha512 de chacun est le nom d'un fichier du magasin (fort). Si 522 sur 522 : les licences se lisent dans la sortie de
  pnpm, liées au magasin, sans décodeur.
- **Hermeto** : `reel/pnpm-ni/hermeto/bom.json` (après avoir vérifié que c'est la sortie du vrai Hermeto) : composants pnpm avec
  SHA-256 : N ; avec licences : 0 (l'oracle n'en a pas, rejeu 34).

### Relevés PB-H5 et Hermeto (2026-12-10T19:14:01Z, `banc/pnpm_licences.py` ; journal `resultats/pnpm-binaire-7.txt`)

- **PB-H5 : tenue**. 522 entrées sur 522 ont dans `node_modules` un `package.json` dont `name` et `version` s'accordent, un seul
  contenu chacune, toutes avec un champ `license` ou `licenses` ; le sha512 de chacun est le nom d'un fichier du magasin (519
  directement ; 3, `sisteransi`, `esrecurse`, `uri-js`, sous le suffixe `-exec`, que le script ne cherchait pas : relevé après
  coup, même inode que le fichier du magasin, sha512 égal au nom sans suffixe).
- **Hermeto** : `reel/pnpm-ni/hermeto/bom.json` et `reel/pnpm-defu/hermeto/bom.json` sont la sortie du vrai Hermeto
  (`metadata.tools` : hermeto, annotations `hermeto:backend:pnpm`) : **aucune empreinte ni licence** sur leurs 523 et 501
  composants. Le rejeu 34 de closure : SHA-256 et licences sur 522 (ni) et 500 (defu).

### Conception complétée : licences

- Après pnpm, closure lit les licences dans le `package.json` que pnpm a installé dans la copie
  (`node_modules/.pnpm/*/node_modules/<nom>/package.json`, `name` et `version` égaux à l'entrée), **seulement si** son sha512 est
  le nom d'un fichier du magasin (suffixe `-exec` admis) ; sinon aucune licence pour l'entrée (jamais devinée). Le
  `node_modules` est jeté ensuite. Les licences des composants pnpm restent donc celles du rejeu 34 (prédiction : 522 et 500).
- Reste la question du SHA-256 de l'archive, qui n'existe plus nulle part sous D-P3 (PB-H2).

## Décision du propriétaire sur le SHA-256 (relevé `date -u` juste après la réponse : 2026-12-10T19:16:47Z)

- **« Accepter, nommé (Reco.) »** : les composants pnpm du SBOM de closure gardent le SHA-512 du verrou et leurs licences (lues
  dans `node_modules`, liées au magasin), sans SHA-256 d'archive ; écart nommé dans les verdicts. `diff_fermetures.py` : écart
  de `bom.json` prévu, limité aux SHA-256 des composants pnpm (522 et 500).
- **Suite** : le code, selon la conception et ses additifs.

## Code et essai (code `c101497e` ; essai 2026-12-10T19:26:10Z à 19:26:53Z, `banc/pnpm_essai.sh` sur `277a2461`, journal `resultats/pnpm-essai-1.txt`)

- **Tests go** : 19 paquets, tous ok (prédit : 19) ; nouveaux : `internal/sqlite` (clés de la base de test égales à celles du
  `sqlite3` de Python, arbre à trois niveaux au moins avec lignes dans les cellules intérieures, débordements lus, refus :
  versions d'en-tête, encodage, taille, boucle, page hors du fichier, voisins `-wal`, `-journal`, `-shm`), `closure` (réécriture
  du yaml, contrôle du magasin, cale de mise, copie), `environment` (variables du magasin, `index.db-wal` non listé refusé).
- **Essai : tenu sur tous les points prédits**.

| Point | Prédit | Mesuré |
|---|---|---|
| code, refus | 0, 0 | 0, 0 (ni et defu, 16 s chacun) |
| clés de l'index | 522 et 500 = verrou | 522 et 500, égales aux `integrity` du verrou (lues par Python sur une copie) et contrôlées par closure |
| fichiers | 10 522 et 8 737 avec `index.db` ; noms de PB-RP | 10 522 et 8 737 ; `closure.json` = disque, 0 sha256 faux, aucune adresse ; noms **et contenus** de pnpm-ni égaux au magasin de la phase 5 |
| en-tête | 2 et 2 (phase 5) | 2 et 2 |
| licences, SHA-256 | 522 et 500 ; SHA-256 perdus (accepté) | licences 522 et 500 ; SHA-256 0 ; SHA-512 522 et 500 |
| journal | clés retirées, version épinglée | ni : `shellEmulator`, `trustPolicy`, `trustPolicyIgnoreAfter`, `onlyBuiltDependencies`, `allowBuilds`, `update` retirées ; épinglés 11.20.0 (ni) et 10.33.4 (defu), bascule coupée |
| construction par `closure env` seul, `unshare -rn` | +396, typescript installé | code 0, +396, typescript@6.0.3 installé ; magasin inchangé (`files`, `index.db`) ; second `closure env` : code 0 |
| restes | — | ni `tmp-pnpm` ni `v11/projects` |

- **Suite** : bancs adaptés (`PATH`, témoins du client sur bundler, « égal » de pnpm, comparaison au verrou), `pnpm_temoins.sh`,
  puis rejeu 35.

## Contrôles avant le rejeu 35 (relevé `date -u` : 2026-12-10T19:42:45Z), prédictions avant les lancements

Relecture du conseiller après l'adaptation des bancs (`b7229f2e`) : bancs réécrits jamais exécutés seuls, « égal » de pnpm sans
témoin, écho possible d'identifiants par la sortie de pnpm (closure en recopie les 1 500 derniers caractères dans ses refus).
Binaire du rejeu 34 gardé (`~/.cache/supply-chain-argo-l3/remplacant-go/binaires/closure-rejeu34`) pour `c2_natif_identique.sh`,
que `rejeu_final.sh` n'appelle pas : joué à la main après le rejeu 35.

| Contrôle | Prédiction |
|---|---|
| CR-1 : `closure fetch` de pnpm-ni par le mandataire de banc (captures, `--exige-auth`), mot de passe **faux**, `unshare -rn` ; recherche dans le journal, `closure.json`, `bom.json`, `bom.spdx.json` de `authoriz`, `_auth`, `Basic`, des canaris entiers et des 4 premiers caractères de chaque base64 canari | refus (401 par la sortie de pnpm) ; 0 occurrence partout (PB-M : 0 canari entier) |
| CR-2 : deux `closure fetch` de pnpm-defu (réseau) | `index.db` différents octet pour octet ; `pnpm_egal.py arbres` sur les deux `deps/` et `closure` sur les deux `closure.json` : « égal » ; un octet ajouté à un fichier de `v11/files` : « DIFFÉRENT » |
| CR-3 : bancs réécrits joués seuls (binaire de `HEAD`) | `konflux_pnpm.sh`, `diff_fermetures.py pnpm-ni pnpm-defu`, `chemins_file.sh`, `c2_backends.sh`, `file_racine.sh`, `local_racine.sh` : comme la table du rejeu 35 ; `chemins_file.sh` pnpm admis : code non nul en moins de 300 s (N) |
| CR-4 : liens durs après la construction de `konflux_pnpm.sh` | `nlink` des fichiers du magasin : N (PB-H5 : 2 dans la copie de closure) ; s'il vaut 2, une construction qui écrit dans `node_modules` modifie la fermeture : limite à nommer |

### Résultats des contrôles (2026-12-10T19:43:35Z à 19:46:25Z, binaire `76987c14` de `e59180c9`, journal `resultats/pnpm-controles-1.txt`)

| Contrôle | Mesuré |
|---|---|
| CR-1 | **tenue** : refus (code 2, 2 réponses 401 au mot de passe faux) ; 0 occurrence d'`authoriz`, `_auth`, `Basic `, des canaris ou de leurs débuts base64 dans le journal, `closure.json` et les deux SBOM |
| CR-2 | **tenue** : `index.db` différents ; « égal » de pnpm sur les arbres (8 737 fichiers) et sur `closure.json` (différents octet pour octet) ; un octet ajouté à un fichier de `v11/files` : « DIFFÉRENT », le fichier nommé |
| CR-3 | `konflux_pnpm.sh` : prefetch code 0, cinq variables pnpm, construction +396 ; date neuve : refus de pnpm (code 1, absent) ; date remise : code 0, **altéré installé** (prix accepté) ; `diff_fermetures.py` : 2 sur 2 face au verrou (522 et 500 clés, 0 sha512 faux, `bom.json` égal à l'oracle hors ajouts et hors 522 et 500 SHA-256) ; `c2_backends.sh` : identique au rejeu 34 ; `file_racine.sh` et `local_racine.sh` pnpm : comme prédit ; `chemins_file.sh` pnpm admis : OK, mais **raison différente** : code 2 en moins d'une seconde, par D-P5 (le verrou `pnpm_e2e_v10` de Hermeto porte une archive distante, `semver` depuis github) et non par pnpm sans réseau |
| CR-4 | 9 598 fichiers du magasin à `nlink` 2 (ou plus) après la construction : pnpm lie en dur le magasin dans `node_modules` ; une construction qui écrit dans `node_modules` modifie la fermeture : **limite nommée** |

- Conséquence de D-P5 nommée : un scénario du corpus de Hermeto (`pnpm_e2e_v10`) est refusé par closure fetch.
- Commentaire périmé de `internal/hermeto/input.go`:171 corrigé (`cf717acb`). Retouche après le rejeu : le binaire du rejeu
  (`ba16a270`) diffère de celui des contrôles (`76987c14`), cause N ; le rejeu 35 couvre le binaire final.

## Autorité TLS : mesure de Hermeto avant la question (relevé `date -u` : 2026-12-10T20:56:19Z), prédiction avant le lancement

MT-fetch-0 a montré que pnpm prend `SSL_CERT_FILE` comme seules racines (code 0 au rejeu 34, 2 au rejeu 35, même commande).
**PB-T1** : Hermeto 0.64.0, `fetch-deps pnpm` sur pnpm-ni (`depot`), réseau ouvert, sans mandataire, `SSL_CERT_FILE` sur la seule
autorité d'un banc (`ac_banc.sh`). Prédiction : échec TLS (faible ; N). Un échec ferait de la limite une parité avec l'outil
remplacé ; un code 0, un écart.

**PB-T1 mesuré** (2026-12-10T20:56:20Z à 20:56:32Z) : **fausse**. Hermeto 0.64.0 rend le code 0 et écrit `bom.json` (522 fichiers
sous `deps/`) avec `SSL_CERT_FILE` sur la seule autorité du banc, contre le vrai registre : la limite de pnpm est un **écart avec
Hermeto** (cause de son code 0 : N). Dossier effacé.

## Décision du propriétaire sur l'autorité TLS (relevé `date -u` juste après la réponse : 2026-12-10T21:01:30Z)

- **« Accepter, nommé (Reco.) »** : closure garde le comportement du vrai pnpm (`SSL_CERT_FILE` = seules racines) ; limite et
  écart avec Hermeto nommés ; l'appelant donne un fichier complet (magasin du système et son autorité). Pas de rejeu 36.
- **Témoin ajouté** (`pnpm_temoins.sh`, joué seul sur le binaire du rejeu 35) : **PT16**, pnpm-defu, réseau ouvert, sans
  mandataire, `SSL_CERT_FILE` sur la seule autorité d'un banc : prédiction **refus**, « UnknownIssuer » dans la raison.
  MT-fetch-0 garde le fichier réuni (`60db6e6d`) ; son commentaire est ramené au constat.

## Validation du chapitre (relevé `date -u` juste après la réponse : 2026-12-10T21:08:12Z)

- **« Je valide »** : chapitre pnpm clos (verdicts : [verdicts-pnpm-binaire.md](verdicts-pnpm-binaire.md)).
