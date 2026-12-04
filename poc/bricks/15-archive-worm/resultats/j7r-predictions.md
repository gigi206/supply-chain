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
