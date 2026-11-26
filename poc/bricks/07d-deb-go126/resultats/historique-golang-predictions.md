# Historique de golang-1.26 et chemin du go, prédictions (2026-11-26T14:10:06Z)

Lectures publiques et anonymes, sans accord nommé, comme le relevé de santé : API machine de snapshot.debian.org
(`/mr/package/golang-1.26/`, une requête par version) et fichiers texte du paquet source sur sources.debian.org. Aucun
`.deb`. Script : [historique-golang.sh](../historique-golang.sh). Un passage.

| N° | Mesure | Prédiction |
|---|---|---|
| H1 | versions de backports (`~bpo`) | non tranché ; au moins 3 (1.26.5, 1.26.8 et 1.26.11 vus dans la liste de sources.debian.org) |
| H2 | versions de Go 1.26 jamais envoyées dans backports | non tranché ; au moins 1.26.9 et 1.26.10 |
| H3 | délai unstable -> backports pour 1.26.11 | 3 jours (10/11 -> 13/11 dans le changelog), à ±1 jour près (heure d'apparition dans snapshot) |
| H4 | chemin du go | `/usr/lib/go-1.26/bin/go`, lu dans `golang-1.26-go.links` ou `.install` |

Critère : H1 à H3 donnent la cadence réelle de backports. Si snapshot ne répond pas, la cadence est écrite « non établie ».

## Résultat (note de 2026-11-26T14:10:58Z)

Passage unique : [journal](historique-golang.log), 14:10:11Z, dépôt `590a45bf`, 0 KO, 29 versions connues de snapshot.
Lecture ciblée de H4 ensuite ([journal](historique-golang-h4.log), 14:10:29Z) : le premier passage cherchait
`golang-1.26-go.*`, le paquet nomme ses fichiers `golang-X.Y-go.*` (substitués par `rules`) ; faute du filtre du script.

| N° | Mesuré |
|---|---|
| H1 | tenu : **9 versions** dans backports (1.26.3-1, 1.26.3-2, 1.26.4, 1.26.5, 1.26.7, 1.26.8, 1.26.9, 1.26.10, 1.26.11) |
| H2 | **réfuté** : 1.26.9 et 1.26.10 sont dans backports. Jamais envoyées : 1.26.0 à 1.26.2 (et les rc), avant le premier envoi de mai, puis **1.26.6 seule**, remplacée 4 jours plus tard par 1.26.7 |
| H3 | tenu : 1.26.11 vue dans unstable le 11/11 02:36Z, dans backports le 13/11 20:35Z, 2 jours |
| H4 | tenu par lecture : `rules` fixe `GOROOT_FINAL := /usr/lib/go-$(GOVER)` et `golang-X.Y-go.install` installe `bin` sous `usr/lib/go-X.Y/`. Que le binaire s'appelle `bin/go` est déduit (arbre amont), non lu |

Délai unstable -> backports depuis mai : 10, 3, 2, 4, 6, 8, 3 et 2 jours (médiane 3,5 j).

**Correction** : « Go 1.26 reçu par paliers, 3 versions sur au moins 12 » (note de 14:06:51Z, README, docs/03, message de
`f744887f`) est **faux**. Depuis mai, backports reçoit chaque version mineure de Go 1.26 sauf une, en 2 à 10 jours.

Verdict proposé, revu selon le critère : **À surveiller**. Activité et cadence tenues ; restent 2 signataires distincts
sur 6 mois (3 sur 12 : bus factor faible, règle du doc 04) et un suivi de sécurité de trixie-backports absent du
security-tracker. Plan de sortie : `golang-1.24` de trixie (avec `GO-2026-6859` en réserve) ou Go amont. Prix de Go amont
**non mesuré** : l'axe 1 de la 13a (`Static-Built-Using`) lit un paquet source Debian (`dpkg-query` sur `golang-*-src`).

Heures : 14:10:06Z à 14:10:58Z.
