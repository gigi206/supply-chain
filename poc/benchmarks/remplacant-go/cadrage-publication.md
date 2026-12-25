# closure : publier un deb et un rpm avec sa fermeture, puis les juger

Ouvert le 2026-12-25T20:46:20Z, VM éteintes. Suite de [cadrage-suite.md](cadrage-suite.md). Accord du propriétaire, le 25/12 : « 1 », en réponse à « Signer et jouer » : signer les deux pipelines avec la clé des tâches, publier leurs bundles, allumer les VM en accord avec la session de la brique 16, desceller OpenBao, jouer un run deb et un run rpm, les juger depuis l'hôte avec une copie de la liste.

**Hors de cet accord** : modifier la liste revue en service, un déclencheur, la branche principale ; pousser.

## Déroulé

1. `signature_suite.sh repetition`, puis `signer` : écrit `suite/*.signee.yaml`. Les deux fichiers et leurs bundles prévus sont ensuite épinglés dans `publication_cluster.sh`.
2. Allumage, puis `releve` et `admission` (lecture seule), `reprise` (OpenBao, TSA, Chains), `pousser` (tag neuf `closure` dans `tekton/pipelines/sample-app-deb` et `-rpm`).
3. `essai` : un run deb, puis un run rpm. Le run deb est tiré du TriggerTemplate **en service**, seuls le bundle et le nom changent. Le rpm n'a pas de déclencheur : même forme, 2 Gio, comme en brique 05.
4. `porte` : `ec validate image`, la commande et la politique du Job de la porte, lues dans la ConfigMap en service. L'hôte ne résout pas `sc-stockage.poc.test` : `/etc/hosts` est monté dans un espace de noms privé, sans `sudo`.
5. `loki`, `retirer` (les deux runs et leurs volumes, une fois archivés et signés), extinction.

**Ce qui reste dans Zot** : deux bundles, deux dépôts d'essai avec leurs signatures et attestations, leurs horodatages.

## Prédictions

| N° | Prédiction | Démentie par |
|---|---|---|
| **PB-1** | Les pipelines signées ne diffèrent de `suite/*.closure.yaml` que par la signature. Bundles publiés aux digests calculés d'avance ; tags existants inchangés | un autre digest, un tag déplacé |
| **PB-2** | Deux runs réussis, signatures vérifiées par Tekton. Publiés : deb `17cc214b…` et rpm `07b7bd6f…`, les digests en service, dans `builds/essai-closure-deb` et `-rpm` | un échec, un autre digest |
| **PB-3** | Pour chacun : une signature d'image, deux énoncés de provenance signés par Chains (PipelineRun, TaskRun `publier`), deux horodatages. L'énoncé du PipelineRun cite la fermeture `7959d4bb…` et pas celle de Hermeto | un manque, une autre fermeture |
| **PB-4** | `ec validate image`, liste corrigée : aucun refus, en deb et en rpm, `trusted_task` comprise. Liste en service : le deb est refusé sur `porte.fermeture_plateforme` seul ; le rpm n'est **pas** refusé, car la règle ne connaît pas `preparer-rpm` (dette de la brique 05) | un autre code |
| **PB-5** | Témoins : le deb et le rpm en service ont le même verdict avant et après, avec les deux listes (aucun refus), et le même nombre d'enveloppes | un écart |
| **PB-6** | La liste revue en service et les déclencheurs sont inchangés à la fin | un écart |

**Limites connues d'avance** : ce n'est que le contrôle `ec` de la porte. Les contrôles d'horodatage, de VSA et de scan ne sont pas joués, et une VSA n'existerait pas pour ces dépôts. Un passage par format, un seul projet. Un verdict « aucun refus » sur le rpm ne dit rien de sa fermeture.

## Signature et changements avant l'allumage (écrits le 2026-12-25T20:53:36Z)

- **Signées** le 25/12 de 20:46:49Z à 20:46:50Z, 16 contrôles, 0 écart ([signature-suite.txt](resultats/signature-suite.txt)). Bundles prévus : deb `8b9e25ea…`, rpm `2643134b…`.
- **Ordre changé** : `temoins` se joue avant `reprise`. Si le deb ou le rpm en service n'obtient pas « aucun refus » avec ce banc, rien n'est encore écrit, et PB-4 se lira par rapport à ce témoin.
- **Rien n'est retiré** : l'étape `retirer` est supprimée. La question posée au propriétaire ne l'annonçait pas. Les deux runs et leurs volumes restent dans `builds`, comme `closure-prefetch-1`.
- **Arrêt après un écart en deb** : le run rpm n'est alors pas lancé.
- **Digests partagés avec le service** : `horodatage/bundles` recevra deux bundles de plus par digest. Lu dans `porte/horodatage.sh` : la porte apparie chaque horodatage à sa signature ; celui d'une autre enveloppe de même digest « ne compte pas ». Les artefacts en service ne sont donc pas touchés.
- **Horodatage de midi** : 2 enveloppes refusées et 1 anomalie, les mêmes nombres que le 27/11, donc antérieures à closure. Cause toujours inconnue. La ligne `FIN` est relue après la reprise.
- **Épreuve à blanc** de `pousser` et `essai` ([publication_epreuve.sh](banc/publication_epreuve.sh)) : faux cluster, Zot jetable. Cinq cas (conforme, autre digest, run en échec, Chains muette, fermeture de Hermeto citée), 10 contrôles, 0 écart. `releve`, `admission`, `temoins`, `reprise`, `porte` et `loki` n'ont pas été éprouvées ainsi.

## Verdicts (écrits le 2026-12-25T21:32:50Z)

Journal : [resultats/publication-cluster.txt](resultats/publication-cluster.txt). VM demandées à 21:00:01Z, essai de 21:13:06Z à 21:30:18Z (20 contrôles, 0 écart), VM relues fermées à 21:32:24Z.

| N° | Mesuré | Verdict |
|---|---|---|
| PB-1 | Deux bundles publiés aux digests prévus, `8b9e25ea…` et `2643134b…`, tag neuf `closure` ; aucun autre tag déplacé | **tenue** |
| PB-2 | Deux runs réussis, signatures vérifiées par Tekton, construction sous Kata. Publiés : deb `17cc214b…`, rpm `07b7bd6f…`, **au bit près ceux du service** | **tenue** |
| PB-3 | Pour chacun : une signature, deux énoncés signés par Chains, deux horodatages. L'énoncé du run cite la fermeture de closure, pas celle de Hermeto | **tenue** |
| PB-4 | Liste corrigée : **aucun refus**, en deb et en rpm, `trusted_task` comprise. Liste en service : le deb est refusé sur `porte.fermeture_plateforme` seul, le rpm n'est pas refusé | **tenue** |
| PB-5 | deb et rpm en service : aucun refus avant et après, avec les deux listes ; 8 et 2 enveloppes, inchangées | **tenue au second passage** |
| PB-6 | Liste revue `f09d666e…` et déclencheurs inchangés | **tenue** |

**Corrigé après une mesure** : au premier passage des témoins, les artefacts en service étaient refusés sur `slsa_source_correlated.source_code_reference_provided`. Le banc ne donnait pas à `ec` le commit attendu ; `politique.sh` (brique 08) le passe par `--images`. Corrigé avant toute écriture dans le cluster (`e1ffd29c`), avec un témoin de plus : un faux commit est refusé.

**Ce que l'essai montre** : avec la fermeture de closure, la chaîne complète (préparer, construire, publier, signer, horodater, juger) donne les mêmes artefacts que Hermeto. Le seul obstacle vu par `ec` pour le deb est l'absence de ses deux tâches dans la liste revue.

**Réserves**
- **Seul le contrôle `ec` est joué**, depuis l'hôte et non par le Job de la porte. Horodatage vérifié présent, pas jugé par le contrôle 9. Ni VSA, ni scan.
- **Le rpm passe sans que sa fermeture soit jugée**, avec closure comme avec Hermeto : la règle ne connaît pas `preparer-rpm` (dette de la brique 05).
- **Voie image** : à sec seulement ([cadrage-suite.md](cadrage-suite.md)).
- **Durée** : la tâche de construction du deb a pris 687 s, contre 390 s le même jour à 19:49Z ; celle du rpm 155 s, contre 144 s (débuts et fins lus dans les TaskRuns gardés, `publication-reel` et `consommateurs-reel`). Cause non cherchée.
- **Digests partagés** : que les horodatages ajoutés soient sans effet sur le service est **lu dans les scripts, non mesuré** : le Job de la porte (contrôle 9) n'a pas été rejoué. La porte apparie par signature ; le rejeu du deb (`07d-deb-go126/rejeu/vsa_deb.py`) choisit par invocation. `rejeu-go-4.sh` copiera deux bundles de plus.
- **Alerte `EvenementsMuets`, critique, ouverte** : active de 21:00:37Z à 21:30:46Z au moins, donc pendant tout l'essai. L'arrivée des événements Kubernetes des deux runs dans Loki n'a pas été vérifiée, alors que l'audit l'exige. À lire au prochain allumage.
- **Une pièce perdue** : le JSON d'`ec` du deb en service avec la liste corrigée a été écrasé après l'essai par un rejeu de `hote`, qui juge le même nom avec Zot injoignable. Son verdict reste dans le journal. Les sept autres sont gardés, et relus : `trusted_task.trusted`, `porte.fermeture_plateforme` et `porte.image_signature` y sont des succès, sauf la fermeture du deb avec la liste en service, refus prévu. `hote` n'archive plus.
- Un passage par format, un seul projet.

**Laissé en place** : dans `builds`, les deux runs, leurs pods et deux volumes ; dans Zot, deux bundles, deux dépôts d'essai, quatre horodatages. `sc-build` est passé de 6366 à 5740 Mio libres, sous le seuil de 6 Gio que ces essais exigent.

**Réserves d'essais précédents, closes ici**
- **CC-4** : aucun manifeste écrit dans Zot le 25/12 de 19:49Z à 20:01Z, relu dans `audit-zot` avec un témoin.
- **Horodatage** : les 2 enveloppes refusées et l'anomalie viennent de trois dépôts volontairement faux de la brique 08 (`essai-j6-autre-cle`, `essai-j6-autre-sujet`, `essai-j6-att-illisible`).
- **Alertes** : enfin lues, dans Prometheus, avant et après l'essai : les trois mêmes, toutes datées du démarrage (`ScanEnRetard` deux fois, `EvenementsMuets` une fois). L'essai n'en a pas ajouté.

## Retrait des deux runs : accordé, non joué (écrit le 2026-12-25T21:43:01Z)

Accord du propriétaire : « 1 » (« Retirer : je les supprime au prochain allumage, définitivement »). VM éteintes à cette heure, rien n'est encore retiré.

- **Étape `retirer`** remise dans [publication_cluster.sh](banc/publication_cluster.sh). Elle ne supprime que `closure-publie-deb` et `closure-publie-rpm`, avec leurs pods et volumes, et seulement si les archives de l'hôte sont là, si l'objet a le même uid et s'il est signé par Chains. Elle vérifie ensuite que les autres runs et volumes de `builds` n'ont pas changé, et mesure la place de `sc-build`. Zot n'est pas touché.
- **Éprouvée à blanc** : autre uid et archive absente, rien n'est retiré ; cas conforme, les deux runs seulement. 13 contrôles, 0 écart.
- **Étape `evenements`**, lecture seule, à jouer avant le retrait et **non éprouvée** : événements Kubernetes des deux runs, dans l'API s'ils y sont encore, et dans Loki.
- **`EvenementsMuets`, piste non vérifiée ici** : la brique 08c a mesuré le 07/11 que l'observateur d'événements d'Alloy s'arrête si l'API ne répond pas à son démarrage, et que seul un redémarrage d'Alloy le relance. Ce redémarrage n'est pas accordé.
- **Commande** : `ACCORD='1 (Retirer)' mise exec -- bash poc/benchmarks/remplacant-go/banc/publication_cluster.sh retirer`, après `evenements`.

## Événements Kubernetes : absents de Loki (écrit le 2026-12-25T21:48:57Z)

Lu pendant un allumage de la session de la brique 16, sans rien écrire dans le cluster. Journal : [resultats/publication-evenements.txt](resultats/publication-evenements.txt).

- **Aucun événement des deux runs dans Loki**, ni d'aucun autre objet, de 21:00Z à 21:31Z ; témoin de la même fenêtre : 78 lignes d'`audit-zot`. L'exigence d'audit n'est donc **pas tenue** pour cet essai.
- **141 événements des deux runs étaient encore dans l'API**, de 21:13:09Z à 21:29:16Z. Ils sont gardés sur l'hôte (`publication-reel/evenements-api.json`), avec tous ceux de l'espace `builds` (1392, `evenements-api-builds.json`). Ceux des autres espaces n'ont **pas** été gardés : à 21:48:57Z, l'API ne répondait plus.
- **Cause, lue dans le journal d'Alloy pour les trois derniers démarrages** : `event watcher exited with error … failed to get server groups`, 4 à 10 s après le démarrage, puis plus rien. C'est la panne décrite par la brique 08c le 09/11 : Alloy démarre avant l'API.
- **Étendue** : dernière ligne d'événements dans Loki le **12/12 à 07:27:10Z**. Rien les 18, 23, 24 et 25/12, alors qu'`audit-zot` y a des lignes. Les essais de closure en cluster du 25/12 sont donc concernés, comme l'activité des autres sessions. Les autres jours sans témoin ne prouvent rien.
- **Non corrigé** : un redémarrage d'Alloy relance la collecte (mesuré le 09/11), mais n'est pas accordé. Le remède durable (`(b)` de la 08c) reste à décider, sur la branche principale.

## Retrait et Alloy : corrections et prédictions (écrites le 2026-12-25T21:52:10Z, avant tout nouvel allumage)

- **Le retrait exige OpenBao descellé.** Les deux runs et leurs six TaskRuns portent un finaliseur de Chains (`chains.tekton.dev/pipelinerun`, `…/taskrun`), lu dans les archives. Chains est à 0/1 tant qu'OpenBao est scellé : la suppression resterait en attente (déduit, non mesuré). Le retrait des TaskRuns de l'essai précédent ne disait rien là-dessus : ils avaient été créés avec Chains arrêtée. `retirer` refuse maintenant d'agir si OpenBao, Chains ou `sc-build` n'est pas prêt.
- **`evenements` corrigée** : elle aurait remplacé les 141 événements gardés par ceux du passage suivant, et serait toujours sortie en écart. Les copies sont datées, et l'absence dans Loki est relevée, plus jugée.
- **Étape `alloy`** ajoutée, sous accord : redémarrage d'Alloy sur `sc-stockage` une fois l'API prête, avant le retrait, pour que celui-ci soit audité.
- **Épreuve à blanc** : 15 contrôles, 0 écart. L'étape `alloy` n'y est pas jouée.

| N° | Prédiction |
|---|---|
| RE-1 | Après le redémarrage d'Alloy : aucun `event watcher exited with error`, et au moins un événement postérieur dans Loki en moins de 3 min |
| RE-2 | Des événements des deux runs arrivent dans Loki si l'API les a encore. Nombre non prédit : certains peuvent avoir expiré, ou être refusés par Loki comme trop anciens |
| RE-3 | Après descellement, les deux runs, leurs pods et leurs volumes disparaissent ; les autres runs et volumes de `builds` sont inchangés |
| RE-4 | `sc-build` gagne de la place ; aucune valeur prédite, ni que le seuil de 6 Gio soit atteint |

## Retrait joué (écrit le 2026-12-25T22:40:44Z)

Accord : « 1 » (« Tout faire »). Journal : [resultats/publication-retrait.txt](resultats/publication-retrait.txt). VM demandées à 22:32:32Z, relues éteintes à 22:40:27Z.

| N° | Mesuré | Verdict |
|---|---|---|
| RE-1 | Alloy redémarré à 22:36:12Z : aucun arrêt de l'observateur, événements postérieurs présents dans Loki 27 s après au plus | **tenue** |
| RE-2 | **1** événement des deux runs arrivé dans Loki, sur 147 encore dans l'API : Loki refuse les autres, `entry too far behind` | **tenue**, mais le rattrapage est presque nul |
| RE-3 | Deux PipelineRuns, six TaskRuns, six pods et deux volumes supprimés ; autres runs et volumes inchangés | **tenue** |
| RE-4 | `sc-build` : 5738 puis 6354 Mio libres, 6357 juste avant l'extinction ; seuil de 6 Gio atteint, de 210 Mio | **tenue** |

- **Audit, à corriger par rapport à la section du 25/12 sur les événements** : « l'exigence d'audit n'est pas tenue » était trop large. Seule la source `evenements-k8s` manquait. Pour l'essai, Loki a 724 lignes d'`audit-k8s` (créations des runs, TaskRuns et pods, avec leur auteur) et 1205 lignes de pods. Les suppressions du retrait y sont aussi, avec leur auteur.
- **Événements perdus pour Loki** : ceux de `builds` restent sur l'hôte (`evenements-builds-20261225T223606Z.json`).
- **Effet du redémarrage** : l'alerte `LignesPerdues` s'est déclenchée à 22:36:37Z, à cause de ces refus. `EvenementsMuets` n'était plus active à 22:38Z. Les deux `ScanEnRetard` restent.
- **Non durable** : Alloy reperdra l'observateur à chaque démarrage antérieur à l'API.

**Précision du 2026-12-25T22:40:57Z, le remède existait déjà.** Le 10/11, le propriétaire a décidé le remède `(b1)` : `redemarrer.sh` (brique 08, tâche `confiance:redemarrer`) relance Alloy une fois les nœuds prêts. Je l'avais manqué, et j'ai écrit plus haut que ce redémarrage restait à accorder et le remède à décider. Les allumages du 25/12 faits d'ici sont passés par `virsh start` et l'étape `reprise`, qui ne relance pas Alloy : ces trous-là dans la source `evenements-k8s` viennent de cet oubli. Règle pour la suite : à chaque allumage, jouer `redemarrer.sh`, ou au moins l'étape `alloy`, dès que l'API est prête. Les trous des autres jours n'ont pas été attribués.

## Suites lues à sec (écrit le 2026-12-25T22:57:16Z)

**Durée du deb.** L'écart est dans `sbuild` lui-même : 601 s contre 328 s à 19:49Z, soit 273 des 297 s d'écart de la tâche. Le reste du journal est le même, aux heures et aux identifiants près. Les `sbuild` complets des journaux de la 06 et de la 08 vont de 267 à 361 s : 601 s est hors de cette plage.
- L'hôte était plus chargé : 20 % de processeur libre de 21:10Z à 21:20Z, contre 44 % de 19:50Z à 20:00Z (`sar`, tranches de 10 min).
- **Cause non prouvée** : le rpm, construit dans la tranche la plus chargée (16 % libre), n'a presque pas ralenti (143 s contre 133 s). La fermeture n'explique rien : les entrées et le deb sont identiques.

**Job complet de la porte sur les deux dépôts d'essai : refusé d'avance, et ce n'est pas closure qui est en cause.** Il exige une VSA dans `builds/vsa/essai-closure-…` et un scan dans `builds/scan/essai-closure-…` (dépôts dérivés du nom par `vsa.sh` et `scan-verifier.sh`). Mes essais n'ont écrit ni l'une ni l'autre. Le Job n'est donc pas préparé. Une VSA d'essai ne pourrait pas se poser par ce chemin sur `builds/sample-app-deb` : le dépôt dépend du nom.

**Le rejeu indépendant du deb refuserait une fermeture rangée ailleurs que chez Hermeto.** `verifier_deb.py`:37 et `rebuild_deb.sh`:42 (07d, lus sur la branche principale par `git show`, absents de ce worktree ; leurs équivalents de la 06 aussi) cherchent `builds/fermetures/sample-app-sources` ; la politique de rejeu nomme aussi ce dépôt. La fermeture de closure est dans `builds/fermetures/essai`. **À la mise en service**, publier sous le nom en service suffit pour ce contrôle ; sinon, politique et scripts sont à changer. Lu, non mesuré. Le rejeu de l'image (brique 10) accepte tout `/fermetures/`.

**Le critère de choix de la provenance est devenu ambigu pour ces deux digests.** La politique dit : « la provenance de PipelineRun la plus récente du sujet, celle que juge la porte ». Dans `horodatage/bundles`, qui mêle les dépôts, la plus récente est désormais celle de mon essai. Dans `builds/sample-app-deb`, que lit `prov_pr` et que juge la porte, rien n'a changé. **Pour un prochain rejeu, lire la plus récente dans le dépôt de l'artefact, pas dans les bundles.** L'invocation est fixée à la main dans `rejeu-go-4.sh`:30 : rien ne bascule tout seul.
