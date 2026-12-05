# Entrées `local` de développement : cadrage et prédictions

Écrit le 2026-12-05, avant tout code. Décision du propriétaire : « On corrige d'abord » (relevé à 11:58:42Z). C'était la
réponse à une question sur le constat de [verdicts-pipfile-formes.md](verdicts-pipfile-formes.md) : une entrée `path` de
`develop` perd la propriété `dev`.

## Ce qui est mesuré avant code

Binaire `a30e1624`, construit depuis `be21f355`. Projets de [banc/local_dev.py](banc/local_dev.py). Mesures :
[resultats/local-dev-avant.txt](resultats/local-dev-avant.txt), de 12:03:06Z à 12:03:08Z.

**La règle Q10** ([predictions-prototype.md](predictions-prototype.md)) : `dev` est lu dans le verrou pour npm, pnpm,
yarn, composer, poetry et Pipfile, et aucune portée n'est devinée.

**Les lecteurs** : pour chacun des six, une entrée `local` déclarée de développement et un témoin de registre déclaré de
développement.
- **Le témoin porte `dev`** dans les six cas.
- **L'entrée `local` ne le porte jamais**, ni chez Pipfile (`develop`), ni chez composer (`packages-dev`), ni chez poetry
  (`groups = ["dev"]`), npm (`"dev": true`), pnpm (`devDependencies`) ou yarn 1 (`devDependencies`).
- **poetry `file`** (source `file`) ne porte pas `dev` non plus.
- **Où se perd `dev`** :
  - Pipfile, composer et poetry calculent la propriété de la section et ne la passent pas à l'entrée `local`. Pour poetry,
    l'entrée `file` est créée par la même ligne. Le marqueur `metapackage` de composer est dans le même cas.
  - npm, pnpm et yarn calculent `dev` par paquet, ou par atteignabilité depuis les dépendances de production.

**Le SBOM** : chaque verrou ne porte que l'entrée de développement, le fetch tourne hors réseau.
- **Pipfile, composer (chemin et `metapackage`), poetry `directory`** : le composant est marqué `supply-chain:internal`,
  **sans portée**. Le modèle ne donne jamais `required` à une entrée `local` (`model.go` l. 225).
- **poetry `file`** : le composant est déclaré **`required`**. Une dépendance de développement est donc écrite comme une
  dépendance requise : ce n'est pas une information perdue, c'est une portée fausse.

**Les arêtes** viennent des manifestes (`require-dev` de composer, `dev-dependencies` de uv, `devDependencies` de npm,
pnpm et yarn), pas des propriétés des entrées. Le code ne les touche pas.

**Les corpus** ([banc/alterations_local_dev.py](banc/alterations_local_dev.py),
[resultats/local-dev-alterations.txt](resultats/local-dev-alterations.txt)) :
- Les 5 cas Pipfile, composer et poetry du banc des lecteurs, et leurs 300 altérations, ne donnent aucune entrée `local` (ni
  `file` de poetry).
- L'inventaire `file` du 04/12 n'a aucune entrée poetry.

## Règle proposée

Dans les lecteurs Pipfile, composer et poetry, toute entrée `local` reçoit les propriétés de sa section, comme les autres
entrées du même lecteur. Pour poetry, cela vaut aussi pour l'entrée `file`, créée par la même ligne. Les entrées visées :
- **Pipfile** : `path` de `develop`.
- **composer** : chemin et `metapackage` de `packages-dev`.
- **poetry** : `directory` et `file` d'un groupe autre que `main`, ou de `category = "dev"`.

**Effet attendu dans le SBOM** : le composant gagne la propriété `supply-chain:dev` et la portée `excluded`. Les deux
apparaissent aussi dans le commentaire du paquet SPDX. Pour poetry `file`, la portée passe de `required` à `excluded`.
Rien d'autre ne change.

**Choix de session, à valider par le propriétaire** :
- **Périmètre** : Pipfile, composer et poetry. Ta réponse ne visait que Pipfile ; composer et poetry ont le même défaut, la
  même correction d'une ligne, et aucune entrée touchée dans les corpus.
- **npm, pnpm et yarn restent hors du chapitre**, constat à part. Les corpus en portent 88 entrées `local` (bundler mis à
  part : npm 47, yarn 32, pnpm 9), et leur `dev` est calculé par paquet ou par atteignabilité, pas lu dans une section. Y
  toucher changerait les sorties de corpus égales à l'oracle. C'est à décider à part. *Correction du 2026-12-05 ([cadrage-local-dev-js.md](cadrage-local-dev-js.md))* : sur ces 88 entrées, 68 sont des
  projets ; seuls 20 paquets locaux sont des dépendances (npm 14, yarn 6), et un seul serait `dev` (react).
- **La condition `Source != "local"` du modèle ne change pas** : une entrée `local` de production reste sans portée, alors
  qu'une entrée `local` de développement sera `excluded`. Cette asymétrie est gardée et notée comme limite ; sa raison n'est
  pas écrite dans les documents.

## Prédictions

| N° | Prédiction |
|---|---|
| D1 | `local_dev.py`, lecteurs : les entrées `lib` de pipfile, composer, poetry-directory et poetry-file portent `['dev']`. npm, pnpm et yarn1 sont inchangés : `lib` sans propriété, témoins avec `dev` |
| D2 | `local_dev.py`, SBOM :<br>- pipfile, composer, composer-meta et poetry-directory : le composant porte `supply-chain:dev` et `supply-chain:internal`, avec la portée `excluded` ;<br>- poetry-file : `supply-chain:dev`, portée `excluded` au lieu de `required` ;<br>- dans le SPDX, le commentaire porte `supply-chain:dev=true` et `scope=excluded`. |
| D3 | `local_dev.py` contre la référence `a30e1624` : `closure.json` identique (`cmp`). `bom.json` et `bom.spdx.json` identiques une fois retirés `supply-chain:dev` et la portée de `lib` |
| D4 | `pipfile_formes.sh` : **le témoin `path-dev` change**, comme annoncé. Il devient une attente : `read.json` porte `dev`, et le composant `x` du `bom.json` a la portée `excluded`. Les quatre autres témoins restent identiques à la référence. Les autres lignes sont inchangées |
| D5 | Tests Go : un test vérifie `dev` sur ces entrées des trois lecteurs, et l'absence de `dev` sur les mêmes entrées en section de production. Les tests existants passent sans retouche |
| D6 | Rejeu final : aucun KO. Lecteurs (432 sur 432 ; 251 cas, 0 écart), altérations sans écart, pièce R à 43 sur 43, `local_racine.sh` inchangé (ses entrées sont en section de production) |

## Limites connues avant code

- **Verrous écrits à la main** : aucun corpus ne porte de telles entrées, et composer, poetry et pipenv ne sont pas installés.
- **npm, pnpm et yarn** : hors du chapitre, voir les choix de session.
- **Asymétrie de portée des entrées `local`** : voir les choix de session.
- **Textes à corriger** dans le commit du code : la phrase du README « still loses `dev` » et la limite correspondante de
  [verdicts-pipfile-formes.md](verdicts-pipfile-formes.md).
- **Référence** : le dossier de référence de `pipfile_formes.sh` a été effacé. Il est reconstruit depuis `be21f355`
  (binaire `a30e1624`) avant de jouer le banc.
