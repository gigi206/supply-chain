# Jalon B20, écart Loki : relever la limite de taille des lignes (prédictions)

Écrites le 27/11/2026, avant toute écriture. Choix du propriétaire : « Relever la limite Loki ».

## Constats mesurés avant de choisir la valeur

- **Journal de Loki, à 15:58:48Z :** « max entry size '262144' bytes exceeded », pour deux entrées de 299 671 et 299 963 octets du flux `openbao`.
- **Compteur de Loki :** `loki_discarded_samples_total{reason="line_too_long"}` vaut 2 (599 634 octets).
- **Configuration :** la limite effective est `max_line_size: 256KB`, sans troncature, et le `loki.yaml` en service est identique à celui du dépôt.
- **Alloy :** le relais a reçu une seule réponse 400 et compte 70 entrées perdues (`ingester_error`). Le banc [b20-loki-banc.log](b20-loki-banc.log), sur un Loki 3.7.9 jetable, montre qu'un lot refusé en 400 pour une ligne trop longue **garde ses lignes courtes**. Les 70 entrées perdues d'Alloy surestiment donc la perte : d'après Loki, 2 lignes seulement sont perdues.
- **Valeur :** sur ce même banc, `max_line_size: 1MB` est lu comme 1 048 576 octets et accepte la ligne de 300 000 octets, que `| json` analyse. Une ligne de 1 100 000 octets est refusée.
- **Plafonds du trajet :** `stage.cri` (100 fragments de 16 Ko), le relais (100 Mio en HTTP, 4 Mo en gRPC), et des lots de `loki.write` de 1 Mio. C'est ce dernier qui est le plus bas, d'après la doc d'Alloy 1.21. La doc ne dit pas ce que devient une entrée plus grande qu'un lot.
- **Témoin possible sans jeton :** sur un OpenBao jetable ([b20-bao-anonyme.log](b20-bao-anonyme.log)), une signature demandée sans jeton est refusée (403) mais auditée avec son `input` en clair, en deux lignes d'environ 300 Ko.
- **Alertes :** aucune ne couvre les entrées perdues par Alloy (`loki_write_dropped_entries_total`). `LokiInjoignable` ne voit que l'absence totale de réponses 2xx.

## Ce qui est fait

1. **Configuration :** `config/loki.yaml` de la 19b reçoit `max_line_size: 960KB`, soit 983 040 octets, sous le lot de 1 Mio, et sans troncature. La ligne vide qui termine `limits_config` est gardée.
2. **Application :** nouvelle étape `ligne_longue` de la 19b (`JALON=b20 mise run journalisation -- ligne_longue pertes_ligne`), calquée sur `grpc_tls` :
   - différence avec la configuration en service, validation de la copie ;
   - sauvegarde datée, installation, redémarrage de Loki seul ;
   - retour arrière si `/ready` ne revient pas en 180 s.
3. **Pertes :** `pertes_ligne` compare les battements de journald et de Loki (un par minute et par VM) sur une fenêtre qui encadre le redémarrage.
4. **Témoin :** [b20-loki-temoin.sh](../b20-loki-temoin.sh) envoie une requête sans jeton avec un `input` de 300 000 caractères marqués. Elle **ajoute deux lignes à l'audit réel d'OpenBao**, sans jeton ni écriture d'état. Le script relit ensuite le marqueur dans Loki à travers Grafana, avec l'auditeur.

## Prédictions

| N° | Prédiction | Mesure |
|---|---|---|
| L1 | La nouvelle configuration est validée sur copie. Loki redémarre et répond `/ready` en moins de 180 s, avec la limite en service `960KB` | `b20-ligne_longue.log` |
| L2 | Aucun battement perdu pendant le redémarrage : journald et Loki donnent le même compte par VM | `b20-pertes_ligne.log` |
| L3 | Le témoin est refusé (403). Ses deux lignes (requête et réponse) arrivent dans Loki, et `| json` en lit `request_path` | `b20-loki-temoin.log` |
| L4 | Les compteurs `line_too_long` de Loki et les réponses 400 d'Alloy n'augmentent pas pendant le témoin. Le compteur de Loki repart de zéro, puisque Loki redémarre | idem |

## Ce que le relèvement ne règle pas

- **Les deux lignes de la signature de B20 restent hors de Loki.** Le fichier d'audit d'OpenBao les garde. Les laisser, re-signer (accord) ou les recopier à la main est un choix du propriétaire.
- **Plafond de taille :** une provenance dont la ligne d'audit dépasserait 983 040 octets, soit environ 730 Ko de provenance au rapport mesuré (224 Ko donnent une ligne de 300 Ko), serait de nouveau rejetée.
- **Le changement vit sur cette branche :** un rejeu depuis une autre branche réinstallerait la limite de 256 Ko.
- **Pas d'alerte :** les entrées perdues par Alloy n'en déclenchent toujours aucune.

## Additif du 27/11/2026 : re-signature (choix « Re-signer »)

**Accord nommé, mot pour mot :** « Re-signer ». Il répond à « Que faire des deux lignes d'audit de B20 absentes de Loki ? », dont l'option annonçait un jeton fils `nix-attestation`.

[b20-resigner.sh](../b20-resigner.sh) fait les écritures suivantes, après un banc jetable ([b20-resigner-banc.sh](../b20-resigner-banc.sh)) :
- un jeton fils de 15 min limité à `nix-attestation` ;
- une seule signature de la provenance de B19 ;
- la révocation du jeton par lui-même.

Rien n'est écrit dans `cache-openbao`.

| N° | Prédiction |
|---|---|
| R1 | Banc conforme |
| R2 | La nouvelle enveloppe est **identique octet pour octet** à celle de B20 (`b19-provenance.dsse.json`, et celle du cache), puisqu'Ed25519 est déterministe |
| R3 | `b16-attester.py` et cosign la vérifient |
| R4 | L'audit garde le PAE en clair, égal à celui de l'énoncé. La ligne fait environ 300 Ko, sous 983 040 |
| R5 | Loki voit la signature de `token-nix-b20-resigne`, lue par l'auditeur à travers Grafana avec `| json` |
| R6 | Aucun jeton dans le journal |
