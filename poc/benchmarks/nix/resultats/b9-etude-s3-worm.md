# Relevé B9 : S3 avec Object Lock pour le cache Nix, et clé du cache dans OpenBao (lecture, 26/11/2026)

Demande du propriétaire (26/11/2026) : « étudie les S3 avec Object Lock ». Puis, sur la clé du cache : « on doit pouvoir sûrement faire quelque chose (plus tard) avec openbao, non ? » et « vu que c'est pour ce projet, on pourra réutiliser l'openbao du projet ».

- **Méthode** : lecture seule de sources primaires (documentation officielle, dépôts, pages de release, avis de sécurité, code source à l'étiquette), par cinq agents de lecture, au relevé de 21:42Z. Rien n'est installé, rien n'est mesuré.
- **Prolongement** : ce relevé alimente l'**ADR 0006** (archive WORM, à rédiger, brique 15), qui dépasse le seul cache Nix.
- **Ce qui suit vaut pour la date du relevé.** « Non trouvé » veut dire absent des pages lues, pas absent du logiciel.

## 1. Ce que Nix 2.34.9 envoie à un S3

Sources : manuel (`nix help-stores`, section S3), puis `src/libstore/s3-binary-cache-store.cc` et `meson.build` à l'étiquette 2.34.9.

- **Client.** Ce n'est pas le SDK AWS : la couche de transfert de Nix (libcurl). `aws-crt-cpp` est facultatif et ne sert qu'aux identifiants.
- **Permissions demandées par l'écriture** (manuel) : `PutObject`, `GetObject`, `ListBucket`, les opérations multipart et `GetBucketLocation`. **Pas de `DeleteObject`.** Le seul `DELETE` du fichier annule un envoi multipart inachevé (`abortMultipartUpload`).
- **Pas d'en-tête Object Lock** (`x-amz-object-lock-*` non trouvé) : la rétention doit venir d'une **règle par défaut du bucket**.
- **`Content-MD5` sur chaque envoi simple**, calculé sur le corps réellement envoyé.
- **En multipart, les parties n'ont pas de `Content-MD5`** : il est mis seulement sur `CreateMultipartUpload`. Mais le multipart est **désactivé par défaut** (`multipart-upload`, « Default: false », seuil de 100 MiB, lus dans `nix help-stores`). Par défaut, chaque fichier part donc en PUT simple, avec son `Content-MD5`. Notre cache a 3 NAR de plus de 100 MiB (154 Mo pour le plus gros) : le cas ne se pose que si l'on active le multipart.

**Côté AWS** (documentation Object Lock et `PutObject`) :
- `Content-MD5` ou `x-amz-sdk-checksum-algorithm` est **exigé** pour un envoi qui configure une rétention. La page ne dit pas si une rétention **par défaut** du bucket déclenche cette exigence.
- La rétention par défaut s'applique à **chaque version** déposée, nouvelles versions comprises.
- En **COMPLIANCE**, aucune version protégée ne peut être réécrite ni supprimée, même par root.
- Un PUT sur une clé verrouillée crée une **nouvelle version**, l'ancienne reste verrouillée.
- **Les marqueurs de suppression ne sont pas protégés.**

**Conséquences pour le cache :**
1. Bucket créé avec Object Lock, versionnement actif, règle par défaut en COMPLIANCE.
2. Le compte d'écriture n'a pas `DeleteObject` : un marqueur de suppression masquerait sinon un chemin (disponibilité), même si la version reste gardée.
3. Un cache publié une fois ne réécrit rien. Seul l'**ajout d'une signature** réécrit un narinfo, et ferait donc une nouvelle version. Ceci est mesuré sur `file://` (B8, N7), pas sur un S3.
4. À tester sur le candidat retenu : la règle par défaut s'applique-t-elle aux PUT simples de Nix sans en-tête Object Lock ? Et, seulement si le multipart est activé, un envoi multipart passe-t-il ?

**Ce qu'un WORM auto-hébergé protège, et ce qu'il ne protège pas** (déduction, non lue chez les candidats) :
- « Même root ne peut pas supprimer » est une garantie d'AWS, pas une propriété de l'API S3.
- Sur une passerelle posée sur un système de fichiers (versitygw), ou sur un Ceph que nous administrons, l'administrateur de l'hôte ou du stockage peut très probablement effacer les données sous le verrou.
- Le verrou protège donc **contre le compte d'écriture volé** et contre une erreur d'outil. Il ne protège **pas contre l'administrateur du stockage**.
- C'est pourquoi l'ADR 0006 prévoit aussi un **S3 hors site** en COMPLIANCE, que ce relevé ne couvre pas, et pourquoi il parle de « Ceph **hors** cluster » : un stockage administré par d'autres que ceux de la forge.
- Rappel du cadrage : l'intégrité du cache vient de la signature, pas du WORM.

## 2. Candidats

| Candidat | Dernière release (relevé) | Licence | Object Lock COMPLIANCE | Rétention par défaut du bucket | Points relevés | Verdict de lecture |
|---|---|---|---|---|---|---|
| **MinIO** | `RELEASE.2025-10-15T17-29-55Z` | AGPLv3 | Oui (doc du dépôt) | Oui | **Dépôt archivé le 25/04/2026**, « no longer maintained », source seulement | **Écarté** (confirme le doc 00) |
| **Garage** | v2.6.0 (billet du 25/11/2026) | AGPLv3 | **Non** (« Missing ») | Non | **Pas de versionnement**, dont les travaux commencent en 2027. Un verrouillage « per the S3 API specification » est annoncé, derrière un drapeau et « pas entièrement correct ». La forge renvoie un défi anti-robot, donc les étiquettes n'ont pas été lues | **Écarté** (confirme le doc 00) |
| **SeaweedFS** | 4.55 (23/11/2026) | Apache-2.0 | Oui, avec legal hold (wiki du 30/01/2026) | **Non trouvée** dans le wiki | **57 avis de sécurité en 12 mois** (19 Critical, 24 High, 14 Moderate), **dont deux contournements d'Object Lock** : marqueurs à barre finale qui contournent COMPLIANCE (Moderate), et `DeleteBucket` qui ignore le verrou (High) | **Écarté pour un WORM** (le doc 00 le gardait en repli léger) |
| **Ceph RGW** (lu par Rook ; « Ceph hors cluster » de l'ADR 0006 n'est pas Rook) | Ceph Umbrella 21.2.0 (28/10/2026) ; Rook v1.21.3 (24/11/2026) | Non relue | Oui : `PUT ?object-lock` avec `DefaultRetention` GOVERNANCE ou COMPLIANCE (doc de développement) | Oui | **Application réelle de COMPLIANCE non décrite** ; `Content-MD5` facultatif. **Rook n'expose pas Object Lock** : le verrou se pose par l'API S3. Rook demande des disques bruts ; l'exemple d'object store veut 3 OSD sur 3 nœuds. Doc 04 : Ceph Scorecard 4,6, Rook 8,8 (« Sain ») | **Candidat lourd.** C'est celui que l'ADR 0006 cite déjà (« Ceph hors cluster ») |
| **Versity S3 Gateway** (versitygw) | v1.11.0 (06/11/2026) | Apache-2.0 | Oui (discussion #2521) | Oui (notes de v1.9.0) | **Avant v1.9.0, la rétention par défaut n'était pas inscrite par objet** : changer la règle pouvait déverrouiller, même en COMPLIANCE. Corrigé en v1.9.0, avec un outil de migration. Backend POSIX « conditionnel », **versionnement « expérimental »** sur POSIX, **doc contradictoire** sur `--object-lock-mode`. Ne jamais utiliser `--nometa`. Politique de sécurité présente. Pages `Global-Options` et `POSIX-versioning` **non lues**, alors qu'elles devraient trancher la contradiction | **Candidat léger** (une passerelle sur un système de fichiers), à mesurer |
| **RustFS** | 1.0.7 (26/11/2026) | Apache-2.0 | « Available » au README ; détails **seulement par des noms de tests** | Idem (noms de tests) | Très jeune : 1.0.0 en septembre 2026. SECURITY.md présent | **À lire plus avant** avant tout banc |
| **Zenko CloudServer** | 9.6.0 (25/11) | Apache-2.0 | Indices dans les notes de release ; la conception n'est qu'un plan de tests | Idem | Présenté comme émulateur pour développeurs et CI ; **aucune politique de sécurité** | **Écarté** |

Aucun autre serveur S3 maintenu, documentant COMPLIANCE, n'a été trouvé dans les sources lues.

## 3. Clé du cache dans l'OpenBao du projet

Sources : documentation et API Transit d'OpenBao ; `sdk/helper/keysutil/policy.go` (branche `release/2.7.x`) ; dans Nix 2.34.9, `signature/local-keys.cc`, `path-info.cc`, `keys.cc`, `binary-cache-store.{cc,hh}` et `signature/signer.{cc,hh}`.

**Faisable, d'après le code des deux côtés (non testé).**
- **Transit sait signer en ed25519** : Ed25519 pur sur l'entrée brute (`crypto.Hash(0)`, pas de pré-hachage). La clé n'est **pas exportable par défaut** (`exportable=false`, figé à la création). La sortie est `vault:v1:<base64>`.
- **Nix signe et vérifie en Ed25519** (libsodium `crypto_sign_detached` et `crypto_sign_verify_detached`) l'empreinte `1;<chemin>;<narHash>;<narSize>;<références>`. Le format est `<nom>:<base64 de 64 octets>`, et la clé publique fait 32 octets.
- **Nix 2.34.9 n'a aucun réglage de signature externe** : seulement `secret-key` et `secret-keys`, des fichiers. L'interface C++ `Signer` n'a qu'une implémentation locale. La signature se ferait donc **hors de Nix** :
  1. publier dans un cache de transit `file://` **sans clé** ;
  2. pour chaque narinfo, calculer l'empreinte, la faire signer par Transit, retirer `vault:v1:` et écrire la ligne `Sig: poc-nix-cache-…:<base64>` ;
  3. contrôler par `nix store verify` avec la clé publique ;
  4. **seulement ensuite**, envoyer vers le S3 WORM. Chaque narinfo n'y est alors écrit qu'une fois (N7).
- **Gain** : la clé ne sort jamais d'OpenBao, et chaque signature passe par une politique d'accès et par le journal d'audit d'OpenBao. Cela répond à l'exigence d'audit du propriétaire, et à la règle SLSA L3 qui tient la clé hors des étapes de build. C'est le modèle de la clé de provenance (doc 02) et de la clé `lien` (brique 09).
- **Témoin mesuré, sans OpenBao** ([`b9-temoins.sh`](../b9-temoins.sh), [`b9-temoins.log`](b9-temoins.log), 21:45:42Z) :
  - trois signatures du cache (`hex0-seed`, `go-1.26.10`, `gccgo-15.3.0`) **vérifient hors de Nix**, par OpenSSL 4.1.0 en Ed25519, sur l'empreinte recalculée depuis le narinfo ;
  - un narinfo altéré (NarSize + 1) est refusé ;
  - la clé fait 32 octets, la signature 64, en base64 standard.

  Une signature Ed25519 standard sur cette empreinte, comme celle de Transit, aura donc le bon format. C'est une déduction : l'essai avec Transit reste à faire.
- **Transport des signatures, mesuré** : une copie `file://` vers `file://` **sans clé** garde les 9 signatures, octet pour octet. L'étape 4 du schéma tient.
- **Non confirmé** : l'encodage de la clé publique renvoyé par `GET /transit/keys/:nom`.

## 4. Proposition (à décider par le propriétaire)

1. **Banc de la signature par l'OpenBao du projet** : OpenBao 2.7.2, sur `sc-confiance`, audit activé (J3 de la brique 08). Le propriétaire l'a placé « plus tard ». Ce banc n'est pas « à sec » : il crée une clé dans la zone Confiance, donc il demande un **accord nommé**. Avant de le lancer :
   - relever l'état d'OpenBao depuis le redémarrage de l'hôte de 18:40Z (il est peut-être scellé) ;
   - lire si une clé Transit peut être supprimée (option `deletion_allowed`, non relue). Sinon, la clé d'essai ne sera pas « jetable ».
2. **Choix du S3 pour un banc**, à installer seulement avec l'accord du propriétaire : **versitygw** (léger) ou **Ceph RGW par Rook** (lourd, déjà cité par l'ADR 0006). RustFS reste à lire plus avant. Avant l'installation :
   - passer le candidat par la grille du doc 04 (Scorecard, releases signées, mainteneurs) ;
   - lire ses pages non lues ;
   - régler une **rétention courte**, car COMPLIANCE ne s'annule pas par l'API.

   Le banc mesurerait :
   - COMPLIANCE refuse la suppression et la réécriture d'une version ;
   - la règle par défaut s'applique sans en-tête ;
   - un envoi multipart de Nix passe ;
   - un compte sans `DeleteObject` suffit à `nix copy`.
3. **Trier le cache** avant tout envoi : retirer les copies de l'arbre du dépôt (B8).

## Correction proposée au doc 00 (non appliquée)

La ligne 245 du doc 00 écarte « MinIO, Garage, SeaweedFS » et garde « SeaweedFS en repli léger ». Correction datée proposée :

> Note du 26/11/2026 (relevé B9 du banc Nix) : SeaweedFS est écarté aussi comme repli pour un WORM. Il a publié 57 avis de sécurité en 12 mois, dont deux contournements d'Object Lock.

## Additif du 2026-11-26T22:08:10Z : échange du propriétaire dans une session bifurquée

**Origine.** Message de la session bifurquée « c'est quoi versitygw », relu par le conseiller de cette session-là, reçu ici et repris sans relecture des sources. Il précise qu'**aucun accord n'a été donné** : ni installation, ni compte ou bucket OVH, ni envoi de données, ni modification du doc 00 ou de l'ADR 0006.

Questions du propriétaire, mot pour mot : « c'est quoi versitygw : c'est le seul que je ne connais pas » ; « penses-tu que worm est une bonne idée dans ce cas ci ? » ; « qu'en pense l'advisor ? » ; « et versitygw est bien pour tester ? » ; « le s3 d'ovh serait un bon candidat ? ».

**1. Le WORM, et où le mettre** (conclusion de la bifurcation)

- **Cache de travail : signé, sans WORM, nettoyable.**
  - Ce qui le protège : la signature (intégrité), le contrôle de l'écriture, et une étape de signature hors des constructions (SLSA L3).
  - La signature ne protège pas contre la suppression. Tant que l'archive n'existe pas, une simple copie suffit.
- **Archive (ADR 0006, brique 15) : WORM.** Elle contient la **fermeture complète de chaque livraison**, toolchains comprises, ce qui est la leçon du banc B.
  - Le bit à bit n'est mesuré que sur 2 chemins sur 2 382.
  - Trier ne fait rien gagner en volume (2,3 G).
- **Arguments mesurés contre un WORM sur le cache :**
  - une erreur y devient irréversible (les 4 copies du dépôt de B8) ;
  - chaque re-signature crée une nouvelle version d'un narinfo (N7, sur `file://`).

  Le volume n'est pas un argument : + 9 Mo par version au banc B.
- **Points ouverts :**
  - a) le journal d'audit d'OpenBao garde-t-il l'entrée signée en clair, ou son HMAC ? Le conseiller pense au HMAC, sans l'avoir lu. Où part ce journal, et pour combien de temps ? Si l'on ne peut pas lister ce qui a été signé, l'historique gardé par le WORM redevient un argument ;
  - b) le doc 02 prévoit un chemin de Zot vers le WORM. Les fermetures Nix exportées par livraison pourraient le suivre, plutôt qu'un second WORM (non mesuré, question pour l'ADR 0006).

**2. versitygw.** Un banc ne mesurerait que la réaction de Nix à l'API Object Lock de versitygw lui-même. Il ne prouverait rien sur un autre serveur, et ne doit pas servir d'archive : l'administrateur de l'hôte peut effacer (déduction). Précautions :
- au moins la v1.9.0, jamais `--nometa`, une rétention d'un jour ;
- lire les pages `Global-Options` et `POSIX-versioning`, passer la grille du doc 04 ;
- installer par `mise.toml`, version épinglée et vérifiée, avec l'accord du propriétaire.

**3. OVHcloud Object Storage : candidat à instruire, pas encore « bon candidat ».** Lu par la bifurcation le 26/11/2026 dans les guides `docs.ovhcloud.com/en/guides/storage-and-backup/object-storage/` : `s3-managing-object-lock` (mis à jour le 05/11/2026), `s3-versioning`, `s3-s3-compliancy`, `s3-choosing-the-right-storage-class-for-your-needs`, `cold-archive-overview`, `s3-identity-and-access-management`, `s3-limitations` et `s3-location`.

- **Lu :**
  - Object Lock en GOVERNANCE et en COMPLIANCE, legal hold, rétention par défaut du bucket (DefaultRetention).
  - Versionnement obligatoire, qui ne peut être que suspendu. Object Lock se choisit à la création du bucket, et ne s'ajoute ni ne se retire ensuite.
  - Rétention d'un jour au minimum, sans maximum.
  - En COMPLIANCE, le mode et la durée sont immuables pour tous les utilisateurs, selon le guide. Supprimer une version donne 403 ; supprimer sans version pose un marqueur.
  - Rétention et legal hold par objet : dans les Régions seulement, pas dans les Local Zones.
  - IAM par utilisateur : on peut écrire sans `s3:DeleteObject`. Mais le propriétaire du bucket garde FULL_CONTROL par ACL : il faut un **Deny explicite** sur `s3:DeleteObject` et sur `s3:BypassGovernanceRetention`. Les bucket policies ne sont pas encore disponibles.
  - Endpoint `https://s3.<region>.io.cloud.ovh.net` (SigV4), en style virtual-host ; le style path n'est pas documenté.
  - Régions en France : gra, rbx, sbg (1-AZ) et eu-west-par (3-AZ, seule à avoir Cold Archive).
  - Limites : PUT simple jusqu'à 5 GiB, 100 000 versions par objet, 300 PUT/s par bucket.
- **Déduit :** l'archive n'échapperait à un attaquant de la forge **que si** l'hôte ne porte qu'une clé S3 d'écriture, avec le Deny explicite, et jamais les identifiants du compte OVH.
- **Non trouvé :**
  - les classes de stockage couvertes par l'Object Lock ;
  - si le support d'OVH peut lever une rétention COMPLIANCE ;
  - ce que deviennent les objets verrouillés quand le projet est supprimé ou impayé ;
  - l'exigence de `Content-MD5` ;
  - les certifications de l'Object Storage hors Cold Archive (ISO 27001 et HDS sont cités pour Cold Archive seulement ; SecNumCloud non trouvé) ;
  - les tarifs (stockage, sortie, requêtes) ; sous COMPLIANCE, on paie jusqu'à l'échéance ;
  - la compatibilité de Nix avec le style d'adressage (`addressing-style=virtual` probable, non testé).
- **Avant tout envoi externe :** trier le cache, qui contient 4 copies de l'arbre du dépôt (B8). Chez un tiers et en COMPLIANCE, l'erreur serait irréversible.

**4. Question au propriétaire, reposée avec trois options, sans recommandation :**
- aucun banc S3 maintenant : le cache n'a pas besoin de WORM, et l'archive relève de la brique 15 ;
- versitygw en local : rien ne sort, mais on n'apprend que sa réaction à lui ;
- un bucket d'essai sur la cible, OVH par exemple, avec une rétention d'un jour, soumis à un accord explicite (compte, coût, données).

