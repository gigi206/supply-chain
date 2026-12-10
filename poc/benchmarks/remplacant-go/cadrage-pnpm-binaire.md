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
