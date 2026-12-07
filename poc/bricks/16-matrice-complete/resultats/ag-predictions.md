# Brique 16 : agrandissement du disque de `sc-stockage`, accord nommé préparé à sec

Écrit le 07/12/2026, à partir de 08:41:01Z, sur « Accord du disque (Reco.) ». C'est la réponse du propriétaire à « Que préparer à sec d'abord ? », qui suit « Agrandir (Reco.) » (envoi 1, 08:33:07Z, [`d12-cadrage.md`](d12-cadrage.md)). Ces réponses ne valent que le choix et la préparation. **Rien n'est lancé** : aucun `virsh`, aucun ssh, aucune requête à Grafana. Le script s'écrira après l'accord, sera commité, relu, puis lancé. La direction a été relue par le conseiller avant l'écriture.

Modèle : l'agrandissement du 20/11, de 20G à 30G à chaud, AG1 à AG5 tenues ([`m1b-carte.md`](../../05-rpm-mock/resultats/m1b-carte.md), lignes 1129 à 1155 ; script [`sc-stockage-agrandir.sh`](../../05-rpm-mock/resultats/sc-stockage-agrandir.sh)). **Ce n'est plus la même VM** : le rejeu de zéro du 01/12 l'a recréée directement à 30G. Sa table de partitions et son système de fichiers se relisent donc dans l'étape `avant`.

## Lu sur l'hôte avant d'écrire (local, sans `virsh` ni sudo)

| Lecture | Valeur | Heure (`date -u` de la même commande) |
|---|---|---|
| Chemin du pool, **déclaré** par `vm.sh` (ligne 22) | `/var/lib/libvirt/supply-chain-poc` | — |
| `df -B1` sur ce chemin | système de fichiers `/` de l'hôte : 40 684 462 080 octets libres sur 184 770 260 992 | 2026-12-07T08:43:31Z |
| `stat` des trois volumes (blocs de 512 octets alloués) | `sc-confiance` 12 889 812 992 octets, `sc-build` 18 007 875 584, `sc-stockage` 20 351 008 768 ; **51 248 697 344 en tout** | 2026-12-07T08:43:34Z |
| `discard` des disques qcow2 | `discard='unmap'` sur les trois (`libvirt/sc-*.xml`, lignes 28 et 29) : l'allocation peut redescendre si l'invité libère des blocs | — |
| Tailles déclarées | 25G, 30G, 30G (`vm.sh`, lignes 25 et 27, RKE2) | — |

Le `df` local confirme que le pool est bien sur le `/` de l'hôte.

Le 20/11, la 05 écrivait « 61G libres sous `/` », sans doute un `df -h`, donc en Gio : 61 Gio font environ 65,5 Go. Il en reste 40,7 Go aujourd'hui. La baisse, d'environ 25 Go, est **lue, non attribuée**.

## La taille se décide sur l'hôte

Les trois qcow2 sont fins et partagent le `/` de l'hôte. Le risque est un `/` plein sur l'hôte, qui figerait les VM.

| Taille de `sc-stockage` | Somme déclarée | Croissance possible (déclaré − alloué) | Libre sur l'hôte | Surengagement au pire |
|---|---|---|---|---|
| 30G (aujourd'hui) | 85 Gio = 91,27 Go | 40,02 Go | 40,68 Go | aucun (0,66 Go de reste) |
| **40G** | 95 Gio = 102,01 Go | 50,76 Go | 40,68 Go | **10,1 Go** |
| 50G | 105 Gio = 112,74 Go | 61,49 Go | 40,68 Go | 20,8 Go |

« Au pire » suppose les trois VM pleines à 100 %, et ne compte ni le surcoût du format qcow2 ni ce que l'hôte écrit lui-même.

**Ce que `sc-stockage` peut réellement prendre à 40G** :

- Elle peut allouer jusqu'à son alerte à 80 % : 0,8 × 42 061 529 088 octets (taille de `/` prévue, AG-4), moins les 20 351 008 768 octets déjà alloués, soit **environ 13,3 Go**.
- C'est un tiers de la place libre de l'hôte. `sc-build` (30G, 18,0 Go alloués) peut encore croître de 14,2 Go au pire.

**Recommandation : 40G**, un pas de +10G comme le 20/11. 50G doublerait le surengagement de l'hôte pour une marge que les quatre cibles ne demandent pas (voir le recalcul plus bas).

**Limite** : le `/` de l'hôte n'est surveillé par rien de ce que le PoC décrit. Les métriques de disque de la 19b (`disque.prom`) sont relevées dans les VM. Un hôte plein ne déclencherait aucune alerte dans Grafana (non lu plus loin).

## Recalcul de la marge (remplace les chiffres à +10G de `p1-marge-0712.md`)

- **Gain du 20/11** : 19 953 → 30 033 Mio pour +10 Gio, soit **10 080 Mio** (10,57 Go), et non 10 Gio entiers.
- **Gain de marge sous l'alerte** : 0,8 × 10,57 = **8,46 Go**, au lieu des 8,6 écrits.
- **Reste pour les quatre cibles** : 5,89 + 8,46 − 4,1 − 2,7 = **7,55 Go**, au lieu des 7,7 écrits. Il vient avant la base Grype jusqu'à son palier, les deux images de build rpm et les itérations. C'est une extrapolation.

## Gestes, un par un (tout ce que l'accord couvrira)

Hôte : `virsh -c qemu:///system`, sans sudo de l'hôte, comme le 20/11. VM : ssh `poc@` sur `sc-stockage` (fonction `sur` de `commun.sh`), sudo du compte `poc` par `sudo -n`. **Rien n'est arrêté ni redémarré.**

**Étape `avant`** (lecture seule) :

1. `date -u` sur l'hôte.
2. `virsh domstate sc-stockage`.
3. `virsh domblkinfo sc-stockage vda` (capacité, allocation).
4. `df -B1` sur le chemin du pool, et `stat` du volume `sc-stockage.qcow2` (lectures locales, comme ci-dessus ; `virsh vol-info` n'apporterait rien de plus).
5. ssh :
   - `date -u` ;
   - `sudo -n true` ;
   - `lsblk -b -n -o NAME,SIZE,TYPE /dev/vda` ;
   - `cat` de `/sys/block/vda/vda*/start` et `/sys/block/vda/vda*/size` (début et taille de chaque partition, en secteurs) ;
   - `findmnt -no SOURCE,FSTYPE /` ;
   - `df -B1 --output=size,used,avail /` ;
   - `command -v growpart resize2fs` ;
   - `systemctl list-units --type=service --state=running --no-legend --plain` (noms seulement) ;
   - `systemctl is-active disque-metriques.timer`.
6. `crane catalog` de Zot, en lecture anonyme (nombre de dépôts).

**Conditions de passage**, écrites ici. Si l'une manque, `agrandir` ne part pas, et l'étape s'arrête avec un compte rendu :

- la VM tourne ;
- la capacité de `vda` vaut 32 212 254 720 octets ;
- `/` est `/dev/vda1`, en ext4 ;
- `vda1` est la dernière partition du disque : début plus taille le plus grand, lu dans `/sys/block/vda/vda*/` ;
- `growpart` et `resize2fs` sont présents ;
- `sudo -n` est accepté ;
- l'hôte a au moins **13,3 Go** libres, ce que `sc-stockage` peut allouer d'ici son alerte après agrandissement à 40G (pour 50G : 0,8 × environ 52,6 Go − 20,35, soit environ **21,8 Go**).

**Étape `agrandir`** :

1. `date -u`.
2. `virsh blockresize sc-stockage vda <taille choisie>` (40G ou 50G).
3. ssh :
   - `sudo -n growpart --dry-run /dev/vda 1` ;
   - `sudo -n growpart /dev/vda 1` ;
   - `sudo -n resize2fs /dev/vda1` ;
   - `date -u`.

   Le code de chaque commande est relevé sans que `errexit` l'emporte : c'est le piège du script du 20/11, où `echo rc $?` n'était jamais atteint si `blockresize` échouait. `growpart --dry-run` ne se lance qu'**après** `blockresize` : avant, il n'aurait rien à agrandir.

   **États intermédiaires** : dans chacun, le script s'arrête et écrit son compte rendu. **Aucune reprise sans le propriétaire.**
   - `blockresize` échoue : rien n'a changé.
   - `blockresize` passe, mais le passage à sec de `growpart` n'est pas conforme (autre partition, « NOCHANGE », code non nul) : le disque est agrandi, la partition non.
   - `growpart` passe, mais `resize2fs` échoue : la partition est agrandie, le système de fichiers non.

**Étape `apres`** : les mêmes lectures qu'`avant`, puis, **quelques minutes plus tard** (délai d'ingestion), deux lectures par le mandataire de Grafana, en comptes seulement :

- Prometheus : `disque_utilise_ratio` de `sc-stockage`, avant et après le geste ;
- Loki : nombre de lignes de `{noeud="sc-stockage", source="journal"}` qui contiennent `growpart`, puis `resize2fs`. Il n'y a pas de filtre `unite` : dans `journal.alloy`, `unite` ne prend l'identifiant syslog que si l'unité systemd est vide, et les commandes lancées par ssh portent une unité `session-N.scope` (relevé de la 19b, `l1-releve.log`, lignes 20 à 47).

**Pas d'étape `retour`** : un système de fichiers ext4 ne se réduit pas à chaud. L'agrandissement ne se défait pas sans arrêt de la VM. **Aucune sauvegarde n'est proposée** (perte de données acceptable en démonstration).

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| AG-1 | `blockresize` rend 0 ; la capacité de `vda` vaut 42 949 672 960 octets (40 × 2³⁰) ; à 50G, 53 687 091 200 | haute |
| AG-2 | `growpart` rend 0, avec « CHANGED: partition=1 » ; le passage à sec qui le précède annonce le même changement | haute si `avant` est conforme |
| AG-3 | `resize2fs` agrandit en ligne (« on-line resizing required ») et rend 0 | haute |
| AG-4 | La taille de `/` passe d'environ 30 033 à environ **40 113 Mio** (gain du 20/11 : 10 080 Mio par pas de 10 Gio ; à 50G, environ 50 193 Mio). L'utilisé ne bouge que des écritures du moment | haute (moyenne sur le chiffre exact) |
| AG-5 | Le ratio d'après vaut l'utilisé lu par `avant`, divisé par la taille d'après. Il passe sous 0,5 si l'utilisé reste sous environ 21 Go ; il valait environ 19,3 Go au relevé de R | haute pour la formule |
| AG-6 | La liste des services actifs et le nombre de dépôts de Zot sont **égaux** avant et après, sans compte fixe | haute |
| AG-7 | L'allocation du qcow2 sur l'hôte ne grandit pas au geste lui-même : le format est fin | moyenne (métadonnées du qcow2) |
| AG-8 | Dans Grafana, quelques minutes après : `disque_utilise_ratio` de `sc-stockage` baisse d'un coup, à la valeur d'AG-5 (minuteur `disque-metriques`, une minute) | haute |
| AG-9 | Dans Loki, sur le journal de `sc-stockage` : au moins une ligne qui contient `growpart` et une qui contient `resize2fs` (journal de la VM collecté par Alloy, `journal.alloy`) | moyenne (format et unité des lignes de sudo non relus) |
| AG-10 | **Limite** : le geste `virsh` de l'hôte ne laisse aucune trace dans Grafana, puisque l'hôte n'est pas collecté. Il n'est consigné que par le journal du script | haute |

### Tolérances des verdicts, écrites avant le lancement (après la relecture du conseiller sur `76b28fbf`)

Le script calcule lui-même chaque verdict :

- **AG-1** : la capacité est égale à 42 949 672 960 octets. Contrôlée juste après `blockresize` ; une capacité différente **arrête** avant toute action sur la partition.
- **AG-2** : la décision suit le **code de retour** de `growpart --dry-run` (0 = changement possible), pas une chaîne attendue, dont la forme exacte en passage à sec n'a jamais été vue. La sortie est écrite au journal.
- **AG-4** : la taille de `/` d'après est comprise entre 40 000 et 40 200 Mio.
- **AG-5** : l'utilisé d'après et l'utilisé d'avant diffèrent de moins de 0,5 Go. Le ratio d'après vaut l'utilisé d'avant divisé par la taille d'après, à 0,01 près.
- **AG-6** : les listes de services actifs sont égales et non vides, et le nombre de dépôts de Zot est égal et non nul. Les différences sont nommées.
- **AG-7** : l'allocation du volume sur l'hôte grandit de moins de 0,1 Go entre `avant` et `apres`.
- **AG-8** : la valeur instantanée de `disque_utilise_ratio{point="/"}` est à 0,01 près de l'utilisé d'après divisé par la taille d'après, et le maximum sur 3 h la dépasse d'au moins 0,1.
- **AG-9** : au moins une ligne pour `growpart` et au moins une pour `resize2fs`, dans le journal de `sc-stockage`, sur 3 h.

## Question 2 du même envoi : `vm.sh`

Le 20/11, `vm.sh` n'avait pas été modifié tout de suite, puis il est passé à 30G (dossier 3 de la 05, [`dossiers-decision.md`](../../05-rpm-mock/resultats/dossiers-decision.md), ligne 142).

- **Option recommandée** : `TAILLE[sc-stockage]=40G` dans `vm.sh`, ligne 25, dans le commit qui consigne le passage, avec son commentaire daté.
- **La valeur suit la taille choisie** (40G ou 50G).
- **Prix d'un refus** : un rejeu de zéro recrée `sc-stockage` à 30G, et la marge redevient celle d'avant.
- **Aucun autre attendu de 30G** : `git grep` de `30G`, `32212254720` et `31491104768` sur `poc`, hors journaux et hors `resultats/`, ne trouve que `vm.sh` (ligne 25) et le README de la 05 (historique).
- **Aucun banc** : `vm.sh creer` ne crée de disque qu'au rejeu, et aucun banc de `vm.sh creer` n'est joué.

## Accord demandé

Un seul envoi, deux questions.

1. **Lancement, avec la taille** : 40G (recommandé) ou 50G. Les gestes sont listés ci-dessus :
   - `virsh` : `domstate`, `domblkinfo`, `blockresize` ;
   - ssh sur `sc-stockage` : lectures, `sudo -n` pour `growpart` et `resize2fs` ;
   - `crane catalog` anonyme ;
   - deux lectures par le mandataire de Grafana.

   Chaque option nomme son surengagement de l'hôte au pire, et rappelle que **l'hôte n'est pas surveillé**.
2. **`vm.sh`** à la même taille, ou non.

## Résultats (07/12/2026)

**Accord** : question à 2026-12-07T08:48:02Z, réponses « **Lancer, 40G (Reco.)** » et « **vm.sh aussi (Reco.)** » à 09:22:41Z (heures du journal de la session).

**Script** :

- [`ag-agrandir.sh`](../ag-agrandir.sh), écrit après l'accord (`76b28fbf`) ;
- relu par le conseiller, qui y a relevé six défauts, dont le code de `resize2fs` masqué par `date` ;
- retouché avant tout lancement (`ab7f936f`), avec les tolérances inscrites plus haut. Ces retouches n'ont pas été relues.

**Passage** :

| Étape | Heure | Code | Journal |
|---|---|---|---|
| `avant` | 2026-12-07T09:27:40Z | 0, conditions 8 sur 8 | [`ag-avant.log`](ag-avant.log) |
| `agrandir` | 09:27:44Z à 09:27:45Z (`blockresize` à 09:27:44Z) | 0 | [`ag-agrandir.log`](ag-agrandir.log) |
| `apres` | 09:27:48Z | 0, 0 écart | [`ag-apres.log`](ag-apres.log) |
| `grafana` | 09:32:53Z (5 min après, délai d'ingestion) | 0, 0 écart | [`ag-grafana.log`](ag-grafana.log) |

Rien n'a été arrêté ni redémarré.

| N° | Mesuré | Verdict |
|---|---|---|
| AG-1 | capacité 42 949 672 960 octets, contrôlée juste après `blockresize` puis dans `apres` | **tenue** |
| AG-2 | passage à sec : « CHANGE: partition=1 … new: size=83623903 », code 0 ; réel : « CHANGED: partition=1 », code 0 | **tenue** |
| AG-3 | `resize2fs 1.47.2` : « on-line resizing required », 10 452 987 blocs de 4k, code 0 | **tenue** |
| AG-4 | `/` : 31 491 104 768 → 42 058 584 064 octets, soit **40 110 Mio** | **tenue** |
| AG-5 | utilisé : 19 551 535 104 → 19 554 906 112 octets ; ratio 0,4649 dans les deux calculs (contre 0,6208 avant) | **tenue** |
| AG-6 | 23 services actifs, mêmes listes avant et après ; 162 dépôts dans Zot avant et après | **tenue** |
| AG-7 | allocation du volume sur l'hôte : +3 559 424 octets (20 285 472 768 → 20 289 032 192) | **tenue** |
| AG-8 | Grafana à 09:32:53Z ([`ag-grafana.log`](ag-grafana.log)) : `disque_utilise_ratio{point="/"}` instantané 0,4649, égal à l'attendu ; maximum sur 3 h 0,6238 | **tenue** |
| AG-9 | Loki, journal de `sc-stockage`, 3 h : 2 lignes avec `growpart` (`session-71.scope`, `session-72.scope` : passage à sec et passage réel), 1 avec `resize2fs` (`session-73.scope`). Les lignes `sudo` sont rangées sous l'unité de session, comme le conseiller l'avait relevé | **tenue** |
| AG-10 | le geste `virsh blockresize` de l'hôte n'apparaît dans aucune source de Grafana (l'hôte n'est pas collecté) ; il n'est consigné que par `ag-agrandir.log` | **limite constatée** (non cherchée dans Grafana au-delà de la 19b) |

**Hôte** : 40 675 508 224 octets libres avant, 40 671 551 488 après.

**Marge** :

- sous l'alerte à 0,8 : 0,8 × 42 058 584 064 − 19 554 906 112 = **14,09 Go**, contre 5,64 Go juste avant le geste ;
- surengagement de l'hôte au pire : environ 10,1 Go, comme prévu. Le `/` de l'hôte reste non surveillé.

**`vm.sh`** : `TAILLE[sc-stockage]=40G` (ligne 25), avec un commentaire daté, dans le commit qui consigne ce passage. L'ADR 0001 (ligne 120) est mis à jour en place. Aucun autre attendu de 30G dans `poc/` ni dans `docs/`, hors historique.

**Vérification complétée après le passage** (relecture du conseiller après `709f9438`) :

- La recherche d'avant la question excluait `*/resultats/*`. Refaite sur `poc` et `docs`, hors journaux seulement, elle ne trouve `30G` que dans l'historique de la 05 : README, `dossiers-decision.md`, `m1b-carte.md`, `m5b-carte.md`, `vm-30g.patch` et `sc-stockage-agrandir.sh`, tous archivés et non joués par le rejeu.
- Aucune empreinte de `vm.sh` n'est épinglée : le sha256 de la version d'avant (`469e3e83…`) n'apparaît nulle part.
- `rejeu.sh` et `m5b-rejeu.sh` ne citent `vm.sh` que pour `detruire`, jamais pour sa taille.
- Les README de la 08 et de la 19b ne donnent pas la taille de `sc-stockage`.
- **« Aucun autre attendu de 30G » tient donc**, cette fois sur une recherche complète.
- **Écart** : le passage à sec de `growpart` a écrit la table de partitions (identifiants GPT) dans `ag-agrandir.log`, ce qui n'était pas annoncé.

