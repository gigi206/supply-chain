# Chantier d'auto-amorçage, C (cascade) : cadrage à sec

Préparé le 05/12/2026, à partir de 21:22:54Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture**. Il a demandé la fermeture transitive des épingles, l'union des motifs, une classe par fichier et six mesures, faites ci-dessous.

## Ce que C doit produire

Après C, aucune tâche ni pipeline en service ne tire l'amorce `debian:trixie-20261104-slim` (`7378260c`) : la graine `sbuild-debian13@627a3614` la remplace comme image. Le second passage de vérification OpenPGP se fait dans la couche racine de la graine (décision O, 21:18:03Z). Le bloc 06 du rejeu de zéro restaure la graine au lieu de copier l'amorce depuis docker.io.

## Tri mesuré

Script [`c-lectures.sh`](c-lectures.sh), journal [`c-lectures.log`](c-lectures.log) (2026-12-05T21:27:55Z, HEAD `0a1befe9`). Le premier passage (21:27:38Z) lisait aussi les worktrees des autres sessions, sous `.claude/` : ce dossier est exclu depuis. Son journal nomme ces worktrees ; il est gardé sur l'hôte, hors de git (`~/.cache/supply-chain-poc/16/auto-amorcage/c-lectures-passage1.log`).

**Motifs** : digest entier, préfixe `7378260c`, étiquette `trixie-20261104`, `@AMORCE@`, et `AMORCE=`, `DEB_M=`, `DEBIAN_IMAGE=` quand la même ligne cite l'amorce. **88 fichiers** (E0 en comptait 80, sur le seul préfixe) :

| Classe | Nombre | Sort dans C |
|---|---|---|
| Résultats (`resultats/`) | 60 | historiques, intouchés |
| Fichiers signés | 3 | voir plus bas |
| Gabarits `@AMORCE@` | 5 | 2 de la 05 hors sujet ; 3 deb |
| Liste de la porte (`taches.yml`) | 1 | revue par le propriétaire |
| Scripts | 15 | classés à la main ci-dessous |
| Documents | 4 | doc 04, README des 06, 08 et 09 : mis à jour en Z |

**Fermeture transitive des épingles** (tables `F_*` de `rejeu-bloc.sh`) : **4 bundles**, puis point fixe.

| Niveau | Fichier signé | Bundle | Cité par |
|---|---|---|---|
| 0 | `06/builder/prefetch-deb.signee.yaml` | `tekton/tasks/prefetch-deb@4dac0609` | les deux pipelines, `taches.yml`, `porte_test.rego`, `s4b.sh`, `fermeture-go.sh`, `pipeline-go.sh`, `rejeu-bloc.sh` |
| 0 | `07d/builder/construire-builder.signee.yaml` | `tekton/tasks/construire-builder@ee7e49ac` | `builder-sbuild`, `taches.yml`, `pipeline-go.sh`, `porte-go*.sh`, `rejeu-bloc.sh` |
| 1 | `07d/builder/builder-sbuild.signee.yaml` | `tekton/pipelines/builder-sbuild@271dbb2f` | `rejeu-bloc.sh` seul (et deux README) |
| 1 | `07d/fermetures/prefetch-deb-sample-app.signee.yaml` | `tekton/pipelines/prefetch-deb-sample-app@83169ee0` | `rejeu-bloc.sh` seul (et le README de la 07d) |

**Correction de l'estimation** : la ligne C d'[`estimation.md`](estimation.md) ne nommait que la pipeline `builder-sbuild`. La pipeline de fermeture `prefetch-deb-sample-app` épingle aussi `prefetch-deb@4dac0609` : elle est dans la cascade.

Le troisième fichier signé, `06/builder/construire-builder.signee.yaml`, est hors du rejeu et hors de la liste depuis D2 (01/12). Sa génération `749d746c` n'est plus servie : il reste **intouché**.

**Scripts et fichiers, classés à la main** : les deux sections du journal. **Retouché** après la relecture du conseiller (après `a58a4560`), qui a relevé six fichiers de la fermeture sans classe.

| Fichier | Rôle | Sort |
|---|---|---|
| `06/s1.sh` (étape `amorce`) | B1 du rejeu : copie l'amorce **depuis docker.io** dans `amont/library/debian` (ligne 138) | remplacé dans le rejeu par la restauration de la graine |
| `07d/rejeu-bloc.sh` | tables `F_*` (lignes 98 à 106), `PIPE_BUILDER` et `PIPE_FERMETURE` (lignes 85 et 86 : les pipelines ne sont lancées que par ces digests, aucune étiquette), `PLATEFORME_AVANT` (ligne 193), `variante_openpgp` | modifié (C5) |
| `07d/pipeline-go.sh` | rendu et signature de `builder-sbuild` (`rendre`, `etape_prealables` : `PF`, `CB`, lignes 54 et 57) ; contrôle E11 de la provenance (amorce et bundles attendus, lignes 347 à 352) dans `etape_provenance` | **le rejeu n'en joue que `etape_pipeline`** (B7, `charger_builder`, constantes `IMAGE GO_SHA PVC PR ECARTS`) : le journal `builder.log` du rejeu s'arrête à E9. Modèle du rendu de C3 ; le contrôle de la provenance avec la graine relève de R |
| `07d/fermeture-go.sh` | rendu et signature de `prefetch-deb-sample-app` (`PD`, ligne 40 ; `rendre`, `etape_prealables`) ; B8 du rejeu par `etape_pipeline` seule | modèle du rendu de C3, intouché ; B8 suit `PIPE_FERMETURE` |
| `07d/openpgp-go-4.sh` | second passage OpenPGP du rejeu, `couche()` à une seule couche | substitution dans `variante_openpgp` (C5) |
| `07d/builder-go.sh`, `06/s4a.sh` | rendu et signature des tâches de la 07d et de la 06 | modèles des rendus de C2, intouchés |
| `06/s4b.sh` | `ref_revue prefetch-deb 4dac0609` (ligne 211) dans `etape_taches_deb` ; le rejeu ne joue que `taches_sources` et `sources` (B3) | intouché |
| `07d/porte-go-9.sh` | `NOUVELLES` (ligne 33, dont `ee7e49ac`) lu seulement par `etape_poser` (lignes 53 et 59) ; le rejeu ne joue que `juger` (B14), dont J0 compare la liste du cluster à celle du dépôt | intouché ; J0 suit la liste posée en C4 |
| `07d/porte-go.sh`, `07d/porte-go-4.sh` | étapes closes de la porte | intouchés |
| `08/politique/porte/porte_test.rego` | `_prefetch_deb` (ligne 261) : tests sur des provenances réelles, joués avec la liste | à rejouer en C4 ; à changer seulement si la référence sort de la liste |
| `06/s2.sh`, `06/s5.sh`, `07d/openpgp-go.sh`, `09/o2.sh`, `09/o4.sh` | étapes closes | intouchés ; **les rejouer tirerait l'amorce : interdit après le 09/12** |
| `09/o2-releve.sh`, `09/o4-releve.sh` | relevés des étapes closes de la 09 | intouchés |
| `05/sante.sh` | relevé de santé de debuerreotype (doc 04) | intouché : ce n'est pas un rôle de l'amorce |
| `05/m1b-builders.sh` | son `@AMORCE@` est l'amorce **Rocky** (ligne 35) | hors sujet |

`09/o2.sh` a bâti la racine de signature de la 09 depuis l'amorce (génération 0, relevé en O). Cette racine est un dossier du cache de l'hôte, que le rejeu de zéro garde. La reconstruire depuis la graine serait une signature de plus. Elle est **hors de C** tant que le cache existe : c'est une limite écrite.

## Mesures demandées par le conseiller

1. **Ordre du rejeu.** Les tâches de B5a citeraient la graine. Aujourd'hui, la graine n'existe dans Zot qu'après B7 (`builds/builders/sbuild-debian13`, produite par la pipeline). `ordre_references` refuserait donc. La graine doit être restaurée **avant B5**, depuis le cache de G1. Droits de Zot (`08/stockage/zot.json`) :
   - `builds/**` : `poc-ecriture` et `poc-build` en lecture, création et mise à jour ; `poc-replay` en création ;
   - `**` (dont `amont/`) : `poc-ecriture` seul.
   La rétention `**` a `deleteUntagged: false` : un manifeste épinglé par digest reste servi si l'étiquette bouge. L'emplacement entre dans le fichier signé : **il se décide avant toute signature** (question 3).
2. **Anciennes références de `taches.yml`**, lues dans le **code** de `porte.rego` (règle non rejouée).
   - **`prefetch-deb@4dac0609`.** La règle `porte.fermeture_plateforme` (lignes 107 à 112, puis `_fermeture_prouvee` et `_prefetch`, lignes 155 à 172) exige qu'**au moins une** attestation de la fermeture soit la provenance d'une pipeline aux deux tâches `prefetch-deb` et `publier-fermeture`. Elle exige aussi `count(tekton.untrusted_task_refs(taches, {})) == 0` (ligne 170) : les deux tâches doivent être dans la liste. La fermeture `e47f8719` est épinglée par la pipeline signée du deb en service `17cc214b` (`pipeline_deb.log` du rejeu, ligne 4). Elle a été produite par `prefetch-deb-sample-app@83169ee0`, donc par `prefetch-deb@4dac0609` (`fermeture.log`, lignes 4 et 22). **Retirer `4dac0609` seul ferait refuser ce deb au prochain jugement.**
   - En revanche, la règle lit **toutes** les attestations de la fermeture (`some att`, ligne 156). Si la nouvelle pipeline de fermeture reproduit le digest `e47f8719`, sa provenance, qui cite la nouvelle `prefetch-deb`, suffit à prouver la fermeture. Le deb en service reste alors admis **sans reconstruire le deb**. Le rejeu a déjà reproduit `e47f8719` deux fois (P2, `fermeture.log`, lignes 19 et 37), mais avec l'amorce pour image. Avec la graine, ce n'est **pas mesuré** : V n'a joué `prefetch-deb` que sur la liste du constructeur.
   - **`construire-builder@ee7e49ac`.** Aucune provenance jugée ne la cite. La porte ne juge pas la provenance de l'image de build (lignes 87 et 88). Le deb cite `construire-deb`, pas `construire-builder`. Les scripts du rejeu ne la contrôlent que par les tables `F_*`, que C5 change. Seule `etape_poser` de `porte-go-9.sh` la nomme, et le rejeu ne la joue pas. **La retirer ne change aucun verdict mesuré**. La garder ferait toujours confiance à une tâche **privilégiée** dont l'image est l'amorce. Sa contrepartie est d'avoir construit l'image en service (question 2). Son sort est la question 2.
   - La liste n'utilise pas `expires_on`. Les anciennes références ont toujours été gardées ou retirées (« Garde les deux » le 26/11, retrait par D2 le 01/12, banc à sec `rejeu-go-amont-d2-predictions.md`, lu après `07662ac7`).
3. **Emplacement des nouveaux fichiers signés.** Les 06 et 07d sont closes, et leurs journaux citent les sha256 actuels des fichiers. Je suis le précédent de la 07d, qui a écrit ses variantes dans son propre dossier sans toucher la 06 : les quatre nouveaux fichiers signés iront sous ce dossier. Les anciens restent en place.
4. **Script des tâches.** V a joué les scripts lus dans les fichiers signés (`v-banc.sh`, lignes 52 et 79 à 83 : `yq '.spec.steps[0].script'`). Seules les variables de Tekton y étaient remplacées. Règle de C : **seul le champ `image:` change**, avec les commentaires d'en-tête. Le `script` de chaque tâche doit rester égal au bit près à celui du fichier signé actuel, contrôlé avant la signature. Les paramètres de la pipeline (`AMORCE_PAQUETS` compris) ne changent pas : seules les épingles des tâches changent.
5. **09 et second passage.** `couche()` exige une seule couche dans `openpgp-go-4.sh` (ligne 75), `openpgp-go.sh` (ligne 66) et `o4.sh` (ligne 55). La graine en a deux. Seul `openpgp-go-4.sh` est dans le rejeu : C le change par substitution dans `variante_openpgp`. Il faut choisir la couche racine par son digest, lu dans le journal de G1, et remplacer `DEB_M` ainsi que le chemin du cache. `openpgp-go.sh` et `o4.sh` sont des étapes closes, intouchées.
6. **Étapes datées.** Aucun témoin de C n'exige l'amorce. V a déjà montré que les scripts produisent `627a3614` avec la graine pour image. Le témoin de non-régression de la porte (deb en service) ne la tire pas. **Rien à jouer avant le 09/12.**

## Lectures complémentaires (après `07662ac7`)

Le conseiller les a demandées après `07662ac7`.

- **Tests de la porte.** Le précédent D2 (`08/resultats/rejeu-go-amont-d2-predictions.md`, lignes 12 à 24 et 54 à 61) a été lu. Les 39 tests y passaient avec la liste réduite, mais D2 ne retirait que des tâches que la porte ne lit pas à la ligne 170. Ici, `porte.deny` lit la liste à la ligne 170, sur les tâches des fermetures. Or `porte_test.rego` construit ses provenances de fermeture deb avec `_prefetch_deb` = `4dac0609` (ligne 261). Retirer `4dac0609` ferait donc **probablement** échouer des tests. Ce n'est **pas mesuré** : ce sera le banc à sec de la pose (tests joués avec la liste variante, comme T de D2).
- **Reproduction de `e47f8719`.** La fermeture prédite de la 07d (`fermeture-go.sh`, lignes 145 à 158) a été calculée sur l'hôte : fichiers de la fermeture en service, moins les 4 paquets Go, repoussés par la commande de `publier-fermeture`. Le script de `prefetch-deb` ne met dans `miroir/` que des fichiers téléchargés par `apt-helper` avec leur sha256, revérifiés ensuite (lignes 11 à 16 du script signé). Le **contenu** de la fermeture ne dépend donc pas de l'image. La poussée (`pousser_fermeture`, lignes 106 à 112, même commande que `publier-fermeture`) fait de chaque fichier brut une couche (`oras push`, fichiers triés, date fixée à 1970) : ni dates ni modes n'entrent dans le digest. Lu après `5f2a6475`. Confiance : **haute**, non mesurée.
- **Attestations comptées.** Le relevé de la 20 (`20-kpi/releve-zot.sh`, lignes 66 à 76) compte les attestations de chaque sujet (`att N`). C6 en ajouterait au moins une à `e47f8719`, qui est en service. Ce sera à prédire en C6.

## Sous-jalons de C, dans l'ordre

Tous restent à préparer, prédire et commiter avant leur accord. **Mesuré une fois, puis par lecture** : le PipelineRun `s5-07d-builder-1` de l'étape 5 de la 07d a tourné avec `construire-builder@ee7e49ac` à 19:57:37Z le 26/11 et a réussi (`pipeline-go-pipeline.log`, lignes 1 à 5), avant la pose de cette référence dans la ConfigMap à 21:51:07Z (`porte-go-poser.log`, lignes 1 et 5). Les PipelineRuns ne consultent pas la liste de la porte, seules les signatures des tâches sont vérifiées, par la VerificationPolicy (`reseau.log` du rejeu, ligne 18). La liste n'est lue que par la porte et par les contrôles des scripts, dont `republier` du rejeu, qui lit le fichier du dépôt (`taches.log`, ligne 5). La fermeture et R peuvent donc tourner **avant** la pose. **Retouché** après `5f2a6475` : C4 et C5 viennent après R, dans le même commit, car `republier` refuserait des tables `F_*` dont les références manquent à la liste du dépôt.

| N° | Contenu | Accords |
|---|---|---|
| C1 | Restauration de la graine dans Zot à l'emplacement choisi (question 3), depuis le cache de G1, image et `.att` ; relecture anonyme | écriture dans le vrai Zot (accord nommé) |
| C2 | Rendu des deux tâches (image = graine, script égal au bit près), pod d'essai court de chacune, signature par la clé des tâches, bundles poussés | pods, signatures, écritures dans Zot |
| C3 | Rendu et signature des deux pipelines (épingles des nouvelles tâches), bundles poussés | signatures, écritures dans Zot |
| C6 | Avec l'option 1 de la question 1 seulement : fermeture rejouée par la nouvelle pipeline, digest comparé à `e47f8719`, attestation ajoutée prédite ; sinon, rien | PipelineRuns, `snapshot.debian.org` depuis le cluster, écriture dans Zot |
| R | Jalon suivant de l'estimation, inchangé : reconstruction signée de la graine par la nouvelle pipeline | PipelineRun, écriture dans Zot |
| C4 + C5 | **Un seul commit, après R** : liste de la porte (ajouts et retraits) et rejeu (tables `F_*`, `PIPE_BUILDER`, `PIPE_FERMETURE`, `PLATEFORME_AVANT`, B1 remplacé par la restauration, substitution de `variante_openpgp`). Bancs à sec : tests de la porte avec la liste variante (banc T de D2) et banc du rejeu. Puis **une seule pose** dans la ConfigMap, jugement du deb en service, bloc 06 essayé dans un Zot jetable. Retour arrière par la liste d'avant (`taches-avant.yml`, comme `porte-go.sh`) | revue de la liste par le propriétaire ; **une pose = un accord de politique** ; avec l'option 1 de la question 1, retouche de `porte_test.rego` = changement de politique (précédent D2, lignes 42 et 43) ; Job de la porte ; pods du Zot jetable |

## Question 1 (périmètre) : que devient `prefetch-deb@4dac0609` dans la liste de la porte ?

1. **Retirer, fermeture rejouée (Recommandé)** : en C6, la nouvelle pipeline rejoue la fermeture. Si le digest est `e47f8719`, l'ancienne référence sort de la liste à la pose unique, puis la porte juge le deb en service. La liste ne fait plus confiance à aucune tâche dont l'image est l'amorce (avec l'option 1 de la question 2), et la nouvelle pipeline de fermeture est jouée une fois.
   - **Prix** : environ 2 h de plus. Le prefetch sort par `snapshot.debian.org`. Une attestation de plus sur une fermeture en service. Des tests de la porte (`porte_test.rego`) sont probablement à changer, ce qui est un **changement de politique à soumettre** avec la pose (précédent D2) ; non mesuré, banc T de D2 avant la pose.
   - **Branche non mesurée** : si le digest diffère, l'ancienne référence n'est pas retirée et le deb en service n'est pas touché. Comme pour V, ce serait une **décision** avec toi, pas une rallonge silencieuse.
   - **Seconde condition** : la provenance de la graine `627a3614` cite aussi `prefetch-deb@4dac0609` (question 2). Comme pour `construire-builder`, l'ancienne référence ne sort que si R reproduit `627a3614`. **Sans `627a3614` en R, aucune ancienne référence ne sort sans décision.**
2. **Garder `4dac0609`** : la nouvelle référence est ajoutée, l'ancienne reste. Rien n'est rejoué.
   - **Prix** : la liste fait encore confiance à une tâche dont l'image est l'amorce. Une fermeture construite par l'ancienne pipeline resterait admise. La nouvelle pipeline de fermeture ne sera jouée qu'au prochain rejeu : c'est une limite écrite. Le retrait est reporté, comme pour la 06 (« Garde les deux » le 26/11, retrait par D2 le 01/12).

## Question 2 (indépendante) : que devient `construire-builder@ee7e49ac` dans la liste ?

**Retouché** après `5f2a6475`. Le précédent du 26/11 a gardé la version de la 06 parce qu'elle « a construit l'image de builder en service » (commentaire de `taches.yml`). La même raison vaut ici. La provenance de la graine `627a3614`, gardée par G1, cite `construire-builder@ee7e49ac`, `prefetch-deb@4dac0609` et l'amorce `7378260c` ([`c-lectures-2.sh`](c-lectures-2.sh), journal [`c-lectures-2.log`](c-lectures-2.log), 21:42:13Z). Cette attestation a été vérifiée par cosign en G1 (`g1-graine.log`, lignes 33 et 34 : deux enveloppes valides). R reconstruira le même digest par la nouvelle tâche. C'est la logique de la question 1, qui retire l'ancienne `prefetch-deb` une fois le même digest prouvé par la nouvelle.

1. **Retirer après R (Recommandé)** : la référence sort à la pose unique de C4 et C5, qui vient après R. Si R donne `627a3614`, la nouvelle tâche aura produit l'image en service.
   - Ce choix suit le précédent du 26/11. Comme rien n'exige les nouvelles références dans la ConfigMap avant R (par lecture, voir les sous-jalons), il ne coûte **pas de seconde pose**.
   - **Prix** : une tâche privilégiée dont l'image est l'amorce reste listée jusqu'à R. Après le 09/12, elle ne pourrait plus tourner sans tirer l'amorce.
   - Si R ne donne pas `627a3614`, la référence reste listée, et c'est une décision avec toi.
2. **Retirer à la pose, quoi que donne R** : elle ne diffère de l'option 1 que si R échoue. C'est un écart au précédent, qui fait gagner une liste sans l'ancienne tâche même dans ce cas.
   - **Prix** : si R ne reproduit pas l'image en service, elle ne serait plus rattachée à une tâche listée. La porte ne juge pas l'image de build : aucun verdict mesuré ne change.
3. **Garder** : une tâche privilégiée dont l'image est l'amorce reste listée, sans contrepartie mesurée.

La question 3 décidera de l'**emplacement** de la graine dans Zot (`builds/builders/sbuild-debian13`, où R la republie, ou un dépôt d'amorce à part sous `amont/`). Elle dépend du périmètre : elle sera posée après les réponses, dans un second envoi.

## Réponses aux questions 1 et 2

2026-12-05T21:47:02Z (heure lue dans le journal de la session), dans le même envoi :

- question 1 : « **Retirer, rejouer (Reco.)** ». La fermeture sera rejouée par la nouvelle pipeline (C6). `prefetch-deb@4dac0609` ne sortira de la liste, à la pose unique après R, que si `e47f8719` **et** `627a3614` sont reproduits ; sinon, décision avec toi ;
- question 2 : « **Après R (Reco.)** ». `construire-builder@ee7e49ac` sortira à la même pose, si R reproduit `627a3614`.

Ces choix ne valent que pour la préparation : ni pod, ni signature, ni écriture dans Zot, ni pose. Chaque sous-jalon garde ses accords.

## Question 3 (emplacement de la graine dans Zot)

Le chemin entre dans les deux tâches signées : il se décide avant C2. Lectures (hôte et dépôt seuls) :

- **Admission** : la règle `images-zot-par-digest` exige seulement une image du Zot du PoC, par digest (`08c/politiques/kyverno/durcissement.yaml`, ligne 56). Les deux emplacements passent.
- **Droits** (`zot.json`) : `builds/**` s'écrit par `poc-ecriture` et `poc-build` (création et mise à jour) et par `poc-replay` (création). Un dépôt hors de `builds/` (`amont/`, `plateforme/`) s'écrit par `poc-ecriture` seul. Le rejeu écrit avec `poc-ecriture` (`auth_ouvrir`, `rejeu-bloc.sh`, ligne 117).
- **Provenance de R** : d'après la provenance de `627a3614`, Chains inscrit l'image des étapes parmi les dépendances. La provenance de `627a3614` cite ainsi `amont/library/debian@7378260c` et `plateforme/outils-horodatage@c7bebae2` (`c-lectures-2.log`).
- **Préfixes en usage** : `amont/` pour les copies d'images de tiers (`amont/library/debian`), `plateforme/` pour les images que le PoC bâtit pour lui-même (`plateforme/outils-prefetch`, `plateforme/outils-horodatage`).

1. **Dépôt à part, `plateforme/graines/sbuild-debian13` (Recommandé)** : la graine est copiée depuis le cache de G1, avec son `.att` et son `.sig`, dans un dépôt qui n'a qu'elle. Le choix porte sur un dépôt à part ; le nom est une proposition et peut changer.
   - **Gain** : la provenance de R citera `plateforme/graines/sbuild-debian13@627a3614` comme entrée, distincte du sujet `builds/builders/sbuild-debian13@627a3614`. Le critère de viabilité se lit dans la provenance elle-même : même digest, deux noms.
   - **Gain pour le rejeu de zéro** : B1 restaure la graine à part, et B7 reconstruit `builds/builders` sur un dépôt vide. Chaque rejeu rejoue donc le critère de V.
   - **`.att`** : les enveloppes gardées par G1 restent à part, sous l'étiquette `.att` de la graine. Celles de R s'ajoutent sous celle du produit : une clé de Chains par endroit.
   - **Prix** : C1 écrit **maintenant** dans le vrai Zot, par `poc-ecriture` (accord nommé). Il y a un dépôt de plus, avec les mêmes blobs (déduplication active). Le relevé de la 20 (`releve-zot.sh`, ligne 53) ne fait que lister les dépôts hors de `builds/` (`HORS|`), et `recalcul.py` ne lit pas ces lignes : par lecture, aucune valeur du seuil de la 20 ne change. L'effet sur les scans est à prédire en C1.
   - **Limites** : l'attestation copiée garde le nom de sujet `builds/builders/...`. Que cosign la vérifie à ce nouvel emplacement, par digest, n'est **pas mesuré** (prédit en C1). Elle n'est vérifiable par la clé de Chains en service que jusqu'au prochain rejeu de zéro, qui change cette clé (limite déjà écrite dans l'estimation).
2. **Emplacement du produit, `builds/builders/sbuild-debian13@627a3614`** : la graine est déjà servie à cet endroit (G1). C1 n'écrit rien dans le vrai Zot aujourd'hui ; le rejeu restaurera ce dépôt avant B5.
   - **Prix** : la provenance de R citera comme dépendance **le nom et le digest de son propre sujet**. Ce point fixe n'est pas une erreur, mais il est moins lisible. `genre()` de la 20 classe les énoncés par nom de tâche, pas les dépendances : il n'est pas concerné.
   - **`.att`** : après un rejeu de zéro, les enveloppes restaurées depuis G1, signées par l'ancienne clé de Chains, reviendraient sous l'étiquette `.att` du produit, où B7 ajoute les siennes : deux clés au même endroit.
   - **Prix pour le rejeu de zéro** : B7 pousserait un digest déjà présent, restauré par B1. Le critère reste vérifié par le digest calculé, mais il ne se lit plus dans Zot.

`amont/` n'est pas proposé : la graine n'est pas une image de tiers.

**Réponse** : « **Dépôt à part (Reco.)** », 2026-12-05T22:01:11Z (heure lue dans le journal de la session). La graine sera copiée sous `plateforme/graines/sbuild-debian13` en C1, avec son `.att` et son `.sig`. Ce choix ne vaut que la préparation : l'écriture dans le vrai Zot reste soumise à son accord nommé.

**Après C1** (05/12, passage terminé à 22:29:34Z, [`c1-predictions.md`](c1-predictions.md)) : la graine est écrite sous `plateforme/graines/sbuild-debian13`. Le nom n'est plus modifiable sans action sur la VM de Zot : aucun compte n'a `delete`.

**Pour R, quelle que soit cette réponse** : `627a3614` est déjà servie sous `builds/builders`, donc R poussera un digest présent. Or `zot.json` donne à `poc-images` la création sans la mise à jour. Le compte et la forme de la poussée de `publier-image` sont à lire, avec pour précédent les deux PipelineRuns du deb au rejeu. Ce point entre dans les prédictions de R, qui conditionne les deux retraits.

## Estimation

- C reste à **10 h** avec l'option 2 de la question 1 (C1 à C5). L'option 1 l'élèverait à environ **12 h** : le total du chantier passerait de 22 h à 24 h. **Option 1 retenue (21:47:02Z) : C à 12 h, total 24 h.** L'option 1 de la question 3 n'ajoute qu'une copie à C1, dans les 12 h. La question 2 ne change pas le nombre de poses : une seule, après R.
- Les six fichiers ajoutés au tri ne changent pas C5. Le rejeu ne joue pas les fonctions qui les citent ; seules les deux constantes `PIPE_*` s'ajoutent à C5.
- Le seuil reste à **44 h** : il a été fixé sur l'estimation initiale, et un dépassement déclenche une décision.
- Ces chiffres sont **estimés, non mesurés**.

## Portée

Ce cadrage ne vaut ni pod, ni requête, ni signature, ni écriture dans Zot, ni modification des 06, 07d, 08 et 09. Les fichiers signés actuels restent en place. Temps passé : de 21:22:54Z à la réponse 3 (22:01:11Z), 38 min 17 s. Suivant : C1 (restauration de la graine sous `plateforme/graines/sbuild-debian13`), à préparer à sec, prédire et commiter avant son accord nommé. **Mise à jour du 05/12** : C1 est fait (0 écart, [`c1-predictions.md`](c1-predictions.md)) ; C2 est fait (0 écart, [`c2-predictions.md`](c2-predictions.md)). **Mise à jour du 06/12** : C3 est fait (0 écart, [`c3-predictions.md`](c3-predictions.md)). C6 est fait ([`c6-predictions.md`](c6-predictions.md)) : `e47f8719` reproduite par la nouvelle pipeline ; la provenance nomme la graine par le nom que tient le nœud (`builds/builders/…`), si bien que le gain de nom annoncé pour l'option 1 de la question 3 n'est pas garanti sur `sc-build` (limite reportée sur R). R est fait ([`r-predictions.md`](r-predictions.md), 0 écart) : la nouvelle pipeline `builder-sbuild` redonne `627a3614`, sous le même nom que son sujet dans la provenance. Les deux conditions des réponses 1 et 2 sont remplies : `prefetch-deb@4dac0609` et `construire-builder@ee7e49ac` sortiront de la liste à la pose unique. C4 et C5 : banc à sec tenu ([`c45-predictions.md`](c45-predictions.md), 31 OK, 0 KO). Écart accepté à la lettre de ce cadrage (« Appliquer (Reco.) », 21:25:45Z) : OpenPGP, que rien ne lie à la liste, passe dans un second commit après `repetition`. La liste, les tests et le rejeu sont **appliqués** (`c1342317`). La pose reste à faire. **Mise à jour du 06/12, après OpenPGP** : la pose est faite ([`pose-predictions.md`](pose-predictions.md)), et OpenPGP aussi, par un second commit après `repetition` ([`openpgp-predictions.md`](openpgp-predictions.md)). Reste Z.
