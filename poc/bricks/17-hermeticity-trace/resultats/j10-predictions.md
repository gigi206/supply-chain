# Brique 17, J10 : prédictions de la clé Transit `trace` (voie 1)

Écrites le 04/12/2026 (2026-12-04T12:03:01Z), avant toute question sur J10 et avant le script. J10 ne vaut que si l'additif « proposé » à l'ADR 0003 ([README](../README.md), section « Additif à l'ADR 0003 ») est accepté tel quel. Le script, variante d'[`openbao-lien-go.sh`](../../07d-deb-go126/openbao-lien-go.sh), sera écrit après l'accord et commité avant le passage ; la politique `trace-signature`, calque de [`lien-signature.hcl`](../../09-openpgp-signing/politique/lien-signature.hcl), sera écrite avec lui.

## Ce que J10 ferait, s'il est accordé

Trois étapes, comme pour `lien`, toutes par `kubectl exec` dans `openbao-0` avec le jeton root (fichier de l'hôte, lu par le script seul) :
- `releve` : lecture seule (état d'OpenBao, clés Transit, absence de `trace` et de `trace-signature`) ;
- `cle_trace` : création de la clé, relecture, export de la clé publique dans `resultats/trace-cle-publique.pem`, contrôle des autres clés ;
- `acces_trace` : politique, secret de 72 h dans `~/.cache/supply-chain-poc/17/secrets`, essais acceptés et refusés, signature d'essai vérifiée sur l'hôte par `openssl`.

Puis deux comptages : dans le fichier d'audit du pod, et dans Loki, par Grafana (compte de l'auditeur), des lignes qui citent la clé et la politique, avec un témoin positif. Le sort de la clé (gardée ou supprimée) ne joue qu'après J11.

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
| T9a | Fichier d'audit du pod (`/openbao/data/audit.log`, lu comme `bao_chains` de [`preuves.sh`](../../08-trust-plane/preuves.sh), ligne 427) : au moins une ligne qui cite `transit/keys/trace` depuis le début de J10. Comptes seulement | haute | comptage |
| T9b | Témoin positif : dans Loki, par Grafana, au moins une ligne du pod `openbao-0` dans la fenêtre de J10 | moyenne | comptage |
| T9c | Dans Loki, par Grafana, requête du cadrage G2 de `lien` ([cadrage](../../08-trust-plane/resultats/rejeu-go-amont-09-cadrage.md), ligne 250) : zéro ligne qui cite `transit/keys/trace` ou `trace-signature`, comme pour `lien` le 26/11 et le 01/12. Si T9a tient et T9c donne zéro, l'audit existe dans le pod mais n'atteint pas Loki pour ces chemins : la réserve d'audit de l'ADR 0003 s'étend à `trace` | moyenne | comptage |
| T10 | `tools/secrets-depot.sh` lit un motif de plus (le secret `trace`) et ne trouve rien dans le dépôt ; la clé publique commitée n'y déclenche rien | haute | contrôle avant le commit |

## Ce que J10 ne mesure pas

- La signature du prédicat et sa vérification par cosign (J11).
- La suppression de la clé, si elle est choisie : elle vient après la vérification de J11.
- La révocation de soi du secret : à la fin de J11.

## Accords nommés que la question demandera

Additif accepté tel quel (sinon la réponse à J10 est caduque et reposée) ; `kubectl exec` dans `openbao-0` avec le jeton root : relevé, création de la clé `trace`, politique `trace-signature`, secret de 72 h ; signature d'essai avec `trace` (un texte fixe, pas le prédicat) ; douze essais refusés, dont cinq signatures visant les clés en service ; lecture du fichier d'audit du pod (comptes) ; comptage dans Grafana ; commit de la clé publique `trace-cle-publique.pem` ; sort de la clé après J11 (gardée, ou `deletion_allowed=true` puis suppression par root après la vérification de J11).

## Résultats (« Accepter l'additif » et « Supprimée (Recommandé) », 2026-12-04T12:48:20Z)

Passage le 04/12 de 12:51:00Z à 12:51:47Z, les quatre étapes au code 0 (journaux [`releve`](j10-releve.log), [`cle_trace`](j10-cle_trace.log), [`acces_trace`](j10-acces_trace.log), [`audit`](j10-audit.log)), par [`j10-cle.sh`](../j10-cle.sh), commité avant le passage (`2f1e24ac`). Écrit à 2026-12-04T12:52:28Z.

| N° | Tenue ? | Mesure |
|---|---|---|
| T1 | **Tenue** | OpenBao 2.7.2, initialisé, descellé ; cinq clés `chains`, `lien`, `scanner`, `tsa`, `vex`, en `ecdsa-p256`, version 1, non exportables ; `trace` et sa clé publique absentes |
| T2 | **Tenue** | Création au code 0 ; relecture `ecdsa-p256,false,false,false,1,true` |
| T3 | **Tenue** | [`trace-cle-publique.pem`](trace-cle-publique.pem) : P-256, fichier sha256 `80bb125b…`, SPKI sha256 `5dc687f8…` ; seule différence des clés Transit : `trace` ajoutée |
| T4 | **Tenue** | Politique relue égale au fichier (`d1f154fc…` hors commentaires) ; seule politique ajoutée |
| T5 | **Tenue** | `trace-signature,service,true,false,259200,true,true,0` ; fichiers en 0600 ; fin au plus tard le 2026-12-07T12:51:09Z |
| T6 | **Tenue** | 2 essais acceptés, 12 refusés en 403, dont les signatures avec `chains`, `tsa`, `scanner`, `lien` et `vex`, et `deletion_allowed=true` sur `trace` |
| T7 | **Tenue** | Signature d'essai (71 octets DER) vérifiée par `openssl` avec la clé publique archivée ; la même signature sur une autre entrée est refusée |
| T8 | **Tenue** | Clés Transit inchangées pendant l'étape d'accès, `trace` comprise |
| T9a | **Tenue** | Fichier d'audit du pod : 16 lignes citent `transit/keys/trace`, 2 `transit/sign/trace`, 33 `trace-signature` |
| T9b | **Tenue** | Loki, par Grafana : 542 lignes du pod `openbao-0` en une heure |
| T9c | **Tenue à la lettre, sans valeur** | 0 ligne pour chacun des trois motifs sous `{job=~".+"}`. *Corrigé par le complément* : ce sélecteur ne voit aucune ligne du pod `openbao-0` (les flux du pod n'ont pas d'étiquette `job`). Sous le sélecteur du témoin, Loki compte 16, 2 et 33 lignes, les comptes exacts du fichier d'audit : **l'audit de la clé `trace` est consultable dans Grafana** |
| T10 | **Tenue en partie** | `tools/secrets-depot.sh` ne trouve rien (58 motifs, 7 fichiers, clé publique comprise). Le motif ajouté par le secret `trace` n'est pas distingué : le compte d'avant J10 n'a pas été relevé |

**Complément de l'audit** (relecture du conseiller après le commit `d4345a71`, amendé en `0743ff9b` ; [`j10-audit-complement.sh`](../j10-audit-complement.sh) commité avant son passage, `891e4c4c` ; [journal](j10-audit-2.log), 12:54:52Z, code 0 ; même lecture que celle accordée, déclarée comme complément, comme pour J8) :
- lignes du pod `openbao-0` en une heure : 542 sous `{espace="openbao", pod="openbao-0"}`, **0** sous `{job=~".+", espace="openbao", pod="openbao-0"}` ;
- sous le sélecteur du pod, en 3 h : `transit/keys/trace` 16, `transit/sign/trace` 2, `trace-signature` 33 (égaux au fichier d'audit), `transit/` 96 ;
- sous `{job=~".+"}`, 3 min plus tard : 9 lignes pour chacun des trois motifs. Ce ne sont pas les lignes du pod (0 sous ce sélecteur) ; leur source n'est pas relevée. Piste non vérifiée : des journaux qui recopient le texte des requêtes faites entre-temps.

**Conséquence** : la phrase « audit absent de Loki », écrite au premier passage dans ce fichier, le README, l'ADR 0003, docs/03 et le message du commit `0743ff9b`, est fausse ; elle est corrigée ici, sauf dans le message du commit. La requête `{job=~".+"} |= "…"` est celle du relevé de l'étape 7 de la 07d ([`releve-grafana-etape7.sh`](../../07d-deb-go126/releve-grafana-etape7.sh), ligne 13), dont vient la réserve de « Cérémonie » pour `lien` (G2). *Lu, non mesuré* : cette réserve pourrait venir du même sélecteur. La section acceptée n'est pas réécrite ; c'est au propriétaire de dire si on la requalifie.

**Constats**
- Le journal de `cle_trace` affiche la clé publique dans la réponse de création, comme le modèle ; c'est une clé publique, commitée de toute façon.
- Le dossier d'essai `~/.cache/supply-chain-poc/17/j10-essai` (texte fixe et signature) est effacé après archivage des journaux.
- **Écart, journal retouché** : la ligne « à effacer après archivage » de `j10-acces_trace.log` portait le chemin personnel, que le masque hérité du modèle ne remplace pas. Elle est passée au `sed "s#$HOME#~#g"` avant le commit, seule retouche du journal. Le script de J11 masquera `$HOME`. Les journaux `acces_lien` déjà poussés de la 07d (deux) et de la 09 portent la même ligne, comme 200 fichiers poussés en tout : constat remonté au propriétaire, rien n'est corrigé.
- Le secret `trace` reste dans `17/secrets` jusqu'à J11, où il se révoque lui-même ; sinon il expire le 2026-12-07T12:51:09Z.
