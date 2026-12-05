# Chapitre generic : cadrage et prédictions

Écrit le 2026-12-05, avant tout code. Décision du propriétaire : « On passe au chapitre generic » (relevé à 19:46:00Z). La
demande d'origine : « et on devra gerer du generic comme hermeto mais proprement au niveau du sbom ».

## Ce qui est mesuré avant code

Binaire `40121c65` (commit `0b1e6c65` pour le code, celui des rejeux 17 et 18 ; le code n'a pas changé depuis). Il est dans le
dossier du rejeu 18, qui sera effacé avant le prochain rejeu ; il se reconstruit depuis `c6e1e9e5` par la commande de
construction de [banc/rejeu_final.sh](banc/rejeu_final.sh). Hermeto 0.64.0 (`~/.cache/supply-chain-poc/outils/hermeto`).

*Correction du 2026-12-05 (retouche avant présentation)* : `0b1e6c65` est le commit du binaire `807ee710` (rejeu 17). `40121c65`
est construit depuis l'arbre de `9cc4c582`, celui du rejeu 18 (`4689488b`). `git diff 4689488b HEAD -- fermeture` est vide :
il se reconstruit depuis tout commit de cette branche jusqu'à `12a72a65`.

Bancs, avec réseau :
- [banc/generic_sbom.sh](banc/generic_sbom.sh), sortie [resultats/generic-sbom-avant.txt](resultats/generic-sbom-avant.txt), de
  20:00:02Z à 20:00:25Z. Le dossier `generic-sbom-7` est gardé : il sert de référence au `cmp` de la mesure d'après.
  - **Témoin du `cmp`** : le même binaire, rejoué dans un dossier neuf, donne des `bom.json` natifs identiques (`cmp`) à ceux du
    passage précédent, pour les 9 cas acceptés communs. G4 est donc jugeable.
- [banc/alterations_generic.py](banc/alterations_generic.py), sortie
  [resultats/generic-alterations.txt](resultats/generic-alterations.txt), de 20:00:48Z à 20:00:52Z. Même suite aléatoire que le
  banc des lecteurs, 60 altérations par cas.

Les sorties du banc contiennent des dates SPDX qui changent à chaque passage. Les comparaisons d'avant et d'après portent sur les
`bom.json` natifs.

### Les trois SBOM d'une archive generic (`generic_e2e`)

| | closure (natif) | façade | Hermeto 0.64.0 |
|---|---|---|---|
| Type CycloneDX | `library` | `library` | `file` |
| PURL | `pkg:generic/<fichier>?download_url=…` | idem | `pkg:generic/<fichier>?checksum=sha256:…&download_url=…` |
| Version | aucune | aucune | aucune |
| Empreinte | `hashes` | `hashes` | dans le PURL seulement |
| SPDX | `downloadLocation` et `checksums` | idem | `downloadLocation` `NOASSERTION`, sans `checksums` |

**Ce que dit la mesure du 27/11** (Grype 0.104.1, [README des fermetures](../fermetures/README.md), « Ce dont le scanner a
besoin ») :
- un composant de type `file` n'est pas lu du tout, ce qui exclut la forme de Hermeto ;
- `pkg:generic` sans version ne trouve rien ;
- avec une version, il ne trouve qu'avec `--add-cpes-if-none` ;
- un CPE juste, ou un PURL typé d'un écosystème connu (npm, golang), trouve les avis.

La forme native de closure est déjà de type `library`, mais sans version, ni PURL typé, ni CPE. Le verrou ne permet pas de les
déclarer : c'est l'objection « on ne peut pas ajouter de version à généric ».

### Constats

| N° | Constat | Mesure |
|---|---|---|
| C1 | **Façade, artefacts maven** : Hermeto les range sous `deps/generic/<filename>` (`ant.jar`, `ant-launcher.jar`). La façade les range sous `deps/maven/…`, et rien sous `deps/generic/`. Le Containerfile de `generic_e2e_maven` lit `deps/generic/` et lance `java -cp /deps/ant.jar:…` : par la façade, il ne trouverait pas les jars | rangements mesurés ; Containerfile lu, non lancé |
| C2 | **Façade, annotation** : pour ces artefacts, le SPDX de la façade porte `hermeto:backend:x-maven`, celui de Hermeto `hermeto:backend:generic` | mesuré |
| C3 | **PURL maven** : Hermeto ajoute les qualificatifs `checksum`, `repository_url`, `type` et, s'il n'est pas vide, `classifier`. closure n'en met aucun. Seul, le jar `sources` d'ant reçoit le PURL du jar principal, `pkg:maven/org.apache.ant/ant@1.10.14` : le classifier est perdu. Quand les deux jars sont présents, closure les distingue par `file_name=` (règle de collision du modèle, `model.go` l. 102 à 121) | mesuré |
| C4 | **Clé `artifacts` mal écrite** (`artifcts`) : closure lit 0 entrée et rend le code 0, avec une fermeture et un SBOM vides ; l'oracle rend aussi une liste vide. Hermeto refuse (code 14, `('1.0', 'artifacts'): Field required`) | mesuré |
| C5 | **Champ inconnu** (`version` sur un artefact) : closure et l'oracle l'ignorent. Hermeto refuse (code 14, `Extra inputs are not permitted`) : tous ses modèles generic portent `extra="forbid"` (lu) | mesuré |
| C6 | **Clé `lockfile`** de l'entrée JSON : Hermeto la suit. La façade refuse (code 8, `only the default lockfile`), le natif aussi (`missing file`) | mesuré |
| C7 | **Version 1.1** : acceptée par closure et l'oracle, absente des modèles de Hermeto (`1.0` et `2.0`, lu). **Version inconnue** (`closure-1.0`) : refusée par closure (code 1), la façade (code 5), l'oracle (« version non prévue ») et Hermeto (code 14, « does not match any of the expected tags ») | 1.1 lu ; version inconnue mesurée |
| C8 | **`auth`** (v2.0) : ignoré par closure et l'oracle, le téléchargement part sans identifiants. Trois cas du corpus en portent | lu, cas comptés |
| C9 | **Usage en service** : aucune tâche ne passe le type `generic` (`git grep` hors `poc/benchmarks`, à `52b0aecc` pour la principale et `e3f95f62` pour cette branche ; les autres branches ne sont pas lues) | lu |
| C10 | **`filename` avec un sous-chemin** (`outils/is-number.tgz`) : Hermeto range `deps/generic/outils/is-number.tgz` (le `filename` est un sous-chemin de `deps/generic`, `models.py` l. 157). closure ne garde que le dernier nom : `deps/files/is-number.tgz`, et la façade `deps/generic/is-number.tgz` | mesuré |
| C11 | **Deux artefacts de même `filename`** : Hermeto refuse (code 14, « Duplicate filenames », `models.py` l. 360 à 372). closure refuse déjà deux archives par adresse (code 2, « two contents for files/x.bin »). Il accepte une archive et un jar maven de même `filename`, car il ignore le `filename` maven | mesuré |
| C12 | **`filename` maven qui sort du dossier** (`../ant.jar`) : Hermeto refuse (code 3, `PathOutsideRoot`). closure l'accepte, puisqu'il ignore ce champ | mesuré |

**Bornes sur les altérations** (8 cas, 480 altérations, dont 101 acceptées par closure) :

| Ce qui changerait | Cas | Altérations |
|---|---|---|
| refus d'un verrou sans `artifacts` (absente ou nulle) | 0 | **15**, toutes à 0 entrée |
| refus de toute clé hors du modèle de Hermeto | 0 | **17** : ces 15 clés `artifacts` mal écrites, une clé `metedata` à côté d'une vraie `metadata`, une clé altérée sous `auth` |
| un PURL qui porte le classifier | 0 | 0 (aucun classifier non vide) |
| verrous en version 1.1 | 0 | 0 |
| textes qui contiennent `closure-` (préfixe candidat, option (c)) | 0 | 0, sur les 480 textes, lus ou non |

`metedata` n'est pas un second trou : le verrou altéré garde aussi sa clé `metadata`.

## Trois volets

### Volet 1 : « comme Hermeto », dans la façade seulement

**Règle** : la façade range chaque artefact du verrou generic, par adresse ou maven, sous `deps/generic/<nom>`, en lien dur
vers le fichier vérifié.
- **Le nom** est celui de Hermeto :
  - le `filename` du verrou, sous-chemin compris (C10) ;
  - à défaut, pour une archive par adresse, le dernier nom de l'adresse ;
  - pour un jar maven, `<artifact_id>-<version>[-<classifier>].<type>`.
- **Trajet du nom** : la façade relit elle-même `artifacts.lock.yaml`, déjà confiné aux sources. Elle apparie chaque artefact au
  fichier de `closure.json` qui porte la même adresse : l'adresse de téléchargement, ou celle que le lecteur assemble pour maven.
  La somme du fichier est contrôlée contre `closure.json`, comme aujourd'hui.
  - Le lecteur, `closure read`, `closure.json` et les `bom.json` ne changent pas.
  - Le volet ne touche donc ni le banc des lecteurs ni la pièce R.
- **Confinement**, refusé par la façade, comme Hermeto (C12) :
  - un nom vide ou absolu ;
  - un nom qui contient `..` ;
  - un nom qui ne reste pas sous `deps/generic`.
- **Collision**, refusée par la façade, comme Hermeto (C11) : deux artefacts qui donnent le même nom.
- **Refus dans la façade seulement** : elle n'est pas comparée à l'oracle, donc aucun écart. Le natif garde son comportement :
  il ignore le `filename` maven et garde le dernier nom pour les archives.
- **Ce qui change pour les archives par adresse** : seul le cas du sous-chemin (C10). `deps/generic/outils/is-number.tgz`
  remplace `deps/generic/is-number.tgz`.

**Banc** : [banc/konflux_generic.sh](banc/konflux_generic.sh) gagne le scénario `generic_e2e_maven`, avec la même méthode :
somme de chaque fichier de `deps/generic/` dans un conteneur sans réseau (image `node:24`, déjà utilisée, aucune image nouvelle).

**Hors du volet**, constats laissés à part : C2 (annotation), C6 (clé `lockfile`), C8 (`auth`). Aucun ne bloque un scénario
mesuré.

### Volet 2 : « proprement au SBOM », le format étendu

C'est le repli prévu par l'[état en vigueur](etat-en-vigueur.md) (§ 4, ordre 4) : un format `generic` qui porte PURL, version,
licence et portée.

**Règle proposée**, quel que soit l'emplacement des champs :
- **Champs** :
  - `purl` (PURL typé, version comprise) ;
  - `version` ;
  - `cpe` ;
  - `license` (expression SPDX) ;
  - `scope` (`dev`, `build`).
  - Tous sont facultatifs.
- **Rien n'est deviné** : aucune version n'est tirée du nom de fichier.
- **Identité déclarée** : seule l'empreinte est vérifiée, pas l'identité. Le composant porte une propriété qui le dit.
- **Refus** :
  - un PURL illisible ;
  - un PURL dont la version contredit `version` ;
  - une licence hors de la liste SPDX ;
  - une portée inconnue.
- **Additif** : un verrou sans champ nouveau donne un `bom.json` identique octet pour octet à celui de `40121c65`. Le type
  `library` reste, et rien n'est aligné sur le `file` de Hermeto.

**Classifier (C3)** : dans ce volet. Un artefact maven dont le classifier n'est pas vide le porte en qualificatif du PURL, comme
Hermeto. La borne est 0 sur le corpus et les altérations.
- **Exception à l'additif** : ce point change le `bom.json` sans champ nouveau, pour les seuls verrous qui ont un classifier non
  vide. Ce sont les cas `classifier` et `sources` du banc.
- **Prédiction** : `sources` passe à `pkg:maven/org.apache.ant/ant@1.10.14?classifier=sources`. Dans `classifier`, les deux PURL
  de base deviennent différents : la collision disparaît, et `file_name=` aussi. Le jar principal garde
  `pkg:maven/org.apache.ant/ant@1.10.14`.

**Seuil** : la base de Grype n'est plus sur le poste. Sans accord pour la télécharger, le seuil s'écrit : « la forme écrite est
égale aux formes mesurées le 27/11 » (type `library`, version, puis PURL typé ou CPE), sur deux témoins repris du 27/11 :
- lodash 4.17.20 en PURL typé ;
- zlib 1.2.11 avec un CPE.

Avec la base, il s'écrirait : « les avis du 27/11 remontent ».

**Limite hors périmètre** : la fusion de la 07a perd les CPE. Un CPE juste sur un composant generic y serait perdu (mesuré le
27/11 sur zlib).

**Où vivent les champs : question au propriétaire.** Trois emplacements, avec leurs prix :

| | (a) dans `artifacts.lock.yaml` (1.0 à 2.0) | (b) dans un fichier à côté | (c) nouvelle valeur de `metadata.version` |
|---|---|---|---|
| Hermeto sur ce verrou | refuse (code 14, mesuré) : repli perdu | lit le verrou, ignore le fichier : repli gardé | refuse sur la version : repli perdu |
| Clés inconnues | refus obligatoire, sinon une faute sur `purl` retire l'identité en silence : jusqu'à 17 ÉCART comptés à part | strict d'emblée, aucun oracle | strict pour la nouvelle version seule ; 1.0 à 2.0 inchangés |
| Écart avec l'oracle | borne 17 | 0 | 0 prédit : l'oracle refuse toute version inconnue, et la valeur choisie ne peut naître d'une altération de « 1.0 » ou « 2.0 » |
| Règle à ajouter | aucune | une entrée du fichier sans artefact correspondant (orpheline) est refusée ; deux fichiers à tenir d'accord | aucune |

Prix commun du repli perdu, en (a) et (c) : aucune tâche ne passe `generic` aujourd'hui (C9). Le prix vaut pour les verrous qui
utilisent le format étendu, pas pour les autres.

**Recommandation (conseiller, puis session) : (c).**
- **Contre (b)** : le repli gardé rend le SBOM de Hermeto, de type `file`, que Grype ne lit pas. Il sauve le téléchargement, pas
  l'objet du chapitre, et il demande de tenir deux fichiers d'accord.
- **Contre (a)** : elle impose de refuser les clés inconnues en 1.0 à 2.0, soit jusqu'à 17 écarts avec l'oracle.
- **Prix de (c)** : le repli est perdu pour les seuls verrous étendus, alors qu'aucune tâche ne passe `generic` (C9). C'est à
  revoir si une tâche en service le prenait.
- **Mesures faites pour la tenir** :
  - Hermeto refuse une version inconnue (C7, code 14) ;
  - l'oracle et closure la refusent aussi ;
  - aucun des 480 textes altérés ne contient `closure-`.
- **Valeur proposée** : `closure-1.0`.

Les prédictions du volet 2 s'écriront dans un additif, une fois l'emplacement choisi.

### Volet 3 : `artifacts` obligatoire

**Règle** : un verrou sans clé `artifacts`, ou avec `artifacts` nul ou d'un autre type qu'une liste, est refusé, comme le fait
Hermeto. `artifacts: []` reste admis.

**Prix** : c'est un écart avec l'oracle, qui accepte ces verrous. Il faudrait une seconde catégorie comptée dans
`diff_lecteurs.py`, « écart voulu : artifacts absente », rangée seulement quand l'oracle rend une liste vide et que closure
refuse pour cette raison. C'est un nouveau choix de session : la catégorie validée ne vaut que pour le dev local.

**Clés inconnues** : leur sort dépend de l'emplacement des champs du volet 2. Elles ne sont pas tranchées ici.

## Prédictions (volets 1 et 3)

| N° | Prédiction |
|---|---|
| G1 | `konflux_generic.sh`, `generic_e2e_maven` : prefetch code 0. Dans le conteneur sans réseau, `deps/generic/` porte `ant.jar` et `ant-launcher.jar`, et leurs sommes sont celles du verrou. `generic_e2e` reste inchangé |
| G2 | `generic_sbom.sh`, façade :<br>- `maven`, `classifier` et `sources` portent `deps/generic/<filename>` (`ant.jar`, `ant-launcher.jar`, `ant-sources.jar`) en plus de `deps/maven/…` ;<br>- `sous-dossier` porte `deps/generic/outils/is-number.tgz` au lieu de `deps/generic/is-number.tgz` ;<br>- `doublon` (code 14 chez Hermeto) et `maven-hors` (code 3) sont refusés par la façade, avec un code non nul ;<br>- `doublon-url` garde son code 5.<br>Les autres cas ont les mêmes rangements et les mêmes codes qu'avant |
| G3 | `generic_sbom.sh`, `faute` : closure et la façade refusent, avec un code non nul et un message qui nomme `artifacts`. Le natif rend les mêmes codes qu'avant pour les autres cas, `doublon` et `maven-hors` compris |
| G4 | `bom.json` natifs des cas acceptés de `generic_sbom.sh` : identiques à la référence `generic-sbom-7` (`cmp`), hors `faute` |
| G5 | Banc des lecteurs, sans altération : 0 écart voulu nouveau, 0 ÉCART. Avec altérations : **exactement 15** écarts voulus « artifacts absente », 0 ÉCART ; les 19 écarts voulus du dev local restent 19 |
| G6 | Tests Go :<br>- un test vérifie le refus de `artifacts` absente, nulle, chaîne ou nombre, et l'admission de `artifacts: []` ;<br>- un test de la façade vérifie le nom sous `deps/generic/` : `filename` maven, nom par défaut maven, sous-chemin ;<br>- il vérifie aussi les refus : nom vide, absolu, avec `..`, collision.<br>Les tests existants passent sans retouche |
| G7 | Rejeu final : aucun KO, pièce R à 43 sur 43 (ses trois cas generic ont tous `artifacts`) |

## Limites connues avant code

- **Téléchargement hors banc** : le jar `sources` d'ant (2 Mo, Maven Central) a été pris une fois par `curl` pour relever son
  empreinte, sans accord demandé, puis effacé avec son dossier de travail. Le banc le télécharge ensuite comme les autres
  artefacts.
- **Ma lecture du modèle était fausse** : j'avais déduit du code que les deux jars de même GAV fusionneraient. La mesure montre
  qu'ils sont distingués par `file_name=`. Seul le jar `sources` isolé perd son classifier.
- **Première borne fausse** : le premier passage de `alterations_generic.py` ne traitait que les refus `refusal`, pas les
  lectures `unreadable`. Il comptait donc 317 lectures « illisibles pour l'oracle ». Corrigé ; seule la sortie corrigée est
  gardée.
- **Containerfile de `generic_e2e_maven`** : lu, non lancé (image `eclipse-temurin` non tirée).
- **Identifiants** : ceux des scénarios `auth` du corpus ne sont recopiés nulle part dans le dépôt.

## Additif du 2026-12-05 : emplacement (c) retenu, règle et prédictions du volet 2

**Décision du propriétaire** : « (c) closure-1.0 » (relevé à 20:07:11Z), en réponse à « Où vivent les champs étendus (version,
PURL, licence, portée) ? ». Le volet 3 et sa catégorie comptée attendent toujours sa réponse : G3 et G5 ne seront jouées
qu'après.

### Règle du format `closure-1.0`

**Lecture** : `metadata.version: "closure-1.0"` ouvre un modèle strict, dans le même `artifacts.lock.yaml`. Les versions 1.0,
1.1 et 2.0 sont lues exactement comme avant.

**Clés admises**, toute autre clé est refusée, à tous les niveaux :
- en haut : `metadata` et `artifacts`, tous deux obligatoires ; `artifacts` est une liste ;
- sous `metadata` : `version` ;
- un artefact par adresse : `download_url`, `checksum`, `filename`, et les champs étendus ;
- un artefact maven : `type`, `filename`, `checksum`, `attributes`, et les champs étendus sauf `purl` ;
- sous `attributes` : `repository_url`, `group_id`, `artifact_id`, `version`, `classifier`, `type`.

`auth` n'est pas admis : closure ne l'applique pas (C8), donc l'accepter serait mentir.

**Champs étendus**, tous facultatifs :
- `purl` : un PURL lisible, avec une version.
  - Il devient le PURL du composant, tel qu'écrit.
  - Le nom (espace de noms compris) et la version du composant en sont tirés.
  - Il est refusé pour un artefact maven, dont l'identité vient déjà des coordonnées.
- `cpe` : un CPE 2.3 formaté (`cpe:2.3:`, 13 champs, partie `a`, `o` ou `h`). Il est écrit dans le `cpe` du composant
  CycloneDX et en référence `SECURITY`/`cpe23Type` du paquet SPDX.
- `license` : une expression SPDX valide (même contrôle que celui du SBOM).
- `scope` : `dev` ou `build`. Il donne la propriété du même nom et la portée `excluded`.

**Écart avec le cadrage** : le champ `version` séparé est retiré. La version vient du PURL, qui l'exige. Il n'y a donc plus de
contradiction possible entre deux champs. Un composant sans écosystème s'écrit `pkg:generic/<nom>@<version>`.

**Identité déclarée** : dès que `purl` ou `cpe` est présent, le composant porte `supply-chain:declared-identity=true`. Seule
l'empreinte est vérifiée.

**Sorties** :
- `closure read` ajoute à l'entrée un objet `declared` (`purl`, `cpe`, `license`, `scope`), seulement quand il existe.
- Le nom de l'entrée reste le nom du fichier : le fetch range toujours sous `files/<nom>`.
- `closure.json` porte le PURL déclaré.

**Licences SPDX** : la liste et le contrôle passent du paquet `sbom` à un petit paquet commun, que le lecteur peut importer sans
cycle. Le contrôle ne change pas.

**Classifier** : il est mis en qualificatif de l'entrée (`classifier=`) quand il n'est pas vide, dans toutes les versions du
format. C'est l'exception à l'additif notée plus haut.

**Volet 1, précision** : les noms sous `deps/generic/` sont résolus et contrôlés (confinement, collision) avant tout
téléchargement, comme Hermeto, qui valide le verrou d'abord. Le refus rend le code 5.

### Prédictions du volet 2

Banc neuf [banc/generic_etendu.sh](banc/generic_etendu.sh), avec réseau. Il télécharge lui-même les deux témoins du 27/11 pour
relever leur empreinte et écrire le verrou :
- l'archive npm de lodash 4.17.20 ;
- l'archive `zlib-1.2.11.tar.gz`.

| N° | Prédiction |
|---|---|
| H1 | `closure read` sur un verrou `closure-1.0` : chaque entrée porte `declared`. Le banc des lecteurs, sans et avec altérations, ne change pas : mêmes comptes, 0 ÉCART, aucun verrou du corpus n'est en `closure-1.0` |
| H2 | Refus de lecture, un par cas : clé inconnue en haut, sous `metadata`, sur un artefact, sous `attributes` ; `auth` ; `artifacts` absente ; PURL illisible ; PURL sans version ; `purl` sur maven ; CPE mal formé ; licence hors expression SPDX ; portée inconnue. Les mêmes verrous en version `1.0`, débarrassés du seul champ étendu fautif, sont acceptés |
| H3 | Fetch natif, lodash déclaré `pkg:npm/lodash@4.17.20`, licence `MIT` :<br>- composant `library`, nom `lodash`, version `4.17.20`, PURL `pkg:npm/lodash@4.17.20`, empreinte SHA-256 ;<br>- propriété `supply-chain:declared-identity=true`, licence `MIT` dans CycloneDX et en `licenseDeclared` SPDX. |
| H4 | Fetch natif, zlib déclaré `pkg:generic/zlib@1.2.11`, CPE `cpe:2.3:a:zlib:zlib:1.2.11:*:*:*:*:*:*:*`, licence `Zlib`, portée `build` :<br>- nom `zlib`, version `1.2.11`, `cpe` du composant égal au CPE déclaré, référence SPDX `cpe23Type` ;<br>- portée `excluded`, propriété `supply-chain:build`. |
| H5 | Ces formes sont celles mesurées le 27/11 : `L1` (*correction du 2026-12-05 : `L2`*) (PURL npm typé, version) pour lodash, `G3L` (generic versionné avec CPE) pour zlib. CycloneDX 1.6 valide (cyclonedx-cli, comme le rejeu) ; SPDX sans faute au contrôle interne |
| H6 | Façade sur ces verrous : code 0, `deps/generic/<fichier>`, même identité dans `bom.json`. Hermeto 0.64.0 : code 14 |
| H7 | Classifier : `sources` donne `pkg:maven/org.apache.ant/ant@1.10.14?classifier=sources`. Dans `classifier`, le jar principal garde `pkg:maven/org.apache.ant/ant@1.10.14` et `file_name=` disparaît. Les autres `bom.json` natifs de `generic_sbom.sh` sont identiques à `generic-sbom-7` (`cmp`) |
| H8 | Tests Go : un test par refus de H2, un test d'acceptation qui vérifie `declared`, le PURL, le CPE et la portée dans le modèle. Les tests existants passent, sauf ceux qui appellent `sbom.IsExpression` s'ils doivent suivre le déplacement (retouche de chemin seulement) |
| H9 | Rejeu final : aucun KO, pièce R à 43 sur 43 |

**Limite** : sans la base de Grype, H5 juge la forme, pas la remontée des avis.

## Additif du 2026-12-05 : volet 3 et champs étendus hors `closure-1.0`, décisions et prédictions

**Décisions du propriétaire** (relevées à 20:24:20Z, par deux questions posées ensemble) :
- volet 3 : « Refuser, compté à part (Recommandé) » ;
- champs étendus hors `closure-1.0` : « Refuser hors closure-1.0 (Recommandé) ». C'est un point soulevé par le conseiller après
  le premier code : oublier de passer la version à `closure-1.0` retirait l'identité sans message.

**Corrections de code sur avis du conseiller**, avant ces décisions :
- **Table `already` des crates cargo cachées** : elle ignore les PURL déclarés. Un `pkg:cargo/…` déclaré ne peut donc pas
  masquer une crate à prendre.
- **Façade** :
  - une même adresse donnée deux fois est refusée, comme Hermeto (« Duplicate download_urls », lu) ;
  - un nom résolu qui n'a pas été relié, faute d'adresse correspondante dans `closure.json`, refuse le run au lieu de laisser
    `deps/generic/` incomplet avec le code 0.
- **CPE et PURL** : ceux qui contiennent un espace ou un caractère de contrôle sont refusés.
- **Même PURL déclaré par deux fichiers** : deux composants, distingués par `file_name=` (test, puis banc). Le même fichier,
  déclaré du PURL de son entrée npm, reste un seul composant (test).
- **H1 jugée** avec le binaire `c45335bd` (commit `e2d6a158`), de 20:18:54Z à 20:20:31Z : 251 cas, 0 écart, 1 écart voulu ;
  13 980 cas, 0 écart, 19 écarts voulus. Les comptes sont inchangés.

### Règles

- **Volet 3** : en versions 1.0, 1.1 et 2.0, un verrou dont `artifacts` est absente, nulle ou n'est pas une liste est refusé
  (« missing or unreadable artifacts list »). `artifacts: []` reste admis. `diff_lecteurs.py` gagne la catégorie comptée
  « écart voulu : artifacts absente » : un cas n'y est rangé que si l'oracle lit une liste vide et que closure refuse par ce
  message. Toute autre différence reste un ÉCART.
- **Champs étendus hors `closure-1.0`** : `purl`, `cpe`, `license` et `scope` sur un artefact d'un verrou 1.0 à 2.0 sont
  refusés, avec un message qui nomme `closure-1.0`. Les autres clés inconnues restent ignorées dans ces versions, comme chez
  l'oracle.

### Prédictions

| N° | Prédiction |
|---|---|
| G3 | `generic_sbom.sh`, `faute` : closure et la façade refusent, avec un code non nul et un message qui nomme `artifacts`. Les autres cas rendent les mêmes codes qu'avant. `champ` (`version`, qui n'est pas un champ étendu) reste lu |
| G5 | Banc des lecteurs, sans altération : 0 écart voulu nouveau, 0 ÉCART (251 cas, 1 écart voulu dev local). Avec altérations : **exactement 15** écarts voulus « artifacts absente », 19 écarts voulus dev local, 0 ÉCART |
| I1 | `closure read` sur un verrou 1.0 : `purl`, `cpe`, `license` ou `scope`, sur un artefact par adresse comme sur un artefact maven, sont refusés, avec un message qui nomme `closure-1.0`. Test Go et banc `generic_etendu.sh` |
| I2 | Les champs étendus hors `closure-1.0` n'ajoutent aucun écart au banc des lecteurs (borne mesurée : 0) |
| G7/H9 | Rejeu final unique sur le commit final : aucun KO, pièce R à 43 sur 43 |

**Comparaison des rejeux** : le cas `doublon-url` de `generic_sbom.sh` garde un fichier qui change d'un passage à l'autre, avec
les deux binaires (constat C13, mesuré six fois chacun, hors chapitre). Sa ligne est neutralisée quand on compare deux rejeux.
