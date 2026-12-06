# Chapitre yarn 2+ workspaces : verdicts

Cadrage et prédictions : [cadrage-yarn-workspaces.md](cadrage-yarn-workspaces.md), commités avant le code (`1c34e363`,
18:01:38Z). Réponses du propriétaire inscrites avant le code (`ca69aeb5`, 19:35:15Z ; relevé `date -u` juste après les
réponses : 19:35:07Z). Code et témoins : `09085efe` (19:39:52Z). Bancs : `50bbeab6` (19:43:08Z). Binaire des bancs d'après
code : `5d2d33de`.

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
- **Portée** (réponse « Suivre Hermeto ») : avec l'option, un espace de travail non retenu, atteint seulement par des
  `devDependencies`, reçoit `dev`. Sans option, rien ne change : chaque entrée `workspace:` du verrou est retenue.

## Verdicts

| N° | Verdict |
|---|---|
| W1 | **Tenue** ([yw-apres-2](resultats/yw-apres-2.txt), 19:42:13Z-19:42:34Z) : façade code 0, les 11 composants de Hermeto (nom, version, `development`, PURL sans qualificatifs), `root` sans version ; 6 zips égaux à ceux de Hermeto, tous égaux à une somme de `yarn.lock` ; 0 exécution de canari sous `strace`, 0 fichier canari. Seul écart : le `vcs_url` de la racine et des espaces de travail (écart antérieur) |
| W2 | **Tenue** : `["app"]` et `["app", "shared"]` en code 0, les 7 composants de Hermeto, `ms` et `tooling` en `development` comme Hermeto ; 4 zips égaux ; 0 canari ; « yarn cache: 4 zips equal to yarn.lock … 4 archives served » |
| W3 | **Tenue** : yarn seul, `focus` sans retrait des scripts : 9 canaris ; `install` sans `skip-build` ni retrait : 13 ; `focus` avec retrait : 0 |
| W4 | **Tenue** : `[]`, `"app"`, `[3]`, `["-x"]`, `["--all"]` en code 4, aucun fichier téléchargé ; `["nope"]` en code 5 (« unknown workspace »), aucun fichier ; `null` en code 0 comme sans option |
| W5 | **Tenue** : `null` comme sans option (11 entrées) ; `[]` refusé (« workspaces must not be an empty list ») ; `["app"]` : `ms` et `tooling` en `dev` |
| W6 | **Tenue** : `generate-env` puis, sous `unshare -rn`, `yarn workspaces focus app` et `node packages/app/index.js` : code 0, « workspace focus works! ». Les scripts du projet tournent à la construction (9 canaris, dossier à part), comme prévu |
| W7 | **Tenue au second passage** : un espace de travail hors de la source (`../w7-x`, inscrit au verrou par yarn 4.18.0) est refusé par le natif et la façade (code 5, « path outside the sources ») ; Hermeto code 16. Un espace de travail en lien symbolique vers l'extérieur : natif et façade refusent (code 5), Hermeto aussi (code 3, `PathOutsideRoot`). Au premier passage, le cas « motif » ne testait rien (voir erreurs) |
| W8 | **Tenue** (rejeu 23) : la ligne « C workspaces » des canaris disparaît ; `yarn_disallowed_protocols` reste refusé avant yarn (0 exécution de yarn), désormais par la porte `packageManager` (« must pin yarn 4 … found "yarn@3.6.1" ») ; greffon, `yarnPath` et `exec:` toujours refusés, avec leurs témoins |
| W9 | **Tenue** : témoins `TestWorkspacesForms`, `TestYarnWorkspacesOption` (verrous écrits par yarn 4.18.0, dont un espace de travail imbriqué), `TestParseInputWorkspaces`, `TestYarnArgs`, `TestStripScripts`, `TestYarnGates` (porte retirée). 8 mutations : 7 témoins échouent ; la huitième (borne « sans option ») est muette et la borne, redondante, est retirée avant le commit. 16 paquets de tests passent ; `-race` passe sur closure, hermeto et lockfiles |
| W10 | **Tenue**. Rejeu final 23 sur `50bbeab6`, 19:43:35Z-20:09:47Z, binaire `5d2d33de` ([resultats/rejeu-final-23.log](resultats/rejeu-final-23.log)) : aucun KO (143 OK) ; 16 paquets de tests ; pièce R 43/43 ; 432/432 ; lecteurs 251/0/1/0 et 13 980/0/19/15, inchangés (aucun verrou du corpus ne passe l'option) ; SPDX 68/68 ; CycloneDX 90/90 (87 + les 3 de la façade du nouveau banc). Le SPDX de la façade n'entre pas dans le contrôle SPDX, comme aux chapitres précédents : sa forme Hermeto (nom vide, `NOASSERTION`) y donne 3 fautes voulues, relevées sur la sortie de W11. Différences avec le rejeu 22 (journaux comparés, dossier, heures et noms temporaires normalisés) : lignes de commit, de binaire et de commit des sources ; durée de yarn ; W8 ; total CycloneDX ; nouveau bloc ; lignes instables déjà connues (dossier temporaire de Hermeto, message pnpm `devlib`/`prodlib` de Hermeto, oracle du banc C13, ligne Hermeto `fichier-dossier` du banc C14, commits des `vcs_url` de `c2_backends`) |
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
- **Espace de travail imbriqué** (déclaré par un espace de travail, pas par la racine) : lu et sélectionnable par l'option
  (témoin `TestYarnWorkspacesOption`, verrou écrit par yarn 4.18.0) ; non mesuré par la façade.

## Limites

- **Un seul projet réel à espaces de travail mesuré** : le scénario `yarn_e2e_workspace_focus` de Hermeto, changé sur quatre
  points (cadrage). `yarnPath` restant refusé, le scénario tel quel ne passe pas ; `yarn_v4` est refusé pour ses protocoles.
- **yarn 4.18.0 seul** : le scénario épingle 4.14.1, absent du cache corepack (son téléchargement demanderait ton accord).
- **Hermeto mesuré avec réseau**, la façade aussi au prefetch (registre en boucle locale pour yarn, réseau pour `fetch`).
- **Pas d'essai en cluster** : konflux-build-cli est lancé sur l'hôte (W11), comme aux chapitres précédents.

## Choix de session, à valider

- Retrait de la clé `scripts` de chaque `package.json` de la copie, dans les deux modes (Hermeto : racine et premier niveau, en
  `focus` seulement).
- Noms de l'option contrôlés en forme (pas de `-` ni de `.` en tête, code 4) ; Hermeto ne contrôle rien.
- Nom inconnu refusé avant tout téléchargement, en code 5 (Hermeto : 16, après yarn).
- `null` vaut l'absence ; `[]` est refusé, au natif aussi (écart avec l'oracle).
- `yarnPath` reste refusé.
- Écart du `vcs_url` des paquets locaux laissé hors du chapitre.
- Déjà tranché par le propriétaire (19:35:07Z) : portée des espaces non retenus comme Hermeto.

## Erreurs de ma part pendant le chapitre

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
