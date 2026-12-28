# Brique 16, Ubuntu 24.04 : Q, liste revue de la porte et pose (prédictions, à sec)

Écrit à sec le 28/12/2026, après l'envoi 2 de D, sur la consigne « Continue tant que tu peux » (27/12). **Ni cluster, ni VM, ni vrai Zot, ni réseau** : lectures du dépôt et des journaux archivés seulement.

Q suit le [dessin](u24-dessin.md) (« Ajout des bundles `16-u24` à `taches.yml`, puis pose »). Modèle : Q de Debian 12 ([`d12-q-predictions.md`](d12-q-predictions.md)), avec les mêmes deux accords séparés : la liste du dépôt d'abord, la pose ensuite.

## Ce que Q change dans la liste

Quatre références sont **ajoutées**, aucune n'est retirée. La liste passe de 26 à 30 références.

| Clé de `taches.yml` | Référence ajoutée | Origine (journal) | Artefact d'Ubuntu qui la cite |
|---|---|---|---|
| `tekton/tasks/prefetch-deb` | `18d7f11a…` | [`u24-t2-bundles-taches.log`](u24-t2-bundles-taches.log) | fermeture `builds/fermetures/sample-app-ubuntu2404@b150110f` ([`u24-p-fermeture.log`](u24-p-fermeture.log)) ; constructeur `sbuild-ubuntu2404@c04cb4ae` ([`u24-r13-b-build.log`](u24-r13-b-build.log)) |
| `tekton/tasks/preparer-builder` | `a4ec4cde…` | `u24-t2-bundles-taches.log` | constructeur `c04cb4ae` |
| `tekton/tasks/construire-builder` | `6802c974…` | [`u24-r13-t2-bundles-taches.log`](u24-r13-t2-bundles-taches.log) | constructeur `c04cb4ae` |
| `tekton/tasks/construire-deb` | `cb712b35…` | [`u24-d2-bundle-tache.log`](u24-d2-bundle-tache.log) | deb `builds/sample-app-ubuntu2404@9a39e898` ([`u24-d2-build.log`](u24-d2-build.log)) |

**Deux différences avec Debian 12** :
- une clé de plus, `preparer-builder` : la version d'Ubuntu tire aussi l'archive Node amont ;
- `construire-builder@3a3c57c4…`, signée et publiée le 25/12 pour la racine noble abandonnée (dumb-init jugé « Risqué »), **n'est pas listée**. Le banc le contrôle (QV-3).

**Deux références sur quatre sont sans effet mesurable** : `preparer-builder` et `construire-builder` n'apparaissent que dans la provenance du constructeur, que la porte ne juge pas (`porte.rego`, lignes 87 et 88). Les ajouter suit le précédent de Debian 12 (`fda4f065`).

**Liste de départ** : celle de `4d10f2b7`, commitée par la session « closure » (empreinte `1dbe9f5b…`, 26 références), et non celle de Debian 12 (`f09d666e…`, 24). Le commit porte aussi `prefetch-gomod@6a97118d` et `publier-fermeture@0765bf98`, étrangères à cette cible.

## Préalables lus

- **Effet sur les rejeux** : la lecture faite pour Debian 12 vaut pour la clé `prefetch-deb`, `construire-builder` et `construire-deb` ([section](d12-q-predictions.md)). Après un rejeu de zéro, la liste nommerait quatre bundles absents de Zot, ce qui n'admet rien de plus.
- **`ref_revue`** exige une seule référence par préfixe. Les quatre préfixes sont neufs (QA-4), et tous les appels relevés par `git grep` passent un préfixe.
- **Non relu** : les scripts neufs depuis le 08/12 hors de la 16 et de la 08.

## Additif à l'ADR 0002 (vrai choix, question à part)

Le dessin demande un additif **avant la pose**, comme pour bookworm. Texte proposé, de constat seulement :

> **Additif (brique 16, Ubuntu 24.04), constat sans changement de la décision.** Noble suit le point 5 comme trixie et bookworm, avec une autre source : `snapshot.ubuntu.com` au lieu de `snapshot.debian.org`. Son verrou (152 paquets) est résolu hors ligne, sur les index en cache. `prefetch-deb` tire ensuite les seuls paquets du verrou depuis un instantané daté unique, `ubuntu/20261210T000000Z`, qui sert `noble` et `noble-security` (pipeline signée `prefetch-deb-sample-app` d'Ubuntu, lignes 19 et 23), en https avec un lot de certificats fixé par sha256. Seule la fermeture compte ensuite (`builds/fermetures/sample-app-ubuntu2404@b150110f`). Lecture de la session : l'écart au doc 00, §11, s'étend à Ubuntu. Que la fermeture deb remplisse les critères de l'archive de l'utilisé n'est pas mesuré. La durée de conservation de `snapshot.ubuntu.com` n'est pas établie ici.

## Étape 1 : banc à sec, sur l'hôte seul

Lancé sous l'accord permanent du 18/11. Script [`u24-q-banc.sh`](../u24-q-banc.sh), dérivé de `d12-q-banc.sh`, commité avant d'être lancé. Journal `u24-q-banc.log`, jamais réécrit. Rien n'est modifié dans le dépôt ; `GARDER=1` garde la variante dans `~/.cache/supply-chain-poc/16/u24-q-variante`.

| Id | Mesure | Prédiction | Confiance |
|---|---|---|---|
| QA-1 | `taches.yml`, `porte.rego`, `porte_test.rego`, `rejeu-bloc.sh` égaux à HEAD | 4 | haute |
| QA-2 | digests lus dans les journaux : une valeur chacun ; préfixes (deux contrôles) | `1 1 1 1 1` ; `18d7f11a a4ec4cde 6802c974 cb712b35 3a3c57c4` | haute |
| QA-3 | `tkn task verify` des quatre fichiers signés contre `taches.pub` | 4 | haute |
| QA-4 | liste de HEAD : références ; empreinte ; présence des cinq | 26 ; `1dbe9f5bb4c0e1c6` ; 0 | haute |
| QV-1 | variante : références ajoutées, lignes retirées ; références | 4, 0 ; 30 | haute |
| QV-2 | nouvelle référence en dernier sous sa clé | 4 | haute |
| QV-3 | version abandonnée `3a3c57c4` dans la variante | 0 | haute |
| QT-1 | `ec opa check` | OK | haute |
| QT-2, QT-3 | `ec opa test`, tests de HEAD, sous la liste de HEAD puis la variante | 39/39 ; 39/39 | haute |
| QM-1 | fermeture deb reconstruite avec `18d7f11a`, variante | admise | haute |
| QM-2 | même cas, liste de HEAD (témoin) | refusée par `porte.fermeture_plateforme` | haute |
| QP-1 | tâches du deb `9a39e898` listées : variante ; HEAD | 3/3 ; 2/3 | haute |
| QP-2 | tâches de la fermeture `b150110f` | 2/2 ; 1/2 | haute |
| QP-3 | tâches du constructeur `c04cb4ae` | 5/5 ; 2/5 | haute |
| QP-4 | tâches du deb en service `17cc214b` | 3/3 ; 3/3 | haute |
| QP-5 | tâches du deb de Debian 12 `ca044da7` | 3/3 ; 3/3 | haute |
| QR-1 | tâches des tables `F_*` de `rejeu-bloc.sh` absentes | 0 ; 0 | haute |

**Bilan prédit** : 19 contrôles, tous conformes.

**Passage 1** ([`u24-q-banc-passage1.log`](u24-q-banc-passage1.log), 20:34:24Z) : 14 OK, 5 KO (QT-1 à QT-3, QM-1, QM-2). Cause unique, étrangère à la liste : la copie locale de la bibliothèque de la porte (`08/telechargements/conforma-policy`) manque sur l'hôte. Le script la lit désormais, sans réseau, depuis une archive du cache de la branche argo-l3, dont l'arbre git recalculé égale `CPOL_ARBRE` de `politique.sh` (`0fd26021…`). Les prédictions ne changent pas.

**Limites** : QM-1 et QM-2 jouent une provenance reconstruite, pas l'énoncé réel de P ; `trusted_task` n'est pas jouée au banc. Les Jobs de la pose sont la première mesure réelle.

### Résultats du banc

**Passage 2** ([`u24-q-banc.log`](u24-q-banc.log), de 2026-12-28T20:39:20Z à 20:39:26Z), avec `GARDER=1` : **19 OK, 0 KO**, bilan prédit tenu.

- **Variante** : 4 références ajoutées, aucune ligne retirée, 30 références ; sha256 `5273736f…`, marque `@ACCORD_Q@` présente quatre fois. Gardée dans `~/.cache/supply-chain-poc/16/u24-q-variante/taches.yml` pour l'étape 2.
- **Tests de la porte** : 39/39 sous les deux listes.
- **Fermeture noble** (provenance reconstruite) : admise sous la variante, refusée sous la liste de HEAD. Les deux cas croisés échouent comme attendu.
- **Autres cibles** : les tâches des debs `17cc214b` (trixie) et `ca044da7` (Debian 12) restent toutes listées.
- **Relecture** : le script n'a pas été relu par le conseiller avant d'être lancé.

**Bibliothèque absente de l'hôte** : `08/telechargements/conforma-policy` manque. Le dossier parent `08` porte l'heure du 18/12 à 15:49:40Z ; la cause de la disparition n'est pas établie. Une quinzaine de scripts du dépôt nomment ce chemin ; `politique.sh porte` sait le refaire, avec le réseau. Gardée : la copie `~/.cache/supply-chain-poc/16/u24-q-cpol`.

## Étape 2 : appliquer dans le dépôt (premier accord)

`taches.yml` = la variante gardée, la marque `@ACCORD_Q@` remplacée par l'accord et son heure ; `ec opa test` rejoué sur le dépôt (39/39 prédit) ; un commit, à relire par le propriétaire avant toute poussée. Rien n'est posé.

## Étape 3 : pose et jugements (second accord, envoi à part)

Script `u24-q-pose.sh`, à écrire après l'accord depuis `d12-q-pose.sh`. Quatre Jobs de la porte :

| Job | Image | Liste | Prédiction |
|---|---|---|---|
| 1 | `17cc214b` (trixie, en service) | en service | ec en succès, avertissement `trusted_task.tagged` |
| 2 | `9a39e898` (noble) | en service | ec en échec : `porte.fermeture_plateforme` et `trusted_task.trusted` |
| 3 | `17cc214b` | nouvelle | égal au Job 1 ; sinon retour automatique à la liste d'avant |
| 4 | `9a39e898` | nouvelle | ec sans violation ; VSA et scan en `refus` |

Le **Job 4 restera en échec** : sans VSA (RV) ni scan (S), on écrira « ec sans violation », pas « admis par la porte ».

**La liste d'avant est à lire dans le cluster, pas à supposer.** La session « closure » dit avoir l'accord du propriétaire pour y poser `1dbe9f5b` ; son résultat n'est pas connu ici.
- Si le cluster porte `1dbe9f5b` : la pose n'ajoute que les quatre références d'Ubuntu.
- S'il porte encore `f09d666e` : la pose ajouterait aussi les deux références de closure. La question de pose le dira.
- Toute autre valeur : arrêt sans patch.

## Limites

- La porte ne distingue pas la suite : une tâche noble listée est admise au même titre qu'une tâche trixie.
- `a4ec4cde` et `6802c974` seront listées sans effet mesuré.
- Le deb noble reste hors des produits de la 20 (rangement B2).
