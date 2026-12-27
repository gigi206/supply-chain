# Brique 16, Ubuntu 24.04, racine Debian 13 : jalon B, premier PipelineRun de `16-u24-r13` (prédictions)

Préparé à sec le 25/12/2026, à partir de 22:33:36Z (`date -u`), après le « Continue » du propriétaire, qui ne vaut que la préparation. Lectures du dépôt et du cache seulement : aucun `kubectl`, aucune requête à Zot, aucune action sur une VM. Le conseiller a relu l'approche avant l'écriture. **Rien n'est lancé.**

Modèles : [`d12-b.sh`](../d12-b.sh) pour la forme (cinq tâches, deux prefetchs), [`u24-b.sh`](../u24-b.sh) pour les VM, la reprise d'OpenBao et la garde du DNS.

## Ce que fait B

B lance **une fois** la pipeline signée à l'[envoi du 25/12](u24-r13-t2-predictions.md), `tekton/pipelines/builder-sbuild@25756fe7…`. Tekton n'a encore exécuté ni elle, ni la tâche `construire-builder@6802c974…`.

| Tâche | Bundle | Image d'étape | Après |
|---|---|---|---|
| `prefetch` (trixie) | `prefetch-deb@0af5fd86…` | graine `627a3614…` | — |
| `prefetch-noble` | `prefetch-deb@18d7f11a…` | amorce Ubuntu `b7521181…` | `prefetch` |
| `preparer` | `preparer-builder@a4ec4cde…` | `outils-horodatage@c7bebae2…` | — |
| `construire` (Kata) | `construire-builder@6802c974…` | graine `627a3614…` | les trois |
| `publier` | `publier-image@d21931f3…` | `outils-horodatage@c7bebae2…` | `construire` |

**Critère** : l'image publiée a le manifeste du [banc](u24-r13-t-passage1.log), `c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`.

## Forme du PipelineRun

`pr_json` de `07d/pipeline-go.sh`, inchangé. Rendu à sec : `b-16-u24-r13-builder-1` a le sha256 `e2018896967a69621d264576417fb16e6db34de10d7b75b4ed99522460a0a13a`. Il ne diffère de `b-16-u24-builder-1` (`5cfea240…`, égal à son journal) que par le nom et le bundle.

**Volume de 2 Gi, et non 3** : mes notes précédentes disaient 3 Gi, la taille propre au banc. Contenu attendu : 1 481 821 382 octets au plus (paquets 237 583 618, index comptés deux fois 70 403 000, archives 101 798 924, `image.tar` 1 072 035 840), pour 2 147 483 648. Aucune retouche n'est donc utile.

## Deux préalables nouveaux

**Place sur `sc-build`.** L'autre session a retiré ses deux exécutions et y a relevé **6 357 Mio libres** sur 30 032 à 22:38:42Z (son message, non relu ici). Au-dessous de 4 505 Mio, soit 15 %, le nœud purge des images. Avec un besoin compté de 1 500 Mio, il faut environ 6 005 Mio.

| | Reste après le besoin compté | Marge sur le seuil |
|---|---|---|
| Sans rien retirer | 4 857 Mio, 16,2 % | 352 Mio |
| Avec le retrait proposé | environ 6 068 Mio, 20,2 % (calcul) | environ 1 560 Mio |

- **Retrait proposé** : supprimer **mon** PipelineRun `b-16-u24-builder-1`, qui emporte ses quatre TaskRuns, leurs pods et son volume (contenu attendu : 1 269 661 094 octets, soit 1 211 Mio).
- **Pourquoi, alors que la place suffirait** : la marge est mince sur un chiffre non relu, un refus coûterait un allumage, et B laisse lui-même un volume gardé, avant P.
- L'image qu'il a construite, `4f4bc2bc…`, n'a pas d'usage depuis que `dumb-init` est jugé « Risqué ». **Elle reste dans Zot**, avec signature, attestations et horodatages. Le journal de B et ceux des pods dans Loki restent aussi.
- **Irréversible** pour les objets du cluster et le volume. Aucun autre script du dépôt ne nomme ce PipelineRun (`git grep`).
- Si ce choix est retenu, le retrait est fait **quelle que soit la place mesurée**. Sinon, l'étape n'est pas jouée et la garde de place décide seule.

**Événements Kubernetes.** Leur collecte est muette dans Loki depuis le 12/12 à 07:27:10Z, selon l'autre session : Alloy s'arrête de les suivre si l'API ne répond pas à son démarrage. Cela peut donc se reproduire à chaque allumage. L'autre session a rétabli la collecte à 22:36:12Z, puis éteint les VM. Sans relance, les événements de B manqueraient dans Grafana. L'étape `alloy` joue la fonction `alloy_evenements` de [`redemarrer.sh`](../../08-trust-plane/redemarrer.sh), extraite telle quelle : le remède (b1) accepté par le propriétaire le 10/11. Elle passe par ssh et `sudo` sur `sc-stockage`. L'autre session a vu l'alerte `LignesPerdues` après sa relance, Loki refusant les événements trop anciens : attendu ici, relevé sans être jugé.

## Étapes de `u24-r13-b.sh`, écrit après l'accord

Un journal par étape (`resultats/u24-r13-b-<étape>.log`), commité avant la suivante. Une étape refuse de tourner si son journal existe, ou si la précédente n'a pas fini sans écart.

| Étape | Contenu |
|---|---|
| `sec` | hôte seul : épingles, fichiers signés, Zot jetable, rendu, valeurs du banc, témoins altérés |
| `vm-demarrer` | seuils de l'hôte, démarrage des VM éteintes parmi les trois |
| `alloy` | relance d'Alloy sur `sc-stockage`, événements de nouveau transmis |
| `reprise` | OpenBao descellé, TSA et Chains recréées, témoin de la TSA, un passage d'horodatage, étiquettes et politiques relues |
| `retrait` (si choisi) | archives de `b-16-u24-builder-1` sur l'hôte, puis suppression ; place mesurée avant et après |
| `build` | gardes (place, DNS, mémoire), dry-run, **le PipelineRun**, comparaison au banc, provenance, horodatage, Grafana |
| `vm-arreter` | arrêt propre des seules VM démarrées par le script, même après un échec |

`alloy` passe juste après l'allumage, comme dans `redemarrer.sh` : les événements du descellement, du retrait et de B sont ainsi collectés.

## Prédictions

### Avant le PipelineRun

- **RB-1** Épingles lues dans le fichier signé : les cinq du tableau. Fichier de sha256 `ae479b97…`, signature acceptée. Zot jetable : les fichiers signés redonnent les digests. Confiance haute.
- **RB-2** Rendu égal à `e2018896…`, deux chemins différents de `b-16-u24-builder-1`. Confiance haute.
- **RB-3** VM : seuil de 37 172 Mo de mémoire disponible si les trois sont éteintes, 15 360 Mo sur `/home`. Tout répond en moins de 10 min. **La marge est mince, un refus est possible** ; le seuil n'est pas abaissé.
- **RB-4** OpenBao scellé, puis descellé ; même clé `chains` (`815d0fbe…`) ; TSA et Chains 1/1, nées après le descellement ; un passage d'`horodatage` réussi. Confiance haute (fait à B le 25/12).
- **RB-5** Étiquettes `16-u24-r13` sur `25756fe7…` et `6802c974…` ; les autres épingles servies ; ConfigMap `ca-snapshot-ubuntu` à `b918b8b1…` ; politiques `prefetch-deb-sortie` et `prefetch-deb-noble-sortie` égales au dépôt. Confiance haute. **Arrêt fermé** sinon.
- **RB-6** Après la relance d'Alloy : au moins une ligne d'événement transmise en 5 min, aucune erreur de l'observateur. Confiance haute (mesuré le 10/11). **Arrêt fermé** : l'audit est une exigence.
- **RB-7** Retrait : seulement si l'uid est `0b2565a1-bf4a-4b59-81b2-e672eec258d5`, si le run est signé et si les archives sont écrites. Ensuite, plus aucun objet de ce run ; les autres PipelineRuns, TaskRuns et volumes de `builds` inchangés ; `4f4bc2bc…` toujours servie, avec deux enveloppes vérifiées. Confiance haute.
- **RB-8** Place rendue : entre 1 100 et 1 400 Mio. Lecture répétée pendant 5 min au plus, les chiffres du kubelet étant en retard. Confiance moyenne : les journaux et les couches des pods n'ont pas été comptés.
- **RB-9** Garde de place, reprise de `disque_build` du banc : plus de 15 % libres après B. Confiance haute avec le retrait, moyenne-haute sans. **Arrêt fermé** : rien n'est lancé sinon.
- **RB-10** `c04cb4ae…` absent de `builds/builders/sbuild-ubuntu2404`, dépôt qui **existe déjà**. Contrôles de provenance joués d'abord sur `b-16-d12-builder-1`, qui a la même forme. Dry-run admis. Confiance haute.

### PipelineRun

- **RB-11** Réussi en moins de **1 200 s**. Somme des plus longues durées déjà vues : 301 s (`prefetch`, bookworm), 76 s, 405 s et 23 s (B du 25/12), soit 805 s. La borne de 900 s aurait été trop juste. Confiance moyenne-haute : deux sites distants.
- **RB-12** Cinq TaskRuns réussis sur `sc-build`, Kata pour `construire` seule. `prefetch` et `preparer` en parallèle ; `prefetch-noble` après `prefetch` ; `construire` après les trois ; `publier` en dernier. Labels du pod de `prefetch-noble` : `prefetch-deb` et `prefetch-noble`. Confiance haute.
- **RB-13** Images d'étape : celles du tableau, au digest. **Nom rapporté pour la graine** : `builds/builders/sbuild-debian13` et non `plateforme/graines/sbuild-debian13`, comme pour bookworm. Confiance moyenne : le digest est jugé, le nom doit être l'un des deux.
- **RB-14** Journaux égaux au banc, durées retirées :
  - `prefetch` : 2 index, `199 paquets, 133065812 octets` ;
  - `prefetch-noble` : 4 index, `132 paquets, 104517806 octets` ;
  - `preparer` : archives Go et Node ;
  - `construire` : 5 témoins réseau, deux miroirs et deux archives revérifiés, racine `999a0ae4…`, chroot `835c2f4a…`, avec Go `978a326a…`, avec Node `3ec94193…`, couche du chroot `5fb368fa…`, `image.tar` de 1 072 035 840 octets.

  Confiance moyenne-haute : une seule construction complète à ce jour, mais les deux B précédents ont redonné leur banc. La ligne `I: running…` porte un suffixe aléatoire : elle n'est pas comparée.
- **RB-15** Cinq résultats `*ARTIFACT_INPUTS` égaux au banc : un pour `prefetch`, deux pour `prefetch-noble`, deux pour `preparer`. Confiance haute.
- **RB-16** 0 ligne au motif `^ *W:`. Tmpfs à 275, 643, 1140, 1315 et 1771 Mo (± 10). `memory.peak` entre 1 800 613 889 et 6 442 450 944 octets (banc : 2 614 456 320). Le pic du tmpfs affiché par la tâche est relevé, non jugé.
- **RB-17** **Critère** : `DIGEST_CONSTRUIT` = `IMAGE_DIGEST` = `c04cb4ae…`. Confiance moyenne-haute, comme RB-14.

### Après

- **RB-18** Catalogue : aucun nom retiré, aucun neuf dû à B. `c04cb4ae…` et `4f4bc2bc…` servies en lecture anonyme. Aucune étiquette d'image posée. Confiance haute.
- **RB-19** PipelineRun et cinq TaskRuns signés par Chains. Deux enveloppes vérifiées par sa clé, une seule avec l'uid du PipelineRun ; la clé des tâches est refusée. Confiance haute.
- **RB-20** La provenance cite, confiance haute :
  - la pipeline `25756fe7` et les tâches `0af5fd86`, `18d7f11a`, `a4ec4cde`, `6802c974`, `d21931f3` ;
  - les images `627a3614`, `b7521181`, `c7bebae2` ;
  - les `InRelease` `0584fba3`, `cdb2f31d`, `b5e9600a` ;
  - Go `2dfbca42` et Node `dcfc491f`.

  Elle ne cite aucune de ces quinze empreintes :
  - pipelines `858edfad`, `433eeb03`, `4e91e6d9`, `271dbb2f` ;
  - `prefetch-deb` `c97c73d4`, `4dac0609` ; `preparer-builder` `b4635986` ;
  - `construire-builder` `3a3c57c4` (l'épingle provisoire), `fda4f065`, `4a50d537`, `ee7e49ac` ;
  - `InRelease` `77737fa4`, `ae07932d` ; amorce Debian `7378260c` ; ancienne image `4f4bc2bc`.

  `0af5fd86`, `0584fba3` et `627a3614`, exclues au B précédent, sont ici attendues.
- **RB-21** Horodatage : de 0 à 2 referrers en 5 min au plus. Confiance haute.
- **RB-22** Grafana : des lignes pour chacun des cinq pods, audit de Zot en hausse, **au moins un événement Kubernetes du run**. Confiance haute, moyenne-haute pour les événements.
- **RB-23** Disque de `sc-stockage` **presque stable** : entre −0,003 et +0,005. Les deux couches sont déjà dans Zot : `999a0ae4…` avec l'image de Debian 12, `5fb368fa…` avec celle du B précédent, et `dedupe` est actif. Le B de bookworm l'a déjà montré : +0,0169, soit à peu près sa seule couche de chroot. Confiance moyenne-haute.

## Branches d'échec

| Échec | Effet | Suite |
|---|---|---|
| Seuils de l'hôte non tenus | rien n'est touché | nouvel essai compris, seuils inchangés |
| VM, `reprise` ou `alloy` en échec | rien n'est lancé ni retiré | arrêt des VM, question |
| Uid, signature ou archive non conforme au retrait | rien n'est supprimé ni lancé | arrêt, question |
| Suppression bloquée (finaliseurs) | rien de forcé, rien n'est lancé | arrêt, question |
| Place insuffisante | B n'est pas lancé ; le retrait, s'il est choisi, est fait | arrêt, question |
| `prefetch` ou `prefetch-noble` coupé par le DNS ou le site distant | rien n'est publié | **une** relance comprise |
| Résolution, substitution ou construction refusée | rien n'est publié | question : au pire une étiquette neuve, deux signatures et quatre poussées |
| **Digest différent de `c04cb4ae…`** | l'image est **quand même publiée et signée**, sans retrait possible | pièces gardées, question |
| Chains ne signe pas | image publiée sans provenance | question, aucune relance |

## Accord demandé (un seul envoi)

Il couvre ceci, et rien d'autre :

- **VM** : `virsh` en lecture, démarrage du réseau `supply-chain-poc` et des VM éteintes parmi `sc-stockage`, `sc-confiance` et `sc-build`, puis arrêt propre de celles que le script a démarrées.
- **OpenBao** descellé (`openbao.sh deverrouiller`) puis contrôlé ; pods de la TSA et de Chains supprimés pour être recréés ; témoin de la TSA, qui réapplique `tsa/horodatage.yaml` inchangé, lance le pod `j5-temoin` et signe un horodatage.
- **ssh et `sudo` sur `sc-stockage`**, pour relancer Alloy et lire son état, son compteur et son journal.
- **Seulement si l'option est choisie : suppression définitive** du PipelineRun `b-16-u24-builder-1`, de ses quatre TaskRuns, de leurs pods et de son volume.
- **Un PipelineRun** `b-16-u24-r13-builder-1` : cinq pods, **dont un pod Kata privilégié**, un volume de 2 Gi, gardés. Dry-run serveur avant la création. S'y ajoutent les pods que le cluster crée et retire lui-même : l'affinity assistant de Tekton, et le pod auxiliaire de `local-path`, **qui tourne en root**, à la création et à la suppression d'un volume. Sorties réseau vers `snapshot.debian.org` et `snapshot.ubuntu.com`, par les politiques en service.
- **Zot** : l'image écrite par digest dans `builds/builders/sbuild-ubuntu2404` ; lectures anonymes.
- **Signatures automatiques** de Chains et horodatage. Aucune signature par la clé des tâches.
- **Lectures** : cluster (ni MESSAGE des événements, ni contenu de Secret), disque et réglages de `sc-build` par le proxy du kubelet (`stats/summary`, `configz`), Grafana par le compte auditeur (comptes seulement).
- **Une relance, une seule**, `b-16-u24-r13-builder-2` (rendu `0f265e61…`), si un prefetch échoue sur le DNS ou le téléchargement, sans somme ni taille différente. La garde de place est rejouée avant.
- **Commits locaux**, un par étape. Aucune poussée git. **Toute autre reprise est une nouvelle question.**

**VM** : l'autre session les a éteintes et dites libres à 22:40:27Z, sans allumage prévu. Une VM trouvée allumée au départ est laissée telle quelle, et ce script ne l'arrête pas.

## Accord reçu

« Retirer et lancer (Reco.) » : question posée le 25/12/2026 à 22:42:34Z, réponse « 1 » à **22:46:07Z** (journal de la session). Le script [`u24-r13-b.sh`](../u24-r13-b.sh) est écrit après cette réponse, dérivé de `u24-b.sh`.

**Retrait essayé à blanc**, à 22:49:31Z, avec un faux cluster et de faux outils : cas conforme (seuls les dix objets du run partent, un run au nom proche reste), uid différent et journal vide (rien n'est supprimé), suppression bloquée (arrêt, rien de forcé). Un premier essai avait échoué par la faute du banc, sans rien tester ; le message du commit `b57e3965`, écrit juste avant, était donc en avance sur le résultat.

## Ce que B ne dira pas

- Aucun deb n'est encore construit avec cette image : c'est P. Node n'est pas exécuté.
- La porte ne connaît pas ces tâches ; aucune cible en service ne lit cette image.

## Budget

Borne du chantier « racine Debian 13 » : 80 h, jusqu'au 2026-12-29T04:12:55Z.

## Relectures

Approche relue par le conseiller avant l'écriture ; texte relu **après** `08491d02`. Retouches faites ensuite, **non relues** : place mesurée par l'autre session, retrait devenu un choix, `alloy` avant `reprise`, accord détaillé. Contrôle ajouté sur son conseil, à sec : aucune des quinze empreintes exclues ne figure dans les six fichiers signés.

**Script** relu par le conseiller **après** `0918b879`, avant toute VM ; deux demandes précédentes n'avaient pas abouti (délai dépassé). **Écart** : `sec`, locale et sans clé, a tourné avant cette relecture ([passage 1](u24-r13-b-sec-passage1.log), 0 écart). Retouches faites ensuite, **non relues** :
- une suppression qui dépasse son délai n'arrête plus le script avant la liste des objets restants ;
- la disparition d'un pod étranger au run est relevée, sans arrêter ; PipelineRuns, TaskRuns et volumes restent contrôlés.

Joués à blanc après ces retouches, avec de faux outils, 14 cas conformes : retrait (4), relance d'Alloy (4), garde de place (3), images d'étape dans la provenance (3).

## Passage 1 (25/12/2026) : arrêté avant le PipelineRun, rien n'est construit

| Étape | Fin (UTC) | Résultat |
|---|---|---|
| [`sec`](u24-r13-b-sec-passage2.log) | 23:06:25Z | RB-1 et RB-2 tenues |
| [`vm-demarrer`](u24-r13-b-vm-demarrer-passage1.log) | 23:37:32Z | RB-3 tenue : 37 868 Mo pour 37 172, atteints après 28 min d'attente ; tout répond en 177 s |
| [`alloy`](u24-r13-b-alloy-passage1.log) | 23:38:08Z | RB-6 tenue : 431 lignes d'événements transmises |
| [`reprise`](u24-r13-b-reprise-passage1.log) | 23:39:28Z | RB-4 et RB-5 tenues |
| [`retrait`](u24-r13-b-retrait.log) | 23:39:56Z | RB-7 et RB-8 tenues : dix objets retirés, 1 213 Mio rendus, 7 567 Mio libres |
| [`build`](u24-r13-b-build-passage1.log) | — | RB-9 et RB-10 tenues, puis **refus** : 20 497 Mo disponibles pour un seuil de 20 691. Aucun PipelineRun créé |
| [`vm-arreter`](u24-r13-b-vm-arreter-passage1.log) | 23:44:15Z | trois VM éteintes en 94 s |

**Erreur de la session** : ma commande rendait le code de l'affichage, pas celui de l'étape. J'ai lu « code 0 », cru B terminé et demandé l'extinction dans le même envoi que la lecture du journal. Or l'accord comprenait un nouvel essai après un refus de seuil : VM allumées, il aurait suffi d'attendre 194 Mo. Il faut maintenant un second allumage, avec une nouvelle relance d'Alloy et un nouveau descellement. **Le script lui-même dit qu'une reprise de ce genre est une nouvelle question.**

**Correction** : `build` attend la mémoire 30 min au plus avant de refuser, seuil inchangé. Le retrait n'est pas à refaire.

## Second passage : ce qui est refait, et ce qui change

- **Refait** : allumage des trois VM, relance d'Alloy, descellement d'OpenBao, pods de la TSA et de Chains recréés, témoin de la TSA, `build`, arrêt des VM. **Pas refait** : le retrait.
- **Attente avant l'allumage** : 12 h au plus, seuil inchangé (37 172 Mo). Rien n'est allumé pendant ce temps.
- **Attente avant le PipelineRun** : 30 min par essai de `build`. Si elle ne suffit pas, les VM restent allumées et `build` est rejouée, **2 h au plus en tout** ; ensuite, arrêt des VM et compte rendu.
- **Extinction** : dans un envoi séparé, après lecture de la ligne `# fin de l'étape build` ou d'un échec consigné. Le lanceur rend désormais le code de l'étape.
- **Disque de `sc-stockage`** (RB-23) : relu juste avant le PipelineRun, l'attente pouvant être longue.
- **RB-24**, nouvelle : la suppression de `b-16-u24-builder-1` a au moins une ligne dans l'audit de l'API, lue par Grafana. Confiance moyenne-haute. Aucune mesure ne l'a encore vérifié.
- **Marqueur** `16/u24-r13-b-vm/vm-demarrees` : renommé avant l'allumage, sinon le script refuse.

L'attente ajoutée à `build` a été commitée avant sa relecture, faite ensuite, **après** `1341b458`. Les ajouts de cette section, eux, ne sont pas relus. Une ligne du tableau du passage 1 a été complétée par `sed`, hors de ma procédure pour le markdown ; résultat relu.

### Accord du second passage, et ordre de lancement

- Question posée le 25/12 : « Je rallume et je lance B ? ». Le propriétaire a d'abord demandé « On a assez de ram ? » (2026-12-27T10:38:49Z). Relevé à 10:38:54Z : 33 346 Mo disponibles pour 37 172, dont 14,3 Go de fichiers dans `/tmp`, gardé en mémoire vive.
- Réponse, le 2026-12-27T10:46:26Z : « Demande aux autres sessions de faire le ménage dans /tmp ex expliquant que tu vas démarrer les vm ». **Lue par la session comme un accord pour allumer et lancer**, dans les limites de la question ; ce n'est pas le « 1 » proposé, et cette lecture est annoncée au propriétaire.
- **Ordre** : une autre session joue un rejeu complet sur l'hôte depuis 10:36:47Z, à la demande du propriétaire selon elle. L'allumage attend sa fin, annoncée vers 12:00Z, puis le seuil de mémoire.
- Le marqueur `vm-demarrees` du passage 1 est renommé `vm-demarrees-passage1`.

## Résultat (27/12/2026) : B tenu, un contrôle en écart, expliqué

| Étape | Fin (UTC) | Résultat |
|---|---|---|
| [`vm-demarrer`](u24-r13-b-vm-demarrer.log) | 11:40:36Z | tout répond en 176 s ; 51 361 Mo disponibles avant l'allumage |
| [`alloy`](u24-r13-b-alloy.log) | 11:40:48Z | 457 lignes d'événements transmises |
| [`reprise`](u24-r13-b-reprise.log) | 11:42:15Z | 73 contrôles, 0 écart |
| [`build`](u24-r13-b-build.log) | — | 233 contrôles tenus, **1 écart** ; pas de ligne de fin, le script rend 1 |
| [`vm-arreter`](u24-r13-b-vm-arreter.log) | 11:58:16Z | trois VM éteintes en 94 s, après lecture du journal de `build` |

- **Critère (RB-17) tenu** : image `sha256:c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`, égale au banc, construite et publiée par Tekton. Aucune relance.
- **PipelineRun** `b-16-u24-r13-builder-1` (uid `48133c64-2722-421b-bd21-bf1d6e31b484`), créé à 11:45:34Z, réussi en 430 s. `prefetch` 205 s, `prefetch-noble` 47 s, `construire` 163 s, `publier` 13 s ; `preparer` 12 s, en parallèle de `prefetch`.
- **Journaux et tmpfs** (RB-14 à RB-16) égaux au banc.
- **Chaîne de confiance** (RB-19 à RB-21) : exécution et cinq tâches signées par Chains, provenance vérifiée par sa clé avec les 14 dépendances attendues, aucune des 15 empreintes exclues, horodatage passé de 0 à 2.
- **Grafana** (RB-22, RB-24) : journaux des cinq pods, 115 lignes d'événements, audit de Zot en hausse, une ligne d'audit pour la suppression de l'ancien run.
- **Disque de `sc-stockage`** : 0,5973 puis 0,601.

### L'écart : un dépôt nouveau, qui ne vient pas de B

Le script compte **tout** nom neuf au catalogue ; RB-18, elle, écrivait « aucun neuf **dû à B** ». Le nom est `builds/scan/sample-app-deb`. [Preuve lue avant l'arrêt des VM](u24-r13-b-ecart-catalogue.log) :

- le CronJob `scan-sample-app-deb`, prévu à 11:15 VM éteintes, a été rattrapé à 11:39:09Z par l'allumage, et a réussi à 11:43:20Z ;
- son journal dit avoir publié dans ce dépôt à 11:43:16Z ;
- l'audit de Zot compte 0 ligne sur ce nom jusqu'à 11:43:10Z, 5 à 11:43:30Z, puis plus aucune jusqu'à 11:53:00Z ;
- cette publication précède la création du PipelineRun (11:45:34Z).

RB-18 est donc tenue telle qu'elle est écrite, et le contrôle du script était trop strict. Je ne l'avais pas prévu : **un allumage rattrape les scans quotidiens manqués**. L'absence du dépôt avant est compatible avec la rétention de Zot (`builds/scan/**` : référents effacés après 336 h), sans que ce soit prouvé. Le script n'est pas modifié et l'étape n'est pas rejouée.

### Effets de l'allumage que l'accord ne nommait pas

- **Une attestation de scan signée et publiée dans Zot** par ce même Job : `sha256:212f3b3d8e3607b7a324d27806bb755c60ef24984e77975225ffd82770747b72`, référent du deb `17cc214b…`. C'est le fonctionnement normal du scan, mais ni l'écriture ni la signature n'étaient annoncées. L'état du scan du deb a donc changé. **Écart de la session** ; à nommer dans le prochain accord d'allumage.
- **Deux Jobs d'horodatage en échec**, créés à 11:39:09Z et 11:40:16Z, avant le descellement d'OpenBao et le nouveau pod de la TSA (11:41:02Z). Les passages suivants réussissent. Cause vraisemblable : TSA pas encore prête ; leurs journaux n'ont pas été lus.
- **Autres scans** : au relevé de 11:56Z, le dernier succès de `scan-sample-app` et de `scan-sample-app-deb12` date du 11/12, alors que leur dernier passage planifié est du 25/12 et du 15/12. Cause non cherchée.

### Procédure

- Les lectures de la preuve viennent d'un petit script hors dépôt, non commité ; seule sa sortie l'est.
- Le script de B, retouché en `7e85d3e9` (attente, relecture du disque, RB-24), a été lancé sans relecture préalable de ces ajouts.
- Le conseiller a relu ce résultat **après** `87a03cbd` ; les trois sections ajoutées ensuite suivent sa relecture et ne sont pas relues.

### Non établi

Un vrai paquet construit avec cette image ; la porte, qui ne connaît pas encore ces tâches.

**Laissés en place** : le PipelineRun, ses TaskRuns et pods, son volume de 2 Gi, l'image, ses signatures et ses horodatages ; sur l'hôte, `16/u24-b-archives` et `16/u24-r13-b-pieces`, hors git.
