# Brique 15, J7 : retrait de l'essai (prédictions écrites avant la question)

Écrites le 04/12/2026, après l'audit de J7, avant toute question sur le retrait et avant son script. Rien n'est accordé. Le script (`j7-retrait.sh`, script frère) sera écrit après l'accord et commité avant le passage ; il reprendra l'étape `retrait` de `k5-pose.sh` et `restaurer` de `k5-hosts.sh`, et ajoutera le retrait du disque (absent de `k4-disque.sh`).

## Gestes, dans l'ordre

0. **Contrôles avant** : compteur de lignes perdues de l'Alloy de `sc-stockage` (les pertes ont-elles cessé ?) ; empreintes des rendus de K2 dans le cache égales à celles du journal `deriver` du passage 5 (`delete -f` relit ces fichiers).
1. **Rook** (accord : objets du cluster) : `cleanupPolicy` à `yes-really-destroy-data` ; suppression de l'object store, de ses comptes et du `CephCluster` **pendant que l'opérateur tourne** ; **attente de la fin des jobs `rook-ceph-cleanup`** (page de retrait de Rook gardée, ligne 67) ; puis opérateur, rôles, CRD et espace.
2. **Politique** : `pods-isolation` reposée depuis le fichier de la 08 (`kubectl apply -f`, politique prête), **prouvée par l'égalité des `spec`** et l'absence de sélecteur d'espace.
3. **`/etc/hosts` de `sc-stockage`** (sudo) : copie d'origine reposée, **prouvée par l'empreinte `1f908d57…`**.
4. **Disque** (`virsh`) : `detach-device --live --config` de `rook/disque-osd.xml`, puis suppression du volume `sc-stockage-rook-osd.qcow2` ; `vdb` absent de la VM.
5. **`pods.alloy`** (sudo, redémarrage d'Alloy), **en dernier**, pour que le retrait lui-même soit dans Loki. *Recommandé : le retirer* (la 19b est close et sa ligne 262 est ce que rejoue le rejeu ; le garder sans la changer serait une dérive silencieuse). Le trou de collecte des pods de `sc-stockage` est inscrit comme constat et comme prérequis de l'ADR 0006. Les lignes de J6 restent consultables dans Loki jusqu'à la fin de sa rétention (720 h, vers le 03/01/2027).

**Hors du retrait** : les deux dépôts de Zot (`amont/rook/ceph`, `amont/ceph/ceph`), retirés seulement sur demande ; les images décompressées sur le nœud (environ 4,46 Go), que la suppression de Rook ne rend pas : leur purge demanderait sudo sur la VM (`crictl rmi`), geste non proposé ici.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| F1 | Les pertes de lignes ont cessé : le compteur `ingester_error` n'a pas bougé depuis 21:01:30Z | moyenne |
| F2 | Les empreintes des rendus de K2 dans le cache sont celles du passage 5 | haute |
| F3 | Les jobs `rook-ceph-cleanup` se terminent ; `/var/lib/rook` est vide ou absent sur le nœud | moyenne |
| F4 | L'espace `rook-ceph` disparaît sans rester en `Terminating` ; aucun des 36 objets de portée cluster de l'inventaire de K2 ne reste | moyenne |
| F5 | `pods-isolation` en service redevient égale au fichier de la 08, sans sélecteur d'espace | haute |
| F6 | `/etc/hosts` de `sc-stockage` retrouve l'empreinte `1f908d57…` | haute |
| F7 | Le disque se détache à chaud, `vdb` disparaît de la VM, le volume est supprimé du pool | haute |
| F8 | Après le retrait de `pods.alloy` et le redémarrage d'Alloy, plus aucune ligne de pod de `sc-stockage` n'arrive dans Loki | haute |
| F9 | La place libre de `/` sur `sc-stockage` ne remonte pas au niveau d'avant K5 (images toujours là) | haute |

## Ce qui reste ouvert sur « Pas maintenant »

L'exclusion de `pods-isolation` pour `rook-ceph`, l'espace `privileged`, Rook en service sur `sc-stockage`, la correction temporaire de `/etc/hosts`, le disque, `pods.alloy`.

## Résultats (« Complément puis retrait », 2026-12-04T21:10:37Z ; passage de 21:16:20Z à 21:21:07Z, 0 échec)

Journaux : [`avant`](j7r-avant.log), [`rook`](j7r-rook.log), [`politique`](j7r-politique.log), [`hosts`](j7r-hosts.log), [`disque`](j7r-disque.log), [`alloy`](j7r-alloy.log), [`place`](j7r-place.log), par [`j7-retrait.sh`](../j7-retrait.sh), commité avant le passage (`b36a514e`). D'un trait, sans reprise.

| N° | Tenue ? | Mesure |
|---|---|---|
| F1 | **Tenue** | Compteur `ingester_error` de l'Alloy de `sc-stockage` : 15 933, inchangé depuis 21:01:30Z : les pertes ont cessé |
| F2 | **Tenue** | Empreintes des cinq rendus du cache égales à celles du passage 5 de K2 |
| F3 | **Tenue** | Object store et comptes supprimés en 81 s, `CephCluster` en 10 s, jobs de nettoyage terminés en 20 s ; `/var/lib/rook` présent mais **vide** (0 entrée) |
| F4 | **Tenue** | Espace `rook-ceph` absent en 10 s, sans rester en `Terminating` ; **0 objet restant** sur les 36 de l'inventaire de K2 |
| F5 | **Tenue** | `pods-isolation` reposée : `spec` égale au fichier de la 08, aucun sélecteur d'espace |
| F6 | **Tenue** | `/etc/hosts` de `sc-stockage` : empreinte `1f908d57…` retrouvée ; copie `/etc/hosts.avant-k5` retirée ; `sc-stockage.poc.test` de nouveau en `127.0.1.1` (état d'avant l'essai) |
| F7 | **Tenue** | Disque détaché à chaud et de la configuration persistante ; `vdb` absent de la VM et de `domblklist` ; volume `sc-stockage-rook-osd.qcow2` supprimé du pool |
| F8 | **Tenue** | Témoin avant : 1 026 lignes de pods de `sc-stockage` dans Loki sur 2 min ; `pods.alloy` retiré, validation acceptée, Alloy actif ; 150 s plus tard, **0 ligne** sur la dernière minute ; 0 ligne perdue depuis le redémarrage |
| F9 | **Tenue** | Place libre de `/` sur `sc-stockage` : 8 853 774 336 octets (8,85 Go), comme après K5 : les images décompressées restent |

**Preuves complétées après relecture du conseiller** (lectures du geste déjà accordé, hors du script, annoncées au propriétaire) :
- **F7, configuration persistante** : `virsh dumpxml --inactive sc-stockage` ne nomme plus le disque (`rook-osd` : 0 occurrence) ; la VM redémarrera sans le volume supprimé.
- **F4 étendu, état relu par le script de K1** (`k1-lecture.sh cluster noeud`, journaux de K1 gardés sous leur nom, relecture sous [`k1-cluster-apres-retrait.log`](k1-cluster-apres-retrait.log) et [`k1-noeud-apres-retrait.log`](k1-noeud-apres-retrait.log)) : côté cluster, **aucune différence avec K1** (nœuds, pods de `sc-stockage`, espaces et Pod Security, politiques et leurs portées, politiques réseau, quotas, Rook absent) ; côté nœud, seules la mémoire en cache et la place libre changent (14 Go puis 8,3 Go libres sur `/`, images décompressées).
- **Cache de l'hôte** : copies OCI de K3 (`15/k3/oci`, 1,11 Go) effacées, sans script qui les relise.

**Restent après le retrait**, comme annoncé : les dépôts `amont/rook/ceph` et `amont/ceph/ceph` de Zot (1,11 Go, retirés seulement sur demande) ; les images décompressées et le dossier vide `/var/lib/rook` sur `sc-stockage` ; les lignes de l'essai dans Loki jusqu'à la fin de sa rétention (720 h). **Constat pour le propriétaire** : sans `pods.alloy`, les journaux des pods de `sc-stockage` ne vont pas à Loki (rôles de la 19b) ; un service posé sur ce nœud n'y serait pas audité. Prérequis à écrire dans l'ADR 0006.
