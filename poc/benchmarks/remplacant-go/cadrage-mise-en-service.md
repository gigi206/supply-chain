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

## Verdicts (écrits le 2026-12-28T16:55:02Z)

Journal : [resultats/mise-en-service-a-sec.txt](resultats/mise-en-service-a-sec.txt), 72 contrôles, 0 écart, de 2026-12-28T16:53:12Z à 16:54:13Z. Script : [banc/suite_closure.sh](banc/suite_closure.sh). Clés et Zot jetables ; VM éteintes ; rien d'appliqué.

| N° | Mesuré | Verdict |
|---|---|---|
| MS-1 | Correctif appliqué sur `d901755e` : `prefetch-gomod` devient `5e7e5662 170bef53 6a97118d`, `publier-fermeture` devient `7fa92ad3 0765bf98` ; 39 tests sur 39 ; pipelines rendues inchangées | **tenue** |
| MS-2 | Mêmes résultats que le 25/12, deb et rpm | **tenue** |
| MS-3 | 16 cas sur 16 comme prédit : la porte juge bien la version de la tâche, pas seulement la fermeture | **tenue** |
| MS-4 | Deb et image à deux provenances : refusés avec la liste en service, admis avec la liste corrigée | **tenue** |
| MS-5 | `f5e6bcb0…` avec Hermeto, puis deux fois avec closure ; trois zips altérés, trois échecs | **tenue** |
| MS-6 | Inventaire ci-dessous | **fait** |

## Décision 1, accepter : ce que cela demande

1. Appliquer `suite/taches-closure.patch` sur la branche principale (un commit, relu par le propriétaire). *Mesuré : il s'applique.*
2. Poser la liste dans la ConfigMap `porte/porte`, clé `taches.yml` seule, avec VM allumées. *Lu : méthode de `07d-deb-go126/porte-go-4.sh`:54.*
3. Rejouer la porte dans le cluster, où `trusted_task` est jugée. *Non joué avec `6a97118d…`.*

**Effet** : la porte admet closure pour toute fermeture applicative de type `gomod` (voies deb et image). Les artefacts en service restent admis (*mesuré, SU-4 et SU-5*).
**Retour** : reposer l'ancienne liste. Sans conséquence tant que rien n'a été construit avec closure. **Après une bascule, ce retour ferait refuser les artefacts qui portent une provenance de closure** (*mesuré, MS-4*), même si leur contenu n'a pas changé.

## Décision 2, basculer : ce que cela demande

La décision 1 vient avant. L'ordre inverse ferait refuser les artefacts en service (*mesuré, MS-4*).

| Point | Où, dans la branche principale | Source |
|---|---|---|
| Pipeline de fermeture à refaire et signer : celle du 27/12 (`c8a081d2…`) publie dans `builds/fermetures/essai`, fixé dans la pipeline | `pod/prefetch-sources-sample-app.closure-da50a7cc.signee.yaml`:44 (ici) | lu |
| Trois pipelines à signer de nouveau : elles épinglent `50dc73f7…` | `07d-deb-go126/deb/sample-app-deb-4.signee.yaml`:30, `05-rpm-mock/construction/sample-app-rpm.m1b.signee.yaml`:30, `16-matrice-complete/debian12/pipelines/sample-app-deb.signee.yaml`:30 | lu |
| Déclencheur du deb à reposer, sur le nouveau bundle | modèle : `07d-deb-go126/declencheurs-go-4.sh`, étape `gabarit` | lu |
| Digest attendu des sources, repris par la brique 16 | `07d-deb-go126/rejeu-bloc.sh`:86, lu par `d12-d.sh`:80, `d12-d2.sh`:155 et `u24-d.sh`:92 | lu |
| Rejeu de zéro : tâche Hermeto signée et jouée, puis comptée (8 fichiers, `.build-config.json`, égalité avec F2). La fermeture de closure n'a pas ces fichiers | `06-deb-sbuild/s4b.sh`:220-240 et 304-311, appelé par `08-trust-plane/rejeu.sh`:282 | lu |
| Rejeu du rpm : digest recopié | `05-rpm-mock/m1b-construction.sh`:71 | lu |
| Relevé des dates des KPI : digests à ajouter | `20-kpi/releve/dates-git.tsv`:14, écrit par `releve-dates.py` | lu |

**Ce qui ne changerait pas** : les octets du deb, du rpm et de l'image (*mesuré : deb et rpm dans le cluster le 25/12, image sur l'hôte*). Les artefacts gardent donc leur digest et reçoivent une provenance de plus.

**Voie image, à part** : elle a sa propre fermeture (`74c265e7…`, `gomod` seul), sa tâche (`5e7e5662…`) et ses scripts (`03-deps-closure/prefetch.sh`, `bascule.sh`:47, `08-trust-plane/construction.sh`:215). Elle peut rester sous Hermeto. La basculer demanderait deux signatures de plus.

**Brique 16** : Ubuntu 24.04 est en cours dans l'autre session et lit le digest des sources dans `rejeu-bloc.sh`. Une bascule avant la fin de ce travail changerait son entrée.

## Constat : la porte ne juge pas la fermeture du rpm

- *Lu* : `porte.rego`:122-125 ne connaît que `preparer-entrees` et `preparer-deb`. `preparer-rpm` n'y est pas.
- *Mesuré le 25/12* : le rpm construit avec closure n'a reçu aucun refus **avec la liste en service**, qui ne connaît pas closure ([publication-cluster.txt](resultats/publication-cluster.txt):187).
- Cela vaut aussi pour Hermeto : ce n'est pas un effet de closure. Pour le rpm, la liste revue ne protège donc ni ne bloque la bascule. Le combler est un travail de la porte, sur la branche principale.

## Non joué

- La VSA et le scan sur un artefact construit avec closure.
- `trusted_task` avec `6a97118d…`.
- Une construction dans le cluster avec les bundles du 28/12.
- Un autre projet que `sample-app`, et un autre type que `gomod` et `npm` dans le cluster.
- N-mutations reste non tenu : 822 refus sur 962. openssl 3.5.9 reste dans l'image.
- À reprendre dans nos propres bancs avant réemploi : `publication_cluster.sh`:119 attend « 1 1 2 » (« 1 1 4 » depuis le 28/12), `consommateurs.sh`:23 cite `fc02f34e…`.
