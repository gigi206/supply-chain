# Brique 16, Ubuntu 24.04, jalon B : premier PipelineRun de la pipeline noble (prédictions)

Préparé à sec le 25/12/2026, à partir de 12:44:34Z (`date -u`), après le « Continue » du propriétaire. Ce mot ne vaut que la préparation. Lectures du dépôt, du cache et de l'hôte seulement : aucun `kubectl`, aucune requête à Zot, aucune action sur une VM, aucune signature. Le conseiller a relu l'approche avant l'écriture. **Fait le 25/12, 0 écart : voir « Résultat ».** Modèle : le B de bookworm ([prédictions et résultat](d12-b-predictions.md), [script](../d12-b.sh)), passé à 0 écart le 07/12.

## Ce que fait B

B lance **une fois** la pipeline signée à l'[envoi 2](u24-t2-predictions.md), `tekton/pipelines/builder-sbuild@858edfad…` (`16-u24`). Tekton n'a encore exécuté ni elle ni ses trois tâches neuves.

| Tâche de la pipeline | Bundle | Rôle |
|---|---|---|
| `prefetch-noble` | `prefetch-deb@18d7f11a…` | miroir noble et noble-security, 205 paquets, en 443 |
| `preparer` | `preparer-builder@a4ec4cde…` | archives Go et Node amont |
| `construire` | `construire-builder@3a3c57c4…` | racine et chroot noble, sous Kata |
| `publier` | `publier-image@d21931f3…` (07d, en service) | `builds/builders/sbuild-ubuntu2404`, par digest |

**Critère** : l'image publiée a le manifeste du banc, `4f4bc2bc5aad22a67f79d7b5eea7b5efe7f10fdd395c6aeb3bd03dcc80f72c39`.

## Ce qui change par rapport au B de bookworm

- **Quatre TaskRuns**, pas cinq : un seul prefetch, puisque racine et chroot sont tous deux noble.
- **Image d'étape** de `prefetch-noble` et de `construire` : l'amorce `amont/library/ubuntu@b7521181…`, et non la graine trixie.
- **Trois tâches neuves au lieu de deux** : `preparer-builder` l'est aussi. `b4635986…` ne doit donc plus être citée.
- **La plateforme sort d'un arrêt.** OpenBao revient scellé à chaque allumage, et Chains et la TSA dépendent de lui. Or `signed=failed` est définitif pour Chains 0.29.9 (relevé d'une autre session, commit `a4ea8ad0`). Si B tournait avec Chains hors d'état, l'image serait publiée **sans provenance et sans retrait possible**. D'où une étape `reprise`, avec arrêt fermé, avant tout lancement.
- **Les VM sont partagées** avec la session « Évaluation remplaçant Hermeto en Go », qui les utilise en ce moment. B attend son message de fin.

## Forme du PipelineRun

`pr_json` de `07d/pipeline-go.sh`, inchangé, comme pour R et bookworm. Rendu à sec : il ne diffère de celui de `b-16-d12-builder-1` (`0acc610f…`, égal à `d12-b-sec.log`) que par le nom et le bundle. Son sha256 est `5cfea240a21a46d6385e3173d7e142827a22eec623e993a8aba267457d6d7813`.

- Kata pour `construire` seule ; seccomp `RuntimeDefault` ; compte `build` ; nœud `zone=build`.
- **PVC de 2 Gi** : contenu attendu de 1 269 661 094 octets, calculé sur le banc (paquets, index en double, archives, `image.tar`), sous les 1,34 Go de bookworm. Les 3 Gi étaient propres au banc.

## Étapes du script `u24-b.sh`, écrit après l'accord

Un journal par étape (`resultats/u24-b-<étape>.log`), commité avant la suivante. Une étape refuse de tourner si son journal existe, ou si la précédente n'est pas terminée sans écart.

| Étape | Lieu | Contenu |
|---|---|---|
| `sec` | hôte seul | fichiers signés, épingles, témoins dans un Zot jetable, PipelineRun rendu, valeurs du banc lues |
| `vm-demarrer` | hôte | seuils, puis démarrage des VM éteintes parmi `sc-stockage`, `sc-confiance` et `sc-build` ; attente de 10 min au plus, en lecture |
| `reprise` | cluster, Zot, Grafana | OpenBao, TSA, Chains, CronJob d'horodatage ; relecture des étiquettes et des objets de noble |
| `build` | cluster, Zot, Grafana | témoin de provenance, dry-run, **le PipelineRun**, comparaison au banc, provenance, horodatage |
| `vm-arreter` | hôte | arrêt propre des seules VM démarrées par le script, même après un échec |

**Garde contre le DNS d'un cluster froid** : `build` refuse de lancer tant que `sc-build` n'est pas `Ready` depuis 300 s et que CoreDNS n'est pas prêt. L'autre session a mesuré des refus de DNS dans les dix premières secondes, et `prefetch-noble` ne réessaie pas.

## Prédictions

### `sec`

- **BU-1** Les quatre lignes `BUNDLE POUSSÉ` de l'envoi 2 sont uniques. Le fichier signé de la pipeline a le sha256 `b00e7952…` et sa signature est acceptée. Confiance haute.
- **BU-2** Épingles lues dans le fichier **signé**, par nom de tâche : `18d7f11a`, `a4ec4cde`, `3a3c57c4`, `d21931f3`. Aucune occurrence des bundles exclus (liste en BU-22). `publier-image@d21931f3` est commun à trixie, bookworm et noble : il est attendu. Confiance haute.
- **BU-3** Dans un Zot jetable, les quatre fichiers signés redonnent leurs digests. Confiance haute.
- **BU-4** PipelineRun rendu égal à `5cfea240…`, deux chemins différents de celui de bookworm. Confiance haute (déjà rendu à sec).

### `vm-demarrer` et `reprise`

- **BU-5** Les trois VM pèsent 28 672 Mo définis : 18 432 mesurés à l'envoi 2, plus 10 Gi pour `sc-build` (à relire par le script). VM éteintes, le seuil est donc de 37 172 Mo, avec 5 500 pour les autres charges et 3 000 de marge. L'hôte en avait 39 516 à l'envoi 2 : **la marge est mince, et le script peut refuser de démarrer**. Dans ce cas rien n'est lancé, et le seuil n'est pas abaissé. Pour une VM déjà allumée, seule sa croissance possible est comptée.
- **BU-6** Tout répond en moins de 10 min (178 s pour deux VM à l'envoi 2). Confiance haute.
- **BU-7** Si le script a démarré les VM, OpenBao est scellé. Après descellement, la clé `chains` a la même empreinte (`815d0fbe…`), la TSA et Chains sont prêtes 1/1, et leurs pods sont nés après le descellement. Le jeton témoin de la TSA est vérifié. Confiance haute (reprise du 18/12). Si OpenBao est trouvé descellé avec Chains et la TSA prêtes, leurs pods ne sont pas recréés.
- **BU-8** Un passage du CronJob `horodatage` créé après la reprise réussit. Confiance moyenne-haute : il était en erreur le 18/12, OpenBao scellé, et il n'a pas été relu après la reprise.
- **BU-9** Les quatre étiquettes `16-u24` sont sur leurs digests. Le ConfigMap `ca-snapshot-ubuntu` vaut `b918b8b1…` et la politique `prefetch-deb-noble-sortie` est en service, inchangée. Confiance haute. **Arrêt fermé** sinon.
- **BU-10** Les lignes d'audit de Zot du 25/12 vers 12:38Z sont encore dans Loki. Confiance moyenne : une autre session soupçonne une perte à l'arrêt du 23/12. Mesuré **sans arrêt**.

- **BU-10 bis** Témoin du label de la politique 443. Elle sélectionne les pods par `tekton.dev/pipelineTask`, lu jusqu'ici sur des TaskRuns seulement ; au banc, je l'avais posé à la main. `reprise` le lit sur le pod gardé `b-16-d12-builder-1-prefetch-chroot-pod` : `prefetch-chroot` attendu, confiance moyenne-haute. Label absent ou différent : **arrêt fermé**. Pod disparu : relevé, et le label sera lu sur le pod neuf avant de classer un échec.

`reprise` ne prouve pas que Chains signe : seul un run le montre. Elle prouve ce dont Chains dépend.

### `build`

**Avant**, avec arrêt fermé :

- **BU-11** `b-16-u24-builder-1` et `builds/builders/sbuild-ubuntu2404` n'existent pas. Le catalogue est relevé pour une comparaison **par noms** ; aucun compte n'est prédit, puisque l'autre session publie (170 dépôts à l'envoi 2).
- **BU-12** Témoin : les contrôles de provenance, joués sur `b-16-d12-builder-1` avec ses valeurs, passent. Dry-run serveur admis. Confiance haute.

**PipelineRun** :

- **BU-13** Réussi en moins de 900 s. Le banc a pris 362 s ; le temps dépend de `snapshot.ubuntu.com`. Confiance moyenne-haute.
- **BU-14** Quatre TaskRuns réussis sur `sc-build`, Kata pour `construire` seule. `prefetch-noble` et `preparer` tournent en parallèle, puis `construire`, puis `publier`. Le pod du prefetch porte `tekton.dev/task=prefetch-deb` et `tekton.dev/pipelineTask=prefetch-noble`, les deux labels de la politique. Confiance haute si BU-10 bis tient.
- **BU-15** `imageID` de `prefetch-noble` et de `construire` : `amont/library/ubuntu@b7521181…`. Confiance moyenne-haute : pour bookworm, le nœud rapportait un autre nom que celui de l'étape.
- **BU-16** Journaux égaux au banc, temps retirés :
  - prefetch : 4 index, `205 paquets, 121106378 octets` ;
  - preparer : archives Go et Node ;
  - construire : 4 témoins réseau, miroir et archives revérifiés, racine `bb953d7e…`, chroot `835c2f4a…`, avec Go `978a326a…`, avec Node `3ec94193…`, couche du chroot `5fb368fa…`, `image.tar` de 1 008 680 960 octets.

  Confiance moyenne-haute : **une seule construction complète à ce jour**, mais bookworm a redonné son banc au bit près sous Tekton.
- **BU-17** Quatre résultats `*ARTIFACT_INPUTS` égaux au banc, deux par tâche. Confiance haute.
- **BU-18** 0 ligne émise au motif `^ *W:`. Le banc comptait 2 faux positifs avec un motif plus large. Tmpfs à 215, 583, 1079, 1254 et 1710 Mo (± 10), jugé sur ces relevés. **Le pic affiché sera faux** (réserve acceptée le 25/12), relevé sans être jugé. `memory.peak` entre 1 800 613 889 et 6 442 450 944 octets (banc : 2 396 438 528).
- **BU-19** **Critère** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = `4f4bc2bc…`. Confiance moyenne-haute, pour la raison de BU-16.

**Après** :

- **BU-20** Un nom neuf au catalogue, `builds/builders/sbuild-ubuntu2404`, aucun retiré ; un autre nom neuf serait relevé, pas compté. L'image est servie en lecture anonyme. Confiance haute (même droit que `sbuild-debian12`).
- **BU-21** PipelineRun et quatre TaskRuns signés par Chains. Deux couches `.att`, vérifiées par la clé de Chains ; une seule porte l'uid du PipelineRun. La clé des tâches est refusée. Confiance moyenne-haute.
- **BU-22** La provenance du PipelineRun cite :
  - la pipeline `858edfad` et les tâches `18d7f11a`, `a4ec4cde`, `3a3c57c4`, `d21931f3` ;
  - l'amorce `b7521181` et `outils-horodatage` `c7bebae2` ;
  - les `InRelease` `cdb2f31d` et `b5e9600a` ;
  - Go `2dfbca42` et Node `dcfc491f`. **`NODE_ARCHIVE_ARTIFACT_INPUTS` n'a jamais servi dans une provenance** : confiance moyenne pour lui seul.

  Elle ne cite aucune de ces empreintes, confiance haute :
  - pipelines `433eeb03`, `4e91e6d9`, `271dbb2f` ;
  - `prefetch-deb` `c97c73d4`, `0af5fd86`, `4dac0609` ;
  - `construire-builder` `fda4f065`, `4a50d537`, `ee7e49ac` ; `preparer-builder` `b4635986` ;
  - `InRelease` `0584fba3`, `77737fa4`, `ae07932d` ;
  - graine `627a3614`, amorce Debian `7378260c`.
- **BU-23** Horodatage : de 0 à 2 referrers en 5 min au plus. Confiance moyenne-haute si BU-8 tient.
- **BU-24** Grafana, relevé avant l'arrêt des VM et au moins 180 s après la fin : des lignes pour chacun des quatre pods, audit de Zot en hausse pour le dépôt neuf. Disque de `sc-stockage` en hausse d'environ **0,024**, entre 0,018 et 0,030. C'est une **extrapolation** : 1 008 680 960 octets rapportés à 40 110 Mio, aucune couche n'étant déjà dans Zot (images du banc effacées).

**Relevé, non jugé** : `.sig`, uid des TaskRuns, noms des objets laissés. **Hors de Grafana** : le disque de `sc-build`, comme pour bookworm.

## Branches d'échec, écrites d'avance

| Échec | Effet | Suite |
|---|---|---|
| Seuil de mémoire ou de disque non atteint | rien n'est touché | nouvel essai compris, seuil inchangé |
| VM qui ne répondent pas après 10 min | rien n'est lancé | arrêt des VM démarrées, question |
| `reprise` en échec | rien n'est lancé | arrêt, question |
| `prefetch-noble` coupé par le DNS ou le site distant | rien n'est publié | **une** relance comprise, voir plus bas |
| Label `tekton.dev/pipelineTask` absent du pod | le 443 est refusé, comme une panne réseau ; rien n'est publié | **pas de relance** : décision |
| Résolution, substitution ou construction refusée | rien n'est publié | décision : un défaut des objets signés coûte une étiquette neuve, jusqu'à quatre signatures et huit poussées |
| Publication refusée | critère lu dans `DIGEST_CONSTRUIT`, pas de provenance de l'image | décision |
| **Digest différent de `4f4bc2bc…`** | l'image est **quand même publiée et signée**, sans étiquette ni retrait possible | couches comparées au banc dans les journaux, décision |
| Chains ne signe pas | image publiée sans provenance | décision ; aucune relance |

## Effets ailleurs, par lecture

- **Porte, liste revue, rejeu de zéro** : inchangés. Un rejeu de zéro perdrait `sbuild-ubuntu2404`, comme `sbuild-debian12`.
- **Aucune cible en service ne lit cette image** : les deb de trixie et de bookworm gardent la leur, par digest.
- **Horodatage** : le CronJob prend chaque dépôt sous `builds` sans réglage. Les KPI ne comptent pas les images de build (lecture faite au B de bookworm).

## Accord demandé (un seul envoi)

Les cinq étapes, dans l'ordre. L'accord couvre, et rien d'autre :

- **VM** (`virsh`) : lectures, démarrage du réseau `supply-chain-poc` et des VM éteintes parmi les trois, puis arrêt propre de celles que le script a démarrées. Pas de `ssh`, pas de `sc-replay`. **Seulement après le message de fin de l'autre session**, prévenue avant `vm-demarrer` et après `vm-arreter`, avec la demande de ne lancer aucun gros calcul pendant B.
- **OpenBao** : descellement par `openbao.sh deverrouiller`, puis `controle`.
- **Pods recréés** : ceux de la TSA et du contrôleur de Chains (`kubectl delete pod`), seulement si OpenBao était scellé ou s'ils ne sont pas prêts.
- **Témoin de la TSA** : `tsa.sh temoin` réapplique `tsa/horodatage.yaml`, inchangé depuis le 02/11, et lance le pod `j5-temoin`. La TSA signe un jeton.
- **Un PipelineRun** `b-16-u24-builder-1` dans `builds` : dry-run serveur, puis création. Quatre pods de tâches, dont **un pod Kata privilégié**, et un PVC de 2 Gi, gardés ; probablement le pod de l'affinity assistant, que Tekton crée et retire lui-même.
- **Sorties réseau** : le pod `prefetch-noble` vers `snapshot.ubuntu.com` en 443, DNS compris, par la politique en service.
- **Zot** : écriture de l'image dans le dépôt neuf `builds/builders/sbuild-ubuntu2404`, par digest, par `poc-images` ; lecture des archives Go et Node par `preparer`, tirages d'images par le nœud, lectures anonymes de l'hôte.
- **Signatures automatiques** : Chains (PipelineRun et TaskRuns) et l'horodatage de ses attestations. Aucune signature par la clé des tâches.
- **Lectures** : `get` et `logs` dans le cluster (ni Events, ni contenu de Secret), Grafana par le compte auditeur, `cosign verify-attestation`.
- **Commits locaux**, un par étape. Aucune poussée git.
- **Une relance, une seule**, sous le nom `b-16-u24-builder-2`, si `prefetch-noble` échoue sur le DNS ou le téléchargement, sans somme ni taille différente, et si le label du pod est en place. Rien n'est publié à ce stade.
- **Un refus au seuil de mémoire ou de disque** peut être retenté : rien n'a été touché.
- **Toute autre reprise est une nouvelle question.**

**Autre option** : s'arrêter après `reprise`. Les VM seraient éteintes, et B ferait l'objet d'un second envoi, avec un nouvel allumage et un nouveau descellement.

**Durée** : le B de bookworm a pris 23 min 54 s après l'accord, script et relecture compris, VM allumées. L'allumage, la reprise et l'arrêt s'y ajoutent.

## Accord reçu

« Lancer B (Reco.) » : question posée le 25/12/2026 à 12:53:51Z, répétée à 12:57:37Z après le message de fin de l'autre session ; réponse « 1 » à **14:19:37Z** (journal de la session). Le script [`u24-b.sh`](../u24-b.sh) est écrit après cette réponse. Il ajoute deux précisions aux prédictions, écrites avant tout lancement :

- la garde du DNS mesure l'âge du plus récent démarrage parmi le nœud `sc-build`, son agent Cilium et CoreDNS, parce que l'heure `Ready` du nœud peut dater d'avant l'arrêt ;
- les seuils de mémoire et de disque sont relus juste avant le PipelineRun, avec la croissance possible des VM.

## Budget

À 2026-12-25T12:49:59Z (`date -u`), la cible Ubuntu en est à **170,7 h** de calendrier depuis « Finir Ubuntu », pour une borne haute de 80 h dépassée depuis le 21/12.

## Relectures

Approche relue par le conseiller avant l'écriture ; texte relu **après** `5edac52c`. Retouches faites ensuite, **non relues** : témoin du label, empreintes exclues, compléments de l'accord. Le CronJob `horodatage` passe chaque minute (`politique/horodatage-cronjob.yaml`) ; le contrôle de BU-8 attend 420 s.

## Suite après B

L2 (verrou des dépendances de compilation), puis P, D avec BE2, Q, S et RV.

## Résultat (25/12/2026) : B fait, 0 écart

**Critère atteint** : `builds/builders/sbuild-ubuntu2404@sha256:4f4bc2bc5aad22a67f79d7b5eea7b5efe7f10fdd395c6aeb3bd03dcc80f72c39`, le manifeste du banc, est publié par Tekton, signé par Chains et horodaté. C'est la deuxième construction complète à redonner ce digest, et la première par Tekton.

| Étape | Fin (UTC) | Résultat |
|---|---|---|
| [`sec`](u24-b-sec.log) | 14:30:17Z | BU-1 à BU-4 tenues |
| [`vm-demarrer`](u24-b-vm-demarrer.log) | 14:42:00Z | BU-5 et BU-6 tenues : 28 672 Mo définis, 38 418 Mo disponibles pour un seuil de 37 172 ; tout répond en 114 s |
| [`reprise`](u24-b-reprise.log) | 14:43:15Z | BU-7 à BU-10 bis tenues : OpenBao trouvé non prêt (sa sonde est `bao status` ; l'état scellé en est déduit), descellé, même clé `chains`, TSA et Chains recréées ; label `pipelineTask` présent sur un pod de PipelineRun |
| [`build`](u24-b-build.log) | 14:58:42Z | BU-11 à BU-24 tenues, 0 écart |
| [`vm-arreter`](u24-b-vm-arreter.log) | 15:00:26Z | les trois VM éteintes en 97 s, sans forcer |

- **PipelineRun** `b-16-u24-builder-1` (uid `0b2565a1-bf4a-4b59-81b2-e672eec258d5`) : 507 s. Aucune relance. Les 362 s du banc couvrent un autre périmètre (pods créés à la main, sans publication) : les deux durées ne se comparent pas.
- **Comparaison au banc** : toutes les lignes comparées sont égales, durées retirées ; tmpfs identique au Mo près ; `memory.peak` de 2 430 304 256 octets.
- **Provenance** : les 11 dépendances attendues y sont, aucune des 15 empreintes exclues. `NODE_ARCHIVE_ARTIFACT_INPUTS`, jamais utilisé auparavant, y figure bien comme entrée.
- **Horodatage** : 0 puis 2 referrers, vus à 14:56:31Z.
- **Audit de Zot du 25/12 vers 12:38Z** : encore dans Loki après deux arrêts des VM (BU-10, confiance moyenne).
- **Disque de `sc-stockage`** : 0,572 à 0,5963, soit +0,0243.
- **Mémoire de l'hôte** : minimum relevé de 14 909 Mo pendant le run.

**Hors du plan**
- Lancement retardé de 9 min environ : des tests d'un autre projet occupaient l'hôte. Le message à la session qui les lançait sans doute n'a pas été remis.
- Le journal de `build` est commité après celui de `vm-arreter`, et non avant : mon contrôle l'a arrêté sur `tekton-chains@v1`, l'identifiant du builder, qui n'est pas une adresse.
- Pour savoir quand l'hôte serait libre, j'ai lu la liste des processus et le script de tests de cette autre session. Ces lectures et le message n'étaient pas nommés dans l'accord. Rien n'a été modifié chez elle.
- Les corrections du script faites après la relecture du conseiller n'ont pas été relues.

**Ce que ce résultat ne dit pas**
- **Aucun deb n'a encore été construit avec cette image** : c'est la suite (L2, puis P).
- Go et Node y sont ajoutés, pas essayés par un vrai build. Node n'est pas exécuté.
- La porte ne connaît toujours pas ces tâches (`taches.yml` inchangé).
- **Les Events du run dans Grafana ne sont pas vérifiés.** `08/redemarrer.sh` relance Alloy de `sc-stockage` après un démarrage à froid, sinon la collecte des Events peut rester muette. `reprise` ne l'a pas fait (ssh hors accord). À relire au prochain allumage.
- Le témoin Kata de `redemarrer.sh` n'a pas été joué ; `construire` a tourné sous Kata.
- Le passage d'horodatage signale deux attestations refusées et une illisible : mêmes nombres dans des journaux antérieurs, cause non cherchée ici.

**Laissés en place** : le PipelineRun, ses 4 TaskRuns et pods, le PVC de 2 Gi, l'image, sa signature, ses attestations et ses horodatages. **Depuis le 25/12 à 23:39:38Z**, le PipelineRun, ses TaskRuns, ses pods et son PVC sont supprimés, sur accord ([journal](u24-r13-b-retrait.log)) ; l'image et ses attestations restent dans Zot, et une copie des objets et des journaux est gardée sur l'hôte, hors git (`16/u24-b-archives`).

**Budget** : 172,8 h à 2026-12-25T15:00:36Z.
