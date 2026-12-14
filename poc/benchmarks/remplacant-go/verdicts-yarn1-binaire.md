# yarn 1 par le vrai yarn : verdicts des mesures

Prédictions : [cadrage-yarn1-binaire.md](cadrage-yarn1-binaire.md), sections 4 et suivantes, commitées avant chaque lancement.

## Passage 1 (2026-12-11T17:13:39Z à 17:14:03Z, `banc/yarn1_binaire.sh` sur `db0b17c4`, closure `ced9cf466f1bbdc7`, journal `resultats/yarn1-binaire-1.txt`)

| Mesure | Prédiction | Mesure | Verdict |
|---|---|---|---|
| Y0 | `1.22.22`, rien hors du `HOME` neuf | code 0, `1.22.22`, 0 fichier hors du `HOME` dans le dossier du banc | conforme (`/tmp` non regardé : voir Y11) |
| Y1 | code 0, canari `yarn-path` absent | code 0, absent | conforme |
| T1 | canari écrit | écrit | conforme : le blocage est réel |
| Y2 | code 0, aucun `sh` | code 0 ; exécutions : corepack et node seulement | conforme |
| T2 | code non nul, `sh` lancé | code 1, « Command failed with exit code 1 », un `/bin/sh` | conforme |
| Y3 | `https://registry.yarnpkg.com`, aucun canari | identique | conforme |
| T3 | un canari `.yarnrc` du projet ; canaris `.yarnrc` et `.npmrc` | `canari-yarnrc-projet` ; `config list` montre `canari-yarnrc-projet` et `canari-npmrc-projet` | conforme pour le projet. Ceux du parent et du `HOME` n'y paraissent pas : la priorité du projet les masque, et ce banc ne dit pas s'ils sont lus |
| Y4 | les deux canaris d'environnement lus | `canari-npm-config` et `canari-yarn-registry` | conforme : l'environnement vidé est nécessaire |
| Y5 explicite | `1.22.22` | code 0, `1.22.22` malgré `packageManager: yarn@3.6.2` | conforme |
| Y5 cale | `1.22.22` du cache (N) | code 1 : « Network access disabled by the environment; can't reach npm repository » | **non tenue** : la cale cherche une version sur le registre. closure lancera donc `corepack yarn@1.22.22` |
| Y5 témoin | erreur de `packageManager`, code 1 | code 0, `1.22.22` | **non tenue, faute du banc** : `--version` sort avant le contrôle (l. 88892). À refaire avec `install` |
| Y6 | codes 0 et 0 ; 54 fichiers ; 52/52, 1/1, 1/1 ; rien en trop ; verrou inchangé | identique ; l'archive git `fecha.git-2aa169de…` est égale au clone, soit 27 fichiers | conforme. La preuve git (égalité au clone) tient sur ce cas |
| Y12 | noms `registry.yarnpkg.com`, `github.com`, `codeload.github.com` ; node et git seulement ; second lancement sans nom | ces trois noms et aucune adresse hors d'eux, 12 connexions sur le port 443 ; node, corepack et git (`git-remote-https` compris) ; second lancement : aucun nom, aucune connexion | conforme. La liste des noms porte aussi des restes binaires de l'analyseur (`yarn_hotes.py`), qui ne sont pas des hôtes |
| Y9 | miroir égal à Y6 (N) | code 1 : `ENOENT … y9.miroir/ansi-align-3.0.1.tgz`, miroir vide | **non tenue** : un seul lancement avec le miroir échoue. Les deux lancements de Hermeto sont nécessaires |
| Y7 | code non nul, « Integrity check failed for "@colors/colors" » | code 1, mais « Tarball is not in network and can not be located in cache » pour `boxen-5.1.2.tgz` | **non tenue, faute du banc** : les archives locales du scénario sont des liens relatifs vers `yarn_classic_e2e`, et `cp -r` les a copiées sans les suivre |
| Y8 | refus de la lecture | code 1, « yarn.lock does not match package.json: react@npm:react@18.3.1 » | conforme, sans réseau |
| Y10 | code non nul, 0 archive | code 1, `getaddrinfo ENOTFOUND registry.yarnpkg.com`, 0 archive | conforme |
| Y11 | aucun canari ; hypothèse : le parent devient racine d'espaces de travail | code 0, canari absent ; « No lockfile found » ; `node_modules` écrit **dans le parent**, avec `.yarn-integrity` et un lien vers la copie ; cache écrit dans `/tmp/.yarn-cache-0` | canari : conforme. **Hypothèse confirmée** : un `package.json` parent qui déclare `workspaces` détourne l'installation hors de la copie |
| T11 | canari écrit | écrit | conforme |

### Ce que le passage 1 établit

- **Blocages de yarn tenus, avec témoins** : `yarn-path` (projet et parent), scripts du cycle de vie et `.yarnrc` ou `.npmrc`
  du projet sous `--no-default-rc`. L'environnement de l'appelant est lu (Y4), donc closure doit le vider.
- **corepack** : la version doit être donnée explicitement (`corepack yarn@1.22.22`). La cale demande le réseau.
- **Deux lancements**, comme Hermeto (Y9). Le second lancement ne joint aucun hôte (Y12).
- **Contrôle après yarn** (Y6) :
  - les 52 sha512 et le sha1 de l'URL sont égaux au verrou ;
  - l'archive git est égale au clone fait par le vrai git ;
  - aucun fichier n'est en trop.
- **Parent à espaces de travail (Y11)** : yarn 1 cherche la racine des espaces de travail en remontant les dossiers. Un parent
  piégé lui fait écrire hors de la copie, sans canari exécuté. C'est un point à porter dans la conception (porte ou
  emplacement de la copie), à mesurer.
- **Cache par défaut hors du `HOME`** : sans `--cache-folder`, yarn 1 a écrit `/tmp/.yarn-cache-0`. Ce dossier était vide
  (0 fichier), créé par ce banc à 17:13:40Z, et il a été effacé. closure donnera toujours `--cache-folder`.

### Corrections du banc pour le passage 2, et prédictions (avant le lancement)

- `copie` suit les liens (`cp -rL`). Prédiction Y7 : code non nul, « Integrity check failed for "@colors/colors" ».
- Témoin Y5 hors corepack : `install` au lieu de `--version`. Prédiction : erreur de `packageManager` (l. 88896), code 1.
- Chaque `install` reçoit `--cache-folder` dans son propre dossier. Un contrôle final compte les `/tmp/.yarn*` plus récents
  que le début du banc. Prédiction : 0.
- Les autres mesures sont inchangées. Prédiction : mêmes verdicts qu'au passage 1, Y9 et la cale Y5 compris.

## Passage 2 (2026-12-11T17:15:30Z à 17:25:57Z, `banc/yarn1_binaire.sh` corrigé sur `29f35228`, journal `resultats/yarn1-binaire-2.txt`)

- **Durée** : environ 10 min au lieu de 24 s. L'analyseur d'hôtes `yarn_hotes.py`, repris du banc yarn 2+, a tourné à 100 % du
  processeur sur la trace du premier lancement de Y6 (62 767 octets). C'est un retour arrière catastrophique de son expression
  régulière sur ces octets. Il a été arrêté à la main à 17:25:37Z. Le banc a continué, mais la ligne Y12 du premier lancement
  manque au journal.
- **Correction** : `yarn_hotes.py` reste tel quel, car il sert au banc yarn 2+ et le changer obligerait à le rejouer. Ce défaut
  devient un reste nommé de ce banc. Un analyseur à part, `banc/hotes_strace.py` (`ef317662`), décode les échappements de strace
  puis lit les noms DNS en une passe. Il a relu la trace gardée.

| Mesure | Prédiction du passage 2 | Mesure | Verdict |
|---|---|---|---|
| Y0 à T4, Y5 explicite et cale, Y6, Y8, Y9, Y10, Y11, T11 | mêmes verdicts qu'au passage 1 | identiques (journal) | conforme |
| Y5 témoin | erreur de `packageManager`, code 1 | code 1, « This project's package.json defines "packageManager": "yarn@3.6.2". However the current global version of Yarn is 1.22.2… » | conforme : hors corepack, yarn 1 refuse ; sous corepack (Y5 explicite), non |
| Y7 | code non nul, « Integrity check failed for "@colors/colors" » | identique | conforme |
| `/tmp/.yarn*` | 0 | 1 : `/tmp/.yarn-cache-0`, vide, créé à 17:15:31.651Z | **non tenue**. Il est créé par Y3, `yarn config get` lancé sans `--cache-folder` (heure entre `y2.log` et `y3.log`). C'est une commande propre au banc : closure ne lance que `--version` (Y0, rien d'écrit) et `install` avec `--cache-folder`. Le dossier a été effacé |
| Y12 (relecture par `hotes_strace.py`, 17:26:31Z) | noms `registry.yarnpkg.com`, `github.com`, `codeload.github.com`, sans autre adresse ; second lancement sans nom | noms : ces trois seuls ; 12 connexions sur le port 443 ; 3 vers `140.82.121.3:443`, adresse que le résolveur ne rendait plus à la relecture ; second lancement : aucun nom, aucune connexion | conforme pour les noms. `140.82.121.3` est dans `140.82.112.0/20`, que GitHub publie pour `web`, `git` et `api` (`api.github.com/meta`, lu à la relecture). L'écart d'adresse vient de la rotation DNS de `github.com` (`getent` rend `140.82.121.4` à la relecture) |

### Ce que les deux passages établissent (avant la conception et les questions)

1. Les blocages de yarn 1 sous corepack tiennent, avec témoins :
   - `yarn-path` du projet et du parent ;
   - scripts du cycle de vie ;
   - `.yarnrc` et `.npmrc` du projet sous `--no-default-rc` ;
   - `packageManager` étranger ignoré.
2. L'environnement de l'appelant est lu par yarn (`YARN_REGISTRY`, `npm_config_registry`) : closure doit le vider.
3. `corepack yarn@1.22.22` explicite marche sans réseau ; la cale non.
4. Deux lancements sont nécessaires (Y9). Le second ne joint aucun hôte.
5. Contrôle après yarn sur `yarn_classic_e2e` :
   - 52 sha512 et 1 sha1 égaux au verrou ;
   - l'archive git est égale au clone du vrai git ;
   - aucun fichier en trop ;
   - verrou inchangé.
6. yarn lance git lui-même pour la dépendance git : `git`, puis `git-remote-https`. Ses crochets et la configuration système de
   git (`/etc/gitconfig`) sont N.
7. **Point dur, Y11** : un `package.json` parent qui déclare `workspaces` fait de ce parent la racine du projet. yarn écrit alors
   `node_modules` hors de la copie, sans lire le verrou de la copie, et rend le code 0. Les canaris ne sont pas exécutés.
8. Sans `--cache-folder`, yarn 1 écrit son cache sous `/tmp/.yarn-cache-<uid>` : closure doit toujours le donner.

## Additif après relecture du conseiller (relevé `date -u` : 2026-12-11T17:30:28Z), avant les mesures Y13 à Y15

### Corrections

- **Y9** : « un seul lancement échoue, les deux lancements sont nécessaires » dépasse la mesure. Le banc ne créait pas le
  dossier du miroir d'avance, alors que Hermeto le crée (`yarn_classic/main.py`:63-64). Il faut écrire : un seul lancement
  échoue **dans ce banc**, cause N.
- **Y3** : mesuré par `yarn config`, pas par `install`.
- **`--frozen-lockfile`** ne protège pas quand yarn ne trouve aucun verrou (Y11 : « No lockfile found », code 0).
- **Conception** : `COREPACK_ENV_FILE=0`, porte validée de yarn 2+, manquait au banc et à la section 2 du cadrage. Il s'y
  ajoute. Le `PATH` réduit à node et yarn suppose que yarn ne clone pas lui-même. Il dépend donc de la décision git.
- **yarn 2+ et un `package.json` parent** : N, reste nommé, non mesuré ici.

### Lectures (yarn 1.22.22, `$POC_OUTILS/corepack/v1/yarn/1.22.22/lib/cli.js`)

- **Dépendance git avec `prepare`** :
  - `fetchFromExternal` choisit selon la seule présence d'un script `prepare` dans le `package.json` du dépôt (l. 89813-89846) ;
  - avec `prepare`, `fetchFromInstallAndPack` (l. 89860-89890) clone le dépôt dans un dossier temporaire, crée une
    **configuration neuve** (`binLinks`, `cwd`, `disablePrepublish`, `production` seuls), y lance une **installation
    imbriquée** sur le verrou du dépôt, puis le compresse (`_packToTarball`) dans le miroir et le cache ;
  - sans `prepare` (cas de fecha : ses scripts sont `test-only`, `test`, `build` et `format`), c'est `fetchFromGitArchive`.
    Y6 n'a donc couvert que ce cas.
  - Dans la configuration neuve, `ignoreScripts` vient de `opts.ignoreScripts`, que l'appel ne passe pas, ou de l'option
    `ignore-scripts` de la configuration (l. 41067). Celle-ci est nourrie par les variables `yarn_*` de l'environnement
    (`mergeEnv('yarn_')`, l. 92608). Le drapeau `--ignore-scripts` de la commande ne descend donc pas : seul
    `YARN_IGNORE_SCRIPTS` le ferait (lecture, à mesurer).
  - `enableDefaultRc` vaut vrai par défaut dans la configuration neuve (l. 41120) : les `.yarnrc` et `.npmrc` du dépôt cloné
    seraient lus (N).
- **`findWorkspaceRoot`** (l. 41521-41545) : remonte de la copie vers la racine et s'arrête au **premier** dossier, la copie
  comprise, dont le manifeste déclare `workspaces` :
  - si le chemin relatif de la copie est vide ou correspond à un motif, ce dossier est la racine ;
  - sinon la recherche rend `null`, et la copie reste la racine.
  Une copie qui déclare ses propres `workspaces` est donc sa propre racine.
- **Consommateur de Hermeto** (`yarn_classic_e2e/in/Containerfile`) : `. /tmp/hermeto.env && yarn install`, sur les sources
  d'origine (verrou non réécrit) et sans réseau. Le miroir est trouvé par `YARN_YARN_OFFLINE_MIRROR`.

### Prédictions Y13 à Y15 (`banc/yarn1_suite.sh`, avant le lancement)

**Y14, dépendance git avec `prepare`, sous `unshare -rn`.** Un dépôt git local porte un `prepare` et un `prepack` canaris, et
une dépendance `left-pad@1.3.0` (registre). Un projet y pointe par `git+file://…#<commit>`, avec son `yarn.lock`.

| Cas | Blocages | Prédiction |
|---|---|---|
| Y14a | `--ignore-scripts` et `YARN_IGNORE_SCRIPTS` (ceux de closure) | installation imbriquée tentée : nom `registry.yarnpkg.com` demandé, échec réseau, code non nul ; aucun canari |
| Y14b | `--ignore-scripts` seul | installation imbriquée ; canari `prepare` **écrit** si elle va jusqu'au pack. Avec l'échec réseau d'abord : N |
| Y14c | `YARN_IGNORE_SCRIPTS` seul | comme Y14a |
| Y14d | sans dépendance de registre dans le dépôt, `--ignore-scripts` seul | installation imbriquée sans réseau, puis pack : canaris `prepare` et `prepack` **écrits**, code 0 |
| Y14e | même dépôt que Y14d, `--ignore-scripts` et `YARN_IGNORE_SCRIPTS` | aucun canari, code 0, archive dans le miroir (N) |

**Y13, construction depuis le miroir de Y6** (copie du passage 2). Sources d'origine, cache vide,
`YARN_YARN_OFFLINE_MIRROR`, `install --offline --frozen-lockfile --ignore-scripts`, sous `unshare -rn`, `execve` tracés.

| Cas | Prédiction |
|---|---|
| Y13 | code 0 ; aucune exécution de git : l'archive git est prise dans le miroir |
| Y13r | une archive du registre altérée (contenu changé, archive valide) : refus « Integrity check failed » |
| Y13u | l'archive d'URL (sha1 seul) altérée : refus (sha1 du fragment, N) |
| Y13g | l'archive git altérée : **acceptée** (aucune empreinte dans le verrou), code 0 (N). Si cela tient, le miroir perd pour git la preuve par commit que garde la forme actuelle de closure |

**Y15, racine d'espaces de travail, sous `unshare -rn`** (projet sans dépendance de `yarn_classic_corepack_ignored`) :

| Cas | Prédiction |
|---|---|
| Y15a | parent dont le motif `workspaces` ne correspond pas à la copie : code 0, `node_modules` dans la copie seulement, rien d'écrit dans le parent |
| Y15b | la copie déclare ses propres `workspaces` (`[]`), sous le parent piégé de Y11 : la copie est sa propre racine, rien d'écrit dans le parent |

## Passage 3 (2026-12-11T17:31:46Z à 17:32:28Z, `banc/yarn1_suite.sh` sur `3e3c82eb`, journal `resultats/yarn1-suite-1.txt`)

| Mesure | Prédiction | Mesure | Verdict |
|---|---|---|---|
| Y14a (`--ignore-scripts` et `YARN_IGNORE_SCRIPTS`) | installation imbriquée tentée, échec réseau, aucun canari | code 1, `getaddrinfo ENOTFOUND registry.yarnpkg.com`, aucun canari ; git lancé (`git`, `git-upload-pack` par `/bin/sh -c`) | conforme. L'installation imbriquée a lieu malgré les deux blocages. Sous `unshare -rn`, aucune demande DNS ne part, d'où « noms : (aucun) » ; l'erreur prouve la tentative |
| Y14b (`--ignore-scripts` seul) | N | comme Y14a : l'échec réseau vient avant tout script | N levé pour ce cas |
| Y14c (`YARN_IGNORE_SCRIPTS` seul) | comme Y14a | identique | conforme |
| Y14d (dépôt sans dépendance, `--ignore-scripts` seul) | canaris `prepare` et `prepack` écrits, code 0 | code 0, canari **`prepare` écrit** (un `/bin/sh -c node -e …` tracé), `prepack` non écrit, 1 archive dans le miroir | `prepare` conforme : **le drapeau ne descend pas dans l'installation imbriquée**. `prepack` non tenu (non lancé, cause N) |
| Y14e (même dépôt, `--ignore-scripts` et `YARN_IGNORE_SCRIPTS`) | aucun canari, code 0, archive dans le miroir (N) | code 0, aucun canari, 1 archive dans le miroir | conforme : seule la variable bloque `prepare` dans l'installation imbriquée |
| Y13 (construction depuis le miroir) | code 0, aucune exécution de git | code 0, 51 paquets dans `node_modules`, aucune exécution hors de node et corepack | conforme |
| Y13r (archive du registre altérée) | refus « Integrity check failed » | code 1, « Can't make a request in offline mode (…ansi-align-3.0.1.tgz) », `node_modules` vide | refus conforme, autre message : yarn écarte l'archive du miroir et cherche le réseau |
| Y13u (archive d'URL altérée, sha1 seul) | refus (N) | code 1, même message pour l'URL camelcase | refus conforme : le sha1 du fragment est contrôlé |
| Y13g (archive git altérée) | acceptée (N) | code 1 : yarn plante (`TypeError … reading 'lang'`, `cli.js`:89801) en lisant l'en-tête | **faute du banc** : l'archive git du miroir est un tar **non compressé**, et le banc l'a recompressée en gzip. À refaire en gardant le format |
| Y15a (motif du parent ne correspond pas) | code 0, rien dans le parent | code 0, parent : `p` et `package.json` seulement | conforme |
| Y15b (la copie déclare `workspaces: []`, sous le parent piégé) | la copie est sa racine, rien dans le parent | code 0, parent inchangé | conforme |
| `/tmp/.yarn*` | (non prédit) | 1 : `/tmp/.yarn-cache-0`, vide, créé à 17:31:47.08Z, au début de Y14a | **constat** : l'installation imbriquée ne reçoit pas `--cache-folder`. Le dossier a été effacé |

### Lectures en plus (relevé `date -u` : 2026-12-11T17:33:03Z)

- `fetchFromLocal` des dépendances git (`cli.js`:89766-89802) : le contrôle d'empreinte est **désactivé** (`if (true)`,
  l. 89791-89797), avec le commentaire « This condition is disabled because "expectHash" actually is the commit hash ». yarn 1
  ne prouve donc rien sur l'archive git du miroir, ni à la construction ni au téléchargement. La seule preuve est celle que
  closure ajoute (comparaison au clone, Y6).
- `cache-folder` se lit dans les options (`cli.js`:40993), que les variables `yarn_*` nourrissent. `YARN_CACHE_FOLDER` devrait
  donc atteindre aussi l'installation imbriquée (à mesurer, Y14f).

### Passage 3b : corrections et prédictions (avant le lancement)

- `alterer` garde le format d'origine : il ne recompresse en gzip que si l'archive l'était.
  - **Y13g** : l'archive git altérée est **acceptée**, code 0, avec le `package.json` altéré dans `node_modules/fecha`.
  - **Y13r et Y13u** : inchangés, refus.
- **Y14f** : Y14a avec `YARN_CACHE_FOLDER` (dossier du cas). Prédiction : mêmes issues que Y14a, et 0 `/tmp/.yarn*`.
- Les autres cas sont rejoués à l'identique, avec les mêmes prédictions qu'au passage 3. Exception : le compte `/tmp/.yarn*`
  vaut 1, dû à Y14a à Y14e, qui n'ont pas `YARN_CACHE_FOLDER`.

## Passage 3b (2026-12-11T17:33:47Z à 17:34:42Z, `banc/yarn1_suite.sh` sur `9beefc61`, journal `resultats/yarn1-suite-2.txt`)

| Mesure | Prédiction | Mesure | Verdict |
|---|---|---|---|
| Y14f (Y14a avec `YARN_CACHE_FOLDER`, lancé en premier) | mêmes issues que Y14a, 0 `/tmp/.yarn*` | code 1, `ENOTFOUND registry.yarnpkg.com`, aucun canari ; 0 `/tmp/.yarn*` | conforme : la variable atteint l'installation imbriquée |
| Y14a à Y14e | comme au passage 3 | identiques | conforme |
| Y13, Y13r, Y13u | comme au passage 3 | identiques (archives du registre et d'URL : gzip gardé) | conforme |
| Y13g (archive git altérée, tar non compressé gardé) | acceptée, code 0, `package.json` altéré dans `node_modules/fecha` | code 0, 51 paquets, `x-altered` présent dans `node_modules/fecha/package.json` | **conforme : à la construction, yarn 1 prend une archive git changée sans rien dire** |
| Y15a, Y15b | comme au passage 3 | identiques | conforme |
| `/tmp/.yarn*` à la fin | 1 (Y14a à Y14e) | 1 : `/tmp/.yarn-cache-0`, vide, créé à 17:34:00.78Z, pendant Y14a | conforme. Le dossier a été effacé |

Le journal affiche « 0 » puis « - » sur la ligne Y13 : `grep -c` rend 0 avec le code 1, et `|| echo -` s'ajoute. C'est un
défaut d'affichage du banc. La valeur est 0.

### Ce que Y13 à Y15 établissent

1. **Dépendance git avec `prepare`** : yarn 1 lance une installation imbriquée, que ni `--ignore-scripts` ni le verrou du
   projet ne gouvernent :
   - elle tire les dépendances du dépôt depuis le registre, hors du verrou (Y14a) ;
   - elle lance `prepare` si seul le drapeau est donné (Y14d) ;
   - elle écrit son cache hors de `--cache-folder` (passage 3) ;
   - `YARN_IGNORE_SCRIPTS` et `YARN_CACHE_FOLDER` la tiennent (Y14e, Y14f), mais ses dépendances restent hors du verrou ;
   - ses `.yarnrc` et `.npmrc` sont N.
2. **Construction depuis le miroir** (forme de Hermeto) : elle marche sans réseau et sans git (Y13). Les archives altérées du
   registre et d'URL sont refusées (Y13r, Y13u). L'archive git altérée est **acceptée** (Y13g), car yarn 1 désactive ce
   contrôle (`cli.js`:89791). Dans cette forme, la preuve git ne tient que si closure la refait à chaque construction, ou
   jamais.
3. **Racine d'espaces de travail** : seul un ancêtre dont le motif `workspaces` correspond à la copie la détourne (Y11). Un
   motif qui ne correspond pas (Y15a), ou une copie qui déclare ses propres `workspaces` (Y15b), laisse la copie racine.

## Lectures et prédictions Y16, Y9b et Y17 (relevé `date -u` : 2026-12-11T17:39:23Z), avant `banc/yarn1_formes.sh`

### Lectures (yarn 1.22.22)

- `GitFetcher._fetch` (`cli.js`:90000-90005) essaie d'abord `fetchFromLocal`. Celui-ci lit la première archive présente parmi
  (`getLocalPaths`, l. 89758-89764) :
  - le miroir, sous `<basename du chemin de l'URL>-<commit>` (`getTarballMirrorPath`, l. 89731-89752) ;
  - le miroir, sous le même nom sans commit ;
  - le cache.
  Il ne clone (`fetchFromExternal`) qu'en cas d'échec.
- `findManifest` (l. 41488-41512) lit `package.json`, puis `yarn.json` (registres `npm` puis `yarn`, l. 25940-25946 ;
  `filename`, l. 32105 et 92943).
- `extractWorkspaces` (l. 41846-41860) ne retient qu'un tableau, ou un objet avec `packages` ou `nohoist` en tableau. Sinon la
  recherche de racine **continue vers le parent**.
- **Témoin git de yarn 1 à la construction dans la forme actuelle** : `pieces_e` n'altère qu'une archive du registre
  (`ansi-align`). La phrase « la forme actuelle garde la preuve git » venait de la relecture et n'est **pas mesurée** : N.

### Prédictions

| Mesure | Prédiction |
|---|---|
| Y16 (miroir pré-rempli par `git archive`, dépôt à `prepare` et dépendance de registre, `unshare -rn`) | code 0 ; aucune exécution de git ; aucun canari ; pas de `ENOTFOUND` ; `node_modules/dep-git` porte `index.js` et `package.json` |
| Y16t (même projet, miroir vide) | comme Y14a : git lancé, `ENOTFOUND registry.yarnpkg.com`, code 1 |
| Y9b (`yarn_classic_e2e`, un seul lancement, dossier du miroir créé d'avance, vrai réseau) | code 0 ; 54 fichiers ; miroir égal à celui de Y6 (N) |
| Y17 `fetch-deps` (façade actuelle, complément de l'URL dans `closure-supplement.json`) | code 0 ; `deps/npm` (forme actuelle), pas de `deps/yarn-classic` |
| Y17 `generate-env` | code 0 ; pas de `YARN_YARN_OFFLINE_MIRROR` |
| Y17 `inject-files` | code 0 ; `yarn.lock` réécrit |
| Y17 construction (`yarn install` sans réseau, comme le Containerfile) | code 0 ; 51 paquets dans `node_modules` ; git lancé pour la dépendance git servie (N) |

## Mesures Y16, Y9b et Y17 (2026-12-11T17:40:14Z à 17:40:31Z, `banc/yarn1_formes.sh` sur `3bd556c4`, journal `resultats/yarn1-formes-1.txt`)

| Mesure | Prédiction | Mesure | Verdict |
|---|---|---|---|
| Y16 | code 0, aucun git, aucun canari, pas de `ENOTFOUND`, `index.js` et `package.json` installés | identique | conforme : une archive placée par closure au nom `<dépôt>-<commit>` est prise telle quelle, sans clone ni installation imbriquée |
| Y16t | comme Y14a | code 1, git lancé, `ENOTFOUND registry.yarnpkg.com` | conforme |
| Y9b | code 0, 54 fichiers, égal à Y6 (N) | code 0, 54 fichiers, égal au miroir de Y6 | conforme : **un seul lancement suffit** quand le dossier du miroir existe. Le N de Y9 est levé : l'échec venait du dossier absent |
| Y17 `fetch-deps` | code 0, `deps/npm`, pas de `deps/yarn-classic` | code 0 ; `deps/` : `git`, `npm`, `npm-url` ; 54 fichiers | conforme |
| Y17 `generate-env` | code 0, pas de `YARN_YARN_OFFLINE_MIRROR` | code 0 ; `GIT_CONFIG_GLOBAL`, `GIT_CONFIG_NOSYSTEM`, `npm_config_*`, `PNPM_CONFIG_TRUST_LOCKFILE`, `pnpm_config_registry` | conforme |
| Y17 `inject-files` | code 0, `yarn.lock` réécrit | identique | conforme |
| Y17 construction | code 0, 51 paquets, git lancé (N) | code 0, 51 paquets ; git lancé (13 `git`, 2 `git-upload-pack`), sans réseau | conforme. À la construction, yarn clone le dépôt servi par closure. Pour un dépôt à `prepare`, il y lancerait l'installation imbriquée (Y14) : N, non mesuré à la construction |

Aucun `/tmp/.yarn*` n'a été créé (`YARN_CACHE_FOLDER` partout).

### Ce qui départage les décisions

- **Dépendances git** : closure peut garder le clone (vrai git, crochets coupés, commit prouvé), puis placer `git archive` du
  commit dans le miroir sous le nom que lit yarn. yarn ne lance alors ni git, ni installation imbriquée, ni script (Y16).
  - Prix : pour un dépôt à `prepare`, l'archive n'est pas celle que yarn fabriquerait par `yarn pack` après `prepare` (N). Le
    paquet installé est le dépôt brut au commit.
  - Si yarn clone lui-même (comme Hermeto, qui laisse yarn cloner sous `YARN_IGNORE_SCRIPTS`, lecture non mesurée), un dépôt
    à `prepare` déclenche une installation imbriquée hors du verrou (Y14a).
- **Forme de sortie (D3)** : la forme actuelle construit comme le Containerfile de Hermeto (Y17), et elle garde l'oracle, la
  pièce E et leurs témoins.
  - Le miroir de Hermeto construit aussi (Y13), mais il accepte une archive git changée (Y13g).
  - L'égalité au fichier avec `deps/yarn-classic` de Hermeto n'est pas mesurée. Lancer Hermeto sur yarn 1 ferait télécharger
    yarn par sa cale corepack (`run_yarn_cmd` ne transmet pas `COREPACK_HOME`), ce qui serait une installation à demander.
  - Point commun aux deux formes : à la construction, une dépendance git à `prepare` servie par la forme actuelle serait clonée
    par yarn, avec son installation imbriquée (N).
- **Porte Y11** : un ancêtre de la copie dont `package.json` ou `yarn.json` porte une clé `workspaces` peut détourner yarn
  (Y11). Un motif qui ne correspond pas ne le fait pas (Y15a). Une copie qui déclare ses `workspaces` sous forme de tableau,
  ou d'objet avec `packages`, s'en protège (Y15b). Sous forme d'objet sans `packages` ni `nohoist`, la recherche remonte.

## Prédictions Y18, répétition générale (relevé `date -u` : 2026-12-11T18:16:44Z), avant `banc/yarn1_repetition.sh`

Y18 reproduit la conception et son additif ([cadrage-yarn1-binaire.md](cadrage-yarn1-binaire.md)) à la main, sans closure, sur
`yarn_classic_e2e` :
- copie à la place relative des sources ;
- miroir créé d'avance, avec l'archive git de fecha posée par `git archive` ;
- un seul lancement de `node corepack.js yarn@1.22.22` ;
- environnement entier, `PATH` réduit au dossier de node.

| Mesure | Prédiction |
|---|---|
| Y18 sonde | code 0, `1.22.22` |
| Y18 | code 0 ; 54 fichiers dans le miroir ; archive git inchangée à l'octet ; `yarn.lock` inchangé ; une seule exécution, node |
| Y18t (archive git sous un mauvais nom) | sonde comme Y18 ; `install` en échec, car yarn veut cloner et git manque au `PATH` ; tentative d'exécution de git en échec, sans réseau vers git |
| `/tmp/.yarn*` | 0 |

## Y18 (2026-12-11T18:17:36Z à 18:17:40Z, `banc/yarn1_repetition.sh` sur `13641a36`, journal `resultats/yarn1-repetition-1.txt`)

| Mesure | Prédiction | Mesure | Verdict |
|---|---|---|---|
| Y18 sonde | code 0, `1.22.22` | identique | conforme |
| Y18 | code 0, 54 fichiers, archive git et verrou inchangés, node seul | identique ; une seule exécution, node | conforme : la conception tient de bout en bout |
| Y18t | échec, git manque | code 1, « Couldn't find the binary git » ; une tentative d'exécution de git en échec ; 54 fichiers (53 téléchargés plus l'archive mal nommée) | conforme : échec fermé, et le contrôle du miroir refuserait aussi l'entrée git absente sous son nom |
| `/tmp/.yarn*` | 0 | 0 | conforme |

## Contrôles avant le rejeu 39 (relevé `date -u` : 2026-12-11T18:30:31Z)

### Écart de procédure, nommé

Les commits `db0b17c4`, `3e3c82eb`, `3bd556c4`, `13641a36` et `07945095` portent ensemble les prédictions et le banc qu'elles
visent. Les prédictions précèdent bien chaque lancement, mais la règle les veut commitées **avant** le changement du banc. Pour
la suite, les prédictions viennent d'abord, puis le banc.

### Entrée à sha1 seul sans complément (`yarn_classic_e2e`, binaire `1255aa66`)

- `closure fetch` sans `--supplement` : code 2 ; yarn **a tourné** (« 53 archives for yarn »), puis le contrôle du miroir a
  refusé l'archive camelcase (sha1 seul), et avec elle tout le paquet (54 refus, 1 fichier écrit, l'archive git).
- Avant ce chapitre, seule cette entrée était refusée par le client de closure, et les 53 autres étaient écrites.
- La conception veut « tout refus avant tout lancement de yarn ». Test `6dd3549d`, puis correction dans `one()` : une entrée
  pour yarn sans empreinte forte après le complément est refusée dans `launch` (« no strong digest verified (['sha1']) »).
  Binaire `5e1c29c6cc7a0c3a`, `go test` vert. Essai : code 2 ; yarn **n'a pas tourné** ; toutes les entrées du paquet sont
  refusées (« another entry of the yarn.lock is refused, yarn did not run »).
- **Prix nouveau, à valider** : un `yarn install` ne se fait pas à moitié. Une entrée refusée fait donc refuser tout le paquet
  yarn 1, alors qu'avant seule l'entrée l'était. C'est la même règle que pour npm, pnpm et yarn 2+.

### Prédiction : `diff_fermetures` sur les trois scénarios yarn 1 du corpus, sans complément (binaire `5e1c29c6`)

- `yarn_classic_e2e` : **différent** de l'oracle. L'oracle écrit 53 fichiers et refuse camelcase. closure refuse tout le
  paquet, avec le seul fichier git écrit par `launch`.
- `yarn_classic_corepack_ignored` et `yarn_classic_lifecycle_scripts` (verrous vides) : égaux.

### Mesure (2026-12-11T18:30:46Z à 18:30:48Z, `diff_fermetures.py` sur les trois scénarios, binaire `5e1c29c6`, journal `resultats/yarn1-diff-1.txt`)

- `yarn_classic_e2e` : **différent**, comme prédit. L'oracle a 53 fichiers et 1 refus. closure a 1 fichier et 54 refus. Le
  fichier écrit est l'archive git, posée par `launch` avant le refus du paquet : c'est un **fichier orphelin**, reste nommé
  (il en va de même pour npm, dont `launch` clone aussi avant npm).
- `yarn_classic_corepack_ignored` et `yarn_classic_lifecycle_scripts` : égaux, comme prédit.

### Prédiction : même contrôle avec le complément de l'URL camelcase des deux côtés (relevé `date -u` : 2026-12-11T18:31:04Z), avant le changement du banc

- Le complément tient dans un fichier commité, `banc/yarn1-complement.json`. Il porte le sha256 relevé à 18:31:04Z,
  `ff5930046a725dc9854c8a2e0d164bdc888cd7bda5e90d14626ed425e590097d`. Le sha1 de la même archive est égal à celui du verrou
  (`2843ebd7…`).
- `diff_fermetures.py` le donne au cas `yarn_classic_e2e`, à l'oracle comme à closure.
- Prédiction : `yarn_classic_e2e` **égal** à l'oracle (`deps/` égaux, 54 fichiers de chaque côté, `closure.json` égal à
  `fermeture.json` traduit, `bom.json` égal hors ajouts) ; les deux autres restent égaux ; bilan 3 sur 3.

### Mesure avec le complément (18:31:24Z à 18:31:28Z, binaire `5e1c29c6`, journal `resultats/yarn1-diff-2.txt`)

- `yarn_classic_e2e` : `deps/` égaux (54 fichiers), `closure.json` égal octet pour octet, mais **`bom.json` différent**. Le
  composant de l'URL camelcase s'appelle `mkdirp@8.0.0` (nom d'alias du verrou) chez closure, et `camelcase@8.0.0` (nom lu dans
  l'archive) chez l'oracle. Prédiction **non tenue**.
- Cause : un **défaut du code**. `npmPlace` relit le nom dans l'archive, mais `yarn1Downloads` ne gardait que le sha256, et
  `Fetch` reprenait l'entrée lancée.
- Correction : test de `Fetch` d'abord (`d571b8dd`, qui échoue sur ce nom), puis `yarn1Run.done` garde l'entrée placée, comme
  pnpm. Binaire `471f783583d4a145`, `go test` vert.

### Mesure après correction (18:32:40Z à 18:32:42Z, binaire `471f7835`, journal `resultats/yarn1-diff-3.txt`)

- **Bilan 3 sur 3 égaux.** `yarn_classic_e2e` : 54 fichiers, `closure.json` égal, `bom.json` égal hors ajouts (dépendances,
  portée, licences).

### `yarn1_closure.sh` seul (2026-12-11T18:33:12Z à 18:33:25Z, binaire `471f7835`, journal `resultats/yarn1-closure-1.txt`)

| Cas | Prédiction (`07945095`) | Mesure | Verdict |
|---|---|---|---|
| YC1 | code 0, 54 fichiers, 0 refus, 1 `git`, 52 `npm`, 1 `npm-url`, ligne « by corepack » | identique (69 arêtes : nom de l'archive camelcase, correction `7615dbf1`) | conforme |
| YC2 | façade code 0, mêmes `deps` ; `generate-env`, `inject-files` code 0 ; construction code 0, 51 paquets | identique | conforme |
| YC3 | refus de l'ancêtre | code 2, « …/piege/package.json declares workspaces … Refuser l'ancêtre … » | conforme |
| YC4 | refus de la sonde | code 2, « corepack gave version "Network access disabled …", 1.22.22 expected » | conforme |
| YC5 | refus « ansi-align-3.0.1.tgz … sha512 digest mismatch » | code 2, refus « ansi-align-3.0.1.tgz (…): **sha1** digest mismatch » | refus conforme, libellé non tenu : `digest.Verify` contrôle le sha1 du verrou avant le sha512 |
| YC6 | « unexpected file 'intrus-1.0.0.tgz' » | identique | conforme |
| YC7 | « fecha.git-… differs from closure's archive of the commit » | identique | conforme |
| YC8 | « yarn changed the yarn.lock of its copy » | identique | conforme |
| fin | 0 `/tmp/.yarn*`, 0 `.tmp-yarn1` | identique | conforme |

Dans les cas refusés, la sortie garde l'archive git de `launch` (1 fichier) : c'est le fichier orphelin déjà nommé.

### Prédictions : `pieces_e.sh` et `local_dev.py` seuls (relevé `date -u` : 2026-12-11T18:33:45Z), binaire `471f7835`

- `pieces_e.sh` (partie yarn 1, avec `COREPACK_HOME` des outils) : « yarn_classic_e2e installé (51 paquets) » et « yarn 1
  témoin : refus : Integrity check failed », comme au rejeu 38. Les autres lignes (pip, Bundler, cargo) sont inchangées.
- `local_dev.py` : les lignes yarn1 (`p`, `lib`, `r`) sont inchangées (l. 589-591 du rejeu 38). Ce banc lit les entrées par
  `closure read`.

### `pieces_e.sh` et `local_dev.py` seuls (2026-12-11T18:34:06Z à 18:35:04Z, binaire `471f7835`, journal `resultats/yarn1-pieces-e-1.txt`)

- `pieces_e.sh`, partie yarn 1 : « yarn 1 : yarn_classic_e2e installé (51 paquets) » et « yarn 1 témoin : refus : Integrity
  check failed ». **Conforme.**
  - Ligne en plus : « yarn 1: ., yarn 1.22.22 by corepack, 53 archives for yarn », que closure écrit dans son journal.
  - Les parties pip, Bundler et cargo **échouent seules** : elles lisent le dossier `f/` des fermetures, que le rejeu produit
    plus tôt. Elles ne se mesurent que dans le rejeu complet.
- `local_dev.py` : les trois lignes yarn1 sont identiques au rejeu 38. **Conforme.**

### Prédiction ajoutée au rejeu 39 (avant son lancement)

- La section `pieces-e` porte en plus la ligne « yarn 1: ., yarn 1.22.22 by corepack, 53 archives for yarn ».
- `yarn1-closure` : comme le banc seul, YC5 compris (« sha1 digest mismatch »).
- Binaire : celui que le rejeu construit de HEAD.

## Rejeu 39 (`banc/rejeu_final.sh` sur `1f3ef374`, 2026-12-11T18:35:30Z → 19:47:09Z, code 0)

Journal : [resultats/rejeu-final-39.log](resultats/rejeu-final-39.log) (`$HOME` remplacé par `~`). Binaire
`471f783583d4a145…`, celui des contrôles seuls. Le commit `7d8cf0cf` (paragraphe du README) est venu après le lancement : il ne
touche ni l'outil ni les bancs.

### Verdicts des prédictions (`07945095`, complétées par `1f3ef374`)

| Ligne | Prédiction | Mesuré | Verdict |
|---|---|---|---|
| Tests | `go test ./...` vert | « paquets ok 19 » | **tenue** |
| Fermetures | trois scénarios yarn 1 égaux à l'oracle ; bilan inchangé | `yarn_classic_e2e` 54 fichiers des deux côtés (69 arêtes, 0 refus) ; les deux autres à 0 fichier ; bilan 43 sur 43, 0 écart ; totaux 251 et 13980 cas à 0 écart | **tenue** |
| Pièce E, yarn 1 | « 51 paquets » et « Integrity check failed » ; ligne « by corepack » en plus | les trois lignes, comme le banc seul | **tenue** |
| chemins_file, file_racine, local_racine | 4, 8 et 2 OK | 4, 8 et 2 OK | **tenue** |
| Libellé de gem, X5 `redirige` et `sans-repli` | « for the invocation of action_text-trix-2.1.19.gem, … and N more » | identique (refus d'actionpack) | **tenue** |
| Libellé de gem, MT-faux bundler | « for action_text-trix-2.1.19.gem » (première invocation à une gem) | identique (1 refus de ce libellé, les 82 autres « not run with the proxy credentials, after the failure of … ») | **tenue** |
| Libellé de gem, MT-sans bundler | « for action_text-trix-2.1.19.gem » (première invocation à une gem) | « for the invocation of action_text-trix-2.1.19.gem, actioncable-8.1.3.gem, … and 78 more », sur les 83 refus | **non tenue**, erreur de la prédiction : MT-sans ne donne **pas** d'identifiants, et la première invocation à une gem seule ne vaut que sous identifiants (`gem.go`:21 et 171-188, `gemGroups(items, creds)`). Les 83 gems partent en une invocation, comme au rejeu 38 |
| yarn1_closure | YC1 à YC8 comme le banc seul, YC5 en sha1 ; 0 `/tmp/.yarn*`, 0 `.tmp-yarn1` | identique au banc seul, ligne pour ligne (19:15:45Z → 19:15:59Z) | **tenue** |
| Durée | entre 60 et 85 min | 71 min 39 s (rejeu 38 : 71 min 57 s) | **tenue** |
| Code de fin | comme au rejeu 38 | 0 | **tenue** |

### Ligne changée sans prédiction : MT-403 bundler

- Rejeu 38 : « refus qui nomment actionpack : 1 ». Rejeu 39 : **79**.
- Cause, lue au journal du témoin : chaque refus de l'invocation porte maintenant le libellé « for the invocation of
  actioncable-8.1.3.gem, actionmailbox-8.1.3.gem, actionmailer-8.1.3.gem, actionpack-8.1.3.gem, actiontext-8.1.3.gem and 77
  more ». La mesure du banc compte les lignes du journal qui citent `actionpack-8.1.3.gem` (`grep -c`, `mandataires_temoins.sh`
  l. 141) : elle compte donc toutes les gems de l'invocation, et **ne distingue plus** la gem du 403.
- Le fond est inchangé : 11 réponses 200 et 1 403, 0 demande après le 403, 4 gems écrites, code 5.
- La prédiction aurait dû le voir : le libellé change pour toute invocation de plus d'une gem qui échoue. **Reste nommé** :
  mesure du banc à revoir, puis rejeu de ce banc seul (voir « Témoin MT-403 bundler » plus bas). La mesure du rejeu 38 ne
  distinguait pas mieux le 403 : chaque refus cite sa propre gem, donc la ligne d'actionpack comptait 1 quelle que soit la gem
  du 403.

### Écarts face au rejeu 38, hors yarn 1 et libellé de gem

Chaque ligne différente du journal (dates, durées, heures et dossiers temporaires retirés) a été relue :

- **ordre d'arrivée, déjà nommé** : PW4b nomme une autre roue ; MT-403 du client (porteur pip de 15 sdists) : 22 réponses
  200, 6 demandes « juste » après le 403, 7 refus « after … 403 », 7 sdists écrits, contre 25, 7, 4 et 10 au banc seul `38b`
  (7 + 7 = 14, les 14 autres sdists, comme 4 + 10) ;
- **comptes du vrai pnpm sous mandataire** : MT-faux pnpm 3 réponses 401 (2 ou 3 déjà vus) ; MT-403 pnpm 368 réponses 200
  et 2 demandes après le 403 (482/1, 80/0, 308/0, 105/4 et 222/3 avant) ; `pnpm-altere` 510 réponses 200 (501 à 517) ;
  texte tronqué des refus de pnpm et de yarn ;
- **aléas connus de l'oracle** : « 2 sorties distinctes sur 4 passages » sur le seul cas `meme-contenu`, contre `doublon-url`
  et `meme-contenu` au rejeu 38 (déjà vu aux rejeux 30 à 38) ;
- **valeurs propres à chaque rejeu** : commits des sources générées (aussi dans les `vcs_url` des composants et annotations,
  l. 1079-1084), nom de dossier temporaire de Hermeto ; ordre des quatre passages de l'oracle sur `doublon-url` (3 et 1
  contre 1 et 3) ;
- `connexions par port` : 52 connexions 443 (46 à 73 aux rejeux 30 à 38).

### Ce que le rejeu 39 établit

- yarn 1 passe par le vrai yarn 1.22.22 de corepack dans tout le rejeu, sans écart face à l'oracle sur le corpus, avec les
  blocages et les contrôles après yarn montrés par leurs témoins (YC3 à YC8).
- Aucune autre partie de l'outil ne change de résultat ; seul le libellé de gem change, comme voulu, avec une mesure du banc
  MT-403 bundler devenue aveugle (reste nommé ci-dessus).

Lecture : le journal du rejeu porte deux familles de noms proches. « YC0 » et « YC1 » en majuscules, avec « zips », sont les
canaris de yarn 2+ (`yarn_registre.sh`, YC1 en code 1 comme au rejeu 38). « yc1 » à « yc8 » en minuscules, et « YC2 », sont ceux
de `yarn1_closure.sh`.

Diff 38/39 relu **en entier** (127 lignes, relevé `date -u` : 2026-12-11T19:52:02Z) : au-delà de la ligne 880 du journal, seuls
changent les commits des sources générées. « 68 documents sans faute sur 68 » et « 90 valides sur 90 » sont inchangés.

## Témoin MT-403 bundler : mesure corrigée (relevé `date -u` : 2026-12-11T19:52:02Z)

### Lecture du témoin du rejeu 39 (dossier `mandataires/interdit` du rejeu, gardé)

- Journal du mandataire : 12 lignes ; la 12e est `403 /repository/rubygems-proxy/gems/actionpack-8.1.3.gem juste`, juste
  après la spec d'actionpack.
- Journal de la façade : 79 refus `refused pkg:gem/…`, tous du même libellé d'invocation, suivis chacun du message de `gem`
  « bad response Forbidden 403 (Gem::RemoteFetcher::FetchError) » et de sa pile. `gem` **ne cite pas** l'adresse ni le
  fichier du 403 : seul le journal du mandataire nomme la gem refusée.

### Prédiction, avant le changement du banc

Changement prévu de `mandataires_temoins.sh` (l. 141), seule ligne touchée : « refus qui nomment actionpack » est remplacé par
trois comptes, dont un qui change si le 403 tombe ailleurs :
- « 403 servi sur » : chemins des réponses 403 au journal du mandataire ;
- « refus » : lignes `refused pkg:gem/` du journal de la façade ;
- « lignes Forbidden 403 » : lignes qui portent `Forbidden 403`.

Rejeu de `mandataires_temoins.sh` seul, sur le binaire du rejeu 39 (`471f7835`, `bin-hermeto` de son dossier) :
- MT-403 bundler : code 5 ; 11 réponses `200/juste` et 1 `403/juste` ; 0 demande après le 403 ; 403 servi sur
  `/repository/rubygems-proxy/gems/actionpack-8.1.3.gem` ; 79 refus ; 79 lignes `Forbidden 403` ; 4 gems écrites
  (4 + 79 = 83, les gems `ruby` du verrou) ; 0 canari ;
- autres lignes : égales au rejeu 39, à leurs aléas connus près (comptes du vrai pnpm, MT-403 du client par l'ordre
  d'arrivée, texte tronqué des refus de pnpm et de yarn) ; 0 canari.

### Passage du banc seul (2026-12-11T19:52:43Z → 20:05:19Z, `banc/mandataires_temoins.sh` sur `4016b231`, code 0)

Journal : [resultats/mandataires-temoins-39b.txt](resultats/mandataires-temoins-39b.txt). Binaire du rejeu 39 (`471f7835`).

| Prédiction (`e083f634`) | Mesuré | Verdict |
|---|---|---|
| MT-403 bundler : code 5 ; 11 `200/juste`, 1 `403/juste` ; 0 demande après ; 403 sur `/repository/rubygems-proxy/gems/actionpack-8.1.3.gem` ; 79 refus ; 79 lignes `Forbidden 403` ; 4 gems écrites ; 0 canari | identique | **tenue** |
| autres lignes égales au rejeu 39, à leurs aléas connus près ; 0 canari | 0 canari ; seules diffèrent MT-faux pnpm (2 réponses 401 contre 3), MT-403 du client (26 réponses 200, 7 demandes après le 403, 3 refus, 11 sdists écrits : 3 + 11 = 14), MT-403 pnpm (74 réponses 200, 1 demande après le 403) et le texte tronqué des refus de yarn | **tenue** (aléas déjà nommés) |

**Ce que le passage établit** : le témoin MT-403 bundler montre de nouveau où tombe le 403 (journal du mandataire) et que
tous les refus de l'invocation viennent de lui (79 refus, 79 « Forbidden 403 », 4 + 79 = 83 gems). Le rejeu 39 reste la preuve
du reste ; ce banc ne change que la mesure, pas l'outil.

## Validation du chapitre

« Je valide (Reco.) » (relevé `date -u` juste après la réponse : 2026-12-14T12:43:12Z), sur la question qui nommait le recul
possible des redirections (non mesuré hors de la liste relue), les prix, Q7, les choix de session (dont le complément de
`diff_fermetures` et la mesure corrigée de MT-403 bundler) et les écarts de prédiction et de procédure. Chapitre yarn 1 **clos**.
Rien n'est poussé.
