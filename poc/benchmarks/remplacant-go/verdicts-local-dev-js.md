# Entrées `local` de développement de npm, pnpm et yarn : verdicts

Mesures du 2026-12-05 (`date -u`). Décision du propriétaire : « On traite d'abord tous les autres » (relevé à 13:16:33Z).

| Étape | Commit | Heure |
|---|---|---|
| Cadrage et prédictions, avant tout code ([cadrage-local-dev-js.md](cadrage-local-dev-js.md)) | `40f10f5a` | 13:24:52Z |
| Code, test et bancs | `9cc4c582` | 13:28:21Z |
| Branchement dans le rejeu | `4689488b` | 13:28:29Z |

**Règle** : une entrée `local` prise comme dépendance reçoit le `dev` que son lecteur calcule pour ses autres entrées.

| Lecteur | Entrée visée | `dev` lu dans |
|---|---|---|
| npm | dossier hors racine | drapeau `dev` du verrou |
| pnpm | résolution `directory` | `!serving` |
| yarn 1 | bloc `link:` | `!serving` |
| yarn 2+ | `link:`, `portal:`, `file:` sur un dossier | `!prod` |

La racine, les espaces de travail et les importeurs pnpm ne changent pas.

**Banc des lecteurs** : l'écart avec l'oracle est compté à part, comme « écart voulu : dev local ». Un cas n'y est rangé que si
les deux listes deviennent égales une fois `dev` retiré des entrées `local` du côté Go.

## Mesures

Binaire `40121c65`, construit depuis l'arbre que `9cc4c582` commite ensuite. Sorties :
- [resultats/local-dev-js-1.txt](resultats/local-dev-js-1.txt), de 13:26:33Z à 13:28:03Z ;
- [resultats/local-dev-js-local-dev.txt](resultats/local-dev-js-local-dev.txt).

| N° | Résultat |
|---|---|
| J1 | Vrais verrous : `devlib` porte `['dev']` pour npm et pnpm, `devlib` et `devfile` pour yarn 4. `prodlib`, la racine `p` et les espaces de travail `a` et `b` (npm et yarn 4) ne le portent pas. Avant le code, aucune de ces entrées ne le portait ([resultats/local-dev-js-verrous.txt](resultats/local-dev-js-verrous.txt)) |
| J2 | **Façade npm** : `devlib` porte `cdx:npm:package:development=true` et la portée `excluded`, `prodlib` et `p` sont inchangés. Hermeto 0.64.0 porte la même propriété, sans portée. pnpm et yarn 4 rendent toujours le code 8 (Hermeto : codes 15 et 16, comme avant) |
| J3 | Banc des lecteurs, rejeu 18 : 251 cas, **0 écart, exactement 1 écart voulu** (« VOULU yarn fermetures/inedits/facebook_react : dev sur eslint-plugin-react-internal »). yarn : 13 égaux, 1 voulu, 8 refus des deux côtés. Le total reste 251 cas avec 0 écart, comme au rejeu 17. Le détail par type du rejeu 17 n'a pas été gardé (dossier effacé), donc le passage de 14 à 13 égaux est déduit, non relu |
| J4 | Altérations : 13 980 cas, **0 écart, 19 écarts voulus**, tous sur react (borne 176, attendus parmi les 19 de react) |
| J5 | `TestLocalEntriesDevJS` porte six verrous : npm, espaces de travail npm, pnpm, yarn 4 et espaces de travail yarn 4 sont écrits par les vrais outils ; yarn 1 est écrit à la main.<br>- `dev` est vérifié sur les paquets de développement, et son absence sur la racine, le paquet de production et les espaces de travail.<br>- **Témoin** : avec les anciens lecteurs remis un instant, le test échoue 4 fois (npm, pnpm, yarn 4 et yarn 1). Les deux cas d'espaces de travail passent dans les deux versions.<br>- Les tests existants passent sans retouche ; les 16 paquets de tests Go passent. |
| J6 | Rejeu final sur `4689488b`, de 13:28:45Z à 13:55:20Z, binaire `40121c65`, le même que celui du banc ([resultats/rejeu-final-18.log](resultats/rejeu-final-18.log)). **Aucun KO.** Pièce R à 43 sur 43, 432 valeurs égales sur 432, 16 paquets de tests Go. Comparé au rejeu 17 (heures, dossiers, empreintes neutralisés), seules diffèrent : le commit ; les deux « source : commit » de `konflux_e2e.sh` ; une durée de yarn ; les deux lignes « total » des lecteurs (écarts voulus) ; les trois lignes `lib` de `local_dev.py` (npm, pnpm et yarn1, de `[]` à `['dev']`) ; les lignes du nouveau banc `verrous_local_dev_js.sh`, égales à J1 et J2. **Partie fausse, mesurée avant le rejeu** : la prédiction disait que `local_dev.py` garderait `lib` sans `dev` pour npm, pnpm et yarn1. Or ses verrous écrits à la main déclarent bien `lib` en développement : `"dev": true` pour npm, `devDependencies` pour pnpm et yarn 1. Avec le nouveau code, `lib` porte donc `['dev']` dans les trois cas. C'est le comportement voulu ; la prédiction avait été écrite sans relire ces verrous |

**SBOM natif de pnpm et yarn** (mesuré après le rejeu, sur avis du conseiller, binaire `40121c65` ;
[resultats/local-dev-js-sbom.txt](resultats/local-dev-js-sbom.txt)). `closure fetch` hors réseau sur les vrais verrous npm,
pnpm et yarn 4 du rejeu 18, et sur un yarn 1 écrit à la main :
- `devlib` (et `devfile` pour yarn 4) sort avec la portée `excluded` et `cdx:npm:package:development=true`, dans le
  CycloneDX comme dans le commentaire SPDX ;
- `prodlib` et la racine `p` sortent sans portée, avec `supply-chain:internal` seul.

Le cadrage annonçait `supply-chain:dev` pour pnpm et yarn : c'est faux. Le modèle écrit `cdx:npm:package:development` pour
toute entrée de type `npm` (`model.go` l. 68), ce qui est le cas des trois lecteurs. Le cadrage porte une note datée.

**« Tous les autres »** (lu) : les six lecteurs de Q10 sont couverts. Les autres lecteurs qui posent une propriété de portée
n'ont pas de paquet local pris comme dépendance :
- pip (`build` par `requirements-build.txt`) refuse les chemins locaux ;
- conan (`build`) n'a pas d'entrée `local` ;
- maven passe la portée par les arêtes, et son entrée `local` est le projet ;
- bundler ne pose que `binary`.

## Écarts

- **Avec l'oracle** : voulu et compté, voir J3 et J4.
- **Avec Hermeto 0.64.0** : pour npm, closure le rattrape (même propriété) et ajoute la portée `excluded`.
- **Choix de session, validé par le propriétaire** : l'écart voulu est compté à part dans `diff_lecteurs.py`, plutôt que
  masqué ou laissé en ÉCART.
  - *Validation du 2026-12-05 (relevé à 19:43:24Z)* : « Je valide », en réponse à « Tu valides que l'écart voulu soit
    compté à part, ou tu préfères le laisser en ÉCART ? ».
  - Prix accepté : le rejeu imprime la ligne « total » sans la juger, comme pour « 0 écarts ». Pour les écarts voulus, il
    faut connaître les valeurs attendues (1 sans altération, 19 en altérations) pour la lire.

## Limites

- **yarn 1** : non installé. Mesuré sur react (corpus) et sur des verrous écrits à la main.
- **Façade** : pnpm `directory` et yarn `file:` ne sont pas servis.
- **Option `workspaces`** de yarn 2+ : non mesurée.
  *Note du 2026-12-06 :* mesurée et servie au chapitre yarn 2+ workspaces
  ([verdicts-yarn-workspaces.md](verdicts-yarn-workspaces.md)). Sur la réponse « Suivre Hermeto », un espace de travail que
  l'option écarte et que seules des `devDependencies` atteignent reçoit `dev` ; sans option, la règle « jamais » est inchangée.
- **Compte des écarts voulus** : le rejeu ne le juge pas (« aucun KO » ne porte pas dessus). 1 sans altération et 19 en altérations sont les valeurs attendues ; un autre compte se lit comme une régression.
- **Constat encore ouvert** : Pipfile, une entrée `git` ou `version` qui porte aussi `file` ou `path` (non mesuré).
- **Espaces de travail npm** : la règle lit le drapeau du verrou. npm ne l'écrit pas sur un espace de travail (mesuré), mais un
  verrou écrit à la main qui le porterait le verrait suivi.
