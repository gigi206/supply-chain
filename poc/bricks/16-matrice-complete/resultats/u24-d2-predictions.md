# Brique 16, Ubuntu 24.04 : jalon D, envoi 2 (signatures, bundles `16-u24`, PipelineRun), prédictions

Préparé à sec le 28/12/2026, à partir de 17:19:20Z, après le [banc](u24-d-predictions.md) (0 écart) et l'extinction des VM (17:17:24Z), sur « Continue tant que tu peux » du propriétaire. Aucun appel à Zot, au cluster ni aux VM ; aucune signature. Le conseiller a relu l'approche **avant** l'écriture. Modèle : [envoi 2 de Debian 12](d12-d2-predictions.md), tenu à 0 écart le 08/12.

## Ce que fait l'envoi 2

Le banc a joué `construire-deb` dans un pod nu. L'envoi 2 signe ce qui a été joué, le publie, puis lance le **premier PipelineRun du deb noble**. C'est aussi le deuxième build, donc la première preuve de reproductibilité.

| Objet | Source, non signée | Fichier signé neuf | Dépôt, étiquette |
|---|---|---|---|
| tâche `construire-deb` | [`construire-deb.yaml`](../ubuntu2404/racine-debian13/taches/construire-deb.yaml) (`5028a253…`, jouée au banc) | `construire-deb.signee.yaml`, même dossier | `tekton/tasks/construire-deb:16-u24` |
| pipeline `sample-app-deb` | [`sample-app-deb.yaml`](../ubuntu2404/pipelines/sample-app-deb.yaml) (`fd9a31be…`, écrite à sec) | `sample-app-deb.signee.yaml`, même dossier | `tekton/pipelines/sample-app-deb:16-u24` |
| PipelineRun `d-16-u24-deb-1` | rendu par `pr_json` de `construction-go-4.sh` | aucun | publie dans le **dépôt neuf** `builds/sample-app-ubuntu2404` |

- **Pipeline** : celle de la 07d, en service, avec trois valeurs changées : la fermeture (`b150110f…`), le packaging (`ab1cede7…`) et le dépôt de l'image. L'épingle de `construire` reste celle de la 07d jusqu'à la signature de la tâche ; un oubli serait donc reconnaissable.
- **Étiquette** : `16-u24`, comme P et comme le [dessin](u24-dessin.md) (ligne 25). La consigne d'une étiquette neuve ([sortie 2](u24-sortie2-question.md), ligne 46) vise les bundles rebâtis de T et de B, où `16-u24` était prise. Son absence de ces deux dépôts n'est pas encore lue : UE-38 la lit avant toute signature.
- **Nom du dépôt** : dessin, ligne 29.

## Lectures faites avant l'écriture

- **Vérification des signatures par Tekton** : à Debian 12, elle était déduite, jamais mesurée. Le PipelineRun de B et ses cinq TaskRuns, archivés le 28/12, portent la condition `TrustedResourcesVerified=True`. Elle est donc **mesurable** (UE-41).
- **Lecteurs d'un dépôt neuf**, relus le 28/12 : `PRODUITS` compte toujours trois produits (la 20), donc le deb noble reste hors des KPI ; l'horodatage énumère les dépôts sous `PREFIXES`, donc il prendra celui-ci sans réglage, comme pour Debian 12.
- **Place de `sc-build`** : 5 986 Mio libres à 17:15:39Z, image du constructeur en cache. Le volume demande environ 200 Mio : il resterait 19 %, seuil 15 %. Calcul, non mesuré.
- **Porte** : les bundles neufs n'entrent dans `taches.yml` qu'à Q. D'ici là, elle refuserait ce deb.

## Étapes de `u24-d2.sh`

| Ordre | Étape | Lieu |
|---|---|---|
| 1 | `sec` : **déjà jouée** | hôte seul |
| 2 | `vm-demarrer`, `alloy`, `reprise` | `virsh`, ssh, cluster |
| 3 | `admission` : tous les arrêts qui ne dépendent pas d'une signature | lectures de Zot et du cluster, deux dry-run |
| 4 | `signer-tache`, puis `bundle-tache` | hôte, puis deux poussées dans Zot |
| 5 | `signer-pipeline`, puis `bundle-pipeline` | hôte, puis deux poussées dans Zot |
| 6 | `build` | cluster, Zot, Grafana |
| 7 | `vm-arreter`, dans un envoi distinct, après lecture du journal de `build` | `virsh` |

- Les étapes 2 à 7 sont écrites après l'accord, commitées, relues, puis lancées. Chaque journal est commité avant l'étape suivante.
- Celles des VM viennent de `u24-p.sh`, avec un marqueur et un dossier de reprise propres : ceux de P sont consommés. Le verrou reste commun à P et à D.
- L'autre session du propriétaire est prévenue avant l'allumage et après l'extinction.
- Tout écart arrête avant l'écriture qui suit. Après le `create`, tout est mesuré, rien n'est rattrapé.

## Prédictions

### `sec`

- **UE-1** Sources suivies par git, `5028a253…` ; verrou égal à celui du banc.
- **UE-2** Fichiers signés de la 07d intacts ; ils redonnent `fc29f221…` et `8ca3739a…` dans un Zot jetable.
- **UE-3** Tâche : l'image et le script seuls diffèrent. Pipeline : trois valeurs, jugées par nom. Aucune des huit valeurs de Debian 13 et 12, sauf l'épingle provisoire.
- **UE-4** Chemin de signature répété sans la clé ; copies altérées refusées.
- **UE-5** PipelineRun : deux chemins changés (nom et bundle). Kata pour `construire` seule ; volume de 1 Gi.

**Joué** ([journal](u24-d2-sec.log), fini à 17:22:49Z) : **UE-1 à UE-5 tenues, 0 écart**.

### VM et reprise

- **UE-37** Trois VM prêtes en moins de 10 min (P : 146 s) ; Alloy relancé ; OpenBao descellé, TSA et Chains recréées ; un passage d'horodatage réussi. Confiance haute.

### `admission`, avant toute signature

- **UE-6 à UE-8** Ni Task `construire-deb` ni Pipeline `sample-app-deb` dans `builds`, avant et après ; deux dry-run admis.
- **UE-35** Références épinglées servies : image, fermeture, packaging, sources, `preparer-deb`, `publier-image`.
- **UE-36** `d-16-u24-deb-1` et `builds/sample-app-ubuntu2404` absents.
- **UE-38** `16-u24` absente des deux dépôts de bundles.
- **UE-19, UE-20** Témoin sur le deb en service `17cc214b…` : 8 couches `.att`, 8 referrers, 4 enveloppes qui citent la pipeline (dernière mesure : 08/12). Relevé sans arrêt ; seuls arrêtent un compte d'enveloppes différent du compte de couches, ou aucun témoin conforme.
- **UE-40** `construction-deb-sans-sortie` en service, égale au dépôt.

### Signatures et bundles

- **UE-9** Une signature de la tâche, acceptée par la clé publique ; copie altérée refusée ; digest du bundle prédit dans un Zot jetable.
- **UE-10 à UE-12** Deux poussées au digest prédit, arrêt fermé si la première diffère ; étiquettes existantes inchangées.
- **UE-13, UE-14** Rendu de la pipeline à un seul chemin de la copie, l'épingle de `construire`. Il ne contient aucune valeur propre à Debian 13 (`fc29f221`, `e47f8719`, `d4b7f14c`) ou à Debian 12 (`bde403c3`, `2ba7f426`, `5ab82372`). `preparer-deb` (`588617b8`), `publier-image` (`d21931f3`) et les sources (`50dc73f7`) sont communs aux trois cibles. Une signature, mêmes contrôles.
- **UE-15 à UE-17** Comme UE-10 à UE-12, pour la pipeline.

### `build`

- **UE-39** **Gardes, arrêt fermé avant le `create`** : place de `sc-build` au-dessus de 15 % ; nœud, Cilium et CoreDNS prêts depuis 300 s ; Chains et TSA prêtes et nées après le descellement ; mémoire de l'hôte.
- **UE-18, UE-21** Étiquettes relues, aucun bouche-trou, dépôt neuf et PipelineRun toujours absents, dry-run admis.
- **UE-22** Réussi en moins de 15 min. Attendu : environ 7 min (sbuild 328 s au banc ; Debian 12 : 296 s de sbuild, 375 s en tout).
- **UE-41** `TrustedResourcesVerified=True` sur le PipelineRun et ses trois TaskRuns. Confiance haute.
- **UE-23, UE-24** Trois TaskRuns réussis sur `sc-build`, Kata pour `construire` seule, `imageID` égal à `c04cb4ae…`.
- **UE-25** Journal de `construire` égal au banc : quatre témoins réseau en échec, 152 paquets, paquet source, `sbuild : rc 0`, 0 ligne apt en http(s), deb `89aa7ad0…` de 2 048 852 octets, **150** `Installed-Build-Depends` égaux au verrou et au banc.
- **UE-26** **Critère : `IMAGE_DIGEST` = `9a39e898b5dfe5b0cb1f28d2be348b57b613ad77358f420ddb7c7b3a4d0a2b0d`.** Confiance moyenne-haute : un seul build jusqu'ici, mais même image et même script ; le banc avait les limites que la tâche fixe (2 CPU, 6 Gi) ; `Build-Path` (`/build/reproducible-path/sample-app-1.0.0`) et `DEB_BUILD_OPTIONS="parallel=3"`, lus dans son `.buildinfo`, seront comparés à ceux du run. Debian 13 et 12 ont tenu ce critère. PipelineRun et TaskRuns signés par Chains.
- **UE-27** Un seul nom neuf au catalogue ; image servie sans étiquette de version. Un nom écrit par une autre session serait relevé, non compté.
- **UE-28 à UE-30** Deux enveloppes, toutes vérifiées par la clé de Chains, dont une du PipelineRun. Elle cite la fermeture, le packaging, l'image, les sources, le commit et les quatre bundles ; aucune valeur propre à Debian 13 ou 12, images (`627a3614`, `5b257f00`) et pipelines (`8ca3739a`, `4720676e`) comprises ; `kata` dans la spec signée. La clé des tâches est refusée.
- **UE-31** `17cc214b…` inchangé, mesuré sans blocage.
- **UE-32** Horodatage : de 0 à 2 referrers en moins de 5 min.
- **UE-33** Grafana : des lignes pour les trois pods ; audit de Zot en hausse ; disque de `sc-stockage` en hausse de moins de 0,001 (Debian 12 : 0,0005).
- **UE-34** PipelineRun et volume **gardés**. `taches.yml` et `rejeu-bloc.sh` inchangés.
- **UE-42** Place de `sc-build` relue après le build : baisse de moins de 300 Mio.

### Extinction

- **UE-43** Aucun Job ni PipelineRun en cours, puis trois VM éteintes proprement (P : 97 s).

## Résultats (28/12/2026)

Accord du propriétaire : « 1 » (« Tout lancer »), 2026-12-28T20:03:58Z. **UE-6 à UE-43 tenues, 0 écart**, sans relance. De l'accord à la fin de `build` : 25 min 43 s.

| Étape | Fin | Résultat |
|---|---|---|
| [`vm-demarrer`](u24-d2-vm-demarrer.log), [`alloy`](u24-d2-alloy.log), [`reprise`](u24-d2-reprise.log) | 20:15:15Z | tout répond en 127 s ; OpenBao descellé, TSA et Chains recréées, horodatage réussi |
| [`admission`](u24-d2-admission.log) | 20:15:24Z | étiquettes et dépôt neufs absents, politique réseau égale au dépôt, dry-run admis |
| [`signer-tache`](u24-d2-signer-tache.log), [`bundle-tache`](u24-d2-bundle-tache.log) | 20:15:52Z | `construire-deb:16-u24` : `cb712b35…`, égal au digest prédit |
| [`signer-pipeline`](u24-d2-signer-pipeline.log), [`bundle-pipeline`](u24-d2-bundle-pipeline.log) | 20:16:13Z | `sample-app-deb:16-u24` : `e6d7be52…`, égal au digest prédit |
| [`build`](u24-d2-build.log) | 20:29:41Z | `d-16-u24-deb-1` réussi en 476 s (sbuild : 384 s ; banc : 328 s) |
| [`vm-arreter`](u24-d2-vm-arreter.log) | 20:31:26Z | rien en cours, trois VM éteintes en 95 s |

- **Critère tenu** : `IMAGE_DIGEST` = `9a39e898b5dfe5b0cb1f28d2be348b57b613ad77358f420ddb7c7b3a4d0a2b0d`, celui du banc. Le deb `89aa7ad0…` est redonné au bit près par un second build : même image, même VM, même jour, donc une répétition et non un rejeu indépendant (RV).
- **`TrustedResourcesVerified=True`** mesuré sur le PipelineRun et ses trois TaskRuns. À Debian 12, ce point n'était que déduit.
- **Provenance** : deux enveloppes vérifiées par la clé de Chains ; elles citent les entrées et les quatre bundles prévus, aucune valeur propre à Debian 13 ou 12. Deux horodatages en moins d'une minute après la fin du run.
- **Relevé différent de l'attendu, non compté** : le deb témoin `17cc214b…` porte 10 horodatages, non 8. Les deux de plus datent du 25/12 à 21:26Z : ce jour-là, l'essai de la fermeture sans Hermeto a republié le même deb, au même digest, dans un dépôt d'essai (cause déduite des dates).
- **Place de `sc-build`** : 6 085 puis 5 930 Mio libres.
- **Relecture** : script relu par le conseiller après son premier commit (`d8d9a268`), avant tout lancement ; les sept retouches qui ont suivi (`855b3dce`) ne sont pas relues.

## Branches d'échec

| Échec | Suite |
|---|---|
| VM ou reprise en échec | aucune signature ; extinction ; question |
| `admission` en écart | aucune signature ; extinction ; question |
| Arrêt entre les deux bundles | le bundle de la tâche reste, sans référence (Zot n'a pas de `delete`) ; question |
| `preparer` seul en échec, cause réseau ou DNS lue au journal (Forgejo, Zot) | rien n'est publié ; **une seule relance**, `d-16-u24-deb-2`, comprise dans l'accord |
| `preparer` en échec sur une somme, une taille ou le verrou | rien n'est publié ; pas de relance ; question |
| `construire` en échec, ou signature refusée | rien n'est publié ; question ; une correction demanderait une étiquette neuve |
| **Digest différent de `9a39e898…`** | écart ; **le deb sera quand même publié et signé, sans retrait possible** ; comparaison des `.buildinfo` du banc et du run ; question |

Dans tous les cas, les VM allumées par le script sont éteintes, et les journaux sont lus avant.

## Valeurs qui deviennent définitives

Les étiquettes `16-u24` des deux dépôts, les deux fichiers signés, et le dépôt `builds/sample-app-ubuntu2404` avec son deb.

## Ce que l'envoi 2 ne dira pas

- Les 34 paquets installés au build ne sont pas rejugés : la tâche n'écrit pas ce journal.
- La porte refuse ce deb jusqu'à Q ; ni scan (S), ni rejeu dans une VM à part (RV).
- Un rejeu de zéro perdrait ces objets : `rejeu-bloc.sh` les ignore.

## Accord demandé (un seul envoi)

- **Clé des tâches** : **deux signatures**, la tâche et la pipeline.
- **Zot, quatre poussées** : les deux bundles, deux fois chacun, étiquette `16-u24`. Lectures anonymes.
- **Un PipelineRun** `d-16-u24-deb-1` et son volume de 1 Gi, **gardés** : trois pods, dont **un sous Kata et privilégié** ; clone de Forgejo ; tirages par digest ; **écriture du deb** dans le dépôt neuf `builds/sample-app-ubuntu2404`, signatures de Chains et horodatages. **Une seule relance**, `d-16-u24-deb-2`, si `preparer` seul échoue pour une cause réseau ou DNS lue au journal ; jamais sur un écart de somme, de taille ou de verrou.
- **VM** : `virsh` en lecture, démarrage du réseau et des VM éteintes parmi `sc-stockage`, `sc-confiance` et `sc-build`, arrêt propre de celles que le script a démarrées.
- **ssh et `sudo` sur `sc-stockage`** pour relancer Alloy.
- **OpenBao** descellé ; pods de la TSA et de Chains recréés ; témoin de la TSA, qui réapplique `tsa/horodatage.yaml` inchangé (pod `j5-temoin`, un horodatage signé) ; un passage du CronJob d'horodatage.
- **Pods créés par le cluster lui-même** : l'affinity assistant de Tekton, et le pod auxiliaire de `local-path`, **qui tourne en root** ; tirage par le nœud d'une image évincée du cache (aucun prévu).
- **Lectures** : cluster (ni MESSAGE des événements, ni contenu de Secret), politique réseau, kubelet de `sc-build`, Grafana (comptes seulement). Dry-run serveur de la tâche, de la pipeline et du PipelineRun.
- **Scans quotidiens** (09:30, 11:15 et 13:15 UTC) : aucun ne devrait partir entre 14:15 et 09:30 UTC. Un allumage hors de cette plage pourrait en lancer un, qui signe et publie une attestation.
- **Suppressions** : les pods de la TSA et de Chains, que leurs déploiements recréent ; le pod `j5-temoin` du passage précédent, remplacé par un neuf qui reste ; sur l'hôte, l'authentification temporaire de Zot et les dossiers de travail du script. Les objets du PipelineRun sont gardés.
- **Commits locaux.** Aucune poussée git, aucun changement de politique.

**Autre option** : « Signatures seules ». Tout sauf l'étape `build` ; le PipelineRun ferait l'objet d'une autre question.

Toute autre reprise est une nouvelle question.

## Temps

| Mesuré | Durée |
|---|---|
| Envoi 2 de Debian 12, de l'accord (09:06:09Z) à la fin de `build` (10:00:08Z) : script, relecture, étapes | 53 min 59 s |
| P : `vm-demarrer`, `alloy` et `reprise` (16:52:22Z à 16:55:52Z) | 3 min 30 s |
| P : `vm-arreter` | 1 min 37 s |
| Garde de jeunesse du réseau, au plus | 5 min |

Prévision, par addition : **1 h 04 min** après la réponse. La borne de 80 h tombe le **2026-12-29T04:12:55Z** : l'envoi 2 tient avant elle si la réponse arrive avant 03:08Z. Q, S et RV viendront après : la borne appelle une décision à part.

## Relecture

Approche relue par le conseiller avant l'écriture. Texte, étape `sec` et copie de la pipeline relus **après** `dea50f98`, donc après le passage de `sec` : aucun défaut de l'approche ; six retouches du texte, faites depuis et **non relues** (suppressions nommées, cause de la relance, chemin de build lu, valeurs propres nommées, prévision refaite, consignation).

**À relire avant toute poussée git** : ce fichier et la copie de la pipeline portent des noms d'hôtes du PoC (`sc-stockage.poc.test`, `sc-build`).
