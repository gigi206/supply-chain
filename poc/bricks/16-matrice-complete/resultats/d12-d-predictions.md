# Brique 16, Debian 12 : jalon D, prédictions du banc

Préparé le 07/12/2026, à partir de 21:57:46Z (« continue » du propriétaire, heure lue dans le journal de la session). **À sec** : lectures du dépôt et des caches de l'hôte seulement. Aucune requête, ni Zot, ni cluster, ni VM, ni signature. Le conseiller a relu l'approche **avant l'écriture** : deux envois, rien de signé avant le premier sbuild sur le chroot bookworm ; valeurs d'entrée lues dans les journaux du rejeu, pas dans les constantes de la 07d ; unicité des noms du verrou ; nodejs 18 ; critères lus dans le fichier `.build`.

## Ce que fait D

D construit le deb de sample-app pour bookworm, dans le [dessin](d12-dessin.md) (ligne 112) : variante de `construire-deb` sur l'image de B, pipeline signée, build sous Kata, verrou comparé au `.buildinfo`. D se fait en **deux envois** :

1. **Envoi 1, ce fichier : le banc.** La copie non signée de `construire-deb` tourne dans un pod nu sous Kata, sur les entrées que prépare le vrai script de `preparer-deb`. C'est le premier sbuild sur le chroot bookworm : rien n'est signé avant (levier e du processus allégé). Le banc donne le digest attendu de l'artefact.
2. **Envoi 2, après le banc** : signatures, bundles sous `16-d12`, PipelineRun, publication dans le dépôt neuf `builds/sample-app-deb12`. Ses prédictions seront écrites et commitées après le banc ; l'esquisse est en fin de fichier.

D ne touche ni `taches.yml`, ni la ConfigMap de la porte, ni les briques closes, ni les étiquettes en service.

## Entrées, lues dans les fichiers

| Entrée | Valeur | Lue dans |
|---|---|---|
| Image du constructeur bookworm | `builds/builders/sbuild-debian12@5b257f00…` | `d12-b-build.log`, ligne 228 |
| Chroot dans cette image | `/opt/sbuild/bookworm-amd64.tar` | `debian12/taches/construire-builder.yaml`, ligne 193 |
| Fermeture deb bookworm | `builds/fermetures/sample-app-deb12@2ba7f426…` | `d12-p-fermeture.log` |
| Packaging bookworm | `entrees/sample-app/packaging-deb@5ab82372…` | `d12-p-publier.log` |
| Fermeture applicative | `builds/fermetures/sample-app-sources@50dc73f7…` | `07d-deb-go126/rejeu-bloc.sh`, ligne 86 |
| Commit de Forgejo | `6391fd43…`, arbre `30e808ff…` | `rejeu-bloc-go-amont-3/deb.log`, lignes 30 et 74 (rejeu du 01/12) |
| `preparer-deb` | `588617b8…`, fichier `06-deb-sbuild/deb/preparer-deb.signee.yaml` | `taches.yml`, ligne 105 |
| `construire-deb` en service | `fc29f221…`, fichier `07d-deb-go126/deb/construire-deb.signee.yaml` | `taches.yml`, ligne 123 |

La présence réelle de ces objets dans Zot et du commit dans Forgejo n'est pas lue à sec. Elle est lue au début du banc, avec arrêt fermé.

## Lectures faites avant l'écriture

- **`construire-deb`** ne nomme la suite qu'aux lignes 12 (image) et 68 (`--chroot`, `--dist`). Elle ne lit aucun miroir et vide `sources.list` (ligne 71). Son diff reste de 2 lignes, comme le dessin le prévoyait.
- **Ligne 46** : la tâche copie la fermeture **à plat** et refuse un nom en double. Les 167 noms de fichier du verrou sont distincts, y compris entre `pool/main/` et `pool/updates/main/` (19 lignes).
- **Ligne 50** : le pool doit compter autant de fichiers que le verrou. La fermeture `2ba7f426` porte 167 paquets (P-17), autant que le verrou.
- **NetworkPolicy `construction-deb-sans-sortie`** : elle choisit les pods par l'étiquette `tekton.dev/task: construire-deb`. Le pod du banc la portera, sinon les témoins « sans sortie » des lignes 31 à 38 ne vaudraient rien.
- **`preparer-deb`** compte trois étapes : `sources` (clone de Forgejo, image `outils-prefetch@68e0ae70`), `entrees` (trois `oras pull` par digest, verrou confronté à la fermeture, image `outils-horodatage@c7bebae2`), `assemblage` (`go mod vendor`, image `outils-prefetch`). La fin d'`assemblage` (lignes 140 à 170 du fichier signé) vérifie l'`integrity` de `marked` par un python local, puis copie `debian/` et le verrou : aucune requête. Le banc joue les trois étapes telles quelles.
- **Sortie des pods de `builds`** (lu dans le dépôt) : `builds-sans-internet` (08c) refuse les adresses publiques à tout pod de `builds`, sauf aux tâches de prefetch, et n'ouvre rien par défaut. Aucune politique lue n'ouvre Forgejo ou Zot selon une étiquette posée par Tekton : un pod nu les joint comme un pod de tâche. L'état en service de cette politique et de `construction-deb-sans-sortie` est lu au début du banc.
- **nodejs 18** : `web/build.mjs` copie `marked.umd.js` et remplace une chaîne dans `index.html`. Il n'emploie ni dépendance native, ni horodatage. Le lockfile déclare `engines: node >= 20` pour `marked` 16.4.1. Ce champ ne compte qu'à `npm install`, que le build ne joue pas : `node_modules` vient de la fermeture applicative. Que `node build.mjs` tourne sous nodejs 18 est **lu, non mesuré**.
- **Go du chroot bookworm** : `go version go1.26.11 linux/amd64` (`d12-b-build.log`, ligne 133), le même Go amont que sur trixie.
- **Témoin trixie, fichier `.build` de l'essai de la 07d** (cache `07d/deb-go-4/lintian/sortie/`, lu sans réseau) :
  - 45 lignes `Setting up`, dont une seule pour un paquet factice de sbuild (`sbuild-build-depends-main-dummy`), soit 44 paquets réels. L2 avait compté 44 paquets du verrou trixie hors chroot (L2-3) ;
  - sections dans l'ordre : `Chroot Setup Commands`, `Fetch source files`, `Install package build dependencies`, `Build`, `Buildinfo` ;
  - durée : de 14:40:18Z à 14:55:05Z, soit environ 15 min ;
  - les `Installed-Build-Depends` du `.buildinfo` égalent les 158 lignes du verrou trixie (`construction-go-4.sh`, ligne 393).
- **Témoin du binaire** : l'analyse de la 07d (`deb-go-4-analyse.log`, ligne 15) trouve le binaire `ce1a6502…` du deb 1.0.0-4 égal à celui du banc go-1. Le binaire ne dépend donc pas de la révision Debian : `VERSION` retire la révision.
- **Verrou bookworm face au chroot bookworm** (calcul sur nom et version) :
  - 124 paquets du verrou sont déjà dans le chroot, à la même version ;
  - 43 paquets du verrou n'y sont pas, dont `fakeroot` et `libfakeroot` ;
  - 17 paquets du chroot ne sont pas dans le verrou.

## Étapes du script (écrit après l'accord)

Script prévu : `d12-d.sh`, journal `d12-d-<étape>.log`, refus de tourner si le journal existe, ligne de fin à chaque étape, `TZ=Europe/Paris`. Il reprend les fonctions du banc de T (`d12-t.sh`) et de l'essai de la 07d (`deb-go-4.sh`), sans modifier ces fichiers.

| Étape | Lieu | Accord |
|---|---|---|
| `sec` | hôte seul : copie de la tâche, témoins, Zot jetable (127.0.0.1, processus local, effacé), pods rendus sans appel au cluster ; arrêt fermé si un contrôle échoue | aucun (préparation) |
| `banc` | lectures anonymes du vrai Zot, cluster (`builds`), Grafana : PVC, deux pods nus, `exec`, retrait | **accord** |

## Prédictions

### `sec` (hôte seul)

- **D-1** Copie [`debian12/taches/construire-deb.yaml`](../debian12/taches/construire-deb.yaml), écrite par le script : la tâche signée de la 07d, sans l'annotation de signature, avec deux lignes changées :
  - ligne 12 : `builds/builders/sbuild-debian13@627a3614…` → `builds/builders/sbuild-debian12@5b257f00…` ;
  - ligne 68 : `--chroot=/opt/sbuild/trixie-amd64.tar --dist=trixie` → `--chroot=/opt/sbuild/bookworm-amd64.tar --dist=bookworm`.
  Aucune autre différence, en comparaison normalisée et en comparaison stricte.
- **D-2** Témoins des tâches en service : `tkn task verify` accepte `construire-deb` (07d) et `preparer-deb` (06) avec la clé publique des tâches. Poussés dans le Zot jetable, leurs fichiers signés redonnent les bundles **`fc29f221`** et **`588617b8`**, ceux de `taches.yml`. Confiance haute (méthode de T et de P).
- **D-3** Témoin de la lecture du `.build` sur trixie : l'extraction prévue pour D, jouée sur le `.build` et le `.buildinfo` de l'essai de la 07d, rend 44 paquets réels installés et 158 `Installed-Build-Depends` égaux au verrou trixie, 0 différence.
- **D-4** Verrou bookworm : 167 lignes, sha256 `ca4c668d…`, égal à celui de l'artefact de packaging, 167 noms de fichier distincts ; 43 paquets hors du chroot, 165 hors de {`fakeroot`, `libfakeroot`}.
- **D-5** Deux pods rendus, sans appel au cluster :
  - `essai-d12-d-preparer` : runc, les trois étapes de `preparer-deb@588617b8` en conteneurs d'initialisation, avec leurs images, leurs paramètres réels et la CA du PoC ; étiquette `tekton.dev/task: preparer-deb` ;
  - `essai-d12-d-construire` : Kata, image `sbuild-debian12@5b257f00`, même `securityContext` de conteneur que la tâche (privilégié, UID et GID 1000), mêmes limites (2 CPU, 6 Gi), même `emptyDir` `/w` (mémoire, 4 Gi), `entrees` en lecture seule au sous-chemin `entrees` du PVC, `sortie` au sous-chemin `image` ; étiquette `tekton.dev/task: construire-deb` ; conteneur en `sleep 7200`.
  - Champs de niveau pod des deux pods : ceux du `podTemplate` de `pr_json` (`construction-go-4.sh`, lignes 311 et 312) et du pod d'essai de la 07d (`deb-go-4.sh`, lignes 108 à 113) : compte de service `build` sans jeton monté, `nodeSelector` `zone: build` et sa tolérance, `runAsNonRoot`, `runAsUser: 65532`, `seccompProfile: RuntimeDefault`.
  - **Écriture de l'UID 1000 dans le PVC** : le banc de T tournait en root ; l'essai de la 07d écrivait dans des `emptyDir`. La forme du banc de D (PVC de la classe par défaut, sous-chemin `image` créé au montage, UID 1000) est celle des PipelineRuns de la 07d, qui y ont écrit `image.tar`. Elle n'a jamais été jouée hors de Tekton : un refus d'écriture serait une branche d'échec, pas un contournement.
  - Le script de la copie est extrait du YAML, `$(workspaces…)` et `$(results…)` remplacés par les chemins du pod, comme au banc de T. Sa sortie est recopiée sur celle du conteneur (`/proc/1/fd/1`), comme au banc de T, pour que Loki la recueille (D-17). L'`exec` est coupé à 2 400 s, au-dessus de la borne de D-8.

### `banc` (Zot en lecture, cluster, Grafana)

**Avant**
- **D-6** Lectures anonymes du vrai Zot : les manifestes de l'image, de la fermeture, du packaging et de la fermeture applicative sont servis à leur digest. Les deux pods et le PVC `essai-d12-d` n'existent pas. Dry-run serveur des deux pods : admis. **Arrêt fermé** si l'un de ces points manque.

**Préparation**
- **D-7** `essai-d12-d-preparer` réussit, sur `sc-build`. Son journal :
  - `commit 6391fd43…, arbre 30e808ff…` ;
  - `fermeture deb : 177 fichiers ; fermeture applicative : 8 fichiers ; packaging : 7 fichiers` ;
  - `fermeture deb confrontée au verrou : 167 paquets, sha256, taille et chemin identiques` ;
  - `go version go1.26.10 linux/amd64 : vendor/ reconstitué, 17 fichiers` (Go de l'image d'outils, pas celui du build) ;
  - `marked 16.4.1 : integrity conforme au lockfile` ;
  - `entrées prêtes : src (41 fichiers), debian (6 fichiers)`.
  Valeurs de trixie lues dans `rejeu-bloc-go-amont-3/deb.log` (lignes 30 à 36), sauf 177 et 167. Confiance haute : même tâche, mêmes sources ; seuls la fermeture et le packaging changent.

**Construction, sous Kata**
- **D-8** Pod sur `sc-build`, `runtimeClassName` `kata`. Journal de la copie :
  - témoins DNS et TCP : **échec** des quatre cibles (attendu) ;
  - `fermeture revérifiée contre le verrou : 167 paquets` ;
  - `paquet source sample-app 1.0.0-4~deb12u1 (SOURCE_DATE_EPOCH 1796678785)` ; archive amont `sample-app_1.0.0.orig.tar.gz` ;
  - `sbuild : rc 0` ; **0** ligne apt `Get`, `Hit`, `Ign` ou `Err` en http(s) ;
  - un seul deb : `sample-app_1.0.0-4~deb12u1_amd64.deb` ;
  - durée de sbuild : moins de 30 min. L'essai trixie a mis environ 15 min.
  Confiance moyenne : premier sbuild sur ce chroot, et nodejs 18 n'a jamais joué `build.mjs`.
- **D-9** Rapatriés sur l'hôte, sous `~/.cache/supply-chain-poc/16/d` : `/w/sbuild.out`, tout `/w/sortie` (le `.build`, le `.buildinfo`, le `.changes`, le deb), le paquet source et `image.tar`.

**Critères**
- **D-10** **Critère du verrou, première moitié.** Les `Installed-Build-Depends` du `.buildinfo` comptent **165** lignes, égales en nom et version au verrou moins {`fakeroot`, `libfakeroot`} : 0 différence. Confiance moyenne : c'est la clôture que L2 a calculée hors ligne (L2-14).
- **D-11** **Critère du verrou, seconde moitié.** Les lignes `Setting up` du `.build`, hors paquets factices de sbuild (`sbuild-build-depends-*`), désignent **43** paquets, égaux en nom et version aux 43 paquets du verrou absents du chroot, `fakeroot` et `libfakeroot` compris. Les 124 autres sont dans le chroot à la version du verrou. Les 167 paquets de la fermeture sont donc tous présents au build : aucun paquet en trop ne passe sans être vu. Le nombre de paquets factices est relevé, non jugé (1 sur trixie ; l'étape fakeroot peut en ajouter un).
- **D-12** **Étape fakeroot.** Le `.build` montre `fakeroot` et `libfakeroot` en `1.31-1.2` installés, et aucun `pseudo` : au build, apt ne voit que la fermeture, qui ne contient pas `pseudo`. Confiance moyenne-haute.
- **D-13** **Binaire.** `usr/bin/sample-app`, extrait du deb, vaut **`ce1a6502…`**, le binaire de trixie : même Go amont (go1.26.11, lu au journal de B), mêmes sources, mêmes options, et `web/dist` identique si `build.mjs` se comporte de même sous nodejs 18. Confiance moyenne. Ce témoin juge à la fois le Go du chroot et la sortie de node.
- **D-14** **Deb.** Quatre fichiers, comme sur trixie : `usr/bin/sample-app`, `changelog.Debian.gz`, `copyright`, l'override lintian. Champ `Version` : `1.0.0-4~deb12u1`. Son sha256 diffère de celui du deb trixie (`b87f58bd…`) : la version et le changelog changent. Valeur relevée, non prédite.
- **D-15** **Artefact.** `image.tar` contient une couche, le deb seul. Le digest du manifeste, `D_ATTENDU`, est écrit au journal. Il n'est pas prédit : il deviendra le critère du PipelineRun de l'envoi 2.

**Après**
- **D-16** Retrait, même en échec : les deux pods et le PVC `essai-d12-d`, par leur nom littéral. La liste des TaskRuns et PipelineRuns est la même avant et après : rien n'est passé par Tekton, donc rien n'est signé par Chains. Rien n'est écrit dans Zot.
- **D-17** Grafana (compte auditeur), quelques minutes après la fin : Loki compte des lignes pour chacun des deux pods (comptes seulement). `disque_utilise_ratio` de sc-stockage relevé avant et après, non jugé.

### Branches d'échec, écrites d'avance

- **Objet absent de Zot ou commit absent de Forgejo** : arrêt fermé avant toute création, ou échec de `essai-d12-d-preparer`. Décision avec toi.
- **`node build.mjs` en échec sous nodejs 18** : sbuild échoue, aucun deb. Ce n'est pas un correctif de D : choisir une autre source de node pour bookworm est une décision à toi.
- **Écriture refusée dans le PVC** (`image.tar` ou résultats, UID 1000) : arrêt après le build ; le sbuild reste jugé, `D_ATTENDU` manque. Décision avec toi : le banc ne sera pas contourné par une forme que le PipelineRun n'aura pas.
- **Témoin réseau joint** (DNS résolu ou TCP ouvert) : la copie s'arrête d'elle-même (lignes 31 à 38). La NetworkPolicy ne s'appliquerait pas au pod du banc. Arrêt et lecture de l'étiquette.
- **D-10 ou D-11 en écart** : le verrou n'est pas retouché à la main. Les différences sont écrites au journal. Décision avec toi avant l'envoi 2.
- **D-13 en écart** : le binaire diffère de trixie. Comparaison de `web/dist` et de la version de Go lue dans le binaire. Ce n'est pas forcément bloquant pour l'envoi 2 ; décision avec toi.

## Esquisse de l'envoi 2, non demandé maintenant

- **Signer** la copie de `construire-deb` avec la clé des tâches, puis pousser son bundle sous `tekton/tasks/construire-deb:16-d12`.
- **Rendre** une copie de la pipeline `sample-app-deb` (`sample-app-deb-4.signee.yaml`), avec quatre valeurs changées :
  - `fermeture-deb` → `sample-app-deb12@2ba7f426` ;
  - `packaging` → `5ab82372` ;
  - bundle de `construire` → celui du point précédent ;
  - `image` de `publier` → `builds/sample-app-deb12`.
  La signer, puis pousser son bundle sous `tekton/pipelines/sample-app-deb:16-d12`.
- **Lancer un PipelineRun** `d-16-d12-deb-1`, rendu par `pr_json` de `construction-go-4.sh` (lignes 309 à 318) : Kata pour `construire` seule. Critère : `IMAGE_DIGEST` = `D_ATTENDU`. Le banc et ce PipelineRun font deux builds indépendants du même deb.
- **Valeurs qui deviendront définitives** : le dépôt `builds/sample-app-deb12`, les deux étiquettes `16-d12` et le deb publié. Le compte `poc-images` a `create` par digest sur `builds/**` (`zot.json`).

## Temps

Pour le banc, je prévois environ **1 h** : script, relecture, passage d'environ 25 min et consignation. Pour D entier, environ **2 h 30**. Ce sont des prévisions, pas des mesures.

## Question (envoi 1)

Lancer le banc de D : `sec`, puis `banc`. Cela couvre, et rien d'autre :

- **sur l'hôte** : `sec`, avec un Zot jetable local (127.0.0.1, effacé) et `tkn task verify` par la clé publique des tâches. **Aucune signature** ;
- **les lectures anonymes du vrai Zot** : les manifestes des quatre entrées ;
- **dans l'espace `builds`** :
  - `get` des pods, du PVC, des TaskRuns et des PipelineRuns ; `get` en lecture de la NetworkPolicy `construction-deb-sans-sortie` et de la CiliumNetworkPolicy `builds-sans-internet` ; `create --dry-run=server` des deux pods ;
  - `create` du PVC `essai-d12-d` (2 Gi) et des deux pods nus `essai-d12-d-preparer` (runc) et `essai-d12-d-construire` (**Kata, privilégié**) ;
  - le clone de Forgejo et les trois `oras pull` anonymes faits par le pod de préparation ;
  - `wait` et `logs` des deux pods ; `exec` dans le pod de construction pour y copier le script, le lancer et rapatrier ses sorties ;
  - `delete` des deux pods et du PVC, par leur nom littéral, même en échec. Ni `get events`, ni aucun autre `delete` ;
- **Grafana**, compte auditeur : Loki (comptes seulement) et Prometheus.

**Pas de** sortie vers Internet, ni signature, ni Chains, ni horodatage, ni écriture dans Zot, ni ssh, ni VM. Le script sera écrit après l'accord, commité, relu par le conseiller, recommité, puis lancé ; `sec` passe d'abord, avec arrêt fermé avant toute création dans le cluster.

## Additif du 08/12/2026, après la relecture du script (avant tout lancement)

Le conseiller a relu le script après `c2c1c08f`. Changements, qui précisent la forme du banc sans changer les critères :

- **Conteneur de construction** : au lieu de `sleep 7200`, son PID 1 est `tail -F /w/journal-essai`, et le script de la copie écrit sa sortie dans ce fichier par `tee`. Le banc de T, en root, écrivait dans `/proc/1/fd/1` ; en UID 1000 sous Kata, cette réouverture n'est pas acquise. Loki recueille ainsi la sortie du build (D-17). Seule la commande du conteneur change ; la tâche n'en a pas.
- **Écriture de l'UID 1000** dans `/workspace/sortie` (PVC, sous-chemin `image`) et `/resultats` : contrôlée par un `exec` avant le build, avec arrêt fermé et retrait.
- **D-16** : les noms des TaskRuns et PipelineRuns apparus pendant le banc sont écrits au journal. Les CronJobs `rattrapage` et `rattrapage-deb` tournent chaque minute (lus dans le dépôt) : un run apparu leur serait attribuable, et resterait compté en écart.
- **Image de B tirée sur `sc-build`** : premier tirage probable, environ **0,97 Go** en deux couches (287 874 560 et 684 636 160 octets, `d12-b-build.log`, ligne 136). L'image **reste dans le cache du nœud** après le retrait : « tout retiré » ne la couvre pas. Son `imageID` est relevé au journal.
- **Copie** : la ligne 12 de la tâche de la 07d est reconnue par un motif (`sbuild-debian13@sha256:` suivi de 64 caractères hexadécimaux), et non par un digest recopié.

## Accord et passages

- Question posée à 2026-12-07T22:09:16Z ; réponse « **Lancer le banc (Reco.)** » à 2026-12-08T08:30:06Z (heures lues dans le journal de la session). La boîte de la question portait la liste entière de l'accord.
- Script [`d12-d.sh`](../d12-d.sh) écrit après l'accord, commité (`c2c1c08f`), relu par le conseiller, retouché et recommité (`cc032c8e`) avant tout lancement. Les retouches n'ont pas été relues.
- **Écart d'accord** : deux effets ne figuraient pas dans la boîte de la question, seulement dans l'additif écrit après l'accord : le tirage de l'image de B sur `sc-build`, qui reste dans le cache du nœud, et la commande du conteneur de construction, passée de `sleep` à `tail -F`.
- `sec` : [`d12-d-sec.log`](d12-d-sec.log), de 08:40:43Z à 08:40:45Z, 30 OK, 0 écart, hôte seul. Copie [`debian12/taches/construire-deb.yaml`](../debian12/taches/construire-deb.yaml), sha256 `a18580da…`.
- `banc` : [`d12-d-banc.log`](d12-d-banc.log), de 08:41:01Z à 08:46:54Z (352 s), 0 écart. Lancé en arrière-plan.

## Résultats

| Prédiction | Mesure | Verdict |
|---|---|---|
| D-1 | diff `4,5d3 12c10 68c66` ; seuls `.spec.steps[0].image` et `.spec.steps[0].script` diffèrent ; aucune mention de trixie | conforme |
| D-2 | deux signatures acceptées ; bundles redonnés : `fc29f221`, `588617b8` | conforme |
| D-3 | trixie : 158 `Installed-Build-Depends`, 0 différence ; 44 paquets installés, tous du verrou, 1 factice ; binaire `ce1a6502` ; contenu A6 | conforme |
| D-4 | verrou `ca4c668d` ; 167 lignes, 167 noms distincts, 19 sous `pool/updates/` ; 124 / 43 / 17 ; 165 hors fakeroot | conforme |
| D-5 | pods rendus ; `securityContext`, limites et `/w` égaux à ceux de la tâche | conforme |
| D-6 | quatre entrées servies à leur digest ; pods et PVC absents ; dry-run admis ; politiques en service lues : `construction-deb-sans-sortie` sans aucune règle d'entrée ni de sortie, `builds-sans-internet` comme dans le dépôt | conforme |
| D-7 | préparation réussie en 13 s, sur `sc-build` ; commit `6391fd43`, arbre `30e808ff` ; 177, 8 et 7 fichiers ; 167 paquets confrontés ; `go1.26.10`, 17 fichiers ; `marked` conforme ; 41 et 6 fichiers ; verrou et `debian/` égaux au dépôt | conforme |
| D-8 | `sc-build`, `kata` ; écriture de l'UID 1000 permise ; 4 témoins réseau en échec ; 167 paquets revérifiés ; paquet source `1.0.0-4~deb12u1`, `SOURCE_DATE_EPOCH` 1796678785 ; `sbuild : rc 0`, **0** ligne apt en http(s), **278 s** ; un seul deb, `sample-app_1.0.0-4~deb12u1_amd64.deb` | conforme |
| D-9 | `rapatrie.tar` et `image.tar` transférés, taille et sha256 égaux | conforme |
| **D-10** | **165** `Installed-Build-Depends`, **0** différence avec le verrou hors {`fakeroot`, `libfakeroot`} | conforme : critère tenu |
| **D-11** | **43** paquets installés au build, **0** différence avec le verrou hors chroot ; 2 paquets factices : `sbuild-build-depends-main-dummy` et `sbuild-build-depends-fakeroot-dummy` | conforme : critère tenu |
| D-12 | sbuild joue l'étape fakeroot (paquet factice `fakeroot-dummy`), et la fermeture la satisfait : `fakeroot` et `libfakeroot` en `1.31-1.2` installés, aucun `pseudo`. Le choix entre `fakeroot` et `pseudo` n'est pas tranché par ce banc : apt ne voit que la fermeture (L2, ligne 202) | conforme |
| **D-13** | binaire **`ce1a6502…`**, celui de trixie | conforme |
| D-14 | quatre fichiers, comme sur trixie ; `Version` `1.0.0-4~deb12u1` ; deb `a572a077…` (2 049 112 octets), différent de `b87f58bd` | conforme |
| D-15 | une couche, le deb seul ; **`D_ATTENDU` = `sha256:ca044da7…`** | relevé |
| D-16 | 0 TaskRun ou PipelineRun apparu ; deux pods et PVC retirés à 08:46:54Z | conforme |
| D-17 | Loki : au moins une ligne pour chacun des deux pods ; disque 0,4969 → 0,4972 (relevé) | conforme |

**Lecture.** Le premier sbuild sur le chroot bookworm a tenu les deux critères du verrou. Le `.buildinfo` déclare exactement la clôture calculée hors ligne à L2. Le build installe exactement les 43 paquets du verrou qui manquent au chroot. sbuild joue bien l'étape fakeroot, avec son propre paquet factice, et prend `fakeroot`, non `pseudo`, puisque apt ne voit que la fermeture. Le binaire est celui de trixie au bit près : Go amont et `web/dist` ne dépendent pas de la suite, et `build.mjs` tourne sous nodejs 18. Aucune requête apt n'est sortie.

**Ce que le banc ne dit pas.** L'image de B a été tirée sur `sc-build` (pod prêt en 11 s) : que ce soit son premier tirage n'est pas mesuré. Elle reste dans le cache du nœud. Le banc ne passe pas par Tekton : la résolution des bundles, Chains et la porte restent à l'envoi 2 et à Q.

**Temps.** De la préparation (2026-12-07T21:57:46Z) à la question (22:09:16Z), puis de la réponse (08:30:06Z) à la fin du banc (08:46:54Z) : 11 min 30 s et 16 min 48 s d'horloge. La prévision était d'environ 1 h pour le banc.

**Suite** : l'envoi 2 (signatures, bundles sous `16-d12`, PipelineRun `d-16-d12-deb-1`, dépôt neuf `builds/sample-app-deb12`), avec pour critère `IMAGE_DIGEST` = `ca044da7…`. Ses prédictions restent à écrire, à sec. Les sorties du banc sont gardées sous `~/.cache/supply-chain-poc/16/d/banc` pour la comparaison.

## Note de relecture

Le conseiller a relu l'approche avant l'écriture, puis ces prédictions après `5cba274e`. Retouches faites ensuite, **non relues** : `wait` et lecture des deux politiques réseau ajoutées à la liste de l'accord ; champs de niveau pod tirés de `pr_json` et de l'essai de la 07d ; écriture de l'UID 1000 dans le PVC, jamais jouée hors de Tekton, et sa branche d'échec ; fin de `preparer-deb` lue (aucune requête) ; politique `builds-sans-internet` lue (aucune ouverture liée à une étiquette de Tekton) ; Go du chroot lu au journal de B ; digests de P relus dans leurs journaux ; sortie de l'`exec` recopiée pour Loki ; `exec` coupé à 2 400 s. Script relu après `c2c1c08f` ; ses retouches et cet additif ne sont **pas relus**. Consignation relue après `64676c8e` ; ses retouches (écart d'accord, D-12, D-17, additif au dessin) ne le sont pas.

**Additif du 08/12/2026, après l'envoi 2** : les sorties du banc, gardées sous `~/.cache/supply-chain-poc/16/d/banc` pour la comparaison, ont été **effacées** après le commit `da2eb8b1`. Ce dossier faisait 8,5 Mo. **Écart** : cet effacement n'a pas été annoncé avant d'être fait, et il est irréversible. Le fichier `.build`, seule pièce brute du critère des 43 installés, est perdu. Il reste la ligne D-11 du [journal](d12-d-banc.log) (ligne 287 : 43 paquets, 0 différence) ; les 43 noms se recalculent depuis le verrou et la [liste du chroot](../debian12/chroot-bookworm.txt). Les 165 `Installed-Build-Depends` restent dans le `.buildinfo` du journal du banc et dans celui du PipelineRun.

