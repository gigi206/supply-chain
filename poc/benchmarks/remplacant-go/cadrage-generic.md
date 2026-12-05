# Chapitre generic : cadrage et prédictions

Écrit le 2026-12-05, avant tout code. Décision du propriétaire : « On passe au chapitre generic » (relevé à 19:46:00Z). La
demande d'origine : « et on devra gerer du generic comme hermeto mais proprement au niveau du sbom ».

## Ce qui est mesuré avant code

Binaire `40121c65` (commit `0b1e6c65` pour le code, celui des rejeux 17 et 18 ; le code n'a pas changé depuis). Il est dans le
dossier du rejeu 18, qui sera effacé avant le prochain rejeu ; il se reconstruit depuis `c6e1e9e5` par la commande de
construction de [banc/rejeu_final.sh](banc/rejeu_final.sh). Hermeto 0.64.0 (`~/.cache/supply-chain-poc/outils/hermeto`).

Bancs, avec réseau :
- [banc/generic_sbom.sh](banc/generic_sbom.sh), sortie [resultats/generic-sbom-avant.txt](resultats/generic-sbom-avant.txt), de
  19:54:56Z à 19:55:11Z. Le dossier `generic-sbom-5` est gardé : il sert de référence au `cmp` de la mesure d'après.
- [banc/alterations_generic.py](banc/alterations_generic.py), sortie
  [resultats/generic-alterations.txt](resultats/generic-alterations.txt), de 19:55:51Z à 19:55:55Z. Même suite aléatoire que le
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
| C7 | **Version 1.1** : acceptée par closure et l'oracle, absente des modèles de Hermeto (`1.0` et `2.0`, lu) | lu |
| C8 | **`auth`** (v2.0) : ignoré par closure et l'oracle, le téléchargement part sans identifiants. Trois cas du corpus en portent | lu, cas comptés |
| C9 | **Usage en service** : aucune tâche ne passe le type `generic` (`git grep` hors `poc/benchmarks`, à `52b0aecc` pour la principale et `e3f95f62` pour cette branche ; les autres branches ne sont pas lues) | lu |

**Bornes sur les altérations** (8 cas, 480 altérations, dont 101 acceptées par closure) :

| Ce qui changerait | Cas | Altérations |
|---|---|---|
| refus d'un verrou sans `artifacts` (absente ou nulle) | 0 | **15**, toutes à 0 entrée |
| refus de toute clé hors du modèle de Hermeto | 0 | **17** : ces 15 clés `artifacts` mal écrites, une clé `metedata` à côté d'une vraie `metadata`, une clé altérée sous `auth` |
| un PURL qui porte le classifier | 0 | 0 (aucun classifier non vide) |
| verrous en version 1.1 | 0 | 0 |

`metedata` n'est pas un second trou : le verrou altéré garde aussi sa clé `metadata`.

## Trois volets

### Volet 1 : « comme Hermeto », dans la façade seulement

**Règle** : la façade range aussi les artefacts maven du verrou generic sous `deps/generic/<filename>`, en lien dur vers le
fichier vérifié, comme elle le fait déjà pour les archives par adresse. Le nom est le `filename` du verrou ; à défaut, celui de
l'adresse.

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
| G2 | `generic_sbom.sh`, façade : `maven`, `classifier` et `sources` portent `deps/generic/<filename>` en plus de `deps/maven/…`. Les autres cas ont les mêmes rangements qu'avant |
| G3 | `generic_sbom.sh`, `faute` : closure et la façade refusent, avec un code non nul et un message qui nomme `artifacts`. Les autres cas rendent les mêmes codes qu'avant |
| G4 | `bom.json` natifs des cas acceptés de `generic_sbom.sh` : identiques à la référence `generic-sbom-5` (`cmp`), hors `faute` |
| G5 | Banc des lecteurs, sans altération : 0 écart voulu nouveau, 0 ÉCART. Avec altérations : **exactement 15** écarts voulus « artifacts absente », 0 ÉCART ; les 19 écarts voulus du dev local restent 19 |
| G6 | Tests Go : un test vérifie le refus (clé absente, nulle, chaîne, nombre) et l'admission de `artifacts: []` ; un test de la façade vérifie `deps/generic/<filename>` pour un artefact maven. Les tests existants passent sans retouche |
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
