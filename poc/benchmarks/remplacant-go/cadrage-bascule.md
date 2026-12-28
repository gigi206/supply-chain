# closure : préparer à sec la bascule de Hermeto vers closure

Accord : « Oui, la préparer à sec ». Portée : ni signature avec une vraie clé, ni cluster, ni changement sur la branche principale.
**La bascule elle-même n'est pas décidée.** Écrit le 2026-12-28T21:00:02Z, avant toute mesure. Branche principale lue au commit `d0f38949`.

## Ce que « basculer » veut dire ici

La fermeture applicative de `sample-app` (modules Go et paquet npm) serait produite par closure et non plus par Hermeto, pour le deb,
le rpm et les deb de la brique 16. Son digest passe de `50dc73f7` à `7959d4bb` : les artefacts gardent le leur, leurs pipelines non.

**Basculer n'est pas retirer Hermeto.** (*lu*)
- `preparer-deb` et `preparer-rpm` tournent dans l'image `outils-prefetch@68e0ae70`, qui contient Hermeto ; elles n'y prennent que Go et
  Python. Le rejeu indépendant exige cette image parmi les entrées.
- La voie image garde sa propre fermeture (`74c265e7`) et sa tâche Hermeto (`5e7e5662`).

## Trois sortes de valeurs

| Sorte | Valeurs | Dans les correctifs |
|---|---|---|
| Connues maintenant | fermeture `7959d4bb`, tâches `6a97118d` et `0765bf98`, image `6f9359b1`, sha256 des deux fichiers de tâche signés | écrites |
| Connues après la vraie signature | sha256 du fichier et digest du bundle des pipelines | `A_REMPLIR` |
| Connues après les runs | provenances, relevé `dates-git.tsv` (produit par `releve-dates.py`, jamais à la main) | hors des correctifs |

Un digest obtenu avec une clé jetable n'est jamais écrit dans un correctif.

## Ce que je prépare

1. `bascule/` : cinq pipelines **non signées** (fermeture closure vers `builds/fermetures/sample-app-sources` ; deb, rpm, deb de Debian 12
   et d'Ubuntu 24.04, où seule la valeur `fermeture-sources` change).
2. `bascule/principale.patch` : `rejeu.sh`, `rejeu-bloc.sh`, `construction-go-4.sh`, `m1b-construction.sh`, `m5b-republier.sh`,
   `m5b-rejeu.sh`. Le rejeu de zéro republie closure depuis ses fichiers signés, sans clé, comme `republier` le fait déjà pour le deb.
   Les pipelines signées d'aujourd'hui restent en place ; les nouvelles vont dans des fichiers et sous une étiquette neufs (`bascule`).
3. `banc/bascule.sh` : rendu et répétition, avec clés, Zot et copie de la principale jetables.

## Prédictions

| N° | Prédiction | Réfutée si |
|---|---|---|
| **BA-1** | Les deux tâches closure réellement signées, poussées par la fonction `bundle` de la principale dans un Zot jetable (`TZ=Europe/Paris`, sans `SOURCE_DATE_EPOCH`), redonnent `6a97118d` et `0765bf98` ; en `TZ=UTC`, deux autres digests | un écart, ou UTC égal |
| **BA-2** | L'image closure se recopie de l'hôte au digest `6f9359b1` | un autre digest |
| **BA-3** | Le script de `publier-fermeture` v3 lui-même, dépôt `sample-app-sources`, donne `7959d4bb` : le nom du dépôt n'entre pas dans le digest | un autre digest |
| **BA-4** | Pipelines rendues : par rapport à la version en service, seules changent la signature et `fermeture-sources` (pour la fermeture : les deux tâches). Signature jetable acceptée par sa clé, refusée par une autre et par celle de la plateforme ; copie altérée refusée ; deux poussées, même digest ; PipelineRun admis par digest, refusé par étiquette | un écart |
| **BA-5** | Le correctif s'applique sur la tête de la principale ; `bash -n` passe ; tant qu'il reste un `A_REMPLIR`, le contrôle des fichiers signés s'arrête, avec ce motif | s'applique mal, ou passe sans être rempli |
| **BA-6** | Copie corrigée et remplie de valeurs jetables : contrôle statique de l'ordre des références à 0 ; en retirant l'image closure des produits, il en trouve ; les étapes neuves poussent les trois fichiers aux digests attendus ; `pipeline_ref` de `m5b-republier.sh` relit la nouvelle valeur | un écart |
| **BA-7** | Porte, listes de la tête (`2a44a9dd`, 30 références) et du cluster (`1dbe9f5b`) : deb admis avec Hermeto, avec closure et avec les deux provenances. Liste d'avant (`f09d666e`) : closure refusé par `fermeture_plateforme` | un écart |
| **BA-8** | Les scripts des deb de la brique 16 (`d12-d2.sh`, `u24-d2.sh`) sont conformes avant le correctif et **s'arrêtent après** sur `fermeture-sources` : ils lisent `SOURCES_ATTENDUES` dans `rejeu-bloc.sh` et le comparent à leurs pipelines | ils passent après, ou échouent avant |
| **BA-9** | L'étape `comparaison` de `s4b.sh` ne vaut plus : elle attend « 8 6 1 » fichiers, closure en donne « 7 3 1 ». Elle n'est pas dans le rejeu de zéro | un autre compte, ou l'étape est dans le rejeu |
| **BA-10** | Déclencheur du deb rendu avec l'ancienne puis la nouvelle pipeline : une seule ligne change ; le retour redonne le fichier d'origine à l'octet près | plus d'une ligne |

## Limites, dites d'avance

- Les provenances de closure sous `sample-app-sources` n'existent pas : BA-7 emploie la vraie provenance du 28/12, dépôt renommé. Énoncé
  synthétique, signature non jugée.
- Le script qui jouerait la bascule dans le cluster n'est pas écrit : il aurait sa propre préparation, après la décision.
- La porte ne juge pas la fermeture du rpm (trou déjà inscrit dans la brique 05).
