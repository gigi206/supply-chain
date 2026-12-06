# Chantier d'auto-amorçage : hausse du disque de sc-stockage, lectures par Grafana

Préparé le 06/12/2026 après la réponse « **Grafana d'abord** » du propriétaire, 2026-12-06T17:20:52Z (heure lue dans le journal de la session). Suite du relevé de [`c3-predictions.md`](c3-predictions.md) (section « Relevé complémentaire du disque ») : pente continue de 0,7335 à 0,7486 en 17 h 45 min, cause non lue. **Lectures seules**, par l'API de requêtes de Grafana (`/api/ds/query`), compte auditeur, source Prometheus. Ni ssh, ni cluster, ni Loki, ni écriture.

## Lectures faites avant l'écriture (dépôt seul ; le dépôt n'est pas l'état en service)

- **Taille** : 30 Go de disque virtuel (`08-trust-plane/vm.sh`, ligne 25, cité par le README de la 14, ligne 34). La hausse de 0,0151 vaut donc **environ 0,45 Go en 17 h 45 min**, soit environ 0,6 Go par jour (le système de fichiers est un peu plus petit que le disque : ordre de grandeur, pas mesure).
- **Ce qui écrit sur sc-stockage** : Zot, Forgejo, Prometheus (`/var/lib/prometheus`, `--storage.tsdb.retention.time=15d`), Loki (`/var/lib/loki`, `retention_period: 720h`), Grafana, Alertmanager, journald.
- **Ce que Prometheus collecte** (`19-observabilite/config/prometheus.yml`) : `prometheus` (lui-même), `alertmanager`, `alloy`, `kyverno`, `chains`, `openbao`, `zot`, `forgejo`, `fichiers` (dont `disque.prom`, un `df` de `/` et `/var/lib`). **Loki n'est pas collecté** : aucune métrique ne donne la taille de `/var/lib/loki`.
- **Dimensionnement de la 19b** (README de la 19b, lignes 91 et 92) : environ 59 Mo/h de journaux avant compression, 1,4 Go par jour, 4 à 9 Go en 30 jours après compression (hypothèse de ×5 à ×10). Le rejeu de zéro du 01/12 a remis Loki à vide : avec une rétention de 30 jours, Loki **remplit** sans encore rien effacer.

## Hypothèses (non mesurées)

- **H1, Loki** : remplissage depuis le 01/12, jusqu'à 30 jours. Ordre de grandeur compatible : 1,4 Go par jour divisé par 5 à 10 donne 0,14 à 0,28 Go par jour, sous les 0,6 Go relevés. H1 seule n'expliquerait donc pas tout.
- **H2, Prometheus** : remplissage jusqu'à 15 jours, si ses données ont aussi été remises à vide le 01/12 (non lu).
- **H3, Zot** : les écritures des sessions (C1 à C3 n'ont ajouté que des Ko ; les autres sessions, non lues).
- **H4, base Grype** (lue après la relecture du conseiller, après `85f8fe51`) : le minuteur `07a-sbom-grype/systemd/base-grype.timer` pousse chaque jour à 08:00 UTC (`RandomizedDelaySec=15min`) la base du jour dans `vulndb/grype:<date>` (`base-grype.sh`, ligne 3). `zot.json` garde les **11** étiquettes les plus récentes de `vulndb/grype` (`mostRecentlyPushedCount`, lignes 14 à 24), avec un délai de 336 h. Depuis le rejeu du 01/12, moins de 11 bases sont gardées : Zot **grossit d'une base par jour** sans en effacer. La plus forte marche de la courbe (+0,0042, environ 0,13 Go, de 08:00Z à 08:15Z le 06/12) tombe dans cette fenêtre. C'est une piste, pas une conclusion.
- Les reculs ponctuels de la courbe vont avec une compaction (blocs de Prometheus toutes les 2 h, compacteur de Loki) ou la collecte de Zot (24 h).

## Lectures prévues (script écrit après le commit de ce fichier)

Retouchées après la relecture du conseiller (après `85f8fe51`). Toutes par `/api/ds/query`, source Prometheus, compte auditeur ; corps des réponses jamais affichés en entier : seules des valeurs numériques et des noms de métriques entrent au journal.

| N° | Requête | Forme |
|---|---|---|
| L0 | inventaire des noms : `count by (__name__, job) ({job=~"zot\|alloy\|prometheus", __name__=~".*(bytes\|size).*"})` (élargi après `85f8fe51` : les noms de L3 et L4 sont supposés) ; « illisible » si le nom n'est pas rendu | instantanée |
| L1 | `disque_utilise_ratio`, du 21/11 à maintenant (limite des 15 jours), pas d'1 h | plage |
| L2 | `prometheus_tsdb_storage_blocks_bytes + prometheus_tsdb_wal_storage_size_bytes`, même plage | plage |
| L3 | `sum(zot_repo_storage_bytes)`, même plage, lancée sans condition (0 point si absente) | plage |
| L4 | `sum(increase(loki_write_sent_bytes_total[1h]))` (octets envoyés à Loki par Alloy, par heure), même plage, sans condition. **C'est un débit** : le chiffre à comparer à 0,45 Go est la somme des points du repère au dernier, avec la moyenne par heure | plage |
| L5 | les cinq dépôts de Zot qui ont le plus grossi depuis le repère : `topk(5, zot_repo_storage_bytes - zot_repo_storage_bytes offset <secondes depuis le repère>)` ; la seule lecture qui nomme quelque chose. Limite : avec la déduplication des blobs, la somme par dépôt peut surcompter | instantanée |

Pour chaque série : premier point disponible, valeur au 05/12 23:00Z et à la dernière heure, écart en octets (ou en ratio pour L1), et la hausse par jour depuis le premier point.

## Prédictions

- **D1** L0 : `disque_utilise_ratio` et les deux métriques `prometheus_tsdb_*` présentes (confiance haute) ; `zot_repo_storage_bytes` présente (moyenne : dépend des extensions de Zot) ; `loki_write_sent_bytes_total` présente sous le job `alloy` (moyenne : nom du composant `loki.write`).
- **D2** L1 : premier point **au plus tôt le 01/12** si le rejeu a remis Prometheus à vide (non prédit : les deux sont possibles) ; pente positive sur toute la plage depuis le 01/12, sans marche de plus de 0,02 hors des écritures connues (rejeu, briques 14, 15, 17).
- **D3** L2 : Prometheus grossit, mais de **moins de 0,1 Go** sur les 17 h 45 min (confiance moyenne : quelques milliers de séries).
- **D4** L3 : Zot varie de **moins de 0,1 Go** sur la même fenêtre (confiance moyenne : aucune écriture connue de cette session hors bundles de quelques Ko).
- **D5** L4 : de l'ordre de **10 à 60 Mo par heure** envoyés à Loki (confiance basse : la 19b mesurait 59 Mo/h avant compression, et `sent_bytes` compte des données déjà encodées).
- **D7** L5 (si la métrique existe) : `vulndb/grype` parmi les dépôts qui ont le plus grossi (confiance moyenne) ; L3 montre une marche le 06/12 entre 08:00Z et 09:00Z.
- **D6** Conclusion attendue : la hausse se répartit sans que L2 et L3 l'expliquent ; **Loki reste la cause la plus probable, par élimination, sans être nommé** (aucune métrique de sa taille sur disque). Si L2 ou L3 expliquent plus de la moitié de 0,45 Go, l'hypothèse change.

## Limites écrites d'avance

- Ces lectures peuvent **ne pas nommer la cause** : seul un `du` sur la VM le ferait (option 2, accord nommé).
- La taille en octets vient d'un ordre de grandeur (disque virtuel de 30 Go), pas d'une mesure du système de fichiers.

## Accord

Option « Grafana d'abord », choisie par le propriétaire le 06/12 : lectures L0 à L4 ci-dessus, compte auditeur, source Prometheus seule.

## Résultats (passage du 06/12, de 17:25:33Z à 17:25:34Z, journal [`disque-lectures.log`](disque-lectures.log))

Un seul passage, après la relecture du conseiller et les retouches (`981aaf18`). Source Prometheus seule, compte auditeur.

| N° | Mesure | Prédiction | Verdict |
|---|---|---|---|
| D1 | les quatre métriques visées existent (`disque_utilise_ratio`, `prometheus_tsdb_*`, `zot_repo_storage_bytes`, `loki_write_sent_bytes_total`) | présentes | tenue |
| D2 | premier point le 01/12 à 17:00Z (Prometheus remis à vide par le rejeu) ; 0,3391 ce jour-là, 0,7496 le 06/12 à 17:00Z ; **marche de +0,1786 (environ 5,4 Go) le 04/12 de 20:00Z à 21:00Z** | pas de marche de plus de 0,02 hors des écritures connues | **écart** : cette marche n'est rattachée à aucune écriture lue |
| D3 | Prometheus : +0,004 Go depuis le repère (0,073 Go en tout) | moins de 0,1 Go | tenue |
| D4 | Zot (somme par dépôt) : +0,217 Go depuis le repère (8,559 Go en tout) | moins de 0,1 Go | **écart** : la base Grype (H4) n'était pas dans la prédiction |
| D5 | Loki : 1,970 Go envoyés par Alloy depuis le repère (19 heures, 103,7 Mo par heure ; 72,4 Mo par heure sur toute la plage) | 10 à 60 Mo par heure | **écart** : débit plus haut que prévu |
| D7 | L5 : `vulndb/grype` +0,216 Go, en tête ; les autres dépôts à 0 Go | `vulndb/grype` en tête | tenue (la marche horaire de L3 n'a pas été lue) |
| D6 | répartition sur les 18 h depuis le repère : disque +0,0161 (environ 0,48 Go sur 30 Go) ; Zot 0,217 Go (environ 45 %) ; Prometheus 0,004 Go ; **reste environ 0,26 Go, non mesuré** | Loki cause la plus probable par élimination, sans être nommé | tenue en partie : la base Grype est **nommée** pour environ 45 % ; Loki reste la cause probable du reste, **par élimination seulement** |

**Ce que cela dit** :
- **Base Grype** : une base par jour (environ 0,2 Go) s'ajoute dans `vulndb/grype`. `zot.json` en garde 11, avec un délai de 336 h : la croissance de ce dépôt s'arrête quand la rétention commence à effacer. **La date n'est pas établie** : la combinaison du délai et des 11 étiquettes n'a pas été lue (corrigé après `5d91f986`).
- **Loki** : 72 à 104 Mo par heure envoyés, rétention de 30 jours, rien n'est effacé avant le 31/12. Sa taille sur disque n'est pas mesurée : aucune métrique ne la donne.
- **Marge** : 0,0504 sous l'alerte à 0,8 au dernier point, soit environ 1,5 Go sur un disque de 30 Go. Au rythme des 18 dernières heures (environ 0,48 Go), cela fait environ **56 heures** (1,5 / 0,48 = 3,1 périodes de 18 h). **C'est une extrapolation, pas une mesure** : la base Grype s'arrêtera, et le débit de Loki varie. **Corrigé** après la relecture du conseiller (après `5d91f986`) : la première version disait « environ trois jours », une erreur de calcul.
- **Marche du 04/12 de 20:00Z à 21:00Z (+0,1786), lue ensuite dans les journaux archivés de la 15** (après `5d91f986`) : c'est le plus gros poste, environ 5 Go. Espace libre sur `/` de sc-stockage : 13 326 442 496 octets après K4, 8 866 684 928 après K5, 8 853 774 336 après le retrait (`15-archive-worm/resultats/j7r-place.log`, lignes 1 à 4, 21:21:07Z). **K5 (Rook et Ceph posés, pods sur sc-stockage) a pris environ 4,46 Go sur `/`, et le retrait ne les a pas rendus.** Sa marche horaire tombe dans la fenêtre de K5 (passages de 20:18Z à 21:21Z). Ce que ces 4,46 Go contiennent (images de containerd, données du nœud) **n'est pas lu** : c'est une hypothèse à tester. La marche du 04/12 au 05/12 au premier point de chaque jour (0,4528 puis 0,6817) la contient.
- **Limites** : L3 n'a que 82 points sur 121 (trous de collecte de Zot, non lus) ; la somme par dépôt de Zot peut surcompter (déduplication) ; la taille en octets du disque est un ordre de grandeur ; seul un `du` sur la VM nommerait Loki et la marche du 04/12.

Ces lectures entrent dans le cumul du chantier : segment compté de la réponse « Grafana d'abord » (17:20:52Z) à la question suivante, inscrit dans [`estimation.md`](estimation.md) à la fin de ce segment.

## Suite proposée : lecture par ssh (prédictions écrites avant la question)

Grafana ne peut pas aller plus loin : aucune métrique ne donne la taille de `/var/lib/loki`, et les 4,46 Go de K5 sont hors de Zot. Seule une lecture sur la VM nommerait les deux postes. **Aucun remède n'est proposé avant cette lecture** : rétention, nettoyage ou agrandissement seraient des changements de configuration de la VM, à décider sur l'état lu.

**Lectures demandées** (un script commité avant le passage, relu par le conseiller ; `sur sc-stockage` de `08-trust-plane/commun.sh`, clé des scripts, compte `poc`) :
- `df -B1 /` ;
- `sudo du -x -s -B1` sur `/var/lib/loki`, `/var/lib/prometheus`, `/var/lib/zot`, `/var/lib/rancher/rke2/agent/containerd`, `/var/lib/rook`, `/var/log`, puis `sudo du -x -d 1 -B1 /var/lib` : **tailles et noms de dossiers seulement** ;
- `sudo env CRI_CONFIG_FILE=/var/lib/rancher/rke2/agent/etc/crictl.yaml /var/lib/rancher/rke2/bin/crictl images` (`D_CRICTL` de `08-trust-plane/distro.sh`, ligne 28) : référence et taille des images du nœud.
- **Rien d'autre** : aucun fichier lu, aucun contenu affiché, rien sous `/etc/rancher`, aucune écriture, aucun redémarrage.

**Prédictions**
- **S1** `/var/lib/loki` : entre 0,5 et 3 Go (confiance basse : 72 à 104 Mo par heure envoyés depuis le 01/12 à 17:00Z, compression inconnue).
- **S2** Les images de Rook et de Ceph sont encore dans containerd sur sc-stockage, pour **plus de 2 Go** (confiance moyenne : le retrait n'a pas rendu les 4,46 Go).
- **S3** `/var/lib/rook` vide ou absent (le retrait l'a relevé vide).
- **S4** `/var/lib/prometheus` environ 0,07 Go (L2) ; `/var/lib/zot` autour de 8 Go, moins que la somme par dépôt (déduplication).

## Lecture par ssh : accord et résultats (06/12)

Réponse « **ssh en lecture** », **2026-12-06T17:30:20Z** (heure lue dans le journal de la session). Script [`disque-ssh.sh`](disque-ssh.sh) écrit après l'accord (`be9b88ac`), relu par le conseiller, retouché (`adc9d412` : lecture de `/var/lib` à profondeur 1 **retirée**, car elle n'était pas dans la liste montrée au propriétaire ; `sudo -n` contrôlé ; codes de sortie écrits ; ssh borné à 300 s). Un seul passage, de 17:32:40Z à 17:32:43Z, journal [`disque-ssh.log`](disque-ssh.log) : `df`, six `du` (code 0 chacun), `crictl images` (code 0). Aucun fichier lu, rien sous `/etc/rancher`, aucune écriture.

**Mesures** (octets lus, conversions en Go décimaux) :
- `/` : **31 491 104 768 octets** (la taille réelle, pas 30 Go), 23 639 764 992 utilisés, soit **0,7507**.
- `/var/lib/zot` 7,025 Go ; `/var/lib/rancher/rke2/agent/containerd` 6,328 Go ; `/var/log` **3,194 Go** ; `/var/lib/loki` 0,865 Go ; `/var/lib/prometheus` 0,077 Go ; `/var/lib/rook` 4 096 octets (vide).
- **Somme des six : 17,489 Go. Reste non attribué : 6,151 Go** (système, reste de `/var/lib`, Forgejo, Grafana… non lus : la lecture de `/var/lib` serait une question nommée).
- Images du nœud (20) : `amont/ceph/ceph` 545 MB et `amont/rook/ceph` 566 MB (tailles de `crictl`, qui peuvent différer de la place réelle : le `du` de containerd fait foi), plus les images de RKE2 et de Cilium.

| N° | Prédiction | Mesure | Verdict |
|---|---|---|---|
| S1 | `/var/lib/loki` entre 0,5 et 3 Go | 0,865 Go | tenue |
| S2 | images de Rook et de Ceph encore présentes, plus de 2 Go | présentes ; 1,11 Go selon `crictl` | **présence tenue, taille non tranchée** (corrigé après la relecture du conseiller, après `515e4193`) : `crictl` donne des tailles compressées, qui ne mesurent pas la place sur disque. Indice : Ceph et Rook font 1,11 Go sur environ 2,2 Go d'images compressées du nœud. Borne haute mesurée de ce qu'un retrait rendrait : les 4,46 Go pris par K5 |
| S3 | `/var/lib/rook` vide ou absent | vide (4 096 octets) | tenue |
| S4 | Prometheus environ 0,07 Go ; Zot autour de 8 Go, sous la somme par dépôt | 0,077 Go ; 7,025 Go (somme par dépôt : 8,559 Go) | tenue |

**Nouveau** : `/var/log` pèse 3,194 Go, environ 10 % du système de fichiers. Ce n'était pas prédit. Que journald soit à son plafond par défaut (10 % du système de fichiers) est une **hypothèse** : sa configuration sur la VM n'est pas lue.

**Conversions refaites avec la taille réelle** : la pente des 18 h vaut environ **0,51 Go** ; la marge sous 0,8 vaut **1,55 Go**, soit 3,06 périodes de 18 h, **environ 55 heures** au même rythme. Toujours une extrapolation.

**Ce qui est nommé** : Zot (7,0 Go, dont la base Grype qui grossit chaque jour), containerd (6,3 Go, dont les images de Rook et de Ceph laissées par la 15), `/var/log` (3,2 Go), Loki (0,9 Go, encore en remplissage). **Aucun remède n'est appliqué** : supprimer des images ou changer une rétention est une action sur la VM.

**Retouches après la relecture du conseiller (après `515e4193`)**
- **Loki n'explique qu'une partie de la pente.** 0,865 Go depuis le 01/12 vers 17:00Z (premier point de Prometheus, si le rejeu a aussi vidé Loki) : environ 0,17 Go par jour, soit environ 0,13 Go en 18 h (0,19 Go au débit récent, 103,7 contre 72,4 Mo par heure). Le reste de la pente des 18 h vaut 0,507 − 0,217 (Zot) − 0,004 (Prometheus) = 0,286 Go : **0,10 à 0,16 Go en 18 h restent non attribués** (`/var/log`, containerd, reste non lu).
- **Loki à 30 jours** : au même rythme, environ **5 Go**, pour une marge de 1,55 Go sous l'alerte. C'est une extrapolation, mais c'est le poste qui pèse ; la rétention de 30 jours (D13 de la 19b) est une décision du propriétaire.
- **Nettoyage des images par le kubelet** : aucun seuil n'est réglé dans le dépôt (`image-gc-high-threshold` absent) ; le défaut de Kubernetes est 85 %, au-dessus de l'alerte à 80 %. La configuration en service n'est pas lue.
- **Constat sur la 15 (close)** : son retrait (`bd775aac`) annonce Rook retiré, `/var/lib/rook` vide et 0 objet restant ; il ne parle pas des images du nœud. Les images `amont/ceph/ceph` et `amont/rook/ceph` restent dans containerd sur sc-stockage, et l'espace pris par K5 n'a pas été rendu. La 15 n'est pas réécrite.
- **Écart** : `sudo -n true` (contrôle de sudo) et `sudo -n test -d` (existence des dossiers) ont tourné sur la VM sans figurer dans la liste montrée au propriétaire. Ce sont des contrôles sans lecture de contenu.

## Retrait des deux images de la 15 sur sc-stockage : préparation à sec

Choix « **Retirer les 2 images** », **2026-12-06T17:37:16Z** (heure lue dans le journal de la session). **Ce choix ne vaut que la préparation** : l'action sur la VM attend un accord nommé sur la liste ci-dessous. Rien n'a tourné.

**Images visées**, digests lus dans les journaux de K3 de la 15 (`15-archive-worm/resultats/k3-relecture.log`, lignes 3 et 5), jamais recopiés à la main par le script :
- `sc-stockage.poc.test:5000/amont/rook/ceph@sha256:bf09f463…` ;
- `sc-stockage.poc.test:5000/amont/ceph/ceph@sha256:b2f0255d…`.

**Commandes prévues** (script `disque-images.sh`, écrit après l'accord, commité, relu, puis lancé ; ssh par la forme de `sur()`, clé des scripts, compte `poc`, `sudo -n`, chaque appel borné à 300 s ; **retouché après la relecture du conseiller, après `4c40159f`**) :
1. **Hôte** : lecture anonyme de Zot (`crane digest`) des deux références par digest : présentes. Arrêt fermé sinon, pour que le retrait reste réversible par un nouveau tirage.
2. **Appel ssh 1, lectures** : `sudo -n true` (arrêt si refusé) ; `test -d` de `/var/lib/rancher/rke2/agent/containerd` ; `crictl images -o json` et `crictl ps -a -o json` (identifiants, digests et images des conteneurs, **sans troncature**). La correspondance digest → identifiant se fait sur l'hôte : **une seule image par digest exigée**. Contrôle d'usage sur l'hôte : la liste des conteneurs doit être **non vide** (le nœud en a), et aucun conteneur, en cours ou arrêté, ne doit employer l'identifiant ou le digest d'une image visée. Arrêt fermé sinon : rien n'est retiré.
3. **Appel ssh 2, retrait**, dans le même appel : `df -B1 /` et `du -x -s -B1` de containerd juste avant, puis `crictl rmi <identifiant>` pour les deux identifiants lus à l'étape 2, et rien d'autre.
4. **Appel ssh 3, relevés après** : `df -B1 /` et `du` de containerd toutes les 15 s pendant 3 min (containerd libère les couches après coup), chaque relevé écrit ; `crictl images -o json` sans les deux digests.
5. **Hôte** : lecture anonyme de Zot, les deux références toujours servies.
- **Liste complète des commandes sur la VM** : `sudo -n true`, `test -d`, `crictl images -o json`, `crictl ps -a -o json`, `df -B1 /`, `du -x -s -B1` de containerd, deux `crictl rmi`. **Rien d'autre** : aucun fichier lu, aucune autre image touchée, rien sous `/etc/rancher`, aucun redémarrage, aucune action dans le cluster.
- **Note à la 15** après le passage : une ligne datée dans son README, qui renvoie à ce relevé, sans réécrire la brique.

**Prédictions**
- **R1** Les deux références sont servies par Zot avant et après (lecture anonyme).
- **R2** Liste des conteneurs non vide, et aucun n'emploie les deux images (le retrait de la 15 a supprimé l'espace `rook-ceph`).
- **R3** `crictl rmi` réussit pour les deux ; les autres images (18) restent.
- **R4** Place rendue sur `/` : **au plus 4,46 Go** (borne mesurée de K5) ; estimation de **2 à 3,5 Go**, confiance basse. **La borne basse n'est pas établie** : `crictl` compte chaque image en entier (couches partagées entre Rook et Ceph possibles), containerd peut garder des blobs compressés en plus des couches, et une part des 4,46 Go de K5 a pu aller ailleurs (`/var/log`). Seul le `du` de containerd avant et après tranche. Le ratio du disque passe sous 0,70 si plus de 1,6 Go sont rendus.
- **R5** La pente ne change pas : ce retrait rend une fois de la place, il ne corrige ni la base Grype ni Loki.

**Retour arrière** : un pod qui demanderait ces images les tirerait de nouveau depuis Zot, par digest. Aucun ne doit le faire : la 15 est close.

## Retrait des deux images : accord et résultats (06/12)

Accord « **Lancer le retrait (Reco.)** », **2026-12-06T17:45:02Z** (heure lue dans le journal de la session). Script [`disque-images.sh`](disque-images.sh) écrit après l'accord (`e500e57a`), relu par le conseiller, retouché (`48059e52` : retrait gardé par la mesure d'avant, un `rmi` par image avec son code, relevés dans un seul appel, cinq appels ssh en tout). Un seul passage, de 17:47:49Z à 17:50:51Z, journal [`disque-images.log`](disque-images.log). **0 écart compté par le script** ; l'estimation de R4 est dépassée, sa borne est tenue (corrigé après la relecture du conseiller, après `eb646ed5`).

| N° | Prédiction | Mesure | Verdict |
|---|---|---|---|
| R1 | les deux références servies par Zot avant et après | `bf09f463` et `b2f0255d` servies avant et après (lecture anonyme) | tenue |
| R2 | conteneurs du nœud non vide, aucun n'emploie les images | 9 conteneurs, 0 pour chacune | tenue |
| R3 | deux `rmi` réussis, 18 images restantes | `rmi` code 0 pour les deux ; absentes après ; 18 restantes | tenue |
| R4 | au plus 4,46 Go rendus ; estimation 2 à 3,5 Go | **4,396 Go** (df), 4,388 Go (du de containerd) ; disque **0,7511 → 0,6115** | **borne tenue, estimation dépassée** : la place décompressée était presque toute la place prise par K5 |
| R5 | la pente ne change pas | non mesurée dans ce passage | — |

- La place est rendue **d'un coup** : dès le premier relevé (17:47:51Z), `du` de containerd passe de 6,328 à 1,939 Go et ne bouge plus. `df` varie ensuite de quelques Mo (autres écritures sur la VM).
- **La marge sous l'alerte à 0,8 passe de 1,55 Go à environ 5,94 Go**, soit environ 11,7 périodes de 18 h (environ 8,8 jours) au rythme mesuré avant le retrait : **extrapolation**. Loki pèserait environ 5 Go à 30 jours et la base Grype s'ajoute : la marge rendue est du même ordre. La rétention de Loki (D13 de la 19b) et la taille du disque restent des décisions du propriétaire.
- `date -u` a tourné sur la VM dans la boucle des relevés : utilitaire hors de la liste de l'accord, sans lecture de contenu. Cinq appels ssh en tout.
- Environ 4 min ne sont comptées nulle part (retouche après `515e4193`, de 17:33Z à 17:37:16Z).
- Une note datée est ajoutée au README de la 15, sans réécrire la brique.
