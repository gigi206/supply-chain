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
