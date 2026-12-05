# Entrées `local` de développement : verdicts

Mesures du 2026-12-05 (`date -u`). Le cadrage et les prédictions ont été commités avant le code
([cadrage-local-dev.md](cadrage-local-dev.md), `653d9f70`, 12:03:46Z). Le code, le test et les bancs sont dans `0b1e6c65`
(12:05:05Z). Décision du propriétaire : « On corrige d'abord » (relevé à 11:58:42Z).

**Règle** : dans les lecteurs Pipfile, composer et poetry, une entrée `local` reçoit les propriétés de sa section, comme les
autres entrées du même lecteur. Pour poetry, c'est aussi le cas de l'entrée `file`, créée par la même ligne. Quatre appels
changent dans `beyond_hermeto.go` : composer chemin, composer `metapackage`, poetry `directory` et `file`, Pipfile `path`.

## Mesures

- Binaire `807ee710`, construit depuis l'arbre que `0b1e6c65` commite ensuite.
- Référence : binaire `a30e1624`, construit depuis `be21f355`.
- [resultats/local-dev-1.txt](resultats/local-dev-1.txt), de 12:04:41Z à 12:04:43Z.
- [resultats/pipfile-formes-3.txt](resultats/pipfile-formes-3.txt).

| N° | Résultat |
|---|---|
| D1 | Les entrées `lib` de pipfile, composer, poetry-directory et poetry-file portent `['dev']`. npm, pnpm et yarn1 sont inchangés : `lib` sans propriété, témoins avec `dev` (identiques à [resultats/local-dev-avant.txt](resultats/local-dev-avant.txt)) |
| D2 | **SBOM** :<br>- pipfile, composer, composer-meta et poetry-directory : `supply-chain:dev` et `supply-chain:internal`, portée `excluded` ;<br>- poetry-file : `supply-chain:dev` et `supply-chain:to-complete`, portée `excluded`, au lieu de `required` avant ;<br>- SPDX : le commentaire du paquet porte `supply-chain:dev=true` et `scope=excluded`. |
| D3 | Pour les cinq cas, contre la référence : `closure.json` identique ; `bom.json` et `bom.spdx.json` identiques une fois retirés `supply-chain:dev` et la portée de `lib` |
| D4 | `pipfile_formes.sh` contre une référence reconstruite depuis `be21f355` : 18 OK, aucun KO, `file-http` en information. `path-dev` est désormais une attente : `dev` dans `read.json`, composant `x` de portée `excluded` (`supply-chain:dev`, `supply-chain:internal`). Les quatre autres témoins sont identiques à la référence. Avec l'ancien binaire, `path-dev` donne KO (« props [] ; composant x : None ['supply-chain:internal'] ») |
| D5 | `TestLocalEntriesDev`, 11 cas : `dev` présent en section de développement (Pipfile `develop` ; composer `packages-dev`, chemin et `metapackage` ; poetry `groups = ["dev"]` et `category = "dev"`, `directory` et `file`), absent en section de production. Les tests existants passent sans retouche ; les 16 paquets de tests Go passent. **Témoin** : avec l'ancien lecteur remis un instant, le test échoue 6 fois, une fois par cas de développement |
| D6 | Rejeu final sur `0b1e6c65`, de 12:29:24Z à 12:54:29Z, binaire `807ee710` ([resultats/rejeu-final-17.log](resultats/rejeu-final-17.log)). **Aucun KO.** Comparé au rejeu 15 (heures, dossiers, empreintes et noms temporaires neutralisés), seules diffèrent : le commit du rejeu ; les deux « source : commit » de `konflux_e2e.sh` ; une durée de yarn ; `path-dev`, de « INFO » à « OK » (attente de D4) ; les 27 lignes de `local_dev.py`, égales à [resultats/local-dev-1.txt](resultats/local-dev-1.txt) sans les comparaisons à la référence. Les 16 paquets de tests Go passent ; pièce R à 43 sur 43 ; 432 valeurs égales sur 432 ; lecteurs (251 cas) et altérations (13 980 cas) sans écart ; `local_racine.sh` identique. **Premier essai, rejeu 16** ([resultats/rejeu-final-16.log](resultats/rejeu-final-16.log), dès 12:05:07Z) : arrêté au banc pnpm SPDX par un disque plein (« Aucun espace disponible sur le périphérique »). Les cinq dossiers de rejeu de la session (environ 21 Go chacun) avaient rempli `/home`. Ils ont été effacés (100 Go libérés), puis le rejeu 17 a été relancé sur le même commit. Ce qui précédait l'arrêt était identique au rejeu 15 |

**Entrée présente dans les deux sections** (mesurée après le rejeu, sur avis du conseiller, binaire `807ee710` ;
[resultats/local-dev-deux-sections.txt](resultats/local-dev-deux-sections.txt)) :
- **Le risque** : une entrée `local` de production ne protège pas de `excluded` dans le modèle. Si elle se fondait avec la
  même entrée de développement, une dépendance de production pourrait sortir en `excluded`.
- **La mesure** : `lib` est déclarée dans `default` et `develop` (Pipfile), ou dans `packages` et `packages-dev` (composer).
  - La lecture rend les deux entrées, l'une sans `dev`, l'autre avec.
  - Le composant `lib` du `bom.json` sort **sans portée et sans `supply-chain:dev`**, comme avant ce chapitre.
  - Le témoin `r` (git), présent dans les deux sections, sort en `required`.
- **Bilan** : aucune portée fausse n'est introduite. Le mécanisme qui ne garde pas `dev` (fusion des deux entrées) n'est pas
  lu.
- **Pipfile** : avec un témoin de registre, le fetch hors réseau échoue avant le SBOM. La mesure Pipfile prend donc un témoin
  git.

## Écarts

- **Avec l'oracle `fermer.py`** : voulu ; il garde ces entrées sans `dev`. Les corpus n'en portent aucune (5 cas, 300
  altérations), donc le banc des lecteurs n'en voit rien.
- **Choix de session, validés par le propriétaire** : « Oui je valide » (2026-12-05, relevé à 13:10:16Z), en réponse à « Tu valides les trois choix tels quels, ou tu préfères qu'on ouvre ensuite le chapitre `required` pour les paquets internes de production ? », après
  une explication de l'asymétrie de portée. Une portée absente vaut `required` pour le lecteur du SBOM, d'après le schéma
  CycloneDX 1.6 (« If scope is not specified, 'required' scope SHOULD be assumed », `default: required`) :
  - le périmètre étendu à composer et poetry ;
  - npm, pnpm et yarn laissés hors du chapitre, en constat à part ;
  - la condition `Source != "local"` du modèle inchangée.

## Limites

- **Verrous écrits à la main** : composer, poetry et pipenv ne sont pas installés.
- **Le rejeu ne juge pas D1 à D3** : `local_dev.py` n'écrit ni OK ni KO, donc « aucun KO » ne les couvre pas. Ils sont couverts
  par `TestLocalEntriesDev`, par `path-dev` de `pipfile_formes.sh` et par la lecture de [resultats/local-dev-1.txt](resultats/local-dev-1.txt).
- **Asymétrie de portée** : une entrée `local` de production reste sans portée, alors qu'une entrée `local` de développement
  est désormais `excluded`. La raison de la condition du modèle n'est pas écrite dans les documents.
- **Constat à part** : les entrées `local` de npm, pnpm et yarn ne portent toujours pas `dev`. Cela concerne 88 entrées des
  corpus, égales à l'oracle. *Correction du 2026-12-05 ([cadrage-local-dev-js.md](cadrage-local-dev-js.md))* : sur ces 88 entrées, 68 sont des
  projets ; seuls 20 paquets locaux sont des dépendances (npm 14, yarn 6), et un seul serait `dev` (react).
