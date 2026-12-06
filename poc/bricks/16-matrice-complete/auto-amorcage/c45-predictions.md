# Auto-amorçage, C4 + C5 : banc à sec, prédictions

> **Note du 06/12/2026, après l'application (21:36:02Z).** Le début de ce fichier date d'avant la question et ne décrit plus l'état. Trois points ont changé :
> - OpenPGP est sorti du commit de C4 et C5 (voir « Découplage d'OpenPGP ») : les six remplacements et `repetition` viendront dans un second commit ;
> - le dépôt n'est plus à `dab9b17d` : la liste, les tests et le rejeu sont appliqués en `c1342317` (voir « Application ») ;
> - rien n'est posé dans le cluster.
>
> **Note du 06/12/2026, après OpenPGP.** Le second commit est fait ([`openpgp-predictions.md`](openpgp-predictions.md)) : sept remplacements dans `variante_openpgp` : les six de C5, dont l'assertion de `couche()`, désormais conditionnée à la graine car l'artefact du deb n'a qu'une couche, plus le retrait des `./` à la ligne 195. Le diff de la variante est à « 10 10 », comme prédit en O-5.
>
> **Note du 06/12/2026, 22:30Z.** La liste est désormais posée dans la ConfigMap de la porte, et le deb en service reste admis : voir [`pose-predictions.md`](pose-predictions.md).

Préparé le 06/12/2026, à partir de 20:48:23Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte, puis un banc sur l'hôte seul, sur des **copies**. Aucune requête vers Zot ou le cluster, aucun pod, aucune VM, aucune signature. **Rien n'est modifié dans le dépôt** avant l'accord, comme pour D2 (`08-trust-plane/resultats/rejeu-go-amont-d2-predictions.md`), dont le banc avait été joué avant la question. Le conseiller a relu l'approche après les premières lectures, avant l'écriture. Ses demandes sont ci-dessous : cas mixte, contrôle de la graine par `entree`, lectures de `s1.sh`, du nom `amont/library/debian`, du cache de G1 et d'OpenPGP, accords séparés.

## Ce que C4 et C5 changeront, après l'accord

Proposition. Le banc l'applique à des copies ; le dépôt reste à `dab9b17d`.

1. **Liste de la porte** (`08-trust-plane/politique/porte/taches.yml`) :
   - sous `tekton/tasks/prefetch-deb`, la référence `4dac0609` est remplacée par `0af5fd86` (C2) ;
   - sous `tekton/tasks/construire-builder`, la référence `ee7e49ac` est remplacée par `4a50d537` (C2) ;
   - les commentaires reçoivent une phrase datée de l'accord. Il reste 21 références.
2. **Tests de la porte** (`porte_test.rego`, ligne 261) : `_prefetch_deb` passe de `4dac0609` à `0af5fd86`. C'est un changement de politique (précédent D2, lignes 42 et 43).
3. **Script frère du rejeu** (`07d-deb-go126/rejeu-bloc.sh`) :
   - `F_TACHES` : les lignes de `prefetch-deb` et de `construire-builder` désignent les fichiers signés de C2 (`16-matrice-complete/auto-amorcage/taches/`), avec leur sha256, leur digest et l'étiquette `16` ;
   - `F_PIPE_FERMETURE` et `F_PIPE_BUILDER` désignent ceux de C3 (`…/pipelines/`), étiquette `16` ;
   - `PIPE_BUILDER` passe à `4e91e6d9`, `PIPE_FERMETURE` à `5cdee245` ;
   - dans `PLATEFORME_AVANT`, la ligne de l'amorce est remplacée par `plateforme/graines/sbuild-debian13@sha256:627a3614`, produite par la nouvelle étape `graine` ;
   - nouvelle étape `graine` (B1) : les trois `oras cp` de C1 (`c1-graine.sh`, lignes 237 et 246 : image par digest, puis `.sig` et `.att` par étiquette), depuis la disposition gardée par G1, avec le compte `poc-ecriture`, puis relecture anonyme. Ces commandes sont écrites en ligne dans C1, pas dans des fonctions : elles sont reprises par le texte, et le banc les compare à celles de C1 ;
   - `etape_entree` contrôle en plus la disposition de la graine, avant le démontage : sha256 du manifeste, de la configuration, des deux couches, et étiquettes `.sig` et `.att` ;
   - `variante_openpgp` reçoit six remplacements de plus (point 5).
4. **Rejeu** (`08-trust-plane/rejeu.sh`, ligne 276) : `06 (S1, amorce)` est remplacée par `07d (graine)`, placée après la définition de `bloc07d` et avant B3.
   - Lu dans `06/s1.sh` (lignes 135 à 140) : `etape_amorce` ne fait que copier l'amorce depuis docker.io et relire son digest. Rien d'autre n'est posé.
   - Le cache de la graine (`~/.cache/supply-chain-poc/08/telechargements/oci/graines/…`) survit au démontage : `detruire` (`vm.sh`, lignes 131 à 158) n'efface que `$W` (`08/travail`).
5. **OpenPGP** (substitutions dans `variante_openpgp`, décision O du 05/12) :
   - `OCI` désigne la disposition des graines ;
   - `DEB_M` passe à `627a3614` ;
   - `$OCI/library/debian` (lignes 156, 193 et 195) devient `$OCI/sbuild-debian13` ;
   - l'assertion `une seule couche attendue` de `couche()` exige deux couches, dont la première est la couche racine `999a0ae4…` (ordre lu sur la graine : `999a0ae45936`, puis `afb007093f15`).

   Le contrôle A6 du banc de la 09 (« 4 4 ») deviendra « 10 10 ». Les libellés « amorce Debian 13 » des journaux restent : c'est du texte. Le comportement réel ne se mesure que par `repetition` (signature par une clé jetable), qui demande son propre accord.

**Lu, sans changement** : le nom `amont/library/debian` n'apparaît, dans les scripts que le rejeu joue, que dans `PLATEFORME_AVANT` et dans `openpgp-go-4.sh`. `pipeline-go.sh`, ligne 347, est dans `etape_provenance`, que le rejeu ne joue pas. `s4a.sh` définit `AMORCE` (ligne 43), mais son étape `reseau` (B6) ne la lit pas.

**Lecteurs des anciens digests** (`git grep`, hors `resultats/`, `.md`, `.log` et la 16) :
- `06/s4b.sh`, ligne 211 (`etape_taches_deb`) ;
- `07d/pipeline-go.sh`, lignes 54 et 57 (`PF`, `CB` : rendu et `prealables`) ;
- `07d/fermeture-go.sh`, ligne 40 (`PD`) ;
- `07d/porte-go.sh`, `porte-go-4.sh` et `porte-go-9.sh`, ligne 30 ou 33 (`NOUVELLES` : `etape_poser`) ;
- les deux anciennes pipelines signées de la 07d ;
- `rejeu-bloc.sh` (tables `F_*`, changées) ;
- `taches.yml` et `porte_test.rego` (changés).

Aucune de ces fonctions n'est jouée par le rejeu. Ce sont des **réserves** à écrire au commit : relancées, elles refuseraient.

## Banc à sec

Script `c45-banc.sh`, écrit et commité après ces prédictions, relu par le conseiller avant d'être lancé. Il tourne dans `~/.cache/supply-chain-poc/16/c45-banc`, effacé à la fin. Journal `c45-banc.log`, jamais réécrit. Outils : `ec` de mise (bibliothèque `conforma-policy` du commit de `politique.sh`, déjà présente sous `08/telechargements`, comme D2), `tkn` 0.46.2, `oras`, `zot`, `shellcheck`. Les valeurs sont lues dans les fichiers et les journaux de C2, C3, G1 et du rejeu, jamais recopiées.

| N° | Mesure | Prédiction | Confiance |
|---|---|---|---|
| A-1 | `taches.yml`, `porte.rego`, `porte_test.rego`, `rejeu-bloc.sh`, `rejeu.sh`, `openpgp-go-4.sh` égaux à HEAD | oui (6) | haute |
| A-2 | sha256 des 4 fichiers signés de C2 et C3 ; digests lus dans `c2-taches-bundles.log` et `c3-pipelines-bundles.log` | une seule valeur chacun : `0af5fd86`, `4a50d537`, `4e91e6d9`, `5cdee245` | haute |
| A-3 | `tkn task/pipeline verify` des 4 fichiers contre `taches.pub` (clé publique, hôte seul) | 4 acceptés | haute |
| V-1 | variante de la liste : lignes `ref` retirées et ajoutées | 2 et 2 ; 21 références ; `4dac0609` et `ee7e49ac` absents | haute |
| T-1 | `ec opa check` (variante) | sans erreur | haute |
| T-2 | `ec opa test`, liste et tests de HEAD | 39/39 | haute |
| T-3 | liste variante, tests de HEAD | **38/39** : seul `test_deb_accepte` échoue (fermeture deb `_prov_fd` faite par `4dac0609`, hors liste) | moyenne |
| T-4 | liste variante, `_prefetch_deb` = `0af5fd86` | 39/39 | haute |
| M-1 | **cas mixte réel** : fermeture deb portant trois provenances (deux par `4dac0609`, une par `0af5fd86`, comme `e47f8719` après C6, `c6-fermeture-fermeture.log`, lignes 37, 42 et 106), liste variante | ni `porte.fermeture_plateforme` ni `porte.construction_kata` | haute (lecture : `some att`, `porte.rego`, ligne 156) |
| M-2 | même cas, ordre inverse (la nouvelle en premier) | même verdict | haute |
| M-3 | témoin : les deux anciennes seules, liste variante | `porte.fermeture_plateforme` | haute |
| M-4 | témoin : les deux anciennes seules, liste de HEAD | ni l'un ni l'autre code | haute |
| P-1 | tâches de la provenance du deb `17cc214b` (`construction-go-4-provenance.log`, lignes 22 à 24) dans la variante | 3 sur 3 | haute |
| P-2 | tâches de la provenance de C6 (`c6-fermeture-fermeture.log`, lignes 106 et 107) dans la variante | 2 sur 2 | haute |
| P-3 | tâches de la provenance de R (`r-reconstruction-reconstruction.log`, lignes 201 à 204) dans la variante | 4 sur 4 | haute |
| R-1 | variante du script frère : remplacements comptés (python, `count == 1` sauf `$OCI/library/debian` : 3) | tous au compte | haute |
| R-2 | `bash -n` et `shellcheck` de la variante | sans erreur ; aucun avis de plus qu'à HEAD | moyenne |
| R-3 | références des 8 fichiers des tables `F_*` (`refs_signees`) | aucune de `7378260c`, `4dac0609`, `ee7e49ac`, `271dbb2f`, `83169ee0` | haute |
| R-4 | tâches de `F_TACHES` dans la variante de la liste (`listee`) | 4 sur 4 | haute |
| R-5 | `ordre_references` de la variante | 0 référence citée avant d'être produite | haute |
| R-6 | témoin : `ordre_references` sans la ligne de la graine dans `PLATEFORME_AVANT` | 2 (les deux tâches de C2 citent la graine) | moyenne |
| R-7 | commandes d'`oras` de l'étape `graine` = celles de C1 (lignes 237 et 246), aux noms de variables près | égales | haute |
| G-1 | contrôle de la disposition de la graine (ajout d'`entree`) | manifeste `627a3614`, configuration, 2 couches, `.sig` et `.att` : sha256 conformes | haute |
| G-2 | étape `graine` jouée vers un Zot jetable local (127.0.0.1:5079, sans authentification, fermé et effacé ensuite) | 3 copies, code 0 | haute |
| G-3 | relecture dans le Zot jetable | `627a3614` ; `.sig` et `.att` égaux aux digests de la disposition | haute |
| O-1 | remplacements de `variante_openpgp` | `OCI` 1, `DEB_M` 1, `$OCI/library/debian` 3, assertion 1 | haute |
| O-2 | `bash -n` de la variante d'`openpgp-go-4.sh` | sans erreur | haute |
| O-3 | `couche()` de la variante sur la graine | `999a0ae4…`, sha256 contrôlés | haute |
| O-4 | témoins : `couche()` d'origine sur la graine ; `couche()` de la variante sur l'amorce | les deux refusent | haute |
| O-5 | lignes retirées et ajoutées entre `openpgp-go-4.sh` et sa variante | « 10 10 » | moyenne |

Bilan prédit : 30 mesures conformes, 0 écart. Durée : moins de 5 minutes. La plus incertaine est T-3 : si d'autres tests tombent, la retouche de `porte_test.rego` reste la même ligne, mais il faudra le dire.

## Ajouts avant le lancement (après la relecture du script par le conseiller, après `4f568fd1`)

- **Compte** : A-2 tient en deux lignes (une seule valeur par digest, puis les préfixes). Le bilan prédit passe donc à **31 OK**. O-4 reçoit un contrôle positif : `couche()` d'origine sur l'amorce, « admis ». R-1 et R-2 couvrent aussi la variante de `rejeu.sh` (`bash -n` et remplacements comptés).
- **O-1** se lit aux lignes `KO` de la sortie de `variante_openpgp`, jouée sous `set -e` comme `rejeu-bloc.sh` (ligne 59). Prédiction : code 0, 0 ligne `KO`.
- **Fuseau** : les journaux de C2 et C3 montrent `TZ=Europe/Paris` (lignes 62 et 76, puis 78 et 96), comme `rejeu-bloc.sh` (ligne 61). Les poussées de `republier` redonneront donc les digests des tables, par lecture. Ce point n'est pas rejoué.
- **Constat pour `repetition`** : les noms de la couche racine de la graine commencent par `./` (`tar -t`), ceux de l'amorce non. Les lignes « présent/absent » et le compte de `etc/passwd` des `prealables` d'`openpgp-go-4.sh` (lignes 196 à 202) seraient donc faux dans la variante. Ce n'est pas mesuré par ce banc : c'est à corriger dans la variante avant `repetition`, avec ses propres prédictions.
- **Bancs à rejouer après le commit**, dans des passages numérotés :
  - celui du script frère (`rejeu-go-amont-bloc-banc.sh`) : les PipelineRuns rendus différeront des témoins de la 07d par le bundle, ce qui est l'écart attendu ;
  - celui de la 09 (`rejeu-go-amont-09-banc.sh`) : A6 passe de « 4 4 » à « 10 10 » ;
  - celui du branchement (`rejeu-go-amont-branchement-banc.sh`) : la liste `E` et `rejeu.sh` changent, et le script frère passe de 20 à 21 étapes.

## Branches d'échec

- **M-1 ou M-2 refusé** : la pose ferait refuser le deb en service. C'est **bloquant** : pas de question de pose, décision avec toi.
- **T-4 en échec** : la retouche des tests ne suffit pas. On cherche pourquoi avant toute question.
- **R-5 non nul, ou G-2 / G-3 en échec** : on corrige la variante et on rejoue le banc dans un passage numéroté. Le premier journal est gardé.
- **O-3 en échec** : la couche racine n'est pas la première, ou la substitution est fausse. On corrige la variante.

## Non couvert par ce banc

- le Job de la porte (`ec validate`, `trusted_task` de la bibliothèque, dans le cluster) et la ConfigMap ;
- `repetition` d'OpenPGP, c'est-à-dire la vérification réelle dans la couche racine ;
- le rejeu réel, ainsi que les bancs existants du script frère (`rejeu-go-amont-bloc-banc.sh`) et de la 09 (`rejeu-go-amont-09-banc.sh`). Ils comparent à HEAD : ils seront rejoués **après** le commit, dans des passages numérotés.

## Suite, avec des accords séparés (jamais fondus ni joints à une poussée)

1. **Liste et tests** : application du diff exact (quatre lignes `ref`, ligne 261, commentaires) dans le commit unique de C4 et C5.
2. **`repetition` d'OpenPGP** : chaîne complète avec une clé jetable dans la couche racine de la graine. C'est une signature, sous accord. Elle vient **avant** le commit, si bien que le commit ne porte qu'une variante mesurée. Si elle échoue, les remplacements d'OpenPGP sortent du commit, et c'est une décision avec toi.
3. **Pose** : la ConfigMap de la porte reçoit la liste du commit, puis le Job de la porte juge le deb en service `17cc214b`. Le retour arrière se fait par la liste d'avant, gardée en `taches-avant.yml` comme dans `porte-go.sh`. Branche de refus : si le deb est refusé, la liste d'avant est reposée, et c'est une décision avec toi.

## Résultats

Deux passages, sur l'hôte seul. Le script a été relu par le conseiller après `4f568fd1`, puis retouché (`4ea21c7c`) avant tout lancement. La correction du passage 1 (`8d6bba0a`) n'a pas été relue.

- **Passage 1** ([`c45-banc-passage1.log`](c45-banc-passage1.log), de 21:14:40Z à 21:14:49Z, dépôt `4ea21c7c`) : 29 OK, 2 KO, tous deux de forme du banc.
  - T-3 : seul `test_deb_accepte` échoue, comme prédit. Mais `ec opa test -v` écrit deux fois le test en échec, et la liste n'était pas dédoublonnée.
  - O-1 : la retouche `4ea21c7c` a mis un commentaire en fin de ligne, si bien que la redirection et `rc=$?` étaient en commentaire. La sortie de `variante_openpgp` est passée dans le journal : syntaxe OK, aucune ligne `KO`.
- **Passage 2** ([`c45-banc.log`](c45-banc.log), de 21:15:25Z à 21:15:34Z, dépôt `8d6bba0a`) : **31 OK, 0 KO**, comme prédit.

| Groupe | Résultat |
|---|---|
| A | 6 fichiers égaux à HEAD ; une seule valeur pour chaque digest (`0af5fd86`, `4a50d537`, `4e91e6d9`, `5cdee245`) ; 4 fichiers de C2 et C3 acceptés par `tkn verify` |
| V | 2 lignes retirées, 2 ajoutées, 21 références, aucun ancien digest ; sha256 de la variante `0c878e50…` |
| T | HEAD 39/39 ; liste variante avec les tests de HEAD : 38/39, `test_deb_accepte` seul ; avec la ligne 261 retouchée : 39/39 (variante des tests `908ceae6…`) |
| M | sous la liste variante, les trois provenances réelles de `e47f8719` (deux anciennes, une nouvelle) sont admises dans les deux ordres, et les deux anciennes seules sont refusées ; sous la liste de HEAD, les anciennes seules sont admises |
| P | tâches du deb `17cc214b` (3/3), de la provenance de C6 (2/2) et de celle de R (4/4) : toutes dans la variante |
| R | remplacements au compte (rejeu-bloc.sh : 11 lignes retirées, 61 ajoutées ; rejeu.sh : 1 et 1) ; `bash -n` et shellcheck sans avis ; aucun ancien digest cité par les 8 fichiers des tables ; 4/4 tâches listées ; `ordre_references` à 0, et à 2 sans la graine (témoin) ; options d'`oras cp` égales à celles de C1 (2 commandes) |
| G | disposition de la graine : 2 couches, racine `999a0ae4…`, sha256 conformes ; étape `graine` jouée vers le Zot jetable : 3 copies, graine, `.sig` (`c940f809…`) et `.att` (`dd970e4b…`) relues |
| O | remplacements au compte, 0 ligne `KO`, syntaxe OK ; `couche()` de la variante rend `999a0ae4…` ; témoins : refus de l'origine sur la graine et de la variante sur l'amorce, admission de l'origine sur l'amorce ; 10 lignes retirées et 10 ajoutées |

**Critère** : le retrait de `4dac0609` et `ee7e49ac` ne change pas le jugement du deb en service, à condition que les tests prennent la nouvelle `prefetch-deb` (ligne 261). Le cas réel de `e47f8719`, qui porte trois provenances, est admis. Le script frère et `rejeu.sh` modifiés restaurent la graine, sans aucune référence à l'amorce dans les fichiers signés. Ce banc ne joue que `porte.rego` et ses tests, pas le Job de la porte.

**Non mesuré** : le Job de la porte et la ConfigMap ; `repetition` d'OpenPGP (avec le constat des noms en `./`) ; le rejeu réel. Le dossier du banc et le Zot jetable sont effacés.

## Découplage d'OpenPGP (avis du conseiller, après `145637c0`)

Le cadrage (ligne 84) ne justifie le commit unique de C4 et C5 que par `republier` : les tables `F_*` doivent citer des tâches présentes dans la liste du dépôt. Les remplacements d'OpenPGP ne dépendent pas de la liste. Le rejeu non modifié sur ce point vérifie encore dans l'amorce, tirée du cache de l'hôte (`08/telechargements/oci/amont`), que le démontage n'efface pas. **Écart à la lettre du cadrage, proposé** : liste, tests et rejeu dans un commit ; OpenPGP dans un second commit, après `repetition`. Celle-ci attend la correction des noms en `./` et ses propres prédictions. Le banc de la 09 n'est alors pas à rejouer : A6 reste « 4 4 ».

## Question : application de la liste, des tests et du rejeu

**Diff exact** (rendu depuis les fichiers de HEAD et les journaux du banc ; sha256 égaux aux variantes mesurées, `0c878e50…` et `908ceae6…`) :

- `taches.yml`, ligne 55 : `4dac0609a5d1…` remplacé par `0af5fd864126…` ; ligne 75 : `ee7e49ac8740…` remplacé par `4a50d53749f5…`.
- `porte_test.rego`, ligne 261 : `_prefetch_deb` passe de `4dac0609…` à `0af5fd86…`, avec un commentaire en fin de ligne (C4 de la 16, heure de l'accord, digest remplacé).
- Commentaires ajoutés dans `taches.yml`, juste avant chaque nouvelle référence (`@…@` est rempli par la date, l'accord et l'heure, lus dans le journal de la session) :

```
    # Auto-amorçage de la brique 16, C2 (signée le 05/12/2026 à 23:08:56 UTC, c2-taches-signer.log ; accord du propriétaire
    # « Signer et pousser (Reco.) ») : 16-matrice-complete/auto-amorcage/taches/prefetch-deb.signee.yaml, fichier signé de la 06
    # dont seule l'image change : graine plateforme/graines/sbuild-debian13@627a3614 au lieu de l'amorce. Jouée dans un pod
    # d'essai avant signature (C2). Remplace 4dac0609 (image d'amorce), retirée le @DATE@ (accord « @ACCORD@ », @HEURE@) après
    # C6 (fermeture e47f8719 reproduite) et R (graine 627a3614 reproduite) ; banc : 16-matrice-complete/auto-amorcage/c45-predictions.md
```

```
    # Auto-amorçage de la brique 16, C2 (même signature, même accord) : 16-matrice-complete/auto-amorcage/taches/
    # construire-builder.signee.yaml, fichier signé de la 07d dont seule l'image change (graine au lieu de l'amorce). Jouée dans
    # un pod d'essai avant signature (C2), puis par R (graine reconstruite au bit près). Remplace ee7e49ac (image d'amorce),
    # retirée le @DATE@ (même accord) ; le commentaire de la 07d ci-dessus la décrit pour mémoire
```

- `rejeu-bloc.sh` et `rejeu.sh` : variantes du banc **sans** le bloc OpenPGP.

**Ce que l'accord couvrirait**, dans l'ordre :
1. `c45-banc.sh` en passage 3, sur la variante sans OpenPGP (`OPENPGP=0`) ;
2. écriture des quatre fichiers dans le dépôt ;
3. `ec opa test` sur les fichiers du dépôt ;
4. un commit ;
5. bancs existants rejoués : celui du script frère (passage 6) et celui du branchement (passage 3), puis commit de leurs journaux.

Le script d'application est écrit après l'accord, commité et relu par le conseiller avant d'être lancé.

**Ce qu'il ne couvrirait pas** : la pose dans la ConfigMap, le Job de la porte, `repetition` d'OpenPGP, toute poussée. Jusqu'à la pose, le dépôt et la ConfigMap diffèrent, comme après D2. Le deb en service reste admis par la liste en service (M-4).

**Prédictions de l'application**

| N° | Mesure | Prédiction | Confiance |
|---|---|---|---|
| X-1 | banc, passage 3 (`OPENPGP=0`) | 29 OK, 0 KO : O-3 et O-4 sans objet ; O-1 « 0 0 », O-5 « 4 4 » | haute |
| X-2 | fichiers du dépôt après écriture | `rejeu-bloc.sh` et `rejeu.sh` égaux aux variantes du passage 3 ; `taches.yml` et `porte_test.rego` égaux aux variantes, commentaires exceptés | haute |
| X-3 | `ec opa test` sur les fichiers du dépôt | 39/39 | haute |
| X-4 | banc du script frère, passage 6 | 27 OK, 4 KO attendus : B2 et F1 (PipelineRuns rendus avec les nouveaux bundles, différents des témoins de la 07d) ; O2 « 1 5 » au lieu de « 1 1 » (le témoin `7fc9db05` cite l'amorce, absente de `PLATEFORME_AVANT`, et la nouvelle pipeline cite les nouvelles tâches, absentes de ses groupes) ; G2, KO de forme déjà connu depuis le passage 3 | moyenne (O2) |
| X-5 | banc du branchement, passage 3 | 42 OK, 4 KO attendus, tous dus à l'étape ajoutée : Z3 (29 au lieu de 28), Z4 (21 au lieu de 20), N3 (21/21 au lieu de 20/20), R9-3 (29/29 au lieu de 28/28). N2, N11 et D2 tiennent : `graine` vient entre `entree` et `sources`, et la reprise saute l'étape | haute |

**Options**
1. **Appliquer (Reco.)** : maintenant, liste, tests et rejeu sans OpenPGP, en un commit. OpenPGP suivra dans son propre commit, après `repetition`. La pose reste un accord à part.
2. **Attendre `repetition`** : un seul commit, comme le dit le cadrage. Il viendra après la correction des noms en `./`, les prédictions de `repetition`, son accord (signature par une clé jetable) et sa mesure.

## Accord

Question posée à 2026-12-06T21:24:04Z. Réponse « **Appliquer (Reco.)** » à 2026-12-06T21:25:45Z. Les deux heures sont lues dans le journal de la session.

L'accord couvre ce qui est listé plus haut : le banc en passage 3 sans OpenPGP, l'écriture des quatre fichiers, `ec opa test`, un commit, puis les bancs du script frère et du branchement. Il ne couvre ni la pose, ni le Job, ni `repetition`, ni la poussée. Le script d'application est écrit après l'accord.

## Scripts d'application (après l'accord)

`c45-banc.sh` reçoit `OPENPGP=0` et `GARDER=1`. `c45-appliquer.sh` est écrit après l'accord et commité (`c1cb8625`). Le conseiller l'a relu, et l'a retouché avant tout lancement :
- gardes contre les fichiers vides et les attendus vides ; `GARDER=1` et `OPENPGP=0` lus dans le journal du passage 3 ;
- contrôles faits sur des copies **avant** toute écriture dans le dépôt, et retour à HEAD si un contrôle échoue après la copie ;
- `shellcheck` en place, comme A2 du banc frère et Z2 du branchement ;
- dans la variante, la ligne 272 de `rejeu.sh` (« S1 sauf amorce ») corrigée, un additif daté ajouté, et le commentaire des constantes de la graine qui annonçait OpenPGP corrigé.

**`taches.yml` n'est pas écrit par le script.** Son en-tête dit « jamais écrit par les scripts ». L'étape `ecrire` prépare la liste commentée hors du dépôt. La session la recopie, comme pour D2. L'étape `controler` la contrôle ensuite, avec `ec opa test` sur les quatre fichiers du dépôt. Ces retouches n'ont pas été relues par le conseiller.

**Réserve (B7 et B8)** : le rejeu joue `etape_pipeline` de `pipeline-go.sh` et de `fermeture-go.sh` avec les nouvelles pipelines, ce qui n'a jamais été joué tel quel. Par lecture :
- R a mesuré, avec la nouvelle pipeline `builder-sbuild`, ce que vérifient E2 à E8, Kata pour `construire`, la réussite et la signature par Chains (E9) ;
- C6 a mesuré ce que vérifient P1 à P3 de B8 : réussite, fermeture `e47f8719`, signature.

Ne sont pas confrontés : le parallélisme de `prefetch` et `preparer`, ainsi que le nœud (E1). Ils ne dépendent pas des tâches changées, seulement de la forme de la pipeline, inchangée hors épingles.

## Application (accord « Appliquer (Reco.) », 21:25:45Z)

| N° | Résultat |
|---|---|
| X-1 | banc, passage 3 ([`c45-banc-passage3.log`](c45-banc-passage3.log), de 21:33:40Z à 21:33:48Z) : **29 OK, 0 KO**, conforme ; variantes gardées (`rejeu-bloc.sh` `4b245331…`, `rejeu.sh` `9d27125a…`) |
| X-2, X-3 | `ecrire`, passage 1 ([`c45-appliquer-ecrire-passage1.log`](c45-appliquer-ecrire-passage1.log), 21:33:55Z) : arrêt sur un KO de forme. Le mode du disque (775 pour `rejeu.sh`, antérieur) était comparé au mode de git, qui ne garde que le bit d'exécution. Les trois fichiers ont été rendus à HEAD. **Écart** : ce retour s'est fait par `git checkout` sous `umask 077`, qui les a mis en 700 et 600. Modes rétablis à la main : 755 et 775, lus avant le passage ; 664 pour `porte_test.rego`, inféré de `porte.rego` et de `taches.yml`. Le script a été corrigé (bit d'exécution comparé, retour par `git show`) |
| X-2, X-3 | `ecrire`, passage 2 ([`c45-appliquer-ecrire.log`](c45-appliquer-ecrire.log), 21:34:41Z) : 18 OK ; contrôles sur copies avant l'écriture (`ec opa test` 39/39), puis copie, modes gardés, `shellcheck` en place sans avis. Liste commentée recopiée par la session (`8951cb81…`, mode 664). `controler` ([`c45-appliquer-controler.log`](c45-appliquer-controler.log), 21:34:53Z) : 11 OK ; liste hors commentaires égale à la variante, **`ec opa test` sur les fichiers du dépôt : 39/39** ; variantes gardées effacées |
| — | commit `c1342317` : `taches.yml`, `porte_test.rego`, `rejeu-bloc.sh`, `rejeu.sh` |
| X-4 | banc du script frère, passage 6 (`08-trust-plane/resultats/rejeu-go-amont-bloc-banc-6.log`, 21:35:21Z) : **27 OK, 4 KO, tous prédits** (B2, F1, O2 « 1 5 », G2). `entree` jouée sous le TAG `banc-bloc-6` sans KO, graine contrôlée. La nature de l'écart de B2 et F1 (le bundle seul) est attendue par lecture, mais n'est pas mesurée : le banc ne garde pas les rendus |
| X-5 | banc du branchement, passage 3 (`rejeu-go-amont-branchement-banc-3.log`, 21:35:25Z) : **42 OK, 4 KO, tous prédits** (Z3 29, Z4 21, N3 21/21, R9-3 29/29) |

**État** : le dépôt fait confiance à `prefetch-deb@0af5fd86` et `construire-builder@4a50d537`, dont l'image est la graine, et plus à `4dac0609` ni `ee7e49ac`, dont l'image est l'amorce. Le rejeu restaure la graine au lieu de copier l'amorce depuis docker.io. **Rien n'est posé** : la ConfigMap de la porte garde l'ancienne liste, et le deb en service y reste admis (M-4). Le second passage d'OpenPGP vérifie encore dans l'amorce, tirée du cache de l'hôte.

**Réserves** :
- relancés, `s4b.sh` (`etape_taches_deb`), les `prealables` de `pipeline-go.sh`, `fermeture-go.sh` et `porte-go*.sh` (`poser`) refuseraient. Aucun n'est dans le rejeu ;
- B7 et B8 n'ont jamais été joués tels quels avec les nouvelles pipelines (E1 non confronté) ;
- les bancs existants gardent leurs attendus d'avant : leurs KO prédits sont documentés ici, sans retouche de ces bancs.

**Suivant**, chacun avec ses accords :
- la **pose** dans la ConfigMap, avec le Job de la porte sur le deb en service et le retour arrière par la liste d'avant ;
- **OpenPGP** : corriger les noms en `./` dans la variante, prédire `repetition`, la jouer sous accord, puis faire le second commit ;
- ensuite Z.

## Temps

Compté en deux segments, la pause entre la question et la réponse étant exclue : de 20:48:23Z à 21:24:04Z (35 min 41 s), puis de 21:25:45Z à la fin de la consignation, 21:36:02Z (10 min 17 s). Soit **45 min 58 s** pour le banc et l'application de C4 et C5. La pose et OpenPGP restent à compter.
