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

## Tirage unique du greffon (`banc/maven_greffon.sh`, `cfa21486`)

- **Passage** : 2026-12-14T16:10:30Z → 16:10:40Z, réseau ouvert, `-C`. Journal :
  [resultats/maven-tirage-1.txt](resultats/maven-tirage-1.txt). Comptes refaits sur le journal du banc (effacé après lecture),
  parce que deux motifs du script étaient faux :
  - « 0 fichiers téléchargés » : les lignes commencent par `[INFO] Downloaded from` ;
  - la liste des « autres fichiers » est illisible (un compte par nom de `.md5`).
- **Version** : `<release>` = 3.11.0 (`lastUpdated` 20260528072318), choix de session (dernière publiée).
- **Liste épinglée** : [banc/maven-greffon.sha256](banc/maven-greffon.sha256) (219 lignes) et
  [banc/maven-greffon.version](banc/maven-greffon.version) (`63d66a72`). Fichiers dans
  `~/.cache/supply-chain-argo-l3/remplacant-go/maven-greffon/depot` (20 Mo), **à garder** : lus par `maven_binaire2.sh`.

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MT-1 | code 0 ; greffon `.jar` et `.pom` présents ; nombre N | code 0 ; 219 fichiers (51 `.jar`, 168 `.pom`), dont `maven-dependency-plugin-3.11.0.jar` et `.pom` ; 219 lignes « Downloaded from central » | **tenue** |
| MT-2 | aucun autre greffon tiré | aucun artefact `*-plugin` hors du greffon | **tenue** |
| MT-3 | `repo.maven.apache.org` seul | 438 lignes « Downloading/Downloaded from central: https://repo.maven.apache.org » et aucun autre hôte. `connect` vers 104.18.18.12, 104.18.19.12, 2606:4700::6812:120c et 2606:4700::6812:130c (les adresses que rend `getent ahosts repo.maven.apache.org`), port 443, plus le résolveur local 127.0.0.53:53 | **tenue** |
| MT-4 | rejouée sous `unshare -rn` sur la seule liste : code 0 | code 0 | **tenue** |

**Non prédit** :
- Maven a aussi tiré `.meta/prefixes-central.txt` (« Loaded 24888 auto-discovered prefixes for remote repository central »).
  C'est le filtre de préfixes de Maven Resolver, pas la résolution des greffons par préfixe.
- `-C` a laissé 220 `.sha1` et des `.md5`, qui ne sont pas retenus dans la liste.
- La confiance porte sur les sha256 relevés au tirage, sous la somme `.sha1` du dépôt (`-C`). Les `.asc` ne sont pas vérifiés.

## Phase 2, sous `unshare -rn` (`banc/maven_binaire2.sh`, `cfa21486`)

- **Passage** : 2026-12-14T16:11:04Z → 16:12:13Z, binaire closure `471f7835` (outil inchangé depuis le rejeu 39).
- **Journal** : [resultats/maven-binaire-2.txt](resultats/maven-binaire-2.txt). Le dossier du banc est effacé après lecture.
- **Projet synthétique** : 636 entrées, 373 clés, 21 modules (373, 77, 52… dépendances par module).

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MV-6 | code 0, un lancement | code 0 en 7,7 s, un lancement, 22 projets (racine et 21 modules), « Loaded 1143 trusted checksums » (1008 et 219, moins les chemins communs). Programmes lancés : `mvn`, `uname`, `dirname`, `java` | **tenue** |
| MV-6b | aucune connexion | 0 `connect` inet | **tenue** |
| MV-6c | 373 `.jar` et 263 `.pom` à l'empreinte du verrou ; `.pom` en plus tous dans le complément ; rien d'autre | `verrou jar égal` 373, `verrou pom égal` 263, `complément pom égal` **372 sur 372**, 0 entrée du verrou absente, 0 `.jar`/`.pom` hors des trois listes (135 fichiers du greffon, posés d'avance) ; 570 `_remote.repositories` | **tenue** |
| MV-4r | `MAVEN_BASEDIR` : agent non déclenché ; 0 ouverture ni `stat` du `.mvn` parent | agent non déclenché ; 0 fichier **dans** `.mvn` ouvert ; mais **23 `statx` du dossier** `<W>/parent/.mvn` lui-même | **démentie en partie** : Java teste l'existence du `.mvn` parent. Ce qu'il en fait (racine du projet ?) est N ; ni `jvm.config` ni `extensions.xml` ni `maven.config` ne sont lus (MV-3t) |
| MV-7 | refus par Maven Resolver ; présence du jar au nom final N | code 1 : « Checksum validation failed, expected '5e7b501c…' (PROVIDED) but is actually '22ece58f…' (Trusted Checksums Source: summaryFile) » ; le jar changé **reste** dans le dépôt local à son nom final (sha256 `22ece58f…`) | **tenue** ; le fichier refusé n'est pas retiré : closure devra effacer le dépôt d'un paquet refusé, ou recontrôler |
| MV-8 | aucune classe de jars hors distribution, JDK et greffon | 2415 classes de la distribution, 534 du greffon (dont 57 de `maven-dependency-plugin-3.11.0.jar`, témoin positif), 2722 du JDK ou d'ailleurs, **0** d'un autre jar : les 9 greffons du verrou et leurs 1041 dépendances ne sont pas chargés | **tenue** |
| MV-9 | M-C : 20 sur 20, durée relevée | 20 codes 0 sur 20, 55,1 s, 2,75 s par lancement, soit ~1752 s (29 min) extrapolées à 636 | **tenue** |

**Mesures en plus** :
- **Demandes en échec sous le miroir** : 531 chemins absents (ENOENT), tous des sommes du dépôt (257 `.sha1` et 274 `.md5`).
  Aucun `maven-metadata.xml` ni aucune relocation n'est demandé. Un vrai dépôt recevrait donc, au-delà des 1008 fichiers, des
  demandes de `.sha1` et de `.md5` (sous la politique par défaut, sans `-C`).
- **Intégrité de `nous`** : `sha256sum -c` rend 1008 OK sur 1008 après le banc.

### Ce que la phase 2 établit

- **M-B' marche hors réseau en un lancement.** Le vrai mvn, avec le greffon épinglé, tire **exactement** les 636 fichiers du
  verrou et les 372 `.pom` du complément, et rien d'autre. Les sommes de confiance lui font refuser lui-même un fichier
  changé, et aucun code des greffons du verrou ne se charge.
- **Les 372 `.pom` hors verrou sont bien ceux que Maven demande.** Ils restent sans empreinte du verrou, et leur somme vient du
  complément relu (D-M2).
- **M-C coûte environ 29 min** pour ce verrou, contre 7,7 s pour M-B'.
- **Limite, écrite d'avance** : `file://` ne mesure rien du HTTP (hôtes, redirections, identifiants, autorité TLS, demandes
  `.sha1` et `.md5` réelles). Tout cela reste N.
- **Restes** :
  - les 23 `statx` du `.mvn` parent (N) ;
  - le fichier refusé laissé dans le dépôt local ;
  - la forme `_remote.repositories` d'un dépôt local servi ensuite par `env` (N : ce que `env` en ferait).

### Correction de la phase 2 (relecture du conseiller)

« mvn tire exactement les 636 fichiers » n'était pas établi. 84 chemins de la liste du greffon sont aussi dans la fermeture,
tous à sha256 égal : 65 du verrou (dont 12 `.jar`) et 19 du complément. Ils étaient déjà dans le dépôt local avant mvn. MV-6c
dit ce que le dépôt **contient**. La passe 3 mesure ce que mvn **tire**.

## Passe 3 (`banc/maven_binaire3.sh`, `f92a4456`)

- **Passage** : 2026-12-14T16:17:10Z → 16:18:06Z. Prédictions : additif du 2026-12-14T16:16:08Z (`5ec818e1`).
- **Journal** : [resultats/maven-binaire-3.txt](resultats/maven-binaire-3.txt). Le dossier du banc est effacé après lecture.
- **Montage** : greffon dans un dépôt **tail** (`maven.repo.local.tail`), dépôt local vide au départ.

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MV-6r | code 0 ; 924 fichiers tirés ; les 84 communs servis par le tail ; couverture 636 et 372 | code 0 en 6,9 s. Tirés du miroir : 361 `.jar` et 210 `.pom` du verrou, 353 `.pom` du complément (924), tous à l'empreinte de leur liste. Servis par le tail : 65 du verrou et 19 du complément. 0 entrée ni tirée ni servie, 0 fichier hors listes, 0 connexion inet | **tenue** |
| MV-10 | une somme retirée : code 1, refus qui nomme `aopalliance` | code 1 : « Missing from summaryFile trusted checksum(s) [SHA-256] for artifact aopalliance:aopalliance:jar:1.0 » | **tenue** : témoin de `failIfMissing` |
| MV-7b | `.pom` du complément changé : code 1, « Checksum validation failed » | code 1 : « Failed to read artifact descriptor for …tomcat-embed-core:jar:11.0.14 », causé par « Checksum validation failed, expected '15187481…' (PROVIDED) but is actually '5e2c880b…' » sur le `.pom` | **tenue** |
| MV-11 | second verrou : code 0, verrou couvert, `.pom` en plus dans le complément | `java-maven-lockfile` : 668 entrées, 355 clés, 23 modules. Code 0 en 7,1 s. Tirés : 356 `.jar` et 179 `.pom` du verrou, 340 `.pom` du complément. Servis par le tail : 133 du verrou et 60 du complément. 0 manquant, 0 hors listes, 0 connexion | **tenue** |
| MV-12 | réseau réel : code 0 ; seul l'hôte de `resolved` ; tout « Downloaded from » dans le verrou ou le complément ; redirections, `.sha1`/`.md5` et durée relevées | code 0 en 33,1 s. 924 téléchargements, **tous** depuis `maven-central.storage-download.googleapis.com`, 0 hors verrou et complément, même bilan que MV-6r. `connect` vers les six adresses que rend `getent` pour cet hôte, plus le résolveur local 127.0.0.53. Aucune redirection au journal. Demandes `.sha1`/`.md5` : **non visibles** au journal (N) | **tenue** |

**Non prédit** : 84 avertissements « Checksums file … contains duplicate checksums ». Ils viennent des 84 chemins communs, présents
deux fois avec la même valeur dans le fichier de sommes, qui est la simple concaténation des deux listes. C'est sans effet. Il
faudra dédoublonner le fichier.

`nous` de `java-e2e` : 1008 OK sur 1008 après le banc.

### Ce que les phases 2 et 3 établissent

- **Sous M-B', le vrai mvn télécharge lui-même** l'ensemble du verrou et des `.pom` du complément, sur deux verrous, hors réseau
  (miroir `file://`) comme sur le vrai hôte de `resolved`. Le greffon épinglé est le seul code chargé (MV-8).
- **Maven refuse lui-même** un fichier changé (MV-7, MV-7b) ou sans somme (MV-10), grâce aux sommes de confiance données par
  closure.
- **mvn ne décide pas de l'ensemble.** closure écrit le `pom.xml` synthétique depuis le verrou, avec l'exclusion `*:*`, et mvn
  transporte et contrôle, contrairement à go qui décide de son ensemble.
- **Encore N** :
  - redirections et demandes `.sha1`/`.md5` réelles ;
  - mandataire et identifiants ;
  - les 23 `statx` du `.mvn` parent ;
  - le fichier refusé laissé dans le dépôt local.

## Répétition générale de la conception (`banc/maven_repetition.sh`, `2e97c62f`)

- **Passage** : 2026-12-14T16:29:34Z → 16:30:27Z, à la main, sans closure (sauf `closure read`).
- **Journal** : [resultats/maven-repetition-1.txt](resultats/maven-repetition-1.txt). Le dossier du banc est effacé après
  lecture.

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MR-1 (MV-13) | `.mvn` vide dans le projet : agent non déclenché, 0 accès au `.mvn` parent | code 0 en 6,2 s ; agent non déclenché ; **0** `statx` ou ouverture du `.mvn` parent (26 du `.mvn` vide du projet) | **tenue** : le `.mvn` vide suffit, pas besoin de porte de l'ancêtre |
| MR-2 | 372 `.pom` dérivés ; 0 « duplicate » ; aucune contradiction | 636 entrées du verrou, 372 `.pom` dérivés (0 sans complément), 1143 sommes dédoublonnées, 0 contradiction ; « Loaded 1143 trusted checksums », **0** avertissement | **tenue** |
| MR-3 | code 0 ; 924 `.jar`/`.pom` ; autres noms relevés | code 0 en 38,0 s ; 361 `.jar`, 563 `.pom` (924) ; en plus : 570 `_remote.repositories`, 361 `.jar.sha1`, 283 `.jar.md5`, 563 `.pom.sha1`, 423 `.pom.md5` ; ni `*.lastUpdated` ni métadonnées | **tenue**. `connect` vers 16 adresses de Google, plus le résolveur local : l'hôte n'est pas recoupé adresse par adresse dans cette passe (MV-12 l'a établi au journal) |
| MR-4 | « Apache Maven 3.10.2 » et « Java version: 27.0.1.1 » | `Apache Maven 3.10.2 (61b8bc355f4c4325463c22aa9afe4e7811a290f8)` et `Java version: 27.0.1.1, vendor: Homebrew, runtime: …` | **tenue** |
| MR-5a | `${env.X}` dans l'adresse du miroir interpolé | code 0 | **tenue** : la porte de la base est nécessaire |
| MR-5b | `${env.X}` dans une version de dépendance interpolé | code 0, `aopalliance-1.0.jar` tiré | **tenue** : la porte des coordonnées est nécessaire |

`nous` : 1008 OK sur 1008 après le banc.

**Section 5 de la conception, fixée sur MR-3** : la liste fermée des fichiers ignorés du dépôt local est `_remote.repositories`,
plus `<fichier attendu>.sha1` et `<fichier attendu>.md5`. Tout autre fichier (`*.lastUpdated`, métadonnées, somme d'un fichier
non attendu, `.jar` ou `.pom` en trop) fait refuser le paquet.

## Code (`maven.go`) et essai

- **Tests** : commités avant le code (`1a5e929f`). Un seul changement après coup : dans `TestFetchMaven`, l'hôte
  `repo.example` est remplacé par `repo.maven.apache.org`, qui est dans la liste relue. Sinon, `launch` refuse l'entrée avant
  mvn.
- **Code** :
  - `internal/closure/maven.go` et la liste embarquée `maven-plugin.sha256` (égale à `banc/maven-greffon.sha256`, vérifiée par
    test) ;
  - la marque `MavenLock` (`common.Entry`, posée par `Read`) ;
  - les branchements dans `launch` (`closure.go`) et `Fetch` ;
  - la note `--cache` de la CLI.

  `go vet` passe, et les 19 paquets de tests sont verts sans cache.
- **Essai** (2026-12-14, réseau ouvert, binaire `73e39f50` contre l'ancien `471f7835`) : `closure fetch` de `maven_e2e` avec le
  complément de `java-e2e` :
  - **même résultat** : code 0 des deux côtés, 1008 fichiers sous `deps/` aux mêmes sha256 (0 ligne de diff), `closure.json` et
    `bom.json` égaux, `bom.spdx.json` égal à la date de création près ;
  - **programmes lancés** par le nouveau binaire : deux fois `mvn`, `uname`, `dirname` et `java` (la sonde, puis le
    téléchargement) ;
  - **durée** : 51 s contre 18 s ;
  - **nettoyage** : `.tmp-maven` effacé, et le dossier de l'essai aussi après lecture.

## Relecture du code par le conseiller : mesures et correction

Trois points bloquants, mesurés le 2026-12-14 :

1. **`HOME` neuf n'isole pas Java. Mesuré, défaut réel.**
   - `java -XshowSettings:properties` sous `env -i HOME=<neuf>` donne `user.home = /home/gigi` : Java le tire de la base des
     comptes.
   - Pendant un vrai lancement, Maven 3.10.2 sonde `<user.home>/.m2/extensions.xml` et `<user.home>/.m2/toolchains.xml`
     (strace : `/root/.m2/…` sous `unshare -r`). Sans correction, des extensions de l'utilisateur seraient chargées.
   - Avec `MAVEN_OPTS=-Duser.home=<HOME neuf>`, seuls `<HOME neuf>/.m2/…` sont sondés.
   - **Corrigé** : `MavenEnviron` pose ce `MAVEN_OPTS`, la seule option de la JVM. Les tests sont commités avant (`68c81e41`).
   - **Témoin** : strace d'avant (`/root/.m2` sous `unshare -r`) et d'après (`.tmp-maven/0/home/.m2`). Le `~/.m2` réel du
     propriétaire n'est pas touché.
2. **`.tmp-maven` déjà présent : déjà tenu.** `Fetch` refuse une sortie non vide (« output not empty », `fetch.go`:76-78), avant
   tout lancement. Un `.tmp-maven` fourni par la sortie est donc impossible.
3. **Filtre de préfixes : non reproduit.** `closure fetch` de `java-maven-lockfile`, réseau ouvert vers `repo.maven.apache.org`
   par le miroir `closure` : code 0, 1068 fichiers, aucun `.meta/` dans le dépôt local. Au tirage, sans miroir, il était
   demandé. Le filtre est quand même coupé (`-Daether.remoteRepositoryFilter.prefixes=false`, choix de session), pour éviter
   une demande hors verrou.

**Même passe** :
- `LATEST`, `RELEASE` et les versions `-SNAPSHOT` sont refusées avant mvn (Maven les résout par métadonnées).
- `f.shared` (chemins partagés, C13) est jugé avant mvn, et non plus après.
- Tests ajoutés : deux bases et SHA-1 seul refusés sans lancer mvn. Les tests generic et Gradle existants passent inchangés à
  travers `Fetch`.

**Essai après correction** (binaire `5c2a409f`, réseau ouvert) :

| Verrou | Code | Durée | Fichiers | Refus | `.m2` sondés |
|---|---|---|---|---|---|
| `maven_e2e` | 0 | 33 s | 1008 | 0 | `.tmp-maven/0/home/.m2/…` |
| `java-maven-lockfile` | 0 | 45 s | 1068 | 0 | `.tmp-maven/0/home/.m2/…` |

Pour `maven_e2e`, l'empreinte globale des sha256 de `deps/` (`981321da…`) est égale à celle de la fermeture `nous` du premier
banc.

**Prix à nommer à la validation** :
- `FindMaven` refuse un Maven hors d'un dossier `apache-maven-*` (un Maven de paquet système, Q7) ;
- seul Java 27 est mesuré, et rien ne le contrôle ;
- deux paquets Maven qui partagent une adresse : `done` l'emporte sur `failed` (N).

## Banc du chapitre, passage 1 (`banc/maven_closure.sh`, `a8bf71c9`)

- **Passage** : 2026-12-14T16:47:30Z → 16:50:25Z, binaire `5c2a409f`. Prédictions : `10c22fd5`.
- **Journal** : [resultats/maven-closure-1.txt](resultats/maven-closure-1.txt). Le dossier est relu le 2026-12-18, puis effacé.

| Code | Prédiction | Mesure | Verdict |
|---|---|---|---|
| MC1 | code 0, 1008, empreinte `981321da…`, agent non déclenché, 0 accès au `.mvn` parent, `.m2` sous `.tmp-maven`, 2 `mvn` | code 0, 1008 fichiers, 0 refus, empreinte égale, agent non déclenché, `.m2` sondés seulement sous `.tmp-maven/0/home`, 2 `mvn`. Mais **1 `statx`** du `.mvn` parent | **démentie en partie** : ce `statx` vient de la **sonde** `mvn -v`. Son dossier `probe` n'a pas de `.mvn`, donc Java remonte (`.tmp-maven/0/.mvn`, `.tmp-maven/.mvn`, `mc1.out/.mvn`, puis `parent/.mvn`, trouvé). Aucun fichier du `.mvn` parent n'est ouvert |
| MC2 | façade : code 0, 1008 | code 0, 1008 fichiers, `.tmp-maven` effacé | **tenue** |
| MC3 | refus « differs from the pinned list », 1 `mvn` | refus sur `plexus-utils-4.0.3.jar`, 1 `mvn` (la sonde) | **tenue** |
| MC4 | refus, 0 `mvn` | refus « another entry of the lockfile.json is refused, mvn did not run », 0 `mvn` | **tenue** |
| MC5 | refus « several repositories », 1 `mvn` | refus « several repositories in one lockfile.json (…googleapis… and …repo1…) », 1 `mvn` | **tenue** |
| MC6 | refus « digest mismatch » | refus « aopalliance-1.0.jar …: sha256 digest mismatch », 0 fichier sous `deps/maven` | **tenue** (4 `mvn` comptés : l'enveloppe et le vrai, pour la sonde et le téléchargement) |
| MC7 | refus « unexpected file » | refus « unexpected file 'g/z/1/z-1.jar' » | **tenue** |
| MC8 | refus « mise shim? », 0 `mvn` | refus (la cale mène à `…/mise`), 0 `mvn` | **tenue** |
| MC9 | 0 `.tmp-maven` | 0 dans tous les cas | **tenue** |
| MC10 | refus de l'entrée (« coordinates not in a plain form »), 0 `mvn` | refus du paquet, 0 `mvn`. Le motif est cherché à tort dans le journal (vide). Dans `closure.json`, l'entrée `spring-boot-starter-webmvc@${env.HOME}` est refusée par « coordinates not in a plain form, or other than the address … » | **tenue** (défaut du banc : le motif est maintenant cherché dans `closure.json`) |

**Correction de MC1** :
- test d'abord (`6b1450c8`) ;
- puis code : la sonde tourne dans un dossier qui porte un `.mvn` vide, comme le projet (MR-1).

Le passage 2 du banc doit montrer **0** accès au `.mvn` parent.

## Banc du chapitre, passage 2, et Konflux Maven seul (binaire `f986e09c`, code de `3fec290e`)

- **`maven_closure.sh`** : 2026-12-18T09:42:44Z → 09:48:04Z ([resultats/maven-closure-2.txt](resultats/maven-closure-2.txt)).
  **Toutes tenues**.
  - MC1 : code 0, 1008 fichiers, empreinte `981321da…`, agent non déclenché, **0 accès au `.mvn` parent** (correction de la
    sonde tenue), `.m2` sous `.tmp-maven/0/home` seulement.
  - MC2 à MC10 : mêmes résultats qu'au passage 1. MC10 trouve maintenant le refus « coordinates not in a plain form » dans
    `closure.json`.
  - MC8 : la cale mène maintenant à `mise/2026.12.10` (mise mis à jour par Homebrew depuis le 14/12, c'était `2026.12.7`) :
    même refus.
- **`konflux_maven.sh` seul** (fin 2026-12-18T09:49:31Z, [resultats/konflux-maven-40a.txt](resultats/konflux-maven-40a.txt)) :
  mêmes lignes qu'au rejeu 39 (l. 100-104 du journal) :
  - prefetch code 0, complément lu ;
  - 1 fichier garde le chemin d'écriture, comme avant ;
  - « Loaded 1008 trusted checksums », BUILD SUCCESS ;
  - témoin refusé (« Checksum validation failed »).
- **Sortie de `closure read`** : la marque `MavenLock` n'y paraît pas (clés inchangées), donc `diff_lecteurs` n'est pas touché.

## Prédictions du rejeu 40 (écrites avant son lancement)

Référence : [resultats/rejeu-final-39.log](resultats/rejeu-final-39.log) (`1f3ef374`, 71 min 39 s).

| Code | Prédiction |
|---|---|
| R40-1 | code 0 ; « tests go : paquets ok 19 » ; binaire du rejeu égal à `f986e09c…` (même code, même chaîne) |
| R40-2 | `diff_fermetures` : « bilan : 43 cas égaux sur 43 » inchangé. `maven_e2e` reçoit maintenant le complément des deux côtés et reste égal, avec 1008 fichiers au lieu de 636 et 372 refus de chaque côté |
| R40-3 | `pieces_e_types` : lignes Maven (l. 46-49 au 39) identiques, « maven fermeture : 1008 files, 116202331 bytes, 1009 components, 4074 edges, 0 refused » |
| R40-4 | `konflux_maven` : lignes 100-104 du 39 identiques |
| R40-5 | nouvelle section `maven-closure` : mêmes lignes que le passage 2, aux chemins et aux numéros de processus près |
| R40-6 | toutes les autres lignes égales au 39, aux aléas connus près (verdicts du rejeu 39 : port 443 à 52, « 2 sorties » de l'oracle sur `meme-contenu`, ordre de `doublon-url`, MT-403 client, MT-403 pnpm, MT-faux pnpm, `pnpm-altere`, PW4b, `vcs_url` des sources générées) et aux heures, dossiers et sommes près |
| R40-7 | durée : 71 min 39 s, plus ~5 min 20 s de `maven_closure`, plus ~1 min 30 s de mvn réseau ailleurs, soit environ 78 min (± 10 min) |

Avant le lancement : `df` relevé (134 Go libres sur `/home`) ; vérifier qu'aucune mise à jour de mise ou de Homebrew ne tourne
(leçon du rejeu 19).

## Vérifications avant le rejeu 40 (relecture du conseiller, 2026-12-18)

1. **Sortie dont le chemin porte un blanc ou une virgule : défaut réel, corrigé.**
   - **Mesure** : `closure fetch` avec une sortie sous `…/a b,c/` donne le code 2. Le refus est trompeur : « Maven ? found …:
     Could not find or load main class b,c.out..tmp-maven.0.probe-home ». `bin/mvn` développe `MAVEN_OPTS` sans guillemets
     (`-Duser.home=…`), et la valeur de `maven.repo.local.tail` est une liste séparée par des virgules.
   - **Correction** : tests d'abord (`ea389f75`), puis code : `MavenPathCheck` refuse, avant la sonde, un chemin de sortie qui
     porte un blanc, une virgule, `$`, un guillemet, une barre inverse, un accent grave ou un caractère de contrôle.
   - **Après correction** (binaire `c64ec116`) : refus « the output path … holds a blank, a comma or a character Maven's
     launcher would interpret », 0 lancement de `mvn`.
   - **Prix** : une sortie placée sous un tel chemin est refusée pour Maven. C'est un choix de session, à valider.
2. **R40-2 jouée seule** : `diff_fermetures.py` sur `maven_e2e`, avec le binaire `c64ec116`, réseau ouvert
   ([resultats/diff-maven-40a.txt](resultats/diff-maven-40a.txt)) :
   - oracle : code 0 en 25,2 s, 1008 fichiers, 0 refus ; closure : code 0 en 35,2 s, 1008 fichiers, 0 refus ;
   - `deps/` égaux (1008 fichiers) ; `closure.json` égal octet pour octet à `fermeture.json` traduit ; `bom.json` égal hors
     ajouts ;
   - « bilan : 1 cas égaux sur 1 ».
3. **Erratum** du cadrage : la correction « seul type de la façade » n'avait pas été dite au propriétaire (voir le cadrage).

**R40-1 corrigée** : le binaire attendu du rejeu est `c64ec116…` (code de ce commit). `maven_closure.sh` n'est pas rejoué seul
pour la porte du chemin : son cas ne tombe dans aucun MC, et le rejeu le jouera entier avec ce binaire.

## Rejeu 40 (2026-12-18, de 09:56:09Z à 10:57:51Z)

Journal : [resultats/rejeu-final-40.log](resultats/rejeu-final-40.log) (`$HOME` remplacé par `~`), commit `24ae02db`, code 0.
Diff entier avec le 39 lu (304 lignes de `diff`).

| Code | Mesure | Verdict |
|---|---|---|
| R40-1 | code 0 ; « tests go : paquets ok 19 » ; binaire `c64ec116…` | **tenue** (prédiction corrigée) |
| R40-2 | « bilan : 41 cas égaux sur 43 ; écarts : ['ruby/arturo', 'ruby/propshaft'] » ; `maven_e2e` égal (1008 fichiers des deux côtés, 0 refus, `closure.json` égal octet pour octet, `bom.json` égal hors ajouts) | **démentie** par l'hôte (voir plus bas), tenue pour Maven |
| R40-3 | lignes Maven identiques au 39, plus une ligne nouvelle avant elles : « maven: ., mvn with maven-dependency-plugin 3.11.0, 1008 files for mvn » (journal de closure, `maven.go:664`, comme la ligne « yarn 1: … » au-dessus) | **tenue**, avec une ligne en plus non prédite |
| R40-4 | lignes de `konflux_maven` absentes du diff : identiques | **tenue** |
| R40-5 | section `maven-closure` égale ligne pour ligne à [resultats/maven-closure-2.txt](resultats/maven-closure-2.txt) (sans même normaliser les chemins) | **tenue** |
| R40-6 | voir plus bas : tous les cas bundler et PW2 changent, par l'hôte ; le reste dans les aléas connus | **démentie en partie** |
| R40-7 | 61 min 42 s, sous la borne basse (68 min) | **démentie** ; la part des cas bundler arrêtés à la porte n'est pas chiffrée (N) |

### Cause des écarts hors Maven : mise à niveau de la distribution de l'hôte

- **Origine** (relevée après la relecture du conseiller) : ce n'est pas une transaction `apt upgrade` (`history.log` ne porte
  ni rubygems ni pip le 15/12), mais une mise à niveau de la distribution : le journal système montre, le 15/12 à 15:40:30
  (heure locale), `sudo` lancé par le propriétaire sur `/tmp/ubuntu-release-upgrader-…/stonking --frontend=DistUpgradeViewText`.
  `dpkg.log` compte 1551 lignes `upgrade` de 15:45 à 15:59. L'hôte est maintenant « Ubuntu 26.10 » (`lsb_release`), et ni
  rubygems 3.6.7 ni pip 25.1.1 ne sont plus dans ses dépôts (`apt-cache policy` : seul candidat 4.0.18 et 26.1.2).

- `/var/log/dpkg.log` (heure locale) : le 2026-12-15 à 15:47:42 `python3-pip-whl` et à 15:50:25 `python3-pip` passent de
  25.1.1+dfsg-1ubuntu2 à 26.1.2+dfsg-1, et à 15:50:28 `ruby-rubygems` passe de 3.6.7-2ubuntu2 à 4.0.18-1. Mesuré :
  `/usr/bin/gem --version` rend 4.0.18 ; `/usr/bin/python3.14 -m pip --version` rend 26.1.2.
- **Bundler** : la porte de closure n'admet que rubygems 3.6 (mesurée 3.6.7 au chapitre bundler). Tous les cas bundler refusent
  donc à la porte, avec « gem: /usr/bin/gem: only rubygems 3.6 is admitted (measured: 3.6.7): 4.0.18 » :
  `diff_fermetures` (`ruby/arturo`, `ruby/propshaft`), `pieces_e` (bundler et son témoin), Konflux mandataire (bundler-base,
  bundler-mesure, 332 refus de ce motif), X5 (altere, redirige, redirige-absolue, sans-repli) et MT (base, juste, sans, faux,
  403, 403q). `ruby/gemspec` et `ruby/kamal` restent égaux (refus communs sans téléchargement).
- **Contre-épreuve** : la famille ruby de `diff_fermetures`, rejouée seule avec le binaire du rejeu 39 (`471f7835`, reconstruit
  depuis `cadf84f8` : même somme), donne le même bilan, 2 sur 4, et le même motif (163 refus)
  ([resultats/ruby-40b.txt](resultats/ruby-40b.txt)). L'écart ne vient pas du code Maven.
- **PW2** : ce témoin donnait à closure le `python3` du système, dont le pip 25.1.1 était refusé (« only pip 26 is admitted »).
  Ce pip est maintenant 26.1.2 : il est admis, et PW2 passe (code 0, 1 roue). Le témoin a perdu sa cible ; `pip.go` n'a pas
  changé depuis `cadf84f8` (`git diff --stat`), il n'est donc pas rejoué seul.
- **Aléas connus** (dans R40-6) : port 443 (34 contre 32, 51 contre 52), ordre de `doublon-url`, MT-403 client, MT-403 pnpm,
  MT-faux et MT-sans pnpm, `pnpm-altere`, PW4b, PW10 (327 roues et 3 refus, déjà vus aux rejeux précédents), `vcs_url` des
  sources générées, commit des sources de `sample-app` (change à chaque rejeu), durées de yarn et pnpm.
- **Nouveau, sans effet** : mise 2026.12.10 au lieu de 2026.12.6 dans les messages des cales (CT1, PW0, MC8).

### Contrôles après le rejeu

- `nous` de `java-e2e` : 1008 OK sur 1008 ; greffon : conforme à `banc/maven-greffon.sha256`.
- Dossier du rejeu (60 Go) et banc de contre-épreuve effacés ; 132 Go libres sur `/home`.

### Ce que le rejeu 40 établit

- Le code Maven tient dans le rejeu entier : R40-1, R40-3, R40-4 et R40-5 tenues ; `maven_e2e` égal à l'oracle.
- **Le chapitre bundler est cassé par l'hôte, pas par l'outil** : rubygems 4.0.18 est refusé par la porte (comportement voulu,
  échec fermé). Rendre bundler à nouveau utilisable demande une décision du propriétaire (admettre rubygems 4.0 après mesure,
  ou fournir un rubygems 3.6 épinglé). Rien n'est fait sans lui.
- Le témoin PW2 doit retrouver une cible (un pip qui ne soit pas 26) : à décider avec le point précédent.

### Relecture du conseiller après le rejeu 40 (2026-12-18)

- **Non-régression de bundler non mesurée** : le chapitre Maven touche `fetch.go` (branche de résultat Maven insérée avant celle
  de gem), `closure.go` et `before.go`. Au rejeu 40, tous les cas bundler s'arrêtent à la porte : leurs sorties avec
  `c64ec116` ne sont donc pas comparées à celles du 39. Seuls les tests Go de gem (verts) couvrent ce chemin.
- **Aucun rubygems 3.6 sur l'hôte** (relevé sans rien installer) : `/usr/bin/gem` et `/usr/bin/gem3.3` rendent 4.0.18 ;
  `/opt/vagrant/embedded/bin/gem` 3.3.26 ; le ruby 3.4.13 de Nix (`cdx-temoin-bundler-outils`) porte rubygems 3.7.2 ; ni mise
  ni Homebrew n'ont de ruby. Les bancs bundler ne peuvent pas être rejoués avec `c64ec116` sans décision du propriétaire.
- **Écart au protocole, PW2** : le protocole voulait rejouer seul, avec le binaire de `cadf84f8`, tout banc dont une ligne hors
  Maven bouge. PW2 ne l'a pas été : `pip.go` n'a pas changé et la cause est mesurée (pip 26.1.2 du système), mais l'écart est
  dit ici.
- **Succès creux des témoins** quand la porte refuse : « X5 OK altere » et « X5 OK redirige » ne lisent que le code 5, et
  « MT-juste bundler : égal (3 fichiers) » compare deux refus. Ces lignes ne prouvent rien au rejeu 40 (reste nommé : les
  témoins devraient exiger leur motif).
- **Durées** : « 51 s contre 18 s » compare mvn à l'ancien client de closure (essai du 14/12) ; « 23,4 s contre 21,9 s » compare
  closure à l'oracle `fermer.py`, tous deux par le réseau (rejeu 40 ; l'oracle télécharge avec un cache vide, `diff_fermetures.py` l. 8). Corrigé dans l'état et l'ADR, qui les alignaient.

## Validation (2026-12-18)

Chapitre Maven validé par le propriétaire : « Je valide (Reco.) », relevé juste après la réponse : 2026-12-18T14:54:12Z, à la
question qui citait les rejeux 40 et 41 (`maven_e2e` égal à l'oracle, 1008 fichiers) et les prix (greffon de 219 fichiers en
confiance au premier usage, `SSL_CERT_FILE` non lu, redirections de Java non contrôlées, 51 s contre 18 s). Prix et choix de
session : section Maven de [etat-en-vigueur.md](etat-en-vigueur.md).
