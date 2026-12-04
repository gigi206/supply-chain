# Brique 15, K4 : prédictions de la relecture du disque (écrites avant la question)

Écrites le 04/12/2026, après K3, avant toute question sur K4.

## Ce qu'est K4

Ajouter **un disque brut à la VM `sc-stockage`**, pour l'OSD de Rook. Le propriétaire l'a écrit (« il faut juste déclarer un disque brut pour l'osd », 16:43:11Z) ; le geste passe par libvirt, que la session n'emploie pas : **c'est le geste du propriétaire**.

Ce que la session demande, pour un essai dimensionné pour le test :

- **Taille : 10 Gio** (bac à sable). La documentation de Rook gardée ne donne pas de minimum (une page cite un OSD de 10 Go en exemple seulement) : **minimum non lu**.
- **Disque vierge** : ni partition, ni système de fichiers (prérequis de Rook, relevé Rook, V3).
- **Bus virtio, avec un numéro de série** (par exemple `rook-osd-1`) : la VM le verra sous un chemin stable `/dev/disk/by-id/virtio-<série>`. La page de la ressource CephCluster gardée (`ceph-cluster-crd.md`, ligne 323) dit que le champ `name` d'un disque accepte aussi le chemin udev complet. Le paramètre `DISQUE` de K2 vaudra ce chemin, plutôt que `vdb`, qui dépend de l'ordre de détection ; J7 effacera le bon disque.

**Alternative lue, non recommandée : un périphérique de boucle.** Elle éviterait libvirt, mais demande sudo sur la VM, prend un fichier sur les 13,3 Go libres partagés avec Zot et Forgejo, et passe par le réglage `ROOK_CEPH_ALLOW_LOOP_DEVICES`, que Rook réserve aux clusters de test (une assertion de K2 serait à inverser).

## Relecture, une fois le disque ajouté

Une seule lecture par ssh sur `sc-stockage`, sans sudo : `lsblk -o NAME,SIZE,TYPE,FSTYPE,SERIAL`, liste de `/dev/disk/by-id/`, `df` de `/`. La réponse « disque ajouté » vaudra accord pour cette seule lecture.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| Y1 | `lsblk` montre un second disque (`vdb`) de 10 Gio, de type `disk`, sans partition ni système de fichiers | haute |
| Y2 | `/dev/disk/by-id/` porte un lien `virtio-<série>` vers ce disque | moyenne |
| Y3 | `vda` est inchangé et la place libre de `/` reste autour de 13,3 Go | haute |

## Lu en local avant K5 (fichiers du dépôt, pas l'état en service)

- **Tirage depuis Zot sur `sc-stockage`** : la 08 a posé la CA du PoC et `registries.yaml` sur les trois nœuds ([`stockage.sh`](../../08-trust-plane/stockage.sh), lignes 16 et 202) ; K1 n'a vu sur `sc-stockage` que Cilium et CoreDNS, aucun tirage depuis Zot n'y est mesuré. K5 s'arrêtera sur un échec de tirage, lu par champs choisis (jamais `describe`).
- **Rétention de Zot** ([`zot.json`](../../08-trust-plane/stockage/zot.json) du dépôt) : la règle générale (`**`) garde les manifestes sans étiquette (`deleteUntagged: false`) et les referrers ; les deux copies de K3, sans étiquette, ne sont pas ramassées.

## Changement : la session ajoute le disque (« ajoute toi le disque », 2026-12-04T20:08:29Z)

Demande explicite du propriétaire pour cet outil : la session emploie `virsh` (`qemu:///system`, compte du propriétaire dans le groupe `libvirt`, sans sudo). **Lu avant d'écrire, sans rien changer** : `sc-stockage` tourne, un seul disque (`vda`, volume `sc-stockage.qcow2`, virtio, sans numéro de série) et le CD de graine (`sda`) ; pool `supply-chain-poc` (`/var/lib/libvirt/supply-chain-poc`), 91,26 Gio disponibles.

Geste écrit d'avance (script `k4-disque.sh`, commité avant le passage) :
1. Volume `sc-stockage-rook-osd.qcow2` de 10 Gio, format qcow2 (alloué au fil de l'eau), dans le pool `supply-chain-poc`.
2. Attaché à chaud et dans la configuration persistante (`attach-device --live --config`), déclaration [`rook/disque-osd.xml`](../rook/disque-osd.xml) : virtio, cible `vdb`, numéro de série `rook-osd-1`, sans redémarrer la VM.
3. Relecture : `domblklist` et `vol-info` côté hôte ; par ssh sur `sc-stockage`, sans sudo : `lsblk`, `/dev/disk/by-id/`, `df` de `/`.

Retrait à J7 : `detach-device --live --config` puis suppression du volume.

| N° | Prédiction | Confiance |
|---|---|---|
| Z1 | Le volume est créé à 10 Gio de capacité, avec une allocation de moins de 1 Mio | moyenne |
| Z2 | L'attachement à chaud réussit sans redémarrage ; `domblklist` montre `vdb` | haute |

Y1 à Y3 restent celles écrites plus haut.
