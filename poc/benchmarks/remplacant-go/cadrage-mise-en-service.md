# closure : préparer la décision de mise en service, à sec

Ouvert le 2026-12-28T16:53:08Z, VM éteintes. Accord du propriétaire : « 1 », en réponse à « Je prépare à sec la mise en service de closure ? ».
Suite de [cadrage-suite.md](cadrage-suite.md) (25/12, binaire `a1f65bbb…`) et de [cadrage-tekton.md](cadrage-tekton.md) (28/12, `da50a7cc…`).

**Hors de cet accord** : signer, allumer les VM, écrire dans Zot, appliquer le correctif, toucher à la branche principale.

## Deux décisions, pas une

1. **Accepter** : appliquer `suite/taches-closure.patch` à la liste revue. La porte admet alors une fermeture faite par closure. Rien ne bascule.
2. **Basculer** : faire produire et consommer les fermetures de service par closure.

## Ce qui change dans le correctif

`6a97118d…` (27/12, `da50a7cc…`) **remplace** `fc02f34e…` (24/12, `a1f65bbb…`), qui n'est plus proposée : la liste approuve une tâche pour toute fermeture applicative, et l'ancienne porte les dix-sept défauts corrigés depuis.
`publier-fermeture@0765bf98…` ne change pas.

## Prédictions, écrites avant la mesure

| N° | Prédiction | Démentie par |
|---|---|---|
| **MS-1** | Le correctif refait s'applique sur la tête de la branche principale, liste `f09d666e844b98f6` : deux références ajoutées, aucune retirée ni déplacée, 39 tests de la porte sur 39. Les deux pipelines d'essai rendues ne changent pas | un conflit, un test en échec, une autre liste |
| **MS-2** | Pipelines d'essai : mêmes résultats que SU-1 et SU-2 | un écart |
| **MS-3** | `7959d4bb…` porte quatre énoncés, deux par run. Deb et image, liste en service : `fermeture_plateforme`, quelles que soient les preuves. Liste corrigée : refus avec les preuves du run 1 seul, admis avec celles du run 2, admis avec les quatre. Témoin, référence du 25/12 à la place : l'inverse | un cas inversé : la porte ne lierait pas la tâche de prefetch |
| **MS-4** | Artefact en service recevant une seconde provenance (même digest, construit avec closure) : refusé avec la liste en service, admis avec la liste corrigée | l'inverse |
| **MS-5** | Construction de l'image avec closure : `f5e6bcb0…`, et trois zips altérés refusés, comme SU-6 et SU-7 (un message sur trois est `flate: corrupt input`) | un autre digest, un code 0 |
| **MS-6** | L'inventaire de la bascule est tiré des fichiers de la branche principale, chaque ligne marquée « lu » ou « mesuré » | - |

**Limites connues d'avance**
- `trusted_task` reste non jugée ici : cette règle lit les bundles dans Zot, éteint. Elle l'a été dans le cluster le 25/12, avec `fc02f34e…`.
- MS-2 et MS-5 rejouent les entrées du 25/12 : la fermeture a le même digest. C'est une non-régression, pas une preuve neuve pour `da50a7cc…`.
- Les énoncés jugés sont de vraies provenances ; dans celles du deb et de l'image, seule la fermeture est remplacée. La réponse de `verify_attestation` est fournie par le banc.
