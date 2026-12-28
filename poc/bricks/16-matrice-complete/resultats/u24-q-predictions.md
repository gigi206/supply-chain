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

- **Effet sur les rejeux** : la lecture faite pour Debian 12 vaut pour les clés `prefetch-deb`, `construire-builder` et `construire-deb` ([section](d12-q-predictions.md)). Elle ne couvrait pas `preparer-builder`, relue ici : `rejeu-bloc.sh` (ligne 181) et `builder-go.sh` (ligne 342) passent par `listee`, égalité exacte ; `pipeline-go.sh` (ligne 58) porte un digest en dur ; aucun appel de `ref_revue` ne vise cette clé. Après un rejeu de zéro, la liste nommerait quatre bundles absents de Zot, ce qui n'admet rien de plus.
- **`ref_revue`** exige une seule référence par préfixe. Les quatre préfixes sont neufs (QA-4), et tous les appels relevés par `git grep` passent un préfixe.
- **Commentaire de `construire-deb` vérifié par `diff`** contre `07d-deb-go126/deb/construire-deb.signee.yaml` : hors signature, deux lignes changent, l'image et la ligne `sbuild` (chroot et suite).
- **Dépendance avec la pose de la session « closure »** : son script `pose_liste.sh` (ligne 63, branche `claude/hermeto-go-replacement-eval-959d59`) exige que la liste de cette branche vaille encore `1dbe9f5b`. Appliquer Q avant sa pose l'arrêterait. **Ordre retenu : sa pose d'abord, puis l'étape 2**, sauf si elle vise le commit `4d10f2b7` au lieu de la branche.
- **Non relu** : les scripts neufs depuis le 08/12 hors de la 16 et de la 08.

## Additif à l'ADR 0002 (vrai choix, question à part)

Le dessin demande un additif **avant la pose**, comme pour bookworm. Contrairement à bookworm, ce n'est pas un pur constat : le texte ajoute un hôte à l'exception du point 5. Texte proposé :

> **Additif (brique 16, Ubuntu 24.04), sans changement de la décision pour le rpm.** Le point 5 laisse le deb sur `snapshot.debian.org`. Ubuntu 24.04 y ajoute **un second hôte, `snapshot.ubuntu.com`**. Son verrou (152 paquets) est résolu hors ligne, par une simulation d'apt sur les index en cache (L2c), puis confirmé par le banc de D. `prefetch-deb` tire ensuite les seuls paquets du verrou depuis un instantané daté unique, `ubuntu/20261210T000000Z`, qui sert `noble` et `noble-security` (pipeline signée `prefetch-deb-sample-app` d'Ubuntu, lignes 19 et 23), en https avec un lot de certificats fixé par sha256. Seule la fermeture compte ensuite (`builds/fermetures/sample-app-ubuntu2404@b150110f`). Lecture de la session : l'écart au doc 00, §11, s'étend à Ubuntu. Que la fermeture deb remplisse les critères de l'archive de l'utilisé n'est pas mesuré. La durée de conservation de `snapshot.ubuntu.com` n'est pas établie ici.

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

**Bibliothèque absente de l'hôte** : `08/telechargements/conforma-policy` manque.
- `telechargements` a été **recréé le 18/12 à 15:49:40Z** (date de création lue par `stat`, la même que `tsa`, vide). La disparition est donc antérieure ; sa cause n'est pas établie. Fenêtre : après le banc de Debian 12 (08/12, 10:46Z), qui l'a lue, et avant le 18/12 à 15:49:40Z. La recherche dans les journaux de session est non concluante (une lecture tronquée, une limitée aux lignes nommant ce chemin).
- Le sous-dossier `kyverno`, vide, a été créé le 28/12 à 20:13:56Z. L'étape `alloy` de D était finie depuis 20:13:54Z ; une répétition de l'autre session tournait. Rien n'a été effacé à ce moment-là, d'après ces dates.
- **Effet** : `politique.sh porte` et une quinzaine de scripts nomment ce chemin. Seul `politique.sh porte` sait le refaire, et il lui faut le réseau.
- **Copie de remplacement**, faite hors ligne : `c.tgz` du cache argo-l3 (sha256 `8e4d92a47bca625b559ad0dc2e82960bac09932308040ae9aa920810790fc0db`) extrait dans `16/u24-q-cpol/x` (`tar --strip-components=1 --no-same-owner`), puis `git init --bare` de `16/u24-q-cpol/depot`, `git add -A -f .` et `git write-tree` sans configuration de l'hôte : arbre `0fd26021bb08582553f392565ca0faf316c51229`. À garder : l'étape 2 en a besoin aussi.

**Relectures et contrôles**
- Le conseiller a relu après `0766bae4`, donc après l'écriture et les deux passages. Les retouches faites ensuite (clé `preparer-builder`, dépendance avec closure, texte de l'additif, ce paragraphe) ne sont pas relues.
- Les journaux des deux passages ne portent aucun chemin personnel ; leur seul `@` est la marque `@ACCORD_Q@`.

**Passage 3** : en relisant le fichier final, deux commentaires renvoyaient à la mauvaise entrée (`preparer-builder` vient après `construire-builder`, signée sous un autre accord). Corrigés dans le script, avec deux lignes trop longues coupées ; références inchangées, mêmes prédictions. Écart : ce texte a d'abord été essayé dans `16/u24-q-essai`, dossier créé sans annonce, effacé depuis, comme la variante du passage 2.

**Résultat du passage 3** ([`u24-q-banc-passage3.log`](u24-q-banc-passage3.log), de 20:49:47Z à 20:49:54Z) : 19 OK, 0 KO. Variante `c6c19841…`, gardée ; une fois la marque remplacée, son sha256 est `2a44a9dd6e01fb6a…`. C'est elle qui sera appliquée, et non `5273736f…`.

## Étape 2 : appliquer dans le dépôt (premier accord)

`taches.yml` = la variante gardée, la marque `@ACCORD_Q@` remplacée par l'accord et son heure ; `ec opa test` rejoué sur le dépôt (39/39 prédit) ; un commit, à relire par le propriétaire avant toute poussée. Rien n'est posé.

### Accord

Réponse « **1** » du propriétaire à 2026-12-28T20:46:03Z (journal de la session), soit « Continuer (recommandé) ». Elle couvre trois choses :
- la **borne de 80 h est levée** jusqu'à la fin d'Ubuntu 24.04 ;
- l'ajout des quatre tâches à la liste **du dépôt**, après la pose de « closure » ;
- l'additif à l'ADR 0002, écrit le jour même.

Elle ne couvre ni la pose dans le cluster, ni signature, ni allumage, ni poussée.

### Application

Faite par la session après le message de la session « closure » (sa pose est tenue ; « tu peux modifier taches.yml »), commit `9fd27fcb`.
- `taches.yml` écrit depuis la variante gardée (`c6c19841…`), la marque remplacée quatre fois : empreinte **`2a44a9dd6e01fb6a`**, 27 lignes ajoutées, aucune retirée, 30 références, mode 664 inchangé.
- `ec opa test` sur le dépôt : **39/39** (20:54:00Z), dans `16/u24-q-appliquer`, effacé aussitôt.
- L'additif à l'ADR 0002 est écrit (`a68fadad`). Ni lui, ni les prédictions QS, ni les commentaires corrigés n'ont été relus par le conseiller après leur dernière retouche.
- **Rien n'est posé.**

## Étape 3 : pose et jugements (second accord, envoi à part)

**Liste d'avant** : la session « closure » a posé `1dbe9f5b` le 28/12 et l'a lue dans le cluster depuis 20:46:22Z (26 références, autres clés `7a27c02b`, son message ; non relu ici). VM éteintes par elle à 20:53:11Z, OpenBao resté scellé. La pose de Q n'ajoute donc que les quatre références d'Ubuntu. Le script relit quand même l'empreinte, et s'arrête sans patch sur toute autre valeur.

**Source passée à la porte** : `TETE_J2` de `politique.sh` (`6391fd43…`), égale à la révision git de la provenance du deb noble ([`u24-d2-build.log`](u24-d2-build.log), ligne 182).

**Script** : `u24-q-pose.sh`, écrit après l'accord depuis `d12-q-pose.sh`, avec ces changements :
- **aucune attente du CronJob d'horodatage** : il lit un secret dans OpenBao, scellé à chaque allumage. La pose n'a rien à signer ni à horodater : OpenBao reste scellé ;
- **patch conditionnel** : il porte un test de la liste attendue, vérifié par l'API au moment d'écrire (repris de la pose de closure), pour la pose comme pour le retour ;
- **deux essais à blanc** côté serveur (`--dry-run=server`) avant le vrai patch : test juste, accepté ; test faux, refusé ;
- **dossier de travail neuf**, `16/u24-q-pose` : celui de Debian 12 (`16/q-pose`) garde ses verdicts, aucun `find` ne le vise ;
- **Jobs préfixés `porte-16-u24q-`**, distincts de `porte-16-q-` ;
- étapes d'allumage, d'Alloy et d'extinction, reprises de `u24-d2.sh`.

### Quatre Jobs de la porte

| Job | Image | Liste | Rôle |
|---|---|---|---|
| 1 | `17cc214b` (trixie, en service) | `1dbe9f5b` | témoin de non-régression |
| 2 | `9a39e898` (noble) | `1dbe9f5b` | témoin négatif |
| 3 | `17cc214b` | nouvelle | non-régression ; seul critère du retour automatique |
| 4 | `9a39e898` | nouvelle | les codes de la liste disparaissent |

### Prédictions

| Id | Mesure | Prédiction | Confiance |
|---|---|---|---|
| QS-1 | liste du dépôt : modifications hors commit ; empreinte | 0 ; celle de l'étape 2 | haute |
| QS-2 | liste du cluster avant le patch | `1dbe9f5bb4c0e1c6` | haute |
| QS-3 | Job 1 : succès, violations, avertissements | `true`, aucune, `trusted_task.tagged` | haute (mesuré le 28/12 par closure) |
| QS-4 | Job 1 : règles `porte.*` parmi les succès | les cinq | haute |
| QS-5 | Job 1 : horodatage ; VSA ; scan | `ok` 8/8 ; `ok` ; `ok` ou refus | haute ; haute ; moyenne (le scan se périme) |
| QS-6 | Job 2 : succès ; violations | `false` ; `porte.fermeture_plateforme` et `trusted_task.trusted` | haute ; moyenne |
| QS-7 | Job 2 : horodatage ; VSA ; scan | `ok` 2/2 ; `refus` ; `refus`, avec `scan.scan_present` | haute |
| QS-8 | cluster après le patch : empreinte ; références ; quatre neuves ; anciennes absentes | celle de l'étape 2 ; 30 ; 1 chacune ; 0 | haute |
| QS-9 | autres clés de la ConfigMap | inchangées (`7a27c02b`) | haute |
| QS-10 | Job 3 | égal au Job 1 sur tous les champs | haute |
| QS-11 | Job 4 : succès ; violations ; règles `porte.*` | `true` ; aucune ; les cinq | moyenne (première mesure sur l'énoncé réel de P) |
| QS-12 | Job 4 : horodatage ; VSA ; scan | `ok` 2/2 ; `refus` ; `refus` | haute |
| QS-13 | Loki : Events nommant les Jobs de Q ; `{source="audit-k8s"}` avec `namespaces/porte/configmaps/porte?fieldManager` | au moins une ligne chacune | moyenne (délai d'ingestion : plusieurs minutes) |

Le **Job 4 restera en échec** : sans VSA (RV) ni scan (S), on écrira « ec sans violation », pas « admis par la porte ».

**Doute sur G-2 de Debian 12**, signalé par la session « closure » : le filtre `{job=~".+"}` ne voit pas l'audit de l'API, qui n'a pas d'étiquette `job`. Les 9 lignes comptées le 08/12, toutes sous le journal, seraient l'écho des requêtes elles-mêmes (déduit, non mesuré). L'étape Grafana de Q relira le patch du 08/12 avec le bon filtre, si Loki l'a encore.

### Branches d'échec

- QS-1 à QS-4 ou QS-6 en écart : arrêt avant le patch. QS-6 : arrêt si ec réussit ou si aucun des deux codes n'est présent.
- QS-5, QS-7 : consignés, sans arrêt.
- QS-8 à QS-10 en écart, ou Job 3 sans verdict : retour automatique à `1dbe9f5b`.
- QS-11, QS-12 : consignés, liste laissée posée, décision avec le propriétaire.

### Ce que l'accord de pose couvrirait

- allumer les trois VM, relancer Alloy, puis les éteindre ;
- deux patchs à blanc, puis patcher la clé `taches.yml` de la ConfigMap `porte/porte`, et son retour sur écart ;
- créer quatre Jobs dans l'espace `porte`, gardés, chacun précédé d'un `kubectl delete job --ignore-not-found` sur son nom neuf (sans effet attendu) ;
- lire Grafana par le compte auditeur (patch de Q, et celui du 08/12).

Il ne couvrirait ni signature, ni descellement d'OpenBao, ni écriture dans Zot, ni poussée.

### Accord de pose et scripts

Réponse « **1** » du propriétaire à 2026-12-28T21:08:50Z (journal de la session), soit « Poser (recommandé) » : allumage des trois VM, Alloy, pose, quatre Jobs, Grafana, extinction.

- [`u24-q-vm.sh`](../u24-q-vm.sh) : `vm-demarrer`, `alloy`, `vm-arreter`, fonctions reprises de `u24-d2.sh`. L'extinction n'attend pas les Jobs du CronJob d'horodatage, qui échouent quand OpenBao est scellé. **QS-14** : aucun autre Job ni PipelineRun en cours à l'extinction ; trois VM éteintes sans rien forcer.
- [`u24-q-pose.sh`](../u24-q-pose.sh) : `temoin`, `pose`, `grafana`, `retour`.
- [`u24-q-pose-banc.sh`](../u24-q-pose-banc.sh) : répétition sans cluster, avec un faux `kubectl` et les vrais verdicts de la pose de Debian 12. Passage 1 ([journal](u24-q-pose-banc.log)) : 15 contrôles, 0 écart. Il a montré une faiblesse, corrigée : une erreur de git passait pour « aucune modification ». Passage 2 : [journal](u24-q-pose-banc-passage2.log). Passage 3 ([journal](u24-q-pose-banc-passage3.log)), après le retrait d'un effacement sur une expansion de variable. Les seuls `@` de ces journaux sont des `@sha256:`.
- **Non couverts par la répétition** : `u24-q-vm.sh`, l'étape `grafana`, et la ligne QS-9 de `temoin`, retirée de la copie jouée.
- **Relecture** : le conseiller a relu après `d8b779c8`, avant tout allumage. La correction du passage 3 n'est pas relue.
- **Écart de boîte** : `vm-demarrer` lit aussi Zot depuis l'hôte (digest du deb noble, anonyme) et Prometheus ; la question ne les nommait pas.

### Résultats de la pose (28/12/2026)

**QS-1 à QS-14 tenues, 0 écart, aucun retour, aucune étape rejouée.**

| Étape | Heures (UTC) | Journal |
|---|---|---|
| VM allumées (166 s) | 21:15:51 à 21:18:37 | [`u24-q-vm-demarrer.log`](u24-q-vm-demarrer.log) |
| Alloy relancé | 21:18:44 à 21:18:52 | [`u24-q-alloy.log`](u24-q-alloy.log) |
| Témoins | 21:18:52 à 21:19:31 | [`u24-q-temoin.log`](u24-q-temoin.log) |
| Pose (patch à 21:19:39) | 21:19:39 à 21:20:01 | [`u24-q-pose.log`](u24-q-pose.log) |
| Grafana | 21:26:00 | [`u24-q-grafana.log`](u24-q-grafana.log) |
| VM éteintes | 21:26:03 à 21:27:43 | [`u24-q-vm-arreter.log`](u24-q-vm-arreter.log) |

- **Liste du cluster** : `1dbe9f5b` → **`2a44a9dd6e01fb6a`**, 30 références, aucune ancienne absente, autres clés inchangées (`7a27c02b`).
- **Deb trixie en service `17cc214b`** : même verdict avant et après (succès, horodatage 8/8, VSA `ok`, scan `ok`).
- **Deb noble `9a39e898`** : avant, refusé par `porte.fermeture_plateforme` et `trusted_task.trusted`, exactement les deux codes prédits ; après, **ec sans violation**, les cinq règles `porte.*` parmi les succès, horodatage 2/2. VSA et scan en `refus`, comme prédit : le Job reste en échec, le deb n'est **pas admis par la porte**.
- **Grafana** : 72 lignes d'Events sur les Jobs, 1 ligne d'audit pour le patch, 6 min 21 s après lui.
- **Doute sur G-2 de Debian 12, levé** : avec le bon filtre, l'audit de l'API garde 1 ligne de patch entre 11:30 et 12:15 UTC le 08/12. La conclusion d'alors (« le patch est consultable dans Grafana ») est juste ; la requête qui l'appuyait ne la mesurait pas.
- **Gardés** : quatre Jobs `porte-16-u24q-*` dans l'espace `porte` ; `16/u24-q-pose/` (liste d'avant, verdicts) ; `16/u24-q-vm/`.

**Limites** : `a4ec4cde` et `6802c974` sont posées sans effet mesuré. Le retour automatique n'a été joué qu'en répétition.

## Limites

- La porte ne distingue pas la suite : une tâche noble listée est admise au même titre qu'une tâche trixie.
- `a4ec4cde` et `6802c974` seront listées sans effet mesuré.
- Le deb noble reste hors des produits de la 20 (rangement B2).
