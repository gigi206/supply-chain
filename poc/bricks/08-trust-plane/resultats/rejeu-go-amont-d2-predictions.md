# Rejeu de zéro « go-amont », D2 : retrait de 746c2e11 et 3726ff0b de la liste revue, banc à sec, prédictions (2026-12-01T11:52:52Z)

À sec, avant de soumettre D2 au propriétaire : D2 change la liste revue de la porte (`politique/porte/taches.yml`), donc la
politique. **Rien n'est modifié dans le dépôt** : le banc travaille sur une copie. Un seul passage, sur l'hôte seul : ni
cluster, ni Zot, ni VM, aucun téléchargement (bibliothèque `conforma-policy` déjà présente sous
`~/.cache/supply-chain-poc/08/telechargements`, commit `ebd3fbd2` de `politique.sh`). Le dossier
`~/.cache/supply-chain-poc/rejeu-go-amont/d2-banc` est effacé à la fin. Script : [rejeu-go-amont-d2-banc.sh](rejeu-go-amont-d2-banc.sh).
Journal : `rejeu-go-amont-d2-banc.log`, jamais réécrit.

## Pourquoi

Le protocole retire de la liste revue `construire-builder@746c2e11` et `construire-deb@3726ff0b`, les versions de la 06. Le
rejeu sous (b) ne les utilise plus. Avant de demander l'accord, il faut savoir ce que le retrait casse. Quatre lecteurs sont
connus :
- les tests de la porte (`porte_test.rego`), qui construisent leurs provenances deb avec `_construire_deb` = `3726ff0b`. Ils
  sont joués par `s4d2.sh regle` et `03/bascule.sh regle`, hors rejeu. Par lecture, `porte.deny` ne lit la liste qu'à la l. 170,
  sur les fermetures (`untrusted_task_refs`), dont les tâches restent listées. `trusted_task` est une règle de la bibliothèque,
  que `porte_test.rego` n'appelle pas ;
- la provenance du deb `17cc214b`, archivée dans `07d/resultats/construction-go-4-provenance.log`. Le Job de la porte juge ses
  tâches avec la liste ;
- `listee` de `commun.sh`, appelé avec `CB06` (`746c2e11`) et `CD06` (`3726ff0b`) par `pipeline-go.sh` l. 138 et
  `construction-go-4.sh` l. 140 ;
- `porte-go-9.sh` l. 59, qui contrôle la présence des deux références dans la ConfigMap.

## Prédictions

| Groupe | Mesure | Prédiction |
|---|---|---|
| A (3) | entrées | `taches.yml` égal à HEAD ; 23 références `ref: sha256:` ; `746c2e11` et `3726ff0b` une fois chacune |
| V (3) | variante | 2 lignes retirées, 0 ajoutée ; 21 références ; les deux digests absents |
| T (3) | `ec opa test` | `ec opa check` sans erreur ; HEAD : 39/39 ; variante : 39/39 |
| P (1) | provenance de `17cc214b` | 3 tâches (`preparer-deb@588617b8`, `construire-deb@fc29f221`, `publier-image@d21931f3`), toutes dans la variante |
| L (2) | lecteurs | `listee` sur `CB06` et `CD06` dans `etape_prealables` seulement ; `porte-go-9.sh` l. 59 dans `etape_poser` |

Bilan prédit : 12 OK, 0 KO. Durée : moins d'une minute.

## Critère

- 12 OK : le retrait ne change ni les tests de la porte, ni le jugement des tâches du deb `17cc214b`. Il ne casse que des
  étapes hors du rejeu sous (b) : les `prealables` de `pipeline-go.sh` et `construction-go-4.sh` (scripts de mesure de la 07d,
  figés), et `porte-go-9.sh poser` (étape passée). Ces effets sont à consigner en réserve dans le commit de D2.
- T3 en échec : les tests de la porte dépendent de `3726ff0b` dans la liste. D2 devrait alors aussi toucher
  `porte_test.rego`, ce qui est un changement de politique de plus, à soumettre avec D2.
- P1 en échec : le deb `17cc214b` serait refusé après D2. D2 ne pourrait pas se faire en l'état.

Non couvert : le Job de la porte lui-même (`ec validate` avec `trusted_task` de la bibliothèque, dans le cluster), la
ConfigMap posée par J6 (rendue du fichier au moment du rejeu), et le commentaire de la l. 110 (texte seulement).

## Résultat (note de 2026-12-01T11:54:02Z)

Passage unique lancé à 11:53:58Z sur le dépôt `5eeeaa29`. Journal : [rejeu-go-amont-d2-banc.log](rejeu-go-amont-d2-banc.log).
Bilan : 12 OK, 0 KO, sortie 0, comme prédit. Le dossier du banc est effacé.

- T : les 39 tests de la porte passent avec la liste réduite comme avec celle de HEAD. Ils ne dépendent pas de la présence
  de `3726ff0b` dans la liste.
- P : la provenance du deb `17cc214b` cite trois tâches, `preparer-deb@588617b8`, `construire-deb@fc29f221` et
  `publier-image@d21931f3`. Toutes trois restent dans la liste réduite.
- L : les deux digests ne sont plus lus que par les `prealables` de `pipeline-go.sh` et de `construction-go-4.sh`, et par
  `porte-go-9.sh poser`. Ce sont des étapes de mesure de la 07d, hors du rejeu sous (b).

Verdict : **D2 tenue à sec.** Le retrait ne change ni les tests de la porte ni le jugement des tâches du deb en service. Il
rendrait refusées les trois étapes ci-dessus si on les relançait ; c'est une réserve à écrire dans le commit de D2. D2 change
la politique : il attend l'accord du propriétaire.

## Application (note de 2026-12-01T12:00:49Z)

Accord du propriétaire « Oui, applique D2 » (2026-12-01T12:00:08Z). Les deux lignes `ref` sont retirées de
`politique/porte/taches.yml`, et une phrase datée est ajoutée aux deux commentaires concernés. Il reste 21 références. Hors
commentaires, le fichier est identique à la variante du banc, et `ec opa eval` le charge. Rien n'est posé dans le cluster : la
ConfigMap `porte` en service garde les deux digests jusqu'à ce qu'une étape la repose (J6 au rejeu).
