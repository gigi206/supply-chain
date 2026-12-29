# Choix 2 : la porte face à une tâche de même nom (prédictions)

Écrites le 2026-12-29T15:52:13Z, avant le passage de [`choix2-porte.sh`](../choix2-porte.sh). **Deux cas ont déjà été vus** pendant la mise au point : T0 (aucun refus) et V1 (deux refus `trusted_task.trusted`). Ce ne sont donc plus des prédictions.

## Question

Le choix 2 (a) suppose que la porte accepte une tâche propre à caddy, de même nom que celle de `sample-app`, sans règle nouvelle. C'était lu, pas mesuré.

## Ce qui est réel, ce qui est fabriqué

- **Réel** : la provenance archivée de l'image de `sample-app` (`f5e6bcb0`, fichier du 24/11) et celle de sa fermeture (`74c265e7`, fichier du 01/12), les règles et la liste revue du dépôt, la bibliothèque Conforma de la porte.
- **Fabriqué** : les empreintes des variantes, l'application `caddy` (dépôt, commit et image renommés dans la provenance réelle), les lignes ajoutées à la liste.
- **Simulé** : la vérification de la signature de la fermeture et la lecture des manifestes, parce que l'hôte ne joint pas Zot. `ec validate image` n'est pas lancé : ni les signatures, ni le scan, ni l'horodatage, ni la VSA ne sont jugés ici.

## Prédictions

| Cas | Situation | Refus attendu |
|---|---|---|
| T0 | provenance réelle, liste du dépôt | aucun |
| T1 | provenance réelle, liste étendue | aucun |
| V1 | caddy, `construire-image` et `preparer-entrees` en variantes non inscrites | `trusted_task.trusted`, 2 |
| V2 | les mêmes, inscrites | aucun |
| V3 | troisième `construire-image`, non inscrite, liste étendue | `trusted_task.trusted`, 1 |
| V4 | V2 sans Kata | `porte.construction_kata` |
| N1 | tâche renommée `construire-image-caddy`, inscrite, sans Kata | **aucun** : la règle Kata est contournée |
| N2 | `preparer-entrees-caddy`, inscrite | `porte.fermeture_plateforme` |
| S1 | image de caddy, source attendue `sample-app` | `slsa_source_correlated.expected_source_code_reference` |
| S2 | image de caddy, autre commit attendu | le même |
| C1 | source de caddy, recette de `sample-app` | **aucun** : confusion possible |
| C2 | source de `sample-app`, recette de caddy | **aucun** : confusion possible |
| L1 | label du TaskRun réel | égal au sélecteur de la coupure réseau |
| L2 | tâche renommée | hors du sélecteur |

## Lecture prévue

- V1 à V4 et L1 conformes : la vérification 1 du choix 2 est tenue **au niveau des règles**. Le choix (a) ne demande pas de règle nouvelle si les noms sont gardés.
- V2 refusé, ou V3 ou V4 admis : le choix 2 est reposé au propriétaire.
- C1 et C2 sans refus : la confusion entre recettes approuvées est mesurée dans les règles. L'étape D la mesure encore, avec une vraie image.

La coupure réseau elle-même n'est pas mesurée ici, seulement le label qui la déclenche : elle le sera dans le pod d'essai de l'étape C.

*Retouche du 29/12, après le passage : la première version disait « en service » de provenances archivées ; le cluster n'a pas été relu. Aucune prédiction n'a changé.*
