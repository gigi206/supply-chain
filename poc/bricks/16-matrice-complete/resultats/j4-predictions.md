# Brique 16, J4 : recherche de l'amont de l'image CentOS Stream 10 (prédictions)

Écrit le 05/12/2026, après « Rechercher l'amont (Reco.) » (réponse du propriétaire à 2026-12-05T12:18:19Z ; [`verdict-j3.md`](verdict-j3.md), question 8). **Lecture locale seulement** : dépôt, journaux archivés et fichiers gardés par J1 et J3 dans le cache de l'hôte. Aucune requête externe. Le conseiller a relu le cadrage **avant l'écriture** : critère de lien écrit avant le passage, hôtes tirés des journaux seulement, aucun téléchargement d'artefact, fenêtre et variante dites dans la question. Le script s'écrit après l'accord nommé des hôtes, et se commite avant le passage.

## Ce qui est déjà lu, sans réseau

- Historique de la config (J3, gardée) : base produite par **osbuild** le 2026-11-30T04:24:21Z, réétiquetée par buildah depuis une archive OCI le 01/12 ([`verdict-j3.md`](verdict-j3.md), section CentOS Stream).
- **`base.digest` du manifeste** (`sha256:db7fc115…`), comparé le 05/12 par script aux digests de couche du manifeste amd64 gardé par J1, aux `diff_ids` de la config gardée par J3 et au digest de la config : **égal à aucun**. Sa nature n'est pas établie (manifeste de la base, sans doute, mais non prouvé).
- **osbuild** n'a pas d'entrée au doc 04. Le précédent de debuerreotype fait porter le verdict sur l'outil qui produit l'image : **trou assumé**, J4 ne relève pas sa santé. Elle se relèvera à part, si la recherche aboutit.

## Critère de lien, fixé avant le passage

| Niveau | Ce qui le prouve | Issue (question 8) |
|---|---|---|
| **Relié** | Un digest de l'image (`base.digest`, couche, `diff_id`, config ou manifeste) retrouvé tel quel dans des métadonnées publiées par l'éditeur ; ou une déclaration de l'éditeur, sur un hôte de l'éditeur, qui nomme le dépôt de définition de cette image | Dépôt relié : grille ; compose relié : précédent Rocky |
| **Candidat non relié** | Un nom, une date ou une chaîne d'étiquette en commun, sans digest égal ni déclaration | « Rien » pour la grille ; le candidat est consigné |
| **Champs non comparables** | Sommes portant sur des fichiers compressés, ou formats différents (précédent : R4 de J3) | « Rien » |

Une chaîne retrouvée dans un dépôt est une inférence de la session : elle ne vaut pas « relié ».

## Gestes (prévus ; le script les reprendra après l'accord)

1. **G1, `composes.stream.centos.org`** (joint par J1, [`j1-sources.log`](j1-sources.log), lignes 33 à 36 ; curl, HTTPS seul, sans `-L`) :
   - relire la liste `stream-10/production/` et prendre les composes **voisins** de l'entrée d'osbuild, du 29/11 au 01/12 (le lien entre l'heure d'osbuild et un identifiant de compose n'est pas établi : rien n'est figé sur « 20261130 ») ;
   - pour chacun (3 au plus), descendre de liste en liste jusqu'aux métadonnées du compose. Les chemins internes connus de la session (`compose/metadata/`, `images.json`, `composeinfo.json`) sont **non vérifiés** : seul ce que les listes nomment est lu ;
   - fichiers lus : listes et métadonnées JSON seulement, **aucun artefact** (archive d'image, ISO, rpm). Taille lue par `HEAD` avant chaque `GET` ; refus au-delà de 5 Mo par fichier et de 20 Mo en tout ; **30 requêtes au plus** ;
   - dans les métadonnées : entrées d'image de conteneur pour x86_64 (nom, taille, sommes) ; recherche des cinq digests de l'image, lus dans les fichiers gardés, jamais recopiés.
2. **G2, `api.github.com`** (variante complète seulement ; par `gh`, sans `GITHUB_TOKEN` : les requêtes partent sous le compte GitHub du propriétaire) :
   - une recherche de code sur la chaîne exacte de l'étiquette `name` lue dans la config (2 pages au plus) ;
   - pour 5 dépôts d'organisation au plus : métadonnées du dépôt (archivé, dernier push, licence), et recherche des digests de l'image dans le fichier trouvé ;
   - **10 requêtes au plus**. Les comptes personnels s'écrivent en nombres ; seuls les dépôts d'organisation sont nommés.
3. **Hôtes** : relevés dans le mode verbeux, noms seuls, face à la liste accordée. Un hôte que J4 ne ferait que nommer (redirection) n'est pas joint ; il passe par un nouvel accord.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| S1 | La liste de `stream-10/production/` nomme au moins un compose daté du 29/11 au 01/12 | haute |
| S2 | Les listes d'un de ces composes mènent à des métadonnées JSON qui décrivent une image de conteneur x86_64 | moyenne (chemins non vérifiés) |
| S3 | Aucun des cinq digests de l'image n'apparaît tel quel dans ces métadonnées : **champs non comparables** | moyenne |
| S4 | La recherche de code trouve au moins un fichier qui porte la chaîne de l'étiquette, dans un dépôt d'organisation | moyenne |
| S5 | Aucun fichier trouvé par G2 ne porte un digest de l'image : au mieux un **candidat non relié** | haute |
| S6 | Hôtes joints : `composes.stream.centos.org` et `api.github.com` seulement ; aucune requête au-delà des bornes | haute |

**Lecture attendue si S3 et S5 tiennent** : l'issue est « Rien » ; la question suivante porte sur une décision du propriétaire ou sur l'amorçage croisé, avec le candidat consigné.

## Variantes, pour la question

| Variante | Hôtes | Ce qu'elle peut produire |
|---|---|---|
| **Complète, bornée** (G1 et G2) | `composes.stream.centos.org`, `api.github.com` | Les trois issues |
| Réduite (G1 seul) | `composes.stream.centos.org` | Pas l'issue « dépôt relié » : au mieux le compose |

**Fenêtre** : J1 voyait 15 composes, du 20/11 au 04/12. Si cette conservation d'environ deux semaines tient (non mesuré), un compose du 30/11 sort de la liste vers le 14/12 : c'est le prix d'un report.

**Portée de l'accord** : les hôtes nommés, les bornes écrites, aucun artefact. Ni pod, ni VM, ni Zot, ni signature, ni installation, ni verdict.

## Résultats (écrits le 05/12/2026, à partir de 2026-12-05T12:39:27Z)

**Passage** sur « Complète, 2 hôtes (Reco.) » (réponse à 2026-12-05T12:32:53Z), de 12:38:31Z à 12:38:42Z, code 0. Journal : [`j4-releve.log`](j4-releve.log). Script : [`j4-releve.sh`](../j4-releve.sh), `7fcf520b`, puis corrigé en `07ff2090` après la relecture du conseiller, **avant le passage** (compteur de G2, ordre de la recherche, fichier par dépôt, chaîne exacte comptée, code de sortie de curl, ordre des fichiers JSON).

| N° | Verdict | Mesure |
|---|---|---|
| S1 | **Tenue** | 15 composes listés, du `20261121.0` au `20261205.0` ; voisins : `20261129.0`, `20261130.0`, `20261201.0` |
| S2 | **Tenue** | Les listes mènent à `compose/metadata/images.json` (les chemins connus de la session existaient). Chaque compose décrit deux images de conteneur x86_64, `container-base` et `container-minimal`, au format `oci.tar`. Celle du 30/11 : `BaseOS/x86_64/images/CentOS-Stream-Container-Base-10-20261130.0.x86_64.oci.tar`, 63 692 800 octets, `mtime` 2026-11-30T04:24:01Z |
| S3 | **Tenue** | Aucun des six digests de l'image dans `images.json` ni dans `composeinfo.json` : les sommes (md5, sha1, sha256) portent sur l'archive, **champs non comparables** |
| S4 | **Non tenue pour les 4 fichiers lus** | La recherche donne 9 éléments : 4 sous des comptes personnels, **5 dans 4 dépôts d'organisation** (README, proposition, configuration de renovate). Un fichier par dépôt est lu, soit 4 ; le cinquième (un second README du même dépôt, chemin lu dans `recherche.json` sans réseau) ne l'est pas. **La chaîne exacte n'apparaît dans aucun des 4 fichiers lus** : la recherche a apparié des mots, pas la phrase. Une seule forge est cherchée : l'absence ne prouve rien ailleurs |
| S5 | **Tenue** | Aucun digest de l'image dans les 4 fichiers. Aucun n'est même un candidat : ce ne sont pas des définitions de l'image |
| S6 | **Tenue** | Hôtes joints : `composes.stream.centos.org` (15 lectures, 30 requêtes avec les HEAD) et `api.github.com` (9 requêtes) ; aucun écart ; 0 erreur de curl ; 307 462 octets lus. **La borne de G1 a été atteinte** : `composeinfo.json` du 29/11 n'est pas lu |

**Candidat consigné, non relié** : l'archive `container-base` du compose du 30/11. Son `mtime` (04:24:01Z) et l'entrée d'osbuild de l'historique de l'image (04:24:21Z) sont à **20 s d'écart, dans un ordre non expliqué** (l'archive serait antérieure à l'entrée qu'elle contiendrait) : ce n'est pas un appui. Lu ensuite sans réseau dans les métadonnées gardées : l'archive du 01/12 a un `mtime` de 2026-12-01T04:27:02Z, postérieur à la création de l'image (01:27:14Z), donc **exclue** ; celle du 29/11 (04:27:55Z) précède d'un jour l'entrée d'osbuild. Celle du 30/11 est **la seule voisine compatible**. L'image se déclare construite « FROM oci-archive ». **Au sens du critère fixé avant le passage, c'est un candidat non relié** : un nom et une date en commun, aucun digest égal ni déclaration de l'éditeur. Issue : « Rien » pour la grille.

**Écarts et rectifications.**
- Le script cherche **six** digests (l'index en plus), les prédictions en annonçaient cinq.
- G2 lit 4 dépôts (borne de 10 requêtes), pour « 5 au plus » annoncés.
- **Rectification de la question** : elle disait que la variante complète « peut produire les trois issues ». Ce n'était pas le cas pour G2 : un fichier de définition ne porte pas le digest de ce qu'il produit, et GitHub n'est pas un hôte de l'éditeur. Selon le critère écrit, G2 ne pouvait donner au mieux qu'un candidat non relié. Rien n'est requalifié.
- **Conservation des composes, lue à deux dates** : 15 composes du 20/11 au 04/12 (J1, le 04/12), puis 15 du 21/11 au 05/12 (J4, le 05/12). La liste glisse d'un compose par jour : celui du 30/11 en sortirait vers le 14/12 si le rythme tient (deux points seulement).

**Ce qui relierait le candidat** : le digest du manifeste contenu dans l'archive du 30/11, comparé à `base.digest` (`db7fc115…`), ou le `diff_id` de sa couche comparé à celui de la config. Cela demande de tirer l'archive, **un artefact de 63 692 800 octets** : hors de l'accord de J4, à une question à part.
