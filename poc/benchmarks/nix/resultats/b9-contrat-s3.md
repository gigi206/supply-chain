# Contrat S3 d'une cible WORM, indépendant du fournisseur (relevé B9, 26/11/2026)

**Origine.** Précision du propriétaire, mot pour mot : « ovh serait une cible de production parmis d'autres s3 cloud ou meme un s3 local sur un autre serveur ». La cible est donc **plurielle**. Rien de propre à un fournisseur n'entre dans la conception : chaque cible passe le même contrat avant la production.

**Ce que ce document ne décide pas.** Il ne dit pas si la cible WORM reçoit le cache servi, l'archive, ou les deux. Le partage « cache sans WORM, archive en WORM » vient de la session bifurquée (additif de [`b9-etude-s3-worm.md`](b9-etude-s3-worm.md)) et n'a pas été accepté par le propriétaire. Aucun compte n'est créé chez un fournisseur ; seul versitygw est installé, en local, pour l'essai de B10.

## 1. Contrôles par l'API (testables sur toute cible)

Le script : [`b9-conformite-s3.sh`](../b9-conformite-s3.sh). Il a été joué contre versitygw en local au banc B10 ([`b10.md`](b10.md)). Le premier passage a corrigé cinq défauts du script. Le deuxième a montré que S8 ne testait pas les signatures, car les deux chemins d'origine portent `CA:`. Le troisième est conforme partout.

**Clés demandées à chaque cible :**
- une clé d'écriture (§ 3) ;
- une clé d'administration en **lecture**, pour S1, S2 et la relecture de l'ancienne version en S7 (la clé d'écriture n'a pas `GetObjectVersion`) ;
- l'administrateur de la cible pour V1 à V3 et D0/D1 (B10). Sur un cloud, c'est le propriétaire qui les joue.

- **Données d'essai** : un mini-cache signé `poc-nix-cache-1` de trois chemins **publics**. Rien du projet ne sort.
  - `hex0-seed` (229 octets) et `linux-6.18.7.tar.xz` (154 330 992 octets compressés, au-dessus du seuil multipart de 100 MiB) sont à hash fixe : leurs narinfo portent `CA:`, et Nix les accepte sans signature de confiance.
  - `kaem-unwrapped-1.9.1` (114 520 octets) est adressé par ses entrées, sans `CA:` : c'est le seul dont la substitution dépend de la signature. S5 à S7 portent sur lui (ajout B10).
- **Envoi** : par `nix copy` lui-même (Nix 2.34.9 de l'hôte, qui gère le store S3 avec l'authentification AWS, en style path pour un endpoint personnalisé : relevé de 22:16:10Z).
- **Contrôles du verrou** : par `curl --aws-sigv4`, que le curl 8.23.0 de l'hôte accepte.

| N° | Contrôle | Résultat attendu |
|---|---|---|
| S1 | `GET ?object-lock` du bucket | `ObjectLockEnabled=Enabled`, `DefaultRetention` en **COMPLIANCE**, au moins 1 jour |
| S2 | `GET ?versioning` | `Enabled` |
| S3 | `nix copy` du mini-cache avec la **clé d'écriture**, qui n'a ni `DeleteObject` ni `BypassGovernanceRetention` | Réussi |
| S4 | `HEAD` de chaque objet envoyé | `x-amz-object-lock-mode: COMPLIANCE` et une date d'échéance d'au moins 1 jour, **sans aucun en-tête Object Lock à l'envoi** |
| S5 | `DELETE ?versionId=` puis `DELETE` sans version, par la clé d'écriture | Les deux refusés (403). Un marqueur de suppression posé serait un échec de l'IAM. Ce refus éprouve l'IAM, pas le verrou : celui-ci l'est par V1 et V2 |
| S6 | `PUT ?retention` qui raccourcit l'échéance (scénario de l'avis GHSA-c7wx-9pfv-whxh de versitygw) | Refusé. Par la clé d'écriture, ce refus éprouve l'IAM ; le verrou l'est par V1 (administrateur) |
| S7 | Réécrire un narinfo, puis `GET ?versionId=` de l'ancienne version | Une nouvelle version est créée, l'ancienne est relue à l'identique |
| S8 | Substitution dans un store vierge depuis le S3, avec notre clé publique seule, puis `nix store verify` sur le S3 | Réussie, 0 erreur |
| S9 | Cible auto-hébergée seulement : l'administrateur efface sous le serveur la donnée d'un objet verrouillé | **Attendu possible.** Le contrôle sert à mesurer la limite, pas à la nier |
| S8n | Ajout B10. Substitution dans un second store vierge avec la seule clé d'Hydra | Refusée pour le chemin sans `CA:`. Acceptée pour un chemin `CA:` (témoin du comportement de Nix) |
| V1+ | Ajout B10. L'administrateur **allonge** la rétention d'une version | Accepté. C'est le témoin positif de V1 |
| V1 | Ajout B10. L'administrateur raccourcit la rétention COMPLIANCE d'une version (avec et sans `x-amz-bypass-governance-retention`) | Refusé, échéance inchangée |
| V2 | Ajout B10. L'administrateur fait `DELETE ?versionId=` sur cette version | Refusé, version lisible |
| V3 | Ajout B10. L'administrateur fait `DELETE` sans version | Marqueur posé, accepté. La version verrouillée reste lisible par `?versionId=`. Limite à connaître : déni de service, pas falsification |
| D0, D1 | Ajout B10. `DELETE` par la clé d'écriture, sous un `Allow` de `DeleteObject` seul (D0), puis sous le même `Allow` avec le `Deny` (D1) | D0 accepté (sinon le témoin ne prouve rien), D1 refusé |

## 2. Questions à poser à chaque cible (non testables)

| N° | Question |
|---|---|
| Q1 | Qui peut lever une rétention COMPLIANCE : le support du fournisseur, l'administrateur du stockage ? |
| Q2 | Que deviennent les objets verrouillés si le compte ou le projet est fermé, ou impayé ? |
| Q3 | Tarifs : stockage, requêtes, sortie. Sous COMPLIANCE, on paie jusqu'à l'échéance |
| Q4 | Localisation, juridiction, certifications |
| Q5 | Les releases du serveur sont-elles signées, et l'image vérifiable ? Cible auto-hébergée seulement |

## 3. Exigence commune au cloud et à « un autre serveur » (déduction)

**L'administration du stockage est séparée de celle de la forge.**
- La forge ne porte qu'une **clé d'écriture** : `PutObject`, `GetObject`, `ListBucket`, avec un Deny explicite sur `DeleteObject` et `BypassGovernanceRetention`. Elle ne porte jamais les identifiants d'administration du stockage ni du compte.
- Le bucket, son verrou et sa règle par défaut sont posés par l'administrateur de la cible, pas par la forge.
- Sans cette séparation, le verrou ne protège pas contre un attaquant de la forge. C'est une déduction : aucune cible n'a été mesurée.

## 4. Paramètres par cible (réglages de Nix 2.34.9)

| Réglage | Rôle | Valeur par défaut |
|---|---|---|
| `endpoint` | URL de la cible ; vide pour AWS | vide |
| `region` | Région de signature SigV4 | `us-east-1` |
| `scheme` | `https` ou `http` | — |
| `addressing-style` | `auto` : virtual-host pour AWS, **path pour un endpoint personnalisé** ; `virtual` ou `path` pour forcer. OVH ne documente que virtual-host (bifurcation) : à fixer par cible | `auto` |
| `profile` | Profil d'identifiants AWS | `default` |
| `storage-class` | Classe de stockage. L'Object Lock de chaque classe est à vérifier par cible (non trouvé chez OVH) | — |
| `multipart-upload` | Envoi en plusieurs parties, **désactivé par défaut**. Les parties n'ont pas de `Content-MD5` | `false` |

**Secrets.** Les clés d'écriture de chaque cible iront dans un nouveau dossier de secrets, `~/.cache/supply-chain-poc/s3/<cible>/` (0600), à ajouter à `tools/secrets-depot.sh` le jour où il existera.

## 5. Ce que valent les candidats lus face à ce contrat

| Candidat | Usage possible | Raison |
|---|---|---|
| **versitygw** v1.11.0 | **Serveur d'essai local seulement**, pour valider le script et la réaction de Nix | L'avis **GHSA-c7wx-9pfv-whxh** (medium, 08/09/2026) montre qu'une rétention COMPLIANCE pouvait être **raccourcie**, et son état de correction est contradictoire (« none known » contre « 1.8.0 »). 10 avis depuis 07/2025 (1 critical, 3 high, 4 medium, 2 low). Un mainteneur fait environ 61 % des commits du top 10. Releases non signées, seulement un `checksums.txt`. Scorecard indisponible (404). Versionnement POSIX « expérimental ». L'activation d'Object Lock n'est montrée que dans le PoC d'un avis. Sur l'hôte, il ne représente pas « un autre serveur ». **Mesuré en B10** : contrat conforme, scénario de GHSA-c7wx refusé pour la racine ([`b10.md`](b10.md)) |
| **Ceph RGW** | Cible auto-hébergée sérieuse, à mesurer | Rétention COMPLIANCE par défaut documentée ; application non décrite ; lourd |
| **Cloud** (OVH et autres) | Cible de production, à passer au contrat | C'est le propriétaire qui crée le compte, le bucket et la clé ; la forge n'y touche jamais. Rétention d'un jour pour l'essai |
