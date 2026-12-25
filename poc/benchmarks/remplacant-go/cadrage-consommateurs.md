# closure : la fermeture chez ses consommateurs (briques 05 et 06)

Ouvert le 2026-12-25T14:26:56Z, VM éteintes. Suite de [cadrage-tekton.md](cadrage-tekton.md) : closure a publié `builds/fermetures/essai@7959d4bb…` par Tekton, et aucune brique ne la consomme.

## Déjà mesuré à sec, non rejoué

- **PC-7** (23/12) et **PF-4** (24/12) : les assemblages de `preparer-deb` (47 fichiers) et de `preparer-rpm` (43) donnent les mêmes entrées, à l'octet, avec closure et avec Hermeto ; la commande de la voie image donne le même binaire.
- **Réserves de ces mesures** : Go 1.27.5 de l'image de closure au lieu du 1.26.10 du service ; la porte non jouée ; rien dans le cluster.

## Ce que ce cadrage ajoute

1. **Assemblage avec les outils du service** : racine dépaquetée le 26/11 de l'image `outils-prefetch@68e0ae70` (Go 1.26.10). Son archive n'est plus sur l'hôte : son digest n'est donc **plus revérifiable**, seules ses pièces le sont.
2. **La porte** : sa règle `fermeture_plateforme` sur une construction deb réelle dont la fermeture applicative devient celle de closure. La liste revue modifiée n'est qu'une **copie temporaire**.
3. **L'essai dans le cluster**, préparé seulement : deux TaskRuns par brique, avec les tâches **déjà en service**, qui reçoivent la fermeture en paramètre.

## Lu avant d'écrire (pas des prédictions)

- `preparer-deb` et `preparer-rpm` n'emploient la fermeture applicative que dans leur pas `assemblage`, puis l'effacent. `construire-deb` et `construire-rpm` ne la voient pas.
- La règle de la porte exige que les deux tâches de la fermeture soient dans la liste revue. Elle ignore `preparer-rpm` (`_attendues`) : la fermeture d'un rpm n'est pas jugée, quelle que soit son origine.
- La fermeture deb `e47f8719` a une provenance signée avec `prefetch-deb@4dac0609`, retirée de la liste le 06/12. D'autres provenances ont pu s'y ajouter depuis ; elles ne sont pas sur l'hôte. Le banc remet donc ce digest dans sa copie pour isoler la fermeture applicative.
- Les énoncés de closure viennent de la copie faite avant l'extinction. Leur signature a été vérifiée dans le cluster le 25/12 (12:55Z), **pas revérifiée ici** : la copie n'a pas gardé les enveloppes.

## Prédictions à sec

| N° | Prédiction | Démentie par |
|---|---|---|
| **CO-1** | Avec Go 1.26.10, les assemblages **signés** de deb et de rpm, sans réseau, donnent des entrées égales à l'octet entre closure et Hermeto : 47 et 43 fichiers | un échec, un octet |
| **CO-2** | Témoins : zip altéré d'un octet, zip valide au contenu changé, archive npm altérée. Les trois font échouer l'assemblage | un code 0 |
| **CO-3** | Porte, deb réel `17cc214b` tel quel (fermetures de Hermeto) : aucun refus `fermeture_plateforme` | un refus |
| **CO-4** | Même deb, fermeture applicative de closure, liste sans les digests de closure : **refusé**, sur `FERMETURE_SOURCES_ARTIFACT_INPUTS` seulement | un accord ; un autre motif |
| **CO-5** | Liste avec les deux digests de closure : aucun refus | un refus |
| **CO-6** | Liste avec un seul des deux : refusé, dans les deux cas | un accord |
| **CO-7** | Les deux digests listés, mais seule l'attestation de TaskRun de `publier-fermeture` présentée : refusé | un accord |
| **CO-8** | rpm réel `07b7bd6f`, fermeture applicative remplacée par un digest inventé : aucun refus `porte.*`. C'est un trou connu de la porte, pas un effet de closure | un refus |

## Prédictions du cluster (non jouées, accord à demander)

| N° | Prédiction | Démentie par |
|---|---|---|
| **CC-1** | Les quatre TaskRuns sont admis à blanc avec les bundles en service ; aucune signature, aucun bundle ni aucune liste à changer | un refus |
| **CC-2** | `preparer-deb` puis `construire-deb` : `DIGEST_CONSTRUIT` = `17cc214b…`, le deb en service | un autre digest |
| **CC-3** | `preparer-rpm` puis `construire-rpm` : `DIGEST_CONSTRUIT` = le digest du rpm déjà publié par les mêmes tâches | un autre digest |
| **CC-4** | Rien n'est écrit dans Zot : `publier-image` n'est pas lancée | un PUT dans `audit-zot` |
