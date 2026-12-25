# closure : publier un deb et un rpm avec sa fermeture, puis les juger

Ouvert le 2026-12-25T20:46:20Z, VM éteintes. Suite de [cadrage-suite.md](cadrage-suite.md). Accord du propriétaire, le 25/12 : « 1 », en réponse à « Signer et jouer » : signer les deux pipelines avec la clé des tâches, publier leurs bundles, allumer les VM en accord avec la session de la brique 16, desceller OpenBao, jouer un run deb et un run rpm, les juger depuis l'hôte avec une copie de la liste.

**Hors de cet accord** : modifier la liste revue en service, un déclencheur, la branche principale ; pousser.

## Déroulé

1. `signature_suite.sh repetition`, puis `signer` : écrit `suite/*.signee.yaml`. Les deux fichiers et leurs bundles prévus sont ensuite épinglés dans `publication_cluster.sh`.
2. Allumage, puis `releve` et `admission` (lecture seule), `reprise` (OpenBao, TSA, Chains), `pousser` (tag neuf `closure` dans `tekton/pipelines/sample-app-deb` et `-rpm`).
3. `essai` : un run deb, puis un run rpm. Le run deb est tiré du TriggerTemplate **en service**, seuls le bundle et le nom changent. Le rpm n'a pas de déclencheur : même forme, 2 Gio, comme en brique 05.
4. `porte` : `ec validate image`, la commande et la politique du Job de la porte, lues dans la ConfigMap en service. L'hôte ne résout pas `sc-stockage.poc.test` : `/etc/hosts` est monté dans un espace de noms privé, sans `sudo`.
5. `loki`, `retirer` (les deux runs et leurs volumes, une fois archivés et signés), extinction.

**Ce qui reste dans Zot** : deux bundles, deux dépôts d'essai avec leurs signatures et attestations, leurs horodatages.

## Prédictions

| N° | Prédiction | Démentie par |
|---|---|---|
| **PB-1** | Les pipelines signées ne diffèrent de `suite/*.closure.yaml` que par la signature. Bundles publiés aux digests calculés d'avance ; tags existants inchangés | un autre digest, un tag déplacé |
| **PB-2** | Deux runs réussis, signatures vérifiées par Tekton. Publiés : deb `17cc214b…` et rpm `07b7bd6f…`, les digests en service, dans `builds/essai-closure-deb` et `-rpm` | un échec, un autre digest |
| **PB-3** | Pour chacun : une signature d'image, deux énoncés de provenance signés par Chains (PipelineRun, TaskRun `publier`), deux horodatages. L'énoncé du PipelineRun cite la fermeture `7959d4bb…` et pas celle de Hermeto | un manque, une autre fermeture |
| **PB-4** | `ec validate image`, liste corrigée : aucun refus, en deb et en rpm, `trusted_task` comprise. Liste en service : le deb est refusé sur `porte.fermeture_plateforme` seul ; le rpm n'est **pas** refusé, car la règle ne connaît pas `preparer-rpm` (dette de la brique 05) | un autre code |
| **PB-5** | Témoins : le deb et le rpm en service ont le même verdict avant et après, avec les deux listes (aucun refus), et le même nombre d'enveloppes | un écart |
| **PB-6** | La liste revue en service et les déclencheurs sont inchangés à la fin | un écart |

**Limites connues d'avance** : ce n'est que le contrôle `ec` de la porte. Les contrôles d'horodatage, de VSA et de scan ne sont pas joués, et une VSA n'existerait pas pour ces dépôts. Un passage par format, un seul projet. Un verdict « aucun refus » sur le rpm ne dit rien de sa fermeture.
