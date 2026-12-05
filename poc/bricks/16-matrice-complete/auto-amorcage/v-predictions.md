# Auto-amorçage, V : viabilité de la graine (prédictions)

Écrit le 05/12/2026, à partir de 2026-12-05T20:29:01Z, après le « continue » du propriétaire (2026-12-05T20:20:13Z, heure lue dans le journal de la session). **Préparation à sec** : lectures locales seulement (dépôt, graine gardée par G1, cache OCI de l'hôte). Aucune requête, ni Zot, ni pod, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture** : il a demandé d'archiver les lectures, de jouer le script de la tâche en entier, avec un volume partagé, et de poser V0 comme une variante de la question. **Retouché** après sa relecture (après `987d650b`, avant la question) : déclencheur de V0 défini, arrêt fermé, configuration des images lue, liste de ce qui peut séparer V de la référence complétée. Le script s'écrit après l'accord, se commite, est relu, puis se lance. Estimation et jalons : [`estimation.md`](estimation.md).

## Ce que V doit dire

Critère fixé à E0 : la tâche `construire-builder` de la 07d, rejouée **avec la graine `627a3614` pour image** à la place de l'amorce, sur les mêmes entrées, produit le manifeste `627a3614`. À défaut, les couches sont comparées une à une. V ne signe rien, n'écrit rien dans Zot et ne touche pas aux 06, 07d, 08 et 09.

## Lectures locales (avant les prédictions)

Scripts [`v-lectures.sh`](v-lectures.sh) (journal [`v-lectures.log`](v-lectures.log), 2026-12-05T20:27:27Z), [`v-lectures-2.sh`](v-lectures-2.sh) (journal [`v-lectures-2.log`](v-lectures-2.log), 20:28:01Z) et [`v-lectures-3.sh`](v-lectures-3.sh) (journal [`v-lectures-3.log`](v-lectures-3.log), 20:33:06Z). Le code de mmdebstrap n'est pas recopié : seuls des numéros de ligne sont relevés.

| Lecture | Graine | Amorce | Portée pour V |
|---|---|---|---|
| Les 20 paquets que la tâche installe hors ligne (paramètre `amorce` de la pipeline signée de la 07d, dont mmdebstrap 1.5.7-1+deb13u1) | **20 sur 20 déjà installés, à version égale** | aucun installé | l'`apt-get install` ne devrait rien installer |
| `gpg` | **présent** | absent | la ligne « W: gpg --version failed: cannot infer signed-by value » du rejeu (ligne 6435 de mmdebstrap) doit disparaître |
| Valeur `signed-by` inférée | | | elle s'ajoute aux seules URI nues et sources devinées (lignes 5359 à 5442 et 6583). La source de la tâche est une ligne `deb …` entière, prise telle quelle (ligne 6560). `sources.list` est ensuite réécrit par un crochet. **Elle ne peut pas atteindre le contenu produit** |
| `etc/apt/trusted.gpg.d/`, `usr/share/keyrings/` | égaux, au sha256 près | égaux | les trousseaux de l'hôte que mmdebstrap passe à apt (lignes 3112 et 3113) sont les mêmes |
| `etc/apt/apt.conf.d/docker-*` (4 fichiers), `etc/dpkg/dpkg.cfg.d/docker*` (2 fichiers) | absents | présents | mmdebstrap pose `Dir` et `DPkg::Chroot-Directory` sur le chroot (lignes 3106 et 3107) et passe sa configuration par `APT_CONFIG` (ligne 3365) : la configuration d'apt et de dpkg de l'image hôte **n'est pas lue** pour bâtir le chroot. Ces fichiers n'ont agi dans l'amorce que sur l'installation hors ligne de mmdebstrap |
| `sources.list` / `debian.sources` | `sources.list` (instantané) | `debian.sources` | non lus (aucune liste d'apt ; mmdebstrap prend sa source en argument) |
| python3, xz | présents | absents (python3 arrive avec les 20 paquets) | outils du relevé des couches, après le script |
| Configuration OCI : `Env` | `PATH=/usr/sbin:/usr/bin:/sbin:/bin`, `HOME=/w/home` | `PATH` avec `/usr/local/sbin` et `/usr/local/bin` en tête, pas de `HOME` | le pod hérite de l'`Env` de l'image ; mmdebstrap conserve `PATH` pour les commandes du chroot (son aide le dit). `/usr/local` du chroot est vide pendant la construction : effet non attendu, **non mesuré** |
| `User`, `WorkingDir` | non posés | non posés | égaux |

« La configuration d'apt et de dpkg de l'image hôte n'est pas lue » est **lu dans le code de mmdebstrap, non mesuré** (cela repose aussi sur le comportement d'apt).

Avec E0 (sept paquets communs de version différente, dont apt 3.0.3 contre 3.0.4 ; tar, dpkg, perl-base, coreutils et gzip égaux), au moins quatre choses peuvent encore séparer V de la référence ; la liste n'est pas fermée :

- **le binaire apt de l'hôte** : il résout, télécharge depuis `file://`, lance dpkg dans le chroot, et peut écrire des fichiers d'état dans le chroot (par exemple `var/lib/apt/extended_states`) ;
- **le chemin gpg de mmdebstrap, jamais joué** : la référence n'avait pas gpg. Dans la graine, mmdebstrap crée un dossier gpg temporaire sous `TMPDIR` et lance `gpg --check-trustdb` ; un échec de cette commande arrête mmdebstrap (lignes 6440 et 6441, lues dans le code) ;
- **l'`Env` de l'image** (`PATH`, `HOME`), hérité par le pod ;
- **les outils optionnels que mmdebstrap détecte sur l'hôte** parmi les 88 paquets que la graine a en plus de l'amorce : **non lus**, c'est une limite de ces lectures.

La confiance reste **moyenne**.

## Banc (prévu ; le script le reprendra après l'accord)

Pas de TaskRun ni de PipelineRun : Chains ne signe rien. Ce sont des pods nus dans `builds`, comme les pods d'essai de la 07d, mais avec **le script de chaque tâche en entier**, rendu avec les paramètres lus dans [`builder-sbuild.signee.yaml`](../../07d-deb-go126/builder/builder-sbuild.signee.yaml) (instantané, InRelease, liste, paquets de l'amorce, `SOURCE_DATE_EPOCH`, paquets inclus, référence et sha256 de l'archive Go). Seules les variables de Tekton sont remplacées, par les chemins que Tekton donne (`/workspace/entrees`, `/workspace/go`, `/workspace/sortie`), puisque `$e` entre dans `file://$e` et dans le crochet `rmdir -p`.

| Objet | Rôle | Forme |
|---|---|---|
| PVC `essai-aa-v`, 2Gi, RWO, classe par défaut | workspace partagé, comme le `volumeClaimTemplate` du PipelineRun | sous-dossiers `miroir/` et `go/` comme la pipeline |
| Pod `essai-aa-prefetch` | script de `prefetch-deb` (bundle `4dac0609`) **dans la graine** | runc, UID 65532, `restricted` ; étiquette `tekton.dev/task=prefetch-deb`, donc la seule sortie est la CiliumNetworkPolicy `prefetch-deb-sortie` (DNS, adresses publiques en 80) vers `snapshot.debian.org` ; écrit `miroir/` |
| Pod `essai-aa-preparer` | script de `preparer-builder` (bundle `b4635986`) dans **sa propre image** (`plateforme/outils-horodatage`, elle ne cite pas l'amorce) | runc, `restricted` ; lecture anonyme de l'archive Go dans Zot, par digest ; écrit `go/` |
| Pod `essai-aa-v` | script de `construire-builder` de la 07d (bundle `ee7e49ac`) **dans la graine** | Kata, privilégié, root, 2 vCPU et 6Gi, tmpfs `/w` de 4Gi, comme la tâche ; étiquette `tekton.dev/task=construire-builder`, donc `builder-sans-sortie` et les quatre témoins réseau ; `miroir/` et `go/` montés **en lecture seule**, comme la pipeline ; `sortie` sur un `emptyDir` (l'`image.tar` n'est pas gardé, il est écrit après le calcul du digest) |
| Pod `essai-aa-v0` (selon la variante) | même script, avec **l'amorce** pour image | même forme que `essai-aa-v`, même PVC : **pas de nouvelle requête externe** (le miroir est revérifié par sha256, il ne dépend pas de l'image qui l'a écrit) |

- Paramètres lus dans la pipeline signée par `yq` (le paramètre `amorce` est un scalaire replié sur plusieurs lignes), jamais par motif ni recopiés. Le pod ne pose ni `PATH` ni `HOME` : seul l'`env` de la tâche s'ajoute à l'`Env` de l'image, comme sous Tekton.
- Ordre : prefetch et preparer, puis `essai-aa-v`, puis `essai-aa-v0` selon la variante retenue.
- **Déclencheur de V0** (variante recommandée) : V0 est joué si `essai-aa-v` ne produit pas `627a3614`, soit par un digest différent, soit par un arrêt du script après la revérification du miroir (par exemple au chemin gpg de mmdebstrap).
- **Arrêt fermé** si prefetch ou preparer échoue : tout est retiré, rien n'est repris. Un prefetch dans l'amorce serait un autre pod et une autre requête externe, donc une autre question, à poser avant le 09/12. Les pods de construction gardent un conteneur en attente (`sleep`) ; le script y est joué par `kubectl exec`, sa sortie est **recopiée sur la sortie du conteneur** (`/proc/1/fd/1`) pour entrer dans Loki, comme celle des deux autres pods.
- Second `exec`, avant le retrait du pod : **relevé des membres de chaque couche** (nom, type, mode, propriétaire, taille, mtime, sha256), y compris l'archive intérieure `opt/sbuild/trixie-amd64.tar`, par le python3 de l'image. Le même relevé est fait sur l'hôte pour les couches de la graine (gardées par G1). Un écart se localise donc sans second passage et sans tirer l'amorce. Les relevés restent dans le cache de l'hôte, hors de git ; le journal en garde les comptes et les écarts.
- Fin : pods et PVC retirés, même en cas d'échec. Aucun objet ne reste dans le cluster.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| V1 | PVC lié ; les trois pods (quatre avec V0) sont admis et placés sur la zone `build`, runc pour prefetch et preparer, Kata pour la construction | moyenne (forme admise pour les pods d'essai de la 07d le 26/11 ; politiques non relues depuis le rejeu du 01/12) |
| V2 | `prefetch-deb` dans la graine : `apt-helper` (apt 3.0.3) télécharge l'InRelease au sha256 attendu, les 2 index et les **199 paquets**, environ 133 Mo, tous à sha256 et taille égaux ; code 0 | moyenne (sortie vers `snapshot.debian.org` non relue depuis le rejeu du 01/12) |
| V3 | `preparer-builder` écrit l'archive Go au sha256 `9849f4e0…` (fixé par la pipeline) ; code 0 | haute (image et tâche inchangées ; Zot a répondu à G1) |
| V4 | Dans `essai-aa-v` : les quatre témoins réseau échouent, le miroir est revérifié (InRelease, 2 index, 199 paquets), l'archive Go aussi, et `entrees` et `go` refusent l'écriture | haute |
| V5 | `apt-get install` hors ligne des 20 paquets : code 0, **0 paquet nouvellement installé, 0 mis à jour** ; mmdebstrap 1.5.7 | haute (20 sur 20 déjà installés à version égale) |
| V6 | mmdebstrap racine et chroot : code 0 ; **la ligne « W: gpg --version failed » disparaît** | moyenne (chemin gpg jamais joué : un échec de `gpg --check-trustdb` arrêterait mmdebstrap) |
| V7 | Couche racine : sha256 `999a0ae4…`, 287 874 560 octets | moyenne |
| V8 | Chroot sans Go : `aec1c7a9…` ; chroot avec Go : `6e91a3c7…` ; couche du chroot : `afb00709…`, 696 924 160 octets | moyenne |
| V9 | **Manifeste : `627a3614`. Critère tenu** | moyenne (apt de l'hôte de version différente, effet non mesuré) |
| V10 | Relevé des membres : égal à celui des couches de la graine. S'il ne l'est pas, l'écart porte sur des fichiers d'état écrits par apt dans le chroot, pas sur le contenu des paquets | basse pour la localisation, si écart |
| V11 | V0, s'il est joué : manifeste `627a3614` | haute (même tâche, même amorce : `627a3614` obtenu au rejeu du 01/12, comme deux fois en S4a pour la racine) |
| V12 | Sorties des pods consultables dans Grafana (Loki, étiquettes `espace="builds"` et `pod`) : au moins une ligne par pod, relevée par compte | moyenne (le sélecteur `job=~` ne voit pas ces pods, lu à la 17) |
| V13 | Aucun TaskRun, aucun PipelineRun, aucune signature, aucune écriture dans Zot ; pods et PVC retirés à la fin | haute |
| V14 | Durée du passage, hors tirage des images : moins de 15 min (au rejeu du 01/12, `construire` a pris 2 min 12 s et la pipeline 3 min 13 s) | moyenne (tirage de la graine, 985 Mo, et de l'amorce sur le nœud Kata non mesuré) |

## Lecture prévue des issues

| V | V0 | Lecture |
|---|---|---|
| `627a3614` | non joué, ou `627a3614` | **critère tenu** : la graine rebâtit l'image au bit près. Le banc est validé du même coup, puisque l'issue égale ne peut venir que d'un banc fidèle |
| autre | `627a3614` | le banc reproduit la tâche ; **la graine diffère de l'amorce** dans ce qui atteint le contenu. Le relevé des membres localise l'écart. Cela ouvre la branche d'échec de l'estimation (décision du propriétaire) |
| en échec (arrêt du script) | `627a3614` | le banc reproduit la tâche ; **la tâche ne tourne pas telle quelle dans la graine**. Branche d'échec de l'estimation où le script change et la tâche devient neuve (décision du propriétaire) |
| autre | autre | **le banc est infidèle** : V ne se lit pas. Le diagnostic porte sur le banc, pas sur la graine |
| autre | non joué | on ne peut pas dire si l'écart vient du banc ou de la graine. Le relevé des membres reste la seule piste. Après le 09/12, V0 n'est plus permis |
| `627a3614` | | si le relevé des membres diffère malgré tout (V10), c'est l'outil de relevé ou le transfert qui est en cause, pas l'image |

## Variantes, pour la question

| Variante | Effet |
|---|---|
| **V, puis V0 si écart (Reco.)**, relue par le conseiller après `987d650b`, avant la question | V0 n'est joué que si V ne donne pas `627a3614` (digest différent ou arrêt du script), dans le même passage et avant le 09/12. Si V est tenu, V0 n'apprend rien. S'il est joué, il coûte un pod de construction de plus, sans requête externe : environ 0,5 h au lieu de 1,5 h estimée |
| V et V0 toujours | V0 joué quoi qu'il arrive : témoin écrit même si V est tenu ; l'amorce est tirée une fois de plus |
| V seul | Pas de V0 : en cas d'écart, son absence est une **limite écrite** ; après le 09/12, elle ne pourra plus être levée |
| Pas maintenant | Rien n'est lancé. **Prix** : après le 09/12, V0 n'est plus permis ; le chantier attend |

**Portée de l'accord demandé** (une seule question) :
- dans `builds`, le PVC `essai-aa-v` (2Gi) et les pods `essai-aa-prefetch`, `essai-aa-preparer`, `essai-aa-v`, plus `essai-aa-v0` selon la variante ; tous retirés à la fin ;
- la sortie du pod de prefetch vers `snapshot.debian.org` (HTTP), par la CiliumNetworkPolicy en service, sans la modifier ;
- les tirages, par les nœuds, depuis le vrai Zot et par digest : la graine, l'image `outils-horodatage`, et l'amorce si V0 est joué ; la lecture anonyme de l'archive Go par le pod preparer ;
- la lecture de Loki par Grafana (comptes seulement).

Ne sont pas couverts : signature, écriture dans Zot, TaskRun, PipelineRun, changement de politique ou de configuration du cluster, action sur une VM (ssh compris), installation, modification des 06, 07d, 08 et 09.

## Réponse

« V, V0 si écart (Reco.) », à 2026-12-05T20:34:11Z (heure du résultat de la question dans le journal de la session). Portée : celle écrite ci-dessus, V0 seulement si `essai-aa-v` ne produit pas `627a3614`. Le script s'écrit maintenant, se commite, est relu par le conseiller, puis se lance.

## Banc retouché avant le passage

Après la relecture du conseiller (après `53d383ee`, avant le banc), le script garde en plus, hors git, les journaux complets de `/w` (`apt-amorce.log`, `mm-racine.log`, `mm-chroot.log`) et `var/lib/dpkg/status` de la racine et du chroot intérieur, comparé paquet par paquet à celui de la graine. Chaque fichier rapatrié est contrôlé par son sha256 et sa taille, calculés dans le pod. Le compte Loki d'un pod de construction est lu avant son retrait ; prefetch et preparer restent présents, terminés, jusqu'à la lecture du leur. V0 n'est joué que si V s'arrête ou diffère **après** la revérification du miroir, et jamais après le 09/12 (date UTC). V13 compte les TaskRuns et PipelineRuns du banc par leur nom, pas l'ensemble de `builds`.

## Passage 1 du banc et retouches (05/12/2026)

- **Passage 1** (2026-12-05T20:45:51Z, journal [`v-banc-banc-passage1.log`](v-banc-banc-passage1.log)) : arrêt à 20:45:52Z. Kyverno (politique `limites-obligatoires` de la 08c, en refus dans le cluster : la pose `h5_deny` de [`durcissement.sh`](../../08c-durcissement/durcissement.sh) passe les quatre règles du fichier, écrites en `Audit`, en `Deny`) a refusé `essai-aa-prefetch`, dont les conteneurs n'avaient pas de limites. **V1 n'a pas tenu** au premier passage, parce que la forme était sans limites. Rien n'a tourné : le PVC a été retiré et aucun objet ne reste.
- **Retouches, avant toute relance** :
  - les conteneurs de prefetch et preparer reçoivent les ressources que Tekton pose aux conteneurs sans ressources (`config-defaults`, [`tekton-defauts.yaml`](../../08c-durcissement/politiques/tekton-defauts.yaml) : 50m et 64Mi demandés, 1 CPU et 512Mi au plus), comme sous Tekton ;
  - après la relecture du conseiller (après `871187a1`), l'admission des quatre formes de pods (V0 compris) est vérifiée par `kubectl create --dry-run=server` **avant toute création**. Au premier refus, rien n'est créé ;
  - la sortie de la construction est montée sur le PVC, sous-chemin `image`, comme dans la pipeline (et non plus sur un `emptyDir` sous Kata, dont le support pour 985 Mo n'est pas mesuré) ; `image.tar` est effacé avant le retrait du pod ;
  - un mode `banc-reprises N` borne les reprises aux arrêts **avant le démarrage** du script de construction de `essai-aa-v` (refus d'admission à la création, pod non prêt). Chaque reprise rejoue le prefetch, et donc les requêtes vers `snapshot.debian.org`.

**Réponse sur la relance** : « Relancer, 2 reprises (Reco.) », à 2026-12-05T20:51:44Z (heure du résultat de la question dans le journal de la session). Lancement par `banc-reprises 2`.

## Résultats (écrits le 05/12/2026, à partir de 2026-12-05T21:01:02Z)

**Passage 2** (`banc-reprises 2`, aucune reprise utilisée), de 2026-12-05T20:51:56Z à 21:00:19Z, **0 écart**. Journal : [`v-banc-banc.log`](v-banc-banc.log) ; script [`v-banc.sh`](v-banc.sh) au commit `96dac8cf`. Le prefetch a pris 343 s pour 199 paquets (133 065 812 octets) ; le script de construction, de 20:58:01Z à 21:00:11Z.

| N° | Verdict | Mesure |
|---|---|---|
| V1 | **Tenue au passage 2** (non tenue au passage 1) | Admission des quatre formes par dry-run serveur ; PVC lié (`local-path`, 2Gi) ; prefetch et preparer en runc sur `sc-build`, construction sous Kata sur `sc-build` |
| V2 | **Tenue** | `prefetch-deb` dans la graine (en tête du journal : « uid=65532 … ; apt 3.0.3 (amd64) », l'apt de la graine) : code 0, 199 paquets, 133 065 812 octets en 343 s |
| V3 | **Tenue** | Archive Go `9849f4e0…` écrite dans `go/` |
| V4 | **Tenue** | 4 témoins réseau en échec ; miroir revérifié (InRelease, 2 index, 199 paquets) ; archive Go revérifiée ; `entrees` et `go` en lecture seule (contrôles du script passés) |
| V5 | **Tenue** | « 0 upgraded, 0 newly installed » ; mmdebstrap 1.5.7 |
| V6 | **Tenue** | mmdebstrap racine (26 s) et chroot (23 s) : code 0 ; aucune ligne « gpg --version failed ». **Le chemin gpg a été joué** : « finding correct signed-by value » une fois dans chacun des deux journaux de mmdebstrap, aucune ligne `E:` (journaux rapatriés dans `~/.cache/supply-chain-poc/16/auto-amorcage/v/essai-aa-v/`, hors git ; revérifiés par [`v-verif-gpg.sh`](v-verif-gpg.sh), journal [`v-verif-gpg.log`](v-verif-gpg.log), 21:03:16Z) |
| V7 | **Tenue** | Couche racine `999a0ae4…`, 287 874 560 octets |
| V8 | **Tenue** | Chroot sans Go `aec1c7a9…` ; avec Go `6e91a3c7…` (696 913 920 octets) ; couche du chroot `afb00709…`, 696 924 160 octets |
| V9 | **Tenue : critère tenu** | Manifeste **`627a3614`** |
| V10 | **Tenue** | Relevé : 41 286 membres, 0 ligne différente ; `dpkg/status` : racine 166 paquets, chroot intérieur 122, 0 différent ; fichiers rapatriés contrôlés par sha256 et taille |
| V11 | **Sans objet** | V0 non joué : V a produit `627a3614` (accord « V, V0 si écart ») |
| V12 | **Tenue** | Lignes dans Loki, lues par Grafana : au moins une pour `essai-aa-prefetch`, `essai-aa-preparer` et `essai-aa-v` (25 pour ce dernier, avant son retrait) |
| V13 | **Tenue** | Aucun TaskRun ni PipelineRun apparu pendant le banc ; rien signé, rien écrit dans Zot ; pods et PVC retirés (0 restant à 21:00:19Z) |
| V14 | **Tenue** | 8 min 23 s pour le passage 2. Le pod Kata était prêt en 6 s : tirage depuis Zot et cache du nœud ne sont pas distingués |

**Lecture** : **la graine `sbuild-debian13@627a3614` rebâtit l'image au bit près**, en jouant le script de `construire-builder` de la 07d en entier, mmdebstrap compris. La génération 1 est égale à la génération 0. Les différences relevées à E0 et en V entre la graine et l'amorce (sept paquets, dont apt 3.0.3 contre 3.0.4 ; gpg ; configuration docker ; `Env`) n'atteignent pas le contenu produit. Le banc est validé du même coup. **Le témoin V0 n'apprend plus rien** : la date du 09/12 ne pèse plus sur V.

**Limites.**
- **Pods nus, pas un TaskRun** : les scripts des tâches sont joués tels quels, rendus avec les paramètres de la pipeline signée, mais sans l'entrypoint de Tekton ni le résolveur de bundles. Les scripts sont lus dans les fichiers signés de git (`*.signee.yaml`), **pas dans les bundles de Zot** : leur égalité n'est pas revérifiée ici. La reconstruction signée sous Tekton est le jalon R.
- La graine venait de Zot ou du cache du nœud (non distingués), pas de la copie gardée par G1 : la restauration de la graine dans Zot n'est toujours pas essayée.
- Un seul passage réussi : la reproductibilité de la graine contre elle-même est une mesure, pas une série.
- La politique Kyverno `limites-obligatoires` refuse dans le cluster : c'est l'état posé par `h5_deny` de la 08c (le fichier [`durcissement.yaml`](../../08c-durcissement/politiques/kyverno/durcissement.yaml) est écrit en `Audit`, la pose le passe en `Deny`). Ce n'est pas un écart ; mes prédictions ne l'avaient pas lu.
- Le prefetch dépend toujours de `snapshot.debian.org` : 343 s pour 133 Mo, débit non comparé.
