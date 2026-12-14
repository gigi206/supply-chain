# Maven par le vrai mvn : verdicts

Prédictions : [cadrage-maven-binaire.md](cadrage-maven-binaire.md) (`6223c9e7`, additif `5248b56b`), commitées avant le banc.

## Phase 1, sans réseau (`banc/maven_binaire.sh`, `c9b6d22d`)

- **Passage** : 2026-12-14T15:48:49Z → 15:49:09Z, sous `unshare -rn`, `env -i`, Maven 3.10.2 (`maven-core` sha256
  `82f4a36e…`) et OpenJDK 27.0.1.1 de l'hôte.
- **Journal** : [resultats/maven-binaire-1.txt](resultats/maven-binaire-1.txt). Le dossier du banc (14 Mo) est effacé après
  lecture.
- **Canaris** : l'agent et l'extension sont compilés sur place par le `javac` de l'hôte, sans réseau. Un canari est
  « déclenché » quand son fichier existe. mvn n'est jamais lancé avec `-o`.
- **Témoins positifs** : chaque blocage a d'abord été vu déclenché quand la protection manquait. C'est le cas de MV-1t, MV-2,
  MV-2t, MV-3 et MV-3t.

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MV-1 | `.mavenrc` exécuté sans `MAVEN_SKIP_RC`, pas avec ; au moins `java` lancé | sans : DÉCLENCHÉ ; avec `MAVEN_SKIP_RC=1` : non déclenché ; dans les deux cas, programmes lancés : `mvn` (script), `uname`, `dirname`, `java` | **tenue** |
| MV-2 | `-javaagent` de `.mvn/jvm.config` de la copie exécuté | agent DÉCLENCHÉ (code 1 ensuite : parent POM introuvable hors réseau) | **tenue** : point dur de M-A |
| MV-2t | `.mvn` d'un parent lu sans `MAVEN_BASEDIR`, pas avec | sans : agent DÉCLENCHÉ ; avec `MAVEN_BASEDIR` sur la copie : non déclenché | **tenue** |
| MV-3 | extension de `.mvn/extensions.xml` de la copie chargée | extension (EventSpy) DÉCLENCHÉE, avant la lecture du POM | **tenue** : point dur de M-A |
| MV-3t | `extensions.xml` et `maven.config` d'un parent lus sans `MAVEN_BASEDIR`, pas avec | sans : extension DÉCLENCHÉE, `-l` de `maven.config` appliqué ; avec : aucun des deux | **tenue** |
| MV-4 | projet synthétique : aucun fichier de la copie ouvert ; échec qui nomme `maven-dependency-plugin` | 0 fichier de la copie témoin ouvert. Par préfixe (`dependency:resolve`), échec « No plugin found for prefix 'dependency' ». Par coordonnées complètes (`…:maven-dependency-plugin:3.8.1:resolve`), échec qui nomme le greffon (« could not be resolved ») | **tenue en substance** ; le libellé par préfixe ne nomme pas le greffon |
| MV-5 | version du greffon par défaut : relevée, non prédite | aucun fichier `*dependency-plugin*` dans `lib/`. Le nom n'apparaît que dans les POM de construction embarqués (`META-INF/maven/…/pom.xml`) de `maven-slf4j-provider` et des deux jars `sisu`. Le super POM (`pom-4.0.0.xml` de `maven-model-builder`) ne cite aucun greffon | **relevé** : la distribution ne fixe **aucune** version du greffon |

### Ce que la phase 1 établit en plus (non prédit)

- **Résolution par préfixe = réseau en plus.** Sous `dependency:…`, mvn cherche `/.meta/prefixes.txt` et les
  `maven-metadata.xml` des groupes `org.apache.maven.plugins` et `org.codehaus.mojo`. Il cherche aussi les descripteurs des
  greffons du cycle par défaut (clean 3.5.0, install 3.2.0, deploy 3.2.0, site 3.22.0), et cela sur `repo.maven.apache.org`
  (dépôt `central` par défaut, sans réglage). Seules des coordonnées complètes évitent ces demandes. Elles sont donc requises
  pour M-B' et M-C.
- **Recherche de nom** : une ouverture de `/run/systemd/machines/repo.maven.apache.org` (module NSS) montre la tentative de
  résolution du nom, coupée par `unshare -rn`.
- **Le script `mvn` lance `uname` et `dirname`** avant `java`, même sous `MAVEN_SKIP_RC`. Ce sont des programmes du système,
  pas du code de projet ; avec un `PATH` réduit, ils doivent rester trouvables (N).

### Conséquences pour les décisions

- **M-A (`go-offline` dans la copie) est écarté par la mesure** : un `jvm.config` ou un `extensions.xml` du projet fait exécuter
  du code (MV-2, MV-3). Retirer `.mvn` de la copie ne suffit pas, car le `pom.xml` et ses parents peuvent déclarer des extensions
  de construction (N, section 2 du cadrage).
- **Pour M-B' et M-C, l'environnement exigé est mesuré** : `MAVEN_SKIP_RC=1`, `MAVEN_BASEDIR` sur un dossier de closure,
  aucun `.mvn`, un `HOME` neuf et des coordonnées complètes du greffon.
- **Reste le greffon.** La distribution n'en porte aucun et n'en fixe aucune version. D-M0 décide donc d'où il vient : tiré par
  mvn depuis le dépôt (du code téléchargé, puis exécuté pour télécharger), posé d'avance et vérifié comme outil, ou pas de
  phase 2 (M-D, closure garde le téléchargement comme Hermeto).

### Erratum (relecture du conseiller, après `811d827e`)

- **MV-4, « 0 fichier de la copie témoin ouvert »** : ce témoin est **vide par construction**.
  - La copie est un dossier frère que rien ne désigne.
  - `stat` n'est pas tracé.
  - Le filtre exclut `/etc`, `/usr` et la maison.

  De MV-4, seul « échec faute du greffon » est tenu. Ce point sera refait en phase 2, avec le projet synthétique posé **sous**
  une copie qui porte un `.mvn` canari.
- **MV-3, « avant la lecture du POM »** : l'ordre n'est pas mesuré. Seul le déclenchement l'est.
- **« M-A est écarté par la mesure »** : il est écarté par la **règle du cadrage** (section 5 : M-A seulement si MV-2, MV-2t et
  MV-3 sont démenties). Avec `.mvn` retiré et `MAVEN_BASEDIR`, les extensions déclarées dans le `pom.xml` et ses parents
  restent N.
- **Version 3.8.1 du greffon (MV-4c)** : c'est un choix de la session, tiré d'aucune source. Elle ne sert qu'à faire échouer la
  résolution.
- **Greffon sur l'hôte** (recherche du 14/12, sans réseau) : `maven-dependency-plugin` n'est dans aucun des deux verrous
  (`maven_e2e`, `java-maven-lockfile`). Il n'est pas non plus dans les fermetures `nous` de `java-e2e` et de
  `java-maven-lockfile`, ni dans leurs compléments, ni sous `~/.cache/supply-chain-argo-l3` et `~/.cache/supply-chain-poc`.
  `~/.m2` n'existe pas. Le greffon et ses dépendances sont donc **absents** : une phase 2 demande de les télécharger (taille
  N).
