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

## Additif du 27/11/2026 : simulation d'une perte (choix « Simuler une perte »)

**Choix du propriétaire, mot pour mot :** « Simuler une perte (Recommandé) ». L'option annonçait un banc jetable, puis, sur accord nommé, un témoin sans jeton sur le vrai trajet, avec deux lignes d'environ 1 Mo dans l'audit d'OpenBao et une alerte critique pendant environ 10 min.

**Constat préalable, en lecture seule (17:54Z) :** sur le Prometheus réel, l'expression de `LignesPerdues` évaluée de 15:50Z à 16:15Z (`query_range`, pas de 60 s) rend `ingester_error` à environ 73, de 16:00Z à 16:08Z. Elle aurait donc sonné sur la perte de 15:58:48Z, si elle avait été déployée. Le déclenchement, la notification et la lecture dans Grafana restent à exercer.

**Principe :** reprendre le témoin de [b20-loki-temoin.sh](../b20-loki-temoin.sh) avec un `input` de 1 000 000 caractères au lieu de 300 000.
- **Taille des lignes :** au rapport mesuré sur le banc OpenBao (300 000 caractères donnent 300 448 et 300 712 octets), les deux lignes d'audit feraient environ 1 000 450 et 1 000 712 octets. C'est au-dessus de la limite de Loki (983 040) et sous le lot de 1 Mio de `loki.write` (1 048 576).
- **Trajet :** audit d'OpenBao, sortie standard du pod, fichier CRI découpé en fragments de 16 Ko, Alloy du nœud (`stage.cri`, 100 fragments au plus), relais de sc-stockage, puis Loki, qui doit refuser en 400. Le relais compte alors des entrées perdues (`ingester_error`), ce que voit `LignesPerdues`.
- **Inconnue :** la doc d'Alloy 1.21 ne dit pas ce que devient une entrée proche du lot. D'où le banc avant tout envoi réel.

**Banc** ([b20-perte-banc.sh](../b20-perte-banc.sh)) : un Loki 3.7.9 et un Alloy 1.21.3 jetables, sur la boucle locale, sans TLS, archives de la 19b en cache.
- **Loki :** `limits_config` lu dans `config/loki.yaml` de la 19b, donc 960KB.
- **Alloy :** les deux étages du trajet dans un seul processus. D'abord un fichier CRI, `stage.cri` et `loki.write "relais"`, puis `loki.source.api "relais"` et `loki.write "sortie"` vers Loki, avec les réglages par défaut du relais (lot de 1 Mio).
- **Cas :** chacun écrit 5 lignes courtes, une ligne longue découpée en fragments CRI de 16 384 octets, puis 5 lignes courtes :
  - `p1` : ligne de 1 000 712 octets, entre la limite et le lot ;
  - `p0`, témoin de contrôle : ligne de 900 000 octets, sous la limite.

| N° | Prédiction |
|---|---|
| B1 | `p0` : la ligne de 900 000 octets est reconstituée par `stage.cri` et lue entière dans Loki, `| json` compris. Ses 10 lignes courtes sont lues aussi |
| B2 | `p1` : Loki refuse la ligne longue (« max entry size '983040' bytes exceeded »), et `loki_discarded_samples_total{reason="line_too_long"}` vaut 1. Les 10 lignes courtes sont lues dans Loki |
| B3 | `p1` : `loki.write "sortie"` reçoit au moins une réponse 400, et `loki_write_dropped_entries_total{reason="ingester_error"}` y augmente d'au moins 1. `loki.write "relais"` ne perd rien |
| B4 | Banc effacé, rien envoyé hors de la boucle locale |

**Mesures du banc**, de 18:04:24Z à 18:05:14Z, commit `50664a54` ([b20-perte-banc.log](b20-perte-banc.log)) :

| N° | Mesure | Verdict |
|---|---|---|
| B1 | `p0` : ligne de 900 000 octets en 55 fragments, lue entière (1 sur 1), `| json` 1 ; courtes 10 sur 10 ; une seule réponse 204 par étage | Juste |
| B2 | `p1` : ligne de 1 000 712 octets en 62 fragments. Loki : « max entry size '983040' bytes exceeded … length '1000712' bytes », `line_too_long` 1 ; longue 0 sur 1, courtes 10 sur 10 | Juste |
| B3 | `loki.write "sortie"` : une réponse 400 (« final error sending batch, no retries left, dropping data »), `ingester_error` 11 ; `loki.write "relais"` : deux réponses 204, rien perdu | Juste |
| B4 | Dossier du banc absent après la fin ; toutes les adresses du banc sont en 127.0.0.1 | Juste |

**Envoi réel abandonné, jamais lancé.** Le propriétaire a fait remarquer qu'OpenBao ne sera pas sur le même cluster en production, puis que ce worktree est dédié à Nix et que le cluster est configuré par la session principale. Sa décision, mot pour mot : « Oui on s'en tient à nix ». S1 à S7 ne sont donc pas mesurées, et le déclenchement de bout en bout revient à la session principale ([passation](../passation-session-principale.md)).

**Ce que le banc ajoute :** Alloy compte tout le lot refusé, ici 11 entrées (la longue et les 10 courtes), alors que Loki n'en perd qu'une. C'est la surestimation de 15:58:48Z, reproduite. Une entrée sous le lot de 1 Mio part bien en un seul envoi, et `stage.cri` reconstitue 62 fragments.

**Envoi réel** ([b20-perte-simulee.sh](../b20-perte-simulee.sh)), sur accord nommé et seulement si B1 à B3 sont justes :
- **Écritures :** une requête de signature sans jeton, refusée, qui ajoute deux lignes d'environ 1 Mo à l'audit réel d'OpenBao, sans jeton ni écriture d'état. Ces deux lignes seront perdues pour Loki, et le fichier d'audit d'OpenBao les garde.
- **Effet attendu :** une alerte critique `LignesPerdues` pendant environ 10 min, notifiée au seul récepteur local (D4 : aucune notification externe).

| N° | Prédiction |
|---|---|
| S1 | Avant : `LignesPerdues` inactive dans Prometheus et absente d'Alertmanager. La requête sans jeton est refusée (403) |
| S2 | Loki compte 2 rejets `line_too_long` de plus. Les lignes du marqueur sont absentes de Loki |
| S3 | Le relais reçoit au moins une réponse 400 de plus, et `ingester_error` augmente d'au moins 2 : c'est la surestimation déjà connue, plus les lignes courtes du même lot |
| S4 | `LignesPerdues` passe en `firing` dans Prometheus et en `active` dans Alertmanager moins de 3 min après la requête, avec `reason="ingester_error"`. Une notification `firing` est reçue par le récepteur local |
| S5 | L'auditeur lit à travers Grafana la série `ALERTS{alertname="LignesPerdues", alertstate="firing"}`, puis la notification du récepteur dans Loki (`{unite="recepteur-alertes.service"} |= "LignesPerdues"`) |
| S6 | L'alerte se résout seule, entre 9 et 13 min après la requête, quand la perte sort de la fenêtre de 10 min. Une notification `resolved` est reçue |
| S7 | Aucune autre alerte ne sonne pendant l'essai, et aucun jeton n'apparaît dans le journal |
