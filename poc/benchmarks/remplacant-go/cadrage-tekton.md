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

## Répétition jouée (2026-12-25, 11:09:55Z à 11:10:13Z)

**TK-1 à TK-8 tenues**, 53 contrôles, 0 écart au dernier passage. Journal des trois passages : [tekton-repetition.txt](resultats/tekton-repetition.txt).
- **Premier passage, 2 écarts, tous deux dans le banc** : le témoin de TK-2 portait le dépôt `sample-app-deb` au lieu de `sample-app-sources` ; un test coupait « écart » au milieu d'un caractère accentué. Le rendu de la pipeline de closure n'a pas changé entre les passages (`2f1d13d7…`).
- **Digests des deux tâches** refaits depuis les fichiers commités, `SOURCE_DATE_EPOCH` retirée : conformes à ceux annoncés à la signature.
- **Trois valeurs changent** face à la pipeline en service : bundle de `prefetch-gomod`, bundle de `publier-fermeture`, dépôt (`builds/fermetures/essai`).

**Objet de l'accord de signature** : rendu `2f1d13d74276b0a887c2a81cec281c647c687310fa0ae6b9aa03b0334e622d98` ; signée, hors ligne de signature, `6c9471bd3feeecbc5a39c76bd625f2d76eafc7642f57498b9e349bc6d78f91d8`. `signer` les exige et s'arrête sans `ACCORD`.
**À savoir** : la pipeline signée porte le même nom que celle du service, `prefetch-sources-sample-app`. Elle ne la remplace pas : un PipelineRun cite un bundle par digest. Le tag prévu est neuf, `closure`.

**Dû ensuite, à sec** : les modes du cluster (relevé, poussée des trois bundles, PipelineRun d'essai), écrits après la signature, car le digest du bundle de la pipeline en dépend.

## Signature réelle (2026-12-25, 12:19:05Z à 12:19:08Z)

Sur accord du propriétaire (« 1 », Signer la pipeline). 53 contrôles, 0 écart ; journal : [tekton-signature-reelle.txt](resultats/tekton-signature-reelle.txt). Relue à part à 12:19:12Z avec `taches.pub` : acceptée.
- **Fichier signé** : [prefetch-sources-sample-app.closure.signee.yaml](pod/prefetch-sources-sample-app.closure.signee.yaml), sha256 `fa76a56c2f20e5b379153851d56819d4e4d9a408e07b8292cb4b2be93d4558eb`.
- **Digest prévu de son bundle** : `sha256:b55e2ccad50f0af65f5785b0e9f87add3f55043b4388eee83ead79dff0a7e98c` (deux poussées au Zot jetable, même digest).
- Rien dans le vrai Zot, rien dans le cluster, VM éteintes. La pipeline en service n'est pas touchée.
