# closure : la fermeture chez ses consommateurs (briques 05 et 06)

Ouvert le 2026-12-25T14:26:56Z, VM éteintes. Suite de [cadrage-tekton.md](cadrage-tekton.md) : closure a publié `builds/fermetures/essai@7959d4bb…` par Tekton, et aucune brique ne la consomme.

## Déjà mesuré à sec, non rejoué

- **PC-7** (23/12) et **PF-4** (24/12) : les assemblages de `preparer-deb` (47 fichiers) et de `preparer-rpm` (43) donnent les mêmes entrées, à l'octet, avec closure et avec Hermeto ; la commande de la voie image donne le même binaire.
- **Réserves de ces mesures** : Go 1.27.5 de l'image de closure au lieu du 1.26.10 du service ; la porte non jouée ; rien dans le cluster.

## Ce que ce cadrage ajoute

1. **Assemblage avec les outils du service** : racine dépaquetée le 26/11 de l'image `outils-prefetch@68e0ae70` (Go 1.26.10). Son archive n'est plus sur l'hôte : son digest n'est donc **plus revérifiable**, seules ses pièces le sont.
2. **La porte** : sa règle `fermeture_plateforme` sur une construction deb réelle dont la fermeture applicative devient celle de closure. La liste revue modifiée n'est qu'une **copie temporaire**.
3. **L'essai dans le cluster**, préparé seulement : deux TaskRuns par brique, avec les tâches **déjà en service**, qui reçoivent la fermeture en paramètre.

## Lu avant d'écrire (pas des prédictions)

- `preparer-deb` et `preparer-rpm` n'emploient la fermeture applicative que dans leur pas `assemblage`, puis l'effacent. `construire-deb` et `construire-rpm` ne la voient pas.
- La règle de la porte exige que les deux tâches de la fermeture soient dans la liste revue. Elle ignore `preparer-rpm` (`_attendues`) : la fermeture d'un rpm n'est pas jugée, quelle que soit son origine.
- La fermeture deb `e47f8719` a une provenance signée avec `prefetch-deb@4dac0609`, retirée de la liste le 06/12. D'autres provenances ont pu s'y ajouter depuis ; elles ne sont pas sur l'hôte. Le banc remet donc ce digest dans sa copie pour isoler la fermeture applicative.
- Les énoncés de closure viennent de la copie faite avant l'extinction. Leur signature a été vérifiée dans le cluster le 25/12 (12:55Z), **pas revérifiée ici** : la copie n'a pas gardé les enveloppes.

## Prédictions à sec

| N° | Prédiction | Démentie par |
|---|---|---|
| **CO-1** | Avec Go 1.26.10, les assemblages **signés** de deb et de rpm, sans réseau, donnent des entrées égales à l'octet entre closure et Hermeto : 47 et 43 fichiers | un échec, un octet |
| **CO-2** | Témoins : zip altéré d'un octet, zip valide au contenu changé, archive npm altérée. Les trois font échouer l'assemblage | un code 0 |
| **CO-3** | Porte, deb réel `17cc214b` tel quel (fermetures de Hermeto) : aucun refus `fermeture_plateforme` | un refus |
| **CO-4** | Même deb, fermeture applicative de closure, liste sans les digests de closure : **refusé**, sur `FERMETURE_SOURCES_ARTIFACT_INPUTS` seulement | un accord ; un autre motif |
| **CO-5** | Liste avec les deux digests de closure : aucun refus | un refus |
| **CO-6** | Liste avec un seul des deux : refusé, dans les deux cas | un accord |
| **CO-7** | Les deux digests listés, mais seule l'attestation de TaskRun de `publier-fermeture` présentée : refusé | un accord |
| **CO-8** | rpm réel `07b7bd6f`, fermeture applicative remplacée par un digest inventé : aucun refus `porte.*`. C'est un trou connu de la porte, pas un effet de closure | un refus |

## Prédictions du cluster (non jouées, accord à demander)

| N° | Prédiction | Démentie par |
|---|---|---|
| **CC-1** | Les quatre TaskRuns sont admis à blanc avec les bundles en service ; aucune signature, aucun bundle ni aucune liste à changer | un refus |
| **CC-2** | `preparer-deb` puis `construire-deb` : `DIGEST_CONSTRUIT` = `17cc214b…`, le deb en service | un autre digest |
| **CC-3** | `preparer-rpm` puis `construire-rpm` : `DIGEST_CONSTRUIT` = le digest du rpm déjà publié par les mêmes tâches | un autre digest |
| **CC-4** | Rien n'est écrit dans Zot : `publier-image` n'est pas lancée | un PUT dans `audit-zot` |

## Verdicts à sec (2026-12-25, 14:27:58Z à 14:30:56Z)

Banc : [banc/consommateurs.sh](banc/consommateurs.sh) ; journal : [resultats/consommateurs-a-sec.txt](resultats/consommateurs-a-sec.txt). `image` : 22 contrôles, 0 écart. `porte` : 1 écart au passage 1, puis 16 contrôles, 0 écart.

| N° | Mesuré | Verdict |
|---|---|---|
| CO-1 | Go 1.26.10 : entrées égales à l'octet et en modes, 47 fichiers pour deb, 43 pour rpm | **tenue** |
| CO-2 | `zip: checksum error`, `SECURITY ERROR` (go.sum), « integrity différente du lockfile » : échec des trois, en deb et en rpm | **tenue** |
| CO-3 | Refus au passage 1 ; aucun refus après correction du témoin | **démentie, puis tenue** |
| CO-4 | Refusé, sur la seule fermeture applicative | **tenue** |
| CO-5 | Aucun refus | **tenue** |
| CO-6 | Refusé, avec l'un ou l'autre seul | **tenue** |
| CO-7 | Refusé | **tenue** |
| CO-8 | Aucun refus, pour une fermeture inventée | **tenue** |

- **Écart de CO-3** : mon témoin était mauvais, pas la porte. Les énoncés de `50dc73f7` gardés sur l'hôte viennent du banc de **Chains v0.30.0**, qui nomme ces dépendances `pipelineTask/prefetch` ; la version en service (0.29.9) écrit
  `pipelineTask`, que lit la porte. Témoins corrigés après la mesure : la vraie provenance Hermeto de la brique 03 (0.29.9, 01/12), et l'ancien énoncé ramené au nom de 0.29.9. L'énoncé non corrigé reste comme témoin : refusé. C'est un effet déjà connu de v0.30.0.
- **Liste en service telle quelle** : le deb `17cc214b` y est aussi refusé pour sa fermeture deb, avec la seule provenance gardée ici (`prefetch-deb@4dac0609`, retirée). Cela ne dit rien du service, où d'autres provenances existent peut-être.
- **Ce que CO-5 veut dire** : la fermeture de closure passerait la porte dès que ses deux digests seraient dans la liste revue, **sans changer la règle**. Seuls les refus de fermeture, de Kata et d'appariement ont été lus, pas le verdict entier de la porte.
- **CO-8, dette de la brique 05** : la porte ne juge pas la fermeture d'un rpm. Elle ne protège donc pas mieux un rpm avec closure qu'avec Hermeto.

### Complément après relecture (2026-12-25T14:37:12Z)

- **Lien avec la fermeture publiée** : la commande de `publier-fermeture` v3, rejouée sur l'hôte sur le dossier mesuré, rend `7959d4bb…`, le digest publié le 25/12. `image` repasse avec ce contrôle : 24 contrôles, 0 écart.
- **Racine de l'image** : go, python, git et busybox sont égaux à leur source. Le digest `68e0ae70` de l'image entière n'est plus vérifiable ici, l'archive ayant disparu.
- **Origine du mauvais témoin de CO-3** : `verifs.json` est écrit par `08-trust-plane/essais/chains-v0300/lecteurs.py`, le banc de Chains v0.30.0.
- **Pas rejouée** : la construction de l'image (brique 08) avec cette fermeture et le Go de son builder.

## Essai dans le cluster, tel que préparé (joué ensuite, voir plus bas)

Script : [banc/consommateurs_cluster.sh](banc/consommateurs_cluster.sh). Partie hôte : 18 contrôles, 0 écart. `essai` et `retirer` ont tourné contre un faux `kubectl` (quatre cas : conforme, digest différent, échec d'une préparation, OpenBao descellé). Aucune lecture n'a tourné sur le vrai cluster.

- **Objets** : deux volumes de 2 Gio et quatre TaskRuns, tirés des pipelines signées de la branche principale (`sample-app-deb` 1.0.0-4, `sample-app-rpm` M1b). Seule la fermeture applicative change. Le relevé compare la pipeline à celle que citent les déclencheurs.
- **Témoin, seulement en cas d'écart** : le même jeu avec la fermeture de Hermeto. Il dit si l'écart vient de closure ou d'une dérive du builder. Il est compris dans l'empreinte épinglée, `ef4ccf50…`.
- **Correction après relecture** : le volume rpm était de 1 Gio, taille du deb ; toutes les étapes rpm emploient 2 Gio. Les deux constructions tournent sous Kata, en conteneur privilégié, comme en service.
- **Précédents** : les briques 05 (M5, R1 à R8) et 06 (S5, N7) ont lancé ces tâches en TaskRuns isolés.
- **OpenBao reste scellé et Chains arrêtée** : `essai` refuse de partir sinon, ou si un run est en cours. Les TaskRuns sont retirés à la fin, sinon Chains les prendrait au prochain descellement.
- **Rien n'est publié** : `publier-image` n'est pas lancée. Aucune signature, aucun bundle, liste revue inchangée.
- **Pas couvert, même réussi** : une construction complète qui publie avec la fermeture de closure, puis passe la porte. Elle demanderait deux pipelines signées et la liste revue.
- **En plus** : l'étape `traces` relit dans Loki les traces de l'essai Tekton du 25/12, avec un témoin qui sépare « perdu » de « requête fausse ».
- **Déroulé** : attendre que la session de la brique 16 ait éteint les VM (elle les prend pour Ubuntu 24.04), relire `virsh list`, allumer, `releve admission`, dix minutes après « Cilium prêt », `essai`, `loki traces`, `retirer`, extinction sans forcer.

## Verdicts dans le cluster (2026-12-25, 19:37:02Z à 20:00:58Z)

Accord du propriétaire : « 1 » (Allumer et jouer). Journal : [resultats/consommateurs-cluster.txt](resultats/consommateurs-cluster.txt). `essai` : 14 contrôles, 0 écart, de 19:49:25Z à 19:58:57Z.

| N° | Mesuré | Verdict |
|---|---|---|
| CC-1 | Douze objets admis à blanc, puis quatre TaskRuns réussis, `TrustedResourcesVerified=True` ; ni signature, ni bundle, ni liste touchés | **tenue** |
| CC-2 | deb construit : `17cc214b…`, le deb en service, au bit près (6 min 30 s de construction) | **tenue** |
| CC-3 | rpm construit : `07b7bd6f…`, le rpm déjà publié par ces tâches, au bit près (2 min 24 s) | **tenue** |
| CC-4 | Aucun manifeste écrit dans Zot, lu dans `audit-zot` 4 s puis 15 s après la fin ; Chains arrêtée et `publier-image` non lancée | **tenue**, réserve ci-dessous |

- **Ce que l'essai montre** : pour `sample-app`, remplacer la fermeture de Hermeto par celle de closure ne change ni le deb ni le rpm. Les tâches en service l'acceptent sans modification. Les deux constructions ont tourné sous Kata, sans réseau (témoins DNS et TCP en échec, comme attendu).
- **Témoin Hermeto non joué** : il ne servait qu'en cas d'écart.
- **Seuil de disque corrigé après la mesure** : le premier relevé a échoué sur `sc-build` (6477 Mio libres, 10 Gio exigés). Ce seuil n'était pas mesuré. Il est passé à 6 Gio, d'après les images déjà présentes, l'écriture attendue (1,5 Go au plus) et les seuils du kubelet. Occupation réelle pour le deb : environ 0,17 Gio.
- **Traces de l'essai Tekton du 25/12, retrouvées** : descellement (12:45:01Z), relance de la TSA et de Chains, création du run et de ses TaskRuns, quatre requêtes de signature sur la clé Transit `chains` et trois sur `tsa` (contrôles de reprise compris). La réserve de [cadrage-tekton.md](cadrage-tekton.md) est levée, sauf les alertes Grafana, toujours non lues.
- **Retrait** : quatre TaskRuns, quatre pods et deux volumes supprimés, relus absents. Journaux gardés hors git dans `~/.cache/supply-chain-argo-l3/remplacant-go/consommateurs-reel`.

**P-consommateurs**, témoin par témoin (définition : [README.md](README.md), section 6)

| Témoin | Avec closure |
|---|---|
| T11, npm à plat ; T13, cache de modules ; T14, assemblage deb entier | tenus à sec avec le Go du service (CO-1), puis dans le cluster, en deb et en rpm |
| T7 et T12, voie image, proxy fichier | **à sec seulement** (PF-4) : même binaire qu'avec Hermeto, avec le Go de l'image de closure, pas celui du builder ; altérations non rejouées sur cette voie |
| Altérations de T12 (zip altéré, zip valide changé) | refusées à sec en deb et en rpm (CO-2) ; dans le cluster, seul le cas positif est joué |

**Réserves**
- **CC-4** : la collecte en cours a été vérifiée sur `audit-k8s`, pas sur `audit-zot`, et `tekton_cluster.sh` laisse jusqu'à deux minutes à Loki. Fenêtre du 25/12, 19:49Z à 20:00Z, à relire au prochain allumage. *(Additif du 2026-12-25T21:32:50Z : relue, aucun manifeste écrit ; réserve levée.)*
- **Journal** : les en-têtes citent `9d3342d2`, mais le script joué portait déjà le seuil de disque corrigé et la lecture du disque, commités ensuite dans `21c88a99`.
- Un seul projet, un seul passage par format, avec `gomod` et `npm` seulement.
- La sortie n'a pas été publiée, et la porte n'a pas jugé ces constructions. Pour cela, il faut deux pipelines signées et les deux tâches de closure dans la liste revue.
- Le rpm n'a pas de déclencheur en service : sa pipeline est lue dans la branche principale.
- La construction de l'image (brique 08) avec cette fermeture n'est pas jouée. *(Additif du 2026-12-25T20:16:33Z : jouée à sec sur l'hôte avec le builder du service, image en service `f5e6bcb0…` retrouvée au bit près, altérations de T12 refusées : [cadrage-suite.md](cadrage-suite.md).)*
