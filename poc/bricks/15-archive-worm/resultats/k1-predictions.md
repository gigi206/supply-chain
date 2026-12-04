# Brique 15, K1 : prédictions de la lecture groupée (écrites avant la question)

Écrites le 04/12/2026, après « Rook (Recommandé) » (2026-12-04T16:47:57Z), avant toute question sur K1 et avant le script. Complétées à 2026-12-04T16:52:39Z après relecture du conseiller, toujours avant la question (lectures ajoutées, L9 à L12). K1 n'est pas accordé. Le script (`k1-lecture.sh`, script frère) sera écrit après l'accord et commité avant le passage ; il reprendra `sur()` et les options ssh de [`commun.sh`](../../08-trust-plane/commun.sh) (clé et `known_hosts` du PoC, `StrictHostKeyChecking=yes`) et le `KUBECONFIG` des briques précédentes.

## Ce que K1 ferait, s'il est accordé

Quatre lectures, **rien d'écrit nulle part** :

1. **Cluster, par `kubectl get … -o json` en lecture**, champs choisis seulement (jamais `describe`, qui imprime les messages des Events ; jamais d'objet de webhook entier, qui porte des certificats ; jamais `exec`, `apply`, `edit` ni `delete`) : nœuds (mémoire allouable, étiquettes, taints), pods de `sc-stockage` et leurs demandes de mémoire, espaces et leurs étiquettes Pod Security, politiques d'admission en service (noms, espaces visés ou exclus), politiques réseau (noms et espaces), quotas et plages de limites, présence de Rook (espace `rook-ceph`, ressources `ceph.rook.io`).
2. **`sc-stockage`, par ssh en lecture** : `free -m`, `uname -r`, `modinfo rbd` et `lsmod` (module RBD), `lsblk -o NAME,SIZE,TYPE,FSTYPE` (disques), `df` du magasin de conteneurs, de `/var/lib` et des données de Zot, état de `systemd-udevd`. Aucune commande sous `sudo`, rien n'est chargé.
3. **Registres, par `oras` 1.3.6 sans identifiants** : descripteur, plateformes et referrers de `docker.io/rook/ceph:v1.21.3` (hôte nouveau ; *souvenir de la session* : le client y parle aussi à un hôte de registre et à un hôte de jetons sous d'autres noms, qui seront relevés dans le journal) ; liste de ses étiquettes pour les objets cosign (`sha256-*.sig`), sans `cosign triangulate` ; **manifestes amd64** de cette image et de `quay.io/ceph/ceph:v20.2.5` (déjà relevée à J3), avec la somme de la taille des couches, pour l'accord de K3.
4. **Code de Rook à `v1.21.3`, par `api.github.com`** (`gh` sans GITHUB_TOKEN, avec les identifiants enregistrés de gh : les requêtes partent sous le compte GitHub du propriétaire) : contexte de sécurité des pods d'OSD et de moniteur (`privileged`, `hostPath`), fichiers trouvés par chemin dans l'arbre gardé par le relevé Rook.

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
| L9 | Les pods d'OSD de Rook sont créés `privileged` (contexte de sécurité dans son code) | moyenne |
| L10 | Aucune politique réseau ne vise tout le cluster : un nouvel espace n'est filtré par aucune | moyenne |
| L11 | Les deux images amd64 pèsent ensemble plus de 1 Go (couches compressées) | moyenne |
| L12 | `systemd-udevd` tourne sur `sc-stockage` | haute |

**L2, L3, L5 et L9 comptent le plus** : L2, L3 et L5 disent si `sc-stockage` peut porter l'essai et quel disque K4 devra ajouter ; L9 dit si Rook demande aussi des conteneurs privilégiés, ce qui pèse sur le choix entre une exclusion de `pods-isolation` et `kube-system`.

## Ce que K1 ne mesure pas

- Aucun comportement de Rook ni de Ceph ; rien n'est posé.
- Les nœuds `sc-confiance` et `sc-build` ne sont lus que par `kubectl` (pas de ssh).

## Résultats (« Lance », 2026-12-04T17:24:58Z ; passage de 17:26:10Z à 17:26:20Z, code 0)

Journaux : [`cluster`](k1-cluster.log), [`noeud`](k1-noeud.log), [`images`](k1-images.log), [`code`](k1-code.log), par [`k1-lecture.sh`](../k1-lecture.sh), commité avant le passage (`819c12c4`). D'un trait, sans reprise ; rien d'écrit. Quatre lignes du journal `cluster` sont masquées par le filtre « jeton|token » (noms comme `jeton-compte-default` ou `TokenReview`). Le journal `cluster` porte un « Broken pipe » de `sed` : la liste des filtres de Kyverno est coupée à 20 lignes par `head`, comme prévu.

| N° | Tenue ? | Mesure |
|---|---|---|
| L1 | **Tenue** | Ni espace `rook-ceph`, ni ressource `ceph.rook.io` (0) |
| L2 | **Tenue** | `sc-stockage` : 6 074 176 Kio allouables (5,79 Gio) ; pods : `cilium` (sans demande) et `coredns` (128 Mio) |
| L3 | **Fausse** | `free -m` : 5 931 Mio au total, **4 156 Mio disponibles** (217 libres, 4 209 en cache), pas de swap |
| L4 | **Tenue** | `rbd.ko.xz` présent pour le noyau `6.12.118+deb13-amd64`, non chargé |
| L5 | **Tenue** | Un seul disque, `vda` de 30 Go (`vda1` en ext4) : **aucun disque brut** ; 14 Go libres sur `/`, où sont aussi `/var/lib/rancher` et `/var/lib/zot` |
| L6 | **Tenue** | En service : `limites-obligatoires`, `images-zot-par-digest`, `zone-confiance`, `zone-build`, et aussi `pods-isolation`, `espace-default-interdit`, `stepactions-interdites`, `tekton-references` (une ligne masquée) ; `pods-isolation` sans sélecteur d'espace |
| L7 | **Fausse** | `bancc` et `local-path-storage` portent `enforce=privileged` |
| L8 | **Fausse en partie** | Liste de manifestes multi-architecture (amd64, arm64), mais **2 referrers OCI** et **48 étiquettes d'objets cosign** parmi 8 199 : des signatures ou attestations existent peut-être pour Rook (non lues) |
| L9 | **Tenue** | `osd/spec.go` : `privileged := true` (ligne 368, « We cannot go un-privileged until we have a bindmount for logs and crash »), volume `hostPath` `/dev` (ligne 208) et `/run/udev` (ligne 807) ; conteneurs `PrivilegedContext(true)` (lignes 831 à 1385) |
| L10 | **En partie** | Politiques réseau par espace ; `CiliumClusterwideNetworkPolicy` : `espaces-sans-politique` (sélecteur d'espaces par liste, coupé dans le journal), trois politiques d'hôte (`hote-commun`, `hote-confiance`, `hote-stockage`) et `intercepteurs-declencheurs`. Qu'un espace neuf échappe à `espaces-sans-politique` n'est pas lu |
| L11 | **Tenue** | Couches amd64 : `rook/ceph` 565 507 184 octets (8 couches), `ceph/ceph` 545 162 973 octets (3 couches) : **1,11 Go** ensemble |
| L12 | **Tenue** | `systemd-udevd` actif |

**Hôtes joints pour `docker.io`** (noms relevés par le mode débogage d'oras) : `auth.docker.io` et `registry-1.docker.io`.

**Constats**
- **Mécanisme d'exclusion lu** : les filtres de Kyverno (`resourceFilters`) contiennent `*/*,kube-system,*` et `*/*,kyverno,*` : aucune politique de Kyverno ne s'applique dans `kube-system`, qui est aussi exempté de Pod Security. **Rook dans `kube-system` ne demande donc aucun changement de politique**, mais il y échappe aussi à `images-zot-par-digest` et `limites-obligatoires`. Dans un espace `rook-ceph`, il faudrait l'étiquette `privileged`, **une exclusion de `pods-isolation`** (OSD privilégiés, `hostPath`), des images dans Zot et des limites.
- **Mémoire de `sc-stockage`** : 4,1 Gio disponibles (cache compris) pour un essai que `cluster-test.yaml` règle à 1 Gio par OSD ; Forgejo et Zot tournent hors des pods.
- **Disque** : aucun disque brut ; 14 Go libres sur le disque système. K4 devra ajouter un disque.
- `sc-stockage` tourne sur le noyau `6.12.118`, les deux autres nœuds sur `6.12.113`.

