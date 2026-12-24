# publier-fermeture pour closure : la version 2 déjà signée suffit-elle ? (cadrage, 2026-12-24T09:05:26Z)

Écrit **avant** le banc et toute mesure. À sec, sur l'hôte : ni cluster, ni vrai Zot, ni liste revue, ni signature.

## Ce qui a changé

Ce dossier disait jusqu'ici qu'il fallait une variante de `publier-fermeture`, un second pod et une signature. C'était écrit sans avoir relu [`publier-fermeture.v2.signee.yaml`](../fermetures/tache/publier-fermeture.v2.signee.yaml),
faite le 26/11 pour `fermer.py` (décision du propriétaire « A : couche »).

**Relevé**
- La version 2 est acceptée par `taches.pub`. Tekton l'a vérifiée et lancée le 27/11 (PipelineRun `sans-hermeto-prefetch-1`, README des fermetures).
- Elle publie **tous** les fichiers de la fermeture ; la version 1, en service, écarte le seul `bom.json`.
- Son bundle `da8ba68a…` n'est **pas** dans la liste revue de la branche principale (seule `7fa92ad3…` y est). Sa présence dans Zot depuis le rejeu de zéro du 01/12 n'a pas été relue.
- La lister, c'est l'admettre pour **toute** fermeture, deb et rpm compris (erratum du README des fermetures).
- Elle ne lit pas `closure.json` : elle n'a **aucune garde** contre une fermeture avec des refus. Le tri des avis demande cette garde.

## Prédictions

| N° | Prédiction | Démentie par |
|---|---|---|
| **PF-1** | La sortie de closure rejouée sur l'hôte a les trois empreintes du pod du 23/12 (`bom.json` `c5067113…`, `bom.spdx.json` `1270c99a…`, `closure.json` `7fcd4ed9…`) | une empreinte différente |
| **PF-2** | Le script de la version 2, pris dans le fichier signé, publie 7 couches dans un Zot jetable ; deux passages, même digest ; arbre relu par `oras pull` égal à l'octet. La version 1 en publie 6 : tout sauf `bom.json` | un digest, une couche ou un octet d'écart |
| **PF-3** | Aucun chemin sous `deps/gomod` ou `deps/npm` des sorties de closure gardées sur l'hôte ne contient d'espace, de « : » ni de `*?[`, que le script ne supporterait pas. Témoin : un nom avec espace fait échouer la publication, il n'est pas perdu en silence | un tel chemin ; un témoin publié |
| **PF-4** | Les assemblages signés de `preparer-deb` et `preparer-rpm`, sans réseau, donnent avec l'arbre relu les mêmes entrées, à l'octet, qu'avec la fermeture de Hermeto ; la compilation de la voie image (`construire-image`) donne le même binaire | un échec, un octet d'écart |
| **PF-5** | Une fermeture avec un refus (`go.sum` modifié, closure en code 2) est **publiée** par la version 2, code 0 : c'est ce que la garde couvrirait | un refus de la version 2 |
| **PF-6** | Une garde d'une ligne, avec le `grep` de busybox et sans changer d'image, refuse cette fermeture et laisse passer la saine | l'inverse |
| **PF-7** | Pour une fermeture **sans** `bom.json` (forme des sorties deb et rpm), les versions 1 et 2 publient le même digest | deux digests |
| **PF-8** | Le contrôle de `s4b.sh`:304 (« 8 6 1 ») échouerait avec closure : « 7 3 1 ». C'est un banc de la brique 06, pas un service | un autre compte |

**Portée du risque de PF-5** : dans la pipeline, une étape de prefetch qui sort en code 2 arrête le run avant `publier-fermeture`. La garde serait une seconde barrière, pas la première.

**Ce que ce banc ne montrera pas** : Tekton, la porte, Chains, le vrai Zot, l'image `outils-horodatage` elle-même (remplacée par le même busybox que le banc du 26/11 et l'oras de mise), et l'image `outils-prefetch` des assemblages (remplacée par celle de closure).

## Verdicts (2026-12-24T09:07:27Z)

**PF-1 à PF-8 tenues.** Banc : [banc/publier_fermeture.sh](banc/publier_fermeture.sh) et [.py](banc/publier_fermeture.py) ; journal : [resultats/publier-fermeture-1.txt](resultats/publier-fermeture-1.txt), 19 contrôles et 12 dans la partie publication, 0 écart.

| N° | Mesuré |
|---|---|
| PF-1 | Les trois empreintes du pod du 23/12 sont retrouvées |
| PF-2 | Version 2 : 7 couches, `7959d4bb…` deux fois, arbre relu égal à l'octet. Version 1 : 6 couches, **sans** `bom.json` mais **avec** `bom.spdx.json` et `closure.json` |
| PF-3 | 0 chemin gênant sur 644 (23 sorties gardées) ; le motif reconnaît ses 7 témoins ; un nom avec espace fait échouer la publication |
| PF-4 | Entrées égales à celles de Hermeto : deb 47 fichiers, rpm 43 ; binaire de la voie image identique (`8fa4934e…`) |
| PF-5 | La version 2 publie la fermeture refusée, code 0 |
| PF-6 | La garde d'une ligne refuse la fermeture refusée, et ne change pas le digest de la saine |
| PF-7 | Sans `bom.json`, versions 1, 2 et brouillon : même digest. La version 2 journalise seulement « can't open bom.json » |
| PF-8 | « 7 3 1 » |

**Lu** : closure rend le code 2 dès qu'un refus existe (`cmd/closure/fetch.go:201`) ; `prefetch-gomod` l'appelle sous `set -eu` ; les pipelines lancent la publication après elle (`runAfter: [prefetch]`), sans `onError`. Un refus arrête donc le run avant la publication.
La garde ne servirait que si cette première barrière cédait. L'arrêt du run par Tekton après un code 2 est déduit de cette lecture, non mesuré avec closure.

**Conséquence** : la version 2 convient à closure **sans signature de plus, mais pas sans geste** : son bundle `da8ba68a…` est à relire ou à republier dans Zot (il se refait au même digest, mesuré dans un Zot jetable avec `TZ=Europe/Paris`), puis à inscrire dans la liste revue,
ce qui l'admet pour toute fermeture. Chacun demande un accord. Une version 3 passerait par les mêmes gestes, plus un pod d'essai et une signature. Dans les deux cas, `prefetch-gomod` signée le 24/12 ne change pas. Restent deux choix du propriétaire.
1. **La garde** : le tri validé dit que `publier-fermeture` « devra » refuser une liste `refused` non vide. Prendre la version 2 telle quelle, c'est y renoncer ; l'ajouter, c'est une version 3, avec son pod d'essai et sa signature.
2. **« A : couche »** portait sur le `bom.json` de `fermer.py`. Pour closure, trois fichiers seraient publiés : `bom.json`, `bom.spdx.json`, `closure.json`.

**Précisions sur PF-4** : la voie image est la commande `go build` de `construire-image` jouée avec le Go de l'image de closure, sans BuildKit ni l'image de build ; elle est comparée à elle-même, pas à l'image en service. Les pas `entrees` des `preparer-*` sont lus, pas joués ;
aucun de leurs contrôles ne porte sur la racine de la fermeture applicative.

**Écart à corriger à la mise en service** : `s4b.sh`:304 et la ligne suivante (fichiers gomod égaux à ceux de F2) sont écrits pour Hermeto.
