# Jalon B11 : signature du cache Nix par Transit, sur un OpenBao jetable (prédictions écrites à 2026-11-26T22:49:20Z, avant passage)

**Origine.** Choix du propriétaire, le 26/11/2026, à la question « Quelle suite pour le cache Nix ? » : « Clé dans OpenBao ».

**Ce choix fixe la direction, pas l'écriture dans la zone Confiance.** Comme pour la clé `vex` de la 07b, la pose est d'abord éprouvée sur un OpenBao **jetable**. L'OpenBao du cluster (`sc-confiance`) n'est que relu : à 22:46:43Z, version 2.7.2, initialisé et descellé, quatre clés Transit (`chains`, `scanner`, `tsa`, `vex`, toutes `deletion_allowed=false`), audit en fichier et sur la sortie standard vers Alloy. La pose réelle demandera un accord nommé, sur la liste exacte des écritures.

## Conditions

**Serveur.**
- Binaire `bao` 2.7.2 extrait de l'image signée par la 07b (`07b-p2-bao.sh`), sha256 `9c5f3628…` recontrôlé.
- Mode `-dev -dev-tls`, écoute sur `127.0.0.1:18200`, audit en fichier déclaré dans la configuration (mécanisme du banc de la 07b).
- Dossier `~/.cache/supply-chain-poc/nix-b11/`. Jetons dans `secrets/` (0600), lus par `tools/secrets-depot.sh`. Le serveur est arrêté à la fin du banc.

**Pose sur le banc** (la liste qui serait soumise pour le cluster) :
- un moteur Transit **dédié**, `nix-transit/`, réglé avec `audit_non_hmac_request_keys=input`. L'empreinte signée est publique ; le réglage ne touche pas `transit/`, qui porte chains, scanner, tsa et vex ;
- la clé `cache`, ed25519, non exportable, sans sauvegarde en clair ;
- la politique `nix-signature` : lecture de `nix-transit/keys/cache`, signature par `nix-transit/sign/cache`, révocation de soi ;
- pour le banc seulement, un jeton fils de la racine : `nix-signature` seule, sans `default`, 30 min. L'identité du signataire en production n'est pas décidée.

**Témoins posés à côté** : la clé `autre` dans `nix-transit/`, et `transit/` avec la clé `vex` (ecdsa-p256), comme sur le cluster.

**Données.** Un mini-cache `file://` **sans signature**, construit à partir du store de B7, de quatre chemins publics :
- `kaem-unwrapped-1.9.1`, sans `CA:` ni référence ;
- `binutils-wrapper-2.46-info`, sans `CA:`, qui référence `binutils-2.46-info` (également sans `CA:`) ;
- `hex0-seed`, avec `CA:`, comme témoin.

Les signatures sont posées hors de Nix (schéma de B9) : empreinte `1;chemin;NarHash;NarSize;références`, signée par Transit, `vault:v1:` retiré, puis ligne `Sig: poc-nix-bao-1:<base64>` ajoutée au narinfo.

## Prédictions

| N° | Contrôle | Prédiction |
|---|---|---|
| P1 | Pose du moteur, de la clé, de la politique et du jeton, puis relecture | Réussie. Clé : `ed25519`, `exportable=false`, `allow_plaintext_backup=false`, `deletion_allowed=false` |
| T1 | Clé publique lue dans `nix-transit/keys/cache` | Base64 standard de **32 octets**. Nix l'accepte sous le nom `poc-nix-bao-1` |
| T2 | Signature unitaire de chaque empreinte | `vault:v1:` suivi d'une base64 de **64 octets**. OpenSSL la vérifie sur l'empreinte ; un témoin altéré (`NarSize + 1`) est refusé |
| T2b | Signature des mêmes empreintes par `batch_input` | Acceptée. **Signatures identiques** à celles de T2, Ed25519 étant déterministe |
| T3 | `nix store verify --all` du mini-cache | Avec la seule clé `poc-nix-bao-1` : 0 erreur. Avec la seule clé `poc-nix-cache-1` : échec pour les 3 chemins sans `CA:`, `hex0-seed` accepté |
| T4 | Substitution dans un store vierge, `XDG_CACHE_HOME` vide, `require-sigs` | Avec la seule clé `poc-nix-bao-1` : les 4 chemins, référence comprise. Avec la seule clé `poc-nix-cache-1` : `kaem-unwrapped` refusé |
| T5 | Ce que permet le jeton `nix-signature` | Accepté : lecture de la clé `cache`, signature par `cache`. Refusé : signature par `autre`, signature par `transit/vex`, export, configuration et sauvegarde de `cache`, rotation, création d'un jeton fils. Révocation de soi acceptée, puis signature refusée |
| T6 | Journal d'audit, pour `nix-transit/sign/cache` | Requête unitaire : `input` **en clair**, décodé égal à l'empreinte. Requête par lot : **incertain**, l'exemption visant peut-être la seule clé de premier niveau. Réponse : `signature` en HMAC. Témoin `transit/sign/vex` par la racine : `input` en HMAC |
| T7 | Re-signature d'une **copie** des 2 382 narinfo du cache de B8 (les NAR partagés par liens physiques, jamais modifiés), par lots, puis `nix store verify --all` avec la seule clé `poc-nix-bao-1` | Réussie, 0 erreur. Durée mesurée, non prédite. Le cache de B8 est inchangé (même empreinte de l'ensemble des narinfo avant et après) |

Script : [`b11-banc.sh`](../b11-banc.sh), outil [`b11-signer.py`](../b11-signer.py), politique [`b11/nix-signature.hcl`](../b11/nix-signature.hcl), commités avec ces prédictions.

Ce banc ne mesure qu'un OpenBao 2.7.2 en mode dev. Il ne prouve rien du stockage raft, du scellement ni de l'audit vers Loki du cluster.

## Additif : témoin du contenu pour T7 (écrit à 2026-11-26T22:53:09Z, après le passage, avant ce témoin)

T7 a vérifié 2 382 chemins en 2 s, durée qui fait douter d'une relecture du contenu des NAR. Témoin, sur une copie du mini-cache dont les NAR sont des fichiers propres (aucun lien vers le cache de B8) :

| N° | Contrôle | Prédiction |
|---|---|---|
| T7c | Un octet du NAR de `kaem-unwrapped` modifié, puis `nix store verify --all` avec la clé `poc-nix-bao-1` | Échec : le chemin est signalé comme modifié (hash différent), code non nul |
| T7t | Somme des `NarSize` du cache de B8 | Relevée, pour juger si 2 s est plausible |

## Additif : réversibilité de la pose (écrit à 2026-11-26T22:56:44Z, avant passage)

Avant de demander la pose sur le cluster, il faut savoir comment la défaire. Banc à part, [`b11-reversibilite.sh`](../b11-reversibilite.sh), sur un OpenBao 2.7.2 jetable **neuf** : `b11-banc.sh` n'est pas relancé. La pose de P1 y est refaite, avec `transit/` et sa clé `vex` comme témoins.

| N° | Contrôle | Prédiction |
|---|---|---|
| R1 | `DELETE nix-transit/keys/cache` avec `deletion_allowed=false` | Refusé (400), clé intacte |
| R2 | `deletion_allowed=true` par `keys/cache/config`, puis `DELETE` | Config 200 (ou 204), suppression 204, puis lecture 404 |
| R3 | Clé `cache` recréée, puis `secrets disable nix-transit/` | Réussi : `nix-transit/` absent des montages, `sign/cache` impossible |
| R4 | `nix-transit/` et `cache` recréés | Nouvelle clé publique, **différente** : une clé supprimée ne revient pas |
| R5 | Témoin, à chaque étape : `transit/keys/vex` | Clé publique et version inchangées ; signature par la racine toujours acceptée |
