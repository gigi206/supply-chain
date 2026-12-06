# Chapitre yarn 2+ workspaces : verdicts

Cadrage et prédictions : [cadrage-yarn-workspaces.md](cadrage-yarn-workspaces.md), commités avant le code (`1c34e363`,
18:01:38Z). Réponses du propriétaire inscrites avant le code (`ca69aeb5`, 19:35:15Z ; relevé `date -u` juste après les
réponses : 19:35:07Z). Code et témoins : `09085efe` (19:39:52Z). Bancs : `50bbeab6` (19:43:08Z). Binaire des bancs d'après
code : `5d2d33de`. Après relecture du conseiller : essai ponctuel des scripts des dépendances (`31f0584e`, 20:17:50Z, porte et
prédictions W12 à W14 écrites avant le code), porte `dependenciesMeta` (`b8bb60d9`, 20:19:07Z, binaire `4050f73d`), essai
rejoué (`147e8945`, 20:20:34Z).

## Ce qui a changé

- **Façade** (le binaire appelé hermeto) : les deux portes des espaces de travail sont retirées (option `workspaces`, projet qui
  en déclare). Les autres portes restent : protocoles de `yarn.lock`, liste blanche de `.yarnrc.yml` (donc `yarnPath`),
  `packageManager` en `yarn@4`, liens symboliques.
- **Scripts** : la clé `scripts` est retirée de chaque `package.json` de la copie jetable, avant yarn, dans les deux modes.
  `enableScripts: false` reste posé.
- **Commande** : `yarn install --immutable --mode skip-build` sans option ; `yarn workspaces focus <noms…>` avec l'option.
- **Noms de l'option** : forme d'un nom de paquet, sans `-` ni `.` en tête, sinon code 4.
- **Formes** : `null` vaut l'absence ; `[]` est refusé (façade code 4, natif refus). `requirements_files` et
  `requirements_build_files` ne changent pas.
- **Porte `dependenciesMeta`** : avec l'option, un projet dont `yarn.lock` ou `package.json` marque un paquet `built: true`
  est refusé en code 8, avant yarn (`workspaces focus` n'a pas de `--mode skip-build`). Sans l'option, rien ne change.
- **Portée** (réponse « Suivre Hermeto ») : avec l'option, un espace de travail non retenu, atteint seulement par des
  `devDependencies`, reçoit `dev`. Sans option, rien ne change : chaque entrée `workspace:` du verrou est retenue.

## Verdicts

| N° | Verdict |
|---|---|
| W1 | **Tenue** ([yw-apres-2](resultats/yw-apres-2.txt), 19:42:13Z-19:42:34Z) : façade code 0, les 11 composants de Hermeto (nom, version, `development`, PURL sans qualificatifs), `root` sans version ; 6 zips égaux à ceux de Hermeto, tous égaux à une somme de `yarn.lock` ; 0 exécution de canari sous `strace`, 0 fichier canari. Seul écart : le `vcs_url` de la racine et des espaces de travail (écart antérieur) |
| W2 | **Tenue** : `["app"]` et `["app", "shared"]` en code 0, les 7 composants de Hermeto, `ms` et `tooling` en `development` comme Hermeto ; 4 zips égaux ; 0 canari ; « yarn cache: 4 zips equal to yarn.lock … 4 archives served » |
| W3 | **Tenue** : yarn seul, `focus` sans retrait des scripts : 9 canaris ; `install` sans `skip-build` ni retrait : 13 ; `focus` avec retrait : 0 |
| W4 | **Tenue** : `[]`, `"app"`, `[3]`, `["-x"]`, `["--all"]` en code 4, aucun fichier téléchargé ; `["nope"]` en code 5 (« unknown workspace »), aucun fichier ; `null` en code 0 comme sans option |
| W5 | **Tenue, jugée par lecture** : `null` comme sans option (11 entrées) ; `[]` refusé (« workspaces must not be an empty list ») ; `["app"]` : `ms` et `tooling` en `dev`. Ces lignes du banc n'ont ni OK ni KO : « aucun KO » du rejeu ne les juge pas (lignes relues dans le journal 23 ; les tests Go `TestWorkspacesForms` et `TestYarnWorkspacesOption` les jugent aussi) |
| W6 | **Tenue** : `generate-env` puis, sous `unshare -rn`, `yarn workspaces focus app` et `node packages/app/index.js` : code 0, « workspace focus works! ». Les scripts du projet tournent à la construction (9 canaris, dossier à part), comme prévu |
| W7 | **Fausse telle qu'écrite, tenue reformulée**. Écrite : « motif `../x` refusé ». Au premier passage ([yw-apres-1](resultats/yw-apres-1.txt)), ce motif, sans dossier correspondant, est admis en code 0 par le natif et la façade (yarn l'ignore, rien ne sort de la source ; Hermeto non mesuré sur ce cas). Reformulée et tenue au second passage : un espace de travail hors de la source (`../w7-x`, inscrit au verrou par yarn 4.18.0) est refusé par le natif et la façade (code 5, « path outside the sources ») ; Hermeto code 16. Un espace de travail en lien symbolique vers l'extérieur : natif et façade refusent (code 5), Hermeto aussi (code 3, `PathOutsideRoot`). Au premier passage, le cas « motif » ne testait rien (voir erreurs) |
| W8 | **Tenue** (rejeu 23) : la ligne « C workspaces » des canaris disparaît ; `yarn_disallowed_protocols` reste refusé avant yarn (0 exécution de yarn), désormais par la porte `packageManager` (« must pin yarn 4 … found "yarn@3.6.1" ») ; greffon, `yarnPath` et `exec:` toujours refusés, avec leurs témoins |
| W9 | **Tenue** : témoins `TestWorkspacesForms`, `TestYarnWorkspacesOption` (verrous écrits par yarn 4.18.0, dont un espace de travail imbriqué), `TestParseInputWorkspaces`, `TestYarnArgs`, `TestStripScripts`, `TestYarnGates` (porte retirée). 8 mutations : 7 témoins échouent ; la huitième (borne « sans option ») est muette et la borne, redondante, est retirée avant le commit. L'appel de `stripScripts` dans `runYarn`, qu'aucune mutation ne visait, a son témoin dans l'essai ponctuel (F5 : binaire sans l'appel, 9 canaris ; avec, 0). 16 paquets de tests passent ; `-race` passe sur closure, hermeto et lockfiles |
| W10 | **Tenue**. Rejeu final 23 sur `50bbeab6`, 19:43:35Z-20:09:47Z, binaire `5d2d33de` ([resultats/rejeu-final-23.log](resultats/rejeu-final-23.log)) : aucun KO (143 OK) ; 16 paquets de tests ; pièce R 43/43 ; 432/432 ; lecteurs 251/0/1/0 et 13 980/0/19/15, inchangés (aucun verrou du corpus ne passe l'option) ; SPDX 68/68 ; CycloneDX 90/90 (87 + les 3 de la façade du nouveau banc). Le SPDX de la façade n'entre pas dans le contrôle SPDX, comme aux chapitres précédents : sa forme Hermeto (nom vide, `NOASSERTION`) y donne 3 fautes voulues, relevées sur la sortie de W11. Différences avec le rejeu 22 (journaux comparés, dossier, heures et noms temporaires normalisés) : lignes de commit, de binaire et de commit des sources ; durée de yarn ; W8 ; total CycloneDX ; nouveau bloc ; lignes instables déjà connues (dossier temporaire de Hermeto, message pnpm `devlib`/`prodlib` de Hermeto, oracle du banc C13, ligne Hermeto `fichier-dossier` du banc C14, commits des `vcs_url` de `c2_backends`) |
| W12 | **Tenue** ([yw-scripts-deps-2](resultats/yw-scripts-deps-2.txt), 20:19:15Z-20:20:23Z, binaire `4050f73d`) : F2 (option et `built: true`) en code 8, 0 exécution de yarn, « dependenciesMeta marks msw built: true … not served with the workspaces option » ; F1 inchangé (code 0, 0 postinstall sur 2, 619 zips) ; F4 code 0, 0 sur 2 ; F3 (témoin, yarn seul) 1 sur 2 ; F5 inchangé. Avant la porte ([yw-scripts-deps-1](resultats/yw-scripts-deps-1.txt)) : F2 lançait le postinstall de `msw` |
| W13 | **Tenue** : `TestYarnBuiltGate` (verrou seul, `package.json` seul, les deux, `built: false`, sans option). 3 mutations (porte coupée, verrou non lu, valeur en chaîne du YAML) : toutes échouent. Le témoin a trouvé un défaut avant le commit (voir erreurs). 16 paquets de tests passent ; `-race` passe sur hermeto, lockfiles et closure |
| W14 | **Tenue**. Rejeu final 24 sur `147e8945`, 20:20:52Z-20:47:06Z, binaire `4050f73d` ([resultats/rejeu-final-24.log](resultats/rejeu-final-24.log)) : aucun KO (143 OK) ; 16 paquets de tests ; pièce R 43/43 ; 432/432 ; lecteurs 251/0/1/0 et 13 980/0/19/15 ; SPDX 68/68 ; CycloneDX 90/90. Différences avec le rejeu 23 (mêmes normalisations) : lignes de commit, de binaire et de commit des sources ; durée de yarn ; lignes instables connues (dossier temporaire de Hermeto, oracle du banc C13, commits des `vcs_url` de `c2_backends`). Le bloc du banc `yw_apres.sh` est identique |
| W11 | **Tenue** : konflux-build-cli (`KBC_PD_INPUT` avec `workspaces: ["app"]`) : prefetch code 0, les 4 zips de W2, aucun canari, `workspaces focus app` au journal. La clé passe telle quelle |

## Constats

- **PURL des paquets locaux** : Hermeto écrit `vcs_url=git+<origin>@<commit>` (et le sous-chemin) sur la racine et les espaces
  de travail ; la façade écrit `pkg:npm/<nom>@<version>` et `supply-chain:internal`. Écart antérieur (paquets locaux npm),
  inscrit ici pour la première fois, laissé hors du chapitre.
- **Scripts** : `enableScripts: false` ne coupe pas les scripts des espaces de travail du projet (13 canaris sous `install`
  sans `skip-build`, 9 sous `focus`), mais coupe ceux des dépendances sous `focus` (Traefik : 0 postinstall sur 2, témoin 2
  sur 2). D'où le retrait de la clé `scripts` de la copie.
- **Construction** : les scripts du projet tournent à la construction (W6, hors du prefetch) : ni la façade ni Hermeto ne la contrôlent. Le
  Containerfile du scénario de Hermeto les retire lui-même.
- **`dependenciesMeta.<paquet>.built: true`** rouvre le script d'un paquet malgré `enableScripts: false` (F3). `--mode
  skip-build` le coupe en `install` (F4), et `workspaces focus` n'a pas ce mode. D'où la porte. Hermeto lance lui aussi
  `focus` avec `enableScripts: false` (lu) ; son comportement avec `built: true` n'est pas mesuré.
- **Autres écritures de `built`** (seconde relecture du conseiller ; essai `banc/yw_built_formes.sh`, 20:50:04Z-20:52:06Z,
  [resultats/yw-built-formes-1.txt](resultats/yw-built-formes-1.txt), binaire `4050f73d`) : `"built": 1` et `"built": "1"`
  dans `package.json`, verrou réécrit ou non, sous l'option : code 0, 0 postinstall sur 2. yarn ne les retient pas (le verrou
  réécrit ne porte aucun `built`). Le même relevé voyait le postinstall de `msw` avec `true` avant la porte (F2).
- **Contraintes sous l'option** : un `yarn.config.cjs` canari ne se déclenche pas sous `workspaces focus` (même essai, cas K),
  comme en `install` (partie A des canaris).
- **Option `workspaces` sur un verrou yarn 1** : ignorée en silence par le natif et la façade, même avec un nom inconnu
  (code 0, toutes les entrées ; mesuré à 20:52Z sur un verrou écrit à la main). Hermeto l'ignore aussi (lu : son backend yarn
  classic ne la lit pas ; le refus « Workspace focus requires Yarn v4 » ne vise que le backend yarn 2+). Non traité dans ce
  chapitre.
- **Motif d'espace de travail sans dossier correspondant** (`../x`) : admis par le natif et la façade, puisque yarn l'ignore
  et que rien ne sort de la source ; Hermeto non mesuré sur ce cas.
- **Espace de travail imbriqué** (déclaré par un espace de travail, pas par la racine) : lu et sélectionnable par l'option
  (témoin `TestYarnWorkspacesOption`, verrou écrit par yarn 4.18.0) ; non mesuré par la façade.

## Limites

- **Un seul projet réel à espaces de travail mesuré** : le scénario `yarn_e2e_workspace_focus` de Hermeto, changé sur quatre
  points (cadrage). `yarnPath` restant refusé, le scénario tel quel ne passe pas ; `yarn_v4` est refusé pour ses protocoles.
- **yarn 4.18.0 seul** : le scénario épingle 4.14.1, absent du cache corepack (son téléchargement demanderait ton accord).
- **Hermeto mesuré avec réseau**, la façade aussi au prefetch (registre en boucle locale pour yarn, réseau pour `fetch`).
- **Pas d'essai en cluster** : konflux-build-cli est lancé sur l'hôte (W11), comme aux chapitres précédents.
- **Option `workspaces` avec un verrou yarn 1** : ignorée en silence (constat ci-dessus) ; Hermeto lu, non mesuré.
- **La porte `dependenciesMeta` n'est jugée au rejeu que par les tests Go** : l'essai `yw_scripts_deps.sh` est ponctuel, hors
  rejeu (il lit une fermeture Traefik d'un dossier de rejeu).
- **La portée des espaces non retenus écarte le natif de l'oracle gelé** ; aucun banc du rejeu ne la compare à l'oracle (aucun
  verrou du corpus ne passe l'option). Elle est jugée par les tests Go et face à Hermeto (W2).

## Choix de session (validés)

- Retrait de la clé `scripts` de chaque `package.json` de la copie, dans les deux modes (Hermeto : racine et premier niveau, en
  `focus` seulement).
- Noms de l'option contrôlés en forme (pas de `-` ni de `.` en tête, code 4) ; Hermeto ne contrôle rien.
- Nom inconnu refusé avant tout téléchargement, en code 5 (Hermeto : 16, après yarn).
- `null` vaut l'absence ; `[]` est refusé, au natif aussi (écart avec l'oracle).
- `yarnPath` reste refusé.
- Porte `dependenciesMeta` : avec l'option, `built: true` (verrou ou `package.json`) est refusé en code 8. Hermeto sert ces
  projets.
- Conséquence du retrait des scripts : un `package.json` illisible ou à clés en double, n'importe où dans la copie, fait refuser
  le paquet yarn 2+ (code 5), même sans espaces de travail. Ces projets étaient servis avant le chapitre.
- Écart du `vcs_url` des paquets locaux laissé hors du chapitre.
- Déjà tranché par le propriétaire (19:35:07Z) : portée des espaces non retenus comme Hermeto.

## Erreurs de ma part pendant le chapitre

- **Commande de paquet tiers laissée passer** : le code `09085efe`, et le rejeu 23 qui le jugeait, laissaient la façade lancer
  le postinstall d'une dépendance avec l'option et `dependenciesMeta.built: true`. Je n'avais mesuré les scripts des
  dépendances sous `focus` que sans `dependenciesMeta`, et W1 à W3 ne jugeaient que les scripts du projet (les paquets du
  scénario n'en ont pas, vérifié ensuite). Trouvé sur la relecture du conseiller, mesuré (F2), corrigé par la porte (`b8bb60d9`)
  avant toute validation, rejeu 24.
- **Valeur YAML prise pour un booléen** : le premier jet de la porte comparait `built` à `true`, alors que le lecteur YAML strict
  rend toute valeur en chaîne. Le témoin « verrou seul » a échoué avant le commit ; corrigé.

- **Premier passage de `yw_apres.sh`** : le cas « motif » de W7 (`../x`) ne correspondait à aucun dossier. yarn l'ignore,
  donc rien ne sortait de la source, et le KO ne jugeait rien. Corrigé : un vrai espace de travail hors de la source, inscrit au
  verrou par yarn. Dans le même passage, W11 s'est arrêté sur un dossier parent manquant. Les deux passages sont archivés
  ([yw-apres-1](resultats/yw-apres-1.txt), [yw-apres-2](resultats/yw-apres-2.txt)).
- **Borne redondante** : « sans option, rien ne change » était codé à part. La mutation l'a montré muet (sans option, chaque
  entrée `workspace:` du verrou est retenue), et la borne a été retirée avant le commit.
- **`defer` mal placé** dans le premier jet de la règle de portée (l'ensemble des espaces retenus aurait été rempli en fin de
  fonction) : vu à la relecture, avant compilation et tests.
- **Cadrage d'abord incomplet**, relevé par le conseiller avant le commit : scripts des dépendances sous `focus` non mesurés,
  lectures natives non archivées, PURL coupés, phrase fausse sur les projets yarn 3 (refusés alors par la porte des espaces de
  travail, pas par `packageManager`). Second passage d'avant code ([yw-avant-2](resultats/yw-avant-2.txt)) et cadrage corrigé
  avant le commit.

## Validation du propriétaire

Réponse « Je valide » à « Valides-tu ces choix ? » (relevé `date -u` juste après la réponse : 20:53:09Z) : les choix de session
ci-dessus sont validés, avec leurs conséquences (porte `dependenciesMeta`, `package.json` illisible refusé, écarts laissés hors
chapitre). Le chapitre yarn 2+ workspaces est clos.
