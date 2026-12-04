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
- Le réseau : l'opérateur doit joindre l'API de Kubernetes depuis `sc-stockage`, sous les politiques d'hôte de Cilium (ajouté après le passage, sur relecture du conseiller).

## Résultats (passage de 2026-12-04T19:39:19Z à 19:39:23Z ; étape `controler` repassée de 19:39:51Z à 19:39:52Z, puis à 19:44:10Z)

Journaux : [`deriver`](k2-deriver.log), [`controler`](k2-controler.log) (premier passage gardé : [`k2-controler-passage1.log`](k2-controler-passage1.log)), [`kyverno`](k2-kyverno.log), par [`k2-manifestes.sh`](../k2-manifestes.sh), commité avant le premier passage (`529be1f0`). Rien n'est sorti de l'hôte. **Écarts** : le passage 2 de `controler` a tourné sur un script corrigé **non commité** (commité ensuite dans `0ced79a8`) ; **yq v4.54.3 n'est pas épinglé** dans `mise.toml` (binaire de l'hôte, comme pour `m4a.sh` de la 05) ; K2 a été passé sans question, parce qu'il ne sort plus de l'hôte. Kyverno 1.19.2 (`mise.toml`).

**Faux KO au premier passage, défaut du script** : le contrôle des limites de la passerelle finissait par une chaîne littérale, que yq imprime pour chacun des trois documents d'`objectstore.yaml` (3 au lieu de 0) ; les limites sont bien posées (`500m`, `512Mi`). Expression corrigée, étape `controler` repassée seule : 0 contrôle en échec.

| N° | Tenue ? | Mesure |
|---|---|---|
| N1 | **Tenue** | Deux images seulement, `…/amont/rook/ceph@sha256:3956e9b9…` et `…/amont/ceph/ceph@sha256:4337ac8a…` ; aucun autre nom de registre dans `operator.yaml` rendu ; objets `csi.ceph.io` : 0 |
| N2 | **Tenue** (après correction du script) | Opérateur, 8 clés de ressources du cluster et passerelle : limites de CPU et de mémoire partout |
| N3 | **Tenue** | Opérateur 384 Mio, moniteur 512, gestionnaire 512, OSD 1 280, passerelle 512 : **3 200 Mio (3,12 Gio)**, sous les 4 156 Mio disponibles de K1 (qui comptent le cache) |
| N4 | **Tenue** | 28 objets à espace, tous dans `rook-ceph` |
| N5 | **Tenue** | Pod de l'opérateur : `images-zot-par-digest`, `limites-obligatoires` et la règle du compte `default` passent ; la variante de `pods-isolation` ne s'applique pas à lui (espace exclu) |
| N6 | **Tenue** | Témoin privilégié à `hostPath` dans `autre` : refusé par la politique d'origine et par la variante |
| N7 | **Tenue** | Témoin dans `rook-ceph` : refusé par la politique d'origine ; **la variante ne s'applique pas** (« pass: 0, fail: 0, warn: 0, error: 0, skip: 0 »). Même résultat avec ou sans fichier de valeurs : le CLI lit l'espace depuis le pod |

**Passage 3 (19:44:10Z, script et manifeste commités avant, `95ffc225`), sur relecture du conseiller** : journal du passage 2 gardé ([`k2-controler-passage2.log`](k2-controler-passage2.log)). Deux ajouts au contrôle : les étiquettes Pod Security de l'espace rendu (`enforce`, `audit` et `warn` à `privileged` : **non mesurées aux passages 1 et 2**) et les écarts de [`rook/cluster.yaml`](../rook/cluster.yaml) à l'exemple de test de Rook, clé par clé. Ce relevé a montré **13 feuilles de l'exemple retirées sans raison** (5 réglages de `cephConfig`, dont `osd_memory_target` ; `healthCheck` ; `skipUpgradeChecks` ; deux réglages de `storage`) : rétablies. Restent les écarts voulus, justifiés dans l'en-tête du manifeste (image et `allowUnsupported`, tableau de bord, collecteur de journaux et métriques coupés, pas de `priorityClassNames`, `managePodBudgets` à `false`, placement, limites, disque nommé). 0 contrôle en échec.

**Réserve sur N3** : la somme tient, mais rien ne dit que l'OSD tient sous sa limite de 1 280 Mio. Rook cale `osd_memory_target` sur la mémoire déclarée (page lue) ; laquelle l'emporte, de cette valeur ou de celle de `cephConfig` (1 Gio), n'est pas lu.

**Inventaire pour le retrait de J7** : 36 objets de portée cluster (21 CRD, dont 2 du groupe `objectbucket.io` ; 8 ClusterRole ; 6 ClusterRoleBinding ; l'espace), plus les finaliseurs des ressources de Rook, `/var/lib/rook` et le disque sur le nœud.

**Ce que ces résultats ne disent pas** : le CLI n'est pas le webhook en service ; les pods créés par l'opérateur ne sont pas évalués ; Pod Security n'est pas évaluée. Le témoin d'admission du début de K5 reste le contrôle réel.

**Passage 4 (2026-12-04T19:58:44Z à 19:58:48Z, `48c0ad6a`, 0 échec)** : digests des manifestes linux/amd64 par défaut (Rook `bf09f463…`, Ceph `b2f0255d…`) au lieu des index, choix de la session pour K3 ; mêmes verdicts. Journaux des passages sur les index gardés : `k2-deriver-index.log`, `k2-controler-index.log`, `k2-kyverno-index.log`.
