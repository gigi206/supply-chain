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
