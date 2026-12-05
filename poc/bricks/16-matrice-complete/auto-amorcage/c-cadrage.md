# Chantier d'auto-amorçage, C (cascade) : cadrage à sec

Préparé le 05/12/2026, à partir de 21:22:54Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et de l'hôte seulement. Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture**. Il a demandé la fermeture transitive des épingles, l'union des motifs, une classe par fichier et cinq mesures, faites ci-dessous.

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

**Scripts, classés à la main**

| Script | Rôle | Sort |
|---|---|---|
| `06/s1.sh` (étape `amorce`) | B1 du rejeu : copie l'amorce **depuis docker.io** dans `amont/library/debian` (ligne 138) | remplacé dans le rejeu par la restauration de la graine |
| `07d/rejeu-bloc.sh` | tables `F_*`, `PLATEFORME_AVANT` (ligne 193), `variante_openpgp` | modifié (C) |
| `07d/pipeline-go.sh` | B7 : contrôle E11 de la provenance, amorce attendue dans `resolvedDependencies` (ligne 348) | substitution dans le rejeu (R) |
| `07d/openpgp-go-4.sh` | second passage OpenPGP du rejeu, `couche()` à une seule couche | substitution dans `variante_openpgp` (C) |
| `07d/builder-go.sh`, `06/s4a.sh` | scripts de rendu et de signature des tâches de la 07d et de la 06 | modèles des nouveaux rendus, intouchés |
| `06/s2.sh`, `06/s5.sh`, `07d/openpgp-go.sh`, `09/o2.sh`, `09/o4.sh` | étapes closes | intouchés ; **les rejouer tirerait l'amorce : interdit après le 09/12** |
| `09/o2-releve.sh`, `09/o4-releve.sh` | relevés des étapes closes de la 09 | intouchés |
| `05/sante.sh` | relevé de santé de debuerreotype (doc 04) | intouché : ce n'est pas un rôle de l'amorce |
| `05/m1b-builders.sh` | son `@AMORCE@` est l'amorce **Rocky** (ligne 35) | hors sujet |

`09/o2.sh` a bâti la racine de signature de la 09 depuis l'amorce (génération 0, relevé en O). Cette racine est un dossier du cache de l'hôte, que le rejeu de zéro garde. La reconstruire depuis la graine serait une signature de plus. Elle est **hors de C** tant que le cache existe : c'est une limite écrite.

## Mesures demandées par le conseiller

1. **Ordre du rejeu.** Les tâches de B5a citeraient la graine. Aujourd'hui, la graine n'existe dans Zot qu'après B7 (`builds/builders/sbuild-debian13`, produite par la pipeline). `ordre_references` refuserait donc. La graine doit être restaurée **avant B5**, depuis le cache de G1. Droits de Zot (`08/stockage/zot.json`) :
   - `builds/**` : `poc-ecriture` et `poc-build` en lecture, création et mise à jour ; `poc-replay` en création ;
   - `**` (dont `amont/`) : `poc-ecriture` seul.
   La rétention `**` a `deleteUntagged: false` : un manifeste épinglé par digest reste servi si l'étiquette bouge. L'emplacement entre dans le fichier signé : **il se décide avant toute signature** (question 2).
2. **Anciennes références de `taches.yml`.** La règle `porte.fermeture_plateforme` (`porte.rego`, lignes 78 à 88) exige que la pipeline qui prouve la fermeture deb utilise `prefetch-deb` et `publier-fermeture`, **tous deux dans la liste revue**. La fermeture `e47f8719`, que la pipeline signée du deb en service `17cc214b` épingle (`pipeline_deb.log` du rejeu, ligne 4), a été produite par `prefetch-deb-sample-app@83169ee0`, donc par `prefetch-deb@4dac0609` (`fermeture.log`, lignes 4 et 22). Ce point est lu dans le commentaire de la règle ; le code de la règle n'a pas été rejoué. Retirer `4dac0609` ferait donc refuser ce deb au prochain jugement. La liste n'utilise pas `expires_on` : les anciennes références ont toujours été gardées ou retirées (« Garde les deux » le 26/11, retrait par D2 le 01/12).
3. **Emplacement des nouveaux fichiers signés.** Les 06 et 07d sont closes, et leurs journaux citent les sha256 actuels des fichiers. Je suis le précédent de la 07d, qui a écrit ses variantes dans son propre dossier sans toucher la 06 : les quatre nouveaux fichiers signés iront sous ce dossier. Les anciens restent en place.
4. **Script des tâches.** V a joué les scripts lus dans les fichiers signés (`v-banc.sh`, lignes 52 et 79 à 83 : `yq '.spec.steps[0].script'`). Seules les variables de Tekton y étaient remplacées. Règle de C : **seul le champ `image:` change**, avec les commentaires d'en-tête. Le `script` de chaque tâche doit rester égal au bit près à celui du fichier signé actuel, contrôlé avant la signature. Les paramètres de la pipeline (`AMORCE_PAQUETS` compris) ne changent pas : seules les épingles des tâches changent.
5. **09 et second passage.** `couche()` exige une seule couche dans `openpgp-go-4.sh` (ligne 75), `openpgp-go.sh` (ligne 66) et `o4.sh` (ligne 55). La graine en a deux. Seul `openpgp-go-4.sh` est dans le rejeu : C le change par substitution dans `variante_openpgp`. Il faut choisir la couche racine par son digest, lu dans le journal de G1, et remplacer `DEB_M` ainsi que le chemin du cache. `openpgp-go.sh` et `o4.sh` sont des étapes closes, intouchées.
6. **Étapes datées.** Aucun témoin de C n'exige l'amorce. V a déjà montré que les scripts produisent `627a3614` avec la graine pour image. Le témoin de non-régression de la porte (deb en service) ne la tire pas. **Rien à jouer avant le 09/12.**

## Sous-jalons de C

Tous restent à préparer, prédire et commiter avant leur accord.

| N° | Contenu | Accords |
|---|---|---|
| C1 | Restauration de la graine dans Zot à l'emplacement choisi (question 2), depuis le cache de G1, image et `.att` ; relecture anonyme | écriture dans le vrai Zot (accord nommé) |
| C2 | Rendu des deux tâches (image = graine, script égal au bit près), pod d'essai court de chacune, signature par la clé des tâches, bundles poussés | pods, signatures, écritures dans Zot |
| C3 | Rendu et signature des deux pipelines (épingles des nouvelles tâches), bundles poussés | signatures, écritures dans Zot |
| C4 | Liste de la porte : deux références ajoutées ; sort des anciennes selon la question 1 ; pose dans la ConfigMap de la porte | revue de la liste par le propriétaire ; changement de politique du cluster |
| C5 | Rejeu : tables `F_*`, `PLATEFORME_AVANT`, B1 remplacé par la restauration, substitutions de `variante_openpgp` et du contrôle E11 de B7 ; banc à sec, puis bloc 06 essayé dans un Zot jetable | pods du Zot jetable |
| C6 | Selon la question 1 : rien de plus, ou chaîne deb rejouée (fermeture, deb, VSA, dépôt signé, porte) | selon l'option |

## Question 1 (périmètre) : que deviennent les anciennes tâches dans la liste de la porte ?

1. **Garder les deux (Recommandé)** : les nouvelles références de `prefetch-deb` et `construire-builder` sont ajoutées, les anciennes restent. Le deb en service et sa fermeture restent admis sans rien reconstruire. C s'arrête à C5.
   - **Prix** : la liste fait encore confiance à deux tâches dont l'image est l'amorce. Une fermeture construite par l'ancienne pipeline resterait admise. Le retrait est reporté à une reconstruction de la chaîne deb, comme pour la 06 (« Garde les deux » le 26/11, retrait par D2 le 01/12).
2. **Retirer les anciennes** : la liste ne fait plus confiance qu'aux tâches de la graine. Le deb en service serait refusé au prochain jugement, donc la chaîne deb est rejouée en C6, avec ses accords : signature OpenPGP, push de VSA, porte.
   - **Prix** : environ 4 h de plus (C6), estimé d'après le rejeu du bloc de la 07d. Le rejeu de zéro entier a pris 2 h 39 min le 01/12.
Une troisième voie, garder puis retirer en R, revient à l'option 2 : R ne reconstruit que la graine, donc le deb en service serait refusé sauf si la chaîne deb est rejouée.

Cette question décide du **périmètre**. La question 2 décidera de l'**emplacement** de la graine dans Zot (`builds/builders/sbuild-debian13`, où R la republie, ou un dépôt d'amorce à part sous `amont/`). Elle sera posée après la réponse, dans un second envoi.

## Estimation

- C reste à **10 h** avec l'option 1 (C1 à C5). L'option 2 l'élèverait à environ **14 h** : le total du chantier passerait de 22 h à 26 h.
- Le seuil reste à **44 h** : il a été fixé sur l'estimation initiale, et un dépassement déclenche une décision.
- Ces chiffres sont **estimés, non mesurés**.

## Portée

Ce cadrage ne vaut ni pod, ni requête, ni signature, ni écriture dans Zot, ni modification des 06, 07d, 08 et 09. Les fichiers signés actuels restent en place.
