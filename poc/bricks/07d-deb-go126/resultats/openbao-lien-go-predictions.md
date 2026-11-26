# Prédictions : clé Transit `lien` et accès dans l'OpenBao recréé, étape 7 de la 07d (O5, décision « Chaîne complète »)

Écrites le 2026-11-26T22:54:05Z (`date -u`), avant tout lancement de [`openbao-lien-go.sh`](../openbao-lien-go.sh) et de son
[banc](../openbao-lien-go-banc.sh). Copies d'`o5-openbao.sh` et d'`o5-openbao-banc.sh` de la 09 (non modifiés) : 49 et 30 lignes
d'écart.

## Banc (hôte seul : faux kubectl et faux bao, jetons factices ; sans accord)

- B1 même bilan que `o5-openbao-banc-jeton.log` de la 09 : **33 OK, 0 KO**, avec la clé `vex` présente dans les cas nominaux
  et dans ceux d'`acces_lien` (contrôle final « clés d'avant, inchangées »).

## releve (ACCORD NOMMÉ : emploie le jeton root de `08/secrets`, lecture seule)

- R1 OpenBao initialisé et descellé.
- R2 clés Transit : `chains`, `scanner`, `tsa`, `vex` (type et version non prédits) ; `transit/keys/lien` **absente** (OpenBao
  recréé par le rejeu du 23/11, déduit) ; `resultats/lien-cle-publique.pem` de la 07d absent ; 0 KO ; K3 et K4 tenus.
- Si `lien` existe encore : écart, rien n'est créé, question au propriétaire.

## cle_lien (ACCORD NOMMÉ : une écriture dans OpenBao)

- C1 `bao write -f transit/keys/lien` code 0 ; relecture `ecdsa-p256,false,false,false,1,true` ; clé publique exportée dans
  `07d-deb-go126/resultats/lien-cle-publique.pem`, lisible par openssl (P-256) ; seule différence : `lien` ajoutée.
- SPKI non prédit (clé neuve, différente de `42529342…` de la 09).

## acces_lien (ACCORD NOMMÉ : politique et secret borné)

- A1 politique `lien-signature` absente avant, écrite, relue égale au fichier de la 09 hors commentaires.
- A2 secret de service orphelin, `lien-signature` seule, 72 h, non renouvelable, nom `brique07d-lien`, écrit dans
  `07d/secrets` (0600, préfixe `s.`) ; échéance au plus tard 72 h après la création, écrite au journal.
- A3 onze essais comme la 09 : lecture de `lien` et signature acceptées ; les neuf autres refusés ; openssl vérifie la
  signature avec la clé publique archivée, témoin refusé.
- A4 seule politique ajoutée `lien-signature` ; clés Transit inchangées pendant l'étape ; K3, K4, K5 tenus.
