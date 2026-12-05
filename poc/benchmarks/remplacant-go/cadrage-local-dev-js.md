# Entrées `local` de développement de npm, pnpm et yarn : cadrage et prédictions

Écrit le 2026-12-05, avant tout code. Décision du propriétaire : « On traite d'abord tous les autres » (relevé à 13:16:33Z),
en réponse à « On passe au chapitre generic, ou on traite d'abord npm, pnpm et yarn ? ». C'est la suite de
[cadrage-local-dev.md](cadrage-local-dev.md), qui laissait ces trois lecteurs en constat à part.

## Ce qui est mesuré avant code

Binaire `807ee710` (commit `0b1e6c65`, celui du rejeu 17).

**Comment chaque lecteur décide `dev` pour ses autres entrées** (lu dans le code) :
- **npm** : le drapeau `"dev": true` du verrou, paquet par paquet.
- **pnpm** : par atteignabilité, `!serving[k]` depuis les dépendances de production des importeurs.
- **yarn 1** : `!serving[i]`, par atteignabilité, bloc par bloc.
- **yarn 2+** : `!prod[key]`, par atteignabilité depuis les espaces de travail retenus.

Les entrées `local` sont créées sans ces propriétés.

**Deux sortes d'entrées `local`** :
- **Les projets** : racine, espaces de travail, importeurs pnpm. Ce ne sont pas des dépendances, et ils ne sont pas visés.
- **Les paquets locaux pris comme dépendances**, seuls visés :
  - npm : un dossier hors `node_modules`, lié par `node_modules/<nom>` ;
  - pnpm : une résolution `directory` dans `packages` ;
  - yarn 1 : un bloc `link:` ;
  - yarn 2+ : `link:`, `portal:` et `file:` sur un dossier.

**Vrais verrous**, écrits hors réseau par les outils eux-mêmes ([banc/verrous_local_dev_js.sh](banc/verrous_local_dev_js.sh),
[resultats/local-dev-js-verrous.txt](resultats/local-dev-js-verrous.txt), de 13:21:33Z à 13:21:34Z). Outils : npm 10.9.4,
pnpm 12.26.0 et yarn 4.18.0 ; yarn 1 n'est pas présent.
- **npm** écrit `"dev": true` sur le dossier `devlib` (dépendance `file:` de `devDependencies`), rien sur `prodlib`.
  - Un espace de travail lié en `devDependencies` d'un autre (`b` pour `a`) ne porte pas `dev` : npm ne marque pas les
    espaces de travail.
- **pnpm** écrit `devlib@file:devlib` avec `resolution: {directory: devlib, type: directory}`.
- **yarn 4** écrit `devlib@link:`, `devfile@file:` (dossier) et `prodlib@portal:`. Le verrou ne porte aucune portée, elle
  vient des manifestes.
- **closure** : aucune de ces entrées `local` ne porte `dev`.

**Façade et Hermeto 0.64.0** ([resultats/local-dev-js-facade-avant.txt](resultats/local-dev-js-facade-avant.txt)), sur ces
mêmes projets :
- **npm** : Hermeto marque `devlib` par `cdx:npm:package:development=true`. La façade ne le marque pas (seulement
  `supply-chain:internal`). closure est ici **en retard sur Hermeto**.
- **pnpm** : la façade rend le code 8 (une résolution `directory` n'est pas servie). Hermeto échoue (code 15), en cherchant
  `devlib` sur le registre.
- **yarn 4** : la façade rend le code 8 (`file:` n'est pas servi). Hermeto échoue (code 16, « yarn --version » hors réseau).

**Fusion de deux entrées de même coordonnée** (lu) : `common.Merge` ne garde `dev` que si toutes les entrées le portent. Une
même dépendance présente à la fois en production et en développement ne porte donc pas `dev`. Cela explique la mesure des
« deux sections » du chapitre précédent.

**Corpus** ([banc/inventaire_local_dev.py](banc/inventaire_local_dev.py),
[resultats/local-dev-js-inventaire.txt](resultats/local-dev-js-inventaire.txt)) :
- **Entrées des corpus** : 88 entrées `local`. Ce sont 68 projets et 20 paquets locaux pris comme dépendances : npm 14, yarn 6.
  pnpm n'en a aucune, ses 9 entrées sont des importeurs.
  - L'inventaire range 13 entrées yarn dans « autre ». 7 d'entre elles sont des espaces de travail : `app`, `shared`,
    `tooling`, `unrelated`, `the-answer`, `old-man-from-scene-24`, `foo`.
  - Les 6 autres sont des dépendances : `ansi-regex`, `holy-hand-grenade`, `once`, `supports-hyperlinks`, `is-number`,
    `eslint-plugin-react-internal`.
- **npm** : aucun des 14 paquets ne porte `dev` dans son verrou.
- **yarn**, d'après les manifestes :
  - `yarn_e2e` : `link:`, `portal:` et `file:`, tous en `dependencies` de la racine, et des espaces de travail ;
  - `yarn_e2e_workspace_focus` et `yarn_classic_e2e` : des espaces de travail et un `link:` de production.
- **Une seule entrée deviendrait `dev`** : `eslint-plugin-react-internal` de react (yarn 1, `link:./scripts/eslint-rules`
  dans les `devDependencies` de la racine).
- **Aucun banc du rejeu ne passe l'option `workspaces`**, qui ferait de `tooling` (`yarn_e2e_workspace_focus`) une
  dépendance de développement.
- **react n'est pas dans la pièce R** ; il n'est que dans le corpus du banc des lecteurs.

**Altérations** ([banc/alterations_local_dev_js.py](banc/alterations_local_dev_js.py),
[resultats/local-dev-js-alterations.txt](resultats/local-dev-js-alterations.txt)) : même suite aléatoire. 176 altérations
npm, pnpm et yarn sont lues avec une entrée `local` hors racine (npm 70, pnpm 42, yarn 64), dont 19 pour react. C'est une borne
haute de ce qui peut changer.

## Règle proposée

Une entrée `local` **prise comme dépendance** reçoit le `dev` que son lecteur calcule déjà pour ses autres entrées :
- **npm** : le drapeau `dev` de son dossier dans le verrou ;
- **pnpm** : `!serving` de sa clé `packages` ;
- **yarn 1** : `!serving` de son bloc `link:` ;
- **yarn 2+** : `!prod` de sa clé, pour `link:`, `portal:` et `file:` sur un dossier.

**Ne changent pas** :
- les projets (racine, espaces de travail, importeurs) ;
- les entrées non `local` ;
- la fusion (`common.Merge`) ;
- le modèle du SBOM.

**Effet attendu dans le SBOM** :
- **npm** : la propriété `cdx:npm:package:development` (`model.go` l. 68), comme Hermeto, et la portée `excluded`.
- **pnpm et yarn** : `supply-chain:dev` et `excluded`. *Correction du 2026-12-05, après mesure* : faux. Ces lecteurs créent des entrées de type `npm` : la propriété
  est `cdx:npm:package:development`, comme pour npm ([verdicts-local-dev-js.md](verdicts-local-dev-js.md)).

**Banc des lecteurs, choix de session à valider** : c'est le premier chapitre où une sortie de corpus diffère de l'oracle.
- L'écart n'est pas masqué : `diff_lecteurs.py` gagne une catégorie comptée, « écart voulu : dev d'une entrée local ».
- Un cas y est rangé seulement si les deux listes deviennent égales une fois retiré `dev` des entrées `local` du côté Go.
- Toute autre différence reste un ÉCART.

**Correction du chapitre précédent** : [cadrage-local-dev.md](cadrage-local-dev.md) et ses verdicts disaient « 88 entrées
`local` » pour écarter npm, pnpm et yarn. Les 88 étaient surtout des projets : seuls 20 paquets locaux sont des dépendances,
et un seul serait `dev`. La raison est corrigée dans les deux textes, dans le commit de ce cadrage.

## Prédictions

| N° | Prédiction |
|---|---|
| J1 | `verrous_local_dev_js.sh` (vrais verrous) : `devlib` porte `['dev']` pour npm et pnpm ; `devlib` et `devfile` le portent pour yarn 4 ; `prodlib`, la racine et les espaces de travail (`a`, `b`) ne le portent pas |
| J2 | Façade npm : `devlib` porte `cdx:npm:package:development=true` et la portée `excluded`. pnpm et yarn 4 rendent toujours le code 8 |
| J3 | Banc des lecteurs, sans altération : **exactement 1 écart voulu** (react, `eslint-plugin-react-internal`), 0 ÉCART, les autres comptes inchangés (251 cas) |
| J4 | Altérations : au plus 176 écarts voulus, attendus parmi les 19 de react, 0 ÉCART |
| J5 | Tests Go : un test vérifie, pour npm, pnpm, yarn 1 et yarn 2+, `dev` sur le paquet local de développement, son absence sur le paquet local de production, sur la racine et sur un espace de travail lié en `devDependencies`. Les tests existants passent sans retouche |
| J6 | Rejeu final : aucun KO. Pièce R à 43 sur 43 (aucun de ses cas n'a de dépendance locale de développement). `local_dev.py` : npm, pnpm et yarn1 gardent `lib` sans `dev`, car ses verrous écrits à la main ne marquent pas `dev` comme les outils (point à lire dans la sortie) |

## Limites connues avant code

- **yarn 1** : non présent, donc mesuré seulement sur le corpus (react) et sur des verrous écrits à la main.
- **Façade** : pnpm `directory` et yarn `file:` ne sont pas servis, ce qui borne ce qu'elle montre.
- **Option `workspaces`** : non mesurée par le rejeu.
- **Asymétrie de portée** des entrées `local` : inchangée, déjà validée.
