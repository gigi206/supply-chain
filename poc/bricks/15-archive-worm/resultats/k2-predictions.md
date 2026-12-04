# Brique 15, K2 recadré : prédictions (écrites avant le passage)

Écrites le 04/12/2026, après « rook-ceph (Recommandé) » (2026-12-04T19:30:50Z), avant le passage de [`k2-manifestes.sh`](../k2-manifestes.sh). Le script est commité avec ces prédictions, avant le passage.

## Pourquoi K2 est recadré

K2 devait finir par un essai à blanc côté serveur (`kubectl apply --dry-run=server`). Relecture du conseiller, appuyée sur K1 : sans CRD `ceph.rook.io` ni espace `rook-ceph` en place, l'API refuserait les ressources de Rook et tout objet de l'espace ; un Deployment à blanc ne fait pas passer ses pods par l'admission. L'essai à blanc ne testerait que l'espace, les CRD et les rôles de cluster. **K2 devient un jalon tout entier sur l'hôte** : rien n'est envoyé au cluster, à une VM ni à un hôte externe. Le vrai témoin d'admission (un pod privilégié à `hostPath` admis à blanc dans `rook-ceph`, refusé dans un autre espace) passe **au début de K5**, une fois l'espace et l'exclusion posés sous accord.

## Ce que fait le script

1. **`deriver`** : `crds.yaml`, `common.yaml` et `operator.yaml` de Rook `v1.21.3`, tirés des blobs gardés par le relevé Rook (`~/.cache/supply-chain-poc/15/jr`), empreinte git de chaque blob comparée à l'arbre gardé, sha256 imprimés ; modifiés par `yq` (espace étiqueté `privileged` ; opérateur sans objets CSI, `ROOK_CREATE_CSI_OPERATOR_RESOURCES` à `false`, `ROOK_CURRENT_NAMESPACE_ONLY` à `true`, `nodeSelector` `zone=stockage`, limites, image dans Zot par digest). Nos fichiers [`rook/cluster.yaml`](../rook/cluster.yaml) et [`rook/objectstore.yaml`](../rook/objectstore.yaml) rendus avec l'image de Ceph et le disque (paramètre, fixé après K4). Variante de `pods-isolation` tirée d'[`admission.yaml`](../../08-trust-plane/politique/admission.yaml) de la 08, avec un sélecteur d'espace `NotIn [rook-ceph]` ; le fichier de la 08 n'est pas modifié. Rendus dans `~/.cache/supply-chain-poc/15/k2` (hors git : le texte de Rook n'est pas recopié dans le dépôt).
2. **`controler`** : assertions sur les rendus (images, objets CSI, placement, limites, somme des limites, inventaire des objets de portée cluster pour le retrait de J7).
3. **`kyverno`** : CLI de Kyverno 1.19.2 (`mise.toml`) avec la variante de `pods-isolation` et les règles de la 08c en `Deny` (comme en service), sur le pod de l'opérateur tiré de son Deployment et sur deux pods témoins privilégiés à `hostPath`, l'un dans `rook-ceph`, l'autre dans un espace `autre`.

Paramètres par défaut : image de Rook `sc-stockage.poc.test:5000/amont/rook/ceph@sha256:3956e9b9…` et de Ceph `…/amont/ceph/ceph@sha256:4337ac8a…` (digests des index relevés par K1 et J3, chemin `amont/` comme les autres images d'amont du dépôt ; à confirmer à K3) ; disque `A-FIXER-APRES-K4`.

## Déjà lu avant le passage (pas des prédictions)

- Empreintes git des trois blobs égales à l'arbre gardé (`8c2ea26d`, `712b6056`, `477269bd`).
- `crds.yaml` : 21 CRD ; `common.yaml` : 1 Namespace, 9 ServiceAccount, 5 Role, 7 RoleBinding, 8 ClusterRole, 6 ClusterRoleBinding ; `operator.yaml` : 2 ConfigMap, 1 Deployment, 1 `OperatorConfig` et 2 `Driver` de `csi.ceph.io` (retirés).
- `limites-obligatoires` ([`durcissement.yaml`](../../08c-durcissement/politiques/kyverno/durcissement.yaml) de la 08c, fichier du dépôt) ne vise que `containers`, pas les conteneurs d'initialisation ; `images-zot-par-digest` vise aussi les conteneurs d'initialisation. Les deux sont en `Deny` en service (K1).
- Les trois politiques natives (fichiers du dépôt, pas les objets en service) visent les requêtes de jetons de comptes de service, les webhooks de Triggers et les contrôleurs de Tekton hors de `builds` : aucune ne vise les pods de Rook.
- Code de Rook gardé : OSD privilégiés, `hostPath`, capacité `MKNOD` (conteneur `blockdevmapper`), `hostIPC` seulement pour un disque chiffré, `hostNetwork` seulement si le réseau du cluster est l'hôte. L'exclusion couvre toute la politique : elle ouvre aussi `hostNetwork`, `hostPID`, `hostIPC` et les capacités dans l'espace.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| N1 | Une fois les objets CSI retirés, les seules images des rendus sont les deux images dans Zot, par digest ; aucun autre nom de registre (`docker.io`, `quay.io`, `registry.k8s.io`) ne reste dans `operator.yaml` rendu | moyenne |
| N2 | Chaque conteneur déclaré (opérateur) et chaque clé de ressources du cluster et de la passerelle porte des limites de CPU et de mémoire | haute |
| N3 | La somme des limites de mémoire des pods permanents (opérateur, moniteur, gestionnaire, OSD, passerelle) reste sous les 4,1 Gio disponibles relevés par K1 | haute |
| N4 | Tous les objets à espace de `common.yaml` et `operator.yaml` sont dans `rook-ceph` | moyenne |
| N5 | Le pod de l'opérateur passe la variante de `pods-isolation` et les règles de la 08c (limites, images, compte de service) dans le CLI | moyenne |
| N6 | Le témoin privilégié à `hostPath` dans l'espace `autre` est refusé par la variante de `pods-isolation` dans le CLI | haute |
| N7 | Le CLI sait appliquer le sélecteur d'espace de la variante (fichier de valeurs donnant l'étiquette `kubernetes.io/metadata.name` de l'espace) : le témoin de `rook-ceph` y est admis, et refusé par la politique d'origine | basse |

**N1, N3 et N7 comptent le plus** : N1 dit si K3 suffit à tenir `images-zot-par-digest` ; N3 si `sc-stockage` porte l'essai sans plus de mémoire ; N7 si l'exclusion peut être contrôlée avant K5. Si N7 tombe, le témoin du début de K5 reste le seul contrôle.

## Ce que K2 ne mesure pas

- Les pods que l'opérateur créera (moniteur, gestionnaire, OSD, passerelle, jobs) : leurs spécifications viennent du code de Rook, pas des manifestes. Leurs limites ne sont qu'attendues des clés `resources` documentées.
- Pod Security (étiquette `privileged`) : non évaluée hors du cluster.
- Le nom du disque, connu après K4 ; le nom d'hôte du nœud (`kubernetes.io/hostname`), supposé égal à `sc-stockage`, non relu.
- Les 2 referrers de l'index de Rook (à lire avant K3, sur accord nommé).
