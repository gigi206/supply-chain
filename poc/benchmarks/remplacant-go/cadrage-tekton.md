# closure dans Tekton : deux bundles, une pipeline, un PipelineRun d'essai

Écrit avant le banc et toute mesure. **À sec** : hôte seul, VM éteintes. Rien dans le vrai Zot, rien dans le cluster, rien dans la liste revue.

## Ce qui manque

`prefetch-gomod` (closure) et `publier-fermeture` version 3 sont signées et essayées en pods simples. Tekton ne les a jamais jouées. Il faut trois choses :
1. **les deux bundles dans Zot** : un bundle seul ne fait rien tourner ;
2. **une pipeline signée** qui cite ces deux bundles par digest. Celle du 27/11 (`prefetch-sample-app.sans-hermeto`) cite d'autres tâches et ne passe pas `paquets`, que la tâche de closure exige. Le bon gabarit est celui de la brique 06, [prefetch-sources-sample-app.yaml](../../bricks/06-deb-sbuild/fermetures/prefetch-sources-sample-app.yaml) : même demande que l'essai en pod, `gomod` et `npm web` ;
3. **un PipelineRun d'essai**, qui publie dans `builds/fermetures/essai`.

Les digests des deux bundles se calculent depuis les fichiers signés : la pipeline se prépare donc avant toute écriture dans Zot, et **un seul allumage** suffit pour les trois.

## Ordre et accords

| Étape | Où | Accord |
|---|---|---|
| Répétition : pipeline rendue et signée par clé jetable, trois bundles dans un Zot jetable | hôte | non |
| Signature de la pipeline par la clé des tâches | hôte | **oui** |
| Relevé, poussée des trois bundles, PipelineRun d'essai | cluster et Zot, écriture définitive | **oui** |
| Liste revue | porte | **oui, à part** : elle admet la tâche pour toute fermeture |

## Prédictions de la répétition ([tekton_closure.sh](banc/tekton_closure.sh))

| N° | Prédiction | Démentie par |
|---|---|---|
| **TK-1** | Bundles refaits depuis les fichiers signés, `SOURCE_DATE_EPOCH` retirée : `fc02f34e…` et `0765bf98…`, comme annoncé à la signature ; témoins en service `170bef53…`, `7fa92ad3…` et pipeline `d3534358…` ; un autre digest sous `TZ=UTC` | un autre digest |
| **TK-2** | Gabarit rendu aux valeurs du service et signé par une clé jetable : égal, hors signature, à la pipeline en service gardée sur l'hôte | un écart |
| **TK-3** | Pipeline de closure : face à celle du service, **trois valeurs** changent et rien d'autre (bundle de prefetch, bundle de publication, dépôt) | une quatrième |
| **TK-4** | Signée par la clé a : acceptée par a, refusée par b et par la clé des tâches ; mêmes octets hors signature sous a et b | un écart |
| **TK-5** | Digest d'une tâche changé, demande `paquets` changée, dépôt changé, tâche `publier` retirée : quatre fois refusée | une seule acceptée |
| **TK-6** | Paramètres : ceux que passe la pipeline sont ceux que déclare chaque tâche, ni plus ni moins ; résultats et workspaces lus existent dans les tâches | un manque |
| **TK-7** | La pipeline relue dans le Zot jetable est le fichier signé, sa signature acceptée ; deux poussées, même digest | un écart |
| **TK-8** | Garde de poussée : tag occupé, digest déjà présent, refusés ; le tag occupé ne bouge pas | un tag déplacé |

**Non couvert à sec** : admission par le serveur, résolution des bundles, vérification par Tekton (`TrustedResourcesVerified`), Chains, horodatage. C'est l'objet de l'essai dans le cluster.
