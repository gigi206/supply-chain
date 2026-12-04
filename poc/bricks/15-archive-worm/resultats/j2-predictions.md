# Brique 15, J2 : prédictions (écrites avant la question)

Écrites le 04/12/2026 (2026-12-04T15:47:29Z), après « Ceph (Recommandé) » (point 3, 2026-12-04T15:46:49Z), avant toute question sur J2 et avant le script. Resserrées après relecture du conseiller (après `5557c390`), toujours avant la question : item 5 et R8 ajoutés, R6 réécrite, méthode fixée. J2 n'est pas accordé. Le script sera un **script frère** (`j2-releve.sh`), écrit après l'accord et commité avant le passage.

## Ce que J2 ferait, s'il est accordé

Une lecture à distance, en lecture seule, vers **un seul hôte** : `api.github.com` (`gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire). Dépôt `ceph/ceph`, étiquette `v21.2.0` (la `vX.2.Z` la plus haute relevée par le complément de J1). Pages trouvées par leur chemin dans l'arbre à l'étiquette. Rien n'est téléchargé hors des textes de l'API, rien n'est installé. Les hôtes de distribution que citent ces pages sont **relevés, pas joints** : les joindre sera un autre jalon, sur accord nommé.

1. Déploiement sur un seul hôte : pages de `doc/cephadm` et `doc/install` (installation, conteneurs, paquets, archives, miroirs).
2. Forme de distribution : hôtes de paquets et d'images cités, clés et signatures décrites.
3. Journal des opérations de RGW : pages de `doc/radosgw` (Q4 du complément, non établie).
4. Outil d'administration face à Object Lock :
   - relecture **entière** des lignes du manuel `doc/man/8/radosgw-admin.rst` qui citent `rm`, `purge`, `bypass`, `object lock`, `retention` ou `governance` (lève la borne « 12 lignes sur 15 » du complément) ;
   - source de `radosgw-admin`, trouvé par chemin sous `src/rgw` : chemins de `object rm` et `bucket rm`, et lignes qui citent la rétention ou Object Lock (`retention`, `object_lock`, `ObjectLock`, `bypass_governance`, `COMPLIANCE`), le mot `lock` seul exclu (verrous et « block »).
5. Numérotation des versions : pages trouvées par chemin dans le cache local (`doc/releases/releases.yml`, `doc/dev/release-process.rst`) : ce que veulent dire `X.0.z`, `X.1.z` et `X.2.z`.

**Méthode** (leçon du complément de J1, où Q2, Q5 et Q6 sont restées « en partie ») :
- chaque fichier lu est gardé sous son propre nom dans `~/.cache/supply-chain-poc/15/j2` (plus de fichier écrasé) ;
- pour les items 4 et 5, toutes les lignes du motif sont imprimées ; ailleurs, le total est imprimé à côté de toute coupe ;
- les fichiers trop gros pour la route `contents` sont lus par l'empreinte de leur blob dans l'arbre ; un fichier illisible s'imprime comme tel.

## Prédictions

| N° | Prédiction | Confiance | Item |
|---|---|---|---|
| R1 | La documentation de cephadm décrit une option pour un cluster d'un seul hôte | moyenne | 1 |
| R2 | cephadm déploie Ceph en conteneurs ; la documentation nomme le registre et la forme des étiquettes d'image | haute | 1, 2 |
| R3 | La page des paquets cite un hôte de téléchargement propre au projet et une clé de signature des paquets (fichier `.asc`) | moyenne | 2 |
| R4 | Aucune page lue ne décrit une signature des images de conteneur (cosign ou autre) | basse | 2 |
| R5 | Le journal des opérations de RGW est documenté (option de configuration qui l'active, contenu par requête) | moyenne | 3 |
| R6 | Les chemins `object rm` et `bucket rm` du source de `radosgw-admin` ne font **aucune** vérification de rétention ou d'Object Lock visible dans ce fichier. *Réserve* : une vérification peut se trouver dans les fonctions appelées, hors de ce fichier ; seul l'essai tranche | basse | 4 |
| R7 | Les prérequis d'un hôte cephadm citent un moteur de conteneurs (podman ou docker), python3, systemd et LVM | moyenne | 1 |
| R8 | La documentation dit que `X.0.z` sont des versions de développement, `X.1.z` des candidates et `X.2.z` des versions stables | moyenne | 5 |

**R1, R6, R7 et R8 comptent le plus** : R1 et R7 disent si l'essai tient sur une VM du laptop ; R6 prépare la mesure du point 1 (l'administrateur face à COMPLIANCE) sans la remplacer ; R8 dit quelle version épingler.

## Ce que J2 ne mesure pas

- Aucun hôte de distribution n'est joint : sommes et signatures réelles non vérifiées.
- Aucun comportement : rien n'est installé, aucune suppression n'est tentée.

## Résultats (« Lance J2 (Recommandé) », 2026-12-04T15:51:22Z ; passage de 15:52:19Z à 15:53:05Z, code 0)

Journaux : [`arbre`](j2-arbre.log), [`deploiement`](j2-deploiement.log), [`opslog`](j2-opslog.log), [`admin`](j2-admin.log), [`versions`](j2-versions.log), par [`j2-releve.sh`](../j2-releve.sh), commité avant le passage (`0f929b1d`). D'un trait, sans reprise. Arbres à `v21.2.0` (commit `b060042deb05`) : `doc/` 754 fichiers, `src/rgw/` 606, non tronqués. Fichiers gardés un par un dans `~/.cache/supply-chain-poc/15/j2/fichiers` (hors git).

| N° | Tenue ? | Mesure |
|---|---|---|
| R1 | **Tenue** | `doc/cephadm/install.rst`, lignes 423 à 432 : section « Single Host », drapeau `--single-host-defaults` au bootstrap |
| R2 | **Tenue** | `doc/install/containers.rst`, lignes 22 et 24 : images sur Quay (`quay.io/repository/ceph/ceph`) ; images héritées sur Docker Hub (ligne 48). *Relu en local après le passage* : étiquettes `vRELNUM`, `vRELNUM.2` (« Latest stable release in this stable series »), `vRELNUM.Y.Z`, `vRELNUM.Y.Z-YYYYMMDD` ; `:latest` déconseillé |
| R3 | **Tenue** | `doc/install/get-packages.rst` : clé `https://download.ceph.com/keys/release.asc` (lignes 89 et 97), « Release repositories use the release.asc key to verify packages » (ligne 102), `gpgcheck=1` (lignes 196 à 213) |
| R4 | **Tenue** | Aucune signature d'image dans les six pages : les 13 lignes « signed » de `install.rst` parlent de clés SSH signées par une autorité (lignes 526 à 610) |
| R5 | **En partie** | `doc/radosgw/config-ref.rst`, lignes 208 à 212 : options `rgw_enable_ops_log`, `rgw_ops_log_rados`, `rgw_ops_log_socket_path`, `rgw_ops_log_data_backlog`. Le contenu par requête n'est décrit dans aucune des 76 pages lues |
| R6 | **Tenue pour ce fichier** | `src/rgw/radosgw-admin/radosgw-admin.cc` (12 820 lignes) : `object rm` appelle `rgw_remove_object(…, yes_i_really_mean_it)` (ligne 8813), `bucket rm` appelle `RGWBucketAdminOp::remove_bucket` (lignes 9596 et 9603) ; **0 ligne** du fichier ne cite la rétention, Object Lock, `bypass_governance` ou COMPLIANCE. *Réserve inchangée* : les fonctions appelées ne sont pas lues ; seul l'essai tranche |
| R7 | **Tenue** | `doc/cephadm/install.rst`, lignes 17 à 21 : Python 3, systemd, Podman ou Docker, synchronisation de l'heure (Chrony ou `ntpd`), LVM2 |
| R8 | **En partie** | `doc/dev/release-process.rst`, ligne 93 : « a stable/regular 19.2.2 release of Squid ». `doc/releases/releases.yml` : versions nommées toutes en `X.2.Z`, section `development` en `X.0.Z` et `X.1.Z` (dernière : 15.1.1). **Aucune phrase n'énonce la règle.** Relu en local dans le fichier gardé : à `v21.2.0`, la liste ne contient **aucune version 21** ; la plus récente est Tentacle **20.2.1** du 06/04/2026 (fin de vie prévue le 18/11/2027), alors que l'étiquette `v20.2.5` existe (J1). Le statut de `v21.2.0` n'est pas lu : la liste est en retard à cette étiquette, son silence ne dit rien. *Relu en local* : `containers.rst` nomme `vRELNUM.2` « Latest stable release in this stable series », ce qui appuie la lecture `X.2.Z` = stable sans l'énoncer pour les paquets |

**Le manuel de `radosgw-admin`, relu en entier** (30 lignes du motif sur 1 089) : `bucket rm`, `object rm`, `--purge-objects` (« the bucket removal will also purge all objects in it », ligne 659), `--bypass-gc` (lignes 895 et 902), et aucune ligne sur Object Lock, la rétention ou la gouvernance. La borne « 12 lignes sur 15 » du complément est levée.

**Hôtes cités par les pages de déploiement** (relevés, jamais joints) : `download.ceph.com` (32 mentions), `quay.io` et `quay.ceph.io`, `hub.docker.com`, des miroirs nationaux de `ceph.com`, et d'autres sites de documentation. Joindre l'un d'eux demande un accord nommé.

**Constats**
- La version à épingler pour l'essai n'est pas tranchée par J2 : 20.2.x (Tentacle, dernière liste lue 20.2.1, étiquette 20.2.5) ou 21.2.0 (absente de la liste à sa propre étiquette).
- D'après la documentation, les paquets sont vérifiés par une clé OpenPGP (`release.asc`) ; aucune signature des images n'est documentée. Rien n'est vérifié.
- `object rm` passe `yes_i_really_mean_it` à `rgw_remove_object` (ligne 8813) : une garde existe, sa nature n'est pas lue.

