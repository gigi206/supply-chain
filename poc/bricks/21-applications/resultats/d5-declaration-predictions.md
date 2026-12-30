# Étape D : déclaration de caddy mise en vigueur, prédictions

Écrit le 2026-12-30T12:54:53Z, avant l'application. Accord : « Oui », verbatim, 2026-12-30T12:54:11Z, sur la question « Je mets en vigueur la déclaration de caddy dans le dépôt ? ». Il couvre la copie du fichier, son contrôle et un enregistrement local ; ni la poussée, ni le cluster, ni les VM. Script : [`caddy-declaration.sh`](../caddy-declaration.sh).

| Id | Mesure | Prédiction |
|---|---|---|
| V-1 | copie d'[`exemples/caddy.json`](../exemples/caddy.json) | exacte |
| V-2 | avant l'enregistrement | refusée |
| V-3 | après l'enregistrement | 1 déclaration conforme |
| V-4 | source et recette rendues | dépôt `workspace/caddy`, commit `0d98caea` ; `37f0d395` |
| V-5 | provenance signée de la construction du 29/12 | image `df740531` ; même source et même tâche que la déclaration |

**Résultat** : [3 sur 3](caddy-declaration-appliquer.log) (2026-12-30T12:54:58Z), puis [7 sur 7](caddy-declaration-apres.log) (2026-12-30T12:55:04Z). Bilan prédit tenu.

**Bilan prédit** : 3 contrôles, puis 7. Confiance haute : V-3 et V-4 ont tenu dans une copie du dépôt, et la provenance a été lue pour écrire V-5.

**Limites** : la signature de la provenance n'est pas revérifiée ici (elle l'a été à l'étape C et dans la VM de rejeu). Le contrôle ne prouve pas l'accord du propriétaire : un commit local suffit. L'accord est donc cité ici, dans le commit et au README.

**Ce que cela ne tranche pas** : caddy a été construit le 29/12, avant cette déclaration. Le propriétaire dira, avant le rejeu compté, si cela suffit au seuil ou s'il faut reconstruire.

## Prix d'une reconstruction depuis la déclaration (lu le 2026-12-30T12:57:00Z, rien lancé)

- **La porte lie la VSA à l'image, pas à une construction** : [`vsa.sh`](../../08-trust-plane/politique/porte/vsa.sh) compare le digest du sujet, le `verifier.id` et `PASSED`. Ni l'invocation, ni les 24 h.
- **Le rejeu, lui, vise une provenance** : celle de `c2-caddy-1`, d'où partent les 24 h. Une seconde construction qui rend la même image `df740531` ajoute une provenance et laisse la première en place : le rejeu de `c2-caddy-1` resterait valable, sans nouveau délai. **Réserve** : la VSA citerait la première construction, pas celle faite depuis la déclaration.
- **Si l'image différait**, la VSA ne la couvrirait pas : arrêt, et nouveau délai de 24 h.
- **La porte jugerait les tâches de la provenance la plus récente**, et la source sur toutes ([constat de la brique 08](../../08-trust-plane/README.md)).
- **Le lanceur est à changer** : `caddy-plateforme.sh` porte le dépôt et le commit en dur. Il devrait les tirer d'`applications.py`, et refuser si la tâche de la pipeline n'est pas la recette déclarée. Aucune tâche ni pipeline à signer de nouveau.
- **Précédent** : deux PipelineRuns d'une même image, même digest (ADR 0007). Pas encore pour caddy.
- **Coût connu** : construction en 190 s le 29/12, plus les autres tâches. La place de `sc-build` (5 720 Mio libres le 29/12, avant construction) est à relire dans la VM.
