# Brique 16, Debian 12, jalon T : variantes bookworm de `prefetch-deb` et `construire-builder`, pipeline du constructeur (prédictions)

Écrit le 07/12/2026, à partir de 12:29:35Z, à sec, après « continue » du propriétaire. Ce mot ne vaut que la préparation. Lectures du dépôt et de l'hôte seulement : aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu l'approche avant l'écriture (quatre points, repris ci-dessous), puis ces prédictions après `d1e6eef0` : « Banc complet » validé ; T-3 borné à un segment joué hors réseau (il aurait joué une tâche privilégiée sur l'hôte), T-1 ancré sur les journaux de C2 et C3, T-2 jugé par plages, lecture des crochets de montage, lecture des issues. Retouches non relues. **Rien n'est lancé.** Les copies et le script s'écrivent après l'accord. Ils sont ensuite commités, relus par le conseiller, puis lancés.

## Ce que fait T

Le [dessin](d12-dessin.md) prévoit trois choses : deux copies de tâches, où seule la suite change ; leurs bundles sous l'étiquette `16-d12` ; la pipeline du constructeur bookworm. Les noms des tâches et de la pipeline sont gardés, la porte restant hors de cette brique. Depuis « Ajouter -security (Reco.) », les copies lisent aussi `bookworm-security`.

| Objet | Source (en service) | Copie |
|---|---|---|
| `prefetch-deb` | `auto-amorcage/taches/prefetch-deb.signee.yaml` (bundle `0af5fd86`) | `debian12/taches/prefetch-deb.signee.yaml` |
| `construire-builder` | `auto-amorcage/taches/construire-builder.signee.yaml` (bundle `4a50d537`) | `debian12/taches/construire-builder.signee.yaml` |
| pipeline `builder-sbuild` | `auto-amorcage/pipelines/builder-sbuild.signee.yaml` | `debian12/pipelines/builder-sbuild.signee.yaml` |

`construire-deb` n'est pas dans T : elle appartient au jalon D. Son diff reste de **2 lignes** (lignes 12 et 68). Voir la correction du dessin : elle ne lit aucun miroir.

## Disposition du miroir bookworm : un seul arbre

`construire-deb` lit les paquets de la fermeture sous `fermeture/miroir/<chemin>` (ligne 45). Les paquets de `-security` doivent donc vivre dans le même arbre que ceux de `main`. La variante de `prefetch-deb` écrit ainsi **un seul arbre** :

- `dists/bookworm/` et `dists/bookworm-security/`, chacun avec `InRelease`, `Packages.xz`, `Translation-en.xz` et leurs copies by-hash. Ces deux index sont listés dans chaque `InRelease`, lu le 07/12 ;
- `pool/main/` et `pool/updates/main/`. Ces chemins ne se recouvrent pas, d'où un seul arbre sans collision.

Côté constructeur, ce sont deux sources sur la même base, `main` d'abord, puis `bookworm-security` :

```
deb [check-valid-until=no] file://<chroot> bookworm main
deb [check-valid-until=no] file://<chroot> bookworm-security main
```

**L1b n'a pas mesuré cette disposition** : il avait deux dossiers distincts. Le choix d'apt pour les 8 versions égales est attendu identique (il dépend de l'ordre des sources, pas des dossiers), mais il n'est pas mesuré. La mesure est refaite à l'étape `sec` (T-4). Tant qu'elle n'est pas faite, la liste `66cb6aec…` n'est **pas acquise pour B**.

**Lecture locale des crochets** (07/12, couche `999a0ae4`, `usr/share/mmdebstrap/hooks/file-mirror-automount/setup00.sh`, lignes 12 à 15) : les chemins `file:` des sources passent par `sort -u` avant d'être montés. Deux sources sur le même chemin donnent donc **un seul** montage, en lecture seule. `customize00.sh` démonte ensuite la liste qu'il a écrite (lignes 26 à 32). Ce point n'est que lu : la simulation ne joue aucun crochet, et seul le banc l'exerce (T-13).

**Écarté** : deux arbres distincts, comme en L1b. `construire-deb` ne trouverait pas les paquets de `-security` de la fermeture sans un changement de sa ligne 45, hors de ses 2 lignes.

## Diffs rechiffrés (estimation, par lecture)

Ces comptes viennent de l'énumération des passages à changer, lus dans les sources. **C'est une estimation.** Le compte réel se mesurera au rendu, par un diff normalisé comme en C2-2 (T-2).

### `prefetch-deb` : environ 25 lignes, image inchangée (graine `627a3614`)

| Lignes de la source | Changement |
|---|---|
| 8 à 14 | deux paramètres de plus, `instantane-securite` et `inrelease-securite` (4 lignes) |
| 15 à 22 | second résultat `INSTANTANE_SECURITE_ARTIFACT_INPUTS`, même forme que le premier (7 lignes). Chains inscrit les résultats `*ARTIFACT_INPUTS` dans la provenance ; la porte ne lit pas `INSTANTANE_ARTIFACT_INPUTS` (`porte.rego`, lignes 123, 124, 186 et 187) |
| 37 à 43 | deux variables d'environnement (4 lignes) |
| 53 à 55 | contrôle de forme du second instantané (`http://snapshot.debian.org/archive/debian-security/<date>`) et du second sha256 (2 ou 3 lignes) |
| 60 à 66 | `tele` choisit sa base selon le chemin : `dists/bookworm-security/` et `pool/updates/`, sur l'instantané de `-security` ; le reste sur celui de `main` (1 ou 2 lignes) |
| 69 à 77 | `trixie` devient `bookworm` (lignes 69, 71, 73, 74 et 75, les 6 lignes du premier chiffrage, 88 comprise) ; même boucle pour `bookworm-security` avec le second `InRelease` (environ 5 lignes) |
| 82 | chemins admis : `pool/main/*.deb` ou `pool/updates/main/*.deb` (1 ligne) |
| 88 | second résultat écrit (1 ligne) |

### `construire-builder` : environ 45 lignes, image inchangée (graine)

| Lignes de la source | Changement |
|---|---|
| 8 à 22 | cinq paramètres de plus : instantanés et `InRelease` de `main` et de `-security` pour le chroot, liste du chroot (10 lignes) |
| 27 à 41 | cinq variables d'environnement (10 lignes) |
| 56 à 58 | nouveau workspace `chroot`, en lecture seule, contrôlé comme `entrees` (2 lignes) |
| 76 à 89 | revérification du second arbre : deux `InRelease`, quatre index et leurs copies by-hash, 141 paquets (environ 12 lignes, copiées des lignes 77 à 89) |
| 112 à 124 | `mm` lit la suite, les sources, le crochet de `sources.list` et le crochet `rmdir` dans des variables. Pour `racine`, ces variables redonnent **à l'octet** les chaînes actuelles (suite `trixie`, `$src`, `echo '$finale'`, `rmdir -p '${e#/}'`). Elles sont réaffectées avant `mm chroot` : suite `bookworm`, deux sources, `sources.list` final à deux lignes (instantanés de `main` et de `-security`), `rmdir -p` du chemin du workspace `chroot` (environ 8 lignes) |
| 133 et 134 | réaffectation des variables de `mm` juste avant `mm chroot buildd` (ligne 134). **Précisé à l'écriture des copies, avant tout lancement** : la ligne 134 était décrite dans la ligne « 112 à 124 » de cette table (« réaffectées avant `mm chroot` ») mais hors de sa plage |
| 147 et 148 | `opt/sbuild/bookworm-amd64.tar` (2 lignes) |

Les lignes 135 à 143 sont gardées : l'ajout de Go amont reste, Go 1.23.5 de bookworm étant trop ancien (relevé de bookworm, R1 à R12).

### Pipeline `builder-sbuild` (copie, étiquette `16-d12`)

- La tâche `prefetch` (trixie, bundle `0af5fd86`) est **inchangée** : elle sert la racine, avec la même liste de 199 paquets et le même `InRelease`.
- Une tâche `prefetch-chroot` est ajoutée, sur le bundle `prefetch-deb` de T. Elle reçoit les deux instantanés, les deux `InRelease` (`77737fa4…` et `ae07932d…`) et les 141 lignes de [`chroot-bookworm.txt`](../debian12/chroot-bookworm.txt) (colonnes 4 à 6). Son workspace est `sortie`, sous-chemin `bookworm`.
- `construire` passe sur le bundle `construire-builder` de T, avec les cinq paramètres de plus et le workspace `chroot` (sous-chemin `bookworm/miroir`).
- `publier` vise `builds/builders/sbuild-debian12`.
- Volume : miroir trixie (133 Mo), arbre bookworm (107 Mo), archive Go et `image.tar` (985 Mo pour trixie) font environ 1,3 Go. C'est sous les 2 Gi du gabarit employé par les pipelines de la 07d (**extrapolation**, pour la taille de l'image bookworm).

## Étapes prévues (script `d12-t.sh`, écrit après l'accord)

Le modèle est V, et non C2. C2 ne changeait que l'image, et ses pods étaient courts. T change les scripts. V avait joué les scripts entiers dans des pods nus, sans TaskRun : Chains ne signe rien.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : rendu des trois copies, contrôles, nouvelle mesure de `--print-uris` sur un arbre unique, témoin dans un Zot jetable | aucun (préparation) |
| `banc` | cluster, `builds` : PVC et pods nus, comme V, avec le **script entier** de chaque copie ; tout retiré à la fin | **envoi 1** |
| `signer` | hôte : `tkn task sign` (×2), puis `tkn pipeline sign` après la poussée des tâches | **envoi 2** |
| `bundles` | vrai Zot, étiquette `16-d12`, compte `poc-ecriture` ; l'étiquette `16` n'est jamais déplacée | **envoi 2** |

## Prédictions

### `sec` (hôte seul)

| N° | Prédiction |
|---|---|
| T-1 | Sources ancrées hors d'elles-mêmes : les deux tâches signées en service, repoussées dans le Zot jetable sous `TZ=Europe/Paris`, donnent les digests du journal de C2 (`c2-taches-bundles.log`, lignes 79 et 82 : `0af5fd86…`, `4a50d537…`), et la pipeline celui de C3 (`c3-pipelines-bundles.log`, ligne 99 : `4e91e6d9…`). Les signatures sont acceptées par la clé publique |
| T-2 | Diff normalisé (JSON, annotation de signature exceptée) : il ne porte que sur `params`, `results`, `env`, `workspaces` (pour `construire-builder`) et le `script` de l'unique étape ; l'image est inchangée. **Dans le script, toute ligne hors des plages énumérées ci-dessus est identique à la source**, par un diff de lignes : les plages touchées sont relevées et doivent toutes tomber dans la table. Les comptes sont comparés à l'estimation (environ 25 et 45), sans être jugés |
| T-3 | `construire-builder` : les arguments de `mm racine` sont égaux à l'octet à ceux de la source. Seul le segment des lignes 111 à 134 (lignes correspondantes de la copie) est extrait de chaque script et joué, avec un faux `mmdebstrap` qui imprime ses arguments. Le jeu se fait dans l'espace `unshare -n -m` et la racine de la graine de L1b : pas de réseau, pas de témoins TCP, pas d'`apt-get install`, rien sous `/w` de l'hôte. **Le script entier n'est jamais joué sur l'hôte.** Attendu : 0 différence pour `racine` ; pour `chroot`, seules la suite, les sources et les deux crochets diffèrent |
| T-4 | **Nouvelle mesure sur un arbre unique** : la simulation (lignes `Inst`) et le geste 5 de L1b sont rejoués sur un seul miroir local, avec `dists/bookworm` et `dists/bookworm-security`, deux sources sur la même base et le même ordre. Simulation : mêmes 141 triplets qu'en L1b. apt nomme `main` pour les 8 versions égales : la liste reste `66cb6aec…`. **Autre issue, écrite d'avance** : apt nomme `-security` pour certaines. La liste est alors réécrite selon apt (`e5c1ed86…` si c'est le cas des 8), et T s'arrête avant le banc pour la consigner |
| T-5 | Le Zot jetable est effacé à la fin ; rien n'est écrit hors du dossier de travail de T, du journal et des copies |
| T-6 | Les deux copies ne contiennent ni `trixie` dans les passages du chroot, ni de nom de VM, ni d'adresse IP nouvelle. Les adresses des témoins TCP de la source (ligne 71) sont gardées telles quelles |

### `banc` (cluster, envoi 1)

Les pods nus suivent la forme de V : `essai-d12-prefetch` (trixie, bundle en service), `essai-d12-prefetch-chroot` (copie), `essai-d12-preparer` (archive Go), puis `essai-d12-construire` (copie, Kata, privilégié, 2 vCPU, 6 Gi, tmpfs de 4 Gi). Le PVC `essai-d12-t` fait 2 Gi.

| N° | Prédiction | Confiance |
|---|---|---|
| T-7 | Pods admis et placés sur la zone `build` : runc pour les deux prefetch et preparer, Kata pour la construction | moyenne (forme admise pour V le 05/12) |
| T-8 | `prefetch` trixie : 199 paquets, 133 065 812 octets, code 0, comme V | haute |
| T-9 | `prefetch-chroot` : deux `InRelease` aux sha256 attendus, 4 index, **141 paquets, 107 382 124 octets**, dont 18 sous `pool/updates/main/` ; code 0. Sortie vers `snapshot.debian.org` en HTTP, sur le **chemin neuf `/archive/debian-security/`**, par la politique `prefetch-deb-sortie` en service, sans la modifier | moyenne (la politique de sortie n'a été lue que dans le dépôt ; elle n'a pas de règle de chemin) |
| T-10 | `construire` : quatre témoins réseau en échec ; trois workspaces refusent l'écriture ; les deux arbres et l'archive Go sont revérifiés | haute |
| T-11 | **Couche racine : `999a0ae4…`**, 287 874 560 octets. C'est le témoin de non-régression : les arguments de `mm racine` sont inchangés (T-3) | moyenne |
| T-12 | Chroot bookworm : mmdebstrap code 0. Les paquets `install ok installed` du chroot bâti sont **égaux** aux 141 triplets de la liste (différence symétrique nulle). C'est le premier vrai contrôle de L1 et de L1b, y compris `usrmerge` et les 18 paquets de `-security`. Le contrôle se lit dans l'archive intérieure, par un second `exec` comme le relevé des membres de V | moyenne |
| T-13 | `etc/apt/sources.list` du chroot : deux lignes, les instantanés de `main` et de `-security` ; aucun point de montage du miroir n'est laissé (le crochet `rmdir` ne produit pas de `W:`) | moyenne |
| T-14 | Couche du chroot et manifeste : **non prédits** (première construction). Taille de la couche du chroot du même ordre que celle de trixie, 696 924 160 octets (**extrapolation**). Pic du tmpfs sous 4 Gi (395 Mo pour R) | basse pour la taille |
| T-15 | Sorties des pods consultables dans Grafana (Loki, étiquettes `espace="builds"` et `pod`), relevées par compte | moyenne |
| T-16 | Aucun TaskRun, aucun PipelineRun, aucune signature, aucune écriture dans Zot ; pods et PVC retirés à la fin, même en cas d'échec | haute |
| T-17 | Durée, hors tirage des images : moins de 15 min (V : 8 min 23 s, prefetch compris) | moyenne |

### Lecture prévue des issues du banc (écrite avant le lancement, comme V)

| Issue | Lecture |
|---|---|
| T-9 à T-13 tenues | les copies et la méthode de L1 et L1b tiennent : la signature (envoi 2) peut suivre |
| écart sur T-11 (couche racine différente de `999a0ae4`) | **la copie est en cause** (crochets ou arguments de `mm racine`), puisque T-3 a comparé les arguments ; corrigeable avant toute signature, nouveau passage du banc |
| écart sur T-12 (chroot différent de la liste) | **la méthode de L1 est en cause** (simulation de mmdebstrap contre installation réelle, ou choix d'apt à deux sources) : décision du propriétaire avant toute signature |
| arrêt du script avant `mm` | la copie est en cause (revérification ou workspaces) ; corrigeable, nouveau passage |
| échec de `prefetch-chroot` | sortie réseau ou instantané : lecture de la politique en service, sans la modifier ; décision du propriétaire si elle bloque `debian-security` |

Ce banc rejoue le script entier de `construire-builder` : **il fait presque B**, sans Chains ni Zot. Le digest qu'il produit prédit celui de B, au bit près si la construction est reproductible comme pour trixie (V9, R).

### `signer` et `bundles` (envoi 2, prédictions écrites avant la seconde question)

Comme C2-14 à C2-18 et C3 : signatures neuves, refus d'une copie altérée, contenu signé égal au rendu, deux poussées dans le Zot jetable au même digest, puis le vrai Zot sous `16-d12`. Ces digests ne sont pas calculables avant la signature.

**Additif du 07/12** : les prédictions de l'envoi 2 sont écrites dans [`d12-t2-predictions.md`](d12-t2-predictions.md).

## Variantes de l'envoi 1 (pour la question)

Les chiffres de T-9 et T-12 valent **sous réserve de T-4** : si apt nomme `-security` pour une version égale dans l'arbre unique, la liste est réécrite et T s'arrête avant le banc pour la consigner. Le choix ci-dessous n'en dépend pas.

| Variante | Effet | Prix |
|---|---|---|
| **Banc complet** | scripts entiers, comme V : T-7 à T-17 ; contrôle du chroot (T-12) avant toute signature | environ 15 min de cluster ; une sortie vers `snapshot.debian.org` (`debian` et `debian-security`, 340 paquets, environ 240 Mo) ; un pod Kata privilégié |
| Pods courts | comme C2 : `id`, outils présents, aucun téléchargement | le script neuf n'est pas joué avant la signature ; un défaut de `construire-builder` ne se verrait qu'à B, après signature et écriture dans Zot, et coûterait une nouvelle signature |
| Pas maintenant | `sec` seul | T s'arrête après la nouvelle mesure de T-4 |

**Portée demandée pour l'envoi 1** :

- dans `builds` : le PVC `essai-d12-t` (2 Gi) et les quatre pods nus, tous retirés à la fin ;
- la sortie des deux pods de prefetch vers `snapshot.debian.org` en HTTP, chemins `/archive/debian/` et `/archive/debian-security/`, par la politique en service, sans la modifier, et sa lecture en service (`kubectl get`) avant le banc ;
- les tirages, par les nœuds, depuis le vrai Zot et par digest : la graine, `outils-horodatage` et l'archive Go ;
- la lecture de Loki par Grafana (comptes seulement).

**Non couverts** : signature, écriture dans Zot, TaskRun, PipelineRun, changement de politique ou de configuration du cluster, action sur une VM (ssh compris), installation, `taches.yml`.

## Limites

- Le banc joue les scripts hors de Tekton. Les variables de Tekton sont remplacées par les chemins que Tekton donne, comme en V.
- La porte ne distingue pas la suite (limite du dessin). Une tâche bookworm admise par sa liste l'est au même titre qu'une tâche trixie.
- L'effet des pipelines de même nom sur les lecteurs de la 20 n'est pas lu (dessin).
- `-updates` de bookworm reste hors des miroirs.

## Accord de l'envoi 1 et écriture

« **Banc complet (Reco.)** », à 2026-12-07T12:35:18Z (question à 12:33:34Z, heures lues dans le journal de la session). Portée : celle de la section des variantes.

Écrits après l'accord :

- les copies [`debian12/taches/prefetch-deb.yaml`](../debian12/taches/prefetch-deb.yaml) et [`debian12/taches/construire-builder.yaml`](../debian12/taches/construire-builder.yaml), non signées. Elles sont produites par des remplacements contrôlés sur les fichiers signés en service, annotation de signature retirée. Diff des scripts mesuré à l'écriture : 32 lignes pour `prefetch-deb` et 38 pour `construire-builder` (sorties de `diff`, `<` et `>` comptés). Ce n'est pas encore le compte de T-2 ;
- le script [`d12-t.sh`](../d12-t.sh), avec les étapes `sec` et `banc`. Les plages de T-2 y sont celles de la table, lignes 133 et 134 comprises.

À l'écriture, la ligne neuve `suite=trixie; sources=("$src")` (affectation de la racine) contient `trixie`. T-6 l'admet nommément, et seule elle.

Relecture du conseiller après `3cb53cdf` : les copies tiennent à la lecture. Deux retouches bloquantes dans `sec` :

- un commentaire neuf de la copie contenait « trixie » et aurait fait tomber T-6 ; il est reformulé (« de la tâche en service ») ;
- T-2 était affiché sans être jugé : trois `mesure` sont ajoutées (chemins JSON attendus, image égale, 0 bloc hors des plages).

Deux autres retouches :

- T-5 est mesuré (fichiers écrits sous `16/` hors de `16/t`, chemins nouveaux du dépôt) ;
- le marqueur `sec-ok` porte les sha256 des deux copies, et `banc` les compare. Un `rm` sur variable est remplacé par `find <chemin littéral> -delete`.

Le précédent du sous-chemin est lu : `prefetch-deb`, non root, tourne déjà sur `subPath: fermeture` (`prefetch-deb-sample-app.signee.yaml`, ligne 193, jouée par C6). Retouches non relues.

`sec` est lancé sous l'accord permanent du 18/11 (hôte seul, Zot jetable), `banc` sous « Banc complet (Reco.) ». **T-17 est la prédiction fragile** (deux prefetch, attentes de Loki) : un dépassement des 900 s sera un écart de durée, et la borne ne sera pas retouchée après coup.

## Étape `sec` (2026-12-07T12:48:39Z à 12:48:50Z) : 0 écart

Journal : [`d12-t-sec.log`](d12-t-sec.log).

- **T-1** : les trois fichiers en service sont signés. Repoussés dans le Zot jetable, ils redonnent les digests de C2 et C3 (`0af5fd86…`, `4a50d537…`, `4e91e6d9…`).
- **T-2** : seuls les chemins JSON prévus changent, et l'image est égale.
  - Dans les scripts, aucun bloc n'est hors des plages.
  - `prefetch-deb` : 11 lignes de la source touchées, 21 lignes de la copie.
  - `construire-builder` : 5 lignes de la source touchées, 33 lignes de la copie, dont 28 insérées.
  - Les estimations (environ 25 et 45 lignes) comptaient autrement ; elles ne sont pas jugées.
- **T-3** : les arguments de `mm racine` sont égaux à l'octet (15 arguments). Pour `mm chroot`, il y a exactement 9 lignes différentes : la suite, une source contre deux, le crochet final et le crochet `rmdir`.
- **T-4** : sur l'arbre unique, la simulation donne les 141 mêmes triplets. apt nomme `main` pour les 8 versions égales, et la liste reste `66cb6aec…`.
- **T-5 et T-6** : rien n'est écrit ailleurs. Seule la ligne neuve `suite=trixie; sources=("$src")` contient `trixie`.

## Banc (2026-12-07T12:49:02Z à 12:55:58Z, 414 s) : 1 écart, de mesure

Journal : [`d12-t-banc.log`](d12-t-banc.log). Le banc a tourné sur `a3fc8c6c`. 12:55:58Z est l'heure du retrait. Le journal n'a pas de ligne `# fin` : le test final du script sort avant (code 1, à cause de l'écart de T-13). Les copies jouées sont celles qu'a jugées `sec` : les sha256 du marqueur sont égaux.

| N° | Résultat | Mesure |
|---|---|---|
| T-7 | **tenue** | quatre formes admises (dry-run serveur) ; pods sur `sc-build`, runc pour les prefetch et preparer, Kata pour la construction |
| T-8 | **tenue** | prefetch trixie : 199 paquets, 133 065 812 octets, en 175 s (ligne `miroir :` du journal) ; `prefetch-chroot` : 19 s |
| T-9 | **tenue** | `prefetch-chroot` : 141 paquets, 107 382 124 octets, 4 index ; 123 `.deb` sous `pool/main`, 18 sous `pool/updates` ; deux résultats d'instantané. Sortie vers `/archive/debian-security/` admise par la politique en service, lue sans modification (sélecteur `tekton.dev/task: prefetch-deb`) |
| T-10 | **tenue** | 4 témoins réseau en échec ; les deux arbres et l'archive Go sont revérifiés (`miroir du chroot revérifié : …, 4 index, 141 paquets`) |
| T-11 | **tenue** | couche racine `999a0ae4…`, 287 874 560 octets : non-régression de la racine |
| T-12 | **tenue** | mmdebstrap chroot, code 0. Les **141** paquets `install ok installed` du chroot bâti sont **égaux** aux 141 triplets de la liste (différence symétrique nulle). C'est le premier contrôle réel de **l'ensemble installé** prédit par L1 et L1b, `usrmerge` et les 18 paquets de `-security` compris. Pour les 8 versions égales, l'installation hors ligne a réussi avec les chemins de la liste. C'est cohérent avec le choix d'apt mesuré par `--print-uris`, mais **cela ne l'établit pas** : à version égale, apt peut se replier sur l'autre source, et ce repli n'est pas exclu. L'arbre unique servait les deux chemins |
| T-13 | **tenue sur le fond, écart de mesure** | `sources.list` du chroot : les deux lignes attendues. Un seul montage (`bind-mounting /workspace/chroot/` une fois pour deux sources), ce qui confirme la lecture de `setup00.sh`. **0 ligne `W:` émise.** Le script a compté 2 lignes : son motif prend aussi les lignes `I: running --customize-hook`, qui citent le texte de l'`echo`. Le même motif compte 2 lignes dans les journaux de V et de R. L'écart reste au journal ; la prédiction n'est pas corrigée |
| T-14 | relevé | chroot sans Go : `233a2b4f…`, 439 498 240 octets. Avec Go 1.26.11 : `a63a4833…`, 684 625 920 octets. Couche du chroot : `1690067a…`, 684 636 160 octets, du même ordre que celle de trixie (696 924 160), comme l'extrapolation l'attendait. `image.tar` : 972 523 520 octets. Pic du tmpfs : 395 Mo. **Manifeste : `sha256:5b257f00…`** |
| T-15 | **tenue** | au moins une ligne dans Loki pour chacun des quatre pods |
| T-16 | **tenue** | aucun TaskRun ni PipelineRun ; pods et PVC retirés |
| T-17 | **tenue** | 414 s |

**Lecture** (table écrite avant le lancement) : T-9 à T-13 tiennent, donc les copies et la méthode de L1 et L1b tiennent. La signature (envoi 2) peut suivre. Le manifeste `5b257f00…` prédit celui de B si la construction est reproductible, comme pour trixie : c'est une **prédiction pour B, pas une mesure**.

**Relectures** : le script a été relu après `3cb53cdf`. Les retouches d'`ab068803` n'ont pas été relues avant le lancement, et cette consignation n'est pas relue.

**À relire avant poussée** : `d12-t-banc.log` contient les adresses des témoins TCP (déjà dans la tâche en service), le nom du nœud et un résumé de la politique de sortie lue en service.

**Écart de la session** : après le commit `f9f23f2c`, j'ai lancé un `kubectl get pods,pvc -n builds -l essai=d12-t` de contrôle, hors script et absent de toute liste montrée au propriétaire. C'était une lecture seule ; la sortie était vide (rien ne reste). Elle double T-16.

**Relecture** : le conseiller a relu après `f9f23f2c`. La lecture du banc tient, rien n'est à rejouer. Quatre retouches de consignation sont faites ici : cet écart, les durées lues dans le journal, la portée de T-12 et le dessin (apt 2.6.2). Elles ne sont pas relues.

**Pour les prédictions de l'envoi 2** : le banc n'a pas exercé Tekton lui-même. Les paramètres neufs, le second résultat et le workspace `chroot` n'ont été ni validés ni substitués par Tekton, puisque le banc posait les variables à la main. Les prédictions de l'envoi 2 devront donc couvrir :

- un dry-run serveur des deux tâches et de la pipeline, ou, à défaut, la limite « premier jugement à B, après signature » ;
- des paramètres de la pipeline égaux aux sources du banc ;
- un contenu signé égal aux copies dont le journal du banc porte les sha256 ;
- les digests attendus lus dans les fichiers ;
- dans les scripts suivants, le motif `^ *W:` pour T-13.
