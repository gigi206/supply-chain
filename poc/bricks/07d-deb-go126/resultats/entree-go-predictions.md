# Étape 3 : archive Go amont sous `entrees/builders/go`, prédictions (2026-11-26T16:10:10Z)

Script : [entree-go.sh](../entree-go.sh), forme de `s4c.sh` (06). Dépôt `entrees/builders/go`, tag `go1.26.11`, type
d'artefact `application/vnd.supply-chain.go-archive.v1`, date fixe. Étape `local` sans accord (hôte seul) ; étape `publier`
= **écriture dans le vrai Zot, accord nommé**, définitive (pas de droit de suppression).

| N° | Étape | Mesure | Prédiction |
|---|---|---|---|
| E1 | local | archive `9849f4e0…` ; VALIDSIG `0E225917…C264648F` | tenus |
| E2 | local | deux layouts, même digest ; une couche, digest = `sha256:9849f4e0…` (fichier poussé tel quel), type `…go-archive.v1.tar+gzip` | tenus ; digest du manifeste non tranché (il devient la prédiction de `publier`) |
| E3 | publier | deux poussées, même digest, égal au digest local ; archive tirée par digest égale | tenus |

## Résultat de l'étape local (note de 2026-11-26T16:10:31Z)

[Journal](entree-go-local.log), 16:10:12Z, dépôt `21cae8d0`, code 0. **E1 et E2 tenues** : archive `9849f4e0…`, VALIDSIG
`0E225917…C264648F` ; deux layouts locaux au même digest **`sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399`**
(prédiction de `publier`) ; une couche, digest `sha256:9849f4e0…` (le sha256 de go.dev), type `…go-archive.v1.tar+gzip`,
titre `go1.26.11.linux-amd64.tar.gz`. Droits lus dans la configuration versionnée de Zot (`stockage/zot.json`) :
`entrees/**` relève de `**`, où `poc-ecriture` lit, crée et met à jour (comme `packaging-deb`). L'étape `publier` attend
l'accord nommé.

## Résultat de l'étape publier (note de 2026-11-26T16:11:17Z)

Accord du propriétaire, verbatim, sur « J'autorise l'écriture de l'archive Go dans Zot (entrees/builders/go) ? » :
« J'autorise ». [Journal](entree-go-publier.log), 16:10:53Z, dépôt `78552b24`, code 0. **E3 tenue** : deux poussées au même
digest, égal au digest local ; archive tirée par digest égale à l'originale (`9849f4e0…`) ; copie d'authentification effacée.
**`GO_ARCHIVE=sc-stockage.poc.test:5000/entrees/builders/go@sha256:2dfbca42f64fea2f5bcb89f0b420e4bbdd53ef17b40d5345b74f449ea4756399`**
(définitif). Suite : étape 4 (`construire-builder` modifiée, pod d'essai, signature).
