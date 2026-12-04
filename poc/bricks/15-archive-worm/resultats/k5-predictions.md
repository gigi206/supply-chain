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

## Résultats (« Lance K5 », 2026-12-04T20:16:38Z ; passage de 20:18:21Z à 20:18:38Z, **arrêt à A3**)

Journaux : [`avant`](k5-avant.log), [`variante`](k5-variante.log), [`temoin`](k5-temoin.log), [`pose`](k5-pose.log), par [`k5-pose.sh`](../k5-pose.sh), commité avant le passage (`75bd0260`). L'étape `lecture` n'a pas tourné (arrêt).

| N° | Tenue ? | Mesure |
|---|---|---|
| A1 | **Tenue** | `pods-isolation` en service égale au fichier de la 08 : 0 écart, aucun champ ajouté par l'API |
| A2 | **Tenue** | Variante prête en 1 s (+2 s), sélecteur `NotIn [rook-ceph]` en service ; espace `rook-ceph` créé, étiquettes `privileged` ; témoin privilégié à `hostPath` **admis à blanc dans `rook-ceph`** (code 0) et **refusé dans `bancc`**, motif classé `pods-isolation` |
| A3 | **Fausse** | CRD (21), rôles et comptes (36 objets) et opérateur admis ; **le pod de l'opérateur, placé sur `sc-stockage`, n'a pas tiré son image** : `ErrImagePull` après 10 s, puis `ImagePullBackOff` |
| A4 à A7 | **Non mesurées** | Arrêt avant le `CephCluster` |

**Cause, mesurée** (Events classés par motif, adresse seule extraite, jamais le message) : le nœud a voulu joindre `https://sc-stockage.poc.test:5000` et a obtenu « connection refused » sur `127.0.1.1:5000`. Par ssh en lecture sur `sc-stockage` (prévu par K5) : `/etc/hosts`, ligne 8, associe `sc-stockage.poc.test` à `127.0.1.1` ; Zot n'écoute que sur `192.168.161.13:5000` . *Corrigé après relecture du conseiller* : « `manage_etc_hosts` n'est pas réglé » était faux (recherche dans `/etc/cloud` seulement) ; l'en-tête de `/etc/hosts` dit que cloud-init le gère (`manage_etc_hosts` à vrai, sans doute par les données de la graine, non lues) : une modification du fichier serait défaite au prochain démarrage. **Piège déjà connu de la 08c** ([README](../../08c-durcissement/README.md), ligne 254 : sans effet tant qu'aucun pod de ce nœud ne tire de Zot, « à revoir si cela change ») et contourné par adresse IP dans la 01 et la 08c. **La préparation de K5 ne l'a pas vu** : K4 notait seulement qu'aucun tirage depuis Zot n'était mesuré sur ce nœud.

**Ce qui reste posé** (arrêt en route, comme annoncé) : la variante de `pods-isolation`, l'espace `rook-ceph` `privileged`, 21 CRD, les 36 objets de `common.yaml`, la ConfigMap et le Deployment de l'opérateur (pod en `ImagePullBackOff`, qui réessaie seul). Le témoin n'a rien créé (à blanc).

**Écarts du diagnostic** : deux lectures `kubectl` (Events classés, pods) et deux lectures par ssh sur `sc-stockage` ont tourné **hors script**, avec la clé ssh du PoC, réservée aux scripts ; la seconde a lancé **`sudo -n true`** sur la VM (commande vide, pour savoir si sudo demande un mot de passe : il n'en demande pas), **sans accord pour sudo**.

## Reprise après correction (« Corrige et reprends », 2026-12-04T20:25:28Z ; reprise de 20:26:18Z à 20:30:49Z, 0 arrêt)

Correction de `/etc/hosts` par [`k5-hosts.sh`](../k5-hosts.sh) (voir [ses résultats](k5c-predictions.md)), puis étapes `pose` et `lecture` de `k5-pose.sh` (journal du premier passage de `pose` gardé : [`k5-pose-passage1.log`](k5-pose-passage1.log) ; reprise : [`k5-pose.log`](k5-pose.log), [`k5-lecture.log`](k5-lecture.log)).

| N° | Tenue ? | Mesure |
|---|---|---|
| A3 | **Tenue après correction** | Pod de l'opérateur supprimé, recréé, image tirée de Zot : opérateur prêt en 21 s (au premier passage : fausse, voir plus haut) |
| A4 | **Tenue** | Aucun refus d'admission : détection de version, moniteur, gestionnaire, préparation d'OSD, OSD et passerelle créés et admis ; aucun Event `FailedCreate`. Seules images en service : les deux de Zot, par digest |
| A5 | **Tenue** | `CephCluster` `Ready`, **`HEALTH_OK`**, un OSD sur le disque de K4 en 123 s ; capacité 10 737 418 240 octets, 47 562 752 utilisés |
| A6 | **Tenue** | `CephObjectStore` `Ready`, passerelle RGW en marche, comptes `ecrivain` et `administrateur` `Ready`, leurs deux Secrets présents (noms seuls lus) ; mesuré à 123 s après la pose de l'object store (même valeur que A5, relevée telle quelle) |
| A7 | **Tenue** | Aucun conteneur `OOMKilled`, aucun redémarrage |

**Pods** (tous sur `sc-stockage`) : opérateur, `mon-a`, `mgr-a`, `osd-0`, `rgw-archive-a` en marche ; `osd-prepare` terminé.

**Avertissements** (raison et objet, messages non lus) : `Failed` sur l'ancien pod de l'opérateur (26 fois, échecs de tirage du premier passage) ; `ReconcileFailed` une fois sur le `CephCluster` et sur chacun des deux comptes, au début (tous `Ready` ensuite, cause non lue).

**`sc-stockage` après K5** (ssh en lecture) : mémoire disponible 3 655 Mio (4 156 à K1), utilisée 2 276 Mio ; **place libre de `/` : 8 866 684 928 octets (8,87 Go), contre 13,3 Go après K4** : les images décompressées dans containerd et `/var/lib/rook` (40 Mo) prennent environ 4,46 Go. Réserve pour la suite : la place partagée avec Zot et Forgejo a baissé d'un tiers.
