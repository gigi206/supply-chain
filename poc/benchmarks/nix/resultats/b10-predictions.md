# Jalon B10 : contrat S3 (B9) joué contre versitygw en local, prédictions avant passage

Accords du propriétaire, le 26/11/2026 :
- choix de la cible : « Serveur local d'essai » ;
- installation : « J'autorise », en réponse à « J'installe versitygw 1.11.0 par mise et je le lance en local pour le banc ? ».

## Conditions

**Outil.**
- versitygw 1.11.0 (build `e42ae7ab`), installé par mise avec le backend aqua.
- Vérification par sha256 seulement : `1f075c9d…` de `checksums.txt`, identique à l'empreinte de GitHub, et figé dans `mise.lock`. Les releases ne sont pas signées.

**Serveur.**
- Backend posix, versionnement par `--versioning-dir`, IAM interne par `--iam-dir`.
- Écoute sur `127.0.0.1` seulement, comme service utilisateur, journal d'accès dans un fichier.
- Données sous `~/.cache/supply-chain-poc/s3/versitygw-essai/`.

**Clés** (dossier de secrets 0600, ajouté à `tools/secrets-depot.sh`) :
- `racine`, l'administrateur de la cible : il crée le bucket, son verrou et sa politique ;
- `forge`, rôle `user` : la clé d'écriture.

**Bucket `nix-essai`.**
- Créé avec Object Lock, versionnement `Enabled`, règle par défaut COMPLIANCE d'**un jour**.
- Politique de bucket : `Allow` à `forge` pour `PutObject`, `GetObject` et `ListBucket` ; `Deny` explicite sur `DeleteObject`, `DeleteObjectVersion`, `PutObjectRetention` et `BypassGovernanceRetention`.

**Contrôles.** Le contrat S1 à S8 de [`b9-contrat-s3.md`](b9-contrat-s3.md), par le script [`b9-conformite-s3.sh`](../b9-conformite-s3.sh) (premier passage contre un serveur), avec les deux chemins publics (`hex0-seed`, `linux-6.18.7.tar.xz`). Puis S9 à la main : effacer sous le serveur le fichier d'un objet verrouillé.

## Prédictions

| N° | Prédiction |
|---|---|
| S1 | `ObjectLockEnabled=Enabled`, COMPLIANCE, 1 jour |
| S2 | `Enabled` |
| S3 | `nix copy` réussi avec la clé `forge`, en style path |
| S4 | Les objets portent `x-amz-object-lock-mode: COMPLIANCE` et une échéance d'environ J+1, sans en-tête à l'envoi |
| S5 | Avec versionId : 403. Sans version : **incertain**, car la prise en compte du `Deny` par versitygw n'est pas lue. 403 si elle est appliquée, sinon un marqueur de suppression posé (échec de l'IAM) |
| S6 | Raccourcir la rétention avec la clé `forge` : refusé (403, par le `Deny`). Le scénario de l'avis GHSA-c7wx (raccourcissement par un compte autorisé) est **aussi tenté avec la clé `racine`** : **incertain**, l'état de correction de l'avis étant contradictoire |
| S7 | Nouvelle version créée ; l'ancienne relue à l'identique |
| S8 | Substitution réussie avec notre seule clé publique, malgré la ligne ajoutée au narinfo par S7 (la signature ne couvre pas ce champ) ; `nix store verify` OK |
| S9 | Effacer le fichier sous le serveur **réussit**, et l'objet disparaît pour les clients : le verrou ne protège pas contre l'administrateur de l'hôte |

Ce banc ne mesure que versitygw. Il ne prouve rien d'une autre cible.
