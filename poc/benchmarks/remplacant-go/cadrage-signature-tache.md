# Signature de la tâche prefetch-gomod par closure : cadrage (2026-12-23T23:39:26Z)

## Ce qu'on signe

**La tâche, pas l'image.** Dans cette plateforme, aucune image d'outils n'est signée (README de la 08, l. 487, 1746 et 1809). La confiance passe par la tâche Tekton signée, qui épingle l'image par son digest, puis par son bundle inscrit dans la
liste revue de la porte. « Signer l'image », écrit jusqu'ici dans ce dossier, veut donc dire : signer `prefetch-gomod`, qui épingle `92150d07…`.

Condition remplie : tri des avis validé par le propriétaire ([cadrage-tri-avis.md](cadrage-tri-avis.md)) et pod d'essai réussi ([cadrage-pod-closure.md](cadrage-pod-closure.md)).

## Un seul geste à l'accord

`tkn task sign` sur l'hôte, avec la clé des tâches, et le fichier signé versionné sous `pod/`. **Hors de cet accord** : bundle dans Zot, liste revue, cluster, mise en service. Hermeto reste en service (ADR 0009).

## Relevé avant la répétition

- La porte (`porte.rego`, `_prefetch` et `_forme`) ne demande à cette tâche que son nom et le résultat `CHAINS-GIT_URL`. Elle ne regarde pas l'image.
- `preparer-deb` et `preparer-rpm` ne lisent de la fermeture que `deps/gomod` et `deps/npm`.

## Prédictions, avant la répétition (clés jetables, ni cluster ni Zot réel)

| N° | Prédiction |
|---|---|
| **S-1** | Les deux `prefetch-gomod` en service sont acceptées par la clé publique des tâches, et refusées par une clé jetable |
| **S-2** | La tâche signée par la clé jetable a est acceptée par a, refusée par b et par la clé des tâches ; hors ligne de signature, elle est la même sous a et b |
| **S-3** | Un caractère changé dans le digest de l'image ou dans le script : signature refusée |
| **S-4** | Script, image, variables, montages et contexte de sécurité égaux à ceux du pod joué le 23/12 (`script-0` : `ea4bdd85…`) |
| **S-5** | Dans un Zot jetable, les bundles des deux versions en service retrouvent leur digest de la liste revue (`5e7e5662…`, `170bef53…`) |
