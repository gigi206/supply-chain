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
