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

## Résultats, écrits à 2026-12-28T21:14:13Z

Journal : [`resultats/bascule-repetition.txt`](resultats/bascule-repetition.txt), 82 contrôles, 0 écart, principale `d8b779c8`
(la tête a avancé de deux commits pendant le travail, `d0f38949` au premier passage ; aucun des six scripts corrigés n'y change).

| N° | Verdict |
|---|---|
| BA-1 à BA-4 | **tenues** au premier passage |
| BA-5 | **tenue au second passage** : arrêt sur `A_REMPLIR_SOURCES_SHA`. Au premier, `entree` s'arrêtait avant, sur la graine absente (ci-dessous) |
| BA-6 | **tenue au troisième passage** : 11 fichiers signés, 0 référence citée avant d'être produite, trois poussées aux digests attendus |
| BA-7 | **tenue**, provenance de closure synthétique (dépôt renommé), signature non jugée |
| BA-8 | **tenue** : `D2-3` et `UE-3` s'arrêtent sur `fermeture-sources` une fois le correctif posé |
| BA-9, BA-10 | **tenues** |

Trois corrections faites **après** une mesure, toutes dans le banc ou le correctif, aucune dans une prédiction :
1. `graine_disposition` est remplacée par un bouchon dans la copie jetable, la graine n'étant plus sur l'hôte. **Ce contrôle de `entree`
   n'est donc pas exécuté ici.**
2. L'en-tête de `rejeu.sh` décrivait encore l'étape `taches_sources` : phrase corrigée dans le correctif.
3. Le banc réutilisait un `TAG` ; le vrai script en exige un neuf par tentative.

Le banc et les rendus sont commités avec les résultats, et non avant : seules les prédictions l'étaient (`d3046054`).

## Constat hors bascule : le rejeu de zéro ne peut plus être joué

`~/.cache/supply-chain-poc/08/telechargements` ne contient plus que `kyverno` et `tsa` (*mesuré*). Manquent notamment :
- la graine `sbuild-debian13@627a3614` (`oci/graines`), lue par `rejeu-bloc.sh entree` ;
- l'image Debian des VM (`debian/debian-13-generic-amd64-20261026-2643.qcow2`), lue par `vm.sh creer`.

La graine était encore lue le 07/12 à 12:16:12Z ; son absence est notée le 11/12 (`u24-be1-predictions.md`, « Cause non établie »). La
recherche dans les transcriptions des sessions ne trouve aucune commande de suppression visant ce dossier entre ces deux dates : la cause
reste **non établie**.

Conséquences, *lues* dans les scripts et non jouées, avec ou sans closure :
- un rejeu s'arrête à `entree`, avant le démontage : rien n'est détruit ;
- **remettre la graine seule serait dangereux** : `rejeu.sh` appelle `vm.sh detruire` avant que `vm.sh creer` (l. 79) ne contrôle l'image
  Debian. Les VM seraient détruites, puis le rejeu s'arrêterait.

La graine a été copiée dans Zot le 05/12 (`plateforme/graines/sbuild-debian13`) ; sa présence aujourd'hui n'est pas relue. Le correctif
range l'image de closure dans ce même dossier `oci/` : `entree` la contrôle avant le démontage, mais l'emplacement est à revoir tant que
la cause n'est pas connue.

## Ce que la bascule demanderait, si elle est décidée

1. Attendre la fin d'Ubuntu 24.04 (brique 16) : BA-8 montre que ses scripts s'arrêteraient.
2. Cinq signatures avec la clé des tâches (lue, jamais affichée) : fermeture, deb, rpm, deb de Debian 12, deb d'Ubuntu 24.04.
3. Allumer les trois VM, desceller OpenBao ; pousser les pipelines dans Zot avec le compte `poc-ecriture` ; jouer la fermeture, puis les
   constructions ; changer le déclencheur du deb.
4. Remplir puis appliquer `principale.patch` sur la branche principale, régénérer `dates-git.tsv`.
5. Choix du propriétaire : copier sur la principale les seuls fichiers signés, ou fusionner la branche de closure ; rejouer ou non le
   rejeu indépendant, qui épingle une exécution faite avec Hermeto.

Non joués avec closure : VSA, scan, rejeu indépendant, deb de Debian 12 et d'Ubuntu 24.04, constructions dans le cluster avec les bundles du
28/12, rejeu de zéro, autre projet que `sample-app`. Après la bascule, retirer closure de la liste revue ferait refuser les artefacts.

## Suite après relecture : deux prédictions, écrites à 2026-12-28T21:26:14Z, avant mesure

Le conseiller relève que la répétition ne joue que cinq étapes de `rejeu-bloc.sh`. Les autres copient ou réécrivent du texte pris dans des
scripts que le correctif change (`construction-go-4.sh`), et tournent après le démontage.

| N° | Prédiction | Réfutée si |
|---|---|---|
| **BA-11** | Les 13 fonctions de chargement et variantes de `rejeu-bloc.sh` passent sur la copie corrigée et remplie comme sur la copie d'origine ; dans les fichiers rendus, seules changent deux lignes, celles qui portent la pipeline du deb (`PIPEGO` et `PIPE_DEB`) | un arrêt, une autre ligne |
| **BA-12** | `m5b-rejeu.sh entree`, joué pour de vrai dans les deux copies, contrôle 5 fichiers signés sans écart | un arrêt |
