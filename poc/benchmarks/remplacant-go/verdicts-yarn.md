# yarn 2+ exécuté au prefetch, sans commande tierce : verdicts

Mesures du 2026-12-04, de 15:50Z à 16:12:15Z (`date -u`). Cadrage, prédictions et additif à l'ADR 0009 commités avant le code
(`9cb6cb4a`) ; code `internal/hermeto/yarn.go` (`2ec0d9e5`). Décisions du propriétaire : « Exécuter yarn » et « mais comme
les autres gestionnaires de paquets il faut s'assurer de bloquer les commandes des paquets tiers ! ».

Cas : Traefik `webui`, yarn 4.18.0 (`packageManager` épinglé par sha512, installé par la tâche `outils:yarn`). Le
`.yarnrc.yml` du projet a deux clés, `nodeLinker` et `enableScripts: false`. Le complément des 45 paquets de plateforme est
posé en `closure-supplement.json`.

## Ce que yarn reçoit

- **Portes**, avant toute exécution de yarn (même `--version`) :
  - protocoles de `yarn.lock` : `npm:`, `workspace:`, et `patch:` sur `npm:` ;
  - clés de `.yarnrc.yml` : liste blanche ;
  - `packageManager` : `yarn@4.x` ;
  - pas de workspaces.
- **Copie jetable des sources**, avec `.yarnrc.yml` réécrit (clés admises du projet, plus les réglages de l'outil).
- **Environnement vidé** : seuls `PATH` et `COREPACK_*` passent ; `HOME` est neuf.
- **Commande** : `install --immutable --mode skip-build`, avec `enableScripts: false`, `enableConstraintsChecks: false` et
  `checksumBehavior: throw`.
- **Réseau** : un registre en boucle locale (port éphémère) qui ne sert que les archives de `deps/npm`, recontrôlées contre
  `closure.json`.
- **Après** : chaque zip du cache est recontrôlé contre `yarn.lock`.

## Mesures

| N° | Résultat |
|---|---|
| préalable | La somme de `yarn.lock` est le sha512 du zip du cache : 619 sur 619. 3 zips sur 622 n'ont pas de somme (paquets de plateforme conditionnels) ; leur seule preuve est l'empreinte de l'archive vérifiée par `fetch`. |
| Y1 | konflux-build-cli, `{"type": "yarn"}` : prefetch code 0, « 619 zips equal to yarn.lock, 3 conditional without checksum, 619 archives served ». Construction hors réseau (`unshare -rn`) avec `prefetch.env` seul (les quatre variables de Hermeto), sans registre, sortie déplacée vers le point de montage annoncé : `yarn install --immutable` code 0, 426 entrées dans `node_modules` (autant qu'avec le registre du banc). Aucun chemin d'écriture dans `deps/yarn` ni dans `prefetch.env`. |
| Y2 | Somme de `react-icons` contredite dans `yarn.lock` : yarn refuse au prefetch (« YN0018 … doesn't match the expected checksum »), code 1, aucun `bom.json`. |
| Y3 | Zip de `react-icons` du miroir changé après `generate-env` : yarn refuse à la construction (« YN0018 … »). L'état 1 a donc un témoin. |
| Y4 A | Passage protégé, tout le prefetch sous `strace -f -e execve`, projet augmenté d'un `postinstall` racine et d'un `yarn.config.cjs`, chacun écrivant un canari : code 0, **5 exécutions en tout**, toutes de yarn lui-même (closure, lanceur corepack, node pour `--version` puis `install`) ; **aucune commande de paquet, aucun fichier canari**. Les deux dépendances à script (`msw`, `unrs-resolver`) n'ont rien exécuté. |
| Y4 B | Témoins positifs, yarn seul sur la même fermeture, une protection coupée à la fois. Scripts et construction remis : les 2 `postinstall` de dépendances s'exécutent (`napi-postinstall unrs-resolver`, `node -e import('./config/scripts/postinstall.js')`, qui lance à son tour `msw init`) et le canari racine est écrit. Contraintes remises : le canari de `yarn.config.cjs` est écrit. |
| Y4 C | Portes : greffon, `yarnPath`, protocole `exec:` et workspaces sont refusés (code 8) **sans que yarn soit lancé** (0 exécution de yarn dans la trace). Témoins : yarn lancé directement avec la clé exécute le code canari du greffon et celui de `yarnPath`. Le protocole `exec:` n'a pas de témoin positif (il faudrait un verrou cohérent qui l'utilise). |
| Y5 | yarn n'a besoin de rien hors boucle locale : la mesure préalable a tourné sous `unshare -rn`, avec seulement le registre en boucle locale. Cela ne prouve pas qu'il en est empêché : dans un pod Konflux, rien n'isole le réseau de yarn ; seul son `.yarnrc.yml` réécrit le dirige vers la boucle locale. |

## Défauts trouvés en route

- Préfixe des zips conditionnels : le nom du zip garde le `@` de la portée (`@rolldown-binding-…`). Le premier essai Y1 a été
  refusé par le recontrôle ; corrigé.
- Banc : binaire appelé sous le nom `hermeto` avec la sous-commande `hermeto` en plus ; arguments tronqués par `strace`
  (32 caractères par défaut), d'où un compte de témoins faux (1 sur 2) ; motif de recherche non conforme à la forme de
  `strace`. Corrigés.

## Limites

- L'image de la tâche devra porter node et corepack, et pouvoir obtenir la version de yarn épinglée. Le banc l'a déjà
  installée ; dans Konflux, corepack la téléchargerait au prefetch.
- Le cache est celui de l'architecture du prefetch.
- yarn 2 et 3 sont refusés (non mesurés), ainsi que les workspaces.
  *Note du 2026-12-06 :* les workspaces sont servis depuis le chapitre yarn 2+ workspaces
  ([verdicts-yarn-workspaces.md](verdicts-yarn-workspaces.md)) ; yarn 2 et 3 restent refusés.
- Le réseau de yarn au prefetch n'est pas isolé par l'outil (voir Y5).
- Les entrées `patch:` du verrou (4 : fsevents, resolve deux fois, typescript) sont toutes des correctifs intégrés à yarn (`optional!builtin<compat/…>`) ;
  les correctifs de fichiers du projet ne sont pas mesurés.
- `closure env` par défaut ne sert pas yarn 2+ : seule la façade hermeto exécute yarn.

## Rejeu final (Y6)

`rejeu_final.sh` sur `2ec0d9e5`, de 16:14:45Z à 16:40:23Z, binaire `3111cba5`
([resultats/rejeu-final-8.log](resultats/rejeu-final-8.log)) : pièce R 43 sur 43, lecteurs et sondes sans écart, tous les
bancs tenus. Y1, Y2, Y3 et les canaris (A : 5 exécutions, 0 commande de paquet ; B : 2 `postinstall` sur 2 et les deux
canaris quand la protection est coupée ; C : 4 refus sans lancer yarn, 2 témoins) comme ci-dessus.

| N° | Prédit | Mesuré |
|---|---|---|
| Y1 | construit hors réseau avec les quatre variables seules | conforme |
| Y2 | somme contredite : refus au prefetch, sans `bom.json` | conforme |
| Y3 | zip du miroir changé : refus à la construction | conforme |
| Y4 | aucun canari, et chacun déclenché quand sa protection est coupée | conforme, sauf `exec:` : refusé, mais sans témoin positif |
| Y5 | rien hors boucle locale | conforme pour le besoin ; isolement non fourni |
| Y6 | pièce R inchangée | conforme |

## Après relecture du conseiller (16:41Z à 16:46:21Z)

- **Porte de `yarn.lock` ouverte** (défaut bloquant) : la première version découpait le verrou sur les lignes vides et
  **sautait** tout bloc dont la ligne `resolution` n'avait pas la forme attendue. Une entrée `exec:` entre apostrophes, sans
  guillemets, en CRLF, en style `{…}` ou collée à la précédente atteignait donc yarn ; `npm:` avec `::__archiveUrl=…` et un
  `patch:` de fichier passaient aussi. Le canari `C exec` ne le voyait pas (son entrée avait la forme attendue). Corrigé :
  le verrou est lu comme le document YAML qu'il est (lecteur strict de l'outil : 667 et 159 entrées lues sur Traefik et sur
  le scénario de Hermeto) ; chaque entrée doit être une table avec une `resolution` d'une forme exacte (`npm:` sans
  suffixe, `workspace:`, correctifs intégrés à yarn sur le même paquet et la même version) ; tout le reste est refusé. Test
  unitaire : les 9 variantes sont refusées avant yarn.
- **Canari A renforcé** : le projet porte `enableScripts: true` ; le passage protégé reste à 5 exécutions, toutes de yarn,
  0 commande de paquet, 0 canari. C'est l'outil qui coupe les scripts, pas le `.yarnrc.yml` de Traefik.
- **Scénario `yarn_disallowed_protocols` de Hermeto** : refusé avant yarn (0 exécution de yarn), mais par la porte des
  workspaces (le scénario en déclare), pas par celle des protocoles.
- **Formulations bornées** : yarn est *dirigé* vers la boucle locale ; rien ne l'empêche d'aller ailleurs dans un pod, et
  corepack télécharge yarn lui-même. La preuve des 3 zips conditionnels remonte au complément (premier usage), et yarn ne les
  contrôle pas à la construction.

Rejeu final sur `9d1621c6` (porte corrigée), de 16:46:43Z à 17:07:17Z, binaire `254c04b7`
([resultats/rejeu-final-9.log](resultats/rejeu-final-9.log)) : pièce R 43 sur 43, tous les bancs tenus ; Y1 à Y3 et les canaris
comme ci-dessus (A avec `enableScripts: true` dans le projet : 5 exécutions, 0 commande de paquet, 0 canari), scénario de
Hermeto refusé avant yarn.
