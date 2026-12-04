# ADR 0003 : clés, signature (OpenBao, OpenPGP), horodatage, TUF

- **Statut** : **Accepté** le 2026-12-02 (décision du propriétaire, verbatim : « Accepter l'ADR 0003 », sur la question « Accepte-t-on l'ADR 0003 tel qu'il est rédigé ? » ; note de 2026-12-02T21:06:48Z) : voir [Décision (phase 3)](#décision-phase-3). Additif de la brique 17 (clé Transit `trace`) accepté le 04/12/2026 (« Accepter l'additif », 2026-12-04T12:48:20Z), en fin de fichier. Historique : Proposé (rédigé le 02/12/2026, 2026-12-02T20:59:14Z) ; avant, À rédiger, seules les deux sections de la brique 09 étant écrites.
- **Date** : 2026-11-20 (sections de la brique 09, écrites à 2026-11-20T00:14:01Z UTC) ; décision de la phase 3 rédigée le 2026-12-02 (2026-12-02T20:59:14Z)
- **Décideurs** : propriétaire du projet

## Décision (phase 3)

*Rédigée le 02/12/2026 (2026-12-02T20:59:14Z), sur « Phase 3 (ADR) », verbatim, réponse du propriétaire à la question « Par quoi continue-t-on ? » ; retouchée à 2026-12-02T21:03:23Z après relecture du conseiller.* Cette section recense les clés du PoC et reprend les décisions déjà prises par le propriétaire et les mesures, sans décision nouvelle. Elle est **acceptée** par le propriétaire le 02/12/2026 (2026-12-02T21:06:48Z) : « Accepter l'ADR 0003 », verbatim, avec ses réserves et ses points non mesurés. Les sections reprises de la brique 09 et leurs additifs, plus bas, restent inchangés. Sauf mention, l'état est celui du rejeu de zéro du 01/12/2026 ([journal principal](../../poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1.log)). Le tableau du [doc 02, §6](../02-architecture.md#6-clés-et-confiance-adr-0003) est la cible, pas une décision de cet ADR.

### Séparation des clés par usage (PoC)

Les cinq clés Transit sont dans OpenBao 2.7.2 (pod `openbao-0`, `sc-confiance`), en `ecdsa-p256`, non exportables et en version 1 ([relevé du 01/12](../../poc/bricks/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/openbao-lien-go-cle_lien.log), lignes 40 à 44). Elles sont sans sauvegarde en clair d'après leurs commandes de création (lu) ; la suppression non autorisée n'est relevée que pour `lien` (même relevé, ligne 36). La limitation de chaque rôle à sa propre clé est mesurée pour `tsa`, `scanner` et `lien` ; pour `chains` et `vex`, elle est lue dans leur politique (pour `vex`, mesurée aussi sur un OpenBao jetable de banc, 07b, T3).

| Clé | Emplacement | Qui l'utilise | Usage | Clé publique | Refus mesurés | Réserve |
|---|---|---|---|---|---|---|
| `chains` | Transit | rôle JWT `tekton-chains`, jeton de 5 min, politique [`chains-signature`](../../poc/bricks/08-trust-plane/openbao/chains-signature.hcl) | provenance signée par Chains | [`chains-cle-publique.pem`](../../poc/bricks/08-trust-plane/resultats/chains-cle-publique.pem), commitée | 01/12, avec le jeton de Chains : export, passage en exportable, sauvegarde en clair, création d'une clé Transit, liste des moteurs et un sixième essai refusés en 403 ([essais](../../poc/bricks/08-trust-plane/resultats/openbao-essais.log), lignes 9 à 14) ; même clé après un redémarrage d'OpenBao (journal principal, ligne 689) | suppression jamais essayée |
| `tsa` | Transit | rôle JWT `tsa`, jeton périodique d'1 h, politique [`tsa-signature`](../../poc/bricks/08-trust-plane/tsa/tsa-signature.hcl) | jetons RFC 3161 (timestamp-authority v2.2.0) | chaîne [`tsa-chaine.pem`](../../poc/bricks/08-trust-plane/resultats/tsa-chaine.pem), commitée | 01/12 : export, passage en exportable, sauvegarde, signature avec `chains` refusés ; 7 refus, 2 connexions croisées refusées ([essais](../../poc/bricks/08-trust-plane/resultats/tsa-essais.log), lignes 20 à 30) | suppression jamais essayée |
| `scanner` | Transit | rôle JWT `scanner`, jeton de 300 s, politique [`scanner-signature`](../../poc/bricks/07a-sbom-grype/politique/scanner-signature.hcl) | prédicats de scan | [`scanner-cle-publique.pem`](../../poc/bricks/07a-sbom-grype/resultats/scanner-cle-publique.pem), commitée | 01/12 : export, passage en exportable, sauvegarde refusés ; signature refusée après révocation du jeton ; 11 refus ([essais](../../poc/bricks/07a-sbom-grype/resultats/g3_essais.log), lignes 9 à 18) | suppression jamais essayée |
| `vex` | Transit | `userpass`, utilisateur `proprietaire`, jeton de 900 s, politique [`vex-signature`](../../poc/bricks/07a-sbom-grype/politique/vex-signature.hcl) | documents VEX ([ADR 0004](0004-vulnerabilites-vex.md)) | [`vex-cle-publique.pem`](../../poc/bricks/07a-sbom-grype/resultats/vex-cle-publique.pem), commitée | export, passage en exportable, sauvegarde refusés le 22/11 sur la clé d'alors ([essai](../../poc/bricks/07a-sbom-grype/resultats/vex-openbao-essai.log), lignes 29 à 31) ; suppression refusée sur un OpenBao jetable de banc seulement (07b, T3) | essais non refaits sur la clé en service (le mode rejeu les refuse) |
| `lien` | Transit | aucun rôle : jeton orphelin de 72 h, non renouvelable, en fichier sur l'hôte d'administration ; politique [`lien-signature`](../../poc/bricks/09-openpgp-signing/politique/lien-signature.hcl) | attestation de lien (D3 de la 09) | [`lien-cle-publique.pem`](../../poc/bricks/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/lien-cle-publique.pem) (SPKI `813fa149…`), commitée ; les deux fichiers plus anciens ne correspondent plus à aucune clé | 01/12 : signature avec `chains`, `tsa` et `scanner` refusée, export refusé ([accès](../../poc/bricks/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/openbao-lien-go-acces_lien.log), lignes 32 à 36) | passage en exportable et suppression jamais essayés |
| Tâches et pipelines (J6) | fichier P-256 sur l'hôte d'administration | `tkn task sign`, depuis l'hôte | annotation `tekton.dev/signature` (Trusted Resources) | `taches.pub` sur l'hôte, injectée dans la VerificationPolicy ; **non commitée** | 01/12 : tâche non signée, modifiée ou signée par une autre clé refusée ([journal](../../poc/bricks/08-trust-plane/resultats/politique-taches.log), lignes 23 à 25) ; clé distincte de celles de Chains et du TSA (journal principal, lignes 1357 à 1359) | clé copiable par le root de l'hôte |
| OpenPGP du PoC (09) | fichier RSA 4096 v4 sur l'hôte d'administration, sans phrase de passe ; empreinte `29BA1C48…BCF03A86`, expire le 19/11/2027 ([relevé](../../poc/bricks/09-openpgp-signing/resultats/o2-cle.log), lignes 5 et 6) | scripts de l'hôte, dans des racines sans réseau | rpm, `repomd.xml.asc`, `Release` et `InRelease` | empreinte seule archivée | autre clé refusée par dnf (O3) et par apt (rejeu du 01/12) | voir « Clé OpenPGP… » plus bas (écart de production) |
| VSA (10) | paire cosign P-256 dans la VM `sc-replay`, compte `replay` | domaine de replay | VSA | [`vsa-cle-publique.pem`](../../poc/bricks/10-independent-replay/resultats/vsa-cle-publique.pem), commitée | N3 : VSA vérifiée avec la clé de Chains et provenance vérifiée avec la clé de VSA, refusées le 04/11 ([relevé](../../poc/bricks/10-independent-replay/resultats/r5-lire_vsa.log), lignes 4 et 6), refusées encore le 01/12 sur la VSA du deb ([reprise 3](../../poc/bricks/08-trust-plane/resultats/rejeu-go-amont-1-reprise-3.log), lignes 371 et 373) | mot de passe dans le même dossier ; le root de l'hôte peut lire le disque de la VM |
| Racine TSA (J5) | fichier P-256 sur l'hôte d'administration, certificat de 10 ans (jusqu'au 26/10/2036, `pathlen:0`) | `tsa.sh` | certifier la feuille TSA seulement, hors de la CA TLS | dans la chaîne commitée | jamais recréée (« racine TSA existante », [relevé](../../poc/bricks/08-trust-plane/resultats/tsa-pki.log), ligne 2) | en ligne sur l'hôte, alors que la cible la veut hors ligne |
| CA TLS du PoC | fichier P-256 sur l'hôte d'administration, 365 jours (jusqu'au 29/10/2027), contraintes de nom, `pathlen:0` | scripts de l'hôte | TLS de Zot, Forgejo, OpenBao et des clients Loki | certificat sur l'hôte | certificat hors périmètre refusé ([relevé](../../poc/bricks/08-trust-plane/resultats/stockage-pki.log)) | voir « PKI TLS » |
| CA par nœud du relais de journaux (19b, D17) | fichiers P-256 sur l'hôte, 180 jours | Alloy de chaque nœud | mTLS vers le relais | certificats sur l'hôte | la CA du PoC refuse leurs certificats ([relevé](../../poc/bricks/19b-journalisation/resultats/l3-certificats_l3.log)) | absentes de l'alerte d'expiration A6 |
| Secret HMAC du webhook | 32 octets aléatoires, dans `kv/` d'OpenBao et dans un Secret copié | intercepteurs de Triggers | `X-Hub-Signature-256` | sans objet | en-tête absent refusé, deux corps à signature fausse refusés (journal principal, lignes 945 à 948) | secret partagé, pas une signature |
| Émetteur des comptes de service | clé de RKE2 sur `sc-confiance`, partie publique inscrite dans OpenBao | Kubernetes | fonde tous les rôles JWT d'OpenBao | dans OpenBao | `kid` vérifié | déduit : une compromission de cette clé donnerait tous les rôles JWT |

**OpenBao lui-même** : une seule part de descellement, seuil 1 ; le jeton root et la clé de descellement sont en fichiers 0600 sur l'hôte d'administration, passés par l'entrée standard de `kubectl exec` ; le jeton root n'est pas révoqué après la configuration. Quiconque le détient peut rendre une clé exportable, de façon irréversible ([README de la 08](../../poc/bricks/08-trust-plane/README.md), J3). **Clés du cache Nix** (`nix-transit/`) : hors de cette branche, perdues à chaque recréation d'OpenBao.

### Horodatage

- Jetons RFC 3161 émis par la clé Transit `tsa`, certifiée par la racine TSA dédiée. La feuille dure 365 jours et a été réémise au rejeu du 01/12 (jusqu'au 01/12/2027, [relevé](../../poc/bricks/08-trust-plane/resultats/tsa-openbao.log), lignes 42 à 44).
- **Émission automatique (J6)** : un CronJob de l'espace `horodatage` parcourt chaque minute les dépôts de `builds/` dans Zot, vérifie chaque enveloppe par la clé de Chains avant toute demande au TSA, puis revérifie le bundle horodaté avant de le publier ([README de la 08](../../poc/bricks/08-trust-plane/README.md), J6). Au rejeu du 01/12 : 11 OK, 0 KO (journal principal, lignes 1540 à 1607).
- **Chemin de vérification retenu en J5** : bundle réémis dans un dépôt séparé, vérifié par cosign v3.1.4 dans la porte (conteneur `horodatage` de son Job). Sur ce chemin, au 01/12 : bundle valide accepté ; aucun bundle, bundle sans jeton, jeton altéré, jeton d'une autre signature et jeton d'une TSA étrangère refusés (J5, journal principal, lignes 1202 à 1207). **Dans la porte**, test 8 du 01/12 : image réelle et copie admises, chaque cas sans horodatage valide refusé par le contrôle 9, 24 OK, 0 KO (journal principal, lignes 3884 à 4019).
- **Réserves** :
  - le chemin historique (tag `.att` de Chains) accepte une attestation sans jeton : constat de la ligne 1209, ce chemin n'est pas celui de la porte ;
  - Kyverno 1.19.2 plante sur `tsaCertChain` avec un attestor à clé (« nil pointer dereference ») : quatre ÉCART connus au rejeu du 01/12 (lignes 1334 à 1339) ; décisions identiques entre le CLI et l'admission (25 cas sur 25, ligne 1346), mais un jeton valide y est refusé (FAIL au lieu de PASS) ; issue kyverno/kyverno#18525 publiée le 08/11. D'où cosign, pas Kyverno, pour le contrôle 9.

### Rotation

- **Aucune rotation Transit exercée** : toutes les clés en version 1, `auto_rotate_period` à `0s` ([relevé](../../poc/bricks/07d-deb-go126/resultats/rejeu-bloc-go-amont-3/openbao-lien-go-cle_lien.log), ligne 13).
- Les clés d'OpenBao ne changent que lorsqu'OpenBao est recréé : rejeux du 23/11 et du 01/12. Leurs clés publiques neuves sont commitées (`752d2902` pour le 01/12), les témoins antérieurs sont périmés, les VEX re-signés ; la VSA du deb est re-poussée sans être refaite.
- Les clés hors d'OpenBao sont gardées par les rejeux : tâches, racine TSA, CA TLS, VSA, OpenPGP.
- **Expirations** : l'alerte A6 surveille la CA du PoC, Zot, Forgejo, OpenBao, la feuille et la racine TSA ([script](../../poc/bricks/19-observabilite/observabilite.sh)). Ne sont pas surveillées : les CA par nœud de la 19b (180 jours) et la clé OpenPGP (19/11/2027).
- Cible du doc 02 (rotation périodique de la clé de provenance, rotation des tâches par republication des bundles) : **non mesurée**.

### Révocation

- Certificat de révocation OpenPGP **créé le 19/11, jamais éprouvé** (aucun import, aucun essai).
- Révocation d'un jeton OpenBao mesurée pour `scanner` (signature refusée après révocation). Révocation d'un jeton par lui-même non essayée pour `lien`.
- Pour les clés cosign et Transit, aucune liste de révocation n'est utilisée : la vérification se fait par clé publique épinglée (porte, ConfigMaps, VerificationPolicy). Par déduction, retirer une clé passe par le remplacement de la clé publique attendue. Ce remplacement est exercé par les rejeux de zéro et par le [banc de rejeu des VEX](../../poc/bricks/07a-sbom-grype/resultats/07b-rejeu-vex-banc.sh) de la 07b, qui remplace le `.pem`.

### Distribution des clés publiques et TUF

- PoC : les clés publiques sont commitées dans ce dépôt (Chains, scanner, VEX, lien, VSA, chaîne TSA) et injectées dans la porte, les ConfigMaps et la VerificationPolicy. La clé des tâches n'est pas commitée ; la clé OpenPGP ne l'est pas non plus (empreinte seule).
- **Aucun dépôt TUF ni aucune racine TUF dans le PoC.** Mesuré : cosign, en vérification par clé, ne contacte pas le TUF public de Sigstore ([10](../../poc/bricks/10-independent-replay/README.md), R5).
- Cible du doc 02 (racine TUF hors ligne, seuils) : **non mesurée**.

### Cérémonie

- **Aucune.** Les clés sont créées par des scripts, sur accord nommé du propriétaire pour `lien` et `vex`.
- **Réserve d'audit** : l'audit d'OpenBao part aussi vers la sortie standard, collectée (D15 (a) de la [19b](../../poc/bricks/19b-journalisation/README.md)). Pourtant, pour `lien`, aucune ligne de Loki ne cite `transit/keys/lien` ni `lien-signature` le 26/11 et le 01/12 ([cadrage](../../poc/bricks/08-trust-plane/resultats/rejeu-go-amont-09-cadrage.md), G2). Cause non établie ; non relevé pour les autres clés. L'exigence « tout consultable dans Grafana » n'est donc pas démontrée pour la création des clés.
- Cible du doc 02 (racine hors ligne, cérémonie documentée) : **non mesurée**.

### PKI TLS

- PoC : CA de l'hôte, clé hors du cluster, contraintes de nom, alerte A6.
- cert-manager : reporté par le propriétaire le 02/11/2026 (index des ADR), puis **lié à l'exposition de services** (« on en aura besoin pour exposer des services ensuite », 05/11/2026, [08d](../../poc/bricks/08d-cert-manager/README.md)) ; aucun moteur PKI dans OpenBao. Services exposés, Gateway et émetteur restent à trancher à ce jalon.

### Écarts avec le doc 02, §6

- Clés `scanner`, `vex` et `lien`, CA par nœud de la 19b : absentes du tableau du doc 02.
- VSA : en fichier dans la VM du domaine de replay, pas dans un KMS.
- OpenPGP : en fichier sur l'hôte, pas dans un HSM (écart de production écrit plus bas).
- Racine TSA et racine TUF : la racine TSA est en ligne sur l'hôte, la racine TUF n'existe pas.
- Rotation périodique : non exercée.

## Sections reprises de la brique 09 et additifs

Source : [`A-REPORTER.md` de la brique 09](../../poc/bricks/09-openpgp-signing/A-REPORTER.md), §4 bis et §4 ter, repris mot pour mot ; seule la mention « proposée, à confirmer » de la phrase de passe est remplacée par la décision du propriétaire (note du 19/11/2026 à 17:18:33 UTC).

### Clé OpenPGP des rpm, des deb et des dépôts : écart du PoC et recherche pour la production

Décision du propriétaire du 19/11/2026 (brique 09, D2) :

Pour le PoC, la clé OpenPGP des rpm, des deb et des dépôts est un fichier de clé (0600)
sur l'hôte d'administration, hors du cluster, comme la clé des tâches de J6. Le cluster
ne voit jamais la clé privée. OpenBao sert seulement à l'attestation de lien (clé Transit
« lien », D3), parce que Transit ne fait pas d'OpenPGP.

Ce choix ne vaut que pour le PoC. Il n'est pas acceptable en production :
- la clé est copiable : root sur l'hôte ou une sauvegarde suffit pour la récupérer ;
- l'hôte d'administration porte déjà d'autres secrets (clé des tâches, accès au cluster) ;
- aucun journal de signature ne vit à l'abri du signataire, et il n'y a ni quorum
  ni limite d'usage ;
- c'est un écart avec le doc 02, qui place le service de signature dans la zone Confiance.

Pour la production, une vraie solution reste à trouver. Elle doit garder la clé dans un
matériel dont elle ne sort pas, et passer par un service de signature isolé et journalisé.
Aucune voie actuelle n'est à la fois maintenue et compatible avec notre chaîne :
- un jeton matériel OpenPGP (YubiKey, Nitrokey) sur un hôte dédié marche avec gpg et
  rpmsign, mais il n'a pas été mesuré ;
- un HSM réseau en PKCS#11 n'a aucun pont maintenu vers gpg ;
- les services tout faits (sigul, debusine) sont écartés aujourd'hui.

Cet écart et cette recherche sont à reprendre avant toute mise en production.

Mesures d'appui (brique 09, relevé du 19/11/2026) : gnupg-pkcs11-scd 0.11.0 du 27/10/2024,
« Risqué » à la lettre ; moteurs signd_pkcs11 et signd_tpm d'obs-sign présents sur master
seulement, absents du tag 2.8.5 ; sigul sans tag après v1.4 (au plus tard le 22/04/2025) ;
debusine : clés OpenPGP sur HSM non faites (ticket 1099 ouvert) ; jeton matériel non mesuré.

### Racines de signature et phrase de passe (O2 de la brique 09)

Racines de signature (décision du propriétaire du 19/11/2026, « racines (a) », pour le PoC) :
l'outillage OpenPGP (gpg, rpm-sign, createrepo_c, apt-ftparchive, sqv) tourne sur l'hôte
d'administration, dans deux racines neuves construites depuis les dépôts signés figés
(vault/rocky/9.8 ; instantané Debian 20261105T000000Z), chaque image d'amorce ne servant
qu'une fois. Cible de production : racines produites par la plateforme, sans réseau, avec
leur provenance (même voie que la décision « C » de la brique 05, M1b).

Phrase de passe de la clé du PoC (décision du propriétaire du 19/11/2026, « Sans phrase de passe ») :
aucune. Compromis : une sauvegarde de l'hôte emporte une clé utilisable ; une phrase gardée
hors de l'hôte couvrirait ce cas, mais chaque signature la demanderait, et root sur l'hôte
pendant une signature la lirait quand même.

**Additif (brique 07d, note de 2026-11-26T23:13:45Z).** Le rejeu de zéro du 23/11 n'a pas rejoué la 09 : la clé Transit `lien` et `signes/**`
avaient disparu (absence mesurée, cause déduite). La 07d a recréé `lien` (ecdsa-p256, non exportable, SPKI `b253b5ca…`), une
politique `lien-signature` et un secret borné de 72 h, sur accords nommés ; la clé OpenPGP du PoC (fichier sur l'hôte, D2 a) a signé
le dépôt apt du deb neuf. La création de la clé et de l'accès ne laisse aucune trace dans Loki (audit d'OpenBao non collecté). La
clé de Chains a changé au rejeu (`b446c5ff`, commit `ec784132`) : tout témoin d'empreinte antérieur au rejeu est périmé.

**Additif (rejeu de zéro « go-amont », note de 2026-12-01T21:15:37Z).** La 09 est maintenant intégrée au rejeu : 8 étapes du script frère
`07d-deb-go126/rejeu-bloc.sh`, sous la garde `REJOUER_09=1` de `rejeu.sh`, chaque acte sur accord nommé. Rejouée sous le TAG
`go-amont-3` (« Lance la 09 », 2026-12-01T21:10:54Z), elle a créé une nouvelle clé Transit `lien` (ecdsa-p256, non exportable,
SPKI `813fa149…`), la politique `lien-signature` et un secret de 72 h. La clé OpenPGP du PoC a signé le dépôt apt du deb
`17cc214b`. La clé `lien` a attesté `signes/sample-app-deb@17cc214b` et `signes/depot-apt@23eca7d8`. La clé publique
`b253b5ca…` (07d, 26/11) ne correspond plus à aucune clé d'OpenBao. Comme le 26/11, ni la création de la clé ni l'accès ne
laissent de trace dans Loki (relevé auditeur : aucune ligne pour `transit/keys/lien` ni `lien-signature`). Détail :
`poc/bricks/08-trust-plane/resultats/rejeu-go-amont-09-cadrage.md`.

**Additif (rejeu de zéro « go-amont », clés de la plateforme, note de 2026-12-01T21:29:21Z).** Le rejeu du 01/12 a recréé OpenBao : les clés de
Chains, du scanner, des VEX et de la TSA sont neuves, commitées en `752d2902` sur accord nommé (« Commite-les »). Empreintes sha256
des fichiers : Chains `815d0fbe…`, scanner `1315a256…`, VEX `89a2e030…`, chaîne TSA `0d27011c…`. Les empreintes `b446c5ff` (Chains,
`ec784132`) et les témoins antérieurs au 01/12 sont périmés. La clé VSA (hôte) est inchangée (`b3e9f64b…`).

**Additif (brique 17, voie 1, accepté le 04/12/2026, note de 2026-12-04T12:48:55Z).** Accepté par le propriétaire, verbatim « Accepter l'additif », réponse reçue à 2026-12-04T12:48:20Z, sur la question « accepte-t-on l'additif à l'ADR 0003 tel qu'il est rédigé dans le README de la 17 ». Sort de la clé, même réponse groupée : « Supprimée (Recommandé) ». Texte rédigé et relu dans le [README de la 17](../../poc/bricks/17-hermeticity-trace/README.md), section « Additif à l'ADR 0003 ». Une sixième clé Transit, `trace`, sert à signer le prédicat `runtime-trace` v0.2 de l'essai de la brique 17. La phrase « cinq clés Transit » et le tableau plus haut ne sont pas réécrits.
- **Clé** : `transit/keys/trace` dans l'OpenBao en service (pod `openbao-0`, `sc-confiance`), ecdsa-p256, non exportable, sans sauvegarde en clair, suppression non autorisée à la création, version 1. Elle est créée par un script de la 17, variante d'[`openbao-lien-go.sh`](../../poc/bricks/07d-deb-go126/openbao-lien-go.sh) : relevé, refus si la clé existe, relecture, clé publique exportée et commitée dans `poc/bricks/17-hermeticity-trace/resultats/trace-cle-publique.pem`, contrôle que les autres clés Transit n'ont pas changé.
- **Accès** : aucun rôle. Une politique `trace-signature`, calque de [`lien-signature`](../../poc/bricks/09-openpgp-signing/politique/lien-signature.hcl) : lecture de `transit/keys/trace`, signature par `transit/sign/trace`, révocation de soi. Ni les autres clés, ni export, ni sauvegarde, ni configuration de la clé, ni renouvellement, ni `kv/`. Un secret de service orphelin, cette politique seule, sans la politique `default`, non renouvelable, de 72 h comme `lien`, écrit par le script dans `~/.cache/supply-chain-poc/17/secrets` (0700), que la session ne lit ni ne liste jamais.
- **La politique borne la clé, pas le contenu signé.** « Ne signer que des traces » est une règle d'usage, que rien ne mesure.
- **Signataire** : l'hôte d'administration, hors du pod, à la main (J11), par `cosign attest-blob --key hashivault://trace` à travers une redirection de port. Aucun signataire en service.
- **Ce que la clé atteste** : un prédicat produit par le convertisseur de la 17 à partir des événements de Tetragon dans l'invité Kata d'un pod d'essai. Ce n'est pas la trace d'un build. Aucun consommateur : aucune règle de la porte ne lit `runtime-trace`.
- **Rejeu** : la clé n'entre pas dans `rejeu.sh`. L'enveloppe archivée reste vérifiable par la clé publique commitée.
- **Secret après J11** : révoqué par lui-même (`auth/token/revoke-self`) une fois l'enveloppe vérifiée, sinon expiré au bout de 72 h.
- **Sort de la clé : supprimée après J11.** Seulement après l'enveloppe vérifiée et commitée : `deletion_allowed=true` puis suppression, par le jeton root ; prédictions écrites avant la question de J11 ; arrêt sans réessai au moindre écart ; les cinq autres clés relues après. Si la suppression échoue, la clé reste, dans un état connu. Aucune suppression de clé Transit n'a encore été mesurée.
- **Audit** : J10 et J11 comptent les lignes qui citent `transit/keys/trace`, `transit/sign/trace` et `trace-signature`, dans le fichier d'audit du pod et dans Loki, par Grafana, avec un témoin positif. Ce sont des comptes, jamais les corps. Si le compte de Loki est nul, la réserve de « Cérémonie » s'étend à `trace`.
- **Écart avec le doc 02, §6** : clé absente du tableau, comme `scanner`, `vex` et `lien`.
- **Mesure de J10** (04/12/2026, 12:51:00Z à 12:51:47Z, note de 2026-12-04T12:52:28Z) : clé créée (SPKI `5dc687f8…`, [clé publique](../../poc/bricks/17-hermeticity-trace/resultats/trace-cle-publique.pem)), politique et secret de 72 h posés, 2 essais acceptés et 12 refusés, autres clés inchangées ([prédictions et résultats](../../poc/bricks/17-hermeticity-trace/resultats/j10-predictions.md)). Audit : le fichier d'audit du pod cite la clé et la politique, et Loki porte les mêmes comptes sous le sélecteur du pod (`{espace="openbao", pod="openbao-0"}`) ; le sélecteur `{job=~".+"}` ne voit aucune ligne du pod (complément, [journal](../../poc/bricks/17-hermeticity-trace/resultats/j10-audit-2.log)). L'audit de `trace` est donc consultable dans Grafana. *Corrigé à 2026-12-04T12:55:24Z* : la première version de cette ligne concluait à tort à une absence dans Loki. La réserve de « Cérémonie » pour `lien` vient de la même requête `{job=~".+"}` : lu, non mesuré, elle pourrait en être un effet ; la section n'est pas réécrite sans décision.
- **Mesure de J11** (04/12/2026, 14:04:03Z à 14:05:11Z, accord « Lance J11 (Recommandé) », 2026-12-04T14:00:04Z) : prédicat signé par `hashivault://trace` et vérifié hors réseau par la clé publique commitée ([enveloppe](../../poc/bricks/17-hermeticity-trace/resultats/j11-trace.bundle.json), commitée avant la suite) ; secret révoqué par lui-même, puis fichiers effacés ; **clé `trace` supprimée** par root (`deletion_allowed=true` puis suppression, au premier essai), cinq clés Transit inchangées ; la politique `trace-signature` reste, sans clé ni secret ; l'enveloppe se vérifie encore après la suppression. Audit : Loki, sous le sélecteur du pod, porte les écarts exacts du fichier d'audit (16, 2, 8). Première révocation de soi d'un secret orphelin posé par root (la 07a la mesurait déjà pour ses rôles) et première suppression de clé Transit dans l'OpenBao en service ([prédictions et résultats](../../poc/bricks/17-hermeticity-trace/resultats/j11-predictions.md)).
