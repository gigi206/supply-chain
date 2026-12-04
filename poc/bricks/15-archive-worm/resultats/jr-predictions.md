# Brique 15, relevé Rook : prédictions (écrites avant la question)

Écrites le 04/12/2026, après les deux messages du propriétaire sur Rook (16:19:15Z) et sur une seule VM (16:21:16Z), avant toute question et avant le script. Le relevé n'est pas accordé. Le script (`jr-releve.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Ce que le relevé ferait, s'il est accordé

Une lecture à distance, en lecture seule, vers **un seul hôte** : `api.github.com` (`gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire). Dépôt `rook/rook`, à sa dernière release. Pages et exemples trouvés par leur chemin dans l'arbre à l'étiquette ; chaque fichier gardé sous son nom dans `~/.cache/supply-chain-poc/15/jr` (hors git) ; toutes les lignes des motifs clés imprimées. Rien n'est installé, rien n'est lu dans le cluster.

1. Santé : release, commits, comptes de fusion (comptés), SECURITY.md, avis ; signatures des images ou des releases décrites.
2. Prérequis : disques des OSD (périphérique brut, partition, volume persistant), noyau, modules.
3. Privilèges : pods privilégiés, `hostNetwork`, `hostPath`, niveau Pod Security demandé pour l'espace de Rook.
4. Exemple d'un seul nœud (fichier d'exemple de test) et exemple d'object store.
5. Object Lock : champ de la ressource d'object store, ou rien (verrou par l'API S3).
6. Versions de Ceph prises en charge (21.2 comprise ou non).

## Prédictions

| N° | Prédiction | Confiance | Item |
|---|---|---|---|
| V1 | Rook a publié une release dans le dernier mois (v1.21.3 du 24/11 au relevé B9) | haute | 1 |
| V2 | Les exemples de Rook comprennent un cluster de test d'un seul nœud | haute | 4 |
| V3 | Les OSD demandent un périphérique brut, une partition ou un volume persistant en mode bloc ; pas de dossier | moyenne | 2 |
| V4 | L'opérateur ou les OSD tournent en pods privilégiés, ou avec `hostPath` ou `hostNetwork` ; la documentation demande le niveau Pod Security `privileged` pour l'espace de Rook | moyenne | 3 |
| V5 | La ressource d'object store n'a aucun champ Object Lock : le verrou se pose par l'API S3 (comme le relevé B9) | moyenne | 5 |
| V6 | Rook prend en charge Ceph 21.2 (Umbrella) | moyenne | 6 |
| V7 | Les images de Rook sont signées (cosign ou autre), d'après sa documentation ou ses releases | basse | 1 |

**V3 et V4 comptent le plus** : un pod privilégié ou un disque brut demandent des exemptions dans le cluster durci (`cis`) et un disque ajouté à une VM, chacun sous son propre accord. V2 dit si un seul nœud est prévu par Rook lui-même.

## Ce que le relevé ne mesure pas

- L'état du cluster (Rook présent ou non) : non relu.
- Le gain de mémoire ou de disque d'une seule VM : non chiffré.
- Aucun comportement face à COMPLIANCE.

## Résultats (« Relevé Rook (Recommandé) », 2026-12-04T16:33:09Z ; passage de 16:34:24Z à 16:37:00Z, code 0)

Journaux : [`sante`](jr-sante.log), [`arbre`](jr-arbre.log), [`prerequis`](jr-prerequis.log), [`privileges`](jr-privileges.log), [`exemples`](jr-exemples.log), [`objectlock`](jr-objectlock.log), [`versions`](jr-versions.log), [`signatures`](jr-signatures.log), par [`jr-releve.sh`](../jr-releve.sh), commité avant le passage (`507fab0f`). D'un trait, sans reprise. `api.github.com` seul : l'appel à Scorecard, d'abord écrit dans le script, a été retiré avant le commit, l'accord ne nommant que cet hôte. Rook `v1.21.3` (commit `0338330b4840`), 1 376 fichiers ; 186 pages et exemples lus sur 186.

| N° | Tenue ? | Mesure |
|---|---|---|
| V1 | **Tenue** | `v1.21.3` du 24/11/2026 ; 31 releases en un an ; release sans pièce attachée |
| V2 | **Tenue** | `deploy/examples/cluster-test.yaml` : 1 moniteur et 1 gestionnaire (`count: 1`, `allowMultiplePerNode: true`, lignes 25 à 31), `osd_pool_default_size: "1"` (ligne 73), pool de taille 1 avec `requireSafeReplicaSize: false` (lignes 93 et 94), `useAllNodes` et `useAllDevices` (lignes 43 et 44), image `quay.io/ceph/ceph:v20` (ligne 18). `object-test.yaml` : pools de taille 1, une instance RGW sur le port 80 |
| V3 | **Tenue** | `prerequisites.md`, lignes 20 à 22 : périphériques bruts, partitions brutes ou volumes logiques LVM, **sans système de fichiers** ; OSD sur PVC aussi (ligne 26). Démon udev requis sur les nœuds de stockage, `/run/udev` monté dans les pods d'OSD (ligne 84) ; module noyau RBD requis (ligne 92) |
| V4 | **En partie** | **`hostPath`** : `dataDirHostPath` (`/var/lib/rook`) pour les moniteurs et les OSD (`ceph-cluster-crd.md`, ligne 36 ; exemples, ligne 16 ou 40) ; `/run/udev` de l'hôte dans les OSD. **`privileged`** n'est écrit que pour OpenShift avec SELinux (`ROOK_HOSTPATH_REQUIRES_PRIVILEGED`, `false` par défaut, `operator.yaml`, ligne 241 ; `ceph-openshift.md`, ligne 33). **Aucune ligne sur le niveau Pod Security** dans les 96 pages. *Lecture de la session, non lue chez Rook* : un volume `hostPath` est refusé par le niveau Pod Security `baseline`, donc l'espace de Rook demanderait une exemption dans le cluster durci |
| V5 | **Tenue** | Aucun champ Object Lock dans la ressource d'object store : seul `versioningEnabled`, pour l'API Swift (`ceph-object-store-crd.md`, ligne 181) ; la « bucket retention policy » des OBC est la politique de reprise de la classe de stockage (lignes 91 et 346), pas un verrou |
| V6 | **Fausse, et contradictoire** | `maintenance-and-support.md`, ligne 32 : Rook 1.21 prend en charge « Squid v19.2.0+, Tentacle v20.2.1+ » (pas Umbrella) ; mais `cluster.yaml`, ligne 25 : « Currently Squid, Tentacle, and Umbrella are supported ». Image par défaut de l'exemple : `quay.io/ceph/ceph:v20.2.4` (ligne 24). Tentacle v20.2.0 « not recommended » (corruption de données avec la lecture par affinité) |
| V7 | **Non établie** | Aucune page ne décrit une signature des images ou des releases de Rook (les 2 lignes du motif parlent d'autre chose) |

**Santé, comptée (aucun nom)** : 505 commits en 90 jours (3 sans compte lié), 46 comptes humains, le plus actif à 32 % ; 6 comptes de fusion sur les 100 dernières PR, le premier à 40 ; SECURITY.md à la racine ; 0 avis publié par l'API GitHub.

**Constats**
- Avec Rook, l'essai tient sur **un seul nœud** d'après ses propres exemples (1 moniteur, 1 gestionnaire, pools de taille 1, OSD sur chaque disque libre du nœud) et **n'a pas besoin de paquets Debian** : seule l'image de Ceph (Tentacle 20.2.x, épinglable par digest, sans signature trouvée à J3) et celle de l'opérateur (signature non documentée).
- Il demande en revanche, sur le nœud choisi : **un disque brut ajouté à la VM** (changement de la configuration de la VM), le module RBD, udev, et des volumes `hostPath`, donc une exemption Pod Security et sans doute Kyverno dans le cluster durci (non relu).
- Le verrou se pose par l'API S3 de RGW, comme avec cephadm : l'essai J6 reste le même.

