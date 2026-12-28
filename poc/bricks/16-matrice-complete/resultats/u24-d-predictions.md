# Brique 16, Ubuntu 24.04 : jalon D, envoi 1, prédictions du banc

Préparé à sec le 27/12/2026, après la fin de l'étape `sec` de [P](u24-p-predictions.md) (12:36:32Z), sur « Continue tant que tu peux » du propriétaire. Aucune requête réseau, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant** l'écriture. Modèle : [banc de Debian 12](d12-d-predictions.md).

## Ce que fait le banc

La copie noble de `construire-deb`, **non signée**, tourne dans un pod nu sous Kata, sur les entrées que prépare le vrai script de `preparer-deb`. C'est le premier sbuild sur le chroot noble. Il juge le verrou, encore « candidat », et donne le digest attendu de l'artefact. Les signatures et le PipelineRun viendront à l'envoi 2, avec leur propre question.

**Le banc dépend de P** : il tire par digest la fermeture et le packaging que P publie. Il ne démarre que si les étapes `publier` et `fermeture` de P finissent à 0 écart. Leurs digests sont alors lus dans ces deux journaux.

## Entrées

| Entrée | Valeur | Lue dans |
|---|---|---|
| Image du constructeur noble | `builds/builders/sbuild-ubuntu2404@c04cb4ae…` | `u24-r13-b-build.log` |
| Chroot dans cette image | `/opt/sbuild/noble-amd64.tar` | `racine-debian13/taches/construire-builder.yaml`, ligne 246 |
| Fermeture deb noble | `b150110f…` (prédite), 162 fichiers | `u24-p-sec.log`, puis journal de `fermeture` |
| Packaging noble | `ab1cede7…` (prédit) | `u24-p-sec.log`, puis journal de `publier` |
| Fermeture applicative, commit de Forgejo, bundles en service | ceux du banc de Debian 12 | mêmes fichiers que `d12-d.sh` |

## Lectures faites avant l'écriture

- **Sources d'apt du chroot** (tar de BE1b, `835c2f4a…`, le chroot de l'image avant Go et Node) : une seule, `/etc/apt/sources.list`, celle que la tâche vide. Aucun fichier `.sources`, `sources.list.d/` vide, aucune liste restante dans `/var/lib/apt/lists`. Go et Node ne touchent que `/usr/local`.
- **Politique `prefetch-deb-noble-sortie`** : relue en service à B (`u24-r13-b-reprise.log`, RB-5). P n'a rien à poser.
- **Verrou face au chroot** (nom et version) : 118 paquets du verrou déjà présents, **34** à installer, 14 paquets du chroot hors verrou. 152 noms de fichier distincts, tous sous `pool/main`.
- **Vendeur dpkg du chroot** : `ubuntu`. Le `.buildinfo` devrait donc dire `Build-Origin: Ubuntu`.

## Place de `sc-build` : un retrait est nécessaire

La garde du banc d'image refuse de descendre sous 15 % libres, seuil où le kubelet purge des images. Le dernier chiffre lu, 7 661 Mio, date d'**avant** le PipelineRun de B, dont le volume est toujours là. Calcul, non mesuré :

| | Sans retrait | Avec retrait de `b-16-u24-r13-builder-1` |
|---|---|---|
| Libre après B (volume attendu : 1 413 Mio) | 6 248 Mio | 7 661 Mio |
| P : deux fois la fermeture au plus | − 301 | − 301 |
| Banc : volume (200) et image `c04cb4ae` tirée sur le nœud (2 045, deux fois ses couches) | − 2 245 | − 2 245 |
| Reste, sur 30 032 Mio | **3 702 (12,3 %)** : refus | **5 115 (17,0 %)** : admis |

**Mesuré depuis** par l'autre session (`df -m` sur `sc-build`, message reçu le 27/12 après l'extinction de 14:31:35Z) : **6 226 Mio libres**, son image de prefetch comprise, pour 6 248 calculés. Le reste devient 3 680 Mio (12,3 %) sans retrait et 5 093 Mio (17,0 %) avec. La conclusion ne change pas. La taille rendue par le retrait reste un calcul.

Le retrait supprime **définitivement** ce PipelineRun, ses cinq TaskRuns, leurs pods et son volume. L'image `c04cb4ae…`, ses signatures et ses horodatages sont dans Zot et n'en dépendent pas. Les journaux et objets utiles sont déjà sur l'hôte (`16/u24-r13-b-pieces`) ; le script archive de nouveau tout avant de supprimer. Seuls les fichiers de l'étape B le nomment. Q, S et RV d'Ubuntu ne sont pas encore écrits ; le contrôle porte donc sur Debian 12 : après son étape B, aucun script `d12-*` ne lit `b-16-d12-builder-1` ni son volume (`git grep`, 27/12).

Après le retrait, la marge reste mince : environ 590 Mio au-dessus du seuil. Elle le restera pour l'envoi 2, Q, S et RV, car l'image reste sur le nœud.

## Étapes de `u24-d.sh`

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : copie de la tâche écrite par le script, témoins, Zot jetable local, pods rendus sans appel au cluster | aucun |
| `retrait` | archives, suppression de `b-16-u24-r13-builder-1` seul, place avant et après | **accord** |
| `banc` | lectures anonymes de Zot, garde de place, volume, deux pods nus, `exec`, retrait des trois | **accord** |

`sec` est écrit et joué avant la question ; `retrait` et `banc` sont écrits après l'accord, commités, relus, puis lancés.

## BE2 n'a plus d'objet

Le [dessin](u24-dessin.md) prévoyait au banc de D une comparaison entre le sbuild de noble (0.85.7) et celui de la VM de rejeu (0.89.3). Avec la racine Debian 13, l'image porte déjà le sbuild 0.89.3 : la comparaison perd son objet, comme l'annonçait la [question de la sortie](u24-sortie2-question.md) (ligne 50). L'égalité du deb entre l'image et la VM reste à juger à RV.

## Prédictions

### `sec`

- **UD-1** Copie `ubuntu2404/racine-debian13/taches/construire-deb.yaml` : la tâche signée de la 07d sans sa signature, avec deux lignes changées (image ; `--chroot` et `--dist`). Aucune mention de trixie ni de bookworm.
- **UD-2** Signatures de `construire-deb` et `preparer-deb` acceptées par la clé publique des tâches. Leurs fichiers redonnent les bundles `fc29f221` et `588617b8` dans un Zot jetable.
- **UD-3** Témoin de lecture sur l'essai trixie : 158 `Installed-Build-Depends`, 44 installés, binaire `ce1a6502…`, membres du deb en `.tar.xz`.
- **UD-4** Verrou : 152 lignes, 152 noms, 0 sous `updates` ; 118, 34 et 14 ; `fakeroot` et `libfakeroot` en `1.33-1` hors du chroot ; 150 lignes sans eux. Chroot : une seule source d'apt, aucune liste.
- **UD-5** Deux pods rendus, `essai-u24-d-preparer` et `essai-u24-d-construire` ; mêmes champs que ceux de Debian 12, aux noms, image, fermeture et packaging près. Le nom de la pipeline de P est celui que demande le résolveur de `pr_json`.

### `retrait` et `banc`

- **UD-6** Retrait : seulement si l'uid est celui du journal de B, si le run est signé et si les archives sont écrites. Autres PipelineRuns, TaskRuns et volumes inchangés ; `c04cb4ae…` toujours servie avec ses deux enveloppes. Place rendue : de 1 250 à 1 600 Mio.
- **UD-7** Garde de place tenue, au-dessus de 15 %. Confiance moyenne : le calcul repose sur un chiffre du 25/12. **Arrêt fermé** sinon.
- **UD-8** Préparation : commit `6391fd43…`, arbre `30e808ff…` ; 162, 8 et 7 fichiers ; 152 paquets confrontés au verrou ; `marked` conforme.
- **UD-9** Avant le build, le chroot lu dans le pod (`/opt/sbuild/noble-amd64.tar`) a l'empreinte `3ec94193…` de l'essai local ; **arrêt fermé** sinon. Construction sur `sc-build`, sous Kata : quatre témoins réseau en échec ; paquet source `1.0.0-4~ubuntu2404u1` (`SOURCE_DATE_EPOCH` 1798374651) ; `sbuild : rc 0` en moins de 30 min (Debian 12 : 278 s) ; **0** ligne apt en http(s) ; un seul deb. Confiance moyenne : ni `debhelper` ni `sbuild` n'ont encore tourné sur ce chroot.
- **UD-10** **Critère du verrou, première moitié** : **150** `Installed-Build-Depends`, égaux au verrou sans `fakeroot` ni `libfakeroot`. Confiance moyenne-haute.
- **UD-11** **Critère du verrou, seconde moitié** : **34** paquets installés au build, égaux aux 34 absents du chroot ; aucun `pseudo`. Confiance moyenne-haute.
- **UD-12** **Compression** : membres `debian-binary control.tar.xz data.tar.xz`. C'est le premier passage du `dh_builddeb` de noble ; en zstd, le scan de S échouerait. Confiance moyenne-haute.
- **UD-13** **Binaire** `ce1a6502…`, celui de Debian 13 et de Debian 12. C'est aussi le premier passage du `dh_strip` de noble : l'essai local n'avait joué que son `strip`. Confiance moyenne-haute.
- **UD-14** Quatre fichiers dans le deb, comme sur trixie ; champ `Version` attendu. Empreinte relevée.
- **UD-15** Une couche, le deb seul. `D_ATTENDU` est relevé : il devient le critère de l'envoi 2.
- **UD-16** Retrait des deux pods et du volume, même en échec. Aucun TaskRun ni PipelineRun apparu, sauf ceux des CronJobs, nommés au journal.
- **UD-17** Loki : au moins une ligne pour chacun des deux pods.

**Relevés, non jugés** : `Build-Origin` (attendu `Ubuntu`) et `Build-Tainted-By` (attendu `merged-usr-via-aliased-dirs`, comme sur Debian 12, et sans doute `usr-local-has-programs`, à cause de Go et Node sous `/usr/local`).

## Étape `sec`

Script [`u24-d.sh`](../u24-d.sh), dérivé de `d12-d.sh`, avec cette seule étape.
- **Passage 1** ([journal](u24-d-sec-passage1.log), 12:43:54Z) : arrêt au premier contrôle. Le script attendait un seul `construire-deb` dans `taches.yml` ; il y en a deux depuis Q de Debian 12. Le digest de Debian 13 est désormais lu dans la 07d, et doit figurer dans la liste.
- **Passage 2** ([journal](u24-d-sec.log), fini à 12:44:12Z) : **UD-1 à UD-5 tenues, 0 écart**. Copie `5028a253…`.

**Relecture** : approche relue avant l'écriture. Texte, script et journaux relus **après** `ecd5d8e8`, donc après les passages. Ajouts faits ensuite, **non relus** : BE2, contrôle du retrait sur Debian 12, empreinte du chroot dans le pod, accord complété dans P.

## Branches d'échec

| Échec | Suite |
|---|---|
| P en écart | ni retrait, ni banc ; question |
| Place sous le seuil après le retrait | banc non lancé ; extinction ; question |
| Paquet demandé hors du verrou | le verrou n'est pas retouché à la main ; packaging et fermeture à refaire, question |
| UD-10 ou UD-11 en écart | différences au journal, question avant l'envoi 2 |
| UD-12 en zstd | question avant l'envoi 2 : deux voies, `rules` ou le scanner |
| UD-13 en écart | comparaison de `web/dist` et de la version de Go ; question |
| Témoin réseau joint | la tâche s'arrête d'elle-même ; étiquette et politique à relire |

Aucune relance du banc sans nouvelle question.

## Ce que le banc ne dira pas

Ni la résolution des bundles, ni Chains, ni la porte. Un seul build : la répétition vient à l'envoi 2.

## Accord reçu

« P et banc de D », réponse « 1 » du 2026-12-28T16:23:26Z. Portée et essais à blanc : [prédictions de P](u24-p-predictions.md), sections « Accord demandé » et « Accord reçu ». Les étapes `retrait` et `banc` sont écrites ; ni l'une ni l'autre n'est lancée avant la fin de P à 0 écart.

## Résultat du retrait et du banc (28/12/2026)

**UD-6 à UD-17 tenues, 0 écart.** Le verrou noble n'est plus un simple candidat : le premier `sbuild` sur ce chroot l'a confirmé.

**Retrait** ([journal](u24-d-retrait.log), fini à 17:08:00Z) : douze objets archivés (`16/u24-r13-b-archives`) puis supprimés, aucun autre run ni volume disparu, `c04cb4ae…` toujours servie avec ses deux enveloppes. Place : 6 070 puis 7 485 Mio, soit **1 415 Mio rendus** (calcul : 1 413).

**Banc** ([journal](u24-d-banc.log), de 17:08:09Z à 17:15:27Z, 438 s) :

| Critère | Mesuré |
|---|---|
| UD-7 garde de place | 17 % resteraient, seuil 15 % |
| UD-9 chroot dans l'image | `3ec94193…`, celui de B et de l'essai local |
| UD-9 construction | sous Kata, `sbuild` rc 0 en 328 s (Debian 12 : 278 s) ; quatre témoins réseau en échec ; 0 ligne apt en http(s) |
| UD-10 `Installed-Build-Depends` | 150, aucune différence avec le verrou |
| UD-11 installés au build | 34, aucune différence ; aucun `pseudo` |
| UD-12 compression | `.tar.xz` |
| UD-13 binaire | `ce1a6502…`, celui de Debian 13 et de Debian 12 |
| UD-14 deb | `sample-app_1.0.0-4~ubuntu2404u1_amd64.deb`, quatre fichiers, `89aa7ad0…` |
| UD-15 **`D_ATTENDU`** | **`9a39e898b5dfe5b0cb1f28d2be348b57b613ad77358f420ddb7c7b3a4d0a2b0d`** |

- **Relevés** : `Build-Origin: Ubuntu` ; `Build-Tainted-By` : `merged-usr-via-aliased-dirs` et `usr-local-has-programs`, comme attendu.
- **Retrait des objets du banc** : deux pods et volume absents, relus. Aucun run apparu.
- **Place après le banc** : 5 986 Mio libres sur `sc-build` à 17:15:39Z, l'image du constructeur restant en cache.
- **Limites** : un seul build, donc pas encore de preuve de reproductibilité ; ni bundle résolu, ni Chains, ni porte. C'est l'objet de l'envoi 2.
- **Relecture** : ces résultats n'ont pas été relus.
