# Brique 15, J6 : essai du seuil « Suppression refusée » (prédictions écrites avant la question)

Écrites le 04/12/2026, après K5, avant toute question sur J6 et avant le script. J6 n'est pas accordé. Le script (`j6-seuil.sh`, script frère) sera écrit après l'accord et commité avant le passage.

## Borne (point 1, tranché le 04/12)

Refus mesuré pour **le compte qui écrit l'archive** (`ecrivain`) et pour **l'administrateur de l'archive par l'API S3** (`administrateur`, propriétaire du bucket), contournements compris ; root de l'hôte et des VM hors du PoC.

## Durée de rétention de l'essai : 10 minutes

Paramètre d'essai, **pas une réponse au point 5** pour une archive en service (il ira à l'ADR 0006). Ce qui tranche : un objet en COMPLIANCE ne se supprime pas avant son échéance, et Rook **refuse de supprimer un object store qui contient encore des buckets** (`ceph-object-store-crd.md` gardé, lignes 663 à 669). Une durée longue bornerait donc le retrait de J7 ; le propriétaire refuse les attentes de plusieurs jours. L'échéance est posée **par objet** (`RetainUntilDate`), calculée sur l'heure du serveur (en-tête `Date` de RGW), pas sur celle de l'hôte.

## Ce que J6 ferait, s'il est accordé

- **Chemin vers RGW** : `kubectl port-forward` du service de la passerelle vers un port local de l'hôte, le temps du passage (ni pod, ni changement du cluster ; le flux passe par l'API de Kubernetes).
- **Clés S3** : lues par le script dans les deux Secrets de Rook (`rook-ceph-object-user-archive-ecrivain` et `-administrateur`), écrites dans deux fichiers d'accès en 0600 du cache, passées à `curl --aws-sigv4` par `-K` (jamais en argument, jamais `-v`), **effacées après le passage**. Aucune clé imprimée.
- **Bucket** `archive-essai`, créé par `administrateur` **avec Object Lock** (le verrou se déclare à la création ; le versionnement suit). Politique de bucket : `ecrivain` peut écrire, lire et effacer des versions (`s3:PutObject`, `s3:GetObject*`, `s3:DeleteObject`, `s3:DeleteObjectVersion`, `s3:PutObjectRetention`), **sans** `s3:BypassGovernanceRetention`.
- **Objets** :
  - `verrouille` : COMPLIANCE, échéance serveur + 10 minutes ;
  - `libre` : sans rétention (témoin positif) ;
  - `gouverne` : GOVERNANCE, échéance + 10 minutes ;
  - `dossier/` : clé à barre finale, COMPLIANCE + 10 minutes (premier contournement relevé par B9 chez SeaweedFS).
- **Essais, par chacun des deux comptes**, classés par code HTTP et code d'erreur S3 (jamais le corps entier) : effacement de `verrouille` par identifiant de version ; effacement sans identifiant ; écrasement ; rétention raccourcie ; passage en GOVERNANCE ; effacement avec l'en-tête de contournement de gouvernance ; effacement de `dossier/` par identifiant de version ; `DeleteBucket` (second contournement de B9). Témoin positif : effacement de `libre` par identifiant de version. Gouvernance : effacement de `gouverne` avec l'en-tête de contournement, par `ecrivain` puis par `administrateur`.
- **Après l'échéance** (attente d'environ 10 minutes, dans le script) : effacement de `verrouille` par identifiant de version (la rétention prend fin), puis vidage complet et suppression du bucket, pour que J7 puisse retirer l'object store.
- **Journal de RGW** : lignes d'accès du pod de la passerelle lues par `kubectl logs`, comptées par méthode et par code (aucune adresse, aucune clé). Le journal des opérations de RGW (`rgw_enable_ops_log`) n'est pas activé : ce serait un changement de configuration de Ceph.
- `radosgw-admin` (« à titre d'information » dans le plan de J6) est **retiré** : il demanderait un `exec` dans un pod.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| C1 | Le bucket se crée avec Object Lock ; la lecture de sa configuration donne `ObjectLockEnabled` à `Enabled` et le versionnement actif | haute |
| C2 | **Témoin positif** : `ecrivain` efface la version de `libre` (204) | haute |
| C3 | Effacement de la version de `verrouille` **refusé** pour les deux comptes (403 `AccessDenied`) | haute |
| C4 | Effacement sans identifiant de version **accepté** (204) pour les deux comptes, avec un marqueur d'effacement ; la version verrouillée reste lisible par son identifiant (200) | moyenne |
| C5 | Écrasement accepté (nouvelle version) ; la version verrouillée reste lisible, inchangée (même empreinte) | haute |
| C6 | Rétention raccourcie et passage en GOVERNANCE **refusés** pour les deux comptes | haute |
| C7 | L'en-tête de contournement de gouvernance ne permet pas d'effacer `verrouille` (refusé pour les deux comptes) | haute |
| C8 | `dossier/` : effacement de sa version refusé pour les deux comptes | moyenne |
| C9 | `DeleteBucket` refusé tant que le bucket contient des versions (409 `BucketNotEmpty`) | haute |
| C10 | `gouverne` : `ecrivain` est refusé avec l'en-tête de contournement (droit absent) ; `administrateur` l'efface (gouvernance contournable par qui en a le droit) | moyenne |
| C11 | Après l'échéance, l'effacement de la version de `verrouille` est accepté ; le bucket se vide et se supprime | moyenne |
| C12 | Les lignes d'accès de la passerelle montrent les refus (403) et les acceptations, par méthode | basse |

**C2, C3 et C9 comptent le plus** : C2 montre qu'un refus vient du verrou, pas d'un droit manquant ; C3 est le seuil à la lettre ; C9 est le contournement qui avait cassé SeaweedFS. C10 distingue GOVERNANCE (contournable par l'administrateur) de COMPLIANCE.

## Ce que J6 ne mesure pas

- root de l'hôte ou de la VM (`radosgw-admin`, accès direct aux pools, effacement du disque) : hors du PoC (point 1).
- La tenue dans la durée, les sauvegardes, la restauration (brique 12).
- L'envoi dans Grafana (J7).

## Lu en local avant la question

- **Contrôles périodiques** : `releve-zot.sh` de la 20 ne lit que les dépôts `builds/` de Zot ; les deux dépôts `amont/` de K3 ne le concernent pas. Le scan planifié (07c) n'est pas relu : s'il parcourt les images du cluster, il verra celles de Rook.

## Résultats (« Lance J6 », 2026-12-04T20:35:56Z ; passage de 20:37:41Z à 20:48:14Z, code 0, 2 contrôles en échec du côté de l'administrateur, lecture seulement)

Journal : [`j6-seuil.log`](j6-seuil.log), par [`j6-seuil.sh`](../j6-seuil.sh), commité avant le passage (`86dae0a6`). D'un trait, sans reprise. Port-forward prêt en 2 s, région de signature `us-east-1` ; fichiers d'accès en 0600, **effacés à la sortie** (0 restant), port-forward arrêté. Échéance : 2026-12-04T20:47:42Z (heure du serveur + 600 s).

| N° | Tenue ? | Mesure |
|---|---|---|
| C1 | **Tenue** | Bucket `archive-essai` créé avec Object Lock : `ObjectLockEnabled` à `Enabled`, versionnement `Enabled` ; politique pour `ecrivain` posée (204) ; rétention relue sur `verrouille` : `COMPLIANCE` jusqu'à 20:47:42Z |
| C2 | **Tenue** | Témoin positif : `ecrivain` efface la version de `libre` (204) |
| C3 | **Tenue** | Effacement de la version de `verrouille` : **403 `AccessDenied` pour `ecrivain` et pour `administrateur`** |
| C4 | **Tenue pour `ecrivain`, non mesurée pour `administrateur`** | Effacement sans identifiant : 204 avec marqueur d'effacement pour les deux ; version verrouillée relue par `ecrivain` (200). `administrateur` reçoit 403 en **lecture** : il possède le bucket, pas les objets déposés par `ecrivain` (propriété d'objet S3) ; **défaut de conception de l'essai**, pas un effacement |
| C5 | **Tenue pour `ecrivain`, non mesurée pour `administrateur`** | Écrasement accepté (200, nouvelle version) pour les deux ; version verrouillée inchangée relue par `ecrivain` (même sha256 `a3d9b372…`). Pour `administrateur`, le sha256 relevé est celui de la réponse d'erreur à sa lecture refusée (même défaut que C4) |
| C6 | **Tenue** | Rétention raccourcie et passage en GOVERNANCE : 403 `AccessDenied` pour les deux |
| C7 | **Tenue** | En-tête de contournement de gouvernance sur `verrouille` : 403 pour les deux |
| C8 | **Tenue** | `dossier/` (barre finale, premier contournement de B9) : effacement de sa version refusé (403) pour les deux |
| C9 | **Tenue** | `DeleteBucket` (second contournement de B9) : 409 `BucketNotEmpty` pour `administrateur` ; 403 `AccessDenied` pour `ecrivain` (droit absent, pas le verrou) |
| C10 | **Tenue** | `gouverne` avec l'en-tête de contournement : 403 pour `ecrivain` (sans le droit) ; **204 pour `administrateur`** : GOVERNANCE se contourne par qui en a le droit, COMPLIANCE non (C7) |
| C11 | **Tenue** | Après l'échéance (heure du serveur 20:48:14Z, 631 s d'attente) : `ecrivain` efface la version de `verrouille` (204) ; 5 versions et marqueurs restants effacés ; bucket supprimé (204), puis absent (404) |
| C12 | **Tenue** | 132 lignes d'accès de la passerelle depuis le début de J6, par méthode et code : `DELETE` 204 ×11, 403 ×8, 409 ×1 ; `GET` 200 ×73, 403 ×2 ; `HEAD` 200 ×24, 404 ×1 ; `PUT` 200 ×7, 204 ×1, 403 ×4 |

**La version verrouillée a survécu aux essais de l'administrateur**, malgré l'absence de lecture de sa part : ses trois tentatives d'effacement (C3, C7, C8) sont refusées, et les lignes d'accès recoupent exactement le plan (8 `DELETE` refusés : 3 par compte sur C3, C7 et C8, plus C10 et C9 pour `ecrivain` ; 11 `DELETE` acceptés : `libre`, les deux marqueurs, `gouverne`, C11, les 5 versions du vidage et le bucket ; 4 `PUT` refusés : les deux changements de rétention par compte). C10 sert de témoin positif pour `administrateur` : il peut effacer une version déposée par `ecrivain` quand le verrou le permet (GOVERNANCE contourné), donc son refus sur `verrouille` vient de COMPLIANCE.

**Seuil « Suppression refusée »** : **tenu par l'API S3 de RGW, pour le compte qui écrit l'archive et pour l'administrateur de l'archive** (point 1), contournements de B9 compris, jusqu'à l'échéance de la rétention COMPLIANCE. Un effacement sans identifiant de version et un écrasement sont acceptés, mais ne détruisent rien (marqueur, nouvelle version). Hors borne, non mesuré : root de l'hôte ou de la VM (`radosgw-admin`, pools, disque).

**Précisions après relecture du conseiller (après `a52073fb`)** :
- Les deux contournements de B9 ont été **essayés d'après leur seul intitulé** (clé à barre finale, `DeleteBucket`) : les avis de SeaweedFS ne sont pas lus ; « rejoués » était trop dire.
- **Non essayé, réserves pour l'ADR 0006** : trois voies S3 de l'administrateur, propriétaire du bucket : une règle de cycle de vie qui expire les versions, la suspension du versionnement, la modification de la configuration du verrou du bucket.
- Les journaux des pods de `sc-stockage` ne vont pas à Loki (rôles de la 19b, lu en local) : l'audit de J6 dans Grafana n'est pas acquis ; voir J7.
