# Brique 17, J11 : prédictions de la signature de la trace, de la révocation du secret et de la suppression de la clé `trace` (voie 1)

Écrites le 04/12/2026 (2026-12-04T13:52:09Z), avant toute question sur J11 et avant le script. Le script, sur le modèle d'[`o5-cosign.sh`](../../09-openpgp-signing/o5-cosign.sh) (étape `essai`) et de [`j10-cle.sh`](../j10-cle.sh), sera écrit après l'accord et commité avant le passage ; il masquera `$HOME` dans ses journaux. Relecture du conseiller faite avant le commit de ce fichier.

**Conditionnel aux trois valeurs du prédicat.** Ces prédictions ne valent que si les valeurs proposées sont acceptées telles quelles : `hostID` `https://supply-chain.example/poc/sc-build/kata-essai`, `type` `https://supply-chain.example/runtime-trace/essai/v1`, `event` `urn:uuid:33eadf00-857a-472a-b782-2565b52da287`. Sinon la réponse est caduque : reconversion selon le README (section J9, « Avant tout nouveau passage de `conversion.sh` »), puis question reposée.

## Ce que J11 ferait, s'il est accordé

Deux passages, séparés par un commit fait par la session. Une enveloppe signée ne se retouche pas : tout ce qui entre dans l'énoncé est contrôlé avant le commit.

1. **`signer`**, sur l'hôte, redirection de port vers `openbao-0` ouverte le temps de l'étape (`ouvrir`, `fermer`) :
   - gardes : secret `trace` présent (non lu par la session), durée restante d'au moins 1 h, clé publique archivée (SPKI `5dc687f8…`), prédicat `resultats/j9-predicat.json` (sha256 `d54f082b…`), sujet `resultats/j9-sujet.txt` (sha256 `3c1d9f28…`), dossier de travail neuf ;
   - comptes du fichier d'audit du pod avant le passage ;
   - `cosign public-key --key hashivault://trace`, comparée à la clé archivée ;
   - `cosign attest-blob --key hashivault://trace --type https://in-toto.io/attestation/runtime-trace/v0.2 --predicate resultats/j9-predicat.json --hash 3c1d9f28… --new-bundle-format --use-signing-config=false --tlog-upload=false --yes j9-sujet.txt` : sujet passé par digest, nommé `j9-sujet.txt`, comme l'étape `attester` de [`scanner.sh`](../../07a-sbom-grype/politique/scanner.sh) ; rien vers Rekor ni Zot ;
   - vérification hors réseau (`unshare -n`) avec la clé publique commitée, puis témoins négatifs, contrôle de la charge décodée ;
   - archivage de l'enveloppe dans `resultats/j11-trace.bundle.json` et de l'énoncé décodé dans `resultats/j11-enonce.json`, refusé si l'un d'eux contient `$HOME` ou la valeur du secret ;
   - comptes du fichier d'audit après le passage.
2. **Commit de l'enveloppe** par la session, après `make reuse` et `tools/secrets-depot.sh`. La révocation vient après ce commit : si un contrôle d'avant commit échoue, le secret sert encore, sans nouvel accord, jusqu'à son échéance.
3. **`supprimer`**, par `kubectl exec` dans `openbao-0` :
   - garde : l'enveloppe est suivie par git, identique au commit (`git diff --quiet HEAD`), et son sha256 est celui du journal de `signer` ; sinon arrêt, aucune écriture ;
   - comptes du fichier d'audit avant ;
   - révocation de soi du secret (`bao token revoke -self`, avec le secret) ; puis, avec le secret révoqué, une lecture de `transit/keys/trace` (pas une signature) ; puis, par root, recherche de l'accesseur ;
   - par root : `transit/keys/trace/config deletion_allowed=true`, relecture, `bao delete transit/keys/trace`, relecture ;
   - relecture des cinq autres clés (nom, type, version, exportable) et des politiques ;
   - nouvelle vérification hors réseau de l'enveloppe commitée avec la clé publique commitée ;
   - comptes du fichier d'audit après ;
   - les deux fichiers du secret sont effacés (`find` sur leurs chemins littéraux, `-delete`) après le contrôle K5 du journal, du dossier de travail et de l'enveloppe.
4. **`audit`** : comptes dans Loki, par Grafana, sous le sélecteur du pod (`{espace="openbao", pod="openbao-0"}`), sur une fenêtre bornée au début de `signer`, comparés aux écarts du fichier d'audit.

**Arrêt sans réessai au moindre écart** (condition du conseiller pour la suppression, acceptée avec l'additif). Si la révocation de soi échoue (jamais essayée) : arrêt de `supprimer` avant toute écriture par root, la clé reste dans un état connu, le secret expire seul le 2026-12-07T12:51:09Z, et la suite revient au propriétaire. Si la suppression échoue : la clé reste, état « gardée ».

**État final attendu** : cinq clés Transit, comme avant J10 ; la politique `trace-signature` **reste** (son retrait n'est pas dans l'additif accepté), sans clé ni secret valide ; plus de fichier de secret dans `17/secrets` ; l'enveloppe et la clé publique commitées.

## Ce que montrent les enveloppes déjà archivées

Lu avant d'écrire, pas mesuré par J11 :
- [`o5-cosign-essai.bundle.json`](../../09-openpgp-signing/resultats/o5-cosign-essai.bundle.json) de la 09 (cosign v3.1.4 sur l'hôte, `hashivault://lien`, mêmes drapeaux, fichier en argument) : `mediaType` `application/vnd.dev.sigstore.bundle.v0.3+json`, matériel de vérification `publicKey` seul, `payloadType` `application/vnd.in-toto+json`, une signature, `_type` `https://in-toto.io/Statement/v0.1`, sujet nommé par le nom de base du fichier (`entree.txt`, sans le chemin).
- [`g4-scan.bundle.json`](../../07a-sbom-grype/resultats/g4-scan.bundle.json) de la 07a (cosign v3.1.4 dans un pod, `--hash` et un nom) : sujet nommé exactement par le nom passé (`sample-app`) ; charge écrite par cosign avec ses propres séparateurs (`", "`) : le prédicat est re-sérialisé, l'égalité attendue est celle du JSON, pas des octets.
- La combinaison `--hash` + `hashivault://` + `--use-signing-config=false --tlog-upload=false` n'a jamais été mesurée.

## Prédictions

| N° | Prédiction | Confiance | Où la lire |
|---|---|---|---|
| U1 | Gardes tenues : secret présent, durée restante entre 1 h et 72 h, clé publique SPKI `5dc687f8…`, prédicat `d54f082b…`, sujet `3c1d9f28…` ; comptes du fichier d'audit avant `signer` : 16 `transit/keys/trace`, 2 `transit/sign/trace`, 33 `trace-signature` (ceux de J10, rien n'ayant touché OpenBao depuis) | haute | `signer` |
| U2 | `cosign public-key --key hashivault://trace` au code 0 ; SPKI égal à `5dc687f8…` | haute | `signer` |
| U3 | `cosign attest-blob` au code 0, avec `--hash` et le nom `j9-sujet.txt` ; enveloppe `application/vnd.dev.sigstore.bundle.v0.3+json`, matériel `publicKey` seul (ni certificat, ni entrée de journal de transparence), DSSE `application/vnd.in-toto+json`, une signature | moyenne | `signer` |
| U4 | Vérification hors réseau (`cosign verify-blob-attestation --key resultats/trace-cle-publique.pem --insecure-ignore-tlog --type …/runtime-trace/v0.2`, sur le fichier `resultats/j9-sujet.txt`) : `Verified OK` | haute | `signer` |
| U5 | Énoncé décodé : `_type` `https://in-toto.io/Statement/v0.1` ; `predicateType` `https://in-toto.io/attestation/runtime-trace/v0.2` ; un seul sujet, `{"name": "j9-sujet.txt", "digest": {"sha256": "3c1d9f28…"}}` ; prédicat égal en JSON à `j9-predicat.json` (octets différents), donc mêmes sept champs requis et mêmes `hostID`, `type`, `event` ; ni `$HOME` ni valeur du secret dans l'énoncé ou l'enveloppe | moyenne (nom du sujet, `_type`) ; haute (égalité JSON) | `signer` |
| U6 | Témoins, tous refusés, sans signature de plus : vérification avec une autre clé ([`lien-cle-publique.pem`](../../09-openpgp-signing/resultats/lien-cle-publique.pem), commitée) ; copie de l'enveloppe dont la charge a un octet du prédicat changé ; même enveloppe sur une autre entrée ; même enveloppe avec un autre `--type` | haute | `signer` |
| U7 | Écarts du fichier d'audit pendant `signer` : `transit/sign/trace` +2 (une signature, requête et réponse ; borne 2 à 4) ; `transit/keys/trace` entre +2 et +8 (lectures de la clé par `public-key` et par `attest-blob`, nombre non mesuré) ; `trace-signature` au moins égal à la somme des deux | moyenne | `signer` |
| U8 | Redirection fermée à la fin de `signer` (processus arrêté, port muet) ; rien d'écrit dans Zot ni Rekor (`--tlog-upload=false`, aucune autre requête réseau que la redirection) | haute | `signer` |
| U9 | Garde de `supprimer` tenue (enveloppe suivie, égale au commit, même sha256 que dans le journal de `signer`). Témoin à sec écrit avec le script : la garde refuse une enveloppe non commitée | haute | `supprimer` |
| U10 | Révocation de soi au code 0 ; la lecture avec le secret révoqué est refusée (403) ; la recherche de l'accesseur par root échoue (accesseur invalide) | moyenne (jamais essayée) | `supprimer` |
| U11 | `deletion_allowed=true` écrit (code 0) et relu `true` ; `bao delete transit/keys/trace` au code 0 ; relecture : clé absente ; liste des clés : `chains`, `lien`, `scanner`, `tsa`, `vex`, inchangées (type, version, exportable) depuis J10 ; politiques inchangées, `trace-signature` comprise | moyenne (aucune suppression mesurée) | `supprimer` |
| U12 | Après la suppression, l'enveloppe commitée se vérifie encore hors réseau avec la clé publique commitée (`Verified OK`) | haute | `supprimer` |
| U13 | Écarts du fichier d'audit pendant `supprimer` : `transit/keys/trace` au moins +4 (configuration, suppression, relectures) ; `trace-signature` au moins +2 (révocation de soi) ; `transit/sign/trace` +0 | moyenne | `supprimer` |
| U14 | Loki, par Grafana, sous le sélecteur du pod et sur une fenêtre bornée au début de `signer` : pour chacun des trois motifs, le compte est égal à la somme des écarts du fichier pendant `signer` et `supprimer` ; témoin positif : au moins une ligne du pod dans la fenêtre | moyenne (délai d'ingestion) | `audit` |
| U15 | Fichiers du secret effacés après K5 ; `tools/secrets-depot.sh` ne trouve rien, enveloppe et énoncé compris. Le nombre de motifs est relevé avant et après le passage 2 : un de moins si le motif du secret `trace` était lu (ce que T10 n'a pas pu distinguer) | haute (rien trouvé) ; moyenne (motif en moins) | contrôles avant chaque commit |

## Ce que J11 ne mesure pas

- La révocation de soi pour `lien`, ni aucune autre clé que `trace`.
- Le contenu de la trace au-delà de ce que le convertisseur a gardé : la réserve « la trace n'est pas celle d'un build » tient.
- Un consommateur de l'enveloppe : aucune règle de la porte ne lit `runtime-trace`.

## Accords nommés que la question demandera

Valeurs de `hostID`, `type` et `event` acceptées telles quelles ; redirection de port vers `openbao-0` le temps de `signer` ; signature du prédicat par `cosign attest-blob --key hashivault://trace`, sans journal de transparence ; commit de l'enveloppe et de l'énoncé décodé (dépôt public) ; révocation de soi du secret ; `kubectl exec` dans `openbao-0` avec le jeton root pour la recherche de l'accesseur, `deletion_allowed=true`, la suppression de la clé `trace` et les relectures ; lecture du fichier d'audit du pod (comptes) ; comptage dans Grafana ; effacement des fichiers du secret.

## Résultats (« Lance J11 (Recommandé) », 2026-12-04T14:00:04Z)

Passages le 04/12, tous au code 0, par [`j11-trace.sh`](../j11-trace.sh), commité avant le passage (`8d5d8527`) : témoin de la garde à 14:04:03Z ([journal](j11-temoin_garde.log)) ; `signer` de 14:04:06Z à 14:04:10Z ([journal](j11-signer.log)) ; commit de l'enveloppe `67737feb` (14:04:24Z) ; `supprimer` de 14:04:28Z à 14:04:37Z ([journal](j11-supprimer.log)) ; `audit` de 14:04:40Z à 14:05:11Z ([journal](j11-audit.log)). Valeurs de `hostID`, `type` et `event` acceptées telles quelles. **U1 à U15 tenues.**

| N° | Tenue ? | Mesure |
|---|---|---|
| U1 | **Tenue** | Gardes tenues ; durée restante du secret 254 823 s ; comptes d'audit avant : 16, 2, 33 |
| U2 | **Tenue** | `cosign public-key --key hashivault://trace` (cosign v3.1.4) : code 0, SPKI `5dc687f8…` |
| U3 | **Tenue** | `attest-blob` avec `--hash` et le nom `j9-sujet.txt` : code 0 ; [enveloppe](j11-trace.bundle.json) `application/vnd.dev.sigstore.bundle.v0.3+json`, matériel `publicKey` seul, 0 entrée de journal de transparence, DSSE `application/vnd.in-toto+json`, une signature ; sha256 `67479f55…` |
| U4 | **Tenue** | Vérification hors réseau avec la clé publique commitée, sur `resultats/j9-sujet.txt` : `Verified OK` |
| U5 | **Tenue** | [Énoncé](j11-enonce.json) de 6 569 octets : `_type` `https://in-toto.io/Statement/v0.1`, `predicateType` `https://in-toto.io/attestation/runtime-trace/v0.2`, un seul sujet `j9-sujet.txt` (`3c1d9f28…`) ; prédicat égal en JSON à `j9-predicat.json`, octets du fichier absents tels quels de la charge (re-sérialisé) ; sept champs requis ; ni chemin personnel ni secret |
| U6 | **Tenue** | Refusés, code 1 : autre clé (`lien` de la 09) et prédicat altéré (« accepted signatures do not match threshold ») ; autre entrée (« provided artifact digests do not match ») ; autre type (« invalid predicate type ») |
| U7 | **Tenue** | Écarts du fichier pendant `signer` : `transit/keys/trace` +4, `transit/sign/trace` +2, `trace-signature` +6 |
| U8 | **Tenue** | Redirection ouverte puis fermée (processus arrêté, port muet) ; rien vers Rekor ni Zot par les drapeaux (`--tlog-upload=false`, `--use-signing-config=false`, aucune référence de registre) et `tlogEntries` 0 dans l'enveloppe ; *non mesuré côté réseau* |
| U9 | **Tenue** | Témoin : la garde refuse une enveloppe non suivie par git ; au passage, garde tenue (enveloppe et énoncé égaux à `67737feb`, sha256 égal au journal de `signer`) |
| U10 | **Tenue** | Révocation de soi : code 0 (première pour un secret orphelin posé par root, modèle `lien` ; *corrigé* : la 07a la mesurait déjà pour les rôles `scanner` et `scan-zot`, [g3_essais.log](../../07a-sbom-grype/resultats/g3_essais.log)) ; lecture avec le secret révoqué : 403 ; recherche de l'accesseur par root : code 400 |
| U11 | **Tenue** | `deletion_allowed=true` : code 0, relu `true` ; `bao delete transit/keys/trace` : code 0 ; relecture : code 2 (absente) ; cinq clés `chains`, `lien`, `scanner`, `tsa`, `vex` inchangées ; politiques inchangées, `trace-signature` comprise. **Première suppression de clé Transit dans l'OpenBao en service** (un banc de la 07b en tente une sur un OpenBao jetable, sans contrôle du résultat) |
| U12 | **Tenue** | Après la suppression, l'enveloppe commitée se vérifie hors réseau avec la clé publique commitée : `Verified OK` |
| U13 | **Tenue** | Écarts du fichier pendant `supprimer` : `transit/keys/trace` +12, `transit/sign/trace` +0, `trace-signature` +2 |
| U14 | **Tenue** | Loki, par Grafana, sous le sélecteur du pod, sur 95 s depuis le début de `signer` : témoin 67 lignes ; `transit/keys/trace` 16, `transit/sign/trace` 2, `trace-signature` 8, égaux aux écarts du fichier (16, 2, 8). L'audit de J11 est consultable dans Grafana |
| U15 | **Tenue** | Fichiers du secret effacés après K5 ; `tools/secrets-depot.sh` : rien trouvé, 58 motifs avant le passage 2, **57** après : le motif du secret `trace` était bien lu (ce que T10 n'avait pas distingué) |

**État final** : cinq clés Transit, comme avant J10 ; politique `trace-signature` en place, sans clé ni secret valide ; plus de fichier de secret dans `17/secrets` ; enveloppe, énoncé et clé publique commités. Dossier de travail `~/.cache/supply-chain-poc/17/j11` effacé après le passage.

**Constats**
- *Correction après relecture du conseiller (après `259e37f8`)* : « première révocation de soi mesurée » et « première suppression de clé Transit mesurée », écrits au premier jet ici, dans le README, l'ADR 0003 et le message du commit `259e37f8`, étaient trop larges ; ils sont bornés ci-dessus, sauf dans le message du commit.
- La recherche de l'accesseur révoqué rend le code 400 ; le journal n'en garde que la première ligne (`Code: 400. Errors:`), le motif n'est pas affiché.
- L'heure inscrite au chrono pour la rédaction des prédictions, la réponse et les deux commits l'a été après coup, depuis la commande `date -u` de la rédaction, le journal de la session et git.
- Caches `17/j6`, `17/j8` et `17/j9` gardés : `17/j9` est lu par [`conversion.sh`](../conversion.sh), leur effacement est à demander.
