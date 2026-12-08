# Brique 16, Debian 12 : Q, liste revue de la porte et pose (prédictions, à sec)

Écrit à sec le 08/12/2026 sur le « continue » du propriétaire (2026-12-08T10:34:03Z, heure lue dans le journal de la session). **Aucune commande `kubectl`**, même en lecture, aucune requête réseau, aucune lecture du vrai Zot. Lectures du dépôt et des journaux archivés seulement. Le conseiller a relu l'approche avant l'écriture. Ses demandes sont reprises ci-dessous : deux accords séparés, quatre Jobs au lieu de deux, retour automatique défini champ par champ, deux préalables du dessin traités avant la question de pose.

Q suit le [dessin](d12-dessin.md) (jalon Q : « pose unique de `taches.yml` (bundles de T et D), puis la porte sur le deb »). Modèle : C4+C5 puis la pose du 06/12 ([`c45-predictions.md`](../auto-amorcage/c45-predictions.md), [`pose-predictions.md`](../auto-amorcage/pose-predictions.md)).

## Ce que Q change dans la liste

Trois références sont **ajoutées**. Aucune n'est retirée : les références trixie restent, et les deux suites sont servies côte à côte. La liste passe de 21 à 24 références.

| Clé de `taches.yml` | Référence ajoutée | Origine (journal) | Artefact bookworm qui la cite |
|---|---|---|---|
| `tekton/tasks/prefetch-deb` | `c97c73d4…` | [`d12-t2-bundles-taches.log`](d12-t2-bundles-taches.log), ligne 71 | fermeture `builds/fermetures/sample-app-deb12@2ba7f426` ([`d12-p-fermeture.log`](d12-p-fermeture.log), ligne 134) ; constructeur `sbuild-debian12@5b257f00` ([`d12-b-build.log`](d12-b-build.log), ligne 251) |
| `tekton/tasks/construire-builder` | `fda4f065…` | `d12-t2-bundles-taches.log`, ligne 74 | constructeur `5b257f00` (`d12-b-build.log`, ligne 249) |
| `tekton/tasks/construire-deb` | `bde403c3…` | [`d12-d2-bundle-tache.log`](d12-d2-bundle-tache.log), ligne 53 | deb `builds/sample-app-deb12@ca044da7` ([`d12-d2-build.log`](d12-d2-build.log), ligne 141) |

- Chaque nouvelle référence est placée **après** les références trixie de sa clé, avec un commentaire daté, sur le modèle de C2.
- Les digests sont lus dans les journaux par le banc, jamais recopiés à la main.
- La liste est écrite par la session, comme en C4+C5 : l'en-tête de `taches.yml` dit « jamais écrit par les scripts ». Le commit est à relire par toi avant toute poussée.
- `porte.rego` et `porte_test.rego` ne changent pas. Aucune constante de test ne vise les trois références.

## Préalables du dessin, lus avant la question de pose

### Effet sur les rejeux (lu, non mesuré)

Le dessin demandait de lire cet effet avant Q (« Limites », ligne 151).

- **Rejeu de zéro** : `politique.sh`, ligne 1322, crée la ConfigMap de la porte depuis le fichier du dépôt. Un rejeu poserait donc les trois références. Mais il ne republie ni les bundles `16-d12`, ni le constructeur, ni le deb bookworm : `rejeu-bloc.sh` ne connaît que trixie et l'étiquette `16`. La liste porterait alors trois références vers des bundles absents de Zot. Une liste d'autorisation qui nomme un bundle absent n'admet rien de plus.
- **`republier`** (`rejeu-bloc.sh`, lignes 171 à 181) contrôle dans le sens fichier → liste, par `listee` (`commun.sh`, ligne 325, égalité exacte). Les tables `F_*` ne changent pas.
- **Lecteurs par préfixe** (`ref_revue` : `06/s4b.sh` ligne 211, `06/s4d.sh` ligne 477, `05/m4b.sh` lignes 633 à 637, `05/m1b-bundles.sh` lignes 325 et 326) : ils exigent une seule référence par préfixe de digest. Les préfixes ajoutés sont neufs, et aucun appel sans préfixe n'existe (`git grep`).
- **Lecteurs de la première référence d'une clé** (`preuves.sh`, ligne 1210 ; `07c/predire-publier-essai.sh`, lignes 46 et 48) : la clé `publier-essai` seule, que Q ne touche pas.
- **Aucun lecteur ne parcourt la liste** pour résoudre chaque référence dans Zot (`git grep` des lecteurs de `taches.yml`, hors `resultats/` et hors la 16).
- **Non lus** : `10-independent-replay/essais/referrer-porte.sh` (un essai) et les scripts sous `08-trust-plane/essais/` ne sont relevés que par leur nom.

### Additif à l'ADR 0002 (vrai choix, question à part)

L'ADR 0002 est **accepté** et ne porte que sur le rpm. Son point 5 ne couvre ni Debian ni Ubuntu (ligne 57). Le dessin demande un additif **avant la pose**. Texte proposé, de constat seulement :

> **Additif du 08/12/2026 (brique 16, Debian 12), constat sans changement de la décision.** Le deb suit en pratique le modèle de l'archive de l'utilisé. Sa fermeture ne contient que les paquets du verrou. Elle est tirée d'instantanés datés de `snapshot.debian.org` (bookworm et bookworm-security), revérifiée contre l'`InRelease` épinglé par la pipeline signée, et gardée dans Zot sous `builds/fermetures/` (`sample-app-deb12@2ba7f426`). Trixie suit le même modèle depuis la 06. La décision de cet ADR reste limitée au rpm ; l'étendre à Debian demanderait une décision du propriétaire.

Options : « Constat » (l'additif ci-dessus) ou « Reporter » (rien n'est écrit, et la pose attend ou part sans additif, selon ta réponse).

## Étape 1 : banc à sec, sur l'hôte seul

Lancé sous l'accord permanent du 18/11 : local, sans réseau, sans cluster, sans signature.

- **Script** : `d12-q-banc.sh`, sur le modèle de `c45-banc.sh`. Il est commité avant d'être lancé et relu par le conseiller.
- **Dossier de travail** : `~/.cache/supply-chain-poc/16/q-banc`, effacé à la fin.
- **Journal** : `d12-q-banc.log`, jamais réécrit.
- **Outils** : `ec` de mise (bibliothèque `conforma-policy` du commit de `politique.sh`, en cache sous `08/telechargements`), `tkn` 0.46.2, `shellcheck`.
- **Rien n'est modifié dans le dépôt.** Avec `GARDER=1`, la variante est copiée dans `~/.cache/supply-chain-poc/16/q-variante` pour l'étape 2.

| Id | Mesure | Prédiction | Confiance |
|---|---|---|---|
| A-1 | `taches.yml`, `porte.rego`, `porte_test.rego` et `rejeu-bloc.sh` égaux à HEAD | 4 | haute |
| A-2 | digests lus dans les journaux de T2 et D2 : une valeur chacun ; préfixes | 1 1 1 ; `c97c73d4 fda4f065 bde403c3` | haute |
| A-3 | `tkn task verify` des trois fichiers signés de `debian12/taches/` contre `taches.pub` (clé publique, hôte) | 3 acceptés | haute |
| A-4 | liste de HEAD : références ; empreinte ; présence des trois | 21 ; `8951cb81a52b01aa` ; 0 | haute |
| V-1 | variante : lignes `ref` ajoutées, lignes retirées (toutes) ; références | 3, 0 ; 24 | haute |
| V-2 | sous chaque clé touchée, la nouvelle référence vient en dernier | 3 sur 3 | haute |
| T-1 | `ec opa check` de la variante | sans erreur | haute |
| T-2 | `ec opa test`, liste et tests de HEAD | 39/39 | haute |
| T-3 | `ec opa test`, liste variante, tests de HEAD | 39/39 | haute |
| M-1 | banc : `_prov_fd` du fichier de test, `prefetch-deb` remplacée par `c97c73d4`, liste variante | ni `porte.fermeture_plateforme` ni `porte.construction_kata` | haute (lecture : `_prefetch`, `porte.rego`, lignes 160 à 177) |
| M-2 | même cas, liste de HEAD (témoin) | `porte.fermeture_plateforme` | haute |
| P-1 | tâches de la provenance du deb `ca044da7` (`d12-d2-build.log`, lignes 141 à 143) listées : variante ; HEAD | 3/3 ; 2/3 (`bde403c3` absente) | haute |
| P-2 | tâches de la provenance de la fermeture `2ba7f426` (`d12-p-fermeture.log`, lignes 134 et 135) : variante ; HEAD | 2/2 ; 1/2 | haute |
| P-3 | tâches de la provenance du constructeur `5b257f00` (`d12-b-build.log`, lignes 249 à 253) : variante ; HEAD | 5/5 ; 3/5 | haute |
| P-4 | tâches de la provenance du deb en service `17cc214b` (`07d-deb-go126/resultats/construction-go-4-provenance.log`, lignes 22 à 24) : variante ; HEAD | 3/3 ; 3/3 | haute |
| R-1 | références des tables `F_*` de `rejeu-bloc.sh` (tâches) absentes de la liste : variante ; HEAD | 0 ; 0 | haute |

**Bilan prédit** : 17 mesures, toutes conformes.

**Limites du banc.**
- M-1 et M-2 jouent une provenance reconstruite depuis le fichier de test, pas l'énoncé réel de P. Le Job de l'étape 3 est la première mesure réelle.
- `trusted_task` (bibliothèque de ec) n'est pas jouée au banc : `porte_test.rego` ne juge que `porte.deny`. Pour `bde403c3`, le banc ne mesure que la présence dans la liste (P-1).

## Étape 2 : appliquer dans le dépôt (premier accord)

- `taches.yml` = la variante du banc, recopiée par la session. Tests `ec opa test` rejoués sur le dépôt : 39/39 prédit.
- Un commit, à relire par toi avant toute poussée.
- Rien n'est posé : la ConfigMap garde la liste en service.

## Étape 3 : pose et jugements (second accord, envoi à part)

La question de pose ne part qu'après l'étape 2 et la réponse sur l'additif.

- **Script** : `d12-q-pose.sh`, neuf, sur le modèle de `pose.sh`. Il est écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé.
- **Arrêt fermé** : il s'arrête au premier `KO`. L'empreinte en service (`8951cb81`) reste une **prédiction** : le cluster est configuré par une autre session, et le script la lit avant tout patch.

### Quatre Jobs de la porte, sur deux images

| Job | Image | Liste | Rôle |
|---|---|---|---|
| 1 | `17cc214b` (deb trixie en service) | en service | témoin de non-régression |
| 2 | `ca044da7` (deb bookworm) | en service | **témoin négatif** : la porte refuse des tâches hors liste |
| 3 | `17cc214b` | nouvelle | non-régression |
| 4 | `ca044da7` | nouvelle | les codes de la liste disparaissent |

Jobs 2 et 4 : c'est la mesure discriminante qui manquait à la pose du 06/12. Celle-ci n'avait pas pu mesurer dans le cluster que « la porte refuse les anciennes tâches ».

### Déroulé

1. **`temoin`** :
   - accord recopié ; liste du dépôt égale à HEAD ; empreinte du dépôt lue ;
   - empreinte de `taches.yml` dans le cluster égale à `8951cb81`, sinon arrêt sans patch ;
   - liste du cluster sauvée dans `~/.cache/supply-chain-poc/16/q-pose/taches-avant.yml`, avec la même garde qu'au 06/12 ;
   - aucun PipelineRun en cours dans `builds` ;
   - passage d'horodatage attendu (CronJob, lecture seule) ;
   - Jobs 1 et 2.
2. **`poser`** : patch de la seule clé `taches.yml` depuis le fichier du dépôt, puis contrôles.
3. **`juger`** : passage d'horodatage, puis Jobs 3 et 4.
4. **`retour`**, automatique **sur la seule non-régression** : un écart entre les Jobs 1 et 3 (succès de ec, violations, règles `porte.*`), un Job 3 sans verdict, ou une erreur entre le patch et la comparaison. Le retour rejoue le même patch depuis `taches-avant.yml`. Puis arrêt et décision avec toi.
5. **Job 4 non conforme** (un code de la liste reste) : **pas de retour**, car les trois ajouts n'enlèvent rien aux autres images. Arrêt, liste laissée posée, décision avec toi.
6. **`grafana`**, quelques minutes après le patch : relevé en lecture seule par le compte auditeur, comptes de lignes seulement.

Les Jobs restent dans l'espace `porte`, comme les précédents. Leurs noms sont neufs, avec un suffixe horaire.

### Prédictions de la pose

Champs de `juger()` (`politique.sh`, lignes 1333 à 1368) : succès de ec, violations, avertissements, horodatage, VSA, scan.

| Id | Mesure | Prédiction | Confiance |
|---|---|---|---|
| T-1 | liste du dépôt : modifications hors commit ; empreinte | 0 ; celle de l'étape 2 | haute |
| T-2 | empreinte de `taches.yml` dans le cluster | `8951cb81a52b01aa` | haute (pose du 06/12, aucun commit de la liste depuis `c1342317`) |
| T-3 | Job 1 (`17cc214b`) : succès, violations, avertissements | `true`, aucune, `trusted_task.tagged` | haute |
| T-4 | Job 1 : règles `porte.*` parmi les succès | les cinq du 06/12 | haute |
| T-5 | Job 1 : horodatage | `ok`, 8 enveloppes couvertes | moyenne |
| T-6 | Job 1 : VSA ; scan | `ok` ; `ok` ou refus | moyenne ; basse (fraîcheur de 24 h, date du dernier scan non relue) |
| T-7 | Job 2 (`ca044da7`) : succès de ec | `false` | haute |
| T-8 | Job 2 : violations | `porte.fermeture_plateforme` et `trusted_task.trusted` | moyenne : par lecture, `c97c73d4` rend la provenance de `2ba7f426` non prouvée (`untrusted_task_refs`, ligne 170) et `bde403c3` est hors liste ; d'autres codes de la bibliothèque ne sont pas exclus |
| T-9 | Job 2 : horodatage | `ok`, 2 enveloppes couvertes | moyenne (relevé de D2 : 0 → 2) |
| T-10 | Job 2 : VSA | `refus`, 0 VSA dans `builds/vsa/sample-app-deb12` | haute (`vsa.sh`, lignes 17 à 23 et 45 à 47) |
| T-11 | Job 2 : scan | `refus`, avec `scan.scan_present`, 0 énoncé dans `builds/scan/sample-app-deb12` | haute pour le refus, moyenne pour la liste exacte des codes |
| P-1 | patch ; empreinte du cluster après | code 0 ; celle de l'étape 2 | haute |
| P-2 | références dans le cluster | 24 ; `c97c73d4`, `fda4f065`, `bde403c3` : 1 chacune | haute |
| P-3 | autres clés de la ConfigMap | inchangées | haute |
| J-1 | Job 3 : succès, violations, avertissements, règles `porte.*` | égaux au Job 1 | haute |
| J-2 | Job 3 : horodatage, VSA, scan | égaux au Job 1 | moyenne (Jobs à quelques minutes d'écart) |
| J-3 | Job 4 : violations | ni `porte.fermeture_plateforme` ni `trusted_task.trusted` | moyenne (première mesure réelle sur l'énoncé de P) |
| J-4 | Job 4 : succès de ec | `true` si J-3 tient et qu'aucun autre code n'apparaît | moyenne |
| J-5 | Job 4 : règles `porte.*` parmi les succès | les cinq | moyenne |
| J-6 | Job 4 : VSA ; scan | `refus` ; `refus` (`scan.scan_present`), comme au Job 2 | haute |
| G-1 | Loki : lignes citant les Jobs de Q (3 h) | au moins une, sous `job=evenements-k8s` | moyenne |
| G-2 | Loki : lignes du patch de `porte/porte` (3 h), relevées quelques minutes après | au moins une, sous le journal d'audit | moyenne (délai d'ingestion mesuré le 06/12) |

**Le Job 4 restera en échec** quel que soit J-3 : sans VSA ni scan, `ca044da7` n'est pas admis par la porte. La consignation écrira au mieux « ec sans violation », jamais « admis par la porte ».
- Le scan viendra de S (cible du scan, 07a).
- La VSA demande le rejeu indépendant (10), qui ne connaît que trixie : c'est une décision à part, hors de Q.

**Relevé lu, non prédit en D2** : au témoin du 06/12, l'horodatage de `17cc214b` couvrait déjà **8 enveloppes** ([`pose-temoin.log`](../auto-amorcage/pose-temoin.log), ligne 11). Les 8 `.att` relevés hors prédiction en D2 existaient donc avant D2. Leur cause reste non lue.

### Branches d'échec

- **T-2 différent** : arrêt avant le patch, rien n'est posé ; décision avec toi.
- **T-3 ou T-4 différent, Job 1 sans verdict** : arrêt avant le patch.
- **T-7 ou T-8 différent** (le deb bookworm admis sous la liste en service, ou d'autres codes) : arrêt avant le patch. Le témoin négatif ne serait plus discriminant.
- **T-5, T-6 et T-9 à T-11 en écart** : consignés, sans arrêt.
- **Après le patch** : retour automatique sur toute non-régression manquée (J-1, Job 3 sans verdict, P-2, P-3, erreur). Écart sur J-2 seul : consigné, sans retour. Écart sur J-3 à J-5 : arrêt sans retour, décision.

### Ce que l'accord de pose couvrirait

Commandes du script, toutes dans le cluster ou vers Grafana :

- **Lectures** : `kubectl get cm -n porte porte`, `kubectl get pipelineruns -n builds`, `kubectl get jobs -n horodatage` (passages du CronJob) ; `kubectl get pod` et `kubectl logs` des quatre Jobs.
- **Écritures** :
  - `kubectl patch cm -n porte porte`, clé `taches.yml` seule, et le patch de retour, seulement sur écart ;
  - quatre `kubectl create` de Job dans `porte`, chacun précédé d'un `kubectl delete job --ignore-not-found` sur un nom neuf ;
  - les Jobs restent dans l'espace `porte`.
- **Effets des Jobs** :
  - tirage par les nœuds de l'image de la porte et de l'image d'outils, épinglées ;
  - lectures anonymes du vrai Zot par ec, cosign et les conteneurs : attestations, signatures, bundles d'horodatage, dépôts `builds/vsa/…` et `builds/scan/…`.
- **Grafana** : requêtes de lecture `/api/ds/query` par le compte auditeur.
- **Sur l'hôte** : `taches-avant.yml` reste dans `~/.cache/supply-chain-poc/16/q-pose/`, pour un retour à la demande.

Il ne couvrirait ni signature, ni écriture dans Zot, ni S, ni la poussée.

## Limites

- **`fda4f065` sera listée sans effet mesuré** : la provenance de l'image de build de `construire-deb` est hors du jugement (`porte.rego`, lignes 87 et 88, dette de la 06). Aucun artefact jugé ne la discrimine.
- **La porte ne distingue pas la suite** (dessin, « Les noms des tâches sont gardés ») : une tâche bookworm listée est admise au même titre qu'une tâche trixie.
- **Rejeu de zéro** : trois références mortes après un rejeu (lu, non mesuré), et le deb bookworm perdu.
- **Hors KPI** : le deb bookworm reste hors des produits de la 20 (rangement B2).

## À relire avant poussée

- Ce fichier, `d12-q-banc.sh` et `d12-q-banc.log` : ils portent `sc-stockage.poc.test`.
- Le commit de `taches.yml` (étape 2) : à relire par toi, comme `c1342317`.

## Questions

**Envoi 1**, après le banc (deux questions indépendantes) :

1. Appliquer la variante de la liste dans le dépôt : « Appliquer (Reco.) » ou « Plus tard ».
2. Additif à l'ADR 0002 : « Constat (Reco.) » ou « Reporter ».

**Envoi 2**, après l'étape 2 : la pose, avec la boîte décrite plus haut. Options : « Poser (Reco.) » ou « Plus tard ».

## Temps

Q se compte depuis 2026-12-08T10:34:03Z. Les pauses entre une question et sa réponse sont exclues.
