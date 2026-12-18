# Maven téléchargé par le vrai mvn : cadrage et prédictions, à sec

Écrit le 2026-12-14, à partir du relevé `date -u` de 15:42:39Z, **avant tout lancement de mvn** dans ce chapitre et avant tout
code.

- **Décision d'ouverture** : « Maven à sec (Reco.) », relevé `date -u` juste après la réponse : 2026-12-14T15:40:06Z. Les autres
  options étaient « uv à sec » et « Bilan et Q7 ».
- **Raison du choix** : Maven est le seul type de la façade Konflux (`x-maven`, [verdicts-konflux.md](verdicts-konflux.md),
  l. 39 et 51) que closure télécharge encore lui-même. `x-uv` est refusé par son nom dans la façade
  (`fermeture/internal/hermeto/input.go`:167).
- **Cadre général** : [cadrage-binaires-origine.md](cadrage-binaires-origine.md). Décisions du propriétaire : « Aussi au
  téléchargement », et pas de script de fetch exécuté par les binaires d'origine. Le tableau de sa section 3 date du 06/12 et
  reste à sec ; sa ligne Maven (« `mvn dependency:go-offline` (N) », point dur) est la seule base de ce cadrage.
- **Différence avec yarn 1, gomod et cargo** : Hermeto 0.64.0 **ne lance pas** mvn (section 1). Il n'y a donc pas de plancher
  de Hermeto : comme pour npm, pnpm, pip et bundler, le vrai binaire irait plus loin que Hermeto.

**N** veut dire « non mesuré ». Rien de ce qui suit n'est un résultat de mvn lancé.

## 1. Lectures préalables (non prédites)

### Hermeto 0.64.0 (`~/.cache/supply-chain-argo-l3/hermeto/src`, `hermeto/core/package_managers/maven/`, hors git)

- **Aucun lancement de mvn** : `main.py` (189 lignes) et `models.py` (172 lignes) n'appellent ni `run_cmd` ni `subprocess`
  (grep du 14/12, conforme à la section 2 du cadrage général).
- **Téléchargement par Hermeto** (`main.py`:129-143) : les fichiers du verrou par `async_download_files`, puis un `.pom` par
  `.jar`, dont l'adresse est fabriquée en remplaçant le nom du fichier (`main.py`:146-161).
- **Contrôle** (`main.py`:164-171) : seules les entrées du verrou sont comparées à leur empreinte. Les `.pom` fabriqués ne sont
  **pas** contrôlés.
- **Écritures en plus** : un fichier d'empreinte à côté de chaque fichier (`main.py`:174-181) et un `_remote.repositories` par
  dossier (`main.py`:184-189).
- **Environnement de construction** (`main.py`:23-48 et 69-71) : `MAVEN_ARGS=-s ${output_dir}/settings.xml`, avec un
  `settings.xml` hors ligne dont le dépôt local **est** `deps/maven`, un miroir `file://` de `deps/maven` pour tout
  (`mirrorOf *`) et `maven.test.skip=true`.
- **Mandataire** : aucune clé Maven dans `hermeto/core/config.py` (grep du 14/12 : `PipSettings`, `YarnSettings`,
  `GomodSettings`, `NpmSettings`… et rien pour Maven).

### closure aujourd'hui (code de la branche, `cadf84f8`)

- **Lecteur** (`fermeture/internal/lockfiles/others.go`:737-860) : `lockfile.json` de maven-lockfile en version 1 ou 2.
  - Il parcourt `dependencies`, `mavenPlugins`, `mavenExtensions` et `boms` (l. 835), avec la portée `build` hors de
    `dependencies`, et applique la table des portées de la l. 740.
  - Il refuse une adresse qui n'est pas en `https` (l. 775).
  - Le `pom` du projet devient une entrée `local` (l. 854).
- **Téléchargement** (`fermeture/internal/closure/sources.go`:144-158) : client de closure (`downloadVerify`), écrit sous
  `deps/maven/<groupe>/<artefact>/<version>/<fichier>` (l. 160-164). Les POM hors verrou viennent d'un complément relu
  (372 `.pom` pour `maven_e2e`, `~/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e/complement.json`).
- **Environnement** (`fermeture/internal/environment/managers.go`:116-157) :
  - un `settings.xml` avec un seul miroir `file://` vers `deps/maven` et un dépôt local neuf ;
  - les sommes de confiance de la fermeture passées à Maven Resolver par `MAVEN_ARGS`, déjà mesurées (« Loaded 1008 trusted
    checksums », puis refus d'un jar changé : `banc/pieces_e_types.sh` et `banc/konflux_maven.sh`).
- **Bancs qui portent Maven** :
  - `banc/diff_fermetures.py`:93-94 (`maven_e2e` face à l'oracle) ;
  - `banc/pieces_e_types.sh`:28-50 (construction par env seul, puis témoin) ;
  - `banc/konflux_maven.sh` (façade, konflux-build-cli, sortie déplacée, témoin) ;
  - `banc/generic_sbom.sh`, `banc/diff_lecteurs.py` et `banc/alterations_generic.py` (lecteur).

### Verrou du scénario `maven_e2e` (lu par Python, sans mvn)

- maven-lockfile 5.16.0, `includeMavenPlugins: true`, `checksumMode: remote`, SHA-256. Il a été écrit sous Maven 3.9.15 et
  Java 21 (`metaData.environment`).
- 149 nœuds de dépendances (arbre `children`), 9 greffons avec 1041 nœuds de dépendances de greffons, 0 extension, et un `pom`
  avec sa chaîne de parents et de BOM importés.
- Toutes les adresses passent par `maven-central.storage-download.googleapis.com/maven2`. C'est le miroir du `settings.xml`
  **du projet**, chargé par `.mvn/maven.config` (`-s settings.xml`).
- Fermeture actuelle de closure pour ce cas (`reel/img/java-e2e/nous`) : 373 `.jar`, 635 `.pom`, 2 `.json` et 1 `.sha256`.

### Maven 3.10.2 de l'hôte (`~/.local/share/mise/installs/aqua-apache-maven/3.10.2/apache-maven-3.10.2`, `outils:remplacant`)

Licence Apache-2.0, lu sans lancer mvn.

- **`bin/mvn` est un script shell** :
  - il source `/usr/local/etc/mavenrc`, `/etc/mavenrc` et `$HOME/.mavenrc`, sauf sous `MAVEN_SKIP_RC` (l. 32-43). Ce sont
    des fichiers shell exécutés ;
  - il cherche la racine du projet en remontant les dossiers depuis le dossier courant, ou depuis `-f`, jusqu'au premier qui
    porte un `.mvn`, et jusqu'à `/` (l. 168-186). `MAVEN_BASEDIR` l'impose (l. 227) ;
  - il ajoute le contenu de `<racine>/.mvn/jvm.config` aux options de la JVM (l. 228). Une option comme `-javaagent:` y ferait
    exécuter du code ;
  - il lit `MAVEN_OPTS` et `MAVEN_ARGS` (l. 26-28 et 244-290).
- **`lib/`** : Maven Resolver 2.0.26 (`maven-resolver-*-2.0.26.jar`) et `maven-plugin-api-3.10.2.jar`. **Aucun greffon** :
  `maven-dependency-plugin` n'est pas livré. Chaque but (`dependency:go-offline`, `dependency:get`…) est le code d'un greffon,
  que mvn prend dans son dépôt local ou télécharge.
- **`lib/ext/`** : `hazelcast` et `redisson` (verrous nommés), plus un `README.txt`.

## 2. Ce qui rend Maven dur (lu, non mesuré)

1. **Le greffon est du code téléchargé.** Il n'existe pas de « mvn download » sans greffon. Le greffon qui télécharge serait,
   au sens du propriétaire, un script de fetch tiré du réseau, sauf s'il est **posé d'avance et vérifié** comme outil, à la
   manière de yarn 1.22.22 dans `COREPACK_HOME`.
2. **Le projet porte du code ou des réglages que mvn lit** : `.mvn/jvm.config` et `.mvn/maven.config`, `.mvn/extensions.xml`
   (extensions chargées au démarrage), les extensions de construction du `pom.xml` et de ses parents (`<extensions>true`), les
   profils et les dépôts déclarés dans les POM parents ou importés. **N** pour chacun.
3. **La racine se cherche dans les parents** (`bin/mvn`:168-186). Un `.mvn` placé au-dessus de la copie serait lu, comme le
   `package.json` à `workspaces` pour yarn 1 (porte de l'ancêtre).
4. **Maven lit plus que le verrou** : pour construire le modèle d'un artefact, il télécharge son `.pom`, ses parents et ses BOM
   importés. Ce sont les fichiers que Hermeto prend sans contrôle et que closure prend par complément.

## 3. Commandes candidates (à mesurer)

| Code | Commande | Ce que mvn lit du projet | Nombre de lancements | Point à mesurer |
|---|---|---|---|---|
| M-A | `mvn dependency:go-offline` dans une copie du projet | tout (section 2, points 2 et 3) | 1 | ce qui s'exécute ; ce qui manque (greffons dynamiques) |
| M-B | projet **synthétique** écrit par closure : un `pom.xml` sans parent qui liste chaque artefact du verrou (type, classifieur), avec l'exclusion `*:*`, et aucun `.mvn` ; puis `mvn -B -N dependency:resolve` (ou `go-offline`), greffon à version fixe | rien du projet | 1 | fichiers en plus ; POM, parents et BOM demandés ; greffons du verrou pris comme simples artefacts |
| M-C | `mvn dependency:get -Dartifact=g:a:v:type[:classifieur] -Dtransitive=false`, une fois par entrée, dans un dossier vide | rien du projet | ~1200 (149 + 1041 + POM) | durée par lancement (JVM) |
| M-D | closure garde le téléchargement (comme Hermeto ; D1 étendue à Maven) | — | 0 | — |

Dans les trois premières, l'environnement serait entier, sur le modèle des chapitres précédents :
- `MAVEN_SKIP_RC=1` ;
- `MAVEN_BASEDIR` sur la copie jetable ;
- ni `MAVEN_OPTS` ni `MAVEN_ARGS` de l'appelant ;
- un `HOME` neuf ;
- `-s` sur un `settings.xml` de closure (miroir unique `mirrorOf *` vers l'adresse relue du verrou, dépôt local neuf) ;
- `-Dmaven.repo.local` neuf ;
- les **sommes de confiance du verrou au téléchargement** : Maven Resolver refuserait lui-même un fichier altéré, comme à la
  construction.

closure recontrôlerait ensuite chaque fichier contre le verrou et le complément.

## 4. Mesures prévues et prédictions

Banc : `banc/maven_binaire.sh` (à écrire), Maven 3.10.2 et le Java de l'hôte, dossiers neufs sous
`~/.cache/supply-chain-argo-l3/remplacant-go/`, effacés après lecture. Chaque canari écrit un fichier témoin hors de la copie.
Chaque blocage a son témoin : le canari se déclenche quand la protection est coupée.

### Phase 1, sans réseau (`unshare -rn`), sans greffon

| Code | Mesure | Prédiction |
|---|---|---|
| MV-1 | `mvn -v` sous `env -i`, `HOME` neuf portant un `.mavenrc` canari ; avec puis sans `MAVEN_SKIP_RC=1` | sans : canari déclenché ; avec : non déclenché. Programmes lancés (strace `execve`) : N, au moins `java` |
| MV-2 | copie de `maven_e2e` avec un `.mvn/jvm.config` qui porte `-javaagent:` vers un agent canari compilé sur place (`javac` de l'hôte) ; `mvn -o validate` dans la copie | canari déclenché (point dur M-A) |
| MV-2t | même agent, `.mvn` placé dans un **parent** de la copie, mvn lancé dans la copie sans `.mvn` | canari déclenché (point 3) ; avec `MAVEN_BASEDIR` sur la copie : non déclenché |
| MV-3 | `.mvn/extensions.xml` qui nomme une extension canari posée dans un dépôt `file://` local ; `mvn -o validate` | extension chargée, canari déclenché |
| MV-4 | projet synthétique M-B dans un dossier vide, `MAVEN_BASEDIR` sur ce dossier, `-o` | aucun fichier de la copie de `maven_e2e` ouvert (strace `openat`) ; échec, faute du greffon, qui nomme `maven-dependency-plugin` |
| MV-5 | version du greffon par défaut de Maven 3.10.2 (super POM ou cycle de vie, lu dans `lib/maven-core-3.10.2.jar` sans lancer) | N : la version est relevée, non prédite |

### Phase 2, réseau : question au propriétaire avant de la lancer

Elle fait télécharger par mvn le greffon et ses dépendances. Trois formes possibles, à choisir avant : greffon tiré par mvn
dans un dossier de banc, greffon posé d'avance et vérifié (tâche `outils:` sur le modèle de `outils:yarn1`), ou pas de phase 2
(décider M-D sur la seule phase 1).

| Code | Mesure | Prédiction |
|---|---|---|
| MV-6 | M-B sur le verrou de `maven_e2e`, miroir du verrou, sommes de confiance du verrou | code 0 ; chaque `.jar` du verrou présent, empreinte égale ; fichiers en plus de Maven (`_remote.repositories`, `*.lastUpdated`, `.sha1`) : N ; nombre de `.pom` : au moins 635, nombre exact N |
| MV-6b | hôtes joints (journal du mandataire de banc ou strace `connect`) | le seul hôte du miroir, plus celui d'où vient le greffon si mvn le tire |
| MV-7 | M-B, un jar du verrou altéré par un dépôt de banc | refus par Maven Resolver (« Checksum validation failed »), sans écriture du jar dans le dépôt local |
| MV-8 | M-B, greffons du verrou (`mavenPlugins`) pris comme dépendances | téléchargés, aucun exécuté (canari dans un greffon de banc : non déclenché) |
| MV-9 | M-C sur 20 entrées | durée par lancement : N, relevée ; extrapolée à ~1200 lancements |
| MV-10 | M-A sur une copie sans canari | **N** : ce qui manque face au verrou est relevé, non prédit |

### Phase 3, mandataire et identifiants (plus tard, N)

Hermeto n'a pas de mandataire Maven (section 1). Cette phase ne s'ouvrira que si la décision le demande.

## 5. Décisions qui reviendront au propriétaire (après les mesures)

- **D-M0, forme du greffon** (avant la phase 2) : tiré par mvn, posé d'avance et vérifié, ou pas de phase 2.
- **D-M1, commande** : M-B, M-C ou M-D (closure garde, comme Hermeto). M-A n'est proposé que si MV-2, MV-2t et MV-3 sont
  démenties.
- **D-M2, POM hors verrou** : complément relu (comme aujourd'hui), confiance dans le `.sha1` du dépôt, ou refus.
- **D-M3 (D3), forme de sortie** : l'arbre du dépôt local de Maven est déjà celui de `deps/maven`. La forme actuelle est
  probablement gardée (N).
- **Q7** : l'image de prefetch devrait porter Java et Maven 3.10.2, plus le greffon si D-M0 le pose d'avance.

## 6. Prédictions générales (cadrage général, section 5)

G1 à G5 s'appliquent. En particulier, G2 : aucun canari du projet ni d'un paquet ne se déclenche au téléchargement par la
commande retenue, et chaque protection a son témoin.

## 7. Suite

1. Relecture de ce cadrage par le conseiller, puis commit (avant tout lancement de mvn).
2. `banc/maven_binaire.sh`, phase 1 (sans réseau, sans demander : étape prévue).
3. Verdicts de la phase 1, puis question D-M0 au propriétaire.

## Additif du 2026-12-14T15:46:32Z, après relecture du conseiller (avant tout lancement de mvn)

Cet additif **remplace**, là où il les contredit, les sections 1 à 5 ci-dessus. Les chiffres ont été relevés sur le verrou par
Python et par `closure read` (binaire de `6223c9e7`, scratchpad), sans lancer mvn.

### Corrections de texte

- **« Seul type de la façade que closure télécharge encore lui-même »** (en-tête) est **faux**. closure télécharge encore
  lui-même generic et rpm (décision D1), ainsi que les sdists pip (« (a) Partage »). La phrase juste : Maven est le seul type
  de la façade **dont le maintien du téléchargement par closure n'a pas été décidé**. La même phrase figurait dans la question
  d'ouverture posée au propriétaire. Cela ne rouvre pas son choix.
- **Version de Hermeto** : l'archive lue est celle que contrôle `poc/benchmarks/fermetures/corpus.py`:18 (sha256
  `b54a4c4f…5f4abc`, tarball du tag 0.64.0). Le sha256 de `~/.cache/supply-chain-argo-l3/hermeto/src.tgz`, relevé le 14/12, est
  égal. `git describe` ne rend rien, car le dossier n'est pas un dépôt git.
- **`lib/ext/`** : `hazelcast` et `redisson` sont deux dossiers qui ne portent chacun qu'un `README.txt` (relevé par `ls`).
  Aucun jar n'y est posé. « Verrous nommés » est retiré.
- **« Au sens du propriétaire, un script de fetch »** (section 2, point 1) est une **lecture de la session**. Elle sera soumise
  au propriétaire avec D-M0.
- **Adresses** : sur les 2354 nœuds du verrou, 2353 ont un `resolved`, et tous sur
  `maven-central.storage-download.googleapis.com`. Le seul nœud sans `resolved` est le `pom` du projet (`relativePath:
  pom.xml`). Il y a 636 adresses distinctes : 373 `.jar` et 263 `.pom`. Que l'adresse demandée par mvn soit égale à
  `resolved` : **N**.

### Hermeto : `models.py` lu (172 lignes)

- `MavenLockfile` (`models.py`:12-24) lit `pom`, `dependencies` et `mavenPlugins`. **Aucun champ `mavenExtensions`** : les
  extensions du verrou ne sont pas lues par Hermeto. Son lecteur est pydantic, et ce qu'il fait d'une clé de plus est N.
- Parcours (`models.py`:105-171) :
  - chaîne des parents et des BOM (`parent`, `parentPom`, `boms`), récursive ;
  - `children` des dépendances ;
  - greffons ;
  - parent et BOM du `pom` racine ;
  - adresses dédoublonnées (l. 169).
- **Section 2, point 4, corrigé** : Hermeto contrôle les 263 `.pom` du verrou, puis ajoute un `.pom` fabriqué par `.jar` (373),
  sans contrôle. closure prend les 263 `.pom` du verrou, plus 372 `.pom` d'un complément relu (total 635). Que les `.pom`
  fabriqués par Hermeto soient ceux du complément de closure : **N**.

### Chiffres pour M-B et M-C

- `closure read` sur `maven_e2e` : **636 entrées de registre** (373 `.jar` et 263 `.pom`) et 1 entrée `local` (`pom.xml`). Le
  « ~1200 » de la section 3 comptait des nœuds : il est **retiré**. M-C, c'est environ **636** lancements, plus les `.pom` hors
  verrou que mvn demanderait.
- **Plusieurs versions d'un même groupe:artefact:suffixe** : 77 clés en tout. Parmi elles, 43 clés `.jar` (jusqu'à 7 versions,
  par exemple `maven-core` en 3.1.1, 3.2.5, 3.6.3, 3.9.9 et 3.9.11) et 34 clés `.pom` (jusqu'à 21 versions, `junit-bom`).
  Suffixes vus : `.jar`, `.pom`, `-classes.jar`, `-no_aop.jar` et `-noaop.jar`.
- **Conséquence pour M-B** : un seul `pom.xml` ne garde qu'une version par groupe:artefact:type:classifieur (règle de Maven,
  N au banc). M-B devient **M-B'** : au moins 7 `pom.xml` synthétiques par couches de versions, lancés à la suite, ou un
  `pom.xml` à plusieurs modules (N). MV-6 « chaque `.jar` présent » ne vaut que pour M-B'.

### Prédictions changées ou ajoutées

| Code | Changement |
|---|---|
| MV-2 et MV-3 | **sans `-o`** : `unshare -rn` coupe déjà le réseau, et mvn hors ligne pourrait refuser le dépôt de l'extension. L'extension canari de MV-3 est posée **dans le dépôt local** (`-Dmaven.repo.local`). Aucun « non déclenché » n'est retenu sans que ce canari ait d'abord été vu déclenché. |
| MV-3t (nouvelle) | `.mvn/extensions.xml` et `.mvn/maven.config` canaris placés dans un **parent** de la copie, mvn lancé dans la copie sans `.mvn` : lus (extension chargée, option de `maven.config` appliquée). Avec `MAVEN_BASEDIR` sur la copie : non lus. |
| Section 2, point 3 | ajout, N : un `<parent>` sans `<relativePath/>` fait lire `../pom.xml` par défaut. `maven_e2e` porte `<relativePath />` vide. Il n'y a pas de mesure dans ce chapitre tant que M-A n'est pas proposé. |
| MV-6 | **conditionnelle** : avec `failIfMissing=true`, le greffon, ses dépendances et les `.pom` hors verrou n'ont aucune somme de confiance. Le code 0 dépend donc de D-M0 (greffon posé et sommé, ou tiré) et de D-M2 (`.pom` du complément ajoutés aux sommes). Sans cela, la prédiction est un refus par Maven Resolver, qui nomme le premier fichier sans somme. |
| MV-6c (nouvelle) | M-B', compte des fichiers écrits face aux 636 adresses du verrou : `.jar` 373 sur 373 ; `.pom` du verrou 263 sur 263 ; `.pom` en plus : N, comparés aux 372 du complément. |
| MV-9 | extrapolation à **636** lancements, et non ~1200. |

### Restes ajoutés à l'état en vigueur

- **Roues d'un `uv.lock` ou d'un `poetry.lock` par pip** : `pypiFiles` (`before.go`:396-421) puis `pypi`
  (`sources.go`:109-117) aiguillent sur le type `pypi` et l'adresse, pas sur le verrou. Sous `--wheels`, ces roues sont
  téléchargées par pip. C'est **lu, non mesuré** : seul `pip-git` (exigences) passe `--roues` dans `banc/diff_fermetures.py`:84.
  Choisir entre binaire d'origine et substitution revient au propriétaire.

### Suite (inchangée)

La phase 1 (sans réseau) se lance après le commit de cet additif. D-M0 est posée après ses verdicts.

## Décisions du propriétaire après la phase 1 (relevé `date -u` juste après les réponses : 2026-12-14T16:00:44Z)

- **Correction dite au propriétaire avant les questions** : la phrase « seul type de la façade encore téléchargé par closure »
  était fausse (generic, rpm et les sdists pip le sont aussi). Maven est le seul dont le maintien n'est pas décidé. Le choix
  d'ouverture ne change pas.
- **Lecture du principe** : « Outil d'origine ». `maven-dependency-plugin`, épinglé par version et par sha256 et posé d'avance
  comme un outil (sur le modèle de yarn 1.22.22 dans `COREPACK_HOME`), compte comme une partie de Maven. Ce n'est pas un
  script de fetch.
- **Suite** : « Mesurer (Reco.) ». Les étapes :
  - tirer une fois sur le réseau le greffon et ses dépendances, dans un dossier de banc (taille N) ;
  - leurs sha256, relevés à ce premier tirage, sont de la **confiance au premier usage** ;
  - les `.asc` d'Apache couvriraient au mieux le jar du greffon (N) ;
  - puis MV-6 à MV-9, et MV-4 refait, sous `unshare -rn`, sur un miroir `file://` des fichiers de la fermeture `java-e2e/nous`
    (373 `.jar` et 635 `.pom`, déjà contrôlés).
- **Prix rappelés, si le vrai mvn est retenu ensuite** :
  - JDK, Maven et greffon dans l'image de prefetch (Q7) ;
  - au moins 7 `pom.xml` synthétiques, ou 636 JVM ;
  - 372 `.pom` hors verrou toujours sans empreinte du verrou (D-M2).

**Avant le tirage** : un additif de prédictions pour la phase 2 (version du greffon, nombre de fichiers tirés, MV-4 refait,
MV-6 à MV-9 sur le miroir local), relu par le conseiller et commité.

## Additif du 2026-12-14T16:05:51Z : prédictions de la phase 2 (avant le tirage et avant le banc)

### Entrées relevées

- **Miroir** : `~/.cache/supply-chain-argo-l3/fermetures/reel/img/java-e2e/nous/deps/maven` (fermeture du premier banc,
  1008 fichiers : 373 `.jar`, 635 `.pom`), servi en `file://` et lu sans écriture. Pour MV-7, une copie est faite dans le
  dossier du banc.
- **Sommes** : `nous/maven-sommes/checksums.sha256` (1008 lignes, `<sha256>  <chemin relatif>`, forme `summaryFile` de Maven
  Resolver), complétées par la liste du greffon.

### Tirage unique du greffon (`banc/maven_greffon.sh`, réseau ouvert)

- **Version** : le `<release>` de `org/apache/maven/plugins/maven-dependency-plugin/maven-metadata.xml` sur
  `repo.maven.apache.org`, lu au tirage et relevé. C'est un choix de session : la dernière version publiée.
- **Commande** :
  - `mvn -B -ntp -C <coordonnées complètes>:resolve` sur un projet `pom` sans dépendance ;
  - `env -i`, `HOME` neuf, `MAVEN_SKIP_RC=1`, `MAVEN_BASEDIR` sur ce projet, dépôt local neuf ;
  - aucun `settings.xml`, donc le dépôt `central` par défaut ;
  - `-C` (somme du dépôt stricte).
- **Le greffon est exécuté ici une fois**, depuis le réseau. C'est le véhicule du banc, pas une forme de service : son code n'a
  pas encore de somme épinglée.
- **Sortie** :
  - la liste `banc/maven-greffon.sha256` (sha256 et chemin de chaque `.jar` et `.pom` du dépôt local, sans
    `_remote.repositories`, `*.lastUpdated` ni métadonnées) et `banc/maven-greffon.version`, commitées ;
  - les fichiers sous `~/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot`, gardés.

  C'est de la confiance au premier usage. Les `.asc` ne sont pas vérifiés (N).

| Code | Prédiction |
|---|---|
| MT-1 | code 0 ; le dépôt contient `maven-dependency-plugin-<v>.jar` et son `.pom` ; nombre de fichiers : N, relevé |
| MT-2 | aucun autre greffon tiré (ni clean, ni install, ni site), puisque les coordonnées sont complètes |
| MT-3 | hôtes joints (strace `connect` et journal) : `repo.maven.apache.org` seul |

### Phase 2 (`banc/maven_binaire2.sh`, sous `unshare -rn`)

Environnement commun :
- `env -i`, `HOME` neuf, `PATH` réduit à Maven, Java, `/usr/bin` et `/bin` ;
- `MAVEN_SKIP_RC=1`, `MAVEN_BASEDIR` sur le projet synthétique ;
- dépôt local neuf, où les fichiers du greffon sont copiés après contrôle de leur sha256 contre la liste ;
- `settings.xml` du banc avec un seul miroir `mirrorOf *` vers le miroir `file://` ;
- `-C`, sommes de confiance avec `failIfMissing=true` (1008 lignes, plus la liste du greffon) ;
- greffon appelé par ses coordonnées complètes.

Projet synthétique (M-B') :
- un réacteur, c'est-à-dire un `pom.xml` racine et N modules (`pom`), écrit par `banc/maven_synthetique.py` depuis `closure read` ;
- chaque entrée de registre du verrou devient une dépendance de type `jar` ou `pom` (classifieur tiré du nom), avec l'exclusion
  `*:*` ;
- la k-ième version d'une clé groupe:artefact:type:classifieur va dans le module k ;
- N vaut le plus grand nombre de versions d'une clé : 21 (`junit-bom`) ;
- un seul lancement de mvn.

| Code | Prédiction |
|---|---|
| MV-6 | code 0, un seul lancement, durée N relevée |
| MV-6b | aucune connexion réseau tentée (strace `connect` vers `AF_INET` ou `AF_INET6` : 0) |
| MV-6c | dépôt local face aux 636 adresses du verrou : 373 `.jar` sur 373 et 263 `.pom` sur 263, présents à sha256 égal à `nous`. `.pom` en plus : N, relevés et comparés aux 372 du complément. Aucun fichier tiré hors du miroir et du greffon |
| MV-4r | le projet synthétique est posé **sous** un dossier dont le `.mvn/jvm.config` porte l'agent canari. Avec `MAVEN_BASEDIR` : agent non déclenché, 0 ouverture de ce `.mvn` (strace `openat` et `stat`). Le témoin positif est MV-2t de la phase 1 |
| MV-7 | copie du miroir où `tomcat-embed-core-11.0.14.jar` est changé : code non 0. Refus par Maven Resolver (somme de confiance ou `-C`, le libellé exact est N). Le jar changé ne reste pas dans le dépôt local à son nom final |
| MV-8 | journal de chargement des classes (`MAVEN_OPTS=-Xlog:class+load`) : tout jar du dépôt local dont une classe est chargée est dans la liste du greffon. Aucune classe n'est chargée des greffons du verrou pris comme dépendances (`maven-clean-plugin`… hors liste du greffon). Témoin positif : des classes sont chargées de `maven-dependency-plugin-<v>.jar` |
| MV-9 | M-C : 20 `dependency:get -Dtransitive=false` (premiers `.jar` du verrou), un lancement chacun, même environnement. Code 0 pour les 20 ; durée par lancement relevée et extrapolée à 636 |

Chaque lancement de mvn est fait sous `strace -f` (`execve`, `connect`, `openat`, `stat`). Les programmes lancés attendus sont
ceux de MV-1 (`mvn`, `uname`, `dirname`, `java`), et rien d'autre.

## Additif : relecture du conseiller des prédictions de la phase 2 (avant les scripts)

Cet additif remplace, là où il les contredit, les deux additifs précédents.

- **Traces** : chaque lancement de mvn est fait sous `strace -f -e trace=%file,execve,connect`. Java et la glibc passent par
  `statx` et `newfstatat`, que `stat` seul ne trace pas : c'est le défaut du témoin de MV-4.
- **`-C` réservé au tirage sur Central.** Le miroir `nous/deps/maven` n'a que des `.jar` et des `.pom`, et aucun `.sha1`. La
  sortie saine du premier banc (`java-e2e/sortie-sommes-de-confiance-saine.txt`, Maven 3.9.16, politique par défaut) montre
  « Loaded 1008 trusted checksums » et aucun « Could not validate integrity ». Ce que ferait `-C` sur ce miroir reste N : la
  phase 2 tourne donc **sans `-C`**, et le contrôle porte sur les sommes de confiance en SHA-256.
- **Greffon dans le dépôt local** : seuls ses `.jar` et ses `.pom` sont copiés, sans `_remote.repositories` (une marque
  `central` pourrait le rendre indisponible sous un miroir d'un autre identifiant).
- **MT-4 (nouvelle)** : la commande du tirage, rejouée sous `unshare -rn` sur un dépôt local fait de la seule liste du greffon,
  rend le code 0. Sans MT-4, un échec de MV-6 ne dirait pas s'il vient du greffon ou du projet synthétique.
- **MV-6c corrigée (non circulaire)** : chaque fichier du dépôt local est comparé aux **empreintes du verrou** (`closure read`)
  et du **complément** (`java-e2e/complement.json`), et non à `nous`. Prédiction : 373 `.jar` et 263 `.pom` à l'empreinte du
  verrou ; les `.pom` en plus sont tous dans le complément, à son empreinte (nombre N) ; aucun fichier hors de ces deux listes
  et de celle du greffon.
- **Demandes en échec sur le miroir (nouvelle mesure, N)** : chemins ouverts sous le miroir et absents (ENOENT dans strace),
  comme les `.sha1`, `maven-metadata.xml` ou les relocations. C'est la seule mesure hors réseau de ce qu'un vrai dépôt recevrait
  au-delà du verrou.
- **MV-7** :
  - copie du miroir par `cp -r` (sans liens durs), où le jar est **remplacé** (effacé, puis réécrit) ;
  - le refus est prédit ; « jar changé absent du dépôt local à son nom final » devient **N** (un contrôle par post-traitement
    passe après l'écriture) ;
  - après le banc, `sha256sum -c` de `maven-sommes/checksums.sha256` sur `nous` doit rendre 1008 OK.
- **MV-8** : journal dans un fichier (`-Xlog:class+load:file=…`). Les classes venues de jars hors de `lib/` de Maven, hors du
  JDK et hors de la liste du greffon : compte prédit à **0**.
- **Limite, écrite d'avance** : `file://` ne mesure rien du HTTP (hôtes joints, redirections, identifiants, autorité TLS). Tout
  cela reste N avant D-M1.

## Additif du 2026-12-14T16:16:08Z : relecture du conseiller après la phase 2, prédictions de la passe 3 (avant le banc)

### Correction des verdicts de la phase 2 (relevé sans mvn)

« mvn tire exactement les 636 fichiers » n'est pas établi. La liste du greffon (219) et la fermeture `nous` (1008) ont
**84 chemins communs**, tous à sha256 égal :
- 65 sont dans le verrou, dont 12 `.jar` ;
- 19 sont dans le complément.

Ils étaient déjà posés avec le greffon dans le dépôt local : mvn ne les a pas tirés du miroir (1008 + 219 − 84 = 1143 sommes
chargées). MV-6c dit donc ce que **contient** le dépôt local, pas ce que mvn a téléchargé.

### Relevés pour la passe 3 (sans mvn)

- **`maven.repo.local.tail`** et `maven.repo.local.tail.ignoreAvailability` existent dans `maven-core-3.10.2.jar` (grep des
  chaînes). Leur sens exact est lu dans la documentation de Maven 3.9 : un second dépôt local, en lecture, consulté après le
  premier (N au banc).
- **Second verrou `java-maven-lockfile`** (`reel/img/java-maven-lockfile`) :
  - maven-lockfile `lockFileVersion` 1 ;
  - 22 dépendances, 17 greffons, 0 extension, 0 BOM ;
  - 3215 nœuds, tous sur `repo.maven.apache.org`, `.pom` et `.jar` seulement ;
  - `nous` : 1068 sommes ; complément présent.

  Son `.mvn/extensions.xml` charge `io.github.chains-project:maven-lockfile:5.19.0` comme extension de cœur, et cette
  extension n'est **pas** dans le verrou (`mavenExtensions` vide). Sous M-B', le projet n'est jamais lancé et l'extension
  n'est pas demandée.
- Le `.pom` de `tomcat-embed-core-11.0.14` est dans le complément de `java-e2e`.

### Prédictions de la passe 3 (`banc/maven_binaire3.sh`)

Mêmes environnement et sommes que la phase 2, sauf ce qui est dit.

| Code | Mesure | Prédiction |
|---|---|---|
| MV-6r | `maven_e2e` sous `unshare -rn`. Le greffon est posé dans un dépôt **tail** (`-Dmaven.repo.local.tail`), le dépôt local part vide | code 0. Le dépôt local reçoit les fichiers tirés du miroir. Les 84 chemins communs sont servis par le tail sans être tirés : 924 `.jar`/`.pom` dans le dépôt local (1008 − 84), nombre exact N. Le dépôt local et le tail ensemble couvrent 636 sur 636 du verrou et 372 sur 372 du complément, à l'empreinte de leur liste |
| MV-10 | MV-6r, avec une ligne retirée des sommes (`aopalliance-1.0.jar`) : témoin de `failIfMissing` | code 1, refus qui nomme `aopalliance` (libellé N) |
| MV-7b | MV-6r, sur une copie du miroir où le `.pom` de `tomcat-embed-core-11.0.14` (complément) est remplacé | code 1, « Checksum validation failed » sur ce `.pom` |
| MV-11 | `java-maven-lockfile` en M-B' sous `unshare -rn`, miroir `file://` de son `nous`, sommes de son `nous` et du greffon, greffon en tail | code 0 ; toutes les entrées de registre de son verrou présentes à l'empreinte du verrou ; `.pom` en plus tous dans son complément ; nombres N |
| MV-12 | `maven_e2e` en M-B', **réseau ouvert**, miroir `https://maven-central.storage-download.googleapis.com/maven2` (l'hôte de `resolved`), greffon en tail, dépôt local vide, sommes de confiance, sans `-ntp` | code 0 ; seul cet hôte est joint (`connect` vers les adresses de `getent`, plus le résolveur local) ; toutes les adresses « Downloaded from » sont des adresses `resolved` du verrou ou du complément, et chaque adresse du verrou est tirée ou servie par le tail ; redirections, demandes `.sha1` et `.md5` réelles et durée : N, relevées |

**Accord** : MV-12 reste dans « Mesurer » (décision du 2026-12-14T16:00:44Z). Il joint le même hôte et tire les mêmes fichiers
que `pieces_e_types.sh` à chaque rejeu. Il n'installe rien.

## Décision D-M1 (relevé `date -u` juste après la réponse : 2026-12-14T16:18:53Z)

- **Réponse** : « M-B' vrai mvn (Reco.) ». Les fichiers Maven seront téléchargés par le vrai mvn 3.10.2 avec
  `maven-dependency-plugin` 3.11.0 épinglé. Le projet synthétique est écrit par closure depuis le verrou (exclusion `*:*`), avec
  l'environnement mesuré : `MAVEN_SKIP_RC`, `MAVEN_BASEDIR`, `HOME` neuf, greffon en tail, sommes de confiance
  `failIfMissing`. closure recontrôle ensuite.
- **Écarté** : M-C (mêmes propriétés, ~29 min contre 7,7 s) et M-A (règle du cadrage, MV-2 et MV-3).
- **Prix acceptés avec la décision** :
  - JDK, Maven et les 219 fichiers du greffon dans l'image (Q7), en confiance au premier usage, `.asc` non vérifiés ;
  - changement d'outil, bancs Maven adaptés et rejeu complet ;
  - fichier refusé laissé dans le dépôt local (closure doit l'effacer) ;
  - 23 `statx` du `.mvn` parent (remède N) ;
  - ni mandataire ni identifiants mesurés.
- **Choix de session (à valider avec le chapitre)** :
  - D-M2 : complément relu gardé pour les `.pom` hors verrou ;
  - D-M3 : forme actuelle `deps/maven` gardée, probable, à confirmer à la conception.
- **Suite** :
  - conception à sec : greffon livré à closure, forme de sortie, `env`, façade, effacement après refus, sommes dédoublonnées ;
  - question d'installation du greffon (forme `outils:`) si la conception en demande une ;
  - puis tests commités avant le code, code, bancs, prédictions du rejeu et rejeu complet.

## Conception du code, à sec (2026-12-14T16:25:27Z, avant tout test et tout code)

Lu dans le code de `cadf84f8` :
- `before.go`:59-64 et 193-223 : `Read` ajoute à un paquet `maven`/`x-maven` une entrée **`.pom` dérivé**, sans empreinte, pour
  chaque `.jar` dont le `.pom` manque au verrou (`DerivedPom`). Le complément relu lui donne son empreinte (`closure.go`:220).
  Ce sont les 372 `.pom` que Maven demande (MV-6c, MV-6r).
- `sources.go`:144-158 : aujourd'hui, `f.maven` télécharge chaque entrée par le client de closure.
- `others.go`:1116 : les entrées Maven de `artifacts.lock.yaml` (generic) ont aussi le type `maven`.
- `pip.go`:181-215 : modèle de `FindPython` (chemin absolu par variable, sinon `PATH`, cible résolue, cale de mise refusée).
  `~/.local/share/mise/shims/mvn` est un lien vers le binaire `mise`.

### 1. Partage

- **Par le vrai mvn** : les entrées `registry` en `https` d'un paquet `maven` ou `x-maven` (verrou `lockfile.json`), ainsi que
  leurs `.pom` dérivés.
- **Par closure, comme avant** : les entrées Maven de generic (`artifacts.lock.yaml`, D1) et de Gradle (sans adresse). Une
  marque posée à la lecture du paquet les distingue (le type `maven` ne suffit pas).
- **Un lancement de mvn par paquet**, tout ou rien : un refus fait refuser toutes les entrées Maven du paquet, comme pour npm,
  pnpm, yarn 1 et yarn 2+.

### 2. Portes avant mvn (refus du paquet entier)

- règles des entrées déjà en place dans `launch` (liste relue `f.Net.Check`, `https`, complément) ;
- **SHA-256 exigé** pour chaque fichier attendu : celui du verrou, ou celui du complément pour un `.pom` dérivé. Un `.pom` dérivé
  sans complément est refusé avant mvn (« no strong digest »). Choix de session : SHA-256 seul, faute de mesure d'autres
  algorithmes dans les sommes de confiance ;
- **un seul dépôt** : toutes les adresses du paquet ont la même base (l'adresse moins `/<groupe>/<artefact>/<version>/<fichier>`),
  sinon refus (« several repositories »). Le miroir `mirrorOf *` n'en sert qu'un, et les deux verrous mesurés n'en ont qu'un ;
- **nom de fichier lisible** : `<artefact>-<version>[-<classifieur>].(jar|pom)`, sinon refus ;
- **outils** :
  - `mvn` de `CLOSURE_MAVEN` (chemin absolu de `bin/mvn`), sinon du `PATH`, cible résolue nommée `mvn` sous un dossier
    `apache-maven-*`. La cale de mise est refusée ;
  - Java de `JAVA_HOME` s'il est posé (absolu), sinon `java` du `PATH`, résolu ;
  - sonde `mvn -v` sous le même environnement, dans un dossier vide : Maven 3.10.x seul admis (choix de session, seul 3.10.2 est
    mesuré). Sinon, tous les paquets Maven sont refusés, avec la raison ;
- **greffon** : `CLOSURE_MAVEN_PLUGINS`, chemin absolu d'un dépôt qui porte les 219 fichiers de la liste. La liste est copiée
  dans le code (`internal/closure/maven-plugin.sha256`, embarquée par `go:embed`, même contenu que
  `banc/maven-greffon.sha256`) et la version est fixe (3.11.0). Les fichiers sont **copiés** dans le dossier jetable, puis
  contrôlés contre la liste embarquée. Un fichier absent ou différent fait refuser tous les paquets Maven. Sans la variable,
  même refus.

### 3. Dossier jetable `<sortie>/.tmp-maven` (0700, effacé après, refus compris)

- `projet/` : le réacteur synthétique (port en Go de `banc/maven_synthetique.py`), plus un **`.mvn` vide** à sa racine. Ce
  dossier vide doit arrêter la recherche de Java vers le `.mvn` parent (les 23 `statx` de MV-4r) : c'est la prédiction **MV-13**,
  à tenir au banc ;
- `greffon/` : la copie contrôlée (dépôt tail) ;
- `depot/` : le dépôt local, vide au départ ;
- `sommes/checksums.sha256` : une ligne par chemin attendu (verrou, `.pom` dérivés) et par fichier du greffon, **dédoublonnée**.
  Deux sommes différentes pour un même chemin font refuser le paquet ;
- `settings.xml` : un seul miroir `mirrorOf *` vers la base du paquet ; aucun mandataire, aucun identifiant (Hermeto n'en a pas
  pour Maven) ;
- `maison/` : le `HOME`.

### 4. Lancement

- **Commande** : `mvn -B -ntp -s <settings> -Dmaven.repo.local=<depot> -Dmaven.repo.local.tail=<greffon>`, avec les cinq
  propriétés des sommes de confiance (`failIfMissing=true`, `originAware=false`), puis
  `org.apache.maven.plugins:maven-dependency-plugin:3.11.0:resolve`.
- **Contexte** : dossier courant `projet/`, entrée standard sur `/dev/null`, 1800 s au plus.
- **Environnement entier** :
  - `HOME` neuf ;
  - `PATH` = dossier de `mvn`, dossier de `java`, `/usr/bin` et `/bin` (`uname` et `dirname`, MV-1) ;
  - `JAVA_HOME` seulement s'il est posé ;
  - `MAVEN_SKIP_RC=1`, `MAVEN_BASEDIR=<projet>` ;
  - ni `MAVEN_OPTS` ni `MAVEN_ARGS`, ni variable de mandataire.
- **Autorité TLS** : le magasin du JDK. `SSL_CERT_FILE` n'est pas lu par Java (N).
- **`--cache`** : il n'est pas lu pour ces entrées, et le journal le dit (comme bundler).

### 5. Après mvn (tout ou rien)

- code de mvn différent de 0 : refus du paquet, avec la première ligne `[ERROR]` utile (« Checksum validation failed », « Missing
  from summaryFile… ») ;
- chaque `.jar` ou `.pom` du dépôt local doit être attendu, et son empreinte est recontrôlée (`digest.Verify` contre l'entrée).
  Un fichier en trop fait refuser le paquet. Les autres fichiers (`_remote.repositories`, `*.lastUpdated`,
  `resolver-status.properties`) sont ignorés ;
- chaque fichier attendu doit être dans le dépôt local, ou dans la copie du greffon (les chemins communs, MV-6r), contrôlé de
  même ;
- puis chaque fichier est écrit dans la **forme actuelle** (`deps/maven/…`, `mavenRel`), avec la même adresse, la même preuve et
  les mêmes PURL : même `closure.json`, mêmes SBOM et même pièce E (`maven-checksums`) qu'avant.

### 6. Façade et pièce E

- La façade (`x-maven`) passe par le même `closure.Fetch`. Son complément reste `closure-supplement.json` dans les sources.
- `env` est inchangé.

### 7. Tests (commités avant le code)

- réacteur : couches de versions, classifieur, type `pom`, ordre stable ;
- base du dépôt : une base, deux bases, nom illisible ;
- sommes : dédoublonnage, contradiction ;
- portes : `.pom` dérivé sans complément, SHA-1 seul ;
- `FindMaven` : cale de mise, chemin relatif, version 3.9 refusée (sonde simulée) ;
- greffon : fichier absent, fichier changé ;
- contrôle après mvn : fichier en trop, fichier manquant, fichier servi par le tail ;
- environnement de lancement : liste exacte des variables ;
- generic et Gradle inchangés.

### 8. Bancs (après le code)

- **Nouveau `banc/maven_closure.sh`**, sur le modèle de `yarn1_closure.sh` :
  - **MC1** : `closure fetch` de `maven_e2e`, réseau ouvert, complément. Même `closure.json`, à l'ordre près, et mêmes
    fichiers que le binaire du rejeu 39 ;
  - **MC2** : façade, `generate-env`, `inject-files`, puis construction hors réseau ;
  - **MC3** : greffon changé, refus avant mvn ;
  - **MC4** : `.pom` dérivé sans complément, refus avant mvn ;
  - **MC5** : deux bases, refus ;
  - **MC6** et **MC7** : `CLOSURE_MAVEN` vers une enveloppe qui lance le vrai mvn, puis change un fichier du dépôt local ou en
    ajoute un : refus après le contrôle ;
  - **MV-13** : sortie sous un `.mvn` canari, agent non déclenché et 0 `statx` du `.mvn` parent ;
  - **MC8** : cale de mise refusée ;
  - **MC9** : `.tmp-maven` effacé dans chaque cas.
- **Bancs adaptés** (`PATH` avec mvn et Java, `CLOSURE_MAVEN_PLUGINS`) : `diff_fermetures.py` (`maven_e2e` joint alors le vrai
  hôte, `--cache` non lu), `pieces_e_types.sh`, `konflux_maven.sh` et `rejeu_final.sh`.
- **Puis** : prédictions du rejeu 40 et rejeu complet.

### 9. Questions au propriétaire

- **Livraison du greffon** : `CLOSURE_MAVEN_PLUGINS` vers le dépôt déjà tiré
  (`~/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot`, aucune nouvelle installation), ou une tâche `outils:` qui
  le retire et le contrôle contre la liste (installation à accorder).
- Les autres points sont des **choix de session**, à valider avec le chapitre : SHA-256 seul, Maven 3.10 seul, un seul dépôt par
  paquet, tout ou rien par paquet, `.mvn` vide dans le projet, `--cache` non lu.

## Additif à la conception : relecture du conseiller, puis répétition générale (prédictions avant le banc)

### Corrections et ajouts à la conception

- **Porte des coordonnées (ajoutée à la section 2).** Le groupe, l'artefact, la version, le classifieur et la base entrent dans
  des fichiers que Maven interpole : `${…}` dans le `pom.xml` et dans `settings.xml`, et une plage (`[1,2)`) fait décider mvn.
  - Chaque segment doit être de la forme `[A-Za-z0-9._-]+`, sans `..`, sur le modèle de `checkFile`.
  - La base est refusée si elle contient `$`, un blanc, `<`, `>` ou `&`.
  - Tests unitaires, et témoin MC10 au banc.
- **Fichiers servis par le tail (choix de session, avec son prix).** Les chemins communs au greffon et au verrou (84 sur 1008
  pour `maven_e2e`, 193 sur 1068 pour `java-maven-lockfile`) ne sont pas tirés du dépôt du verrou : ils viennent du tirage sur
  Central, à la même empreinte. Pour ces fichiers, `closure.json` garde l'adresse du verrou, qui n'est pas celle d'où vient
  l'octet. Ce sera dit à la validation.
  - **Limite** : un verrou qui porterait d'autres octets à un chemin du greffon serait refusé, sans remède.
- **Fusion** : le même fichier dans un paquet generic et dans un paquet `maven` donne une seule entrée (`MergeKey` : coordonnées,
  source, adresse, empreintes). Ce que devient alors la marque est **N** (comme Flat et Yarn1).
- **`SSL_CERT_FILE`** : c'est un **recul**, pas un N. Le client de closure l'honore aujourd'hui pour Maven, et Java l'ignore.
  Échec fermé (TLS refusé), mis dans les prix.
- **Redirections** : recul possible, non mesuré (comme yarn 1). Le client de closure les jugeait, Java les suit sans la porte.
- **Délai** : `bin/mvn` se termine par `exec "$JAVACMD"` (l. 340). Tuer le processus tue donc la JVM.
- **Tests ajoutés** :
  - égalité de la liste embarquée et de `banc/maven-greffon.sha256` ;
  - porte des coordonnées ;
  - nom horodaté d'une `-SNAPSHOT`, refusé comme « nom illisible » (nommé).
- **`lockFileVersion` 2** : admis par le lecteur, jamais mesuré avec mvn (N).
- **Livraison du greffon** : elle n'est pas posée maintenant. closure ne lit que `CLOSURE_MAVEN_PLUGINS`. Le banc lit le dépôt
  déjà tiré, hors git, avec la liste dans git, comme les captures Nexus. La forme `outils:` (tâche de `mise.toml`, mémoire
  « outils via mise.toml ») relève de Q7 et se pose à la validation.

### Répétition générale, sans closure (`banc/maven_repetition.sh`)

Elle joue les sections 3 et 4 telles qu'écrites, à la main.

| Code | Mesure | Prédiction |
|---|---|---|
| MR-1 (MV-13) | réacteur avec un `.mvn` **vide** à sa racine, posé sous un parent dont `.mvn/jvm.config` porte l'agent canari ; `MAVEN_BASEDIR`, `unshare -rn` | code 0 ; agent non déclenché ; **0** `statx` ou ouverture du `.mvn` parent |
| MR-2 | sommes écrites comme closure : verrou (`closure read`), `.pom` dérivés (un par `.jar` sans `.pom` au verrou) à l'empreinte du complément, greffon, dédoublonnés | 372 `.pom` dérivés ; 0 avertissement « duplicate » ; code 0 ; aucune somme contradictoire |
| MR-3 | même lancement, **réseau ouvert** vers l'hôte de `resolved`, inventaire **complet** du dépôt local (tous les noms) | code 0 ; `.jar` et `.pom` : 924 ; autres noms (`_remote.repositories`, `resolver-status.properties`, `.sha1`, `.md5`, `*.lastUpdated`…) : N, relevés. La liste fermée des noms ignorés de la section 5 est fixée sur cet inventaire |
| MR-4 | sonde `mvn -v` sous l'environnement de la section 4, dossier vide | code 0 ; ligne « Apache Maven 3.10.2 » et ligne « Java version: 27.0.1.1 », relevées mot pour mot |
| MR-5a | `settings.xml` dont l'adresse du miroir est `file://${env.CANARI_MIROIR}`, la variable pointant vers le miroir | code 0 : Maven interpole (témoin de la porte de la base) |
| MR-5b | un module dont une version de dépendance est `${env.CANARI_VERSION}` (= la version du verrou) | code 0 : Maven interpole (témoin de la porte des coordonnées) |

La section 5 de la conception est corrigée d'après MR-3 avant les tests. Si MR-1 est démentie, une porte de l'ancêtre sur `.mvn`
remplace le `.mvn` vide, et la conception change.

## Prédictions des bancs du chapitre (avant leur écriture et leur lancement)

Binaire : celui de `990a72e9`. Outils :
- Maven 3.10.2 de mise, par son dossier `bin` en tête du `PATH` ;
- `JAVA_HOME=/home/linuxbrew/.linuxbrew/Cellar/openjdk/27.0.1.1/libexec` (relevé par MR-4) ;
- `CLOSURE_MAVEN_PLUGINS` sur le dépôt tiré le 14/12.

### Nouveau `banc/maven_closure.sh`

Il tourne réseau ouvert, sous `strace -f -e trace=%file,execve`, avec le complément de `java-e2e`.

| Code | Cas | Prédiction |
|---|---|---|
| MC1 | `closure fetch` de `maven_e2e`, sortie posée **sous** un dossier dont `.mvn/jvm.config` porte l'agent canari (MV-13) | code 0, 1008 fichiers, 0 refus, empreinte globale de `deps/` = `981321da…` ; agent non déclenché, 0 accès au `.mvn` parent ; `.m2` sondés seulement sous `.tmp-maven/…/home` ; deux lancements de `mvn` (sonde, puis téléchargement) |
| MC2 | façade : le binaire appelé `hermeto`, `fetch-deps '{"type": "x-maven"}'`, complément `closure-supplement.json` dans les sources | code 0, 1008 fichiers sous `deps/maven` |
| MC3 | greffon dont un `.jar` est changé (copie) | refus « differs from the pinned list » ; un seul lancement de `mvn` (la sonde) |
| MC4 | sans complément | refus (les `.pom` dérivés n'ont pas d'empreinte) ; `mvn` jamais lancé |
| MC5 | une adresse du verrou passée sur `repo1.maven.org` (même chemin) | refus « several repositories » ; un seul lancement de `mvn` (la sonde) |
| MC6 | `CLOSURE_MAVEN` vers une enveloppe (`<W>/apache-maven-env/bin/mvn`) qui lance le vrai mvn, puis change `aopalliance-1.0.jar` dans le dépôt local | refus « digest mismatch » sur ce fichier ; aucun fichier sous `deps/maven` |
| MC7 | même enveloppe, qui ajoute un `.jar` inconnu au dépôt local | refus « unexpected file » |
| MC8 | `CLOSURE_MAVEN` vers la cale de mise | refus « mise shim? » ; `mvn` jamais lancé |
| MC9 | après chaque cas | aucun `.tmp-maven` restant |
| MC10 | verrou dont une version devient `${env.HOME}` (adresse changée de même) | refus de l'entrée (« coordinates not in a plain form ») puis du paquet ; `mvn` jamais lancé |

### Bancs adaptés

| Banc | Changement | Prédiction |
|---|---|---|
| `rejeu_final.sh` | `PATH` avec Maven, `JAVA_HOME` et `CLOSURE_MAVEN_PLUGINS` exportés ; `maven_closure.sh` branché | — |
| `diff_fermetures.py` | `maven_e2e` reçoit le complément de `java-e2e` des deux côtés (comme `yarn1-complement.json`) ; côté closure, Maven et Java en tête du `PATH`, et `CLOSURE_MAVEN_PLUGINS` | `maven_e2e` égal à l'oracle (deps, `closure.json`, `bom.json`), 1008 fichiers ; avant, sans complément, les deux côtés refusaient les 372 `.pom` dérivés. Le prix « tout ou rien » rendrait sinon le paquet entier refusé côté closure |
| `pieces_e_types.sh` | Maven et Java explicites au fetch de Maven | « maven fermeture » 1008 fichiers ; construction et témoin inchangés |
| `konflux_maven.sh` | `PATH` de `env -i` avec Maven et Java, plus `JAVA_HOME` et `CLOSURE_MAVEN_PLUGINS` | prefetch code 0, construction BUILD SUCCESS, témoin refusé, comme au rejeu 39 |

Les prédictions du rejeu 40 seront écrites après ces bancs.

## Erratum du 2026-12-18 (relecture du conseiller)

La section « Décisions du propriétaire après la phase 1 » (`d1b17cf6`) dit : « Correction dite au propriétaire avant les
questions ». **C'est faux.** La correction de la phrase « seul type de la façade encore téléchargé par closure » (fausse :
generic, rpm et les sdists pip le sont aussi) a été écrite dans l'additif `5248b56b`. Elle ne figure ni dans la question D-M0 ni
dans les messages de clôture. Elle sera dite au propriétaire dans le message qui accompagne le lancement du rejeu 40.
