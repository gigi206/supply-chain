# Brique 16, Debian 12 : jalon D, envoi 2 (signatures, bundles `16-d12`, PipelineRun), prédictions

Préparé le 08/12/2026, à partir de 08:53:39Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et des caches de l'hôte seulement. Aucune requête, ni Zot, ni cluster (aucun `kubectl`, même en lecture), ni VM, ni signature. **Rien n'est lancé.** Le conseiller a relu l'approche **avant l'écriture** : modèle de l'envoi 2 de T pour les signatures, modèle de B pour le PipelineRun, plus onze points repris ci-dessous (diff par chemin, lecteurs d'un dépôt produit neuf, étiquettes lues au rejeu, porte, critère décomposé, témoin, provenance par digest, PVC, boîte de l'accord, branches d'échec, forme).

Le banc ([`d12-d-predictions.md`](d12-d-predictions.md)) a joué la copie de `construire-deb` dans un pod nu sous Kata, sur les entrées du vrai script de `preparer-deb`. **Il n'a pas exercé Tekton** : ni résolution de bundle, ni VerificationPolicy, ni substitution des paramètres de la pipeline, ni `publier`, ni Chains. L'envoi 2 signe ce qui a été joué, le publie sous `16-d12`, puis lance le premier PipelineRun du deb bookworm.

## Ce que fait l'envoi 2

| Objet | Source (non signée) | Fichier signé neuf | Dépôt, étiquette |
|---|---|---|---|
| tâche `construire-deb` | [`debian12/taches/construire-deb.yaml`](../debian12/taches/construire-deb.yaml) (banc, `a18580da…`) | `debian12/taches/construire-deb.signee.yaml` | `tekton/tasks/construire-deb:16-d12` |
| pipeline `sample-app-deb` | [`debian12/pipelines/sample-app-deb.yaml`](../debian12/pipelines/sample-app-deb.yaml) (écrite à sec, ci-dessous) | `debian12/pipelines/sample-app-deb.signee.yaml` | `tekton/pipelines/sample-app-deb:16-d12` |
| PipelineRun `d-16-d12-deb-1` | rendu par `pr_json` de [`construction-go-4.sh`](../../07d-deb-go126/construction-go-4.sh) (lignes 309 à 318), bundle remplacé | aucun | publie dans le **dépôt neuf** `builds/sample-app-deb12` |

Les deux dépôts de bundles existent déjà. Les étiquettes `07d` et `07d-4` ne sont jamais déplacées. Les noms de la tâche et de la pipeline sont gardés, comme le [dessin](d12-dessin.md) le prévoit (ligne 36).

## Copie de la pipeline, écrite à sec (annoncée)

`debian12/pipelines/sample-app-deb.yaml` (82 lignes, sha256 `daa3cfb2…`) vient de la pipeline en service, [`sample-app-deb-4.signee.yaml`](../../07d-deb-go126/deb/sample-app-deb-4.signee.yaml) (bundle `8ca3739a…`). Elle a été produite par remplacement exact de lignes, une occurrence exigée par ligne, après retrait des deux lignes d'annotation. Une première version par `yq` réindentait toutes les listes ; elle a été écrasée avant tout commit. Les valeurs sont lues dans les journaux de P, jamais recopiées.

Diff jugé **par chemin JSON et par nom** (jamais par `grep` : `builds/sample-app-deb` est un préfixe de `…-deb12` et de `fermetures/sample-app-deb12`) :

| Chemin | Source | Copie |
|---|---|---|
| `metadata.annotations` | signature | absente |
| `tasks[preparer].params[fermeture-deb]` | `builds/fermetures/sample-app-deb@e47f8719…` | `builds/fermetures/sample-app-deb12@2ba7f426…` (`d12-p-fermeture.log`) |
| `tasks[preparer].params[packaging]` | `packaging-deb@d4b7f14c…` | `packaging-deb@5ab82372…` (`d12-p-publier.log`, P-11) |
| `tasks[publier].params[image]` | `builds/sample-app-deb` | `builds/sample-app-deb12` |

Rien d'autre ne change : `fermeture-sources` (`50dc73f7…`), `preparer-deb` (`588617b8…`), `publier-image` (`d21931f3…`), workspaces, résultats et `runAfter` sont ceux du service. **L'épingle de `construire` reste provisoire** (`fc29f221…`, la tâche en service) : le dry-run porte sur un objet réel, et une substitution oubliée laisserait une épingle reconnaissable, ce que D2-13 refuse. Le rendu final ne changera que ce chemin.

## Lectures faites avant l'écriture

- **Valeurs** : celles du banc, lues par `valeurs()` de `d12-d.sh` (image de B `5b257f00…`, fermeture, packaging, sources, commit `6391fd43…`, dépôt Forgejo). Le critère vient de [`d12-d-banc.log`](d12-d-banc.log) : deb `a572a077…`, 2 049 112 octets (ligne 81) ; couche `c2c56c6a…`, configuration `e4a9d517…` (ligne 272) ; manifeste `D_ATTENDU` = `ca044da7…` (ligne 303).
- **Fichiers signés de la 07d**, ancres et témoins : `construire-deb.signee.yaml` (sha256 `73ca03a5…`) et `sample-app-deb-4.signee.yaml` (`c5680efe…`). Leurs sha256 et leurs bundles (`fc29f221…`, `8ca3739a…`) sont lus dans les journaux du rejeu du 01/12 ([`tache_deb.log`](../../07d-deb-go126/resultats/rejeu-bloc-go-amont-3/tache_deb.log) et [`pipeline_deb.log`](../../07d-deb-go126/resultats/rejeu-bloc-go-amont-3/pipeline_deb.log)), jamais dans les constantes de la 07d.
- **Étiquettes « avant »** : les journaux du rejeu lus montrent `construire-deb:07d` (`tache_deb.log`) et `sample-app-deb:07d-4` (`pipeline_deb.log`) ; `taches.log` et `declencheurs.log` du même dossier ne citent aucune autre poussée vers ces deux dépôts (recherche vide). P-10 a déjà trouvé des étiquettes absentes après le rejeu. Les étiquettes sont donc **relevées sans arrêt** ; seule une `16-d12` déjà présente sur un autre digest arrête.
- **VerificationPolicy** (lue dans le dépôt par B) : motif `tekton/(tasks|pipelines)/[a-z0-9-]+`, une seule autorité (la clé des tâches), mode `enforce`. Les deux bundles neufs relèvent de ce motif.
- **Deb en service** : `builds/sample-app-deb@17cc214b…`, construit deux fois au rejeu (`deb.log`, lignes 6-7 et 50-51 : 5 min 31 s et 5 min 29 s). Le journal de provenance de la 07d comptait 4 enveloppes pour deux runs, soit **2 par PipelineRun** (le PipelineRun et le TaskRun `publier`).
- **Témoin de provenance, sans `kubectl`** : l'uid de `s6-07d-deb4-1` n'est écrit dans aucun journal du rejeu. Plutôt que de lire un PipelineRun de la 07d dans le cluster, le témoin choisit les enveloppes de `17cc214b` **par leur structure** : celles qui portent des entrées `pipelineTask…` dans `resolvedDependencies` (critère de V4 à la 07d), parmi lesquelles `8ca3739a` doit figurer. Rien de lu ne dit si la provenance du TaskRun `publier` cite la pipeline : un choix par le seul digest pourrait la prendre à tort. Le conseiller proposait le `get` de l'uid ; ce choix évite de toucher aux objets de la 07d. `releve-zot.sh` (ligne 119, commentaire) comptait 4 enveloppes sur `17cc214b`.
- **PVC** : `pr_json` du deb demande **1 Gi** (le banc avait 2 Gi). Le PVC ne porte que les entrées et `image.tar` : la tâche travaille dans `/w`, un `emptyDir` en mémoire (lignes 113 à 115). Entrées : fermeture de 162 214 893 octets (P), sources et `debian/` ; sortie : 2 068 480 octets. La 07d a tenu dans 1 Gi avec la fermeture trixie et les mêmes sources. **Lu, non mesuré.** `pr_json` est gardé tel quel : le rendu ne diffère de la 07d que par deux chemins.
- **Reproductibilité banc contre Tekton** : le `.buildinfo` du banc (rapatrié sous `16/d/banc`) a le même `Build-Path` que celui de trixie (`/build/reproducible-path/sample-app-1.0.0`). Son `Environment` se réduit à `DEB_BUILD_OPTIONS="parallel=3"`, `LC_ALL`, `LC_COLLATE` et `SOURCE_DATE_EPOCH`. Les ressources du pas viennent de la tâche, pas du pod. **Précédent** : à la 07d, le pod d'essai et les deux PipelineRuns ont donné le même manifeste `17cc214b`.
- **Ce que le journal de Tekton montre** : la tâche écrit le paquet source, `sbuild : rc`, le deb et son sha256, le `.buildinfo` entier, puis la couche, la configuration et le manifeste. Le fichier `.build` (lignes `Setting up`) n'y est pas : **le critère des 43 installés n'est pas rejugé sous Tekton**, seul celui des `Installed-Build-Depends` l'est.
- **NetworkPolicy `construction-deb-sans-sortie`** : elle choisit les pods par `tekton.dev/task: construire-deb`. Le nom de la tâche est gardé : le pod de Tekton la portera.
- **Images tirées par le nœud** : `outils-prefetch@68e0ae70…` et `outils-horodatage@c7bebae2…` (`preparer-deb`, et `outils-horodatage` pour `publier-image`, ligne 31) ont déjà tourné au banc ; `sbuild-debian12@5b257f00…` est au cache de `sc-build` depuis le banc. **Aucun tirage neuf n'est prévu.** Si le nœud a évincé une image, il la retire de Zot.
- **Dépôt produit neuf `builds/sample-app-deb12`** (rangement B2 du dessin, « Nouveaux dépôts ») :
  - `zot.json` (lignes 81 à 118) : `poc-images` a `create` par digest sur `builds/**` ; `publier-image` pousse par digest, sans étiquette ;
  - `20-kpi/releve-zot.sh`, `classe()` (lignes 29 à 35) : le dépôt sera rangé en « **autre** ». Aucun contrôle `attendu` du script (lignes 120 à 135) ne porte sur cette classe. Ses contrôles d'énoncés valent pour tout dépôt : une provenance de Chains nomme son sujet, elle n'y fait pas d'écart (lu, non mesuré) ;
  - `recalcul.py` (lignes 41 et 56), `exportateur-zot.sh` (ligne 29) et `kpi.service` (ligne 17) fixent `PRODUITS` à trois produits : **le deb bookworm reste hors des KPI**, comme B2 le prévoyait. Le catalogue n'y sert qu'à tester `builds/scan|vsa|vex/<produit>` (lignes 196 et 227) ;
  - `07a/plateforme.sh` ne fait que compter le catalogue (lignes 1468 et 1494) ; le CronJob de scan vise un seul digest ;
  - `08-trust-plane/tsa/horodater.sh` énumère chaque dépôt sous `$PREFIXES` (ligne 117) : le dépôt neuf sera **horodaté sans réglage**, par le TSA du PoC.
- **Porte** : la porte reste hors de cette brique. Les deux bundles neufs n'entreront dans `taches.yml` qu'à Q. **Conséquence** : le deb sera publié et signé par Chains, mais la porte le refuserait jusqu'à Q. Le contrôle `listee` de `construction-go-4.sh` (ligne 333) n'est pas repris.

## Étapes du script (écrit après l'accord)

Script prévu : `d12-d2.sh`, journaux `resultats/d12-d2-<étape>.log`. Il refuse de tourner si le journal existe, écrit une ligne de fin à chaque étape (seulement sans écart), et exige le journal de chaque étape précédente suivi par git, égal à `HEAD` et terminé (garde de T2). Arrêt fermé avant toute signature, poussée ou création si un contrôle échoue ; **toute mesure en écart arrête avant l'écriture qui suit**. Les écarts mesurés après une écriture sont comptés, pas rattrapés. `TZ=Europe/Paris` pour toute poussée, comme C2, C3 et T2.

| Ordre | Étape | Lieu | Accord |
|---|---|---|---|
| 1 | `sec` | hôte seul : D2-1 à D2-5, Zot jetable sur 127.0.0.1, rien vers le cluster | aucun (préparation) |
| 2 | `admission` | Zot en lecture anonyme : références épinglées, dépôt neuf absent, témoin sur `17cc214b` ; cluster : lectures et deux dry-run serveur, rien créé. Tout arrêt fermé qui ne dépend pas des bundles neufs se joue ici, **avant la première signature** | **accord** |
| 3 | `signer-tache` | hôte : `tkn task sign`, Zot jetable | **accord** |
| — | commit du fichier signé et du journal | session | — |
| 4 | `bundle-tache` | vrai Zot : deux poussées | **accord** |
| — | commit du journal | session | — |
| 5 | `signer-pipeline` | lecture anonyme du vrai Zot, rendu, `tkn pipeline sign`, Zot jetable | **accord** |
| — | commit du fichier signé et du journal | session | — |
| 6 | `bundle-pipeline` | vrai Zot : deux poussées | **accord** |
| — | commit du journal | session | — |
| 7 | `build` | cluster, Zot, Grafana : lectures avant, témoin, dry-run, un PipelineRun, lectures après | **accord** |

L'ordre est imposé par les digests : la pipeline épingle le bundle de la tâche, inconnu avant sa signature (une signature ECDSA est aléatoire).

## Prédictions

### `sec` (hôte seul)

| N° | Prédiction |
|---|---|
| D2-1 | Sources : la copie de la tâche a le sha256 de [`d12-d-sec.log`](d12-d-sec.log) (`a18580da…`) ; les deux copies sont suivies par git et égales à `HEAD` |
| D2-2 | Ancres : les deux fichiers signés de la 07d ont les sha256 des journaux du rejeu ; `tkn task verify` et `tkn pipeline verify` les acceptent ; poussés dans le Zot jetable, ils redonnent `fc29f221…` et `8ca3739a…` |
| D2-3 | Diffs fermés, par chemin et par nom : copie de la tâche contre la tâche signée de la 07d, l'annotation et deux chemins (`steps[construire].image`, script ligne 68), comme au banc ; copie de la pipeline, l'annotation et les trois chemins de la table |
| D2-4 | Répétition du chemin de signature, sans la clé, sur les fichiers de la 07d : une copie altérée de la tâche (`set -euo pipefail` → `set -eo pipefail`) et une copie de la pipeline qui ré-épingle une autre tâche sont refusées |
| D2-5 | Le PipelineRun rendu ne diffère de celui de `s6-07d-deb4-1` (`pr_json` de la 07d) que par `metadata.name` et la valeur du paramètre `bundle`. Le `taskRunSpecs` Kata de `construire` est présent ; PVC de 1 Gi, compte `build`, nœud `zone=build`. À `sec`, le bundle de la pipeline est un bouche-trou ; `build` refuse tout bouche-trou restant, comme `pipego_rempli` de la 07d |

### `admission` (cluster, accord)

Le webhook de Tekton valide chaque objet seul ; il ne résout pas les bundles (constat de T2).

| N° | Prédiction | Confiance |
|---|---|---|
| D2-6 | Avant : ni Task `construire-deb` ni Pipeline `sample-app-deb` dans `builds` (`get --ignore-not-found`, vide). **Autre issue** : un objet présent rend le dry-run injugeable ; arrêt, rien n'est signé | moyenne-haute |
| D2-7 | Deux `kubectl create --dry-run=server -n builds` : `task.tekton.dev/construire-deb` et `pipeline.tekton.dev/sample-app-deb`. Un refus arrête tout | haute (mêmes objets que la 07d à deux et trois valeurs près ; dry-run de T2) |
| D2-8 | Après : toujours rien | haute |
| D2-35 | **Références épinglées présentes** (lecture anonyme, arrêt fermé avant toute signature, contrôle de `rejeu-bloc.sh`) : pour la tâche, `builds/builders/sbuild-debian12@5b257f00…` ; pour la pipeline, `2ba7f426…`, `50dc73f7…`, `5ab82372…`, `588617b8…` et `d21931f3…` | haute (lus au banc) |
| D2-36 | `d-16-d12-deb-1` absent du cluster et `builds/sample-app-deb12` absent de Zot (`NAME_UNKNOWN`), arrêt fermé ; puis le témoin D2-19 et D2-20, joué ici et non plus à `build` | voir D2-20 |

### `signer-tache` et `bundle-tache` (accord)

| N° | Prédiction |
|---|---|
| D2-9 | Une signature neuve par `tkn task sign`, jamais refaite (une signature au cache est reprise). Acceptée par la clé publique ; copie altérée refusée. Contenu signé = copie par la norme de C2 (contrôle bloquant) ; comparaison stricte relevée sans être comptée. Zot jetable : deux poussées au même digest, qui prédit le vrai. Fichier écrit sous `debian12/taches/` seulement sans écart |
| D2-10 | Avant (lecture anonyme) : `16-d12` absente de `tekton/tasks/construire-deb` (arrêt fermé si elle existe sur un autre digest). Étiquettes relevées sans arrêt : `07d` sur `fc29f221…` prédite. Fichier signé et journal de `signer-tache` suivis et égaux à `HEAD` |
| D2-11 | Deux poussées par `poc-ecriture` : la première égale au digest prédit (**arrêt fermé sinon**), la seconde au même digest. Authentification effacée à la sortie |
| D2-12 | Après : `16-d12` sur le digest prédit ; les autres étiquettes inchangées |

### `signer-pipeline` et `bundle-pipeline` (accord)

| N° | Prédiction |
|---|---|
| D2-13 | Lecture anonyme : `construire-deb:16-d12` servie au digest de la ligne `BUNDLE POUSSÉ` du journal commité. Rendu = copie dont seul `tasks[construire].taskRef.params[bundle]` change (par nom). Le rendu ne contient plus `fc29f221`, `e47f8719`, `d4b7f14c`, ni la valeur `builds/sample-app-deb` seule ; il contient `2ba7f426`, `5ab82372`, `50dc73f7`, `588617b8`, `d21931f3` et le bundle neuf |
| D2-14 | Une signature neuve par `tkn pipeline sign`, acceptée ; la copie qui ré-épingle `fc29f221…` est refusée. Contenu signé = rendu par la norme des pipelines (bloquante), stricte relevée. Zot jetable : deux poussées au même digest. Fichier écrit sous `debian12/pipelines/` seulement sans écart |
| D2-15 | Avant : `sample-app-deb:16-d12` absente (arrêt fermé si autre digest) ; étiquettes relevées sans arrêt, `07d-4` sur `8ca3739a…` prédite |
| D2-16 | Deux poussées par `poc-ecriture` : la première égale au digest prédit (arrêt fermé sinon), la seconde au même digest |
| D2-17 | Après : `16-d12` sur le digest prédit, les autres étiquettes inchangées |

### `build` (cluster, Zot, Grafana)

**Avant**

- **D2-18** Arrêt fermé si l'un de ces points manque : aucun bouche-trou ; les deux étiquettes `16-d12` renvoient les digests des lignes `BUNDLE POUSSÉ` ; `d-16-d12-deb-1` et `builds/sample-app-deb12` sont toujours absents (relus juste avant le `create`, déjà lus en D2-36). Le catalogue est relevé (liste triée gardée pour D2-27), son compte mesuré **sans arrêt** : d'autres sessions écrivent dans ce Zot.
- **D2-19** (joué à `admission`) Sous `builds/sample-app-deb`, `17cc214b` : couches `.att` et referrers d'horodatage relevés **sans arrêt** ; seule l'égalité « enveloppes vérifiées par la clé de Chains = couches `.att` » arrête (repris de B-6). Prédit : 4 et 4, confiance basse-moyenne (état depuis le rejeu non relu). D2-31 se juge contre les valeurs lues ici.
- **D2-20** (joué à `admission`) **Témoin**, avec arrêt fermé **avant la première signature** : les enveloppes de `17cc214b` vérifiées par la clé de Chains qui portent des entrées `pipelineTask…`, parmi lesquelles `8ca3739a` doit figurer. Prédit : **2** (une par run du rejeu), compte mesuré ; il en faut au moins une. Chacune passe les contrôles de D2-28 et D2-29 avec les valeurs de la 07d : sujet `builds/sample-app-deb@17cc214b`, source `6391fd43`, dépendances `e47f8719`, `50dc73f7`, `d4b7f14c`, `627a3614`, `8ca3739a`, `fc29f221`, `588617b8`, `d21931f3`, et `kata` dans la spec signée de `construire-deb`. Confiance moyenne-haute (relevé de la 07d, V1 à V5).
- **D2-21** Dry-run serveur du PipelineRun : admis (il ne résout pas les bundles).

**PipelineRun**

- **D2-22** `d-16-d12-deb-1` réussit (`True|Succeeded`) en moins de 15 min ; la borne est de 3600 s. Le rejeu a mis 5 min 31 s et 5 min 29 s ; le banc, 13 s de préparation et 278 s de sbuild.
- **D2-23** **Première résolution réelle** des deux bundles neufs par la VerificationPolicy : admise. Confiance moyenne-haute (signatures acceptées par la clé publique ; même clé et même motif que T2 et B).
- **D2-24** Trois TaskRuns réussis (`preparer`, `construire`, `publier`), pods sur `sc-build`, choisis par `tekton.dev/pipelineTask`. `runtimeClassName` vaut `kata` pour `construire` seule. L'`imageID` de `construire` est écrit au journal : prédit `builds/builders/sbuild-debian12@5b257f00…`.
- **D2-25** Journal de `construire`, comparé au banc :
  - quatre témoins réseau en échec ; `fermeture revérifiée contre le verrou : 167 paquets` ;
  - paquet source : les trois sha256 de la ligne 79 du banc ;
  - `sbuild : rc 0`, 0 ligne apt en http(s) ;
  - `Installed-Build-Depends` du `.buildinfo` : 165 lignes, égales au verrou hors F (0 différence) ;
  - deb `a572a077…`, 2 049 112 octets.
- **D2-26** **Critère** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = **`ca044da7…`**, avec couche `c2c56c6a…` et configuration `e4a9d517…` lues dans le journal. Confiance **moyenne-haute** : un seul build au banc, mais même image, même tâche et même `Build-Path`, et la 07d a eu le même manifeste au pod d'essai et sous Tekton. Le pod de `publier` écrit `publiée : …/builds/sample-app-deb12@sha256:ca044da7… (relue en lecture anonyme)`. Chains signe le PipelineRun et ses TaskRuns.

**Après**

- **D2-27** Différence des deux listes triées du catalogue : **un seul nom neuf**, `builds/sample-app-deb12`, et aucun nom retiré. Un autre nom neuf, écrit par une autre session, serait relevé sans être compté. `ca044da7` y est servi en lecture anonyme, **sans étiquette**.
- **D2-28** L'étiquette `.att` de `ca044da7` porte **2** couches, toutes vérifiées par la clé de Chains (rythme de la 07d : 2 par run). Une seule a l'`invocationId` du PipelineRun (uid écrit au journal). Ses champs `predicateType`, `buildType` et `builder.id` sont égaux à ceux du témoin ; sujet `builds/sample-app-deb12@ca044da7…`. Le `.sig` est relevé, **non jugé**.
- **D2-29** Dépendances de cette provenance, cherchées par digest, aussi dans les contenus décodés :
  - elle cite `2ba7f426` (fermeture bookworm), `50dc73f7`, `5ab82372`, l'image de B `5b257f00` (par digest, nom relevé), les **deux bundles neufs**, `588617b8` et `d21931f3`, et la source `sha1:6391fd43…` ;
  - elle ne cite ni `e47f8719`, ni `d4b7f14c`, ni `fc29f221`, ni `8ca3739a`, ni `627a3614` ;
  - la spec signée du TaskRun de `construire-deb` porte `runtimeClassName: kata`.
- **D2-30** La clé des tâches est refusée sur ces attestations (témoin négatif).
- **D2-31** `17cc214b` est inchangé : couches `.att` et referrers égaux à D2-19. L'envoi 2 n'écrit pas dans `builds/sample-app-deb`. Un scan ou un horodatage périodique peut écrire pendant la fenêtre : ce point est **mesuré, non bloquant**.
- **D2-32** Horodatage : dans les 5 min qui suivent la signature, les referrers de `ca044da7` dans `horodatage/bundles` (lecture anonyme) passent de 0 à **2**, le nombre d'enveloppes de D2-28. Confiance moyenne-haute (B, C6 et R ont fait de même).
- **D2-33** Grafana (compte auditeur), relevé quelques minutes après la fin, délai d'ingestion oblige :
  - Loki : des lignes pour chacun des trois pods (compte seulement) ;
  - audit de Zot citant `builds/sample-app-deb12`, puis les deux dépôts de bundles : **hausse** depuis 0 sur la fenêtre ;
  - Prometheus : `disque_utilise_ratio` de `sc-stockage` en hausse de **moins de 0,001**. C'est une **extrapolation** : environ 2 Mo de deb, deux bundles et quatre enveloppes, sur 40 110 Mio.
- **D2-34** Objets laissés : le PipelineRun, ses trois TaskRuns et son PVC de 1 Gi sont **gardés**, comme pour B, C6 et R. Leurs uid sont écrits au journal. Rien n'est retiré dans le cluster ni dans Zot. `taches.yml`, la ConfigMap de la porte et `rejeu-bloc.sh` sont inchangés.

### Branches d'échec, écrites d'avance

Chacune est une **décision** avec toi. Aucune ne touche à la politique de Zot, à la VerificationPolicy ni à la liste de la porte.

- **Arrêt entre `bundle-tache` et `bundle-pipeline`** : un bundle de tâche sous `16-d12` que rien ne référence. Zot n'a pas de `delete` : il reste. La reprise relance l'étape suivante ; une signature au cache est reprise, jamais refaite.
- **Task ou Pipeline du même nom déjà dans `builds`** : le dry-run devient injugeable, arrêt avant toute signature.
- **Défaut des objets signés vu au build** (résolution, substitution, workspace) : `16-d12` ne se déplace jamais. Il faudrait une **étiquette neuve** (par exemple `16-d12-2`), deux signatures et quatre poussées de plus. Les bundles fautifs resteraient servis, sans référence. Rien n'est publié si le défaut arrête `construire`.
- **Résolution refusée** : la raison se lit dans les conditions du PipelineRun et des TaskRuns ; les Events ne sont pas lus. Rien n'est publié.
- **Échec de `preparer`** (clone de Forgejo, `oras pull`, confrontation du verrou) ou de **`construire`** (Kata, sbuild) : rien n'est publié.
- **PVC trop petit** (1 Gi) : échec fermé de `preparer` ou de `construire`, rien n'est publié. Le passage suivant demanderait 2 Gi, au prix d'un chemin de plus dans le diff du rendu (la taille n'est pas signée).
- **Publication refusée** (403 de `poc-images` à la création du dépôt) : le critère se lit dans `DIGEST_CONSTRUIT`, sans provenance signée de l'image.
- **Digest différent de `ca044da7`** : écart. `publier` ne compare rien : **le deb différent sera publié et signé** sous `builds/sample-app-deb12`, sans étiquette et sans retrait possible (aucun compte n'a `delete`). Le diagnostic se fait sans téléchargement, sur le journal de `construire` :
  - deb différent de `a572a077` : le build lui-même diffère (comparer les `.buildinfo`) ;
  - deb égal, couche ou configuration différente : l'empaquetage OCI de la tâche est en cause.

## Effets ailleurs, par lecture

- **Porte** : hors de cette brique ; le deb neuf serait refusé jusqu'à Q.
- **La 20** : aucun KPI ne change (produits fixés). Le prochain `releve-zot.sh` comptera un dépôt « autre » de plus.
- **07a** : le CronJob de scan vise `sample-app-deb` par digest ; rien ne change. Le scan du deb bookworm relève de S.
- **Horodatage** : il prend le dépôt neuf sans réglage (D2-32).
- **Rejeu de zéro** : `rejeu-bloc.sh` ignore `16-d12` et `sample-app-deb12`. Un rejeu de zéro **perdrait** ces objets. C'est une limite, à traiter avec l'entrée de Debian 12 au rejeu, qui reste une décision à part.
- **Déclencheurs** : le TriggerTemplate `sample-app-deb` garde son bundle ; le PipelineRun est lancé à la main (dessin, ligne 118).

## Valeurs qui deviennent définitives

Les étiquettes `16-d12` des deux dépôts, les deux fichiers signés, le dépôt `builds/sample-app-deb12` et le deb qui y sera publié.

## Temps

Prévision : **environ 2 h** pour l'envoi 2 (script d'environ 600 lignes, relecture, passage d'environ 20 min, consignation). Mesuré pour l'envoi 1 : préparation de 11 min 30 s (21:57:46Z à 22:09:16Z), puis 20 min 25 s de la réponse (08:30:06Z) au commit `803d368a` (08:50:31Z), dont un passage de 5 min 53 s. La prévision de D entier passe donc de 2 h 30 à **environ 2 h 32 min** (mesuré plus prévision). Le temps de la 16 reste loin de l'estimation de 4 pw.

## Accord demandé (un seul envoi)

Lancer `admission`, `signer-tache`, `bundle-tache`, `signer-pipeline`, `bundle-pipeline` et `build`, dans cet ordre, avec arrêt fermé. Cela couvre, et rien d'autre :

- **hôte** : `sec`, le Zot jetable (127.0.0.1, processus local, effacé) ;
- **deux signatures** par la clé des tâches : `tkn task sign` et `tkn pipeline sign` ;
- **quatre poussées** par `poc-ecriture`, étiquette `16-d12` seulement, deux par dépôt : `tekton/tasks/construire-deb` et `tekton/pipelines/sample-app-deb` ;
- **cluster**, espace `builds` :
  - `get` de la Task `construire-deb`, de la Pipeline `sample-app-deb` et du PipelineRun `d-16-d12-deb-1`, avec `--ignore-not-found` ;
  - trois `kubectl create --dry-run=server` : la Task, la Pipeline (copie à épingle provisoire) et le PipelineRun ;
  - `create` du PipelineRun `d-16-d12-deb-1`, et ce que Tekton crée pour lui : le PVC de 1 Gi, **gardé** sur `sc-build` ; trois pods de tâches, dont **un pod Kata privilégié** (`construire`) ; probablement le pod de l'affinity assistant, que Tekton crée et retire lui-même ;
  - les `get` des TaskRuns, des pods (étiquette `tekton.dev/pipelineRun`, `imageID` compris) et du PVC, et les `logs` des pods de tâches ;
  - ni `get events`, ni **aucun `delete`** ;
- **par les pods** : le clone de Forgejo et trois `oras pull` par digest (`preparer`) ; les tirages d'images par le nœud si elles ont été évincées (aucun prévu) ;
- **Zot** : l'**écriture** par `publier-image` (compte `poc-images`) du deb dans le **dépôt neuf `builds/sample-app-deb12`**, par digest ; les lectures anonymes (présence des références épinglées, catalogue, étiquettes des deux dépôts de bundles, attestations et referrers de `17cc214b` et du deb neuf, `horodatage/bundles`) ;
- les **signatures de Chains** et leurs écritures `.att` et `.sig` ;
- l'**horodatage automatique** qui suit : le CronJob `horodatage` en service, par le TSA du PoC, écrira dans `horodatage/bundles` ;
- `cosign verify-attestation`, avec la clé de Chains et avec la clé publique des tâches ;
- **Grafana**, compte auditeur : Loki (comptes seulement) et Prometheus ;
- quatre commits locaux intermédiaires et ceux des journaux, sans poussée git.

Ni Internet, ni ssh, ni VM, ni téléchargement de couche, ni `taches.yml`, ni ConfigMap de la porte. **Le deb sera publié et signé sans retrait possible, même si son digest diffère.**

Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis `sec` sera joué d'abord, avec arrêt fermé avant tout appel au cluster.

**Autre option** : « Signatures seules ». `sec`, `admission`, les deux signatures et les quatre poussées ; `build` ferait l'objet d'un second envoi. Rien ne serait créé dans le cluster ni publié sous `builds/`.

**À relire avant poussée** : ce fichier et la copie `debian12/pipelines/sample-app-deb.yaml` portent `sc-stockage.poc.test` ; ce fichier nomme le nœud `sc-build`.

**Relecture** : le conseiller a relu ces prédictions après `f608f7fb`. Ses retouches sont faites ici : arrêts fermés indépendants des bundles neufs remontés à `admission` (D2-36, témoin D2-19 et D2-20), présence des références épinglées (D2-35), témoin choisi par la structure des enveloppes, deux affirmations vérifiées (étiquettes du rejeu, contrôles de `releve-zot.sh`), durées exactes, prévision de D révisée, refus des bouche-trous, D2-31 non bloquant. **Elles ne sont pas relues.** Le dossier vide `~/.cache/supply-chain-poc/16/d2`, laissé par la lecture du `.buildinfo`, a été retiré.

## Accord

« Tout lancer (Reco.) » : question posée à 09:05:53Z, réponse à 09:06:09Z (journal de la session). Le script `d12-d2.sh` est écrit après l'accord.

**Relecture du script** : le conseiller a expiré quatre fois sur la relecture de `e3e4373b`. **Écart** : la relecture a été faite par un agent délégué, en lecture seule, et non par le conseiller. Elle ne trouve aucun défaut bloquant ; ses six corrections sont faites dans le commit suivant :
- catalogue illisible après le `create`, désormais compté comme écart au lieu d'arrêter les mesures ;
- erreurs de `jq` dans `controle_prov`, laissées au jugement des contrôles qui suivent ;
- lecture du PipelineRun absent, qui distingue un `get` en échec ;
- signature des TaskRuns par Chains, désormais comptée ;
- points échappés dans le masque d'adresse du registre ;
- texte de D2-19 aligné sur le script.

Ces corrections ne sont pas relues.

## Passages (08/12/2026)

Script `d12-d2.sh` (`e3e4373b`, corrigé `b8fd4985` après la relecture déléguée). Sept journaux, chacun commité avant l'étape suivante, **0 écart** à chaque étape :

| Étape | Heures (UTC) | Journal | Commit |
|---|---|---|---|
| `sec` | fin 09:50:01Z | [`d12-d2-sec.log`](d12-d2-sec.log) | `6a5828dd` |
| `admission` | 09:50:06Z à 09:50:08Z | [`d12-d2-admission.log`](d12-d2-admission.log) | `fdeabb2e` |
| `signer-tache` | signée à 09:50:17Z | [`d12-d2-signer-tache.log`](d12-d2-signer-tache.log) | `c9ca8509` |
| `bundle-tache` | fin 09:50:28Z | [`d12-d2-bundle-tache.log`](d12-d2-bundle-tache.log) | `afda5b5d` |
| `signer-pipeline` | signée à 09:50:34Z | [`d12-d2-signer-pipeline.log`](d12-d2-signer-pipeline.log) | `3f4df9cb` |
| `bundle-pipeline` | fin 09:50:45Z | [`d12-d2-bundle-pipeline.log`](d12-d2-bundle-pipeline.log) | `4e2fc910` |
| `build` | 09:50:51Z à 10:00:08Z | [`d12-d2-build.log`](d12-d2-build.log) | commit de cette consignation |

## Résultats

| N° | Résultat |
|---|---|
| D2-1 à D2-5 | Conformes : copies jugées par chemin et par nom ; ancres de la 07d redonnées (`fc29f221`, `8ca3739a`) ; répétition sans clé ; PipelineRun rendu à deux chemins du rendu de la 07d |
| D2-6 à D2-8 | Conformes : ni Task ni Pipeline dans `builds` avant et après ; deux dry-run admis |
| D2-35, D2-36 | Conformes : six références épinglées présentes ; PipelineRun et dépôt neuf absents. Catalogue : 164 dépôts (relevé) |
| D2-19 | **Relevé différent de la prédiction, sans arrêt** : 8 couches `.att` et 8 referrers sur `17cc214b` (4 et 4 prédits). Enveloppes vérifiées = couches |
| D2-20 | Témoin tenu : **4** enveloppes à entrées `pipelineTask`, toutes citant `8ca3739a` (2 prédites), toutes conformes aux contrôles de la 07d. Le deb en service a donc été construit par quatre PipelineRuns de cette pipeline, et non deux ; la cause n'est pas lue |
| D2-9 à D2-12 | Conformes : tâche signée une fois (`85f2e20e`), bundle `tekton/tasks/construire-deb:16-d12` = **`bde403c3…`**, égal au prédit ; `07d` inchangée |
| D2-13 à D2-17 | Conformes : rendu à un chemin de la copie ; pipeline signée une fois (`01649ac5`) ; le contrôle neuf `noms(signé, copie)` tient (tkn garde la forme) ; bundle `tekton/pipelines/sample-app-deb:16-d12` = **`4720676e…`**, égal au prédit ; `07d-4` inchangée |
| D2-18, D2-21 | Conformes : étiquettes `16-d12` relues, aucun bouche-trou, dry-run du PipelineRun admis |
| D2-22 | `d-16-d12-deb-1` (uid `aab5cf5e…`) réussi en **375 s** (09:50:51Z à 09:57:07Z) |
| D2-23, D2-24 | Première résolution réelle des deux bundles neufs : les TaskRuns ont réussi. **Que la VerificationPolicy les ait vérifiés est une déduction**, comme B-10 : le script ne lit ni la condition de vérification des TaskRuns, ni la politique en service, lue seulement dans le dépôt. Trois TaskRuns réussis sur `sc-build` ; `kata` pour `construire` seule ; `imageID` = `sbuild-debian12@5b257f00` ; étiquette `tekton.dev/task=construire-deb` portée |
| D2-25 | Conformes au banc : quatre témoins réseau, fermeture (167 paquets), paquet source (trois sha256), sbuild rc 0 en 296 s sans ligne apt en http(s), deb `a572a077…` ; 165 `Installed-Build-Depends` = verrou hors fakeroot, **égaux à ceux du banc** |
| D2-26 | **Critère tenu** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = **`ca044da7…`** ; ligne couche, configuration et manifeste égale au banc ; publiée et relue ; Chains a signé le PipelineRun et ses trois TaskRuns |
| D2-27 | Un seul nom neuf au catalogue, `builds/sample-app-deb12`, aucun retiré ; `ca044da7` servi en lecture anonyme, sans étiquette de version |
| D2-28 à D2-30 | Conformes : 2 couches `.att`, 2 enveloppes vérifiées par la clé de Chains, une seule du PipelineRun ; champs égaux au témoin ; dépendances attendues citées par digest (l'image de B sous `builds/builders/sbuild-debian12`), aucune ancienne valeur ; `kata` dans la spec signée ; clé des tâches refusée. `.sig` : 1 couche (relevé) |
| D2-31 | `17cc214b` inchangé (8 et 8) |
| D2-32 | Horodatage : 0 → **2** referrers à 09:58:14Z |
| D2-33 | Loki : 203, 11 et 3 lignes pour les trois pods ; audit de Zot en hausse (`builds/sample-app-deb12` 0 → 26 ; chaque dépôt de bundles 0 → 7) ; disque 0,4956 → 0,4961 (hausse de 0,0005, sous 0,001) |
| D2-34 | PipelineRun, trois TaskRuns et PVC `pvc-01420863ec` (1 Gi, `local-path`, propriétaire = PipelineRun) gardés ; `taches.yml` et `rejeu-bloc.sh` inchangés |

## Lecture

**Le deb bookworm est construit et publié sous Tekton, au bit près du banc.** Deux builds indépendants, un pod nu et un PipelineRun, donnent le même manifeste `ca044da7`. Le critère du verrou (« verrou = `Installed-Build-Depends` ∪ F ») tient donc sur **deux** builds. Le chemin signé est entier : tâche et pipeline signées par la clé des tâches, résolues par le résolveur (vérification déduite, condition non relevée), provenance signée par Chains et horodatée.

**Ce que l'envoi 2 ne dit pas** :
- le critère des 43 installés n'est pas rejugé sous Tekton (le fichier `.build` n'est pas dans le journal de la tâche) ;
- la porte reste hors de cette brique : le deb serait refusé jusqu'à Q ;
- le deb bookworm reste hors des KPI de la 20 ; `releve-zot.sh` le rangera en « autre » ;
- un rejeu de zéro perdrait `16-d12` et `builds/sample-app-deb12`.

**Écarts** :
- la relecture du script a été faite par un agent délégué, le conseiller ayant expiré quatre fois ; les six corrections n'ont pas été relues ;
- D2-19 et D2-20 : comptes différents de la prédiction (8 et 4 au lieu de 4 et 2), relevés sans arrêt, cause non lue.
- **écart d'accord**, le même qu'à l'envoi 1 : la boîte de la question ne nommait ni les tirages d'images par le nœud, ni le pod de l'affinity assistant. Les deux ne figuraient que dans les prédictions. La survenue d'un tirage n'est pas mesurée ;
- les sorties du banc (`16/d/banc`) ont été effacées après `da2eb8b1`, sans annonce (additif au fichier du banc).

**Relevés hors de l'envoi** :
- le disque de `sc-stockage` est passé de 0,4972 (fin du banc) à 0,4956 (avant `bundle-tache`), soit une baisse ; la cause n'est pas lue ;
- l'heure de début de `sec` dans `chrono.tsv` (09:49:59Z) a été écrite avant d'être lue dans l'en-tête du journal. Elle y est égale.

**À relire avant poussée** :
- `debian12/taches/construire-deb.signee.yaml` porte l'adresse du registre en clair, comme la copie : **à montrer avant « Pousse »** ;
- `d12-d2-admission.log` porte quatre `invocationId` de runs de la 07d, et `d12-d2-build.log` les uid du PipelineRun, des TaskRuns et du PVC ;
- ce fichier et les deux copies portent `sc-stockage.poc.test` et `sc-build`.

**Relecture** : le conseiller a relu cette consignation après `da2eb8b1`. Ces retouches ne sont pas relues.

## Temps

Mesuré pour l'envoi 2 : de 08:53:39Z (« continue ») à 10:00:08Z (fin de `build`), soit 1 h 06 min 29 s avant la consignation, contre environ 2 h prévues. Le PipelineRun a pris 375 s, et les six étapes qui le précèdent moins d'une minute.

## Suite

Q : pose unique de `taches.yml` (bundles de T et de D), puis la porte sur le deb. C'est un accord de politique, à préparer à sec. Ensuite viendra S.

