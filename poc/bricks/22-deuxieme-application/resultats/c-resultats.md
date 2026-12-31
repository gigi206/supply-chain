# Étape C : résultats (31/12/2026)

valkey 9.2.2 construit sur l'hôte par la tâche commune, sans modifier son code. Prédictions : [c-predictions.md](c-predictions.md). Ni VM, ni cluster, ni Zot, ni signature. Seul le tirage des sources a joint le réseau (`github.com`, « 1 », verbatim, 2026-12-31T15:36:22Z).

## En bref

- **Reproductible** : deux constructions, même image au bit près, `c80e5126f02c76b6002a99dc8133099411e8fb12b78683696b64dc60210e5a2e`.
- **Elle marche** : le serveur démarre dans la racine de son image, répond à `PING`, écrit, lit et exécute un script Lua.
- **valkey reste invisible au scan**, et le garde-fou du scan ne s'en aperçoit pas : choix 6, plus bas.
- **La glibc livrée dans l'image a 28 avis, dont 14 déjà corrigés par Debian, 0 KEV.** Elle était invisible elle aussi ; la recette la rend visible, sans toucher au scan.

## Prédictions

| N° | Résultat | Preuve |
|---|---|---|
| C-1 | Tenue : 9.2.2, commit `c949477343c6fcdd984530d905f8b73f35951da8`. Signature du commit présente, **non vérifiée** | [tirage](c-valkey-tirer.log) |
| C-2 | Tenue : pas de sous-module ; seul appel au réseau, `gtest-parallel`, pour les tests | [tirage](c-valkey-tirer.log) |
| C-3 | Tenue : construit sans `python3` | [construction](b-taches-construire-valkey-passage6.log) |
| C-4 | Tenue : `PING`, écriture, lecture, Lua, arrêt propre | [essai](c-valkey-essai-passage2.log) |
| C-5 | Tenue, alors que la confiance était faible : constructions de 15:49:47Z et 15:52:04Z identiques | [1](b-taches-construire-valkey-passage6.log), [2](b-taches-construire-valkey-passage7.log) |
| C-6 | Tenue : 2 385 Mo sur 4 096 | mêmes journaux |
| C-7 | Tenue : aucun paquet nommé valkey | [essai](c-valkey-essai-passage2.log) |

**Pourquoi c'est reproductible** : `src/mkreleasehdr.sh` inscrirait le nom de la machine et l'heure, sauf si `SOURCE_DATE_EPOCH` est donné ; la recette le donne. jemalloc mesurait le processeur de la machine de construction (48 bits d'adresse) ; la recette fixe cette valeur et deux autres.

Une première recette donnait `32b71aee`, trois fois, dont une à deux processeurs et une avec les valeurs de jemalloc fixées. L'image a changé quand les fiches Debian ont été ajoutées ; les programmes `valkey-server` et `valkey-cli` viennent des mêmes commandes.

**Limite de C-5** : même machine, même noyau, à deux minutes d'intervalle. Le rejeu dans la VM de replay (étape E) dira le reste.

## Ce que le scan voit

| Mesure | Résultat | Preuve |
|---|---|---|
| Image, chaîne en service | valkey absent. Avant les fiches Debian, un seul paquet vu : `gcc-14`, par une note laissée dans `libgcc_s` | [essai 1](c-valkey-essai.log) |
| Garde-fou de `scanner.sh` (au moins un paquet versionné) | **Il laisse passer** : `gcc-14` lui suffit. Le README prévoyait un refus probable ; c'était faux | [complément](c-valkey-choix6-passage2.log) |
| Note standard inscrite dans le binaire | Syft nomme valkey, Grype rend 0 avis pour la 8.0.0 : Syft 1.38.0 n'en reprend pas le CPE | [note](c-valkey-note-passage2.log) |
| Syft plus récent (1.46.0, dans le cache) | Il a un détecteur de valkey, mais il cherche la marque que `SOURCE_DATE_EPOCH` retire : 0 trouvée dans notre binaire. Essai de son expression seule, pas de l'outil | [complément](c-valkey-choix6-passage2.log) |
| SBOM posé dans l'image, options actuelles de Syft | 0 paquet : il n'est pas lu | [SBOM](c-valkey-sbom.log) |
| SBOM posé dans l'image, une option de Syft en plus | valkey 8.0.0 (faux exprès) : **19 avis** | [SBOM](c-valkey-sbom.log) |
| Même chose, chaîne entière, outil de fusion actuel | **0 avis** : l'outil de fusion jette le CPE | [chaîne](c-valkey-chaine.log) |
| Même chose, outil de fusion corrigé ([correctif](../correctifs/scan-outil.patch), non appliqué) | **19 avis** ; valkey 9.2.2 présent, 0 avis ; fusion de `sample-app` inchangée | [chaîne](c-valkey-chaine.log) |
| L'option de Syft, sur l'image de caddy | Mêmes 148 paquets avec et sans | [complément](c-valkey-choix6-passage2.log) |

Base Grype du 30/11 pour toutes ces mesures : les comptes seront autres avec une base récente.

**Avis à prévoir au vrai scan** (aucun KEV ; la porte ne refuse que les KEV sans VEX valide) :

- **glibc `2.41-12+deb13u4`** : 28 avis, dont 14 corrigés dans `deb13u5`, deux « High » compris (CVE-2026-5435, CVE-2026-19499). Elle vient de l'image de build, qui date de la 06. La mettre à jour demande une image de build neuve, donc un téléchargement chez Debian : à décider avant l'étape D.
- **gcc** : 7 avis, comptés deux fois (`gcc-14` et `libgcc-s1`).
- **Sources de valkey** : 9 avis sur deux outils d'aide au développement (`utils/`), absents de l'image.
- **Lua 5.1.5**, si elle est déclarée : 2 avis. La copie de valkey est peut-être déjà corrigée : non vérifié.

## Choix 6 : rendre valkey visible au scan

| | 1. Un SBOM dans l'image, écrit par la recette | 2. Un composant ajouté par le scan, lu dans la déclaration | 3. Rien |
|---|---|---|---|
| Principe | La recette écrit valkey, sa version et son CPE dans un fichier de l'image ; Syft le lit | Le scan ajoute au SBOM ce que la déclaration annonce | Réserve inscrite |
| Mesuré | Oui, chaîne entière sur l'hôte : 19 avis pour une version ancienne | Non | Oui : 0 avis |
| Ce qui lie le nom à l'image | Le fichier est **dans** l'image signée. La recette refuse de construire si la version n'est pas celle des sources, et la règle de l'étape B lie la recette à l'application | La déclaration seule ; rien dans l'image | — |
| Bibliothèques copiées dans valkey | Peuvent y figurer (Lua, jemalloc, lz4) | Possible, dans la déclaration | Invisibles |
| À changer dans le scan en service | Une option de Syft et l'outil de fusion : une image d'outils neuve, pour **tous** les scans | Le script et l'outil de fusion, avec un paramètre de plus | Rien |
| Seuil de la brique | Atteignable | Atteignable | **Point 1 non atteint** |

**Avis : 1.** C'est la seule voie mesurée, et l'information voyage avec l'image.

- **Limite** : ce SBOM est déclaré par la recette, pas observé dans le programme. Une recette fausse mais approuvée donnerait un SBOM faux.
- **À ajouter avec 1 ou 2** : le scan doit refuser une image dont le SBOM ne nomme pas l'application déclarée. Le garde-fou actuel ne le fait pas.
- **CPE de jemalloc et de lz4** : 0 avis, sans témoin positif. Ils sont peut-être mal écrits ; à vérifier avant de les inscrire.
- **Ce que ce choix n'autorise pas** : la nouvelle image d'outils et la retouche du scan en service se demanderont à l'étape E.

**Écarté** : déclarer valkey comme paquet Debian ou Bitnami. Le scan le verrait peut-être sans rien changer, mais ce serait une fausse identité dans un document signé.

## Écarts

- Essai de la note : premier passage arrêté, chemin de la base mal formé ([journal](c-valkey-note.log)).
- Complément du choix 6 : premier passage arrêté, image de caddy cherchée dans un dossier que j'avais effacé ([journal](c-valkey-choix6.log)).

## Limites

- L'hôte n'est ni Kata ni BuildKit v0.34.1 ; rien n'est passé par Tekton ni par la vraie porte.
- Tests de valkey non joués ; TLS absent.
- `sample-app` : fusion relue sur un SBOM de la 07a à 4 composants, pas sur l'image en service.
