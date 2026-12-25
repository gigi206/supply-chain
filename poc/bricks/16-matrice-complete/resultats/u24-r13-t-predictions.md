# Brique 16, Ubuntu 24.04, racine Debian 13 : banc de la tâche fusionnée (prédictions)

**État : banc en pod tenu le 25/12, RT-1 à RT-13, 0 écart. Tâche non signée.**

Écrit le 25/12/2026 (2026-12-25T20:24:44Z), à sec, après [L2c](u24-l2c-predictions.md) et l'[essai local de sbuild 0.89.3](u24-sb089-predictions.md). Modèles : `u24-t-banc.sh` (noble) et `d12-t.sh` (Debian 12).

## But

Juger en pod, **avant toute signature**, la [tâche fusionnée](../ubuntu2404/racine-debian13/taches/construire-builder.yaml) : racine trixie de Debian 12 et chroot noble. C'est la première fois que mmdebstrap 1.5.7 bâtit le chroot noble avec `mknod` (risque n° 2 de la [question](u24-sortie2-question.md)).

## Ce que fait le banc

| Pod (espace `builds`) | Contenu |
|---|---|
| `prefetch` trixie (runc) | tâche en service pour la racine : 199 paquets, 133 065 812 octets, depuis `snapshot.debian.org` |
| `prefetch` noble (runc) | tâche noble publiée, liste du chroot seule : 132 paquets, 104 517 806 octets, depuis `snapshot.ubuntu.com` |
| `preparer` (runc) | archives Go et Node, tirées de notre Zot par digest |
| `construire` (Kata, privilégié) | tâche fusionnée, **neuve** |

- Pods nus : ni TaskRun, ni signature, ni écriture dans Zot. Un PVC de 3 Gi. Tout est retiré à la fin, même en échec.
- Chaque prefetch a son sous-dossier, car la tâche refuse un `miroir` déjà rempli. Celui de noble garde l'étiquette `prefetch-noble`, que choisit la politique réseau.
- Les trois VM sont démarrées avant et arrêtées après (celles que le script a démarrées). OpenBao reste scellé : rien n'est signé. Précédent : le passage 3 du banc noble a été joué le 25/12, environ dix minutes après une lecture qui le donnait scellé ([`u24-t-predictions.md`](u24-t-predictions.md)).

## Arrêts avant tout pod

| Contrôle | Seuil | Dernière valeur |
|---|---|---|
| Mémoire disponible de l'hôte, VM éteintes | 37 172 Mo | 37 844 Mo à 20:24:09Z, puis **35 874 Mo à 20:31:18Z : sous le seuil** |
| Place libre de `/home` | 15 360 Mo (seuil de `u24-b.sh`) | 32 599 Mo |
| Place libre de `sc-build` | **5,9 Gio** | 6,2 Gio, annoncés par l'autre session à 19:59Z, non relus |

Le seuil de `sc-build` : la purge des images commence vers 4,4 Gio libres, et le banc en prend environ 1,4 (calcul : 238 Mo de paquets, 102 Mo d'archives, 1 072 Mo d'image, plus les index). **Ce compte omet les images des étapes**, si le nœud doit les tirer de nouveau : elles ne sont peut-être plus en cache. La marge n'est que de 0,3 Gio, sur un chiffre non relu : **cet arrêt est probable**. Le disque se lit par l'API (résumé du kubelet de `sc-build`), et `status.images` du nœud dit quelles images des étapes manquent : leur taille s'ajoute au besoin. Un seuil non tenu arrête le banc sans rien créer.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RT-1 | Les formes passent le `--dry-run=server` | haute |
| RT-2 | Deux prefetchs conformes : 199 et 132 paquets, octets ci-dessus | haute |
| RT-3 | Go (`9849f4e0…`) et Node (`8cca2e7a…`) conformes | haute |
| RT-4 | Cinq témoins réseau en échec (deux DNS, trois TCP) ; cinq workspaces, dont quatre en lecture seule | haute |
| RT-5 | Les deux miroirs revérifiés ; trousseau de deux fichiers | haute |
| RT-6 | **Couche racine `999a0ae4…`, 287 874 560 octets**, celle de Debian 12 | haute |
| RT-7 | `./dev` du chroot vide, avec `mknod` | moyenne |
| RT-8 | **Chroot sans Go ni Node : `835c2f4a…`, 386 048 000 octets** | moyenne |
| RT-8b | Chroot avec Go `978a326a…`, puis avec Go et Node `3ec94193…` (784 138 240 octets) | suit RT-8 |
| RT-9 | **Couche du chroot `5fb368fa…`, 784 148 480 octets**, celle que B a publiée | suit RT-8 ; l'image de l'étape n'est plus celle d'Ubuntu, donc son `tar` non plus |
| RT-10 | **Manifeste `c04cb4ae…`** | moyenne, suit RT-6 et RT-9 |
| RT-11 | Pic du tmpfs entre 1 700 et 2 100 Mo (le plus grand de l'échantillonneur et des relevés d'étape) ; échantillonneur vivant jusqu'au bout | basse |
| RT-12 | Les quatre pods se lisent dans Grafana ; aucun TaskRun ; tout retiré | haute |
| RT-13 | Moins de 20 min hors VM | moyenne |

Le manifeste de RT-10 est calculé par [`u24-r13-manifeste.py`](../u24-r13-manifeste.py) depuis des couches déjà mesurées. La même formule redonne exactement les deux manifestes publiés (`4f4bc2bc…` et `5b257f00…`). Valeur entière : `c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`.

## Issues écrites d'avance

| Issue | Lecture |
|---|---|
| RT-10 tenue | tâche jugée ; la suite est la signature et la publication, sous leur question |
| RT-6 en échec | la fusion a changé la racine : à expliquer avant toute suite |
| RT-7 ou RT-8 en échec | 1.5.7 se comporte autrement avec `mknod` : la différence se lit entrée par entrée ; rien n'est signé |
| RT-8 tenue, RT-8b ou RT-9 en échec | le `tar` de Debian 13 assemble autrement que celui d'Ubuntu : la première étape en écart le dit ; le chroot reste bon, le digest attendu change, à décider |
| Mémoire ou `/home` sous le seuil | rien n'est démarré ; seuils relus toutes les 5 min, 2 h au plus, puis abandon et compte rendu |
| `sc-build` sous le seuil | aucun pod ; les VM démarrées sont arrêtées ; libérer de la place est une nouvelle question |

## Portée de l'accord demandé

- **Compris** : écrire le script, le commiter, le faire relire, puis le lancer ; démarrer et arrêter les trois VM ; les quatre pods et le PVC ; les téléchargements depuis les deux hôtes nommés ; les lectures de notre Zot, du kubelet de `sc-build` et de Grafana.
- **Compris** : l'attente bornée des seuils de l'hôte (2 h au plus). Aucun seuil n'est abaissé.
- **Compris si l'option le nomme** : une relance, si l'échec vient du réseau ou d'un défaut de lecture du script, sans toucher à la tâche.
- **Non compris** : signature, publication dans Zot, descellement d'OpenBao, toute retouche de la tâche.

## Relectures

Relu par le conseiller le 25/12, **après** le commit `bbd2f781`. Suites : étape `sec` ajoutée, témoins intermédiaires (RT-8b), seuil de `/home` aligné, réserve sur `sc-build`. Ces retouches ne sont pas relues.

## Étape `sec`, sur l'hôte et hors réseau (prédictions, 2026-12-25T20:29:54Z)

[`u24-r13-sec.sh`](../u24-r13-sec.sh) joue le script de la tâche **en entier**, dans une copie du substitut trixie (mmdebstrap 1.5.7, `tar` 1.35). Il est lancé au titre de l'accord du 18/11. Il pose le marqueur que le banc exigera.

**Deux doublures**, faute des 199 paquets trixie en cache : la racine n'est pas bâtie (ses arguments sont relevés) et l'amorce n'est pas installée.

Déjà mesuré par [BE1b](u24-be1b.log) : mmdebstrap 1.5.7, avec `--keyring` et **sans** `mknod`, donne `835c2f4a…`. Si RT-8 échoue en pod, `mknod` ou Kata seront donc les premiers suspects.

| N° | Prédiction | Confiance |
|---|---|---|
| RS-0 | Aucun `bookworm` ; image de Debian 12 ; paramètres déclarés, lus et passés identiques ; syntaxe | haute |
| RS-1 | Script : code 0 ; `lo` seule ; cinq témoins réseau en échec | moyenne-haute |
| RS-2 | Arguments de la racine **identiques** à ceux de Debian 12, SDE et TMPDIR compris | haute |
| RS-3 | 132 paquets revérifiés ; trousseau de deux fichiers | haute |
| RS-4 | `./dev` vide, une ligne `--skip` | haute |
| RS-5 | `835c2f4a…`, `978a326a…`, `3ec94193…` | haute, haute, moyenne |
| RS-6 | Couche du chroot `5fb368fa…`, 784 148 480 octets | moyenne |
| RS-7 | Manifeste égal à celui de la formule, avec la couche racine doublée ; quatre blobs | haute |
| RS-8 | Échantillonneur vivant jusqu'au bout | moyenne-haute |
| RS-9 | `06/lintian/chroot` inchangé ; dossier de travail effacé | haute |

**Ce que `sec` ne juge pas** : `mknod`, Kata, la racine réelle, l'amorce, les montages de Tekton.

### Passage 1 de `sec` (25/12/2026) : tout conforme, sauf un critère mal choisi

De 20:29:56Z à 20:30:26Z, sur `a291bfe6` ([journal](u24-r13-sec-passage1.log)) : 25 OK, 1 KO.

**Le KO de RS-8 vient de mon critère**, pas de la tâche. J'exigeais que le pic de l'échantillonneur (1 458 Mo) atteigne le plus haut relevé d'étape (1 496 Mo). À un relevé par seconde, il peut manquer un maximum bref. Ce que RS-8 prédisait est tenu : 25 relevés en 26 s, jusqu'au bout. Le critère devient un simple relevé, **changé après avoir vu le résultat** ; la tâche ne change pas. RT-11 est précisée de même. Rejeu, car le marqueur n'est posé qu'à zéro KO.

### Passage 2 de `sec` (25/12/2026) : tenue, marqueur posé

Fin à 20:31:18Z, sur `c1f9b95b` ([journal](u24-r13-sec.log)) : 25 OK, 0 KO. **RS-0 à RS-9 tenues** ; les lignes de RS-1 à RS-7 sont identiques à celles du passage 1.

- Le script fusionné, joué en entier avec mmdebstrap 1.5.7 et le `tar` de Debian 13, redonne `835c2f4a…`, `978a326a…`, `3ec94193…`, puis **la couche publiée `5fb368fa…`**. Le changement d'image de l'étape ne change donc pas l'assemblage.
- Les arguments de la racine sont ceux de Debian 12, à l'octet.
- Le pic de l'échantillonneur varie de 1 458 à 1 040 Mo d'un passage à l'autre : il vit jusqu'au bout, mais il manque des maximums. Le plus haut relevé d'étape (1 496 Mo, sans la racine réelle) est plus sûr.

**Reste au banc** : `mknod` et Kata, la racine réelle, l'amorce, les montages, les deux prefetchs. RT-8b et RT-9 passent à « haute, si RT-8 est tenue ».

### Contrôle du substitut, et suites de la seconde relecture (2026-12-25T20:36:21Z)

Relu par le conseiller **après** le commit `e9bc5b6b`. Les ajouts ci-dessous et ceux de la portée ne sont pas relus.

- **Le substitut contient plus de paquets que la vraie graine** (lintian et ses dépendances). Ce que la tâche fusionnée emploie en plus de celle de Debian 12 est donc confronté aux 199 paquets de la racine réelle ([pipeline de Debian 12](../debian12/pipelines/builder-sbuild.yaml)) : `xz-utils 5.8.1-1+deb13u1`, `tar 1.35+dfsg-3.1` et `dpkg 1.22.22` y sont, **aux mêmes versions** que dans le substitut. `INCLURE` n'a pas à changer.
- **Marqueur** : le banc refusera une tâche d'un autre sha256 que `64a4cbe5…`. Toute retouche de la tâche rejoue `sec`.
- **Pipeline** : elle n'est pas écrite. Le banc lira donc ses paramètres dans les journaux, les listes et la pipeline de Debian 12. L'écriture de la pipeline, puis sa comparaison avec les valeurs du banc, viendront avant toute signature.
- **OpenBao scellé** : que le passage 3 ait tourné ainsi est **déduit** d'une lecture faite environ dix minutes avant, pas mesuré pendant.

## Accord et script du banc

**« Lancer le banc (Reco.) »** : réponse « 1 » le 2026-12-25T20:37:57Z, question à 2026-12-25T20:36:42Z (journal de la session).

Script : [`u24-r13-t.sh`](../u24-r13-t.sh), écrit après l'accord. Contrôles locaux joués à 20:41:18Z (`SEC=oui`), conformes. **Fermeture éprouvée sur une copie**, avec de faux `kubectl` et `virsh` : échec d'un pod, objets restants, API muette, arrêt de l'unité. Dans les deux cas où le retrait n'est pas confirmé, les VM restent allumées, et c'est dit.

Deux précisions sur le disque de `sc-build` : le seuil de purge est **lu** dans la configuration du kubelet, et une image absente du nœud compte pour 2 fois la taille de ses couches (4 fois si elles sont compressées), majorant choisi, non mesuré.

### Retouches du script après relecture (25/12/2026)

Relu par le conseiller **après** le commit `2a42607f` ; les retouches ci-dessous ne sont pas relues.

- **VM** : l'état est relu à chaque tour d'attente et juste avant chaque démarrage. Seules les VM que ce script a vraiment démarrées seront arrêtées ; avant, une VM allumée entre-temps par une autre session aurait été éteinte.
- **Pièces** : si la tâche échoue après le chroot, ou si une couche diffère, les journaux de mmdebstrap et la liste des entrées sont gardés dans le cache, et les écarts avec `a1` sont affichés.
- **DNS** : attente propre au banc rétablie devant les deux prefetchs, avec la mesure « résolu au premier essai ».
- **Images** : `nodeStatusMaxImages` est lu. Si la liste du nœud est pleine et qu'une image pourrait y manquer pour cette raison, un arrêt sur la place est dit « non concluant ».

**Ce qui a été éprouvé, avec quelles doublures.** Le premier essai de fermeture doublait aussi le démarrage des VM et la lecture du disque, ce que je n'avais pas dit. Un second essai les joue, avec de faux `virsh`, `kubectl`, `crane`, `curl` et `sleep`, et une mémoire simulée : images présentes, absentes, liste pleine, manifeste illisible, seuil manqué puis tenu avec une VM allumée entre-temps. Six cas sur six conformes. **Rien de cela n'a touché le cluster.**

## Résultat du banc (25/12/2026) : tenu, 0 écart

Passage unique, de 20:47:38Z (seuils) à 20:59:41Z, sur `6f86264a` ([journal](u24-r13-t-passage1.log)). La relance n'a pas servi.

| N° | Mesure |
|---|---|
| RT-1 | cinq objets admis à blanc |
| RT-2 | trixie : 199 paquets, 133 065 812 octets, 193 s ; noble : 132 paquets, 104 517 806 octets, 44 s ; DNS au premier essai |
| RT-3 | archives Go et Node conformes |
| RT-4, RT-5 | cinq témoins réseau en échec ; miroirs, archives et trousseau revérifiés |
| RT-6 | couche racine **`999a0ae4…`**, celle de Debian 12 |
| RT-7 | `./dev` vide, **avec `mknod`, sous Kata** |
| RT-8, RT-8b | `835c2f4a…`, `978a326a…`, `3ec94193…` |
| RT-9 | couche du chroot **`5fb368fa…`**, celle que B a publiée |
| RT-10 | manifeste **`c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`**, prédit avant le banc |
| RT-11 | pic de 1 771 Mo, 167 relevés en 179 s : l'échantillonneur corrigé tient jusqu'au bout |
| RT-12 | quatre pods dans Loki ; aucun TaskRun |
| RT-13 | 493 s hors démarrage des VM |

- **Risque n° 2 levé** : mmdebstrap 1.5.7 avec `mknod` donne le même chroot au bit près.
- **Disque de `sc-build`** : 6 335 Mio libres avant le banc, images déjà présentes ; non relu après.
- Mémoire de l'hôte : 16 606 Mo au minimum. Pods et volume retirés à 20:58:07Z, les trois VM éteintes sans rien forcer.

**Non établi** : la tâche dans un vrai TaskRun (montages et entrée standard de Tekton), la provenance, et toute construction de deb avec cette image.
