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
