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
| MS-6 | Inventaire ci-dessous, 32 fichiers classés ; complété à 2026-12-28T16:57:49Z après relecture (le rejeu indépendant et les scripts de rendu manquaient) | **fait** |

**Suite** (2026-12-28T21:14:13Z) : la bascule est préparée à sec dans [`cadrage-bascule.md`](cadrage-bascule.md), qui complète cet inventaire : cinq signatures, et non un simple échange de digests.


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
| Digest attendu des sources, repris par la brique 16 | `07d-deb-go126/rejeu-bloc.sh`:86, 206 et 311, lu par `d12-d.sh`:80, `d12-d2.sh`:155 et `u24-d.sh`:92 | lu |
| Rejeu de zéro : tâche Hermeto signée et jouée, puis comptée (8 fichiers, `.build-config.json`, égalité avec F2). La fermeture de closure n'a pas ces fichiers | `06-deb-sbuild/s4b.sh`:221-237 (`etape_taches_sources`) et 304-311, appelé par `08-trust-plane/rejeu.sh`:282 | lu |
| Scripts qui rendent ces pipelines : digest recopié | `07d-deb-go126/construction-go-4.sh`:57, `05-rpm-mock/m1b-construction.sh`:71 (chargé par `m5b-rejeu.sh`), `16-matrice-complete/debian12/pipelines/sample-app-deb.yaml`:28 | lu |
| Relevé des dates des KPI : digests à ajouter | `20-kpi/releve/dates-git.tsv`:14, écrit par `releve-dates.py` | lu |

**Les autres occurrences**, relevées dans 32 fichiers hors journaux et README (`50dc73f7` ou `sample-app-sources`) :
- **Rejeu indépendant du deb, à rejouer mais sans digest à changer** (*lu*) : `07d-deb-go126/rejeu-go-4.sh`:182, `16-matrice-complete/rejeu-d12.sh`:63, et les `verifier_deb.py` et `rebuild_deb.sh` des briques 06, 07d et 16. Ils prennent le digest dans la provenance et ne fixent que le nom du dépôt, `builds/fermetures/sample-app-sources`. La nouvelle pipeline doit donc publier dans **ce** dépôt.
- **Jeux d'essai, rien à changer** : `porte_test.rego`:267 et 271, `essais/chains-v0300-signature/temoin-deb.sh`:50.
- **Mesures passées ou versions remplacées, à laisser** : `s4d.sh`, `s6b.sh`:108, `revision-epinglage-2.patch`, `construction-go.sh`, `deb/sample-app-deb.signee.yaml` (1.0.0-3), `m1b-r1r8.sh`, `m4a.sh`, `m4c.sh`, `m5.sh`. Classées d'après leurs commentaires ; aucune n'a été exécutée pour le vérifier.
- **Commentaire** : `08-trust-plane/rejeu.sh`:53.

**Ce qui ne changerait pas** : les octets du deb de Debian 13 et du rpm (*mesuré dans le cluster le 25/12*) et ceux de l'image (*mesuré sur l'hôte*). Ces artefacts gardent leur digest et reçoivent une provenance de plus. Le deb de Debian 12 n'a **jamais** été construit avec closure.

**Voie image, à part** : elle a sa propre fermeture (`74c265e7…`, `gomod` seul), sa tâche (`5e7e5662…`) et ses scripts (`03-deps-closure/prefetch.sh`, `bascule.sh`:47, `08-trust-plane/construction.sh`:215). Elle peut rester sous Hermeto. La basculer demanderait deux signatures de plus.

**Brique 16** : Ubuntu 24.04 est en cours dans l'autre session et lit le digest des sources dans `rejeu-bloc.sh`. Une bascule avant la fin de ce travail changerait son entrée.

## Rappel : la porte ne juge pas la fermeture du rpm

Ce n'est pas une découverte. La brique 05 l'a écrit le 17/11 (`05-rpm-mock/resultats/m4-carte.md`:120, « un trou et non une acceptation ») et le 18/11 (`m4c-predictions.md`:198).

- *Lu* : `porte.rego`:122-125 ne connaît que `preparer-entrees` et `preparer-deb`.
- *Mesuré le 25/12*, avec la liste en service, qui ne connaît pas closure ([publication-cluster.txt](resultats/publication-cluster.txt)) : le **deb** construit avec closure est refusé sur `fermeture_plateforme` (l. 184), le **rpm** ne l'est pas (l. 187).
- **Conséquence** : `trusted_task` juge toujours les tâches du rpm. Ce qui échappe à la porte, c'est la tâche qui a produit sa fermeture applicative, avec closure comme avec Hermeto. Pour le rpm, le correctif de la liste ne change donc rien.

## Non joué

- La VSA et le scan sur un artefact construit avec closure.
- Le rejeu indépendant (briques 06, 07d, 10 et 16) sur un artefact construit avec closure.
- Le deb de Debian 12 avec la fermeture de closure.
- `trusted_task` avec `6a97118d…`.
- Une construction dans le cluster avec les bundles du 28/12.
- Un autre projet que `sample-app`, et un autre type que `gomod` et `npm` dans le cluster.
- N-mutations reste non tenu : 822 refus sur 962. openssl 3.5.9 reste dans l'image.
- À reprendre dans nos propres bancs avant réemploi : `publication_cluster.sh`:119 attend « 1 1 2 » (« 1 1 4 » depuis le 28/12), `consommateurs.sh`:23 cite `fc02f34e…`.

## Décision 1 : inscrite dans le dépôt le 28/12, pas posée (écrit le 2026-12-28T20:05:42Z)

**Accord du propriétaire** : « Oui » (2026-12-28T20:03:38Z), à « J'inscris les deux tâches closure, `prefetch-gomod` et `publier-fermeture`, dans la liste revue de la branche principale ? ».
Portée : un commit local, coordonné avec l'autre session. Ni pose dans le cluster, ni bascule, ni poussée.

- **Fait** : commit `4d10f2b7` sur `claude/focused-fermi-ul5y20`, un seul fichier, `taches.yml` : 24 → 26 références, empreinte `f09d666e844b98f6` → `1dbe9f5bb4c0e1c6`. L'autre session a donné son feu vert avant le commit.
- **Correctif retouché avant de l'appliquer** : ses commentaires citaient l'ADR 0009 et des fichiers absents de la branche principale, sans dire où les trouver, et ne portaient pas l'accord. Références inchangées.
- **Rejoué à sec** ([journal](resultats/inscription-liste-revue.txt)) : 46 contrôles, 0 écart, 39 tests de la porte sur 39. La liste commitée est, octet pour octet, celle que le banc a jugée. `suite_closure.sh` part désormais de la liste d'avant (`dbe91b51`).
- **Erreur dans le message de `4d10f2b7`** : il annonce « 53 contrôles » ; c'était **44**. Le compteur du banc est cumulé d'une étape à l'autre, et la session a additionné 9 et 44. Le commit n'est pas réécrit : l'autre session l'a déjà pour base.

**Reste de la décision 1**, sous un autre accord : poser la liste dans la ConfigMap `porte/porte`, puis rejouer la porte, où `trusted_task` jugera `6a97118d…` pour la première fois.
- Tant que rien n'est posé, le dépôt et le cluster diffèrent. Le contrôle « taches.yml du cluster = dépôt » de `porte-go-4.sh` et `porte-go-9.sh` échouerait (*lu*).
- **Une pose faite pour autre chose porterait aussi closure** : celle qu'Ubuntu 24.04 prévoit (jalon Q de la brique 16) partira de cette liste. L'autre session a écrit qu'elle le dira au propriétaire dans sa question.

La décision 2, basculer, n'est pas prise. closure reste **hors service**.

**Correction du 2026-12-28T20:15:22Z** : ce document dit que `trusted_task` jugerait `6a97118d…` après la pose. C'est inexact. Cette règle juge les tâches qui ont construit l'artefact ; celles de sa fermeture le sont par `porte.fermeture_plateforme`, qui lit la même liste (*lu* : `porte.rego`, fonction `_prefetch`). C'est cette règle que la pose doit faire changer d'avis. Pose préparée à sec : [cadrage-pose-liste.md](cadrage-pose-liste.md).

**Additif du 2026-12-28T20:53:38Z : décision 1 terminée.** Liste posée dans le cluster et porte rejouée ([cadrage-pose-liste.md](cadrage-pose-liste.md)). Reste la décision 2, basculer, qui n'est pas prise.
