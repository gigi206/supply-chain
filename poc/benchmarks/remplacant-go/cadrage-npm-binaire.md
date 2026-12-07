# npm téléchargé par le vrai npm : cadrage et prédictions, à sec

Écrit le 2026-12-07, à partir du relevé `date -u` de 15:17:36Z, **avant le premier lancement de npm** et avant tout code.

- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md).
- **Ordre** : l'état en vigueur validé le 04/12 ([etat-en-vigueur.md](etat-en-vigueur.md), section 4) range les types ainsi :
  « Service d'abord : `gomod` et `npm` ». gomod est clos. yarn 2+ a été rouvert entre-temps, selon D2.
- **Différence avec gomod et yarn 2+** : Hermeto 0.64.0 ne lance pas npm. Il télécharge lui-même chaque archive du verrou
  (`javascript/npm/resolver.py`:70-160). Il n'y a donc **aucun plancher de Hermeto** pour la commande, les réglages ou les
  blocages. Tout ce qui suit sur ce que npm lit ou exécute est une lecture du code de npm, ou une prédiction (**N**).

## 1. Lectures préalables (non prédites)

### Ce que fait closure aujourd'hui pour npm

- **Qui télécharge** : `f.npm` (`fermeture/internal/closure/sources.go`:51-90). Il télécharge, contrôle contre `integrity`,
  puis écrit l'archive :
  - `npm/<nom>/-/<fichier>` pour un registre connu ;
  - `npm-url/<16 hex>/<fichier>` pour une autre URL ;
  - dans la façade, la forme à plat de Hermeto `npm/<nom>-<version>.tgz` (`NpmFlat`, `before.go`:218-227). Les noms à plat
    partagés sont refusés avant tout téléchargement (`npmCollisions`, `before.go`:323-349).
- **Partage du type** : le type `npm` des entrées vient aussi des verrous de **pnpm** et de **yarn 1**. Ils passent par le même
  `f.npm` et écrivent sous le même `deps/npm`. Ce chapitre ne vise que les projets `npm` (`package-lock.json`,
  `npm-shrinkwrap.json`) : pnpm et yarn 1 auront leurs propres chapitres.
- **Dépendances git** : clonées par le vrai git, avec les crochets coupés (`git.go`:108, `core.hooksPath=/dev/null`), comme le fait
  Hermeto pour les siennes (`resolver.py`:103-104).
- **Construction (pièce E, consommateur de la 06)** :
  - `closure env` pose `npm_config_offline`, `npm_config_audit`, `npm_config_fund` et `npm_config_cache`
    (`environment.go`:133-138) ;
  - `closure inject` réécrit chaque `resolved` en `file://` vers l'archive de la fermeture, `integrity` inchangée
    (`inject.go`:21-60), comme Hermeto (`resolver.py`:175-210) ;
  - le rejeu construit sample-app (`web`) ainsi, hors réseau (`banc/rejeu_final.sh`:40-42).

### Cas npm du banc (`~/.cache/supply-chain-argo-l3/fermetures/reel`)

Tous les verrous sont en `lockfileVersion` 3, et aucun cas n'a de `.npmrc`.

| Cas | Entrées du verrou | Espaces de travail | Fichiers de `nous/deps/npm` | Fichiers de `hermeto/deps/npm` |
|---|---|---|---|---|
| npm-cache | 616 du registre | non | 584 | 584 |
| npm-setup-node | 504 du registre | non | 474 | 474 |
| git/npm-chalk | 7 du registre, 2 git, 2 https, 1 lien, 1 sans `resolved` | oui | 7 | 0 |
| git/npm-fecha | 2 du registre, 1 git | non | 2 | 0 |
| git/npm-positif | 3 git, 1 lien, 1 sans `resolved` | oui | 0 | 0 |

- **Écart de comptes** : 616 entrées pour 584 fichiers, et 504 pour 474. Un même nom et une même version apparaissent à
  plusieurs chemins de `node_modules`.
- **Références de la comparaison** : `diff_fermetures.py` compare npm-cache et npm-setup-node à l'oracle gelé. Les trois cas
  git sont comparés à l'oracle seul, car Hermeto n'a rien écrit sous `deps/npm` pour eux.

### npm sur l'hôte

- npm 10.9.4 sous node 22.22.0 (mise) ; un shim `pnpm` de mise existe, sa version n'est pas relevée ici. La licence d'`@npmcli/config` et de `pacote` est ISC.
- **Fichiers de réglages** (`@npmcli/config/lib/index.js`:240-253) : le builtin (`npmrc` du dossier de npm, l. 603-604),
  puis le projet (`<localPrefix>/.npmrc`, l. 625), puis l'utilisateur et le global. Les variables `npm_config_*` sont
  lues aussi, quelle que soit leur casse (l. 335-338).
- **Le projet est cherché dans les parents** (`loadLocalPrefix`, l. 639-705) :
  - npm remonte depuis le dossier courant ;
  - le premier dossier qui a un `package.json` ou un `node_modules` devient le préfixe local ;
  - npm continue à remonter. Si un parent a un `package.json` dont les `workspaces` contiennent ce dossier, **ce parent
    devient le préfixe local**. Son `.npmrc` est alors celui du projet, et celui du dossier courant est ignoré (l. 685-693) ;
  - `--prefix` en ligne de commande arrête cette recherche (l. 640-644). `--workspaces=false` l'arrête aussi.

  C'est le même mécanisme que le défaut des parents de yarn 2+ (YF0, YP1, YP6), lu ici avant toute mesure.
- **Réglages qui nomment un programme** (`@npmcli/config/lib/definitions/definitions.js`) :
  - `git` (l. 754), `script-shell` (l. 1866), `shell` (l. 1926) ;
  - `node-options` (l. 1289), `editor` (l. 584), `browser` (l. 260), `viewer` (l. 2185), `call` (l. 373).

  Lesquels servent pendant un `npm ci` n'est pas mesuré.
- **Dépendances git et scripts** :
  - pour une dépendance git, pacote lance `npm install` dans le clone dès que le paquet a un script de cycle de vie ou des
    `workspaces` (`pacote/lib/git.js`:152-190) ;
  - le `DirFetcher` lance ensuite le script `prepare` (`pacote/lib/dir.js`:30-50). Aucun contrôle de `ignore-scripts`
    n'apparaît dans ces lignes ;
  - **prédiction (point dur)** : sous `npm ci --ignore-scripts`, le `prepare` d'une dépendance git s'exécute quand même.

## 2. Conception proposée (à sec, à revoir après les mesures)

1. **Portée**, comme gomod et yarn 2+ : npm télécharge dans `closure fetch` et dans la façade. Les entrées `npm` des verrous
   pnpm et yarn 1 ne changent pas dans ce chapitre.
2. **Ce que npm télécharge** : les seules entrées du registre (`registry.npmjs.org`, ou le mandataire du type `npm`).
   - **git** : reste chez closure, par le vrai git, crochets coupés. Rien n'en est confié à npm, à cause du `prepare` de
     pacote (section 1).
   - **https hors registre** (2 entrées de npm-chalk) : selon la mesure NB-U ci-dessous. Sinon, closure garde le
     téléchargement.
   - **Liens et paquets groupés** : rien n'est téléchargé, comme aujourd'hui.
3. **Commande candidate, à choisir par mesure** :
   - **(a)** `npm ci --ignore-scripts --no-audit --no-fund` sur une copie jetable qui ne garde que `package.json` et
     `package-lock.json`, scripts retirés. C'est la commande ordinaire du projet. Elle extrait aussi `node_modules`, et elle
     installe aussi les dépendances git : avec des entrées git, elle ne convient pas telle quelle ;
   - **(b)** `npm cache add <spec>` par entrée du registre. npm ne remplit que son cache, et seules les entrées choisies
     par closure sont demandées. Quelle spec garde l'URL et l'`integrity` du verrou n'est pas lu : N.
4. **Réglages**, sur le modèle de yarn 2+ :
   - `env -i` et `HOME` neuf ;
   - `--prefix <copie>`, contre la recherche dans les parents ;
   - `--userconfig` et `--globalconfig` vers des fichiers vides de la copie ;
   - aucun `.npmrc` du projet dans la copie ;
   - `--cache` vers un dossier neuf, `--registry` fixé par closure ;
   - le `npmrc` builtin est celui de l'installation de npm (Q7). Il sera relevé, pas réécrit.
5. **Après npm** : closure lit le cache de npm (`_cacache`). Il retrouve chaque archive par son URL et son `integrity`, la
   contrôle contre le verrou, puis l'écrit dans la forme que choisira DN2. Une archive absente du cache, ou différente, fait
   refuser l'entrée, tout ou rien comme pour yarn 2+.
6. **Réseau** : registre par défaut `https://registry.npmjs.org`, ou le mandataire du type `npm`. L'autorité est prise par
   le magasin système (`NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE`), selon la règle choisie pour yarn 2+, si la mesure NB-A la
   confirme pour npm. La liste d'hôtes de closure ne s'applique pas aux connexions de npm : l'écart est nommé comme pour go
   et yarn. `--cache` de closure (`CLOSURE_CACHE`) n'est pas lu pour les archives que npm télécharge, comme pour gomod et
   yarn 2+.

## 3. Décisions qui reviendront au propriétaire, après les mesures

- **DN1, commande** : (a) `npm ci` ou (b) `npm cache add`, selon NB-C et NB-G.
- **DN2, forme de sortie** (la D3 de ce chapitre) :
  - **remettre la forme actuelle** après contrôle, à partir des octets du cache de npm. Si NB-R tient, rien ne change pour
    la 06, la façade, l'oracle ou le SBOM ;
  - **garder `_cacache`** : la 06, `closure env`, `closure inject`, la façade et la comparaison sont à refaire.

  La question ne sera posée qu'après NB-R, qui dit si la première voie existe.
- **DN3, `.npmrc` du projet** : l'ignorer, comme le fait Hermeto, qui ne lance pas npm ; ou le refuser quand il a une clé
  hors d'une liste blanche, comme `.yarnrc.yml`. Un `.npmrc` du projet ignoré à la construction ne l'est pas : c'est npm qui
  le lira hors réseau.
- **DN4, entrées https hors registre** : confiées à npm, ou gardées chez closure, selon NB-U.

## 4. Mesures avant le code, avec leurs prédictions

Écrites avant toute mesure. Chaque mesure aura son script de banc, son journal sous `resultats/`, et ses heures `date -u`.

| N° | Mesure | Prédiction |
|---|---|---|
| NB-C | (a) `npm ci --ignore-scripts` sur npm-cache, avec les réglages de la section 2.4, sans mandataire | code 0. Le cache contient une archive par couple nom et version (584). npm refuse toute `integrity` contredite (`EINTEGRITY`) |
| NB-G | (b) `npm cache add` par entrée, pour les mêmes 584 | code 0, mêmes 584 archives. La spec qui garde l'URL du verrou est à trouver. Si aucune ne le fait, (b) est écarté |
| NB-R | octets du cache de npm (`content-v2/sha512/…`) face à `hermeto/deps/npm` et à `nous/deps/npm` | **identiques** pour 584 sur 584 et 474 sur 474 : le cache garde l'archive telle que servie |
| NB-P | parent piégé : `package.json` à `workspaces` qui couvre la copie, et `.npmrc` du parent avec `registry=` vers un registre de banc n° 2 | sans `--prefix` : des demandes au registre n° 2 (le parent est lu). Avec `--prefix` : aucune |
| NB-P2 | NB-P quand la sortie est dans les sources (cas YP6 de yarn) | même résultat que NB-P : `--prefix` suffit |
| NB-E | `npm_config_registry`, puis `NPM_CONFIG_REGISTRY`, posés autour de closure | aucune demande au registre n° 2 : `env -i` les coupe |
| NB-S | canaris de paquet, sur un registre de banc : `preinstall`, `install` et `postinstall` d'une dépendance | `--ignore-scripts` : aucun canari. Témoin sans l'option : les trois canaris |
| NB-S2 | dépendance git à `prepare`, servie par un dépôt de banc, sous `npm ci --ignore-scripts` | **canari déclenché** (pacote, section 1). Elle justifie que git reste chez closure |
| NB-K | clés de la section 1 posées dans le `.npmrc` d'un projet de banc, avec un canari chacune, puis la copie de closure | dans la copie, aucune clé lue (pas de `.npmrc`). Sans copie, `git` et `script-shell` déclenchent leur canari dans les cas où ils servent ; les autres ne servent pas à `npm ci` |
| NB-A | autorité : registre de banc en https, par `NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE`, par `cafile`, et sans rien (témoin) | les deux voies passent. Sans rien : refus TLS |
| NB-H | hôtes joints sous `strace -f -e trace=connect,execve`, sans mandataire | le seul `registry.npmjs.org`. Exécutions : node (npm) seul, aucun `git` ni `sh` |
| NB-D | redirection hors du préfixe du registre (registre de banc) | npm la suit : écart nommé, comme go et yarn |
| NB-B | archive altérée servie à tous les clients, puis à tous sauf le `User-Agent` `closure` | npm refuse (`EINTEGRITY`), et rien n'entre, dans les deux cas. Le banc reconnaît closure par son propre `User-Agent`, pas npm par le sien (leçon de B7) |
| NB-U | les 2 entrées https hors registre de npm-chalk, par (a) puis par (b) | npm les télécharge et les contrôle. Elles entrent au cache sous leur URL |
| NB-X | Nexus de banc (`konflux_mandataire.sh`, cas npm) : npm passe par le mandataire du type `npm` | les demandes d'archives de npm apparaissent au journal du Nexus. Les noms à portée y arrivent sous la forme `%2f` (N) |

## 5. Prédictions générales du chapitre (à tenir au rejeu)

- **G1** : les refus d'aujourd'hui tiennent, dont les 177 refus de l'oracle, et les noms à plat partagés.
- **G2** : aucun canari de paquet ni du projet au téléchargement. Chaque protection a un témoin qui montre le canari quand
  elle est coupée.
- **G3** : chaque archive écrite par npm est contrôlée contre `integrity` avant d'entrer. Un registre de banc qui altère
  une archive fait refuser.
- **G4** : sous DN2 « remettre la forme », le SBOM de closure est **inchangé** : mêmes composants, arêtes, portées,
  empreintes et licences. Toute perte d'empreinte ou de licence sera nommée dans la question DN2 elle-même.
- **Rejeu** : npm-cache et npm-setup-node restent égaux à l'oracle. Les cas git, sample-app et la construction hors
  réseau de la 06 sont inchangés.

## 6. Ce que ce chapitre ne fait pas

- pnpm et yarn 1, qui partagent le type `npm`, restent téléchargés par closure jusqu'à leurs chapitres.
- Q7 : l'image de prefetch devra porter node et npm, en plus de node, corepack et yarn.
- `SSL_CERT_DIR`, `HTTPS_PROXY` et `NO_PROXY` ne sont pas transmis, comme pour go et yarn.

## Additif après relecture du conseiller (relevé `date -u` : 2026-12-07T15:21:02Z), avant toute mesure

### Corrections de la section 1

- **Forme à plat** : elle ne vaut pas que dans la façade. `Read` marque `Flat` toute entrée lue d'un paquet de type `npm`
  (`before.go`:70-85). `NpmFlat` la donne ensuite à toute entrée du registre de Hermeto, dans `closure fetch` comme dans la
  façade. C'est pourquoi `nous/deps/npm` de npm-cache est à plat (`acorn-8.15.0.tgz`).
- **Cas git** : `git/npm-*/hermeto` **n'existe pas**. Hermeto n'a pas été lancé sur ces cas, ou sa sortie n'a pas été gardée.
  « Hermeto n'a rien écrit » était faux. Le `ls` masquait l'erreur.
- **Le `npmrc` builtin** n'existe pas dans l'installation de mise (`lib/node_modules/npm/npmrc` absent).

### Entrées de plateforme (lecture seule, comme YR0)

| Verrou | Entrées à `os`, `cpu` ou `libc` | Compatibles avec l'hôte (x86_64, glibc), selon ma lecture des champs |
|---|---|---|
| npm-cache | 23 | 2 |
| npm-setup-node | 23 | 2 |
| sample-app `web` | 0 | — |
| git/npm-chalk | 0 | — |

C'est le cas des 42 paquets de yarn 2+. closure et Hermeto téléchargent toutes les entrées du verrou, mais `npm ci` saute
celles d'une autre plateforme (N).
- **Prédiction NB-C corrigée** : (a) laisse dans le cache 584 − 21 = **563** archives pour npm-cache. Il manque les 21
  entrées incompatibles, soit 21 couples distincts. Les 474 de npm-setup-node donnent de même 474 − 21 = **453**.
- **Prédiction NB-G** : (b) prend les 23, puisque closure choisit les entrées.
- **Conséquence** : sous (a), « rien ne change sous DN2 » ne tient pas. Ces 21 archives n'auraient plus de fichier, donc
  ni empreinte ni licence. Ce coût sera nommé dans la question DN1, comme celui des 42 paquets de yarn aurait dû l'être.
  `--os`, `--cpu` et `--libc` de npm 10 pourraient-ils forcer une autre plateforme ? Ce n'est pas lu : N.

### Recherche des archives dans le cache (section 2.5)

Par **`integrity`**, pas par URL. `replace-registry-host` vaut `npmjs` par défaut (`definitions.js`:1619-1625). Sous un
mandataire, npm réécrit les hôtes `registry.npmjs.org` du verrou vers le registre configuré, et la clé de cache n'est plus
l'URL du verrou.
- **NB-M** : une entrée du verrou résolue sur `registry.yarnpkg.com`, avec un mandataire configuré. Prédiction : npm va la
  chercher **directement** chez `registry.yarnpkg.com`, sans passer par le mandataire, car seul `npmjs` est remplacé.
  Si c'est le cas, l'écart est nommé, ou l'entrée est refusée sous mandataire.

### Réglages fixés en plus (section 2.4)

- `--update-notifier=false` : sous `env -i`, `CI` n'est pas posé, et npm pourrait faire une demande de plus au registre.
- **`_logs`** : prédiction, npm écrit ses journaux sous `<cache>/_logs`, donc dans le dossier neuf. À relever en NB-C.

### Canaris en plus (G2)

- **NB-S3, scripts du projet** : `preinstall`, `install`, `postinstall` et `prepare` à la racine et dans un espace de
  travail. Retirés de la copie : aucun canari. Témoin sans retrait, mais avec `--ignore-scripts` : aucun canari non plus
  (prédiction). Témoin sans retrait ni option : les canaris.
- **NB-S4, `binding.gyp`** : une dépendance qui a un `binding.gyp` et aucun script. Prédiction : sous `--ignore-scripts`, pas
  de `node-gyp rebuild` implicite ; sans l'option, `node-gyp` est lancé (témoin).
- **Espaces de travail sous (a)** : la copie garde aussi le `package.json` de chaque espace de travail nommé par le verrou,
  sans ses scripts. Sinon npm-chalk et npm-positif ne se lisent pas.

### G1 : refus du lecteur npm à garder

Relevés dans `lockfiles/npm.go` :
- version de verrou inattendue (l. 121) ;
- `resolved` illisible (l. 24) ;
- `package-lock.json` sans `package.json` (l. 141) ;
- verrou différent de `package.json` (l. 149) ;
- lien sans cible (l. 186).

S'y ajoutent l'URL inattendue et le nom npm illisible (`jsURL`, `npmName`), les noms à plat partagés (`npmCollisions`) et
l'`integrity` contredite. La liste complète, avec `registry.go`, sera relevée avant le code.

### Note de procédure

Au commit `534474eb`, `echo "code $?"` donnait le code de `tail`, pas celui de `tools/secrets-depot.sh`. La ligne « OK aucun
secret » montre que ce passage était propre. Les commits suivants lisent le code du script lui-même.

## Mesures NB-C, NB-G et NB-R (2026-12-07T15:22:43Z à 15:23:07Z, `banc/npm_binaire.sh` sur `5ade3d05`, journal `resultats/npm-binaire-1.txt`)

npm 10.9.4, node 22.22.0, vrai registre, sans mandataire. Réglages de la section 2.4 et de l'additif : `env -i`, `HOME` neuf,
`--prefix`, `userconfig` et `globalconfig` vides, cache neuf, `--registry` fixé, `--update-notifier=false`. La copie ne
garde que `package.json`, sans scripts, et `package-lock.json`.

| N° | Prédit | Mesuré |
|---|---|---|
| NB-C (a), npm-cache | code 0, 563 archives au cache (21 de plateforme sautées) | **conforme** : code 0 en 6 s ; 563 archives, toutes trouvées par `integrity` ; les 21 absentes sont les 21 entrées d'une autre plateforme (20 `@unrs/resolver-binding-*`, `fsevents`) ; aucun fichier du cache hors verrou |
| NB-C (a), npm-setup-node | code 0, 453 archives | **conforme** : code 0 en 5 s ; 453 ; mêmes 21 absentes |
| NB-G (b), npm-cache | 584 archives ; spec à trouver | **conforme** avec la spec « URL du verrou » (`npm cache add <resolved>`, 584 URL en une commande) : code 0 en 11 s, 584 sur 584, aucun `node_modules` |
| NB-R | octets identiques à `hermeto/deps/npm` et à `nous/deps/npm` | **conforme** : 563 sur 563, 453 sur 453 et 584 sur 584, égaux aux deux |
| `_logs` | sous `<cache>/_logs` | **conforme** : un journal `debug-0.log` sous `<cache>/_logs`, rien sous `HOME` |

**Relevés hors prédiction** :
- **Exécutions** (`strace`, `execve` réussis) : dans les trois passages, bash, `basename` et deux `dirname`, puis node. Il n'y a
  ni `git` ni `sh`.
- **Le `npm` de mise est un script bash**, pas le lanceur de npm. D'après ses commentaires (l. 4 et 24-29), il enrobe npm pour
  lancer `mise reshim` après une installation globale. Ici, il n'a pas lancé mise. Pour closure, et pour l'image (Q7), le
  binaire à lancer est donc `node <npm>/bin/npm-cli.js`, ou le `npm` d'une installation de node sans mise. Ce choix sera
  écrit dans la conception.
- **Connexions** : 15 sur le port 443 et 15 sur le port 53 dans chaque passage, plus 360 au port 0 (les sondes de tri de
  getaddrinfo, déjà vues pour yarn). Les noms joints ne sont pas relevés ici : c'est NB-H.
- **`npm cache add` ne contrôle rien contre le verrou**, puisqu'il ne reçoit pas l'`integrity`. Le contrôle G3 de closure est
  alors le seul. Sous (a), npm contrôle aussi, puis closure.

**Conséquence pour DN1** :
- (a) `npm ci` laisse 21 paquets sans fichier. Ils n'auraient ni empreinte ni licence dans le SBOM, sauf à forcer une autre
  plateforme (N).
- (b) `npm cache add` prend tout, sans extraire `node_modules` ni lire les dépendances git, mais npm ne contrôle pas lui-même
  les archives.

Les deux voies rendent les octets de Hermeto. DN2 « remettre la forme » est donc possible.

**Incident de procédure** : au commit `5fd9529f`, cette section n'a pas été écrite. Un `cd` relatif a échoué, et la
commande chaînée par `&&` qui l'ajoutait n'a pas tourné. Le commit ne contient que le journal, et son message annonce des
verdicts absents du cadrage. Ce commit-ci les ajoute.

## Relecture du conseiller après NB-C, NB-G et NB-R (relevé `date -u` : 2026-12-07T15:26:40Z), avant les mesures suivantes

### Corrections : trois phrases données comme des faits, qui n'ont pas été mesurées (N)

- « `npm cache add` ne contrôle rien contre le verrou » : c'est une inférence. N.
- « sous (a), npm contrôle aussi » : c'est une inférence. N.
- La moitié `EINTEGRITY` de la prédiction NB-C n'a pas tourné. La ligne NB-C n'est conforme que pour le code et les comptes.

NB-B tranchera les trois, sur les deux commandes.

### Comptes de `node_modules` expliqués (lecture du journal, `node_modules/.package-lock.json` face au verrou)

- **npm-cache** : 26 chemins absents, soit 21 de plateforme et 5 autres.
- **npm-setup-node** : 29 chemins absents, soit 21 de plateforme et 8 autres.

Les autres sont `@emnapi/core`, `@emnapi/runtime`, `@emnapi/wasi-threads`, `@napi-rs/wasm-runtime` et `@tybys/wasm-util`.
Tous sont `optional`, et ce sont les dépendances du paquet `@unrs/resolver-binding-wasm32-wasi`, qui a été sauté.
- **Ils sont au cache**, puisque ce dernier ne manque que les 21 couples de plateforme. npm les a donc téléchargés, puis ne
  les a pas extraits.
- **Règle pour closure sous (a)** : une absence admise ne peut pas être « ce que `node_modules` n'a pas ». Elle ne peut être
  que « ce que le cache n'a pas », borné aux entrées de plateforme. La stabilité de ce compte d'un passage à l'autre est à
  mesurer (NB-C3).

### Forcer une plateforme (lecture de npm 10.9.4, avant mesure)

- `cpu`, `os` et `libc` sont des réglages à **une seule valeur** (`definitions.js`:451, 1127, 1392). Ils remplacent la
  plateforme de l'hôte.
- Le contrôle a lieu à l'extraction, pour les seuls nœuds optionnels. Une erreur de plateforme y est ignorée, et le nœud
  est retiré (`arborist/lib/arborist/reify.js`:702-723, `npm-install-checks/lib/index.js`:30-41).
- **Aucun réglage ne fait prendre toutes les plateformes en un passage.** La variante (a') demande un `npm ci` par couple
  `os` et `cpu` du verrou : 18 couples pour npm-cache.
- **Coût de (a), en plus du SBOM** : la fermeture dépendrait de l'hôte du prefetch.
  `@unrs/resolver-binding-linux-arm64-gnu` en est absent, donc une construction sur arm64 ne le trouverait pas.

### Ce que (b) laisse à closure

closure choisit les entrées et les URL, et npm ne fait que le transfert HTTP et le cache. Que cela tienne la règle « je ne
veux en aucun cas me substituer au binaire d'origine » est à trancher par le propriétaire, et sera dit dans la question DN1.
Sous un mandataire, que `--registry` et `replace-registry-host` s'appliquent à une spec en URL complète n'est pas lu (N).
NB-M et NB-X seront mesurés pour (a) **et** pour (b).

### Ordre des mesures suivantes

1. Ce qui départage les deux commandes, sur (a) et (b) : NB-C3, NB-C4, NB-B, NB-M, NB-X.
2. **Puis la question DN1.**
3. NB-P, NB-E, NB-K, NB-A, NB-H et NB-D valent pour les deux.
4. NB-S, NB-S3, NB-S4 et la copie des espaces de travail ne valent que pour (a). Elles ne seront mesurées que si (a) est
   retenu.

Le banc lance désormais `node <npm>/bin/npm-cli.js` directement, ce que lancera closure.

### Prédictions NB-C3 et NB-C4 (`banc/npm_repete.sh`, avant lancement)

| N° | Prédiction |
|---|---|
| NB-C3 | `npm ci` sur npm-cache, trois passages à cache neuf : 563 archives à chaque fois, et le **même ensemble**. La seule exécution est node : plus de bash, de `basename` ni de `dirname` |
| NB-C4 | un `npm ci --os <os> --cpu <cpu>` par couple du verrou de npm-cache (18), avec un seul cache partagé : l'union fait **584**. Les 23 entrées de plateforme y sont toutes. Chaque passage fait code 0 |

## Mesures NB-C3 et NB-C4 (2026-12-07T15:27:21Z à 15:29:08Z, `banc/npm_repete.sh` sur `2912eafd`, journal `resultats/npm-repete-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-C3 | 3 passages : 563 archives à chaque fois, même ensemble ; node seul | **conforme** : 563, 563 et 563, même liste (`c71cf5b2803e`) ; une seule exécution, node |
| NB-C4 | un passage par couple (18), cache partagé : union de 584, code 0 partout | **conforme** : 18 codes 0 ; union de 584, toutes trouvées par `integrity` et égales à Hermeto et à `nous` |

- **Relevé** : sous `linux x64`, `linux arm64` et les autres couples linux, npm extrait les liants `-gnu` **et** `-musl`. Les
  entrées de npm-cache n'ont pas de champ `libc`, donc rien ne départage les deux. C'est pourquoi 2 entrées sur 23 étaient
  compatibles avec l'hôte.
- **Ce que cela donne pour DN1** :
  - (a') est possible : un `npm ci` par couple de plateforme du verrou rend tout. Mais il demande une extraction complète
    de `node_modules` par couple, soit 18 passages pour npm-cache ;
  - (a) seul dépend de l'hôte ;
  - (b) rend tout en un passage.

## Lecture avant NB-A, NB-B et NB-M (npm 10.9.4)

- **Remplacement de l'hôte du registre** :
  - pacote fixe l'hôte à remplacer à `registry.npmjs.org` quand `replace-registry-host` vaut `npmjs` (`pacote/lib/fetcher.js`:86-91) ;
  - le `RemoteFetcher`, celui d'une spec en URL, remplace l'hôte d'une URL dont l'hôte est celui-là (`pacote/lib/remote.js`:13-15) ;
  - arborist fait de même pour `npm ci` (`arborist/lib/arborist/reify.js`:844-845).
- **Prédiction tirée de la lecture** : `--registry` s'applique aux deux commandes pour les URL de `registry.npmjs.org`, et à
  aucune autre.

### Prédictions NB-A, NB-B et NB-M (`banc/npm_registre.sh`, avant lancement)

Le registre de banc (`registre_tls.py`, https, autorité de `ac_banc.sh`) sert les archives de `npm-cache/nous`, recopiées
dans la forme du registre. Le n° 1 sert tout tel quel. Le n° 2 sert `acorn-8.15.0.tgz` remplacé par une autre archive, à
tous les clients.

| N° | Mesure | Prédiction |
|---|---|---|
| NB-A0 | `npm ci` vers le n° 1, sans autorité | échec TLS (certificat), code non nul |
| NB-A1 | même chose, `--cafile` de l'autorité | code 0, 563 demandes servies en 200 |
| NB-A2 | même chose, `NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE` | code 0, 563 demandes en 200 |
| NB-B (a) | `npm ci` vers le n° 2 | `EINTEGRITY`, code non nul |
| NB-B (b) | `npm cache add` des URL du verrou, `--registry` n° 2 | code 0 : npm ne contrôle rien. Le cache garde l'archive altérée, et la recherche par `integrity` ne trouve pas `acorn` (583 sur 584). closure refuserait |
| NB-M0 (b) | `npm cache add` des URL du verrou, `--registry` n° 1 | 584 demandes au banc : le remplacement d'hôte vaut pour une spec en URL |
| NB-M (a) et (b) | `acorn` résolu sur `registry.yarnpkg.com` dans une copie du verrou, `--registry` n° 1 | npm va chercher `acorn` directement chez `registry.yarnpkg.com`. Le banc reçoit 562 demandes pour (a) et 583 pour (b), sans `acorn`. Le code est 0, car les octets sont les mêmes |

Le `User-Agent` de npm est relevé dans le journal du banc.

## Mesures NB-A, NB-B et NB-M (2026-12-07T15:30:34Z à 15:33:02Z, `banc/npm_registre.sh` sur `f2e90269`, journal `resultats/npm-registre-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-A0 | échec TLS, code non nul | **conforme sur le fond** : code 1, aucune demande HTTP au banc. Le journal de npm donne `UNABLE_TO_VERIFY_LEAF_SIGNATURE` pour chaque archive. Mais npm finit par « Exit handler never called! », une erreur interne, au lieu d'un message de certificat |
| NB-A1 | `--cafile` : code 0, 563 en 200 | **conforme** : code 0, 563 chemins distincts. Il y a 595 demandes, car un même chemin est demandé jusqu'à 8 fois (archives à plusieurs places de `node_modules`). Les 563 sont égales à Hermeto |
| NB-A2 | `NODE_USE_SYSTEM_CA=1` et `SSL_CERT_FILE` : code 0 | **conforme** : même résultat que NB-A1 |
| NB-B (a) | `EINTEGRITY`, code non nul | **conforme** : code 1, `npm error code EINTEGRITY` après 2 demandes de l'archive altérée |
| NB-B (b) | code 0, npm ne contrôle rien, 583 sur 584 par `integrity` | **conforme** : code 0 ; l'archive altérée est au cache, sous sa propre empreinte ; `acorn` n'est pas trouvé par `integrity` (583) ; closure refuserait |
| NB-M0 (b) | le remplacement d'hôte vaut pour une spec en URL : 584 demandes au banc | **conforme** : 584 chemins, chacun demandé **2 fois** (1 168 demandes) ; aucune connexion hors de la boucle locale |
| NB-M (a) | `acorn` direct chez `registry.yarnpkg.com` | **conforme** : 594 demandes au banc, sans `acorn` ; une connexion 443 hors de la boucle locale ; code 0 |
| NB-M (b) | même chose | **conforme** : 1 166 demandes au banc, sans `acorn` ; une connexion hors de la boucle ; code 0 |

**Relevés** :
- **`User-Agent` de npm** : `npm/10.9.4 node/v22.22.0 linux x64 workspaces/false`, sur les 5 882 demandes. Les deux commandes
  envoient le même.
- **Les phrases marquées N à la relecture sont maintenant mesurées** :
  - `npm cache add` ne contrôle pas l'archive contre le verrou (NB-B (b)) ;
  - `npm ci` la contrôle (NB-B (a)).
- **Écart commun aux deux commandes** : seul l'hôte `registry.npmjs.org` est remplacé par `--registry`. Une entrée résolue
  ailleurs (`registry.yarnpkg.com`, ou un autre registre) va directement à son hôte, en contournant le mandataire. closure
  peut la refuser avant npm quand un mandataire est donné, ou nommer l'écart.

**NB-X** (vrai Nexus) ne départage pas (a) et (b). Les deux demandent la même forme de chemin, `<registre>/<nom>/-/<fichier>`
(NB-A1 et NB-M0). Il sera mesuré après DN1, pour la commande retenue.

## Relecture du conseiller avant DN1 (relevé `date -u` : 2026-12-07T15:36:27Z) : corrections, lecture et prédictions

### Corrections

- **NB-M** : « chez `registry.yarnpkg.com` » n'était qu'une inférence. strace ne donne qu'une adresse. Le journal de npm
  le confirme maintenant : `http fetch GET 200 https://registry.yarnpkg.com/acorn/-/acorn-8.15.0.tgz`, dans M-a comme dans M-b.
- **NB-A1** : la raison des 595 demandes (un chemin demandé à chaque place de `node_modules`) est inférée, pas mesurée.
- **Section 5, « npm-cache et npm-setup-node restent égaux à l'oracle »** : c'est faux sous (a) seul. Il y aurait 563 et
  453 fichiers, contre 584 et 474 pour l'oracle **et** pour Hermeto. Pour yarn 2+, la sortie de Hermeto elle-même n'avait pas
  les 42 paquets. Ici, Hermeto a les 21.
- **(a) et (a') passent tout le verrou à npm, entrées git comprises.** npm lancerait donc git, et le `prepare` éventuel des
  dépendances git (NB-S2, encore N). Sinon, les projets à entrées git sont refusés, et npm-chalk, npm-fecha et npm-positif
  changent. NB-S2 se mesurera sur un dépôt de banc à canari, jamais sur ces vrais cas.
- **Précédent de gomod** : D-G2 « go décide » (`cadrage-gomod-binaire.md`, l. 146). Le binaire choisit l'ensemble, comme
  Hermeto. Pour npm, Hermeto prend toutes les entrées du verrou. « npm décide » s'écarterait donc de Hermeto, ce qui n'était
  pas le cas pour go.

### Lecture : chemin du registre conservé ou non (npm 10.9.4)

- **(b) en URL** : le `RemoteFetcher` remplace l'adresse par `new URL(<chemin absolu de l'URL>, <registre>)`
  (`pacote/lib/remote.js`:16). Un chemin absolu remplace tout le chemin de la base. Le chemin du registre est donc **perdu**.
  Derrière un mandataire en `https://hôte/repository/npm/`, la demande partirait vers `https://hôte/<nom>/-/<fichier>`.
- **(a)** : arborist colle le registre et le chemin (`reify.js`:847). Le chemin du registre est **gardé**.
- **(b2) `npm cache add <nom>@<version>`** : c'est une autre spec. npm passe par le document du paquet (packument), lu au
  registre, puis par l'adresse d'archive qu'il donne. Elle n'est ni lue ni mesurée.

### Prédictions NB-PF, NB-C5 et NB-G2 (`banc/npm_prefixe.sh`, avant lancement)

| N° | Mesure | Prédiction |
|---|---|---|
| NB-PF (a) | `npm ci`, `--registry https://127.0.0.1:<n° 1>/prefixe/` (le banc sert la même chose avec et sans `prefixe/`) | toutes les demandes sous `/prefixe/` |
| NB-PF (b) | `npm cache add` des URL du verrou, même registre | **aucune** demande sous `/prefixe/` : toutes à la racine |
| NB-C5 (a') | npm-setup-node, un `npm ci` par triplet `os`, `cpu` et `libc` du verrou (21), avec `--libc` quand il y en a un, cache partagé | union de 474, égale à Hermeto ; codes 0 |
| NB-G2 (b2) | `npm cache add <nom>@<version>` pour les 584 couples de npm-cache, vrai registre | code 0 ; 584 archives trouvées par `integrity` et égales à Hermeto ; le cache contient en plus un document par nom (packuments), hors verrou |

## Mesures NB-PF, NB-C5 et NB-G2 (2026-12-07T15:37:26Z à 15:38:52Z, `banc/npm_prefixe.sh` sur `81e6b95e`, journal `resultats/npm-prefixe-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-PF (a) | tout sous `/prefixe/` | **conforme** : 595 demandes, toutes sous `/prefixe/`, code 0 |
| NB-PF (b) | rien sous `/prefixe/` | **conforme** : 1 168 demandes, toutes à la racine. Le banc sert aussi la racine, d'où le code 0. Derrière un Nexus (`/repository/<dépôt>/`), ces demandes manqueraient le dépôt |
| NB-C5 (a') | 21 triplets, union de 474 égale à Hermeto | **conforme** : 21 codes 0 ; 474 sur 474, égales à Hermeto et à `nous`, aucun fichier hors verrou |
| NB-G2 (b2) | code 0, 584 égales à Hermeto, plus les documents du registre | **conforme** : code 0 ; 584 trouvées par `integrity`, égales aux deux ; 1 082 autres fichiers au cache ; le journal de npm compte 1 168 demandes réussies hors `.tgz`, deux par spec |

**Relevés et limites** :
- **Les 1 082 fichiers et les 1 168 demandes de (b2)** sont tenus pour des documents de paquet (packuments) par inférence :
  ce sont des demandes hors `.tgz`. Leur contenu n'est pas lu.
- **(b2) derrière un mandataire n'est pas lu.** Il y a deux points :
  - le chemin du registre pour l'archive : l'adresse vient du document servi par le mandataire, et le remplacement d'hôte ne
    s'applique qu'à `registry.npmjs.org` ;
  - le contrôle que npm fait de l'archive, contre l'`integrity` du document du registre et non contre le verrou.
- **NB-C5** prend 21 `npm ci` complets, chacun avec un `node_modules` extrait, et dure environ 50 s au total avec un cache
  partagé.

### Tableau des voies pour DN1 (mesures de ce jour)

| Voie | Archives (npm-cache, npm-setup-node) | Contrôle par npm | Chemin du mandataire | Entrées git | Qui choisit les entrées |
|---|---|---|---|---|---|
| (a) `npm ci` | 563 et 453 : les 21 d'autres plateformes manquent ; dépend de l'hôte | oui, contre le verrou (`EINTEGRITY`) | gardé | passées à npm (`prepare` : NB-S2, N) | npm |
| (a') `npm ci` par triplet de plateforme | 584 et 474 | oui, contre le verrou | gardé | passées à npm, une fois par triplet | npm, puis closure pour la liste des triplets |
| (b) `npm cache add <URL>` | 584 | **non** | **perdu** | non | closure |
| (b2) `npm cache add <nom>@<version>` | 584 | N (contre le registre, pas le verrou) | N | non | closure |

## Avant les questions DN1 et DN2 (relecture du conseiller)

- **(b) est écarté par la mesure**. npm ne contrôle rien (NB-B (b)), et le chemin du mandataire est perdu (NB-PF (b)). Il
  ne sera pas proposé. Le complément « `npm ci`, puis `npm cache add` des entrées sautées » ne l'est pas non plus : il
  hériterait de (b) ou des deux N de (b2).
- **Règle sous (a')** : après l'union des passages, chaque entrée du registre du verrou doit être au cache, sinon closure
  refuse. C'est elle qui garde l'égalité avec Hermeto et l'oracle.
- **Entrées git et https hors registre sous (a) et (a')** : npm reçoit tout le verrou, et le `prepare` des dépendances git
  reste N (NB-S2). La seule règle sûre aujourd'hui est de refuser, avant npm, un projet npm à entrées git ou https hors
  registre. npm-chalk, npm-fecha et npm-positif passeraient d'admis à refusés, jusqu'à une mesure contraire (NB-S2 sur un
  dépôt de banc à canari, NB-U).
- **Limites de (a'), N** :
  - **moteurs** : arborist saute aussi un nœud optionnel dont `engines` ne convient pas (`reify.js`:711), et aucun réglage
    de plateforme ne le couvre. Il y a des entrées optionnelles à `engines` : 4 dans npm-cache, 5 dans npm-setup-node et 1
    dans npm-chalk. Avec node 22.22.0, elles sont au cache (NB-C3). Avec un autre node, la règle ci-dessus ferait refuser ;
  - **triplets** : toutes les entrées du banc ont des `os` et `cpu` à une seule valeur. Une liste à plusieurs valeurs, ou
    niée (`!win32`), demande une règle qui couvre tout, et un témoin unitaire avant le code ;
  - **`omit`** : sa valeur par défaut dépend de `NODE_ENV`. closure fixera `--include` (ou `--omit`) explicitement ;
  - **versions de verrou** : le lecteur n'admet que `lockfileVersion` 2 et 3 (`lockfiles/npm.go`:119-121). Les autres sont
    refusées avant npm, comme aujourd'hui ;
  - **chemin du mandataire** : il n'est mesuré que pour (a) (NB-PF). (a') fait la même commande avec d'autres réglages de
    plateforme, mais c'est une prédiction.
- **DN2 « garder `_cacache` »** : la construction hors réseau sur le cache de npm n'est pas mesurée (N).

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T15:45:23Z)

- **DN1** : « npm ci par plateforme (Recommandé) ». C'est (a'). La question nommait les prix suivants :
  - un `npm ci --ignore-scripts` par triplet de plateforme du verrou ;
  - un refus si une entrée du registre manque après l'union ;
  - les projets npm à entrées git ou https hors registre refusés avant npm (npm-chalk, npm-fecha et npm-positif passent
    d'admis à refusés), jusqu'à une mesure du `prepare` git ;
  - un refus si un optionnel est sauté pour `engines`.
- **DN2** : « Remettre la forme (Recommandé) ». closure relit le cache de npm par `integrity`, contrôle contre le verrou, et
  écrit `deps/npm` à plat comme aujourd'hui. Rien ne change pour la 06, `closure env`, `closure inject`, la façade,
  l'oracle ou le SBOM.
- **Encore ouverts** :
  - DN3 (`.npmrc` du projet) ;
  - DN4, devenue la question du refus des entrées git et https hors registre, à revoir après NB-S2 et NB-U ;
  - NB-P, NB-E, NB-K, NB-H, NB-D, NB-S, NB-S3, NB-S4, la copie des espaces de travail et NB-X, à mesurer pour (a') avant le
    code.

## Prédictions NB-P, NB-P2, NB-E, NB-D et NB-H (`banc/npm_parents.sh`, écrites à 2026-12-07T15:47:23Z, avant lancement)

Méthode corrigée pour NB-P : le `--registry` de la ligne de commande l'emporte sur celui d'un `.npmrc`. Un `registry=` dans
le parent ne montrerait donc rien. Le canari est une clé que closure ne pose pas, `@canari:registry`. Ce qui est lu se relève
par `npm config list`, qui nomme le préfixe local et le fichier de projet chargé.

| N° | Prédiction |
|---|---|
| NB-P sans `--prefix` | préfixe local = le parent ; projet lu : `parent/.npmrc`, canari présent. `npm ci` part de la racine du parent, qui n'a pas de verrou : code non nul |
| NB-P avec `--prefix` | préfixe local = la copie ; aucun fichier de projet lu ; `npm ci` : code 0 |
| NB-P2 (sortie dans les sources, `workspaces: ["**"]`) | sans `--prefix`, le projet devient la racine, et son `.npmrc` est lu ; avec `--prefix`, rien n'est lu |
| NB-E | variables passées : `git = "/canari/git"` vient de la couche `env`, alors que `registry` reste celui de la ligne de commande. Sous `env -i` : `git` par défaut, pas de couche `env` |
| NB-D | npm suit la redirection vers le n° 2 : code 0, une redirection, l'archive demandée au n° 2, 563 trouvées par `integrity` |
| NB-H | vrai registre : le journal de npm ne nomme que `registry.npmjs.org` ; code 0 |

## Mesures NB-P, NB-P2, NB-E, NB-D et NB-H (2026-12-07T15:48:22Z à 15:48:44Z, `banc/npm_parents.sh` sur `bab95949`, journal `resultats/npm-parents-1.txt`)

Les fichiers de réglages chargés sont relevés dans le journal de npm (lignes `config load:file:`), car `npm config list`
refuse de tourner en mode espaces de travail.

| N° | Prédit | Mesuré |
|---|---|---|
| NB-P sans `--prefix` | parent pris pour racine, son `.npmrc` lu ; `npm ci` en échec | **conforme** : `config list` échoue en `ENOWORKSPACES` ; le journal charge `parent/.npmrc` (le canari), pour `config` comme pour `ci` ; `npm ci` : code 1, `EUSAGE` (pas de verrou à la racine du parent) |
| NB-P avec `--prefix` | la copie, aucun fichier de projet | **conforme** : préfixe local = la copie ; seul `copie/.npmrc` est cherché, et il est absent ; `npm ci` code 0 |
| NB-P2 (`workspaces: ["**"]`, copie sous `sortie/.closure-npm/`) | sans `--prefix`, le projet devient la racine | **non conforme** : préfixe local = la copie, même sans `--prefix`. `**` n'a pas couvert un chemin qui passe par un dossier caché. La copie de closure sous un dossier caché protège donc par construction. Le cas d'un dossier visible est mesuré à part (NB-P2b) |
| NB-E | `git` de la couche `env`, puis rien sous `env -i` | **conforme** : `git = "/canari/git"` et une couche `env` quand les variables passent ; `git = "git"` et aucune couche sous `env -i`. `registry` reste celui de la ligne de commande dans les deux cas |
| NB-D | redirection suivie | **conforme** : code 0, 2 redirections au n° 1, 2 demandes d'`acorn` au n° 2, 563 archives trouvées par `integrity`. Écart nommé, comme pour go et yarn |
| NB-H | le seul `registry.npmjs.org` | **conforme** : 483 demandes, toutes à `https://registry.npmjs.org` ; 15 connexions 443 vers 13 adresses IPv4 ; aucun autre port que 443, 53 et 0 |

### Prédiction NB-P2b (`banc/npm_parents2.sh`, avant lancement)

Même projet (`workspaces: ["**"]`, `.npmrc` canari), copie sous `sortie/closure-npm/copie`, sans dossier caché.
- Sans `--prefix` : le journal charge `src/.npmrc`.
- Avec `--prefix` : seul `copie/.npmrc` est cherché.

## Mesure NB-P2b (2026-12-07T15:49:27Z, `banc/npm_parents2.sh` sur `b1d302e2`, journal `resultats/npm-parents2-1.txt`)

**Conforme**.
- **Sans `--prefix`** : `config list` échoue en `ENOWORKSPACES`, et le journal charge `src/.npmrc`, le canari du projet.
- **Avec `--prefix`** : seul `copie/.npmrc` est cherché.

Quand la sortie est dans les sources sous un dossier visible, le projet devient la racine. C'est le cas YP6 de yarn. Le
dossier caché de NB-P2 n'est qu'une protection de fait. **`--prefix` est donc exigé**, et un témoin du code le vérifiera.

## Prédictions NB-S, NB-S2, NB-S3 et NB-S4 (`banc/npm_canaris.sh`, avant lancement)

Paquets de banc fabriqués, servis par le registre de banc. Chaque canari est un `touch` d'un fichier du dossier des canaris.
- `canari-dep` : `preinstall`, `install` et `postinstall`.
- `canari-gyp` : un `binding.gyp`, sans script.
- `canari-git` : dépôt git de banc, avec un `prepare`.
- Le projet a les quatre scripts à la racine et dans un espace de travail `pkgs/ws`.

| N° | Cas | Prédiction |
|---|---|---|
| NB-S | copie de closure (scripts retirés de la racine et de l'espace de travail) et `--ignore-scripts` | code 0, aucun canari |
| NB-S3 | scripts gardés, `--ignore-scripts` | aucun canari |
| NB-S (témoin) | scripts gardés, sans `--ignore-scripts` | canaris de `canari-dep` (3), de la racine (4) et de l'espace de travail (4) |
| NB-S4 | `canari-gyp` seul, `--ignore-scripts` | aucune exécution de `node-gyp` |
| NB-S4 (témoin) | même chose, sans `--ignore-scripts` | `node-gyp` lancé (`npm ci` peut échouer ensuite, faute de chaîne de compilation) |
| NB-S2 | `canari-git` seul, `--ignore-scripts` | **canari `prepare` déclenché**, et `git` exécuté. C'est le point dur qui justifie le refus des entrées git |

## Mesures NB-S, NB-S2, NB-S3 et NB-S4 (2026-12-07T15:50:28Z à 15:50:32Z, `banc/npm_canaris.sh` sur `5585d8d7`, journal `resultats/npm-canaris-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-S (copie de closure) | code 0, aucun canari | **conforme** : code 0, aucun canari, une seule exécution (node) |
| NB-S3 (scripts gardés, `--ignore-scripts`) | aucun canari | **non conforme** : le canari **`ws-prepare`** se déclenche. Le journal de npm porte `run ws@1.0.0 prepare pkgs/ws`. Sous `npm ci --ignore-scripts`, npm 10.9.4 lance donc le `prepare` d'un espace de travail. Ni la racine ni la dépendance ne lancent rien |
| NB-S (témoin, sans protection) | 11 canaris | **conforme** : les 3 de `canari-dep`, les 4 de la racine et les 4 de l'espace de travail ; 11 `sh` et 11 `touch` |
| NB-S4 (`binding.gyp`, `--ignore-scripts`) | pas de `node-gyp` | **conforme** : code 0, node seul |
| NB-S4 (témoin) | `node-gyp` lancé | **conforme** : `sh -c node-gyp rebuild` est lancé, puis l'enrobage `node-gyp` de npm. Il échoue faute de `node` dans le `PATH` (code 127) : la compilation n'a pas eu lieu, mais l'exécution a été tentée |
| NB-S2 (dépendance git à `prepare`, `--ignore-scripts`) | canari déclenché, git lancé | **conforme** : canari `git-prepare`, 13 `git`, un second node (le `npm install` du clone), `git-submodule`, `sed`, `gettext` |

**Ce qui en découle** :
- **Le retrait des scripts de chaque `package.json` de la copie (racine et espaces de travail) n'est pas un doublon de
  `--ignore-scripts`.** C'est la seule protection contre le `prepare` des espaces de travail (NB-S3). Les deux restent.
  Le témoin du code est NB-S3.
- **Le refus des entrées git avant npm est justifié par mesure** (NB-S2), et plus seulement par la lecture de pacote. DN4
  pour git est donc tranchée par DN1 : refus.
- **Relevé hors prédiction, `sh` des scripts** : pour lancer un script, npm cherche `sh` dans le `node_modules/.bin` de
  chaque dossier parent, jusqu'à `/`, avant `/usr/bin/sh` (strace de NB-S3). Un `node_modules/.bin/sh` dans un parent serait
  donc exécuté **si un script tournait**. Sous la copie de closure, aucun script ne tourne (NB-S). C'est une raison de plus
  de garder les deux protections.

## NB-K et NB-X : où ils se placent

- **NB-K (clés d'un `.npmrc` du projet)** : la copie n'a pas de `.npmrc`, et `--prefix` empêche d'en lire un dans un parent
  (NB-P et NB-P2b : seul `copie/.npmrc` est cherché, et il est absent). Aucune clé du projet n'est donc lue au
  téléchargement. Une mesure clé par clé ne montrerait que npm sans les protections, et elle n'est pas faite. DN3 ne porte
  donc que sur un point : ignorer le `.npmrc` du projet, comme Hermeto, ou le refuser selon une liste blanche.
- **NB-X (vrai Nexus)** : closure forme déjà, pour npm, l'adresse `<mandataire>/<chemin du registre>` (`hermeto/proxy.go`:25).
  npm sous (a') demande `<registre>/<nom>/-/<fichier>` en gardant le chemin du mandataire (NB-PF). Les captures du Nexus
  (`nexus-captures.sha256`) devraient donc servir les demandes de npm, si la forme des noms à portée est la même. Ce sera
  une prédiction du rejeu, au banc `konflux_mandataire.sh`, avec une recapture si elle tombe, comme pour yarn (B4).

## Relecture du conseiller après les canaris, et prédictions avant mesure

### Ce qui n'est pas encore tranché

- **Git** : le refus n'est pas « tranché par DN1 ». La question disait « jusqu'à une mesure ». NB-S2 en fait un refus
  durable, et c'est au propriétaire de le confirmer. Il y a un coût que DN1 ne nommait pas : Hermeto télécharge les
  dépendances git de npm (`resolver.py`:103-104), donc la façade refuserait des projets que Hermeto accepte.
  - Voie non mesurée (N) : dans la copie, pointer les entrées git vers les archives que closure a déjà faites, comme
    `closure inject` le fait pour la construction.
- **https hors registre** : NB-U n'a pas tourné. Il est mesuré ci-dessous.
- **Autres hôtes de registre sous mandataire** : aujourd'hui, closure envoie les entrées `registry.yarnpkg.com` d'un verrou
  npm au mandataire npm (`hermeto/proxy.go`:25). npm, lui, contourne le mandataire pour ces entrées (NB-M). C'est un recul
  d'un comportement validé, sauf si `--replace-registry-host=always` le corrige. La condition de `reify.js`:844-845 accepte
  cette valeur. Ce réglage n'est sûr que tant que les entrées https hors registre sont refusées, car `always` les
  redirigerait aussi. La règle de l'union, dans le code, couvrira les trois hôtes que le lecteur classe comme registre
  (`jsRegistries` : `registry.npmjs.org`, `registry.yarnpkg.com`, `npm.jsr.io`).
- **DN3** : l'option « ignorer » ne vaut que si un verrou fait avec une clé du `.npmrc` du projet passe sans elle. Cas
  connu : `legacy-peer-deps=true`.

### Prédictions NB-RH, NB-U, NB-L et NB-I (`banc/npm_reglages.sh`, avant lancement)

| N° | Mesure | Prédiction |
|---|---|---|
| NB-RH0 | `acorn` résolu sur `registry.yarnpkg.com`, `--registry` du banc avec `prefixe/`, sans `replace-registry-host` | `acorn` est demandé à `registry.yarnpkg.com` (journal de npm) |
| NB-RH | même chose, `--replace-registry-host=always` | toutes les demandes au banc sous `/prefixe/`, `acorn` compris ; aucune connexion hors de la boucle |
| NB-U0 | `acorn` résolu sur une URL https hors registre (registre de banc n° 2, `/autre/acorn-8.15.0.tgz`), sans `always` | npm va la chercher au n° 2 : code 0 |
| NB-U | même chose, avec `always` | la demande part au n° 1 sous `/prefixe/autre/…`, qui répond 404 : code non nul |
| NB-L | projet `react@17.0.2` et `react-dom@18.2.0` (pair incompatible), verrou écrit par `npm install --package-lock-only --legacy-peer-deps` (vrai registre, aucune archive), puis `npm ci --ignore-scripts` dans une copie sans `.npmrc` | **échec `ERESOLVE`** ; avec `--legacy-peer-deps` en ligne de commande : code 0 |
| NB-I | npm-cache, `NODE_ENV=production`, sans `--include` | moins de 563 archives (les dépendances de développement sont omises) |
| NB-I2 | même chose, avec `--include=dev --include=optional --include=peer` | 563 archives, comme NB-C |

Encore N après cette mesure : un verrou `lockfileVersion` 2, et un vrai projet à espaces de travail dont toutes les
entrées viennent du registre. Le seul cas réel à espaces de travail est refusé (entrées git), et le support repose sur un
verrou écrit à la main (NB-S).

## Mesures NB-RH, NB-U, NB-L et NB-I (2026-12-07T15:54:40Z à 15:55:21Z, `banc/npm_reglages.sh` sur `f90c1b83`, journal `resultats/npm-reglages-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-RH0 | `acorn` demandé à `registry.yarnpkg.com` | **conforme** : `GET 200 https://registry.yarnpkg.com/acorn/…`, une connexion hors de la boucle, 594 demandes au banc |
| NB-RH | tout sous `/prefixe/`, rien hors de la boucle | **conforme** : 595 demandes, toutes sous `/prefixe/`, `acorn` compris ; aucune connexion hors de la boucle |
| NB-U0 | l'URL hors registre est jointe directement (n° 2) | **conforme** : `acorn` au n° 2, code 0 |
| NB-U | redirigée vers le n° 1 sous `/prefixe/autre/…`, 404, code non nul | **mécanisme conforme, issue non conforme par défaut du banc** : la demande part bien au n° 1 sous `/prefixe/autre/acorn-8.15.0.tgz`. Mais le banc avait recopié l'archive sous `reg/autre/`, pour que le n° 2 puisse la servir, et le n° 1 la sert donc aussi (200, code 0). Avec `always`, une URL hors registre est bien envoyée au registre |
| NB-L | sans la clé : `ERESOLVE` ; avec `--legacy-peer-deps` : code 0 | **conforme** : verrou de 6 entrées ; sans la clé, code 1, `ERESOLVE` ; avec, code 0 et 6 archives |
| NB-I | `NODE_ENV=production` sans `--include` : moins de 563 | **conforme** : 44 archives (51 demandes) |
| NB-I2 | avec `--include=dev --include=optional --include=peer` : 563 | **conforme** : 563 |

**Ce qui en découle** :
- **Sous mandataire**, `--replace-registry-host=always` garde le comportement validé : les entrées des autres hôtes de
  registre passent par le mandataire. Ce réglage n'est sûr que si les entrées https hors registre sont refusées avant npm,
  ce que DN1 prévoit déjà. Sans mandataire, le réglage par défaut suffit, car chaque hôte de registre est joint
  directement, comme aujourd'hui.
- **DN3** : « ignorer le `.npmrc` du projet » ferait refuser, en `ERESOLVE`, un projet dont le verrou dépend de
  `legacy-peer-deps=true`, alors qu'il passe aujourd'hui. Une troisième voie existe : closure lit dans le `.npmrc` du projet
  une courte liste de clés qui n'exécutent rien, et les passe en ligne de commande.
- **`--include=dev --include=optional --include=peer`** sera fixé, quel que soit `NODE_ENV`.

## Relecture du conseiller : deux mesures avant les questions, et prédictions

- **`npm.jsr.io` sous mandataire** : aujourd'hui, une entrée `npm.jsr.io` d'un verrou npm ne passe pas par le mandataire.
  `registryUses` de `hermeto/proxy.go`:25 ne connaît pour npm que `registry.npmjs.org` et `registry.yarnpkg.com`, et l'entrée
  est jointe directement. Sous `always`, elle partirait au mandataire npm. Proposé : refuser les entrées `npm.jsr.io` quand
  un mandataire npm est donné, et nommer ce changement.
- **Archives locales pour git et https** (section 2.2 du cadrage, sur le modèle de la réécriture de Hermeto pour la
  construction, `resolver.py`:163-226) :
  - closure garde le clonage et l'empaquetage des entrées git, et le téléchargement des entrées https, comme aujourd'hui ;
  - dans la copie, le `resolved` de ces entrées devient l'archive locale en `file://`, et l'`integrity` d'une entrée git est
    retirée ;
  - leur spec devient `""` dans les `package.json` et dans les dépendances du verrou ;
  - npm ne voit alors que des hôtes de registre et des fichiers locaux.

### Prédictions NB-LOC et NB-LP (`banc/npm_local.sh`, avant lancement)

| N° | Mesure | Prédiction |
|---|---|---|
| NB-LOC | `canari-dep` (registre), `canari-git` (empaqueté depuis le dépôt de banc, `prepare` gardé) et `canari-https` (`preinstall` canari) en `file://` ; copie de closure et `--ignore-scripts` | code 0, aucun canari, aucune exécution de `git` |
| NB-LOC-always | même chose avec `--replace-registry-host=always` | même résultat : `file://` n'a pas d'hôte à remplacer |
| NB-LOC (témoin) | même chose sans `--ignore-scripts` | canaris de `canari-dep` (3) et `https-preinstall`, **pas** `git-prepare`, car un paquet installé depuis une archive ne lance pas `prepare` |
| NB-LP | npm-setup-node (3 entrées `peer`), `npm ci --legacy-peer-deps`, vrai registre | code 0, 453 archives au cache, comme sans l'option (NB-C) |

## Mesures NB-LOC et NB-LP (2026-12-07T15:58:43Z à 15:58:50Z, `banc/npm_local.sh` sur `03bae7e6`, journal `resultats/npm-local-1.txt`)

| N° | Prédit | Mesuré |
|---|---|---|
| NB-LOC | code 0, aucun canari, pas de `git` | **conforme** : code 0 ; `canari-dep`, `canari-git` et `canari-https` installés ; aucun canari ; aucun `git` |
| NB-LOC-always | même résultat | **non conforme** : code 1, `E404`. Sous `always`, npm réécrit **aussi** les `file://` : `https://127.0.0.1:18481/prefixe` + le chemin du fichier local. C'est le `reify.js`:844-847 lu plus haut, puisque `always` ne regarde pas l'hôte |
| NB-LOC (témoin) | canaris de `canari-dep` (3) et `https-preinstall`, pas `git-prepare` | **conforme** : les 4 canaris prévus, pas de `git-prepare`, pas de `git` |
| NB-LP | 453 archives, code 0 | **conforme** : code 0 ; 453, égales à Hermeto ; les mêmes 21 absentes. `node_modules` a 478 entrées au lieu de 475 : l'arbre extrait change, pas le cache |

**Ce qui en découle** :
- **Les archives locales gardent les projets à entrées git et https.** npm n'exécute rien de ces paquets, et ne lance pas
  git. C'est la voie de la section 2.2. npm-chalk, npm-fecha et npm-positif peuvent rester admis.
- **Mais `always` et les archives locales sont incompatibles.** Sous un mandataire, il reste deux voies pour les entrées
  `registry.yarnpkg.com` :
  - dans la copie, réécrire leur hôte en `registry.npmjs.org`, que le remplacement par défaut envoie au mandataire. Le chemin
    est le même, et npm contrôle l'`integrity` du verrou. Ce n'est pas mesuré (N) ;
  - ou les refuser sous mandataire.
- **`--legacy-peer-deps` toujours passé** : sur npm-setup-node, il ne change pas le cache. Il permettrait d'ignorer le
  `.npmrc` du projet sans faire refuser un verrou fait sous cette clé (NB-L). Ce n'est mesuré que sur ce cas et sur NB-L.

## Lectures avant les questions (relecture du conseiller)

- **`always` est écarté** : il réécrit les `file://` (NB-LOC-always).
- **Ce que closure écrit aujourd'hui pour une entrée git npm** :
  - un dépôt nu en tar, `deps/git/<nom>-<commit>.git.tar` (`git.go`:73-170 ; npm-chalk : `chalk-chalk-f399cd0….git.tar`) ;
  - ce n'est **pas** une archive que npm installe depuis `file://`. Les archives locales demandent donc une **étape
    nouvelle** : closure empaquette le commit en `.tgz` sous `package/`, comme Hermeto le fait de son clone ;
  - les entrées https sont déjà gardées telles quelles, sous `deps/npm-url/<16 hex>/<fichier>` : l'archive d'origine sert
    directement en `file://`.
- **Hôte sans règle sous mandataire, aujourd'hui** (`network/proxy.go`:280-306) :
  - l'adresse est d'abord contrôlée contre la liste d'hôtes, puis jointe directement si son hôte n'a pas de règle ;
  - `npm.jsr.io`, qui est dans la liste, est donc joint directement, et un hôte hors liste est refusé ;
  - si npm téléchargeait lui-même les entrées https, il joindrait n'importe quel hôte, ce qui est un élargissement. Garder
    le téléchargement de closure et l'archive en `file://` garde la portée d'aujourd'hui.
- **Réseau sans `always`** :
  - sous mandataire, closure réécrirait dans la copie l'hôte `registry.yarnpkg.com` en `registry.npmjs.org`, que le
    remplacement par défaut envoie au mandataire. Le chemin est le même, et npm contrôle l'`integrity` du verrou ;
  - chaque moitié est mesurée (NB-PF (a), NB-LOC), mais leur combinaison est une prédiction du rejeu ;
  - `npm.jsr.io` reste joint directement, comme aujourd'hui ;
  - la règle de l'union couvre les trois hôtes de registre et exclut les entrées servies en local.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T16:05:44Z)

- **Entrées git** : « Archives locales (Recommandé) ». closure garde le clonage, crochets coupés. Il empaquette le commit en
  `.tgz` sous `package/` (étape nouvelle), et npm l'installe depuis `file://` dans la copie. closure réécrit le verrou et les
  `package.json` de la copie, sur le modèle de Hermeto (spec vidée, `integrity` retirée pour git). Le refus « jusqu'à une
  mesure » de DN1 est levé pour git. npm-chalk, npm-fecha et npm-positif restent admis, et ces vrais cas seront mesurés
  avant le code.
- **Entrées https hors registre** : « npm les télécharge ». Ce n'était **pas** l'option recommandée. npm les joint
  lui-même (NB-U0), sans liste d'hôtes ni mandataire. L'écart de portée était nommé dans la question, et il sera nommé
  dans l'état en vigueur. Restent N, à mesurer avant le code :
  - une entrée https sans `integrity` : ce que fait npm, et comment closure la retrouve au cache, puisque la recherche par
    `integrity` ne peut pas la trouver ;
  - les 2 entrées https de npm-chalk, par npm ;
  - sous mandataire, ces entrées partent directement, car seul `registry.npmjs.org` est remplacé.
- **DN3** : « Ignorer + legacy-peer-deps (Recommandé) ». Aucune clé du `.npmrc` du projet n'est lue au téléchargement, et
  closure passe toujours `--legacy-peer-deps`. Un témoin à `.npmrc` canari sera ajouté.
- **Réseau** : « Je valide (Recommandé) ».
  - Autorité : magasin système.
  - Registre : le mandataire du type npm, sinon `registry.npmjs.org`. `--cache` n'est pas lu.
  - Écarts nommés : npm contourne la liste d'hôtes et suit les redirections.
  - Sous mandataire, `registry.yarnpkg.com` est réécrit en `registry.npmjs.org` dans la copie (combinaison à vérifier au
    rejeu). `npm.jsr.io` reste joint directement.

**Prochaines étapes, avant le code** :
1. les vrais cas npm-chalk, npm-fecha et npm-positif, avec les archives git locales et les entrées https par npm ;
2. une entrée https sans `integrity` ;
3. puis la conception du code, les changements du banc et les prédictions du rejeu.

## Exigence du propriétaire : mandataires par langage (relevé `date -u` : 2026-12-07T16:44:38Z)

- **Demande** : « il faudra aussi gérer dans notre outil de pouvoir mettre (comme hermeto) des proxy pour les langages.
  Exemples : HERMETO_NPM__PROXY_URL, HERMETO_GO_MOD__PROXY_URL ».
- **État lu** : c'est déjà en vigueur depuis le 04/12 (décisions « Les honorer » puis « Oui, le mandataire » ; phases 1 et 2,
  [verdicts-mandataire.md](verdicts-mandataire.md) et [verdicts-mandataire-2.md](verdicts-mandataire-2.md)), dans la façade
  Hermeto (`closure hermeto …`, ou le binaire nommé `hermeto`) :
  - `HERMETO_<TYPE>__PROXY_URL` et `<type>.proxy_url` de `--config-file`, la variable l'emportant sur le fichier, comme chez
    Hermeto (`fermeture/internal/hermeto/config.go`:26-36 et 132-171) ;
  - pour les sept types qui ont un mandataire chez Hermeto : gomod, npm, pnpm, yarn 2+, pip, cargo et bundler
    (`hermeto/proxy.go`:24-32). yarn 1 n'en a pas, comme chez Hermeto ;
  - https seul, sans identifiants dans l'URL. `PROXY_LOGIN` et `PROXY_PASSWORD` sont refusés, car konflux-build-cli ne les
    envoie jamais ;
  - aucun repli sur le registre : une demande de **closure** vers un hôte de registre part au mandataire, et nulle part
    ailleurs. Pour les vrais binaires, des écarts sont déjà nommés : go et npm suivent les redirections, même hors du
    préfixe du mandataire ; npm joint directement les entrées https hors registre (« npm les télécharge ») et `npm.jsr.io`
    (décisions de 16:05:44Z).
- **Nom de la variable Go** : chez Hermeto, la section s'appelle `gomod`, donc la variable est `HERMETO_GOMOD__PROXY_URL`.
  Mesure faite à 16:44:31Z sur closure construit depuis `d0e20f08` (source sans `go.mod`, arrêt avant tout réseau) :
  - avec `HERMETO_GO_MOD__PROXY_URL` : `WARNING HERMETO_GO_MOD__PROXY_URL: unknown package manager, ignored (as Hermeto)`,
    et aucun mandataire n'est utilisé ;
  - avec `HERMETO_GOMOD__PROXY_URL` : `INFO registry proxy for gomod (gomod): https://nexus.example.org/repository/go-proxy/`.

  Mesure faite à 16:47:35Z sur Hermeto 0.64.0 (source git à origine `file://` locale, `go.mod` sans dépendance, journal
  [resultats/mandataire-noms-1.txt](resultats/mandataire-noms-1.txt)) :
  - avec `HERMETO_GO_MOD__PROXY_URL` : code 0, **aucun avertissement**, et
    `Using registry proxy https://proxy.golang.org,direct` ;
  - avec `HERMETO_GOMOD__PROXY_URL` : `Using registry proxy https://nexus.example.org/repository/go-proxy/`.

  **Conséquence** : sous le nom `GO_MOD`, aucun mandataire n'est utilisé, et go joint `proxy.golang.org` directement, chez
  Hermeto comme chez closure. closure le signale par un `WARNING`, Hermeto ne dit rien.
- **Pour ce chapitre** : le vrai npm garde le mandataire du type npm (`--registry`, décision « Réseau » de 16:05:44Z). Le
  témoin de banc `konflux_mandataire.sh` (cas npm) reste à tenir au rejeu (NB-X). Le mandataire n'est donc pas perdu
  quand npm télécharge à la place de closure, comme pour gomod (`GOPROXY`) et yarn 2+ (`npmRegistryServer`).
- **Ce qui n'est pas couvert aujourd'hui** (lu, non tranché) :
  - la ligne de commande propre `closure fetch`, hors façade, n'a aucune option de mandataire. Elle joint les registres par
    défaut (`cmd/closure/fetch.go`:67-100) ;
  - les identifiants de mandataire ;
  - les types sans mandataire chez Hermeto.

## Lectures avant les vrais cas (relevé `date -u` : 2026-12-07T16:50:01Z)

- **Cas** (`~/.cache/supply-chain-argo-l3/fermetures/reel/git/`, verrous v3) :
  - npm-chalk : chalk et is-interactive en git **sans** `integrity`, minimist et ms en https **avec** `integrity`, 7 du
    registre, espace de travail `foo` ;
  - npm-fecha : `fecha-4.2.0` (alias) en git **avec** `integrity`, 2 du registre ;
  - npm-positif : is-positive deux fois (1.0.0 à la racine, 2.0.0 sous `foo/node_modules`) et npm-without-deps
    (`integration-tests.git#npm/without-deps`, commit `b7dacdbf`), tous en git, espace de travail `foo`, rien du registre.
- **Archives git de closure** : `nous/deps/git/<hôte>-<dépôt>-<commit>.git.tar` existent pour les 6 entrées git. Ce sont
  des dépôts nus en tar. Le banc part d'eux, sans recloner.
- **Hermeto** :
  - pour une entrée git, Hermeto clone, puis met tout l'arbre de travail **avec `.git`** dans un `.tgz` sous `app/`
    (`hermeto/core/scm.py`:305-344, appelé par `javascript/js_utils.py`:158 et `npm/resolver.py`:103). `tarfile` y garde
    les dates des fichiers, donc ses octets changent d'une fois à l'autre ;
  - une entrée https **sans** `integrity` est refusée (`MissingChecksum`, `npm/resolver.py`:121).
- **closure aujourd'hui, entrée https sans `integrity`** : le lecteur l'admet (`lockfiles/npm.go`:214-221). Le cœur la
  refuse ensuite (« no strong digest verified (none) », `digest.go`:135-140), sauf si un complément revu lui donne une
  empreinte, par son adresse (`closure.go`:193-205). `closure propose` n'en propose pas pour une entrée npm à URL
  (« no known registry for this entry », `propose.go`:92-94). Le complément est donc écrit à la main.

### Recette d'empaquetage fixée pour le banc (étape nouvelle)

Pour une entrée git :
1. le tar du dépôt nu est déballé dans un dossier jetable ;
2. puis : `git -c core.hooksPath=/dev/null --git-dir=<nu> archive --format=tar --prefix=package/ <commit> | gzip -n -9`,
   avec `env -i`, un `HOME` neuf, `GIT_CONFIG_NOSYSTEM=1` et `/usr/bin/git`.

Ce que ça implique :
- ni `.git` ni les sous-modules dans l'archive ;
- les dates sont celles du commit, et `gzip -n` n'écrit ni nom ni date. Les octets doivent donc être stables d'une fois à
  l'autre (mesuré : deux empaquetages par entrée) ;
- `git archive` applique `export-ignore` et `export-subst` du `.gitattributes` **de l'arbre**. Le banc compte les entrées
  qui en ont un ;
- le code fera son propre tar en Go : ses octets différeront de ceux du banc. Le banc mesure que npm accepte la forme,
  pas des octets à reproduire.

## Prédictions NB-V, NB-VM et NB-VW (`banc/npm_vrais.sh`, écrites à 2026-12-07T16:50:01Z, avant lancement)

Réglages de (a'), plus `--legacy-peer-deps` (DN3). La copie suit le modèle « Archives locales » :
- `package.json` sans `scripts`, racine et espaces de travail ;
- chaque entrée git en `file://<archive>`, son `integrity` retirée ;
- sa spec vidée (`""`) dans les `package.json` et dans les dépendances du verrou (racine et espaces de travail) ;
- les entrées https restent telles quelles.

| Mesure | Ce qui est fait | Prédiction |
|---|---|---|
| NB-V0 | empaquetage des 6 entrées git, deux fois | les 2 archives de chaque entrée sont égales octet pour octet. Chaque archive a un `package/package.json` dont le nom et la version sont ceux du verrou |
| NB-V (chalk, fecha, positif) | `npm ci` sur la copie, vrai registre, sous `strace -f -e trace=connect,execve` | code 0 pour les trois. Aucune exécution de `git` ni de `sh`. `node_modules` a chaque entrée du verrou, et sa version est celle du verrou (les deux is-positive à leur chemin) |
| NB-V, hôtes | journal de npm et connexions | fecha : `registry.npmjs.org` seul. chalk : `registry.npmjs.org` et `github.com` (puis `codeload.github.com` par redirection). positif : aucune connexion 443 |
| NB-V, union | entrées du verrou retrouvées au cache par `integrity` (nouveau lecteur `banc/npm_vrais_lire.py`) | chaque entrée du registre et chaque entrée https (minimist, ms) y est. Les octets sont égaux à `nous/deps/npm` et `nous/deps/npm-url`. Les entrées git sont hors de la règle d'union (archives de closure) |
| NB-VM | chalk avec `--registry` sur le registre de banc (préfixe `/prefixe/`), sous strace | code 0. Les entrées du registre passent par le banc. minimist et ms partent directement vers GitHub (écart nommé « npm les télécharge »). Les `file://` sont lus sans erreur |
| NB-VW | une copie de npm-fecha dont l'entrée git est remplacée par une entrée https sans `integrity`, l'archive de NB-V0 servie par un second serveur de banc (autre port, hors registre) ; puis la même avec `integrity` en `sha256-…` juste (VW-sri) et fausse (VW-faux) | VW-faux : `EINTEGRITY`. VW-sri : code 0, archive au cache sous cette empreinte. Sans `integrity` : N. Deux issues possibles : npm l'installe et la met au cache sous une `integrity` qu'il calcule lui-même, ou npm la refuse. Le banc relève aussi l'entrée d'`index-v5` à la clé de l'URL |

**Si NB-VW montre que npm installe sans `integrity`** : le refus d'aujourd'hui doit tomber **avant** npm, comme chez
Hermeto, sauf avec un complément. Avec un complément, closure écrirait son empreinte en `integrity` dans le verrou de la
copie. npm la contrôlerait alors, et la règle d'union retrouverait l'archive par `integrity`. Cette voie est mesurée
dans NB-VW, avec une `integrity` en `sha256-…` (la forme du complément) : prédiction, npm l'accepte et met l'archive au
cache sous cette empreinte.

## Passage 1 de `banc/npm_vrais.sh` (2026-12-07T17:00:27Z à 17:00:35Z, sur `0d262e6a`, journal `resultats/npm-vrais-1.txt`)

**Deux défauts du banc, donc passage non concluant pour l'union et les versions installées** :
- `npmci` n'a pas passé `--include=dev --include=optional --include=peer`, qui fait partie de la commande retenue (NB-I2,
  section « Mesures NB-RH… ») ;
- le contrôle des versions installées est tombé sur une erreur de syntaxe Python (guillemets échappés dans du bash entre
  apostrophes). Il n'a rien mesuré.

Ce qui reste lisible, à confirmer au passage 2 :

| Mesure | Prédiction | Passage 1 |
|---|---|---|
| NB-V0 | archives stables, nom et version du verrou | **conforme** pour les 6 : deux empaquetages égaux, nom et version égaux à ceux du verrou, pas de `.git`. 4 archives ont un `.gitattributes` qui ne contient que `* text=auto` (et `eol=lf`) : ni `export-ignore` ni `export-subst` |
| NB-V, code et exécutions | code 0, ni `git` ni `sh` | **conforme** : code 0 pour les trois, `node` seul exécuté |
| NB-V, hôtes | fecha : registre seul ; chalk : registre et GitHub ; positif : aucune connexion | **conforme** : fecha `registry.npmjs.org` seul ; chalk `registry.npmjs.org` et `codeload.github.com` (le journal de npm ne garde que l'adresse finale, 2 adresses jointes) ; positif 0 connexion |
| NB-V, union | registre et https trouvés au cache par `integrity` | fecha **conforme** (2 sur 2, octets égaux). chalk : 6 sur 9, octets égaux. **Absentes** : `jsonfile`, `graceful-fs` et `universalify`, les 3 entrées `peer` du verrou. À refaire avec `--include` |
| NB-VM | registre par le banc, https en direct, `file://` lus | **conforme** : code 0 ; 4 archives servies par le banc, 0 404 ; `codeload.github.com` joint en direct (2 archives) ; mêmes 3 entrées `peer` absentes |
| NB-VW | VW-faux `EINTEGRITY` ; VW-sri au cache sous l'empreinte ; sans : N | VW-faux **conforme** (`EINTEGRITY`, 2 demandes). VW-sri **conforme** : code 0, `sha256-…` gardée au verrou de `node_modules`, index à la clé de l'URL avec cette empreinte. **Sans `integrity`** : npm installe (code 0), calcule une `sha512` et met l'archive au cache à la clé `make-fetch-happen:request-cache:<URL>` |

### Prédictions du passage 2 (écrites à 2026-12-07T17:01:14Z, avant lancement)

- **NB-V corrigé**, avec les `--include` et `--legacy-peer-deps` : les trois `peer` de chalk restent **absentes**.
  `--legacy-peer-deps` fait sauter les dépendances `peer`, quel que soit `--include` (lecture d'Arborist, non mesurée : N).
  Le contrôle des versions donne 0 écart pour les trois cas.
- **NB-V-sl** : chalk avec les `--include`, **sans** `--legacy-peer-deps`. Code 0, et les 9 entrées https sont toutes au
  cache.
- Le reste reproduit le passage 1.

Si la première prédiction se vérifie, DN3 (`--legacy-peer-deps` toujours) fait refuser tout verrou qui a une entrée
`peer`, par la règle d'union. Cette conséquence ne figurait pas dans la question de DN3. Elle reviendra au propriétaire.

## Passage 2 de `banc/npm_vrais.sh` (2026-12-07T17:01:37Z à 17:01:46Z, sur `e3f92d01`, journal `resultats/npm-vrais-2.txt`)

| Mesure | Prédiction | Passage 2 |
|---|---|---|
| NB-V0 | archives stables | **conforme**, et les sommes sont égales à celles du passage 1 (même hôte, autre lancement) |
| NB-V corrigé, chalk | 3 `peer` absentes malgré `--include=peer` | **conforme** : code 0 ; 8 entrées à leur version, 3 non installées (`graceful-fs`, `jsonfile`, `universalify`) ; 6 sur 9 au cache, octets égaux à `nous/deps` |
| NB-V corrigé, fecha et positif | 0 écart | **conforme** : 3 sur 3 à leur version pour chacun (les deux is-positive à leur chemin) ; fecha 2 sur 2 au cache |
| NB-V-sl | sans `--legacy-peer-deps` : 9 sur 9 | **conforme** : code 0 ; 11 entrées à leur version ; 9 sur 9 au cache, octets égaux à `nous/deps` |
| NB-VM, NB-VW, hôtes, exécutions | comme le passage 1 | **conformes**, mêmes résultats |

### Ce qui en découle (relevé `date -u` : 2026-12-07T17:02:06Z)

- **Archives git locales** : la forme est acceptée par npm sur les trois vrais cas. Rien n'est exécuté, et les versions
  installées sont celles du verrou. Le refus « jusqu'à une mesure » est levé par la mesure.
- **Entrées https par npm** : minimist et ms viennent de `codeload.github.com`, en direct même avec un registre de banc. Le
  contrôle par `integrity` et les octets égaux à `nous/deps/npm-url` sont tenus.
- **Entrée https sans `integrity`** : npm l'installe sans rien contrôler. Il calcule une `sha512` et range l'archive à la
  clé `make-fetch-happen:request-cache:<URL>`. Le refus d'aujourd'hui (cœur de closure, et Hermeto `MissingChecksum`)
  doit donc tomber **avant** npm. Avec un complément revu, closure écrit son empreinte en `integrity` dans le verrou de la
  copie. npm la contrôle (VW-faux : `EINTEGRITY`) et la garde (VW-sri), et la règle d'union retrouve l'archive par cette
  empreinte. C'est la règle d'aujourd'hui, appliquée plus tôt (choix de session, à confirmer).
- **DN3 et les entrées `peer`** : `--legacy-peer-deps` fait sauter les entrées `peer` du verrou, même avec
  `--include=peer`. La règle d'union refuse alors npm-chalk, qui passe aujourd'hui. NB-LP ne l'avait pas montré (453
  archives avec et sans l'option). **Correction (relecture du conseiller)** : la phrase écrite ici d'abord (« aussi
  demandées par d'autres paquets ») n'était pas mesurée. Le fait lu : les 3 `peer` de npm-setup-node (`@emnapi/*`) sont
  demandées en `peerDependencies` par `@napi-rs/wasm-runtime`, et en `dependencies` par
  `@unrs/resolver-binding-wasm32-wasi` (entrée de plateforme `wasm32`, sautée). Pourquoi npm les garde sous l'option n'est
  pas établi (N). Une formule « tout verrou qui a une entrée `peer` » serait donc fausse : la portée se mesure par cas.
  DN3 a été choisi sans connaître cette conséquence. La décision revient au propriétaire.

## Prédictions NB-PR : entrées `peer` et `--legacy-peer-deps` (`banc/npm_pairs.sh`, écrites à 2026-12-07T17:04:41Z, avant lancement)

Vrai registre, commande de (a') avec les `--include`.

**Cas** :
- C1 : npm-chalk, en copie « Archives locales ». Ses `peerDependencies` sont à la racine ;
- C2 : `react-dom@18.2.0` seul, verrou normal. `react` y est le `peer` d'un paquet installé ;
- C3 : le même projet, verrou écrit sous `--legacy-peer-deps` ;
- C4 : `react@17.0.2` et `react-dom@18.2.0`, pair incompatible, verrou écrit sous `--legacy-peer-deps` (NB-L).

Les verrous de C2 à C4 sont écrits par `npm install --package-lock-only` (dispositif du banc).

**Options** :
- O1 : jamais `--legacy-peer-deps` ;
- O2 : toujours (DN3 actuel) ;
- O3 : sans, puis avec dans le même cache si le premier lancement échoue.

La voie « clé lue dans le `.npmrc` du projet » se déduit de O1 et O2. C3 et C4 sont des projets qui portent cette clé ;
C1 et C2 n'en ont pas.

| Cas | O1 | O2 | O3 |
|---|---|---|---|
| C1 | code 0, 9 sur 9 (déjà mesuré, NB-V-sl) | code 0, 6 sur 9 (NB-V) | comme O1 |
| C2 | code 0, toutes les entrées | code 0, `react` absent du cache (comme chalk) : N | comme O1 |
| C3 | `react` n'est pas au verrou. Échec (N : `ERESOLVE` ou verrou désaccordé) | code 0, toutes les entrées | échec, puis code 0 et toutes les entrées |
| C4 | `ERESOLVE` (NB-L) | code 0, toutes les entrées (NB-L) | `ERESOLVE`, puis code 0 et toutes les entrées |

`--force` n'est pas mesuré : il change trop de contrôles à la fois.

## Mesures NB-PR (2026-12-07T17:05:21Z à 17:05:32Z, `banc/npm_pairs.sh` sur `2c4a80e3`, journal `resultats/npm-pairs-1.txt`)

**Verrous écrits** :
- C2 : 5 entrées, `react@18.3.1` en `peer` ;
- C3 : 4 entrées, sans `react` ;
- C4 : 6 entrées, avec `react@17.0.2`.

| Cas | O1 (jamais) | O2 (toujours, DN3) | O3 (sans, puis avec) |
|---|---|---|---|
| C1 chalk, `peer` de la racine | code 0, 9 sur 9 | code 0, **6 sur 9** | code 0, 9 sur 9 |
| C2 `peer` d'un paquet installé | code 0, 5 sur 5 | code 0, **5 sur 5** | code 0, 5 sur 5 |
| C3 verrou sous l'option | **`EUSAGE`** (« Missing: react@18.3.1 from lock file ») | code 0, 4 sur 4 | `EUSAGE`, puis code 0, 4 sur 4 |
| C4 pair incompatible | **`ERESOLVE`** | code 0, 6 sur 6 | `ERESOLVE`, puis code 0, 6 sur 6 |

**Verdicts** :
- C1, C3, C4 et O3 : **conformes**.
- C2 sous O2 : **non conforme**. `react` y est au cache. Sur ces cas, l'option ne fait sauter que les `peerDependencies`
  **de la racine** (C1), pas le `peer` d'une dépendance (C2).
  Les `peerDependencies` d'un espace de travail ne sont pas mesurées (N). C2 éclaire le N de NB-LP sans le lever : les
  `@emnapi/*` de npm-setup-node sont, elles aussi, le `peer` d'un paquet installé.
- C3 sous O1 échoue en `EUSAGE`, et non en `ERESOLVE`. Le déclencheur de O3 doit donc couvrir deux codes, dont un
  générique (`EUSAGE` sert aussi à d'autres erreurs d'usage).

**Prix de chaque voie, mesuré sur ces cas** :
- **O1 (jamais)** : refuse un projet dont le verrou a été écrit sous `legacy-peer-deps`, en `EUSAGE` ou `ERESOLVE` (C3,
  C4). Ces projets passent aujourd'hui.
- **O2 (toujours, DN3 actuel)** : refuse, par la règle d'union, un projet qui a des `peerDependencies` à la racine (C1).
  Ce projet passe aujourd'hui.
- **Clé lue dans le `.npmrc` du projet** : O1 pour C1 et C2, O2 pour C3 et C4, donc tous passent, à condition que le
  `.npmrc` porte bien la clé. Prix : elle revient sur « aucune clé du `.npmrc` n'est lue », choisi à 16:05:44Z. Une seule
  clé serait lue, qui n'exécute rien.
- **O3 (sans, puis avec)** : tous les cas passent, et rien n'est lu du projet. Prix : deux lancements quand le premier
  échoue. Le déclencheur porte sur `ERESOLVE` et `EUSAGE`. Le premier lancement laisse au cache ce qu'il a déjà pris,
  qui ne sert pas à l'union (lecture par `integrity` du verrou). Un projet en échec pour une autre raison échoue deux fois.

## Lecture : identifiants du mandataire chez Hermeto (relevé `date -u` : 2026-12-07T17:05:59Z)

Hermeto 0.64.0 lit `proxy_login` et `proxy_password` pour npm. Il en fait un en-tête d'authentification de base vers le
mandataire (`javascript/npm/resolver.py`:88-92). `proxy_login` apparaît aussi dans les modules de bundler, yarn, pip,
gomod, pnpm et cargo (recherche par nom, non lue en détail).
closure les refuse, parce que konflux-build-cli ne les envoie jamais. Sur ce point, closure ne fait donc **pas** comme
Hermeto. Avec le vrai npm, des identifiants passeraient par le `userconfig` de la copie (N).

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T17:43:03Z)

- **DN3 révisé** : « Sans, puis avec (Recommandé) », c'est-à-dire O3. Il remplace « Ignorer + legacy-peer-deps »
  (16:05:44Z) :
  - aucune clé du `.npmrc` du projet n'est lue ;
  - `npm ci` est lancé sans `--legacy-peer-deps`, puis relancé avec, dans le même cache, si npm échoue en `ERESOLVE` ou
    `EUSAGE` ;
  - la règle d'union reste le juge final.

  À prévoir dans la conception :
  - la voie prise est journalisée ;
  - le second lancement est décidé une fois pour toutes, et non triplet par triplet ;
  - un témoin de rejeu : un verrou désaccordé hors pairs, refusé aux deux lancements.
- **https sans `integrity`** : « Je confirme (Recommandé) ». Refus avant npm, comme Hermeto (`MissingChecksum`). Avec
  un complément revu, son empreinte est écrite en `integrity` dans le verrou de la copie, et npm la contrôle.
- **Authentification du Nexus** : « Oui, il en faut ». Le refus de `PROXY_LOGIN` et `PROXY_PASSWORD` ne tient donc plus.
  closure devra les prendre en charge, comme Hermeto, pour les types où Hermeto les lit. Pour npm, cela touche ce
  chapitre : le vrai npm doit recevoir les identifiants sans qu'ils paraissent dans la ligne de commande ni dans les
  journaux. À lire et mesurer avant le code :
  - la forme exacte chez Hermeto, type par type ;
  - le passage au vrai npm (`userconfig` de la copie, droits 0600, effacé après) ;
  - le passage à go (`GOPROXY` avec identifiants, ou `.netrc`) et à yarn 2+ (`npmAuthIdent`).
- **Mandataire sur `closure fetch`** : « Oui, l'ajouter ». La ligne de commande propre lira aussi les mandataires par
  type. La forme (mêmes variables `HERMETO_*` ou option à elle) est à cadrer.

**Ordre proposé** : finir le chapitre npm avec les identifiants du mandataire npm, puisque le vrai npm doit les recevoir.
Ensuite, un petit chapitre « mandataires » : identifiants pour gomod, yarn 2+ et les types du client de closure (pip,
cargo, bundler, pnpm), et mandataires dans `closure fetch`.

## Identifiants du mandataire npm : lectures et prédictions NB-ID (écrites à 2026-12-07T17:57:54Z, avant lancement)

### Lectures

- **Hermeto 0.64.0** :
  - `proxy_login` et `proxy_password` (`SecretStr`) sont lus du fichier ou de `HERMETO_<TYPE>__PROXY_LOGIN` et
    `__PROXY_PASSWORD` (`core/config.py`:105-138) ;
  - l'un ne va pas sans l'autre, et les deux exigent `proxy_url` (`InvalidInput`) ;
  - pour npm, ils deviennent un en-tête `Authorization: Basic` envoyé au mandataire pour les seules entrées du registre
    (`javascript/npm/resolver.py`:88-92 et 110-115).
- **npm 10.9.4** (`npm-registry-fetch/lib/auth.js`:8-112) :
  - l'authentification est cherchée par l'URL de la demande, sous les clés `//<hôte>[:port]/<chemin>/:_auth`,
    `:_authToken` ou `:username` avec `:_password`, en remontant le chemin ;
  - sans clé trouvée, npm prend celle du registre si l'hôte et le port sont ceux du registre (`sameHost`).
- **Redirections** (`make-fetch-happen/lib/fetch.js`:64-68) : npm ne retire `Authorization` que si le **nom d'hôte**
  change. Un autre port ou un autre chemin du même nom garde l'en-tête.
- **Forme retenue pour le banc** : une ligne `//<hôte>:<port>/<chemin du mandataire>:_auth=<base64 de login:mot de passe>`
  dans le `userconfig` de la copie, en droits 0600. Elle donne le même en-tête `Basic` que Hermeto, et rien ne passe en
  ligne de commande. Un identifiant contenant `:` ne peut pas s'écrire en `Basic` : closure devra le refuser.

### Prédictions (`banc/npm_auth.sh`, npm-fecha, registre de banc qui exige l'en-tête, identifiants canaris du banc)

| Mesure | Ce qui est fait | Prédiction |
|---|---|---|
| ID0 | aucun identifiant | code 1, `E401` ; le banc journalise un 401 sans en-tête |
| ID1 | identifiants justes | code 0 ; 2 archives servies, en-tête juste |
| ID2 | mot de passe faux | code 1, `E401` ; en-tête faux journalisé |
| ID3 | le registre redirige une archive vers `127.0.0.1`, autre port, hors du préfixe | code 0. Le second serveur **reçoit l'en-tête** (même nom d'hôte, `fetch.js`:64-68). Écart à nommer : les identifiants peuvent sortir du préfixe du mandataire, sur le même hôte |
| ID4 | redirection vers `127.0.0.2` | le troisième serveur reçoit la demande **sans** en-tête |
| ID5 | entrée https hors registre sur `127.0.0.1`, autre port, identifiants posés | le second serveur reçoit la demande sans en-tête (pas de clé, `sameHost` faux) |
| fuite | chaque canari (identifiant, mot de passe, base64) cherché dans tout le dossier de travail, hors `userconfig` et fichier du banc | aucun fichier : ni journal de npm, ni `_logs`, ni cache, ni verrou de `node_modules` |

## Mesures NB-ID (2026-12-07T17:58:59Z à 17:59:02Z, `banc/npm_auth.sh` sur `36cc2b38`, journal `resultats/npm-auth-1.txt`)

| Mesure | Prédiction | Mesure |
|---|---|---|
| ID0 | `E401`, 401 sans en-tête | **conforme** : code 1, `E401`, 2 réponses 401 sans en-tête |
| ID1 | code 0, en-tête juste | **conforme** : code 0, 2 archives servies avec l'en-tête juste |
| ID2 | `E401`, en-tête faux | **conforme** : code 1, `E401`, 2 réponses 401 avec l'en-tête faux |
| ID3 | même nom d'hôte, autre port, hors préfixe : en-tête renvoyé | **conforme** : le second serveur reçoit `fecha-4.2.3` **avec** l'en-tête |
| ID4 | autre nom d'hôte : sans en-tête | **conforme** : le troisième serveur reçoit `fecha-4.2.2` sans en-tête |
| ID5 | https hors registre, même nom d'hôte, autre port : sans en-tête | **conforme** : `fecha-git.tgz` reçu sans en-tête ; les 2 archives du registre avec l'en-tête juste |
| fuite | aucun fichier hors `userconfig` | **conforme** : ni l'identifiant, ni les mots de passe, ni les deux base64 n'apparaissent ailleurs (journal de npm, `_logs`, cache, `node_modules`, verrous) |

Le mot « yarn » dans le journal du banc vient de son étiquette « User-Agent autre que closure ». Il ne dit rien de npm.

**Ce qui en découle** :
- **Forme pour le code** : une ligne `//<hôte>[:port]/<chemin du mandataire>:_auth=<base64 de login:mot de passe>`,
  écrite dans le `userconfig` de la copie en droits 0600, puis effacée après npm. Ni la ligne de commande ni les journaux
  ne portent les identifiants. Règles reprises de Hermeto :
  - login et mot de passe vont ensemble ;
  - les deux exigent le mandataire du type ;
  - un login contenant `:` est refusé (forme `Basic`).
- **Écart à nommer** (ID3) : sur une redirection, npm renvoie les identifiants à tout port et tout chemin du **même nom
  d'hôte** que le mandataire, y compris hors de son préfixe. Il les retire pour un autre nom d'hôte (ID4). Cet écart
  s'ajoute à « npm suit les redirections », déjà nommé. closure ne peut pas l'empêcher sans se substituer à npm.
- **Entrées https hors registre** : npm n'y envoie pas les identifiants (ID5), comme Hermeto, qui ne les envoie qu'au
  mandataire pour les entrées du registre.

## Conception du code (à sec, écrite à 2026-12-07T18:31:28Z, avant relecture du conseiller)

Modèle : yarn 2+ (`closure/yarn.go`, `yarnDownloads`) et gomod (`FindGo`, environnement vidé). Portée : le type `npm`
seul. yarn 1 et pnpm gardent le client de closure.

### 1. Qui télécharge quoi

- **npm télécharge** les entrées du registre (`Source == "registry"`, hôte de `jsRegistries`) et les entrées https
  hors registre. closure ne les télécharge plus.
- **closure** garde le reste :
  - le clonage des entrées git (`deps/git/*.git.tar`, inchangé) ;
  - les entrées locales et les liens ;
  - les entrées incluses (`inBundle`).
- Dans `launch`, ces entrées npm passent par la seule règle du complément, comme `IsYarnRegistry` :
  - une entrée sans empreinte forte et sans complément est refusée (`NoDigest`) **avant** npm ;
  - avec un complément, son empreinte est fusionnée et l'entrée revient sans téléchargement.

  Nouvelle fonction `IsNpmByNpm(e)`.

### 2. Déroulé par paquet npm : `npmDownloads(src, packages, o)`, après `launch` et avant le mélange des résultats

1. **Porte** : si une entrée du paquet est déjà refusée (complément manquant, git en échec), npm ne tourne pas. Toutes ses
   entrées npm sont laissées de côté, comme `leaveOut` de yarn.
2. **Copie** dans `<sortie>/.tmp-npm/<n>/copie` :
   - `package.json` de la racine et de chaque espace de travail du verrou, `scripts` retirés (`StripScripts`, NB-S3) ;
   - le verrou (`package-lock.json`, ou `npm-shrinkwrap.json` s'il est le verrou lu) ;
   - aucun `.npmrc`, rien d'autre.
3. **Entrées git** : pour chacune, closure déballe son `deps/git/<…>.git.tar` dans un dossier jetable, puis lance
   `git archive --format=tar --prefix=package/ <commit>`. Ce lancement passe par le git de `DefaultGit()`, crochets
   coupés, environnement vidé et `GIT_CONFIG_NOSYSTEM=1`. Le tar est compressé en Go (`gzip`, sans nom ni date).
   L'archive va dans `.tmp-npm/<n>/locales/`. Le verrou de la copie reçoit `resolved: file://<archive>`, sans
   `integrity`. La spec est vidée (`""`) dans les `package.json` de la copie et dans les dépendances du verrou (racine et
   espaces de travail).
4. **Entrées https** :
   - avec une `integrity` au verrou, elles restent telles quelles ;
   - avec un complément, closure écrit son empreinte en `integrity` (forme SRI, par exemple `sha256-<base64>`).
5. **Registre** :
   - le mandataire du type npm (`o.NpmRegistry`), sinon `https://registry.npmjs.org/` ;
   - sous mandataire, l'hôte `registry.yarnpkg.com` des `resolved` de la copie est réécrit en `registry.npmjs.org` (même
     chemin) ;
   - `npm.jsr.io` reste joint en direct.
6. **Réglages de npm** :
   - un `userconfig` en 0600 dans `.tmp-npm/<n>`. Il est vide sans identifiants. Avec des identifiants, il porte une
     ligne `//<hôte>[:port]/<chemin du mandataire>:_auth=<base64>` (NB-ID) ;
   - un `globalconfig` vide, `--cache` neuf dans `.tmp-npm/<n>/cache`, `--prefix` sur la copie ;
   - `--registry`, `--update-notifier=false`, `--ignore-scripts`, `--no-audit`, `--no-fund` ;
   - `--include=dev --include=optional --include=peer`.
7. **Environnement** : `HOME` neuf, `NODE_USE_SYSTEM_CA=1`, et le `SSL_CERT_FILE` de l'appelant s'il est posé. Rien
   d'autre (`npm_config_*`, `NODE_OPTIONS` et les mandataires HTTP de l'appelant sont coupés, NB-E).
8. **Binaire** : `FindNode()`, sur le modèle de `FindGo` : `node` trouvé dans le `PATH`, et refusé si son dernier lien ne
   s'appelle pas `node` (cale de mise). `npm-cli.js` est cherché à
   `<dossier de node>/../lib/node_modules/npm/bin/npm-cli.js`, ou donné par `CLOSURE_NPM_CLI` (chemin absolu, comme
   `CLOSURE_GIT`). On n'exécute jamais un script `npm` du `PATH`. `node npm-cli.js --version` tourne sous le même
   environnement, dans un dossier jetable (leçon de `go version`), et sa sortie va au journal.
9. **Triplets** (DN1) :
   - pour chaque entrée à `os`, `cpu` ou `libc`, closure choisit une valeur qui la satisfait : la première valeur
     positive de la liste ; pour une liste toute niée, la valeur de l'hôte si elle n'est pas niée, sinon refus ;
   - les triplets distincts sont lancés un par un, dans le même cache, et un seul lancement sans `--os` est fait si le
     verrou n'a aucune entrée de plateforme ;
   - un témoin unitaire couvre les listes à plusieurs valeurs et les listes niées ;
   - la règle d'union reste juge : un mauvais choix se voit en refus, jamais en perte.
10. **DN3 révisé (O3)** : le premier triplet tourne sans `--legacy-peer-deps`. S'il échoue en `ERESOLVE` ou `EUSAGE` (code
    lu dans la sortie de npm), il est relancé avec, et tous les triplets suivants le prennent. La voie prise va au
    journal. Tout autre échec refuse le paquet.
11. **Union et lecture du cache (DN2)** :
    - pour chaque entrée npm du registre ou https du verrou d'origine, closure calcule le chemin
      `_cacache/content-v2/<alg>/<xx>/<yy>/<reste>` de son `integrity` (la plus forte) ;
    - il lit les octets et les contrôle par `digest.Verify` contre les empreintes de l'entrée, comme aujourd'hui ;
    - il les écrit à la même place qu'aujourd'hui (`deps/npm/<plat>` ou `npm-url/<sha16>/<nom>`, code de `sources.go`
      `npm()` séparé en « obtenir » et « placer »). L'URL, la preuve et les purls de `closure.json` sont inchangés ;
    - si une seule entrée manque ou échoue, tout le paquet est refusé (tout ou rien).
12. **Nettoyage** : `.tmp-npm` est effacé en fin de paquet, `userconfig` compris, même en échec.

### 3. Façade, identifiants et ligne de commande

- **Façade** (`hermeto/fetch.go`) :
  - `opts.NpmRegistry` vient du mandataire de `registry.npmjs.org` (déjà calculé par `proxyPlan`) ;
  - `--cache` (`CLOSURE_CACHE`) n'est pas lu pour npm, ce qui est journalisé comme pour gomod et yarn 2+.
- **Identifiants** (`hermeto/config.go`) : `HERMETO_NPM__PROXY_LOGIN` et `__PROXY_PASSWORD`, ou `npm.proxy_login` et
  `npm.proxy_password` du fichier, sont désormais lus, pour **npm seulement** dans ce chapitre. Les règles de Hermeto
  s'appliquent :
  - login et mot de passe vont ensemble, et exigent le mandataire du type ;
  - un login avec `:` est refusé ;
  - les identifiants ne sont jamais journalisés ni écrits ailleurs que dans le `userconfig` 0600.

  Les autres types restent refusés jusqu'au chapitre « mandataires ».
- **`closure fetch`** : sans mandataire ni identifiants dans ce chapitre (chapitre « mandataires »). npm joint
  `registry.npmjs.org`, et `--cache` n'est pas lu pour npm.
- **Sans changement** : `closure env`, `closure inject`, `deps/npm` à plat, SBOM, oracle.

### 4. Écarts nommés (à l'état en vigueur)

- npm contourne la liste d'hôtes et suit les redirections.
- Les entrées https hors registre sont jointes en direct, même sous mandataire.
- Sur une redirection vers le même nom d'hôte, les identifiants sont renvoyés (NB-ID ID3).
- Un optionnel sauté pour `engines` fait refuser.
- Les archives git locales n'ont ni `.git` ni sous-modules, et `.gitattributes` est appliqué (`export-ignore` et
  `export-subst`).
- O3 relance sur `EUSAGE`, code générique.

### 5. Changements du banc et témoins à ajouter

- **Unitaires** : triplets (listes multiples et niées), forme de la ligne `_auth`, refus du login à `:`, chemin
  `content-v2` depuis une SRI, copie (scripts retirés, aucun `.npmrc`), réécriture git et yarnpkg dans la copie.
- **Banc** :
  - **git** : `diff_fermetures.py` et `hors_reseau_git.py`, famille git (npm-chalk, npm-fecha et npm-positif repassent
    d'« admis » à « admis par npm », avec les mêmes `deps/git`) ;
  - **réglages** : témoin `config load:file` (un seul fichier lu : le `userconfig` de closure) ; `.npmrc` canari dans
    les sources et dans un parent de la sortie, non lu ; NB-S3 (un `prepare` d'espace de travail ne tourne pas) ;
  - **pairs et sans `integrity`** : témoins NB-PR (C1 passe, C3 et C4 passent au second lancement, un verrou désaccordé
    hors pairs est refusé aux deux lancements) ; https sans `integrity` refusée sans que npm tourne, et admise avec un
    complément ;
  - **identifiants** : sur le registre de banc qui exige l'en-tête, aucune fuite dans la sortie ni dans les journaux.
- **Mandataire réel** : NB-X au banc `konflux_mandataire.sh`, avec Nexus.

### 6. Prédictions du rejeu (à détailler avant le lancement)

- npm-cache et npm-setup-node : `deps/npm` égal octet pour octet à celui d'avant (584 et 474 fichiers), `closure.json`
  égal à l'heure près.
- npm-chalk, npm-fecha et npm-positif : `deps/git` et `deps/npm` égaux à avant ; chalk passe au premier lancement (O1).
- Mandataire Nexus (NB-X) : les archives de npm arrivent au journal du Nexus sous le chemin du mandataire.
- Le reste du rejeu est inchangé.

## Relecture du conseiller sur la conception, et prédictions NB-V2 et NB-SW (écrites à 2026-12-07T18:35:39Z, avant lancement)

Points relevés, traités plus bas, après la mesure :
- lecture du cache par chemin calculé, non mesurée ;
- identifiants d'un type non demandé ;
- verrous v2 et `npm-shrinkwrap.json`, jamais mesurés ;
- plage de versions, droits et nettoyage du dossier, encodage `Basic`, relance sur `EUSAGE` ;
- triplets dépendants de l'hôte, `file://` à encoder, chemin de `npm-cli.js`.

**NB-V2 et NB-SW** (`banc/npm_v2.sh`) : la copie « Archives locales » de npm-fecha, dont seule la section `packages` est
réécrite, sous trois formes de verrou :
- V2 : `lockfileVersion` 2, avec une section héritée `dependencies` qui garde l'URL git d'origine ;
- SW : le verrou v3 renommé `npm-shrinkwrap.json` ;
- SW2 : la forme V2 renommée.

**Prédiction pour les trois** :
- code 0, et `git` n'est pas exécuté : npm 10 lit `packages` et non la section héritée ;
- `fecha-4.2.0` est installé en 4.2.0 ;
- les 2 entrées du registre sont au cache.

## Mesures NB-V2 et NB-SW (2026-12-07T18:35:39Z à 18:35:42Z, `banc/npm_v2.sh` sur `474a5907`, journal `resultats/npm-v2-1.txt`)

| Cas | Mesure |
|---|---|
| V2 | **conforme** : code 0, `node` seul exécuté (aucun `git` malgré l'URL git de la section héritée), versions justes, 2 sur 2 au cache |
| SW | **conforme**, mêmes résultats |
| SW2 | **conforme**, mêmes résultats |

npm 10.9.4 lit `packages` et laisse la section héritée. Il suffit donc de réécrire `packages`. La section héritée est gardée
telle quelle dans la copie, et le verrou reste dans sa forme et son nom.

## Amendements de la conception (relevé `date -u` : 2026-12-07T18:35:59Z)

- **Lecture du cache (§2.11)** : closure hache chaque fichier de `content-v2` (sha512, sha384, sha256, sha1), comme le
  lecteur du banc, seule méthode mesurée. Il retrouve ensuite chaque entrée par une empreinte de son `integrity`. On ne
  calcule pas de chemin.
- **Identifiants (§3)** : ils ne sont refusés que pour un type **demandé** autre que npm. Ceux d'un type non demandé
  sont ignorés, comme son mandataire (`proxy.go`:15). Encodage repris de Hermeto (`aiohttp.encode_basic_auth`) :
  `base64(utf-8("login:mot de passe"))`, login à `:` refusé.
- **Canal en service** : konflux-build-cli ne transmet aucun identifiant (`cadrage-mandataire.md`:9-13). Le canal de
  notre plateforme est à choisir par le propriétaire.
- **Verrous** : `lockfileVersion` 2 et `npm-shrinkwrap.json` sont admis (NB-V2, NB-SW). Seule `packages` est réécrite.
- **Versions** : npm de majeure 10 et node de majeure 22, les seules mesurées. Toute autre version est refusée avant
  npm, et nommée.
- **Dossier de travail** : `<sortie>/.tmp-npm` en 0700, et `userconfig` en 0600. L'effacement en fin de paquet n'a pas
  lieu sur un signal (SIGINT, SIGTERM, SIGKILL) : écart nommé. Témoin de rejeu : `strace -f -e execve -s 4096` de
  closure, sans canari dans aucun argument.
- **Relance O3** : les lignes `Missing:` et `Invalid:` du premier échec vont au journal. Témoin de rejeu : une copie
  désaccordée par closure (simulée), refusée net aux deux lancements.
- **Triplets** : une liste toute niée prend la première valeur non niée d'un ordre fixe (`linux`, `x64`, `glibc`, puis
  les autres par ordre alphabétique), et non la valeur de l'hôte. Limite nommée : un optionnel de plateforme dont une
  dépendance exige un autre champ peut manquer à tous les passages, d'où un refus.
- **`file://`** : le chemin de l'archive est encodé (`common.Quote`, comme `inject.go`). Témoin unitaire avec une
  espace, `#` et `%`.
- **`FindNode`** : `npm-cli.js` est cherché à partir du binaire **résolu** (`EvalSymlinks`), sous
  `../lib/node_modules/npm/bin/npm-cli.js`.

## Décisions du propriétaire (relevé `date -u` juste après les réponses : 2026-12-07T19:03:10Z)

- **Choix de session de la conception** : « Je valide (Recommandé) ». Les quatre choix sont validés :
  - une entrée refusée avant npm fait refuser tout le paquet, et npm ne tourne pas ;
  - les identifiants sont pris en charge pour npm seul dans ce chapitre ;
  - `npm-cli.js` est cherché à côté du `node` résolu, ou donné par `CLOSURE_NPM_CLI` ;
  - la copie est sous `<sortie>/.tmp-npm` en 0700, effacée après, mais pas sur un signal.
- **Canal des identifiants en service** : « Les deux ». closure accepte les variables
  `HERMETO_NPM__PROXY_LOGIN` et `__PROXY_PASSWORD` comme les clés `npm.proxy_login` et `npm.proxy_password` de
  `--config-file`, la variable l'emportant, comme chez Hermeto. La plateforme choisira au branchement.

**Suite** : le code, puis les témoins et changements du banc (section 5), les prédictions détaillées du rejeu, et le
rejeu complet.

## Code (relevé `date -u` : 2026-12-07T19:56:37Z)

- **Fichiers** :
  - `fermeture/internal/closure/npm.go` (nouveau) : `IsNpmByNpm`, `FindNode`, `NpmEnviron`, `NpmAuthLine`,
    `NpmTriplets`, `NpmArgs`, `NpmSRI`, la copie (`makeNpmCopy`, `emptySpecs`), `npmGitArchive`, `npmCache`,
    `npmDownloads` et `runNpm` ;
  - `closure.go` (`one` : règle du complément seule pour ces entrées) ;
  - `fetch.go` (options `NpmRegistry` et `NpmAuth`, appel et mélange des résultats) ;
  - `sources.go` (`npmPlace` séparé de `npm`) ;
  - `lockfiles/npm.go` (`JSURL` exporté) ;
  - façade : `hermeto/config.go` (`environCredentials`, `npmCredentials`), `cli.go` et `fetch.go` ;
  - `cmd/closure/fetch.go` (cache non lu pour npm).
- **Écart de conception corrigé en codant** : un paquet refusé gardait ses composants hors du SBOM, comme `leaveOut` de
  yarn 2+. Ses entrées y restent désormais, refusées avec la raison du paquet, comme les refus par entrée d'avant.
- **Tests** : `npm_test.go` couvre les triplets (multiples, niés, tous niés, illisible), la ligne `_auth`, la SRI, les
  specs git, la copie (fichiers, scripts, `.npmrc` absent, specs vidées) et `file://` encodé. `hermeto_test.go` couvre
  les règles des identifiants. `TestFetchNpmCleanAndTampered` est réécrit sur un npm simulé (`testNpmRunner`) : une
  archive altérée fait refuser tout le paquet. `go test ./...` et `go vet ./...` passent.
- **Essai réel** (`diff_fermetures.py`, node du banc en tête du `PATH` pour npm ; journaux `resultats/npm-essai-1.txt`
  et `-2.txt`) :
  - npm-setup-node, npm-cache et npm-fecha sont égaux à l'oracle au premier passage : `deps/`, `closure.json` octet
    pour octet, `bom.json` hors ajouts ;
  - npm-chalk et npm-positif refusaient (`unexpected URL: 'foo'`) : la boucle de réécriture lisait le `resolved` d'un
    lien d'espace de travail. Corrigé (liens sautés, comme le lecteur), puis égaux à l'oracle au second passage.

### Corrections après relecture du conseiller sur le code

- **Entrées incluses** (`inBundle`) : `IsNpmByNpm` les prenait (registre, sans adresse). La règle d'union aurait refusé
  tout paquet qui en a. Elles en sont exclues (motif `Embedded`, adresse vide), avec deux cas au test unitaire.
- **Specs** : la règle exacte de Hermeto (`_should_replace_dependency`, `resolver.py`:163-172) s'applique à **tous** les
  paquets du verrou, `node_modules` compris, et aux `package.json` de la copie. Elle vide toute spec qui a un schéma autre
  que `file:` et `npm:`, ou un `/`. Cela couvre une dépendance git d'un paquet installé.
- **`npm --version`** : il reçoit les mêmes réglages que `ci` (`--prefix`, `--cache`, `--registry`), pour ne lire aucun
  `.npmrc` d'un parent (NB-P).
- **Adresses** : le client de closure refusait une URL qui n'était pas en https, qui portait un identifiant ou un autre port
  que 443. Ce refus est gardé avant npm (`NpmURLCheck`), sans la liste d'hôtes (décision « npm les télécharge »).
- **Journal** : le compte des archives git était faux quand un même nom a deux versions.
- **Essai** des 5 cas, après ces corrections (`resultats/npm-essai-3.txt`) : 5 égaux sur 5 à l'oracle.

## Adaptations du banc et prédictions des témoins NB-T (écrites à 2026-12-07T20:05:54Z, avant lancement)

**Adaptations, après relecture du conseiller** :
- `rejeu_final.sh` met le node du banc en tête du `PATH`, comme le go de closure ; `temoins.py`, `temoins_suite.py` et
  `diff_fermetures.py` en héritent ;
- `c2_backends.sh` donne ce node à la façade seule ;
- `kbc` (`mandataire_commun.sh`) et `konflux_e2e.sh` l'avaient déjà ;
- `konflux_temoins.sh` : commentaire du témoin `proxy-identifiant`. Il reste refusé, mais par « Proxy password must be set »,
  comme chez Hermeto ;
- `fermeture/README.md` est mis à jour ;
- code : npm ne tourne pas pour un paquet qui n'a rien à lui faire télécharger (git et entrées locales seulement, ou
  `file:` comme le témoin `npm-injecte`).

**Témoins NB-T** (`banc/npm_temoins.sh`, identifiants canaris du banc) :

| Témoin | Prédiction |
|---|---|
| T1 façade, mandataire qui exige l'en-tête, identifiants justes | code 0 ; 2 archives servies avec l'en-tête juste ; 2 sur 2 égales à `nous/deps/npm` ; aucun canari dans la sortie, le journal ni les arguments des processus ; aucun `.tmp-npm` restant |
| T1b mot de passe faux | code non nul, refus ; aucun canari nulle part (la raison reprend la fin de la sortie de npm) |
| T2 `registry.yarnpkg.com` sous mandataire | code 0 ; demandes au mandataire avec l'en-tête ; 2 entrées réécrites |
| T3 O3, vrai registre | C3 et C4 : code 0, une relance. Désaccord hors pairs : refus (`EUSAGE` aux deux lancements), ou refus du lecteur avant npm (N) |
| T4 https sans `integrity` sur 127.0.0.1:443 | sans complément : refus, aucune demande ; complément juste : code 0, 1 fichier `npm-url/` ; complément faux : refus (`EINTEGRITY`) |
| T5 faux npm 9.9.9 | refus « only npm 10 » |
| T6 `resolved` en `http://` | refus avant npm (« URL not https ») |
| T7 entrée incluse | code 0 ; seule l'archive de `canari-bundle` est écrite |
| T8 canaris (scripts, `.npmrc` du projet, sortie dans les sources) | code 0 par le mandataire ; aucun canari créé ; aucune connexion au port 9 ; le `.npmrc` du projet n'est jamais ouvert |

## Mesures des témoins NB-T (passage 2 : 2026-12-07T20:08Z environ, `banc/npm_temoins.sh`, journal `resultats/npm-temoins-2.txt` ; passage 1 : `npm-temoins-1.txt`)

Toutes les prédictions sont tenues aux deux passages. Seuls deux points ont changé entre les passages : le témoin T8, rendu
explicite, et la raison d'un refus, nettoyée. Détail :

| Témoin | Mesure |
|---|---|
| T1 | **conforme** : code 0 ; 2 réponses 200 avec l'en-tête juste ; 2 sur 2 égales à `nous/deps/npm` ; aucun canari dans la sortie, le journal ni les arguments des processus (`strace -s 4096`) ; aucun `.tmp-npm` restant |
| T1b | **conforme** : code 5 ; 2 réponses 401 ; refus « E401 » ; aucun canari nulle part |
| T2 | **conforme** : code 0 ; 2 archives par le mandataire ; 2 entrées `registry.yarnpkg.com` réécrites |
| T3 | **conforme** : C3 passe après `EUSAGE` (`Missing: react@18.3.1`), C4 après `ERESOLVE`. Le désaccord hors pairs est refusé aux deux lancements (`EUSAGE`, `Missing: scheduler@0.23.2`) ; le lecteur ne l'avait pas refusé avant npm |
| T4 | **conforme** : sans complément, refus « no digest in the lockfile » sans aucune demande ; complément juste, code 0 et 1 fichier `npm-url/` ; complément faux, refus par npm (2 demandes) |
| T5 | **conforme** : refus « only npm 10 » |
| T6 | **conforme** : refus « URL not https » avant npm, puis le paquet |
| T7 | **conforme** : code 0, seule `npm/canari-bundle-1.0.0.tgz` est écrite |
| T8 | **conforme** : code 0 ; aucun canari créé ; aucune connexion au port 9. npm lit les `userconfig` et `globalconfig` de closure. Il tente `<npm>/npmrc` et le `.npmrc` de ses `--prefix` (`.tmp-npm/0/work` et `.tmp-npm/0/src`), tous absents. Il ne tente jamais le `.npmrc` du projet |

**Correction faite entre les passages** : la raison d'un refus par npm citait le journal daté de npm sous `.tmp-npm`.
Elle n'est donc pas stable d'un lancement à l'autre (relevé du conseiller). La ligne du journal est retirée, et le dossier de
travail s'écrit `<tmp>` (`npmOutput`, témoin unitaire). Au passage 2, `closure.json` ne contient plus `.tmp-npm`.

**Branchement** : `npm_temoins.sh` est ajouté à `rejeu_final.sh`, après `konflux_mandataire.sh`. Relevé à 2026-12-07T20:07:59Z.

**Incident** : le commit `1decffba` a laissé `rejeu_final.sh` invalide. L'apostrophe finale de `grep -E '^T[0-9]'` avait été
avalée par la chaîne Python qui faisait la retouche. La vérification `bash -n` a bien signalé l'erreur, mais le commit
était enchaîné sans condition sur elle. C'est corrigé au commit suivant, `bash -n` passe. À retenir : enchaîner le commit
sur le code de `bash -n`.

## Prédictions du rejeu 30 (écrites à 2026-12-07T20:09:26Z, avant lancement)

`temoins.py` est adapté (deux témoins npm rejugés, docstring). Il est essayé hors rejeu sur le binaire courant : tous
tenus (`resultats/npm-temoins-py-essai.txt`).

| Partie du rejeu | Prédiction |
|---|---|
| tests go | 17 paquets ok |
| `diff_fermetures.py` | 43 cas égaux sur 43, dont les 5 cas npm téléchargés par npm |
| `temoins.py` | tous tenus. « archive npm modifiée » : l'oracle refuse, closure ne refuse rien. « integrity modifiée » : les deux refusent, et le refus de l'oracle est inclus dans celui de closure |
| `temoins_suite.py` | inchangé (N-npm-1 refusé des deux côtés ; E tgz-npm : `EINTEGRITY` à la construction) |
| `konflux_e2e.sh` (sample-app, web en npm) | prefetch et construction en code 0, les deux formats |
| `konflux_temoins.sh` | tous OK ; `proxy-identifiant` refusé par « Proxy password must be set » |
| `konflux_mandataire.sh`, cas npm (NB-X) | mesure en code 0 sous `unshare -rn`, archives servies par les captures du vrai Nexus ; X1 base = mesure hors marque. **N** : npm peut demander d'autres chemins que ceux capturés (noms à portée, en-têtes). Si c'est le cas, une recapture Nexus est nécessaire, et l'écart sera nommé. Le témoin `url-sources` reste refusé, mais par « URL not https on port 443 » (port du banc) au lieu de la liste d'hôtes |
| `c2_backends.sh` | même annotation qu'au rejeu 29, la façade ayant le node du banc |
| `npm_temoins.sh` | T1 à T8 conformes, comme hors rejeu |
| reste | identique au rejeu 29 |

## Après le rejeu 30 : recul corrigé et prédictions des témoins ajoutés (écrites à 2026-12-07T20:56:16Z, avant lancement)

Verdicts du rejeu 30 : [verdicts-npm-binaire.md](verdicts-npm-binaire.md).

**Recul trouvé par le conseiller** : le témoin `url-sources` ne passait que grâce au port du banc. Désormais, une entrée
https des sources sur l'origine du mandataire npm est refusée avant npm (`sameOrigin`), comme au chapitre mandataire.

| Témoin | Prédiction |
|---|---|
| T1 (complété) | aucun canari dans les arguments **ni l'environnement** des processus enfants de closure |
| T1c fichier seul | code 0, en-tête juste, aucun canari |
| T1c fichier faux, variable juste | code 0, en-tête juste (la variable l'emporte) |
| T9 origine du mandataire (443) | refus avant npm (« on the registry proxy's origin »), aucune demande à `/autre/` |
| T10 `bin` absent de la copie | code 0 (N : npm pourrait échouer sur le lien du `bin`) |
| autres | comme avant |

**Témoins complétés** (journal `resultats/npm-temoins-3.txt`) : toutes les prédictions sont tenues.
- T1 : aucun canari dans les 14 exécutions enfants (arguments et environnement).
- T1c : fichier seul, code 0 ; fichier faux et variable juste, code 0.
- T9 : refus avant npm, 0 demande.
- T10 : code 0.

**Prédictions du rejeu 31** (écrites avant lancement, sur `707a8b7c`) : tout comme au rejeu 30, plus T1c, T9 et T10
conformes dans `npm_temoins.txt`. Le témoin `url-sources` reste refusé par le port du banc, qui est contrôlé avant
l'origine.
