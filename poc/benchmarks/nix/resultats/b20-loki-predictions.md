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

## Additif du 27/11/2026 : alerte sur les lignes perdues (choix « Alerte sur les pertes »)

**Choix du propriétaire, mot pour mot :** « Alerte sur les pertes (Recommandé) ». L'option annonçait une règle et son test promtool à sec, puis un déploiement dans la 19 sur accord.

**Constats, relevés en lecture seule avant d'écrire :**
- **Prometheus ne collecte pas Loki :** `prometheus.yml` de la 19 n'a pas de job `loki`, et Loki exige un certificat client. Le compte exact de Loki (`loki_discarded_samples_total`) n'est donc pas dans Prometheus.
- **Métrique disponible :** celle d'Alloy de sc-stockage, `loki_write_dropped_entries_total{job="alloy"}`. Ses séries existent pour 5 raisons : `batch_too_large`, `ingester_error`, `queue_is_full`, `rate_limited` et `stream_limited`. Toutes valent 0, sauf `ingester_error`, à 70 (la perte de 15:58:48Z). Alloy tourne depuis le 2026-11-26T18:45:51Z.
- **Règles en service :** `/etc/prometheus/regles/alertes.yml` est identique à celui du dépôt (sha256 `a2d66710…`, avant cet ajout).

**Ce qui est écrit :** l'alerte `LignesPerdues` dans `config/regles/alertes.yml` de la 19 :
- expression `sum by (reason) (increase(loki_write_dropped_entries_total{job="alloy"}[10m])) > 0` ;
- sans `for`, avec les étiquettes `alerte: loki` et `severite: critique` ;
- deux groupes de tests dans `alertes-tests.yml` : un saut de 70, une entrée `batch_too_large` et une raison restée à 0, puis un compteur figé suivi d'une remise à zéro.

**Ce qu'elle ne couvre pas :**
- elle surestime la perte, puisqu'un lot entier est compté sur un refus 400 ;
- elle ne voit pas les Alloy de sc-confiance et de sc-build, qui ne sont pas collectés ;
- elle ne voit pas un Alloy arrêté, ce que couvre `CollecteEnPanne`.

| N° | Prédiction | Mesure |
|---|---|---|
| P1 | `promtool check rules` trouve 18 règles (17 + 1), et `promtool test rules` réussit, anciens tests compris | `19-observabilite/resultats/b20-regles.log` (`JALON=b20 mise run observabilite -- regles reference`, promtool 3.13.5 de la VM, copie temporaire effacée) |
| P2 | Sur le Prometheus réel, en lecture, la nouvelle expression ne rend aucune série, puisque la dernière perte date de 15:58:48Z. Les autres expressions rendent ce qu'elles rendent aujourd'hui | `b20-reference.log` |
| P3 | Rien n'est déployé : `/etc/prometheus/regles/alertes.yml` garde le sha256 `a2d66710…` | relevé après l'étape |

Le déploiement (étape `deployer` : installation et redémarrage de Prometheus) attend un accord nommé.

**Mesures**, à 16:36:47Z, commit `69477cb9` :

| N° | Mesure | Verdict |
|---|---|---|
| P1 | [b20-regles.log](../../../bricks/19-observabilite/resultats/b20-regles.log) : promtool 3.13.5, « SUCCESS: 18 rules found », puis « SUCCESS » pour tous les tests | Juste |
| P2 | [b20-reference.log](../../../bricks/19-observabilite/resultats/b20-reference.log) : la nouvelle expression rend « (aucun résultat) ». Les autres expressions d'alerte ne rendent aucune série, donc aucune alerte ne sonnerait à 16:36Z | Juste |
| P3 | À 16:37:09Z, `/etc/prometheus/regles/alertes.yml` garde le sha256 `a2d66710…`, et la copie `/tmp/regles-test` de la VM est effacée | Juste |

**Déploiement.** Accord nommé, mot pour mot : « Oui ». Il répond à « Déployer LignesPerdues (installation et redémarrage de Prometheus) ? ». Le déploiement passe par `JALON=b20 mise run observabilite -- deployer`.

| N° | Prédiction | Mesure |
|---|---|---|
| D1 | Prometheus redémarre, `active`. L'API liste 18 règles, toutes `ok`, et `LignesPerdues` y est `inactive` | `19-observabilite/resultats/b20-deployer.log` |
| D2 | Le fichier en service a le même sha256 que `config/regles/alertes.yml` du dépôt | relevé après l'étape |
| D3 | La collecte reprend : toutes les cibles hors OpenBao sont `up` dans la minute, et aucune alerte ne sonne, `CollecteEnPanne` comprise (`for: 5m`) | relevé après l'étape |

**Mesures du déploiement** (commit `fea3208a`) :

| N° | Mesure | Verdict |
|---|---|---|
| D1 | À 17:16:32Z, [b20-deployer.log](../../../bricks/19-observabilite/resultats/b20-deployer.log) : `active` ; 18 règles, toutes `ok` et `inactive`, dont `LignesPerdues` | Juste |
| D2 | À 17:16:45Z, le fichier en service et celui du dépôt ont tous deux le sha256 `47c26908…`, et la copie `/tmp/regles-deploiement` est effacée | Juste |
| D3 | À 17:16:45Z, les 9 cibles sont `up`, OpenBao compris, et `ALERTS` est vide. À 17:23:05Z, `up == 0` et `ALERTS` sont vides ; `LignesPerdues` est `ok` et `inactive`, sans erreur, avec une dernière évaluation à 17:22:37Z. L'auditeur lit dans Grafana 0 alerte `LignesPerdues` | Juste |

**Pas encore exercée sur une perte réelle :** seuls les tests promtool font sonner l'alerte. Il n'y a pas eu d'incident simulé comme ceux d'O4.
