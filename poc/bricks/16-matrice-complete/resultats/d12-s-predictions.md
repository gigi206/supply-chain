# Brique 16, Debian 12 : S (signature OpenPGP, scan, Grafana), prédictions écrites à sec

Écrit le 08/12/2026 sur le « continue » du propriétaire (2026-12-08T12:43:03Z, journal de la session), qui ne vaut que la préparation à sec. **Lecture locale seulement** : dépôt, résultats archivés, cache de l'hôte (`test -f` et `test -x` pour la clé et les racines). Aucune commande `kubectl`, aucun ssh, aucune lecture de Zot, d'OpenBao ni de Grafana. Approche relue par le conseiller avant l'écriture.

Objet de S, d'après le [dessin](d12-dessin.md) (jalon S) : signature OpenPGP du deb bookworm par la 09, cible du scan de la 07a, relevé dans Grafana. La VSA n'en fait pas partie : le rejeu indépendant (10) ne connaît que trixie, et c'est une décision à part.

## Faits lus

| Fait | Lu dans |
|---|---|
| Deb : `sample-app_1.0.0-4~deb12u1_amd64.deb`, sha256 `a572a077…`, 2 049 112 octets ; couche `c2c56c6a…` (2 058 240 octets) ; manifeste `ca044da7…` sous `builds/sample-app-deb12` | [`d12-d2-build.log`](d12-d2-build.log), lignes 65, 72 et 117 |
| Source du deb : `sha1:6391fd43…`, celle du deb trixie | `d12-d2-build.log`, ligne 140 |
| Clé OpenPGP du PoC : créée le 2026-11-19, expire le 2027-11-19 | `09-openpgp-signing/resultats/o2-cle.log` |
| Secret d'accès à la clé Transit « lien » créé par le rejeu : **expiré** le 2026-12-04T21:11:46Z (durée maximale 72 h) | `07d-deb-go126/resultats/rejeu-bloc-go-amont-3/openbao-lien-go-acces_lien.log` |
| Clé « lien » en service depuis le rejeu du 01/12 : SPKI sha256 `813fa149…` | `rejeu-bloc-go-amont-3/openbao-lien-go-cle_lien.log` |
| Droits de Zot : `signes/**` (`poc-lien` : lecture, création) et `builds/scan/**` (`poc-scan` : lecture, création), par motifs ; aucun droit de suppression | `08-trust-plane/stockage/zot.json` (fichier suivi ; **état en service non relu**) |
| Le scanner lit les VEX sous `builds/vex/<nom>`, dérivé du dépôt de l'image ; sans VEX lisible, il scanne sans `--vex` (plus strict). Le dépôt du scan, lui, est **fixé au rendu** du gabarit (`@DEPOT@`), et le nom du sujet de l'attestation signée aussi (`@NOM_IMAGE@`, passé à `cosign attest-blob`) : ce nom est donc définitif | `07a-sbom-grype/politique/scanner.sh`, lignes 12 à 16, 98 et 193 ; `politique/scan-job.yaml`, lignes 78 et 93 ; `06-deb-sbuild/s6a.sh`, lignes 276 à 281 |
| La porte lit le scan de `ca044da7` sous `builds/scan/sample-app-deb12` (code `scan.scan_present` au Job 4 de Q) | [`d12-q-predictions.md`](d12-q-predictions.md), résultats de la pose |
| Commit source du gabarit de scan (`COMMIT` de `plateforme.sh`) : `6391fd43…`, celui du deb bookworm | `07a-sbom-grype/plateforme.sh`, ligne 95 |
| Porte, contrôle du scan : scan de 7 jours au plus, base de 3 jours au plus avant le scan, KEV sans VEX refusée | `07a-sbom-grype/politique/porte/policy-scan.yaml` |
| Tous les scans archivés du deb trixie `17cc214b`, relus par `sort` et `uniq -c` (du 30/11 au 01/12) : 5 vulnérabilités et 0 KEV à chaque passage ; les 5 sont écartées par un VEX dans les passages qui suivent sa pose (dernier daté : 2026-12-01T20:15:40Z) | `07d-deb-go126/resultats/` : `scan-go-4-cible.log`, `vex-go-4-apres-scan(-2).log`, `rejeu-bloc-go-amont-3` et `-4/scan_periodique.log` |
| Deb bookworm dans la couche : un seul fichier, nommé `sample-app_1.0.0-4~deb12u1_amd64.deb`, sans `./` | [`d12-d-banc.log`](d12-d-banc.log), D-15 |
| Exigence B8 : « Signés en OpenPGP avec attestation de lien » | `docs/01-exigences.md`, ligne 17 (citée au README de la 16) |
| Provenance de Chains de `ca044da7` : 2 enveloppes (`.att`), contre 8 pour `17cc214b` | `d12-d2-build.log`, D2-28 |
| CronJob du deb trixie : `scan-sample-app-deb`, 11:15 UTC ; celui de l'image : 09:30 UTC ; `hors_fenetre` refuse 09:00 à 12:59 UTC | `s6a.sh`, lignes 236, 237 et 267 à 274 |
| Limites du conteneur `revocation` : une seule ligne, celle de `scan-sample-app` | `08c-durcissement/politiques/limites.tsv`, ligne 16 |
| Publication sous `signes/**` refusée par le script de 23:30 à 08:00 UTC (mesure de M1b) | `07d-deb-go126/signes-go-4.sh`, en-tête |
| Présents sur l'hôte : racine Debian de la 09, graine `sbuild-debian13` (`627a3614`), fichier de la clé du PoC ; 50 079 Mo libres sous `~/.cache` | `test -f`, `test -x`, `df` (le 08/12, heure non relevée) |

**Lu, non mesuré** : le binaire du deb bookworm est celui du deb trixie (banc de D). Le scan bookworm devrait donc rendre les mêmes vulnérabilités Go. Mais la base de Grype change chaque jour, et les métadonnées du paquet diffèrent : c'est une prédiction, pas une mesure.

## Rangement proposé (précédent B2 : nouveaux dépôts)

| Objet | Dépôt proposé | Écriture |
|---|---|---|
| deb signé (copie du manifeste non signé) | `signes/sample-app-deb12` | `poc-lien`, définitive |
| dépôt apt signé (suite `poc`) | `signes/depot-apt-deb12` | `poc-lien`, définitive |
| attestations de lien (deux) | referrers des deux objets ci-dessus | clé Transit « lien » |
| scan | `builds/scan/sample-app-deb12` (fixé au rendu, `@DEPOT@` ; c'est là que la porte le lit) | `poc-scan`, définitive |
| nom du sujet du scan signé | `sample-app-deb12` (`@NOM_IMAGE@`) | dans l'attestation, définitive |
| VEX | `builds/vex/sample-app-deb12` : absent, rien d'écrit | — |

Tout ce qui est écrit sous `signes/**` et `builds/scan/**` reste jusqu'au prochain rejeu de zéro. Les noms se confirment donc dans la question, avant tout script.

## Jalons proposés (aucun écrit, aucun lancé)

### S1 : signature OpenPGP sur l'hôte

Variante d'`openpgp-go-4.sh` tirée comme `variante_openpgp` de `rejeu-bloc.sh` (vérification dans la couche racine de la graine), par remplacements comptés, hors git, sous `~/.cache/supply-chain-poc/16/s/`. Constantes lues dans `d12-d2-build.log`, jamais recopiées ; adresse du registre lue dans `commun.sh`.

- `prealables` : deb tiré de Zot **en anonyme**, par digest (`ca044da7`). C'est une lecture réseau du vrai Zot : accord nommé.
- `repetition` : chaîne complète avec une clé **jetable**, à sec. Tout est effacé après archivage.
- `signer` : chaîne complète avec la clé du PoC. Accord nommé (signature).

Rien n'est écrit dans Zot ni dans le cluster.

### S2 : publication et attestations de lien (O5 de la 09)

Variantes de `signes-go-4.sh` et `lien-go-4.py`, tirées comme `variante_signes` et `variante_lien_py` : dépôts de la table ci-dessus, origine `builds/sample-app-deb12`, valeurs attendues relues dans `d12-d2-build.log` et dans le journal de `signer` de S1, clé de Chains de l'arbre de travail, SPKI de la clé « lien » relue dans le journal du rejeu.

- **banc** (`BANC=`, qui simule Zot et OpenBao), sans réseau. Il lit le dépôt signé produit par `signer` de S1 : il ne peut donc passer qu'**après** S1, et avant toute écriture dans Zot ;
- `acces_lien` : **nouveau secret** d'accès à la clé « lien », par OpenBao (accord nommé), rangé sous `~/.cache/supply-chain-poc/16/secrets-s/`, que la session ne lira jamais (`test -s` seulement). L'étape passe par le **jeton root** d'OpenBao (`kubectl exec` dans `openbao-0`). Elle **signe une entrée d'essai** avec la clé « lien » (troisième signature « lien », avec les deux attestations), et **tente** de signer avec les clés `chains`, `tsa` et `scanner` (refus attendus). La politique `lien-signature`, posée par le rejeu du 01/12, est relue et comparée au fichier, jamais réécrite : si elle diffère, aucun secret n'est créé ;
- `construire` (hôte, sans réseau), `publier` (`poc-lien`, définitif), `attester` (`cosign attest --key hashivault://lien`, par une redirection de port fermée après), `verifier` (anonyme).

### S3 : scan

**Un CronJob neuf, et non le reciblage du CronJob en service** : `scan-go-4.sh` fait un `replace` du CronJob unique. Recibler `scan-sample-app-deb` laisserait `17cc214b` sans scan frais, donc refusé par `scan.scan_recent` au bout de 7 jours.

- `sec` (lecture, `--dry-run=server`) : rendu de `scan-job.yaml` comme `cronjob_deb` de `s6a.sh`, `NATURE=deb`, nom `scan-sample-app-deb12`, horaire proposé `15 13 * * *` (après la fenêtre du deb trixie, qui finit au plus tard à 12:45), limites de `limites.tsv`. Le gabarit est comparé à celui de `scan-sample-app-deb` en service, hors image, nom, dépôt et horaire. `scanner.sh` de la ConfigMap `scan-config` est comparé à l'arbre, **sans la réappliquer** (`etape_periodique` de `s6a.sh` la réapplique ; la variante ne le fera pas).
- `cible` (accord nommé) : CronJob créé, un Job lancé depuis lui, referrer publié sous `builds/scan/sample-app-deb12`, bundle vérifié sur l'hôte avec la clé publique du scanner. Témoin : spec du CronJob `scan-sample-app-deb` identique avant et après.

`fraicheur-scan` (sur `sc-stockage`) : voir la question 3.

### S4 : porte, puis Grafana

- Un Job de la porte sur `ca044da7` (fonction `juger` de `politique.sh`, accord nommé ; son `kubectl delete job --ignore-not-found` sera dans la boîte).
- Relevé dans Grafana, par l'auditeur : journaux du Job de scan (espace `scan`) et du Job de la porte, signatures dans l'audit d'OpenBao (scanner, « lien »), écritures dans l'audit de Zot (`signes/*-deb12`, `builds/scan/sample-app-deb12`). Relevé au moins 5 min après la dernière action (délai d'ingestion mesuré à Q : plus de 4 min 24 s).

## Prédictions

| N° | Prédiction |
|---|---|
| S-1 | Le deb tiré de Zot par `ca044da7` est le seul fichier de la couche `c2c56c6a` ; son sha256 est `a572a077…`. Un `ar t` sur l'hôte, dès les préalables de S1, rend `debian-binary`, `control.tar.xz` et `data.tar.xz` (compression par défaut de `dpkg-deb` : lu, non mesuré). Le scanner n'ouvre que xz ou gzip : ce contrôle passe avant S3 |
| S-2 | La répétition à clé jetable passe les neuf cas d'`openpgp-go-4.sh`, comme pour trixie (`openpgp-go-4-signer.log` de la 07d) : deux dépôts admis (avec et sans `InRelease`), sept témoins refusés (six à la mise à jour, `deb-modifie` au téléchargement), dans la racine Debian et dans la graine |
| S-3 | `signer` produit `InRelease`, `Release` et `Release.gpg` ; le deb du dépôt signé garde son sha256 ; aucun en-tête de clé privée dans le dossier produit |
| S-4 | Le banc de S2 passe sans écart, Zot et OpenBao simulés |
| S-4b | La provenance de Chains de `ca044da7`, revérifiée par S2 avec la clé de l'arbre, compte **2** enveloppes |
| S-5 | La politique `lien-signature` en service est égale au fichier ; le nouveau secret « lien » se crée, avec les mêmes contrôles que le rejeu (politiques, type, non renouvelable, 72 h au plus) ; parmi les onze essais, deux acceptés (lecture de la clé, signature d'essai), neuf refusés |
| S-6 | `signes/sample-app-deb12` et `signes/depot-apt-deb12` sont neufs avant la publication, et portent chacun **une** attestation de lien après |
| S-7 | `verifier` admet les deux attestations avec la clé publique « lien » (SPKI `813fa149…`) et refuse le témoin à clé jetable |
| S-8 | Le gabarit du Job de `scan-sample-app-deb12` est égal à celui de `scan-sample-app-deb`, hors image, nom, dépôt et horaire ; `scanner.sh` en service est égal à l'arbre |
| S-9 | Le Job de scan réussit ; un referrer de plus sous `builds/scan/sample-app-deb12` (0 → 1), signé par la clé du scanner, sujet `ca044da7` |
| S-10 | (relevé, non bloquant) Le scan bookworm rend **0 KEV** ; ses vulnérabilités ne sont pas écartées, faute de VEX (0 énoncé). Prédiction tirée du binaire égal (5 vulnérabilités pour trixie), non mesurée |
| S-11 | La spec du CronJob `scan-sample-app-deb` est identique avant et après |
| S-12 | Le Job de la porte sur `ca044da7` reste **en échec**, par la seule VSA (absente) : scan admis |
| S-13 | Dans Grafana, chaque compte borné à la fenêtre de l'étape qui l'a produit (± 60 s) : journaux du Job de scan ; signature du scanner (fenêtre de `scan_cible`, hors des passages planifiés) ; signature d'essai « lien » (`lien_acces`) et signatures « lien » (`signes_attester`) dans l'audit d'OpenBao ; écritures de `poc-lien` et de `poc-scan` dans l'audit de Zot ; Job de la porte par le sélecteur de Q (`{job=~".+"} \|= "porte-16-s-bookworm-"`) |

## Branches d'échec écrites d'avance

- **S-10 faux** (une KEV) : le Job de la porte sort en `scan.kev_without_vex`. S ne fait alors pas de VEX : un VEX signé (`poc-vex`, 07b) serait un jalon à part, avec son accord.
- **Base de Grype de plus de 3 jours** au moment du scan : `scan.base_recente`. On le lit au Job, sans corriger dans S.
- **Écart en S3 `sec`** : rien n'est écrit, retour au dessin.
- **Membres du deb autres que xz ou gzip** (S-1) : S3 ne se lance pas ; retour au dessin.
- **Échec de `scan_cible` après la création du CronJob** : le CronJob reste et repart chaque jour à 13:15 UTC. Il est gardé tel quel, et la suite se décide avec le propriétaire (garder, suspendre ou retirer).
- **Politique `lien-signature` différente du fichier** : aucun secret créé, retour au dessin.
- **Échec de `publier` ou `attester`** après une écriture : rien n'est effacé (pas de droit de suppression). On consigne l'état et on ne rejoue pas sans accord.

## Limites écrites d'avance

- La vérification du dépôt apt signé se fait avec l'apt de la racine Debian de la 09 et celui de la graine trixie (3.0.3, d'après le dessin), **pas avec l'apt 2.6.2 de bookworm**.
- Sans `fraicheur-scan` (question 3), le scan bookworm n'a ni série de fraîcheur dans Prometheus ni alerte : seul le refus de la porte le signale, au bout de 7 jours sans scan.
- Un `kubectl apply` de CronJob ne laisse aucune trace dans Loki (pas d'audit de l'API) ; le Job, lui, y écrit.
- Le produit reste hors des KPI de la 20 (précédent B2).
- Aucun VEX pour le deb bookworm : ses vulnérabilités restent « affectées » dans le scan, alors que celles du deb trixie sont écartées. La porte ne s'y arrête pas (aucune KEV prédite).
- **Réserve « scan planifié », écrite d'avance** (précédent des 07c et 07d) : S3 mesure un Job lancé à la main, pas le premier passage planifié. Si le CronJob est créé avant 13:15 UTC, il part le jour même, et un Job manuel encore actif peut le faire sauter (`concurrencyPolicy: Forbid`) : l'ordre sera fixé dans la boîte de l'envoi 2. Le relevé du premier passage planifié serait un jalon à part.
- `hors_fenetre` des scripts existants ne connaît pas la nouvelle fenêtre (13:15 à 14:45 UTC).
- La porte restera en échec sur `ca044da7` tant qu'il n'y a pas de VSA.
- Un rejeu de zéro effacerait tout cela, et ne le referait pas : le rejeu ne connaît que trixie.

## Questions (envoi 1, préparation seulement)

1. **Signature** : chaîne complète (S1 et S2 : OpenPGP sur l'hôte, puis `signes/sample-app-deb12`, `signes/depot-apt-deb12` et deux attestations de lien), ou OpenPGP seul sur l'hôte (S1 : ni Zot, ni OpenBao). Prix de la chaîne complète : deux écritures définitives sous `signes/**`, un secret OpenBao de 72 h au plus, deux signatures par la clé « lien » en plus de la signature OpenPGP. Recommandation : chaîne complète, car l'exigence B8 demande « attestation de lien » (`docs/01`, ligne 17), comme pour trixie.
2. **Scan** : CronJob neuf `scan-sample-app-deb12` à 13:15 UTC, ou un Job unique sans CronJob (scan valable 7 jours, puis refus de la porte). Prix du CronJob : un scan, une signature du scanner et un referrer définitif par jour sous `builds/scan/sample-app-deb12`. Recommandation : CronJob neuf.
3. **`fraicheur-scan`** sur `sc-stockage` : ne pas y toucher (limite écrite ci-dessus), ou ajouter le dépôt au fichier complémentaire `SCANS` (ssh, sudo, changement de configuration de la VM). Recommandation : ne pas y toucher, comme en B2.

Les réponses ne valent que la préparation : scripts écrits, commités, relus, et bancs. Le lancement fera l'objet d'un envoi 2, avec la liste complète des commandes, des hôtes et des effets laissés.

**Retouche après la relecture du script** : l'envoi 2 se fait en deux temps, pour que le banc soit connu avant toute écriture définitive.

- **2a** : lecture anonyme de Zot (`openpgp_prealables`), répétition à clé jetable, signature OpenPGP sur l'hôte, banc de S2. Rien n'est écrit dans Zot, OpenBao ni le cluster.
- **2b** : `lien_acces` (OpenBao), `signes_*` (Zot), `scan_sec` et `scan_cible` (cluster et Zot), `porte`, `grafana`.

Fenêtres : `scan_cible` est refusé de 09:00 à 14:59 UTC (passages planifiés de l'image, du deb trixie et de S) ; `publier` et `attester` le sont de 23:30 à 08:00 UTC ; le secret « lien » dure 72 h au plus.

## Réponses de l'envoi 1 (question 2026-12-08T12:52:35Z, réponses 13:01:51Z, journal de la session)

1. Signature : « Chaîne complète (Reco.) » : S1 et S2, dépôts `signes/sample-app-deb12` et `signes/depot-apt-deb12`.
2. Scan : « CronJob neuf (Reco.) » : `scan-sample-app-deb12`, 13:15 UTC, dépôt `builds/scan/sample-app-deb12`, sujet `sample-app-deb12`.
3. `fraicheur-scan` : « Ne pas toucher (Reco.) » : la limite écrite plus haut tient.

Ces réponses valent la préparation à sec : scripts écrits, commités, relus, et bancs sans réseau. Rien n'est lancé contre Zot, OpenBao, le cluster ni les VM.

## Préparation faite (envoi 1)

- Script [`d12-s.sh`](../d12-s.sh) écrit après les réponses (`2c5ce01e`), relu par le conseiller, retouché (`87a8642b`, retouches non relues).
- Étape `variantes` jouée le 2026-12-08 de 13:14:17Z à 13:14:17Z, sans réseau ni cluster ([journal](d12-s-variantes.log)) : valeurs relues sans écart ; six variantes tirées par remplacements comptés (`openpgp-interne-4.sh` 2 lignes < et >, `openpgp-go-4.sh` 28, `lien-go-4.py` 15, `signes-go-4.sh` 30, `signes-go-4-banc.sh` 20, `openbao-lien-go.sh` 25), syntaxe tenue. Elles restent sous `~/.cache/supply-chain-poc/16/s/variantes`.
- Constat de la lecture : la variante du script interne d'OpenPGP était nécessaire (il porte le nom du deb, ligne 14).

## Envoi 2a, fait le 08/12/2026 (« Lancer 2a (Reco.) », question 13:15:09Z, réponse 13:16:43Z, journal de la session)

| Étape | Journal | Début et fin (UTC) | Résultat |
|---|---|---|---|
| `openpgp_prealables` | [`d12-s-openpgp_prealables.log`](d12-s-openpgp_prealables.log) | 13:16:53Z, 13:16:53Z | **S-1 tenu** : manifeste relu au digest `ca044da7`, couche `c2c56c6a` = le deb seul, deb tiré égal à `a572a077` (2 049 112 octets) ; `ar t` : `debian-binary control.tar.xz data.tar.xz` |
| `openpgp_repetition` | [`d12-s-openpgp_repetition.log`](d12-s-openpgp_repetition.log) | 13:16:57Z, 13:17:02Z | **S-2 tenu** : clé jetable ; dans la racine Debian et dans la couche racine de la graine, deux dépôts admis et sept témoins refusés (V1 à V8) ; deb téléchargé égal à `a572a077` dans les quatre cas ; clé jetable effacée par le piège, trois dossiers effacés dans l'espace de noms |
| `openpgp_signer` | [`d12-s-openpgp_signer.log`](d12-s-openpgp_signer.log) | 13:17:15Z, 13:17:17Z | **S-3 tenu** : dépôt signé par la clé du PoC (`C0658591BCF03A86`, celle de trixie), `InRelease` `09dd9e76…`, `Release` `0292387a…` ; lien Release → Packages → deb tenu ; deb du dépôt inchangé ; aucun en-tête de clé privée |
| `signes_banc` | [`d12-s-signes_banc.log`](d12-s-signes_banc.log) | 13:17:27Z, 13:17:31Z | **S-4 tenu** : 24 OK, 0 KO (Zot, OpenBao et kubectl simulés) |

Journaux des variantes sous [`d12-s/`](d12-s/), avec la copie de la clé publique « lien » du rejeu. Rien n'a été écrit dans Zot, OpenBao, le cluster ni les VM ; seule lecture réseau : le deb, tiré en anonyme. Les seules adresses des journaux sont `127.0.0.1` (redirection simulée du banc).

Restent sur l'hôte : `~/.cache/supply-chain-poc/16/s/openpgp/signer` (dépôt signé, lu par 2b) et `16/s/openpgp-entree` (deb tiré). Effacés après archivage, annoncés : `16/s/openpgp/signer-vierge`, `16/s/openpgp/signer-racine-apt` et `16/s/signes-banc`.

## Boîte de l'envoi 2b (relevé des commandes, écrit avant la question)

Ordre : `scan_sec` (sans fenêtre, en tête pour laisser le temps de corriger), `lien_acces`, `signes_construire`, `signes_publier`, `signes_attester`, `signes_verifier`, puis **attente jusqu'à 15:00 UTC** (fenêtre de `scan_cible`), `scan_cible`, `porte`, et `grafana` au moins 5 min après `porte`. Les signes et le scan sont indépendants : un échec dans `signes_*` arrête les signes, pas le scan. `porte` ne suit qu'un `scan_cible` réussi. S-10 est un **relevé** : une KEV n'arrête pas `scan_cible`, elle se lit au Job de la porte.

| Étape | Commandes et effets |
|---|---|
| `lien_acces` | `kubectl exec -i -n openbao openbao-0` avec le **jeton root** (lu sur l'entrée standard par le script) : `bao status`, liste et lecture des clés Transit, `bao policy list`, `bao policy read lien-signature`, **`bao token create`** (secret `lien-signature`, orphelin, 72 h, non renouvelable, nom `brique16-lien`), deux `bao token lookup -accessor`. Puis `kubectl exec` avec le nouveau secret : onze essais, dont **une signature d'essai** `transit/sign/lien` et des tentatives refusées (`chains`, `tsa`, `scanner`, export, `kv/horodatage/zot`, secret enfant). `openssl dgst -verify` sur l'hôte. Restent : le secret sous `16/secrets-s` (0600, jamais lu par la session), le dossier `16/s/openbao-essai` (effacé après archivage) |
| `signes_construire` | hôte, sans réseau : layout OCI du dépôt apt signé, construit deux fois (déterminisme) |
| `signes_publier` | `oras cp` anonyme du deb non signé (`builds/sample-app-deb12@ca044da7`) ; `oras manifest fetch` et `oras repo tags` anonymes ; **`oras cp` par `poc-lien`** vers `signes/sample-app-deb12@ca044da7` et `signes/depot-apt-deb12@<layout>` : écritures **définitives** ; refusé de 23:30 à 08:00 UTC |
| `signes_attester` | lectures anonymes (manifestes, referrers par `curl`) ; `cosign verify-attestation` anonyme de la provenance de Chains de `ca044da7` ; **`kubectl port-forward -n openbao pod/openbao-0`** (127.0.0.1, port libre, fermé après) ; **deux `cosign attest --key hashivault://lien`** (signatures « lien ») poussées par `poc-lien` en referrers, définitives |
| `signes_verifier` | lectures anonymes ; `cosign verify-attestation` avec la clé publique ; témoin à clé jetable créée par `openssl` sur l'hôte |
| `scan_sec` | `curl --head` anonyme ; **répétition du chemin d'après-Job sur le dernier scan du deb trixie** (referrers, manifeste et `oras blob fetch` anonymes sous `builds/scan/sample-app-deb`, `cosign verify-blob-attestation` sur l'hôte, nom du sujet signé comparé au `NOM` du CronJob trixie) ; `kubectl get` du CronJob neuf (absent attendu), du CronJob `scan-sample-app-deb`, de la ConfigMap `scan-config` (lue, non réappliquée) ; `kubectl create --dry-run=client` et `kubectl apply --dry-run=server` ; referrers par `curl` anonyme |
| `scan_cible` | mêmes lectures ; `kubectl get pods -n scan` et `kubectl get job` ; **`kubectl apply --server-side` du CronJob `scan-sample-app-deb12`** (`15 13 * * *`, `Forbid`) ; **`kubectl create job s-16-d12-manuel --from=cronjob/...`**. Le pod tire ses images par digest depuis Zot (outils de scan, OpenBao, BuildKit), clone `sample-app` depuis Forgejo, tire le deb, lit `kv/scan/zot` et obtient un jeton du rôle `scanner` dans OpenBao, **signe** par `hashivault://scanner`, **publie** le referrer par `poc-scan` (définitif), puis révoque son jeton. Ensuite `kubectl get job`, six `kubectl logs`, `oras blob fetch` anonyme, `cosign verify-blob-attestation` sur l'hôte. Restent : le CronJob (un scan, une signature et un referrer par jour à 13:15 UTC) et le Job manuel, gardés |
| `porte` | `juger` de `politique.sh` : **`kubectl delete job --ignore-not-found`** du nom neuf `porte-16-s-bookworm-HHMMSS`, **`kubectl create`** du Job (images par digest depuis Zot), `kubectl get job`, cinq `kubectl logs`, `kubectl get pod`. Le Job reste |
| `grafana` | requêtes de lecture `/api/ds/query` par l'auditeur, comptes seulement, chacune bornée à la fenêtre de son étape |

Rien sur les VM : ni ssh, ni `fraicheur-scan` (réponse 3). Prometheus n'est pas lu. **Lu, non mesuré** : S ne crée aucun TaskRun (Chains n'a rien à signer), et `cosign attest` est lancé sans serveur d'horodatage (`--use-signing-config=false --tlog-upload=false`, `signes-go-4.sh`, ligne 273) ; la porte lit les bundles d'horodatage existants de `ca044da7`.

Les énoncés et journaux archivés sous `d12-s/` sont masqués (adresse du registre, `$HOME`) : ils ne sont donc plus identiques à l'octet à ce qui est signé. `scan-bundle.json` est exclu du masquage et reste à l'octet.

## Avant l'envoi 2 (bloquant, levé par la boîte ci-dessus)

- Lire `openbao-lien-go.sh` (authentification, redirection de port, ce qu'il écrit dans OpenBao), jamais lu dans cette préparation.
- Relever tous les verbes (`kubectl`, `ssh`, `oras`, `cosign`, `curl`) de `signes-go-4.sh`, `openpgp-go-4.sh`, `cronjob_deb` et `etape_periodique` de `s6a.sh`, et `juger` de `politique.sh` : la boîte se construit sur cette liste (les trois écarts de Q venaient de là).

## Envoi 2b, fait le 08/12/2026 (« Lancer 2b (Reco.) », question 13:24:15Z, réponse 13:24:31Z, journal de la session)

| Étape | Journal | Début et fin (UTC) | Résultat |
|---|---|---|---|
| `scan_sec` | [`d12-s-scan_sec.log`](d12-s-scan_sec.log) | 13:24:37Z, 13:24:37Z | **S-8 tenu** : rendu du CronJob `scan-sample-app-deb12` égal à celui de `scan-sample-app-deb` hors image, sujet et dépôt ; `15 13 * * *`, `Etc/UTC`, `Forbid` ; `scanner.sh` de `scan-config` égal à l'arbre ; chemin d'après-Job rejoué sur le dernier scan trixie (sujet `17cc214b`, bundle vérifié, sujet signé `sample-app-deb`) ; rien d'écrit |
| `lien_acces` | [`d12-s-lien_acces.log`](d12-s-lien_acces.log) | 13:24:41Z, 13:24:49Z | **S-5 tenu** (33 OK, 0 KO) : politique `lien-signature` relue égale au fichier, non réécrite ; secret neuf de 72 h au plus (fin au plus tard 2026-12-11T13:24:43Z) ; signature d'essai vérifiée par la clé publique archivée, témoin refusé ; tentatives hors de la politique refusées ; politiques et clés Transit inchangées |
| `signes_construire` | [`d12-s-signes_construire.log`](d12-s-signes_construire.log) | 13:24:56Z, 13:24:56Z | Relevé, sans prédiction propre (14 OK) : layout du dépôt apt `fa9c7f8d` (6 membres), deux constructions aux mêmes digests |
| `signes_publier` | [`d12-s-signes_publier.log`](d12-s-signes_publier.log) | 13:24:56Z, 13:25:00Z | **S-6, première moitié** (15 OK) : `signes/sample-app-deb12@ca044da7` et `signes/depot-apt-deb12@fa9c7f8d` poussés par `poc-lien`, relus en anonyme, sans tag. « Neufs avant la publication » n'est **pas mesuré** : l'étape ne relève pas l'absence des dépôts avant `oras cp` |
| `signes_attester` | [`d12-s-signes_attester.log`](d12-s-signes_attester.log) | 13:25:00Z, 13:25:06Z | **S-4b tenu** (26 OK) : provenance de Chains de `builds/sample-app-deb12`, 2 enveloppes, SLSA v1, sujet = manifeste non signé. **S-6 tenu, seconde moitié** : 0 referrer sous chaque dépôt avant, deux `cosign attest --key hashivault://lien` (code 0), une attestation de lien sous chaque dépôt après ; redirection de port fermée |
| `signes_verifier` | [`d12-s-signes_verifier.log`](d12-s-signes_verifier.log) | 13:25:06Z, 13:25:07Z | **S-7 tenu** (20 OK) : `cosign verify-attestation` par la clé lien (1 enveloppe chacun), contrôle indépendant du dépôt accepté (23 contrôles), témoin à clé jetable refusé |
| `scan_cible` | [`d12-s-scan_cible.log`](d12-s-scan_cible.log) | 15:00:08Z, 15:02:21Z | **S-9 tenu** : CronJob `scan-sample-app-deb12` appliqué, Job `s-16-d12-manuel` réussi en 131 s ; deb `a572a077` extrait, 2 PURL versionnées dans l'artefact seul ; referrers sous `builds/scan/sample-app-deb12` 0 → 1 (`5ddf8414`), sujet `ca044da7`, bundle vérifié sur l'hôte par la clé du scanner, sujet signé `sample-app-deb12`. **S-10, relevé** : 5 vulnérabilités, **0 KEV**, 0 énoncé VEX (dépôt `builds/vex/sample-app-deb12` absent). **S-11 tenu** : spec de `scan-sample-app-deb` inchangée (`0c9d2f0c`) |
| `porte` | [`d12-s-porte.log`](d12-s-porte.log) | 15:02:21Z, 15:02:30Z | **S-12 tenu** : Job `porte-16-s-bookworm-150221` ; ec rend succès `true`, aucune violation, un avertissement `trusted_task.tagged` (le même qu'à la pose de Q, pour trixie comme pour bookworm) ; horodatage `ok` (2/2 enveloppes) ; scan `ok` (1 énoncé vérifié) ; VSA `refus` (0 sous `builds/vsa/sample-app-deb12`) : le Job reste en échec par la seule VSA, comme prédit |
| `grafana` | [`d12-s-grafana.log`](d12-s-grafana.log) | 15:08:30Z, 15:08:30Z | **S-13 tenu** : neuf comptes non nuls, chacun dans la fenêtre de son étape : journaux du Job de scan (15), signature du scanner (2), signature d'essai lien (6), signatures lien (4), écritures de `poc-scan` (5), de `poc-lien` sous chacun des deux dépôts (12 et 12), attestations de lien (19), Job de la porte (22) |

Bundle du scan archivé à l'octet : [`d12-s/scan-bundle.json`](d12-s/scan-bundle.json). Grafana relevé 6 min après la porte (15:08:30Z).

**Limite de S-13, trouvée par la relecture du conseiller après `61c122fe`** : `graf` lance une requête instantanée à fin + 60 s sur une plage de (fin − début + 60) s ; la fenêtre réelle est donc **[début, fin + 60 s]**, et non ± 60 s comme le dit le libellé du journal (écart de libellé, non corrigé dans le script). Les fenêtres de `lien_acces` [13:24:41, 13:25:49], `signes_publier` [13:24:56, 13:26:00] et `signes_attester` [13:25:00, 13:26:06] se recouvrent, et les requêtes de même nature sont identiques : les 6 lignes de « signature d'essai lien » contiennent les 4 de `signes_attester` (2 lignes propres à l'essai, par différence) ; les écritures de `poc-lien` comptées pour `signes_publier` (12 et 12) comprennent celles des attestations (19). S-13 reste tenu au sens prédit (« au moins une ligne » par étape), mais ces neuf comptes ne sont pas neuf mesures indépendantes.

**Réserve « scan planifié »** : seul le Job manuel a tourné. Le premier passage planifié de `scan-sample-app-deb12` est attendu le 09/12/2026 à 13:15 UTC ; il n'est pas observé.

**Relu après `61c122fe`** : `scan-bundle.json` décodé (enveloppe DSSE, charge de 1 595 octets) : aucune adresse IP, aucun `$HOME`, aucune adresse électronique ; seules URL : `https://in-toto.io` et `https://supply-chain.example`.

**Restent dans le cluster et Zot** (définitifs, annoncés dans la boîte) : le CronJob `scan-sample-app-deb12` (un scan, une signature du scanner et un referrer par jour à 13:15 UTC), le Job `s-16-d12-manuel`, le Job `porte-16-s-bookworm-150221` ; dans Zot, `signes/sample-app-deb12@ca044da7`, `signes/depot-apt-deb12@fa9c7f8d`, leurs deux attestations de lien et le referrer de scan `5ddf8414`. Sur l'hôte : le secret sous `16/secrets-s` (jamais lu par la session, expiré au plus tard le 2026-12-11T13:24:43Z), `16/s/scan`, `16/s/porte`, `16/s/openpgp/signer`, `16/s/openpgp-entree`, `16/s/variantes`. Effacés après cette consignation, annoncés : `16/s/openbao-essai` et `16/s/signes/*`.

**Bilan de S** : S-1 à S-13 et S-4b tenus, 0 écart de prédiction, sauf la partie « neufs avant la publication » de S-6, non mesurée. Le deb bookworm `ca044da7` a maintenant sa provenance de Chains, son horodatage, son scan signé et ses signes (dépôt apt signé par la clé du PoC, attestations de lien) ; il ne lui manque qu'une VSA pour que la porte l'admette.

**Écarts de conduite** (aucun dans les fichiers jugés) :

- dans la conversation seulement, l'heure des préalables a d'abord été dite 13:16:50Z sans avoir été lue ; le journal donne 13:16:53Z ;
- le libellé de la variante OpenBao annonce le secret sous `07d/secrets` ; il est sous `16/secrets-s` (vérifié par `test -s`). Un ancien fichier existe sous `07d/secrets`, non touché ;
- dans `chrono.tsv`, la ligne « S réponses de l envoi 1 » a été corrigée en « l'envoi ».

## Relectures

Approche relue par le conseiller avant l'écriture ; prédictions relues après `c00c65ef`. Retouches faites après `c00c65ef` (dépôt du scan fixé au rendu, nom du sujet signé, scans de trixie relus en entier et VEX, format du deb, 2 enveloppes, réserve « scan planifié », prix dans les questions, B8) : **non relues**.

Script relu après `2c5ce01e` ; retouches de `87a8642b` relues pour la boîte ; boîte de 2b relue après `b40a4ad3` ; retouches de `f5a1439f` **non relues**. Consignation de 2b : voir le message du commit qui la porte.

À relire avant poussée : ce fichier.
