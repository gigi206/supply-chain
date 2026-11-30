# Chantier du rejeu de zéro « go-amont » : état des lieux à sec, options, estimation (2026-11-30T23:12:40Z)

Ouvert sur le choix du propriétaire « Rejeu de zéro, à sec » (message à 2026-11-30T23:02:43Z), à la question « Quel chantier
ensuite ? ». **À sec** : rien n'est lancé sur les VM ni dans le cluster, rien n'est écrit dans Zot, et rien n'est signé.
**Aucun rejeu avant le relevé du scan planifié du 01/12 à 11:15Z** (réserve de la 07d,
[prédictions](../../07d-deb-go126/resultats/scan-planifie-predictions.md)) : le démontage effacerait le CronJob et le Job à lire.

Libellé proposé pour les journaux du rejeu : `go-amont-1`. Il n'a encore servi à rien. Le carnet d'heures est dans la
[carte](rejeu-go-amont-carte.md).

## Ce qui motive le chantier

La clôture de la 07d (30/11, « Clore avec réserves ») renvoie à ce chantier cinq éléments, qui forment un seul choix
([README de la 07d](../../07d-deb-go126/README.md), section « Clôture ») :
- la bascule de `poc/packaging` (`debian/` et verrou encore en 1.0.0-2) ;
- le retrait de `construire-builder@746c2e11` et de `construire-deb@3726ff0b` de la liste revue ;
- le commentaire de `taches.yml` (l. 110) ;
- `g7-etat.sh` ;
- le rejeu de zéro lui-même.

## Ce qui est lu, relu par la session

Les points de l'inventaire qui portent la conception ont été relus dans les fichiers à 23:05Z et 23:12Z :

- **`rejeu.sh` (303 lignes)** ne contient aucune étape de la 07d, ni de la 09.
  - Son bloc 06, sous RKE2 et Cilium (l. 234-266), rejoue S1 amorce, `rejeu-entrees.sh replacer`, S4c, S4a, S4b, S4d
    prealables, S4d et S4d3, puis S6a et S6b.
  - Tel qu'il est écrit, ce bloc reconstruit le deb 1.0.0-2 de la 06, `60f25f5c`, exposé à GO-2026-6859, et y remet le
    scan, la fraîcheur et la VSA.
  - Le deb en service `17cc214b` (1.0.0-4, Go amont) n'est produit que par les scripts de la 07d, à la main, avec des
    accords nommés (cascade R0-R10 et étape 9).
- **README de la 07d, l. 440-444.** Si le correctif est appliqué en place dans `poc/packaging`, `s4c.sh` (verrou recalculé du
  `.buildinfo` de S2, 162 lignes) arrête le rejeu à « 06 (S4c) ». `s4b.sh` et `s4d.sh prealables` échoueraient ensuite. Ce
  point est lu dans le code, non lancé.
- **ADR 0003, additif de la 07d.** Le rejeu du 23/11 n'a pas rejoué la 09 : la clé Transit `lien` et `signes/**` avaient
  disparu. Leur absence est mesurée, la cause est déduite. La 07d les a recréés à la main, sur accords nommés.
- **En-tête de `rejeu.sh`, l. 53.** Le bloc 05 vient « après la 06 », parce que `sample-app-sources`, `publier-fermeture`
  et `publier-image` en viennent. Lu dans le commentaire, non mesuré.
- **Gardes avant démontage, l. 110-123.** `TAG_05` exige RKE2 et Cilium. `m5b-rejeu.sh entree` et
  `rejeu-entrees.sh garder` copient les entrées de l'hôte hors de `$W`.

## Inventaire

L'inventaire complet a été fait par un agent de lecture, sur la documentation. Il n'est pas archivé tel quel : ses points
porteurs sont relus ci-dessus, et le reste devra être relu avant d'entrer dans le protocole. Il compte trois groupes.

**A. Préalables (à faire avant le rejeu).**
- Bascule de la chaîne du deb, avec S4c, S4b et S4d.
- Gardes de `TAG_05` : un TAG neuf par tentative (`m5b-1` à `m5b-4` déjà pris) et un libellé neuf.
- Fuseau `TZ` à laisser à l'hôte (réserve de la 05).
- Accords séparés pour le lancement et pour `POUSSER_VSA=1`.
- La 09 et l'export Hubble, qui ne sont pas dans le rejeu.
- `redemarrer.sh` de la 07c, resté sur `3a7ca1b1`.

**B. Mesures pendant ou après le rejeu.**
- Un rejeu entier d'un seul trait sous RKE2, avec `secrets_ctrl_juge` (seuil de la 08b, jamais atteint depuis le 06/11).
  Celui du 23/11 s'est fait en deux passages.
- Les ajouts postérieurs au 23/11, jamais rejoués : `f5e6bcb0` de la 07c, KPI de la 20, VSA de `f5e6bcb0`.
- La 1.0.0-2 de la 06 rejouée d'un trait.
- Les corrections de la 19b, et les témoins et `EventRateLimit` de la 08c.
- L'attente sur la révision d'OpenBao, les `metrics` de Zot (19) et le format `slsa-tekton`.
- Après le rejeu :
  - re-signer les VEX, avec un accord nommé par document ; le compte « trois » écrit dans la 20 et l'ADR 0004 est
    périmé, à recompter à sec ;
  - relire et commiter les clés publiques ;
  - `releve-dates.py`, puis la pose des KPI.

**C. Faits ou levés.** Neuf éléments, dont D6 de la 03, la 08c intégrée, `g2_image` et l'intégration de la 07b.

**Contradictions de la documentation** : onze, relevées par l'agent. Exemples : des en-têtes « PAS ENCORE REJOUÉ » dans
`rejeu.sh` pour des blocs rejoués depuis, et des numéros de ligne de `rejeu.sh` périmés dans les README. Seules celles que le
chantier touche seront corrigées, par additif daté.

**Ce que le rejeu efface** : `sc-stockage` (Loki, Grafana, Zot avec ses VSA, scans et VEX, Forgejo), `$W` et l'OpenBao,
recréé avec des clés neuves (Chains, scanner, TSA, VEX). Décision D22 (d) du propriétaire, le 03/11 : « On s'en moque de tout
perdre sur une démo ». `sc-replay` n'est pas détruite.

## Le choix de conception

Le retrait de `746c2e11` et `3726ff0b` n'est possible que si le rejeu ne passe plus par l'ancienne chaîne du deb.

| Option | Ce que fait le rejeu | Effet sur les réserves de la 07d | Coût à sec |
|---|---|---|---|
| **(a) Bloc 07d après le bloc 06** | Reconstruit d'abord `60f25f5c` (exposé), puis `17cc214b` par un bloc tiré des scripts de la 07d, puis porte la cible du scan sur `17cc214b` | Retrait impossible : l'ancienne chaîne reste utilisée. Bascule de `poc/packaging` inutile. `taches.yml` et `g7-etat.sh` corrigés | le plus faible : un bloc ajouté, rien de retiré |
| **(b) Bloc 07d à la place de S4c à S6b** | Ne construit plus `60f25f5c`. Le deb est `17cc214b`, par la chaîne de la 07d | Les cinq éléments sont traités. Il faut mesurer à sec ce que le bloc 05 lit de la 06 (l. 53) | le plus fort : bascule, bloc remplacé, lecteurs du bloc 05 |
| **(c) Rejeu tel quel, puis la 07d à la main** | Le rejeu reconstruit `60f25f5c`, puis la chaîne de la 07d est rejouée étape par étape, avec ses accords | Rien n'est retiré. Pas de rejeu d'un seul trait pour le deb | faible à sec, élevé en accords et en heures après le rejeu |

Deux choix annexes :
- **La 09** (clé `lien`, politique `lien-signature`, `signes/**`) : l'intégrer au rejeu, ou la refaire à la main après,
  comme la 07d l'a fait le 26/11. Dans l'option (b), le bloc 07d la contient déjà (R7).
- **L'export Hubble**, posé à la main le 20/11 et perdu au rejeu du 23/11 : l'intégrer, ou le laisser perdu. La session
  ne l'intègre pas sans accord.

## Estimation (règle du 2×)

Estimée pour l'option (b), la plus coûteuse. L'option (a) coûte environ 2 h de moins à sec.

| Poste | Contenu | Estimation |
|---|---|---|
| Préparation à sec | Relecture de l'inventaire, bascule de `poc/packaging`, bloc 07d, lecteurs du bloc 05, `taches.yml`, `g7-etat.sh`, bancs à sec, prédictions | 6 h |
| Rejeu | Un seul trait. Repère du 23/11 : environ 10 300 s de rejeu effectif en deux passages, par calcul ; la durée d'un seul trait n'est écrite nulle part. Plus le bloc 07d | 4 h |
| Après | Clés publiques, VEX re-signés, KPI, VSA (24 h après le build, `sc-replay` à redémarrer sur accord) | 3 h |
| **Total** | | **13 h** (seuil 26 h) |

L'attente du propriétaire et les attentes imposées (fenêtre de 24 h de la VSA, fenêtre 09:00-12:59 UTC de S6a) ne comptent
pas.
