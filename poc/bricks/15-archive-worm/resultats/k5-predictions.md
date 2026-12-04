# Brique 15, K5 : prédictions de la pose de Rook (écrites avant la question)

Écrites le 04/12/2026, après K4, avant toute question sur K5 et avant le script. K5 n'est pas accordé. Le script (`k5-pose.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Ce que K5 ferait, s'il est accordé

Deux accords dans une seule question, nommés tous deux : **un changement de politique du cluster** et **des pods dans le cluster**.

1. **Contrôle avant écriture** : la politique `pods-isolation` en service est comparée, champ `spec` à champ `spec`, au fichier [`admission.yaml`](../../08-trust-plane/politique/admission.yaml) de la 08 ; **arrêt si elles diffèrent** (la variante en est tirée, et J7 reposera le fichier de la 08). Objets de l'inventaire de K2 absents ; étiquette `kubernetes.io/hostname` de `sc-stockage` relevée (le CephCluster la nomme).
2. **Changement de politique** : variante de `pods-isolation` (sélecteur `NotIn [rook-ceph]`, rendue par K2) appliquée à la place de l'objet en service ; espace `rook-ceph` créé avec les étiquettes Pod Security `privileged` (`common.yaml` rendu).
3. **Témoin d'admission, à blanc côté serveur** (`kubectl apply --dry-run=server`, rien n'est créé) : un pod privilégié à `hostPath`, image de Ceph dans Zot, limites posées, dans `rook-ceph`, puis le même dans `bancc` (Pod Security `privileged`, politiques de Kyverno en service). **Arrêt si le témoin de `rook-ceph` est refusé ou si celui de `bancc` est admis.**
4. **Pose** : CRD (`--server-side`), rôles et comptes, opérateur ; attente de l'opérateur prêt ; `CephCluster` puis `CephObjectStore` et ses deux comptes. **Arrêt au premier refus d'admission ou au premier échec de tirage**, lus par champs choisis (raison des Events et objet visé, jamais leur message ni `describe`).
5. **Lecture** : pods de `rook-ceph` (nom, phase, nœud, redémarrages, images, raison de fin), état du `CephCluster` (phase, santé) et du `CephObjectStore` (phase), noms des Secrets des comptes S3 (jamais leur contenu), place et mémoire de `sc-stockage` par ssh en lecture.

Tout ce que K5 pose est retiré à J7 (inventaire de K2 : 36 objets de portée cluster ; espace ; politique reposée depuis le fichier de la 08 ; `/var/lib/rook` et le disque sur le nœud). Rien de K5 n'entre dans le rejeu de zéro.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| A1 | La politique `pods-isolation` en service a la même `spec` que le fichier de la 08 | moyenne |
| A2 | Après la pose de la variante et de l'espace, le témoin privilégié à `hostPath` est **admis à blanc dans `rook-ceph`** et **refusé dans `bancc`** par `pods-isolation` (« test 4 ») | haute |
| A3 | CRD, rôles, comptes et opérateur sont admis ; le pod de l'opérateur tourne sur `sc-stockage` en moins de 5 minutes, image tirée de Zot | moyenne |
| A4 | Les pods créés par l'opérateur (détection de version, moniteur, gestionnaire, préparation d'OSD, OSD) sont tous admis : aucun refus de Kyverno (images de Zot, limites) | basse |
| A5 | Un OSD est créé sur `/dev/disk/by-id/virtio-rook-osd-1` et le `CephCluster` atteint `HEALTH_OK` ou `HEALTH_WARN` en moins de 15 minutes | moyenne |
| A6 | La passerelle RGW tourne et le `CephObjectStore` est `Ready` ; les Secrets des deux comptes S3 existent | moyenne |
| A7 | Aucun conteneur n'est tué pour mémoire (`OOMKilled`) pendant K5 | moyenne |

**A2 et A4 comptent le plus** : A2 est le vrai témoin d'admission, que K2 ne pouvait pas faire hors du cluster ; A4 dit si les pods que Rook crée lui-même tiennent les règles du cluster durci, ce que rien n'a mesuré jusqu'ici.

## Ce que K5 ne mesure pas

- Object Lock et l'essai du seuil (J6).
- La tenue dans la durée : K5 s'arrête une fois l'object store prêt.
- Le réseau entre l'hôte et la passerelle RGW (point de J6).

## Plan précisé après relecture du conseiller (toujours avant la question)

- **Écart** : la session a lu la politique `pods-isolation` en service par `kubectl get` (version de ressource et sélecteur, sans sélecteur d'espace aujourd'hui) **sans l'avoir annoncé** ; lecture seule.
- **A1 sans faux arrêt** : l'API ajoute des valeurs par défaut ; la comparaison reprendra `comparer()` de [`m4a.sh`](../../05-rpm-mock/m4a.sh) (document du dépôt rendu en JSON par `yq`, champs comparés), pas une égalité brute.
- **Mode d'application** : comme la 08 ([`politique.sh`](../../08-trust-plane/politique.sh), `charger()`, lignes 223 à 232) : `kubectl apply -f`, attente de `status.conditionStatus.ready`, puis 2 secondes pour la configuration du webhook de Kyverno. Même mode pour la variante et pour la repose : l'application côté client retire le sélecteur à la repose. **Preuve du retrait : égalité de la `spec` en service et du fichier de la 08**, pas le code de retour.
- **Témoin** : compte `default` avec `automountServiceAccountToken: false` (le témoin de K2 nommait un compte `temoin` inexistant, qui ferait refuser à blanc dans les deux espaces avant toute politique) ; témoin lancé seulement après la politique prête ; refus de `bancc` classé par son motif (« test 4 »).
- **A4** : un pod refusé à un contrôleur ne laisse qu'un Event `FailedCreate` sur le ReplicaSet ou le Job ; classé par motif (politique en cause), seul le verdict est imprimé, jamais le message.
- **En cas d'échec** : journal de l'opérateur lu par motifs choisis (erreurs, refus), filtré « jeton|token » et adresses masquées, jamais en entier.
- **Si K5 s'arrête en route**, ce qui est posé (au moins la variante et l'espace `privileged`) **reste en place** jusqu'à l'étape `retrait`.
- **Retrait écrit avec le script, commité avec lui, lancé sur son propre accord** (page de retrait de Rook gardée, `ceph-teardown.md`) : `cleanupPolicy.confirmation` à `yes-really-destroy-data`, suppression du `CephObjectStore` et du `CephCluster` **pendant que l'opérateur tourne** (il retire leur finaliseur ; sinon l'espace reste en `Terminating`, ligne 174), puis opérateur, rôles, CRD et espace ; politique reposée depuis le fichier de la 08 et comparée. Le détachement du disque et la suppression du volume (J7) demanderont leur propre accord : « ajoute toi le disque » ne valait que pour l'ajout.
- **Chemin du disque** : la ligne 323 de `ceph-cluster-crd.md` dit que le chemin udev complet est accepté pour un disque et qu'il ne change pas après redémarrage.
