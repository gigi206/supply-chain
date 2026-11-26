# Étape 3 : archive Go amont sous `entrees/builders/go`, prédictions (2026-11-26T16:10:10Z)

Script : [entree-go.sh](../entree-go.sh), forme de `s4c.sh` (06). Dépôt `entrees/builders/go`, tag `go1.26.11`, type
d'artefact `application/vnd.supply-chain.go-archive.v1`, date fixe. Étape `local` sans accord (hôte seul) ; étape `publier`
= **écriture dans le vrai Zot, accord nommé**, définitive (pas de droit de suppression).

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| E1 | local | archive `9849f4e0…` ; VALIDSIG `0E225917…C264648F` | tenus |
| E2 | local | deux layouts, même digest ; une couche, digest = `sha256:9849f4e0…` (fichier poussé tel quel), type `…go-archive.v1.tar+gzip` | tenus ; digest du manifeste non tranché (il devient la prédiction de `publier`) |
| E3 | publier | deux poussées, même digest, égal au digest local ; archive tirée par digest égale | tenus |
