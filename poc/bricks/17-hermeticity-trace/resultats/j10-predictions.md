# Brique 17, J10 : prédictions de la clé Transit `trace` (voie 1)

Écrites le 04/12/2026 (2026-12-04T12:03:01Z), avant toute question sur J10 et avant le script. J10 ne vaut que si l'additif « proposé » à l'ADR 0003 ([README](../README.md), section « Additif à l'ADR 0003 ») est accepté tel quel. Le script, variante d'[`openbao-lien-go.sh`](../../07d-deb-go126/openbao-lien-go.sh), sera écrit après l'accord et commité avant le passage ; la politique `trace-signature`, calque de [`lien-signature.hcl`](../../09-openpgp-signing/politique/lien-signature.hcl), sera écrite avec lui.

## Ce que J10 ferait, s'il est accordé

Trois étapes, comme pour `lien`, toutes par `kubectl exec` dans `openbao-0` avec le jeton root (fichier de l'hôte, lu par le script seul) :
- `releve` : lecture seule (état d'OpenBao, clés Transit, absence de `trace` et de `trace-signature`) ;
- `cle_trace` : création de la clé, relecture, export de la clé publique dans `resultats/trace-cle-publique.pem`, contrôle des autres clés ;
- `acces_trace` : politique, secret de 72 h dans `~/.cache/supply-chain-poc/17/secrets`, essais acceptés et refusés, signature d'essai vérifiée sur l'hôte par `openssl`.

Puis un comptage dans Loki, par Grafana (compte de l'auditeur), des lignes qui citent la clé et la politique. Le sort de la clé (gardée ou supprimée) ne joue qu'après J11.

## Prédictions

| N° | Prédiction | Confiance | Où la lire |
|---|---|---|---|
| T1 | OpenBao 2.7.2 initialisé et descellé ; cinq clés Transit, `chains`, `lien`, `scanner`, `tsa` et `vex`, en `ecdsa-p256`, version 1, non exportables (état du rejeu du 01/12) ; `transit/keys/trace` et la politique `trace-signature` absentes | moyenne | étape `releve` |
| T2 | Création au code 0 ; relecture `ecdsa-p256,false,false,false,1,true` (type, exportable, sauvegarde en clair, suppression, version, signature) | haute | étape `cle_trace` |
| T3 | Clé publique P-256 lisible par `openssl` ; seule différence des clés Transit : `trace` ajoutée | haute | étape `cle_trace` |
| T4 | Politique `trace-signature` relue égale au fichier, hors commentaires et lignes vides | haute | étape `acces_trace` |
| T5 | Secret relu par l'accesseur : `trace-signature,service,true,false,259200,true,true,0` (politiques, type, orphelin, renouvelable, durée maximale, durée restante, nom, usages) ; fichiers en 0600 | haute | étape `acces_trace` |
| T6 | Avec le secret : lecture de `transit/keys/trace` et signature avec `trace` acceptées ; signature avec `chains`, `tsa`, `scanner`, `lien` et `vex` refusées ; lecture de `transit/keys/chains`, export de `trace`, `deletion_allowed=true` sur `trace`, lecture de `kv/horodatage/zot`, liste des politiques, création d'un secret enfant et consultation de soi refusées : 2 acceptés, 12 refusés | haute | étape `acces_trace` |
| T7 | La signature d'essai est vérifiée par `openssl` avec `resultats/trace-cle-publique.pem` | haute | étape `acces_trace` |
| T8 | Les cinq autres clés Transit sont inchangées après l'étape (type, version, exportable) | haute | étape `acces_trace` |
| T9 | Dans Loki, par Grafana : zéro ligne qui cite `transit/keys/trace` ou `trace-signature`, comme pour `lien` le 26/11 et le 01/12. Si le compte est nul, la réserve d'audit de l'ADR 0003 s'étend à `trace` | moyenne | comptage |
| T10 | `tools/secrets-depot.sh` lit un motif de plus (le secret `trace`) et ne trouve rien dans le dépôt ; la clé publique commitée n'y déclenche rien | haute | contrôle avant le commit |

## Ce que J10 ne mesure pas

- La signature du prédicat et sa vérification par cosign (J11).
- La suppression de la clé, si elle est choisie : elle vient après la vérification de J11.
- La révocation de soi du secret : à la fin de J11.

## Accords nommés que la question demandera

Additif accepté tel quel (sinon la réponse à J10 est caduque et reposée) ; `kubectl exec` dans `openbao-0` avec le jeton root : relevé, création de la clé `trace`, politique `trace-signature`, secret de 72 h ; essais ; comptage dans Grafana ; sort de la clé après J11 (gardée, ou `deletion_allowed=true` puis suppression par root après la vérification de J11).
