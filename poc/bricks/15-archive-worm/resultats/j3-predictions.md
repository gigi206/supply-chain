# Brique 15, J3 : prédictions (écrites avant la question)

Écrites le 04/12/2026, après J2, avant toute question sur J3 et avant le script. J3 n'est pas accordé. Le script (`j3-releve.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Ce que J3 ferait, s'il est accordé

Une lecture de la distribution réelle de Ceph, en lecture seule. **Listes et manifestes seulement : aucune image, aucun paquet, aucune clé téléchargés.** Hôtes tirés de [`j2-deploiement.log`](j2-deploiement.log), pas de mémoire :

| Hôte | Ce qui est lu | Outil |
|---|---|---|
| `quay.io` | étiquettes de `ceph/ceph` ; manifeste (descripteur et digest) des étiquettes retenues ; existence d'un objet de signature cosign (étiquette `sha256-<digest>.sig`) et des referrers OCI | `oras` 1.3.6 et `cosign` 3.1.4, déjà épinglés dans `mise.toml` (`repo tags`, `manifest fetch --descriptor`, `discover`, `triangulate`) ; rien n'est installé |
| `download.ceph.com` | pages d'index : dossiers `debian-<nom>` et `rpm-<nom>`, noms de code sous `dists/`, présence de `Release`, `Release.gpg` et `InRelease` (taille seulement, pas de contenu) | curl sans `-L` |
| `api.github.com` | à l'étiquette retenue après la lecture de Quay : définition de `rgw_remove_object` et de `RGWBucketAdminOp::remove_bucket` (fichiers trouvés par chemin sous `src/rgw`) ; lignes « minimum » et mémoire de `doc/start/hardware-recommendations.rst` ; si l'étiquette n'est pas `v21.2.0`, relecture des lignes de R1, R6 et R7 | `gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire |

Un dossier de cache par lecture, sous `~/.cache/supply-chain-poc/15/j3` (hors git) ; toutes les lignes des motifs clés imprimées, totaux à côté de toute coupe.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| S1 | Quay porte les étiquettes `v20.2.5` et `v20.2` de `ceph/ceph` | haute |
| S2 | Quay porte une étiquette `v21.2.0` | moyenne |
| S3 | Aucun objet de signature cosign ni referrer OCI pour ces images | moyenne |
| S4 | Les manifestes sont des index multi-architecture (amd64 au moins) | moyenne |
| S5 | `download.ceph.com` a un dossier `debian-tentacle` dont `dists/` contient `trixie` (Debian 13, celle des VM) | basse |
| S6 | Le dépôt deb porte `Release.gpg` ou `InRelease` | haute |
| S7 | La définition de `rgw_remove_object` et celle de `remove_bucket` ne citent ni rétention ni Object Lock | basse |
| S8 | `hardware-recommendations.rst` donne un tableau de minimums par démon, avec une mémoire minimale pour un OSD | moyenne |

**S2, S3, S5 et S7 comptent le plus** : S2 et S5 disent quelle version et quelle forme (image ou paquets) peuvent servir à l'essai ; S3 dit si une image peut être vérifiée comme l'exige le propriétaire ; S7 prépare la mesure du point 1 sans la remplacer.

## Ce que J3 ne mesure pas

- Aucun téléchargement d'image, de paquet ou de clé : aucune signature n'est vérifiée.
- Aucun comportement : rien n'est installé, aucune suppression n'est tentée.
- Ni la version à épingler ni l'emplacement : deux questions au propriétaire, après J3.

## Résultats (« Lance J3 (Recommandé) », 2026-12-04T16:00:57Z ; passage de 16:02:22Z à 16:02:50Z, code 0)

Journaux : [`quay`](j3-quay.log), [`depot`](j3-depot.log), [`code`](j3-code.log), par [`j3-releve.sh`](../j3-releve.sh), commité avant le passage (`2810f70e`). D'un trait, sans reprise. Aucune image, aucun paquet, aucune clé téléchargés.

**Écart, défaut du script** : `cosign triangulate` 3.1.4 est déprécié et écrit un avertissement que le script, qui joint stderr à stdout, a pris dans la référence de l'objet de signature. Les lignes « objet de signature : absent » du journal `quay` **ne valent rien** (l'erreur citée est celle de l'avertissement). À la place, relu en local après le passage (2026-12-04T16:03:35Z, liste d'étiquettes gardée dans `~/.cache/supply-chain-poc/15/j3`, sans réseau) : sur les **424 étiquettes** de `quay.io/ceph/ceph`, **aucune** ne commence par `sha256-` ni ne finit par `.sig`, `.att` ou `.sbom`, forme des objets de cosign rangés par étiquette. Les referrers OCI, eux, sont mesurés par `oras discover` : **0** pour les quatre index.

| N° | Tenue ? | Mesure |
|---|---|---|
| S1 | **Tenue** | `v20.2.5` et `v20.2` : même index, `sha256:4337ac8a…`, 491 octets |
| S2 | **Tenue** | `v21.2.0` et `v21.2` : même index, `sha256:c9e6ed4a…`, 506 octets ; étiquettes `v21`, `v21.1.0` à `v21.1.2` aussi. D'après `containers.rst` (J2), `vRELNUM.2` désigne la dernière version stable de la série : **21.2.0 est publiée comme stable** sur Quay |
| S3 | **Tenue, par la liste et les referrers** | 0 referrer OCI ; aucune étiquette d'objet cosign parmi les 424 (relecture locale, voir l'écart). Aucune signature d'image trouvée |
| S4 | **Tenue** | Index OCI multi-architecture : `linux/amd64` et `linux/arm64` pour les quatre |
| S5 | **Fausse pour Tentacle, tenue pour 21.2.0** | `debian-tentacle/dists/` et `debian-20.2.5/dists/` : `bookworm`, `jammy`, `noble`, **pas de `trixie`**. `debian-21.2.0/dists/` : `bookworm`, `jammy`, `noble` et **`trixie`** (26/10/2026). Les VM sont en Debian 13 (brique 08, README, ligne 23). Dossiers `debian-umbrella` et `rpm-umbrella` datés du 27/10/2026, comme `debian-21.2.0` |
| S6 | **Tenue** | `debian-21.2.0/dists/trixie/` : `InRelease` (8 581 octets), `Release` (7 699), `Release.gpg` (833) ; contenu non lu, signature non vérifiée |
| S7 | **Tenue pour ces deux corps** | `src/rgw/driver/rados/rgw_bucket.cc`, aux deux étiquettes : `rgw_remove_object` (14 lignes) **0** ligne de rétention, d'Object Lock ou de garde ; `RGWBucketAdminOp::remove_bucket` (47 lignes) : 3 lignes, toutes sur `bypass_gc`. *Réserve* : les fonctions qu'ils appellent ne sont pas lues ; le mot `really_mean` n'apparaît pas dans le corps de `rgw_remove_object`, la garde vue à J2 n'y est donc pas nommée ainsi. Seul l'essai tranche |
| S8 | **Tenue** | Tableau « Minimum Hardware Recommendations » (`v21.2.0`, lignes 586 à 658) : `ceph-osd` « >= 4 GB per daemon », « 2-4 GB may function but will be slow », « Less than 2 GB is not recommended » ; `ceph-mon` « >= 5 GB per daemon (large / production clusters need more) » (fin de phrase relue en local), « 100 GB per daemon » de stockage ; `ceph-mds` « >= 8 GiB ». Même tableau à `v20.2.5` |

**Relecture à `v20.2.5`** des lignes de R1, R6 et R7 : `--single-host-defaults` (2 lignes), mêmes prérequis (lignes 18 à 22), `radosgw-admin.cc` (12 404 lignes) sans ligne de rétention ou d'Object Lock.

**Constats**
- **Forme et version** : pour des VM en Debian 13, parmi les trois dossiers deb lus, seul `debian-21.2.0` a des paquets `trixie` ; Tentacle (`debian-tentacle`, `debian-20.2.5`) n'en a pas. `debian-umbrella` n'est pas lu. Les images, elles, existent pour les deux versions, épinglables par digest, **sans signature trouvée**. Les paquets ont un dépôt signé (`Release.gpg`, `InRelease`), non vérifié.
- **Mémoire et disque**, d'après la documentation, relus en local après le passage (2026-12-04T16:08:25Z, fichier gardé `v21.2.0-hw.rst`, lignes 160 à 175 et 586 à 660 ; écart déclaré) : `ceph-osd` 4 Go ou plus par démon (2 à 4 Go « may function but will be slow ») ; `ceph-mon` **5 Go ou plus par démon**, davantage pour les grands clusters ou la production (corrige « 5 Go en production », écrit d'abord) ; stockage du moniteur « 100 GB per daemon » ; OSD : « minimum OSD size of 1 tebibyte », et en dessous de 100 GiB « will not be effective at all ». Le gestionnaire et RGW ne sont pas chiffrés dans ces lignes. La page admet qu'« a sandbox cluster with one OSD built on a laptop » se contente de moins, sans chiffre. Hôte, relu à la même heure : 14 Gio de mémoire disponibles ; disques des VM dans `/var/lib/libvirt/supply-chain-poc` ([`vm.sh`](../../08-trust-plane/vm.sh), ligne 22), sur `/`, **44 Go libres** ; `/home` 92 Go libres. **Les chiffres documentés du disque dépassent ce que l'hôte a de libre.**
- `--single-host-defaults` fixe `osd_pool_default_size = 2` : qu'il faille alors deux OSD n'est pas lu (la page `one-node-cluster` qu'elle cite n'est pas dans les fichiers gardés).
- « 21.2.0 stable » est une lecture : elle repose sur l'alias `v21.2` et sur le tableau de `containers.rst` ; des alias `v20.1` et `v21.1` existent aussi ; `debian-umbrella` porte la même date que `debian-21.2.0` (27/10/2026).
- cephadm exige Podman ou Docker : Podman est « À surveiller, chemin critique » au doc 04 (ligne 137).
- `cosign triangulate` est déprécié en 3.1.4 (« will be removed in v4.0.0 ») : à ne plus employer.

