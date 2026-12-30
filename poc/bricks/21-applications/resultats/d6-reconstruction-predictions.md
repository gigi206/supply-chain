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

[Passage 3](caddy-lanceur-banc-passage3.log) (2026-12-30T13:33:36Z, même lanceur, W-8 et W-9 ajoutés), 14 sur 14.

**Limite** : le banc prouve ce qui serait lancé. L'attente des attestations, les lectures de Zot et du cluster ne sont pas jouées.

## Construction dans la plateforme (à demander)

| Id | Mesure | Prédiction |
|---|---|---|
| X-1 | `c2-caddy-2` | réussi, construction sous Kata |
| X-2 | image | `df740531`, la même |
| X-3 | attestations de l'image | 4 au lieu de 2 ; celle de `c2-caddy-1` toujours en place |
| X-4 | provenance de `c2-caddy-2` | source, commit, tâches, pipeline et image de build comme déclarés ; fin postérieure à la déclaration |
| X-5 | horodatages | au moins 4 (l'égalité exigée jusque-là n'était pas sûre : le deb en service a 10 bundles pour 8 attestations) |

**Résultats** (séance du 2026-12-30T16:32:09Z au 2026-12-30T16:48:44Z ; [journal de la construction](caddy-plateforme-construire-passage2.log)) :

| Id | Mesuré |
|---|---|
| X-1 | Tenu : `c2-caddy-2` réussi, construction sous Kata en 143 s |
| X-2 | Tenu : même image `df740531` |
| X-3 | Tenu : 4 attestations, aucune perdue ; celle de `c2-caddy-1` en place |
| X-4 | Tenu ; le début, et pas seulement la fin, est postérieur à l'enregistrement de la déclaration |
| X-5 | Tenu : 4 horodatages pour 4 attestations |

Place de `sc-build` : 5 311 Mio libres relus avant la construction, garde passée ; la valeur d'après n'a pas été relevée. La marge était de 206 Mio et un volume de plus est gardé : la garde arrêtera probablement la prochaine construction (estimation, pas une mesure). [Grafana](caddy-plateforme-grafana-caddy-passage2.log) : journaux, événements et audit présents. Un premier lancement de `reprise` a été arrêté par un contrôle faux de la ligne de commande (il cherchait « code 0 » dans un journal qui ne l'écrit pas), avant tout effet.

### Déroulé, si l'accord est donné

**Accord donné** : « Oui », verbatim, 2026-12-30T16:12:39Z, sur la question « Je lance maintenant cette séance de reconstruction de caddy ? », reprises après erreur comprises, sans libération de place. **D'abord en attente** : la session « closure » a annoncé juste après qu'elle allumait les trois VM pour un scan de `sample-app` ; la séance a commencé après son message d'extinction.

Chaque étape : `ACCORD='…' PASSAGE=N DISTRO=rke2 mise exec -- bash poc/bricks/21-applications/caddy-plateforme.sh <étape>`.

| Étape | Passage | Effet |
|---|---|---|
| `vm-demarrer` | 3 | trois VM allumées |
| `alloy` | 3 | Alloy relancé |
| `reprise` | 3 | OpenBao descellé ; pods de la TSA et de Chains recréés ; témoin ; un passage d'horodatage attendu |
| `construire` | **2** | PipelineRun `c2-caddy-2` ; arrêt avant création si `sc-build` manque de place |
| `grafana-caddy` | 2 | journaux, événements et audit lus dans Grafana |
| `vm-arreter` | 3 | arrêt des seules VM allumées par la séance |

- **Place de `sc-build`, contrainte la plus serrée** : le 29/12, 5 720 Mio libres pour 5 105 exigés (600 de besoin, 15 % de réserve). Le volume de `c2-caddy-1` est gardé depuis, et une autre session construit `sample-app` le 30/12. La garde relit la place et s'arrête avant de créer le PipelineRun ; **cet arrêt est possible** : la session « closure » annonce 5 323 Mio libres après sa construction du 30/12 (chiffre rapporté, non relu ici), pour 5105 exigés, soit 218 de marge. Libérer de la place demanderait un accord à part.
- **Valeurs gardées** : `construire` réécrit `pods-caddy` et `pr-caddy` ; seul `grafana-caddy` les lit. Le banc du rejeu ne lit que les empreintes prédites, inchangées.
- **Irréversible** : deux attestations s'ajoutent pour toujours à l'image `df740531`.
- **Rejeu et VSA de `c2-caddy-1`** : lus le 30/12, ils partent de la copie restée dans la VM et de son invocation. Ils ne relisent pas Zot ; deux attestations de plus n'y changent rien.
- **Ordre** : reconstruction, enregistrement des journaux, poussée, puis rejeu compté. La signature de la VSA exige qu'aucun commit ne suive la poussée.

**Ce que cela prouvera, et ne prouvera pas** : le lancement part de la déclaration, enregistrée avant. Mais la provenance ne cite pas la déclaration, et rien dans la plateforme n'empêche de lancer la pipeline autrement. La porte compare ensuite l'image à la source déclarée.

**Si l'image diffère** : arrêt. La VSA du rejeu de `c2-caddy-1` ne la couvrirait pas.
