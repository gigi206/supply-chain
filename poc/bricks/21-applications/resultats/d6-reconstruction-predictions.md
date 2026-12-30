# Étape D : caddy reconstruit depuis sa déclaration, prédictions

Écrit le 2026-12-30T13:31:01Z, avant tout lancement. Accord : « Oui », verbatim, 2026-12-30T13:28:55Z, sur la question « Faut-il reconstruire caddy depuis sa déclaration ? ». Il couvre l'adaptation du lanceur, son contrôle sur l'hôte et l'enregistrement local. **Il ne couvre pas** les VM ni la construction, qui se demandent à part.

## Ce qui change dans [`caddy-plateforme.sh`](../caddy-plateforme.sh)

- L'étape `construire` lit le dépôt, le commit et la recette dans la déclaration enregistrée, par `applications.py`. Sans déclaration valable, rien n'est lancé.
- Elle refuse si la tâche de construction de la pipeline signée n'est pas la recette déclarée, ou si le bundle publié n'est pas celui du fichier signé.
- L'image de build attendue vient de la pipeline signée, et non plus de `construction.sh`, qui passera à Go 1.26.12.
- **Défaut corrigé** : l'attente des attestations s'arrêtait à deux. Pour une seconde construction de la même image, celles de la première auraient suffi. Elle attend maintenant deux de plus, et vérifie que la provenance de `c2-caddy-1` est toujours en place (le mode `dsse` peut en perdre, brique 08).
- Nouvelle étape `construire-sec` : ce que `construire` lancerait, sans rien créer.

## Banc sur l'hôte

Script : [`caddy-lanceur-banc.sh`](../caddy-lanceur-banc.sh), dans un clone jetable.

| Id | Cas | Prédiction |
|---|---|---|
| W-1 | déclaration en vigueur | rendu ; même PipelineRun que `c2-caddy-1`, au nom près |
| W-2 | dépôt et commit du lanceur altérés | sans effet : même PipelineRun |
| W-3 | déclaration modifiée, non enregistrée | refus, rien de rendu |
| W-4 | autre commit déclaré et enregistré | c'est ce commit qui serait construit |
| W-5 | recette de `sample-app` déclarée | refus : la pipeline n'emploie pas cette tâche |
| W-6 | aucune déclaration | refus |
| W-7 | valeurs gardées de l'étape C | inchangées |
| W-8 | bloc propre à une seconde construction, extrait du lanceur, joué sur les provenances du 29/12 | provenance de `c2-caddy-1` retrouvée ; début postérieur à la déclaration : faux |
| W-9 | images attendues | build `8c11e856` dans la provenance et la pipeline ; même BuildKit que `sample-app` |

**Bilan prédit** : 10 contrôles conformes, puis 14 avec W-8 et W-9 (ajoutés à la demande du conseiller, avant le passage 3). Confiance moyenne : le script du banc est neuf.

**Résultats** : [passage 1](caddy-lanceur-banc.log) (2026-12-30T13:31:06Z, lanceur `7cf10898`), 10 sur 10 ; [passage 2](caddy-lanceur-banc-passage2.log) (2026-12-30T13:31:33Z, lanceur `f67e113d`, avec le contrôle de chronologie), 10 sur 10.

**Limite** : le banc prouve ce qui serait lancé. L'attente des attestations, les lectures de Zot et du cluster ne sont pas jouées.

## Construction dans la plateforme (à demander)

| Id | Mesure | Prédiction |
|---|---|---|
| X-1 | `c2-caddy-2` | réussi, construction sous Kata |
| X-2 | image | `df740531`, la même |
| X-3 | attestations de l'image | 4 au lieu de 2 ; celle de `c2-caddy-1` toujours en place |
| X-4 | provenance de `c2-caddy-2` | source, commit, tâches, pipeline et image de build comme déclarés ; fin postérieure à la déclaration |
| X-5 | horodatages | 4 |

**Ce que cela prouvera, et ne prouvera pas** : le lancement part de la déclaration, enregistrée avant. Mais la provenance ne cite pas la déclaration, et rien dans la plateforme n'empêche de lancer la pipeline autrement. La porte compare ensuite l'image à la source déclarée.

**Si l'image diffère** : arrêt. La VSA du rejeu de `c2-caddy-1` ne la couvrirait pas.
