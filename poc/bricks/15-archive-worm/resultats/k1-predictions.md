# Brique 15, K1 : prédictions de la lecture groupée (écrites avant la question)

Écrites le 04/12/2026, après « Rook (Recommandé) » (2026-12-04T16:47:57Z), avant toute question sur K1 et avant le script. K1 n'est pas accordé. Le script (`k1-lecture.sh`, script frère) sera écrit après l'accord et commité avant le passage ; il reprendra `sur()` et les options ssh de [`commun.sh`](../../08-trust-plane/commun.sh) (clé et `known_hosts` du PoC, `StrictHostKeyChecking=yes`) et le `KUBECONFIG` des briques précédentes.

## Ce que K1 ferait, s'il est accordé

Trois lectures, **rien d'écrit nulle part** :

1. **Cluster, par `kubectl` en lecture** (`get`, `describe` ; jamais `exec`, `apply`, `edit` ni `delete`) : nœuds (mémoire allouable, étiquettes, taints, mémoire déjà demandée par les pods), espaces et leurs étiquettes Pod Security, politiques d'admission en service (noms et espaces exclus), présence de Rook (espace `rook-ceph`, ressources `ceph.rook.io`).
2. **`sc-stockage`, par ssh en lecture** : `free -m`, `uname -r`, `modinfo rbd` et `lsmod` (module RBD), `lsblk -o NAME,SIZE,TYPE,FSTYPE` (disques). Aucune commande sous `sudo`, rien n'est chargé.
3. **Registres, par `oras` 1.3.6 sans identifiants** : descripteur, plateformes et referrers de `docker.io/rook/ceph:v1.21.3` (hôte nouveau) ; liste de ses étiquettes pour les objets cosign (`sha256-*.sig`), sans `cosign triangulate`.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| L1 | Rook n'est pas dans le cluster : ni espace `rook-ceph`, ni ressource `ceph.rook.io` | haute |
| L2 | `sc-stockage` a moins de 6 Gio de mémoire allouable, et ses pods en demandent peu (Forgejo et Zot sont des services systemd, hors des pods) | moyenne |
| L3 | `free -m` sur `sc-stockage` montre moins de 3 Gio disponibles | basse |
| L4 | Le module `rbd` existe pour le noyau de `sc-stockage` (`modinfo` le trouve), sans être chargé | haute |
| L5 | `sc-stockage` n'a qu'un disque (`vda` et ses partitions) : aucun disque brut libre | haute |
| L6 | Les politiques en service comprennent `limites-obligatoires`, `images-zot-par-digest`, `zone-confiance` et `zone-build` | haute |
| L7 | Aucun espace hors `kube-system` ne porte l'étiquette Pod Security `privileged` | moyenne |
| L8 | `docker.io/rook/ceph:v1.21.3` est un index multi-architecture, sans referrer ni objet cosign | moyenne |

**L2, L3 et L5 comptent le plus** : ils disent si `sc-stockage` peut porter l'essai, et quel disque K4 devra ajouter.

## Ce que K1 ne mesure pas

- Aucun comportement de Rook ni de Ceph ; rien n'est posé.
- Les nœuds `sc-confiance` et `sc-build` ne sont lus que par `kubectl` (pas de ssh).
