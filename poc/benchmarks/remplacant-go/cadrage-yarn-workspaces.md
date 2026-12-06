# Chapitre yarn 2+ workspaces : cadrage

Ouvert le 2026-12-06 sur « yarn 2+ workspaces (Recommandé) », en réponse à « Quel chapitre du remplaçant closure ouvrir
maintenant ? » (relevé `date -u` juste après la réponse : 17:48:10Z). Écrit avant tout code. Annoncé au propriétaire : mesure
côté Hermeto et cadrage d'abord, aucun code avant son accord.

## Le constat

La façade (le binaire appelé hermeto) refuse en code 8, avant toute exécution de yarn, deux choses que Hermeto 0.64.0 sert :

- l'option `workspaces` d'un paquet yarn (« the workspaces option is not served by closure ») ;
- tout projet yarn 2+ dont le `package.json` déclare des espaces de travail (« projects with workspaces are not served by
  closure »).

Ces deux portes viennent du chapitre yarn ([cadrage-yarn.md](cadrage-yarn.md), conception 1 : « pas d'option `workspaces` » ;
[verdicts-yarn.md](verdicts-yarn.md), limites). Le natif (`closure fetch`, `closure read`), lui, lit déjà les espaces de
travail et l'option, comme l'oracle.

## Ce que fait Hermeto (lu, `hermeto/core/package_managers/javascript/yarn/`)

- **Entrée** (`models/input.py` l. 441-452) : `workspaces` est une liste de noms d'espaces de travail, ou `null`. Une liste vide
  est refusée.
- **Sans option** (`resolver.py` l. 199-206, `main.py` l. 473-492) : `yarn info --all --recursive --cache --json`, puis
  `yarn install --mode skip-build`.
- **Avec option** (`main.py` l. 197-201, 457-490 ; `resolver.py` l. 209-222) :
  - yarn 4 exigé ;
  - `yarn workspace <nom> info --recursive …` pour chaque nom, avec dédoublonnage ;
  - les scripts sont retirés du `package.json` racine et de ceux des espaces de travail du premier niveau, puis
    `yarn workspaces focus <noms…>` est lancé.
  - Motif écrit dans le code : `focus` n'accepte pas `--mode skip-build`, et `enableScripts: false` ne couvre pas les scripts
    des espaces de travail.
- **Confinement** (`main.py` l. 436-454) : un motif d'espace de travail qui sort de la source est refusé.

Scénarios du corpus de Hermeto :

- deux projets yarn 4 déclarent des espaces de travail : `yarn_v4` (4.5.2, protocoles que closure refuse déjà) et
  `yarn_e2e_workspace_focus` (4.14.1) ;
- six projets yarn 3.6.1 en déclarent aussi. La façade les refuse aujourd'hui par la porte des espaces de travail, qui passe
  avant celle de `packageManager` ; après le chapitre, ils resteront refusés, par la porte `packageManager`.

Aucun autre projet yarn 2+ à espaces de travail dans les corpus du banc (Traefik n'en déclare pas).

## Mesures avant code

Banc `banc/yw_avant.sh`, binaire `64714372` (celui du rejeu 22, code de `23149728`), Hermeto 0.64.0, yarn 4.18.0 (cache
corepack du banc). Deux passages :

- [resultats/yw-avant-1.txt](resultats/yw-avant-1.txt), 17:54:24Z-17:54:45Z (PURL coupés au `?`) ;
- [resultats/yw-avant-2.txt](resultats/yw-avant-2.txt), 17:59:20Z-17:59:59Z : banc complété (PURL entiers, lectures
  natives, partie E), partie A identique au premier passage.

Source : copie de `yarn_e2e_workspace_focus` (racine `root` et quatre espaces de travail, `app`, `shared`, `tooling`,
`unrelated`). Aucun fichier du scénario n'est dans git. La copie est changée sur quatre points :

- `yarnPath` est retiré (closure le refuse ; il exécuterait le `.cjs` du dépôt) ;
- `packageManager` passe en 4.18.0 (4.14.1 est absent du cache, et le télécharger demanderait ton accord) ;
- `yarn.lock` passe de `version: 9` à `version: 10`. C'est la seule ligne que yarn 4.18.0 change (mesuré : `YN0028`, diff
  d'une ligne) ;
- les scripts deviennent des canaris qui écrivent un fichier.

### A. Scripts des espaces de travail, yarn 4.18.0 seul

Réglages de `runYarn`, mais registre public (pas la boucle locale), sous `strace -f -e execve`.

| Passage | Canaris déclenchés | Verrou |
|---|---|---|
| `install --immutable --mode skip-build`, `enableScripts: false` (la façade aujourd'hui) | 0 | inchangé |
| témoin : `install --immutable`, `enableScripts: true` | 13 (racine et les quatre espaces de travail) | inchangé |
| `install --immutable`, `enableScripts: false` | **13** : `enableScripts` ne coupe pas ces scripts | inchangé |
| `install --immutable --mode skip-build`, `enableScripts: true` | 0 : `skip-build` les coupe | inchangé |
| `workspaces focus app`, `enableScripts: false` | **9** (`app`, `shared`, `tooling`) | inchangé |
| `workspaces focus app`, scripts retirés | 0 | inchangé |

Zips du cache : les six paquets du registre pour `install`, les quatre de la fermeture de `app` pour `focus` (`is-number`
6.0.0 et 7.0.0, `is-odd`, `ms`).

### E. Scripts des dépendances sous `focus`

Les paquets du scénario n'ont pas de script d'installation (non vérifié à l'écriture ; vérifié ensuite sur les six zips du rejeu 23, voir l'additif), donc la partie A ne juge pas ceux des dépendances. La mesure est
faite sur Traefik `webui`, où `msw` et `unrs-resolver` en ont un :

- `yarn workspaces focus traefik-proxy-dashboard` (l'espace racine), scripts du projet retirés ;
- sous `unshare -rn`, avec le registre du banc qui sert la fermeture Traefik du rejeu 22.

| Passage | postinstall de dépendances exécutés | Verrou |
|---|---|---|
| `enableScripts: false` | **0 sur 2** | inchangé (622 zips) |
| témoin : `enableScripts: true` | 2 sur 2 | inchangé (622 zips) |

Sous `focus`, c'est donc `enableScripts: false` qui coupe les scripts des dépendances. Le retrait des scripts du projet coupe
ceux des espaces de travail (A).

### B. Hermeto 0.64.0 et la façade d'aujourd'hui

| Entrée | Hermeto 0.64.0 | Façade | Natif (`read`, `fetch`) |
|---|---|---|---|
| sans option | code 0 ; 11 composants (`root` sans version), aucun `development` ; 6 zips ; 0 canari | code 8 | 11 entrées (`root` sans version), aucun `dev` ; 6 archives |
| `["app"]` | code 0 ; 7 composants, `ms` **et `tooling`** en `development` ; 4 zips ; 0 canari | code 8 | 7 entrées, `ms` en `dev`, **`tooling` sans `dev`** ; 4 archives |
| `["app", "shared"]` | comme `["app"]` | code 8 | comme `["app"]` |

PURL de Hermeto :

- les paquets du registre sont en `pkg:npm/<nom>@<version>` ;
- la racine et les espaces de travail portent `vcs_url=git+<origin>@<commit>` et, pour les espaces de travail, le sous-chemin
  (`#packages/app`).

**La façade n'écrit pas ce `vcs_url`** pour un paquet local npm : `pkg:npm/<nom>@<version>` et `supply-chain:internal`
(mesuré au chapitre LOCAL DEV JS, [resultats/local-dev-js-facade-avant.txt](resultats/local-dev-js-facade-avant.txt)). C'est
un écart antérieur, non inscrit jusqu'ici, laissé hors de ce chapitre.

`tooling` n'est atteint que par les `devDependencies` de `app`. Le natif ne donne jamais `dev` à un espace de travail :

- c'est le choix validé le 05/12 au chapitre LOCAL DEV JS (« racine et espaces de travail jamais ») ;
- motif écrit alors : ce sont des projets, pas des dépendances ;
- ce cadrage notait déjà que l'option « ferait de `tooling` une dépendance de développement »
  ([cadrage-local-dev-js.md](cadrage-local-dev-js.md)).

### C. Formes de l'option

| `workspaces` | Hermeto | Façade | Natif (`read`) |
|---|---|---|---|
| `[]` | code 4 (liste vide refusée) | code 8 | code 0, **aucune entrée** (oracle non mesuré) |
| `null` | code 0, comme sans option | code 4 | code 1 (« must be a list ») |
| `"app"`, `[3]` | code 4 | code 4 | code 1 |
| `["nope"]`, `["@s/x"]` | code 16 (échec de `yarn workspace … info`, après le lancement de yarn) | code 8 | refus « unknown workspace » |
| `["root"]` | code 0, `nanoid` et `root` | code 8 | `nanoid` et `root` |

## Ce qui change

1. **Les deux portes tombent** :
   - l'option `workspaces` ;
   - un projet qui déclare des espaces de travail.

   Les autres portes restent : protocoles de `yarn.lock`, liste blanche de `.yarnrc.yml` (donc `yarnPath` refusé),
   `packageManager` en `yarn@4`, liens symboliques refusés à la copie.
2. **Scripts retirés de la copie, dans les deux modes.** Avant yarn, la clé `scripts` est retirée de chaque `package.json` de
   la copie jetable (hors `node_modules`, déjà exclu de la copie).
   - Hermeto ne la retire que de la racine et du premier niveau, et seulement en `focus`.
   - Le retrait couvre aussi les espaces de travail imbriqués.
   - En mode `install`, il double `--mode skip-build`, qui est gardé.
   - Dans les deux modes, `enableScripts: false` reste posé : c'est lui qui coupe les scripts des dépendances sous `focus` (E).
3. **Sans option** : `yarn install --immutable --mode skip-build`, comme aujourd'hui.
4. **Avec option** : `yarn workspaces focus <noms…>`, avec les mêmes réglages (`enableImmutableInstalls`,
   `checksumBehavior: throw`, registre en boucle locale qui ne sert que les archives de `closure.json`), puis le même
   recontrôle des zips.
   - La lecture native restreinte donne exactement les archives dont `focus` a besoin (mesuré : 4 archives, 4 zips).
5. **Noms de l'option.** Chaque nom doit avoir la forme d'un nom de paquet npm et ne pas commencer par `-` ni `.`, sinon il est
   refusé en code 4.
   - Motif : les noms sont passés à yarn en arguments, et `--all` ne doit pas devenir une option.
   - La forme `reIdent` du code accepte aujourd'hui un `-` en tête.
   - Un nom inconnu est refusé par la lecture, avant tout téléchargement (code 5). Hermeto rend 16, après avoir lancé yarn.
6. **Formes de l'option**, alignées sur Hermeto à la façade et au natif :
   - `null` vaut l'absence (comme la clé `lockfile` au chapitre C6) ;
   - `[]` est refusé (code 4 à la façade, refus au natif) : écart voulu avec l'oracle (non mesuré sur `[]`) ;
   - une chaîne ou un élément non chaîne restent refusés.
   - Ces règles ne valent que pour `workspaces`. La lecture des listes (`lst` dans `packages.go`) sert aussi
     `requirements_files` et `requirements_build_files`, dont `null` et `[]` ne changent pas.
7. **Portée de `tooling`** : selon la réponse du propriétaire (ci-dessous).

## Prédictions

| N° | Prédiction | Juge |
|---|---|---|
| W1 | Façade, sans option : code 0 ; les 11 composants de Hermeto (mêmes noms et versions, `root` sans version). Seul écart de PURL : le `vcs_url` de la racine et des espaces de travail (écart antérieur, B). 6 zips, tous égaux à une somme de `yarn.lock`. 0 canari, 0 exécution de canari sous `strace` | banc après code |
| W2 | Façade, `["app"]` et `["app", "shared"]` : code 0 ; les 7 composants de Hermeto, même écart de PURL ; `ms` en `development` ; `tooling` selon la réponse du propriétaire ; 4 zips ; 0 canari | banc après code |
| W3 | Témoins des protections, sur la même source : sans le retrait des scripts, `focus` déclenche les canaris (9) ; sans `--mode skip-build` ni retrait, `install` les déclenche (13) ; sinon le 0 de W1 et W2 ne prouve rien | banc après code (yarn seul, comme A) |
| W4 | Façade : `[]`, `"app"`, `[3]`, un nom en `-…` en code 4, sans téléchargement ; `["nope"]` en code 5 avant tout téléchargement ; `null` comme sans option | banc après code |
| W5 | Natif : `null` comme sans option ; `[]` refusé ; le reste inchangé | banc après code |
| W6 | Construction hors réseau (`unshare -rn`) avec les seules variables de `generate-env` : `yarn workspaces focus app`, puis `node packages/app/index.js` rend la sortie attendue du scénario (`workspace focus works!`). Les scripts du projet peuvent tourner à la construction, hors du prefetch (le Containerfile du scénario les retire lui-même) : canaris attendus, dans un dossier à part | banc après code |
| W7 | Motif d'espace de travail hors de la source (`../x`) refusé par le natif et la façade ; espace de travail en lien symbolique refusé par la façade (copie) | banc après code |
| W8 | `yarn_canaris.sh` : la porte « workspaces » de la partie C disparaît, remplacée par W1 à W3 ; le scénario `yarn_disallowed_protocols` (yarn 3.6.1) reste refusé avant yarn, désormais par la porte `packageManager` | rejeu final |
| W9 | Tests Go : portes, retrait des scripts (imbriqués compris), commande choisie, forme des noms, formes de l'option ; chaque témoin vérifié par mutation | `go test` |
| W10 | Rejeu final sans KO : ne changent que les lignes attendues (W8, nouveau banc), plus les lignes instables déjà connues. Pièce R 43/43. Lecteurs inchangés, sauf le refus de `[]` s'il touche un verrou du corpus (à relever). Les SBOM du nouveau banc passent les contrôles SPDX et CycloneDX du rejeu | rejeu final 23 |
| W11 | Par konflux-build-cli (`KBC_PD_INPUT` avec `workspaces`, patron de `konflux_yarn.sh`) : prefetch en code 0, mêmes zips que W2. La clé passe telle quelle (lu au chapitre C6 : seule l'entrée rpm est réécrite) | banc après code |

## Choix de session, à valider

- Retrait des scripts de chaque `package.json` de la copie, dans les deux modes (Hermeto : racine et premier niveau, en `focus`
  seulement).
- Noms de l'option contrôlés en forme (pas de `-` ni de `.` en tête). Hermeto ne contrôle rien.
- Nom inconnu refusé avant tout téléchargement, en code 5 (Hermeto : 16, après yarn).
- `null` vaut l'absence ; `[]` est refusé, au natif aussi (écart avec l'oracle).
- `yarnPath` reste refusé : le scénario amont tel quel ne passe pas, même après le chapitre.
- Écart du `vcs_url` des paquets locaux : laissé hors du chapitre.
- **À trancher par le propriétaire** : la portée d'un espace de travail non retenu par l'option mais atteint seulement par des
  `devDependencies` (`tooling` pour `["app"]`).
  - **Garder « jamais `dev` »** (choix du 05/12) : `tooling` sans `development`, écart avec Hermeto.
  - **Suivre Hermeto pour les espaces non retenus** : un espace retenu par l'option (tous, sans option) reste un projet, jamais
    `dev`. Un espace non retenu mais atteint est traité comme une dépendance, `dev` s'il n'est atteint que par des
    `devDependencies`.
    - Mesuré : sans option, Hermeto ne marque aucun espace.
    - Le motif du 05/12 (des projets, pas des dépendances) ne vaut pas pour un espace que l'option écarte.

## Coût

- **Code** : la façade (`yarn.go`, `input.go`), la lecture de l'option (`packages.go`) et, selon la réponse sur `tooling`, la
  règle de portée de `lockfiles/yarn.go`.
- **Bancs** :
  - un banc après code (W1 à W7, W11), branché dans `rejeu_final.sh`, avec réseau, une minute environ (le banc d'avant a pris
    39 s) ;
  - la partie C de `yarn_canaris.sh` retouchée.
- **Rejeu** : un rejeu final (environ 21 Go et 26 min), après effacement du dossier du rejeu 22 et relevé de `df`.
- Le banc d'avant `yw_avant.sh` reste un essai ponctuel, hors rejeu. Sa partie E lit la fermeture Traefik du rejeu 22 : il ne
  rejoue plus tel quel une fois ce dossier effacé.

## Réponses du propriétaire

Relevé `date -u` juste après les réponses : 19:35:07Z.

- Portée de `tooling` : « Suivre Hermeto (Recommandé) ». Un espace retenu par l'option (tous, sans option) reste un projet,
  jamais `dev`. Un espace non retenu mais atteint est traité comme une dépendance : `dev` s'il n'est atteint que par des
  `devDependencies`. Le point 7 de « Ce qui change » et W2 s'en déduisent : `tooling` en `development` pour `["app"]`.
- Accord pour coder : « Oui, code-le (Recommandé) ». Les autres choix de session restent à valider à la fin du chapitre.

## Additif : scripts des dépendances sous `focus` et `dependenciesMeta`

Écrit avant le code de la porte, après relecture du conseiller. Essai ponctuel `banc/yw_scripts_deps.sh` (hors rejeu, comme
`c2_mobster.sh`), 20:15:24Z-20:17:05Z, [resultats/yw-scripts-deps-1.txt](resultats/yw-scripts-deps-1.txt), sur Traefik `webui`
(espace racine `traefik-proxy-dashboard`, `msw` et `unrs-resolver` ont un postinstall) :

| Cas | postinstall de dépendances exécutés |
|---|---|
| F1 : façade, `workspaces: ["traefik-proxy-dashboard"]` | 0 sur 2 |
| F2 : idem, `dependenciesMeta.msw.built: true` (verrou réécrit par yarn 4.18.0, code 0, une ligne `built: true`) | **1 sur 2** : la façade lance le postinstall de `msw` |
| F3 : témoin, yarn seul, `focus`, `enableScripts: false`, `built: true` | 1 sur 2 (`YN0007 … msw must be built`) |
| F4 : façade sans option, `built: true` (`install --mode skip-build`) | 0 sur 2 |
| F5 : façade sans l'appel de `stripScripts` (binaire hors git), scénario des espaces de travail, `["app"]` | 9 canaris ; avec l'appel : 0 |

`dependenciesMeta.<paquet>.built: true` rouvre le script d'un paquet malgré `enableScripts: false`. En `install`,
`--mode skip-build` le coupe ; `workspaces focus` n'a pas ce mode. Le code commité (`09085efe`) laisse donc passer, avec
l'option, une commande de paquet tiers. Les paquets du scénario `yarn_e2e_workspace_focus` n'ont aucun script d'installation
(vérifié sur les six zips du rejeu 23) : W1 à W3 ne jugeaient que les scripts du projet.

**Porte** : avec l'option `workspaces`, refus en code 8, avant toute exécution de yarn, si une entrée de `yarn.lock` ou le
`package.json` du paquet porte `dependenciesMeta.<nom>.built: true`. Sans l'option, rien ne change (`skip-build`, F4).

| N° | Prédiction | Juge |
|---|---|---|
| W12 | F2 : façade code 8, 0 exécution de yarn, message nommant `dependenciesMeta` et `built` ; F4 : code 0, 0 postinstall ; F1 : inchangé (code 0, 0 sur 2) ; F5 : inchangé | essai ponctuel rejoué |
| W13 | Test Go : la porte refuse `built: true` dans le verrou et dans `package.json` avec l'option, admet `built: false` et l'absence d'option ; témoin vérifié par mutation | `go test` |
| W14 | Rejeu final 24 sans KO, mêmes lignes que le rejeu 23 aux lignes instables près | rejeu final 24 |
