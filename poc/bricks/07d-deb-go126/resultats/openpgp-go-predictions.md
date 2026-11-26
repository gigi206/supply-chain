# Prédictions : variante d'O4 (OpenPGP de la 09) pour le deb neuf, étape 7 de la 07d

Écrites le 2026-11-26T22:37:01Z (`date -u`), avant tout lancement de [`openpgp-go.sh`](../openpgp-go.sh). Script et prédictions commités ensemble.

## Constat qui précède (lecture anonyme de Zot, 2026-11-26)

- `signes/sample-app-deb` est **absent** du Zot en service (`NAME_UNKNOWN`, et 404 sur le manifeste `60f25f5c`). Aucun dépôt
  `signes/**` dans le catalogue. Seule l'absence est mesurée. La cause est **déduite**, non mesurée : `rejeu.sh` (08) ne rejoue pas
  la 09, et le rejeu de zéro du 23/11 a recréé Zot et OpenBao.
- Clé Transit `lien`, politique `lien-signature` et compte `poc-lien` dans le système en service : **non mesurés**. Le compte
  `poc-lien` figure dans la configuration versionnée de Zot (`stockage/zot.json`), la clé `lien` n'est créée que par `o5-openbao.sh`.
- Conséquence : le deb en service `60f25f5c` n'a plus de copie signée ni d'attestation de lien dans Zot. L'élément du seuil « signé
  (OpenPGP de la 09) » ne peut être tenu dans Zot qu'en rejouant O5 (choix du propriétaire, question à poser).

## Préalables (lecture ; Zot en anonyme, hôte)

- PG1 écarts avec la 09 : `o4.sh` 65 lignes (`<` et `>`), `o4-interne.sh` 2 lignes (la seule ligne `DEB=`).
- PG2 entrée : manifeste relu au digest `734e2abd…`, couche unique contenant le seul `sample-app_1.0.0-3_amd64.deb`, deb
  `7d39e428…` de 2 047 832 octets (valeurs de l'étape 6).
- PG3 racine Debian et amorce : valeurs d'`o4-prealables.log` (09, 19/11) inchangées : apt 3.0.3, apt-utils 3.0.3, gnupg
  2.4.7-21+deb13u1, gpg et gpgv 2.4.7-21+deb13u1+b5, gzip 1.13-1+deb13u1, sqv 1.3.0-3+b2 ; amorce `7378260c`, couche `37fb86c2`,
  3 271 entrées, sqv présent, gpgv et gpg absents.
- PG4 clé publique du PoC présente (`test -f`) ; `07d/openpgp-go` absent ; 0 ligne KO ; K3 tenu.

## Répétition (À SEC, clé jetable ; hôte seul, sans réseau, rien dans Zot ni dans le cluster)

- PR1 même forme que `o4-repetition.log` de la 09 : **66 lignes OK, 0 KO** (K3 compris).
- PR2 lien : strophe unique `sample-app 1.0.0-3`, `Size 2047832`, SHA256 `7d39e428…`, fichier égal ; deb du dépôt inchangé (D1 a) ;
  deb téléchargé par apt égal à `7d39e428…` dans les quatre cas (racine et amorce ; `depot` et `sans-inrelease`).
- PR3 vérificateur nommé par les refus : `/usr/bin/sqv`, dans la racine comme dans l'amorce.
- PR4 V1 à V8 : codes et motifs de la 09 (V1, V2, V3, V6 : code 0 ; V4 `Missing key`, `manipulated`, `Hash Sum mismatch` ; V5
  `SHA1` ; V7 `Hash Sum mismatch` ; V8 `binary format` : code 100).
- Non prédit : horodatages, `Date:` de `Release`, empreintes de la clé jetable et des fichiers signés.

## Signature (ACCORD NOMMÉ, clé du PoC ; hôte seul)

- PS1 même forme que `o4-signer.log` de la 09 : **63 lignes OK, 0 KO** ; clé `C0658591BCF03A86` (A3), SHA-512 (condensat 10).
- PS2, PS3 et PS4 comme PR2, PR3 et PR4.
- Produits laissés dans `07d/openpgp-go/signer/` (dépôt signé, clé publique). Aucune publication dans Zot (O5 hors de ce script).
