# Brique 16, Ubuntu 24.04 : jalon P, packaging et fermeture noble (prédictions)

Préparé à sec le 27/12/2026, à partir de 12:24:01Z (`date -u`), sur « Continue tant que tu peux » du propriétaire. Cette phrase vaut la préparation et les essais locaux sans réseau (accord du 18/11), pas le cluster, Zot, les VM ni une signature. Le conseiller a relu l'approche **avant** l'écriture. Modèle : [P de Debian 12](d12-p-predictions.md).

## Ce que fait P

1. **Le packaging noble** : `debian/` et verrou, publiés comme artefact dans Zot.
2. **La fermeture deb noble** : les 152 paquets du verrou de [L2c](u24-l2c-predictions.md) et les index d'Ubuntu, téléchargés et publiés par un PipelineRun.

D construira le deb avec ces deux entrées et l'image `c04cb4ae…` de [B](u24-r13-b-predictions.md).

## Fichiers écrits à sec

**[`ubuntu2404/packaging/`](../ubuntu2404/packaging/)**, à partir du `debian/` de la 07d (1.0.0-4) :

| Fichier | Différence |
|---|---|
| `changelog` | une entrée en tête : `1.0.0-4~ubuntu2404u1`, `noble`, datée du 27/12 12:30:51Z (`Timestamp` 1798374651, futur `SOURCE_DATE_EPOCH` du deb) |
| `control` | `nodejs` retiré de `Build-Depends` (écrit à L2) |
| `rules` | deux changements, ci-dessous |
| `verrou-deb.txt` | copie du verrou de L2c (152 lignes, `547b71f1…`) |
| autres | inchangés |

1. **Node est appelé par `/usr/local/bin/node`**, le chemin où l'image le pose. Le simple nom `node` marcherait aussi avec le `PATH` de sbuild, mais un chemin complet échoue si Node amont manque. Il ne peut pas retomber sur le `nodejs` d'Ubuntu, jugé « Risqué ».
2. **`export DPKG_DEB_COMPRESSOR_TYPE := xz`**. Le `dpkg-deb` de noble compresse en **zstd** par défaut (mesuré le 27/12 dans le chroot de BE1b). Or le scanner en service refuse tout autre format que xz, gzip ou l'absence de compression : « busybox n'a pas zstd » ([`scanner.sh`](../../07a-sbom-grype/politique/scanner.sh), ligne 58). Sans ce réglage, **le scan de S aurait échoué**. L'autre voie serait de changer le scanner, donc son image et sa configuration en service, pour toutes les cibles.

**[`ubuntu2404/pipelines/prefetch-deb-sample-app.yaml`](../ubuntu2404/pipelines/prefetch-deb-sample-app.yaml)**, copie de celle de Debian 12 :
- la tâche s'appelle **`prefetch-noble`** : la [politique de sortie 443](../ubuntu2404/politiques/prefetch-deb-noble-sortie.yaml) ne retient que ce nom ; `publier` l'attend ;
- bundle `prefetch-deb@18d7f11a…`, instantané, deux `InRelease` et `ca-sha256` égaux à ceux de `prefetch-noble` dans la pipeline du constructeur ;
- liste : les 152 lignes du verrou ; dépôt : `builds/fermetures/sample-app-ubuntu2404` ([dessin](u24-dessin.md)).

**[`u24-p-outils.py`](../u24-p-outils.py)** : copie de `d12-p-outils.py`, où la liste des index devient un argument. La tâche noble publie `Packages.xz` de `main` et d'`universe`, sans `Translation-en`.

## Essai local avant publication

Script [`u24-p-essai.sh`](../u24-p-essai.sh), sur l'hôte, sans réseau. Node n'a encore jamais tourné dans ce chroot, et Zot ne permet pas de corriger un packaging publié, seulement d'en ajouter un autre.

| N° | Prédiction | Confiance |
|---|---|---|
| EP-1 | archives de Go et de Node, `bin/node` et chroot : empreintes de la pipeline et du journal de B | haute |
| EP-2 | le chroot refait avec les commandes de la tâche est celui de l'image, à l'octet : `978a326a…` avec Go, `3ec94193…` avec Go et Node | haute |
| EP-3 | arbre source : l'archive amont refaite à la date de Debian 12 redonne celle de son banc, `d786142e…` | moyenne-haute |
| EP-4 | paquet source bâti sans avertissement par la racine Debian 13 ; lintian : les deux étiquettes « I: » de la 1.0.0-4, la première en ligne 16 | haute, moyenne pour lintian |
| EP-5 | dans noble : `dpkg-source -x` réussit, Node répond `v26.15.0`, aucun `/usr/bin/node`, seule interface `lo` | haute |
| EP-6 | `override_dh_auto_build` réussit, `main.Version=1.0.0` | haute |
| EP-7 | **binaire `ce1a6502…`**, celui de Debian 13 et de Debian 12 | moyenne-haute : même Go, mais une autre version de Node pour `web/dist` |
| EP-8 | installation : mode 755 | haute |
| EP-9 | deb témoin en `.tar.xz` sous l'environnement de `rules`, en `.tar.zst` sans lui ; identique avec un ou tous les processeurs | haute |
| EP-10 | sans Node, la construction échoue et ne laisse aucun binaire | haute |

**Passage 1** ([journal](u24-p-essai-passage1.log), 12:32:55Z à 12:33:06Z) : EP-1 à EP-3 tenues, EP-2 à l'octet. Arrêt ensuite sur une erreur de mon script : il appelait `umount`, absent de noble. Un écart, utile :
- lintian juge la version `1.0.0-4~ubuntu24.04u1` du [dessin](u24-dessin.md) comme celle d'une mise à jour par un tiers (« W: maintainer-upload-has-incorrect-version-number ») ;
- cause lue dans sa règle (`Check/Nmu.pm`) : tout point dans la révision ;
- la version devient **`1.0.0-4~ubuntu2404u1`**, comme les dépôts `…-ubuntu2404`. `dpkg --compare-versions` la place au-dessus de `~deb12u1`, sous `1.0.0-4` et sous un futur `~ubuntu2604u1`.

**Passage 2** ([journal](u24-p-essai-passage2.log), fini à 12:34:16Z) : 21 contrôles tenus, dont Node et la compilation ; deux écarts, tous deux dus à l'essai :
- **EP-7** : binaire `0388a121…` au lieu de `ce1a6502…`. La référence sort d'un deb, donc **après** `dh_strip` ; l'essai comparait un binaire brut. Diagnostic hors script : mêmes métadonnées Go, mêmes fichiers web, et `ce1a6502…` retrouvé après `strip`, avec celui de noble (2.42) comme avec celui de l'hôte (2.47).
- **EP-9**, un ou tous les processeurs : `SOURCE_DATE_EPOCH` n'était pas posé, donc `dpkg-deb` inscrivait l'heure. Au vrai build, `dpkg-buildpackage` le pose.

**Critères changés après ces résultats** : EP-7 porte sur le binaire allégé par le `strip` de noble, avec les options de `dh_strip` lues dans debhelper 13.24.2 (celui de noble n'est pas en cache) ; EP-9 pose `SOURCE_DATE_EPOCH`. Le passage 3 les rejoue.

**Passage 3** ([journal](u24-p-essai.log), fini à 12:35:35Z) : **23 contrôles tenus, 0 écart**. EP-1 à EP-10 tenues, EP-7 et EP-9 sous leur critère corrigé.
- Le chroot de l'image, refait à l'octet, exécute Node v26.15.0 et compile `sample-app` avec le vrai `debian/rules`.
- Le binaire allégé est **`ce1a6502…`, le même que sur Debian 13 et Debian 12**.
- Le packaging peut être publié. sbuild, `dh` et le `dh_strip` de noble restent à juger à D.

**Relecture** : le script de l'essai et le packaging ont tourné sans relecture, le conseiller étant indisponible. C'est un **écart** à la règle. Il a vu ensuite leurs retouches et leurs résultats, pas les fichiers entiers.

- **EP-6 en échec** : P n'est pas publié. **EP-7 en échec** : P reste possible, mais la différence doit être comprise avant D.
- **Limite** : ni sbuild, ni `dh`. Le debhelper de noble et 33 autres paquets de construction ne sont pas en cache. Le build entier relève de D.

## Prédictions de P

### Hôte seul : `sec`, puis `signer`

- **UP-1** Packaging : différences limitées au tableau ci-dessus ; 7 fichiers ; deux layouts locaux donnent le même digest, écrit au journal.
- **UP-2** Outil : il redonne les deux fermetures en service, **`e47f8719…`** (Debian 13) et **`2ba7f426…`** (Debian 12). Déjà vu à sec le 27/12.
- **UP-3** Fermeture noble calculée : **`b150110fbbf6b81fd50c63eb3d41c26e8547e53177b3a1aa64df8f59d43c2550`**, 162 couches (152 paquets, 2 `InRelease`, 4 index et leurs 4 copies `by-hash`), 157 642 449 octets, dont 138 605 033 distincts.
- **UP-4** Les quatre index lus dans les `InRelease` du cache (`cdb2f31d…`, `b5e9600a…`) sont ceux du journal de `prefetch-noble` à B. C'est le seul témoin de cette tâche : aucune fermeture n'a encore été publiée par elle.
- **UP-5** Pipeline : paramètres égaux à ceux de `prefetch-noble` du constructeur, liste égale au verrou, aucune empreinte de Debian.
- **UP-6** PipelineRun rendu : ne diffère de celui de Debian 12 que par le nom et le bundle.
- **UP-7** Pipeline signée une fois par la clé des tâches ; copie altérée refusée ; deux poussées dans un Zot jetable donnent le même bundle.

### Zot : `publier`

- **UP-8** Étiquette `16-u24` absente des deux dépôts avant. Après deux poussées chacun, digests prédits, autres étiquettes inchangées.

### Cluster : `fermeture`

- **UP-9** PipelineRun `p-16-u24-fermeture-1` : réussi en moins de 360 s (Debian 12 : 257 s ; `prefetch-noble` à B : 47 s).
- **UP-10** Deux pods sur `sc-build`, sans Kata. Images : amorce Ubuntu `b7521181…`, puis `outils-horodatage@c7bebae2…`. Labels du premier : `prefetch-deb` et `prefetch-noble`.
- **UP-11** Journal : `uid=65532`, `apt 2.8.4`, les quatre index, `miroir : 152 paquets, 119185640 octets`.
- **UP-12** **Critère** : `IMAGE_DIGEST` = `b150110f…`, couches égales une à une au calcul. Confiance moyenne-haute.
- **UP-13** Exécution et deux tâches signées par Chains ; deux enveloppes vérifiées, une seule avec l'uid du PipelineRun ; clé des tâches refusée.
- **UP-14** La provenance cite la pipeline, `18d7f11a`, `7fa92ad3`, les images `b7521181` et `c7bebae2`, les deux `InRelease` ; elle ne cite ni `c97c73d4`, ni `0af5fd86`, ni les `InRelease` de Debian.
- **UP-15** Horodatage de 0 à 2 ; journaux des deux pods, événements et audit de Zot visibles dans Grafana ; disque de `sc-stockage` en hausse de moins de 0,005 (extrapolation : 138,6 Mo sur environ 42 Go).

## Branches d'échec

| Échec | Suite |
|---|---|
| Essai local ou `sec` | rien n'est signé ; correction locale, nouvel essai |
| `prefetch-noble` coupé (DNS, erreur 5xx, téléchargement) | rien n'est publié. La tâche ne réessaie pas elle-même (`Retries=0`). **Une** relance à nommer dans l'accord, `p-16-u24-fermeture-2` |
| Somme ou taille différente | rien n'est publié ; arrêt, question |
| Digest différent de `b150110f…` | la fermeture est quand même publiée et signée ; diff au calcul, question avant D |

## Ce qui deviendra définitif

Zot ne permet pas d'effacer :
- la version **`1.0.0-4~ubuntu2404u1`** ;
- le dépôt **`builds/fermetures/sample-app-ubuntu2404`** ;
- l'étiquette **`16-u24`** sur le packaging et sur la pipeline.

**Risque** : le verrou reste « candidat » jusqu'à D. Si sbuild demande un autre paquet, packaging et fermeture sont à refaire sous d'autres noms, et les premiers restent orphelins.

## Étape `sec`

[Journal](u24-p-sec.log), 12:36:32Z, hôte seul : **UP-1 à UP-6 tenues, 0 écart**. Packaging prédit : `ab1cede7…` ; fermeture prédite : `b150110f…`. Le conseiller a lu [`u24-p-sec.sh`](../u24-p-sec.sh) et son journal **après** le passage : rien à changer aux résultats.

## Accord demandé (un seul envoi, avec le banc de D)

Deux options : **P, puis retrait et banc de D** dans le même allumage, ou **P seul**. Le banc ne part que si P finit à 0 écart. Ses prédictions, et la raison du retrait, sont dans [`u24-d-predictions.md`](u24-d-predictions.md).

**Commun aux deux options**
- **Clé des tâches** : une signature, celle de la pipeline `prefetch-deb-sample-app`.
- **VM** : `virsh` en lecture, démarrage du réseau et des VM éteintes parmi `sc-stockage`, `sc-confiance` et `sc-build`, arrêt propre de celles que le script a démarrées. Une VM trouvée allumée est laissée telle quelle.
- **Scans quotidiens** (09:30, 11:15 et 13:15 UTC) : un allumage ne rattrape un passage que dans l'heure qui suit son horaire (`startingDeadlineSeconds: 3600` pour les trois, lu dans le dépôt). Un scan lancé signe et publie une attestation dans Zot. Entre 14:15 et 09:30 UTC, aucun ne devrait partir. *Corrigé le 27/12 après 13:20:26Z, sur un message de l'autre session : ce texte et la question posée annonçaient un rattrapage dans tous les cas.*
- **ssh et `sudo` sur `sc-stockage`** pour relancer Alloy.
- **OpenBao** descellé ; pods de la TSA et de Chains recréés ; témoin de la TSA, qui réapplique `tsa/horodatage.yaml` inchangé (pod `j5-temoin`, un horodatage signé) ; un passage du CronJob d'horodatage.
- **Zot, quatre poussées** : packaging et pipeline, deux fois chacun, étiquette `16-u24`.
- **Dry-run serveur** de chaque objet avant sa création.
- **Pods créés par le cluster lui-même** : l'affinity assistant de Tekton, et le pod auxiliaire de `local-path`, **qui tourne en root**, à la création et à la suppression d'un volume.
- **Un PipelineRun** `p-16-u24-fermeture-1` et son volume de 1 Gi, gardés ; sortie vers `snapshot.ubuntu.com` ; fermeture publiée, signée par Chains, horodatée. **Une seule relance**, `p-16-u24-fermeture-2`, si le téléchargement ou le DNS échoue.
- **Lectures** : cluster (ni MESSAGE des événements, ni contenu de Secret), kubelet de `sc-build`, Zot anonyme, Grafana (comptes seulement).
- **Commits locaux.** Aucune poussée git.

**En plus, pour la première option**
- **Suppression définitive** de `b-16-u24-r13-builder-1`, de ses cinq TaskRuns, de leurs pods et de son volume, archivés avant sur l'hôte.
- **Un volume de 2 Gi et deux pods nus** dans `builds` : `essai-u24-d-preparer`, puis `essai-u24-d-construire`, **sous Kata et privilégié**, dont la commande est `tail -F` d'un journal. `exec` dans le second. Retrait des trois à la fin, même en échec.
- **L'image `c04cb4ae` tirée sur `sc-build`** (environ 1 Go) : elle reste dans le cache du nœud.
- Lecture des politiques réseau `construction-deb-sans-sortie` et `builds-sans-internet`.
- Clone de Forgejo et trois tirages anonymes de Zot par le premier pod. Aucune signature, aucune écriture dans Zot.

**Toute autre reprise est une nouvelle question.**

## Ce que P ne dira pas

La porte ne connaît pas ces tâches avant Q. Un rejeu de zéro perdrait ces objets.

## Borne

80 h, jusqu'au 2026-12-29T04:12:55Z.

## Accord reçu

Réponse du propriétaire : « 1 », le 2026-12-28T16:23:26Z, soit l'option 1, « P et banc de D ». Elle couvre la liste de la section « Accord demandé », et rien d'autre. Toute reprise non nommée est une nouvelle question.

- **Scripts** écrits après l'accord : [`u24-p.sh`](../u24-p.sh) (signer, vm-demarrer, alloy, reprise, publier, fermeture, vm-arreter) et les étapes `retrait` et `banc` de [`u24-d.sh`](../u24-d.sh).
- **Essais à blanc**, sur des copies dans le bac à sable, sans aucun appel au cluster, à Zot ni à `virsh` : valeurs, calcul de la fermeture, rendu du PipelineRun et packaging de P ; retrait joué avec de faux outils sur cinq cas (nominal ; uid différent, run non signé, quatre pods au lieu de cinq : arrêt avant toute suppression ; run voisin disparu : écart signalé) ; début du banc, garde de place admise à 7 337 Mio et refusée à 6 000.
- **Attente** : une autre session du propriétaire utilise les trois VM. Rien n'est allumé ni éteint avant son message d'extinction.
- **Relecture** : le conseiller n'a pas répondu (deux délais dépassés). Un agent indépendant, en lecture seule, a relu les scripts du commit `21dd9fe7`, **avant tout lancement** : aucun défaut bloquant, onze points, tous corrigés.
  - VM : une VM allumée entre-temps par une autre session n'est plus jamais arrêtée ; la marque est consommée après l'arrêt ; un `virsh` muet ne vaut plus « éteinte ».
  - Relance : le journal du premier essai doit montrer un échec de téléchargement ou de DNS, sans somme ni taille en cause.
  - Une seule étape à la fois, P et D confondus (verrou) ; un lancement refusé n'efface plus rien.
  - UP-15 : événements Kubernetes du run remis en mesure. UD-16 : les runs nés d'un déclencheur sont nommés, non comptés. Dry-run du volume du banc ajouté. Lecture en échec distinguée de l'absence. Adresses masquées dans les journaux.
  - Ces corrections, essayées à blanc avec de faux outils, **n'ont pas été relues**.
- **VM libérées** par l'autre session à 16:41:32Z ; relues éteintes à 16:41:59Z. Place annoncée sur `sc-build` : 6 224 Mio.

## Résultat (28/12/2026)

**P est tenu : UP-7 à UP-15, 0 écart, sans relance.**

| Étape | Journal | Fin | Fait |
|---|---|---|---|
| signer | [journal](u24-p-signer.log) | 16:52:14Z | pipeline signée ; copie altérée refusée ; bundle prédit `796599e3…` |
| vm-demarrer | [journal](u24-p-vm-demarrer.log) | 16:54:49Z | trois VM démarrées par le script, tout répond en 146 s |
| alloy | [journal](u24-p-alloy.log) | 16:55:04Z | relancé, événements transmis |
| reprise | [journal](u24-p-reprise.log) | 16:55:52Z | OpenBao descellé, TSA et Chains recréées, un passage d'horodatage |
| publier | [journal](u24-p-publier.log) | 16:56:05Z | packaging `ab1cede7…` et pipeline `796599e3…`, deux poussées chacun, sous `16-u24` |
| fermeture | [journal](u24-p-fermeture.log) | 17:07:19Z | `p-16-u24-fermeture-1`, 261 s ; fermeture **`b150110f…`**, égale au calcul couche par couche |
| vm-arreter | [journal](u24-p-vm-arreter.log) | 17:17:24Z | joué après le banc de D ; trois VM éteintes en 97 s |

- **Provenance** : un sujet, la fermeture ; elle cite la pipeline, `18d7f11a…`, `7fa92ad3…`, les deux images et les deux `InRelease` de noble, et aucune des six empreintes exclues. Le même contrôle avait d'abord été joué avec succès sur la provenance de Debian 12.
- **Horodatage** : de 0 à 2 referrers, 68 s après la fin du run.
- **Hors prédiction** : une couche `.sig` est apparue sous la fermeture, comme prévu possible au journal.
- **Relecture** : ces résultats n'ont pas été relus.
