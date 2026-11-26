# Étape 1 bis de la 07d : sonde à `20261121T080000Z`, prédictions (2026-11-26T14:00:20Z)

Écrites avant tout lancement. Le passage attend un nouvel accord de téléchargement : l'accord « J'autorise » nommait
les 7 fichiers de l'instantané du 26/11.

## Méthode

Même script, [index-instantane.sh](../index-instantane.sh), paramétré :
`SNAP2=20261121T080000Z CLES_DE=~/.cache/supply-chain-poc/07d/index-20261126T000000Z INRELEASE_ATTENDU=0584fba3…`
(valeur entière dans la commande). Téléchargés à snapshot.debian.org : InRelease et `Packages.xz` de trixie et de
trixie-backports, soit 4 fichiers, aucun `.deb`. Le trousseau vérifié le 26/11 est repris, et ses empreintes recomparées.
Instantané choisi : le 21/11 à 08:00Z, avant la date de l'InRelease 13.8 (09:15:44Z). Les passages de snapshot entre ces
deux heures ne sont pas connus : c'est une marge, pas une mesure.

## Prédictions

| N° | Mesure | Prédiction |
|---|---|---|
| S1 | trousseau, signatures, index | comme I1 à I4 |
| S2 | sha256 de l'InRelease de trixie | `0584fba3…` (13.7), **c'est le test** |
| S3 | verrou | 162 lignes sur 162 à l'identique |
| S4 | `golang-1.26-go` et `golang-1.26-src` 1.26.11-1~bpo13+1 | **non tranché** : présents avec les sha256 relevés le 26/11 (`28d26a25…`, `0d416037…`), ou absents |

## Critère

- S2, S3 et S4 tenues (paquets présents, mêmes sha256) : **voie (ii)** à `20261121T080000Z`, tâche `prefetch-deb`
  intacte ; `INRELEASE` inchangé si S2 tient.
- S4 non tenue (paquets absents ou autres sha256) : le choix (i) ou (iii) est posé, sans autre sonde.
- S2 non tenue : l'instantané a déjà la 13.8 ; noté, pas d'autre sonde sans accord.

## Résultat (note de 2026-11-26T14:05:00Z)

Passage unique sur le second accord « J'autorise » du propriétaire : [journal](index-sonde.log), 14:04:34Z à 14:04:37Z,
dépôt `7970a8ce`, **11 cas, 0 écart**, code 0. Téléchargés : 2 InRelease, 2 `Packages.xz` (9 678 380 et 311 412 octets),
aucun `.deb` ; trousseau repris du 26/11, empreintes recomparées.

| N° | Mesuré |
|---|---|
| S1 | tenu : empreintes, 3 signataires pour trixie, 2 pour backports (clés d'archive), index conformes |
| S2 | **tenu** : InRelease de trixie `0584fba3…`, version 13.7, daté du 12/09/2026 07:55:41 UTC, celui du verrou |
| S3 | **tenu** : 162 lignes sur 162 à l'identique |
| S4 | **tenu** : `golang-1.26-go` et `golang-1.26-src` 1.26.11-1~bpo13+1 présents, sha256 `28d26a25…` et `0d416037…`, tailles 20 287 060 et 23 511 008 octets, comme le 26/11 ; InRelease de backports `b62d9171`, daté du 21/11/2026 02:10:46 UTC |

Conclusion selon le critère : **voie (ii) à `20261121T080000Z`**. La tâche `prefetch-deb` reste intacte et `INRELEASE`
ne change pas (`0584fba3`) ; seul `INSTANTANE` change dans les pipelines, avec la liste.

Limites :
- `prefetch-deb` ne lit que l'index de trixie. Les deux lignes Go viennent de l'index de **backports**, vérifié ici sur
  l'hôte (signature, puis sha256) : leur provenance repose sur cette vérification, comme celle du reste du verrou sur S1.
  L'InRelease de backports n'entre pas dans la fermeture.
- La date d'arrivée de 1.26.11-1~bpo13+1 dans backports n'est pas connue ; seule sa présence à 08:00Z le 21/11 est mesurée.

Heures : 14:00:20Z à 14:05:00Z (accord, passage, note).
