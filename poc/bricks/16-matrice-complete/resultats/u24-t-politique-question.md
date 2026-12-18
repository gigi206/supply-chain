# Brique 16, Ubuntu 24.04, jalon T : ConfigMap du lot et sortie 443 de `prefetch-deb` (question, à sec)

Écrite le 18/12/2026 sur « Continue », après la [sonde 443](u24-t-sonde443.log) (13:50:49Z, 27 cas, 0 écart). Lectures locales du dépôt et des journaux archivés seulement : ni `kubectl`, ni réseau. L'état en service de la politique et des ConfigMap n'est **pas relu** depuis le 07/12 ([`d12-t-banc.log`](d12-t-banc.log), ligne 8).

## Ce qui est établi

- **La voie fonctionne sur l'hôte.** L'`apt-helper` de l'image télécharge en HTTPS avec le lot `b918b8b1…` passé par `Acquire::https::CaInfo`, et il refuse avec un lot étranger.
- **Il reste deux objets du cluster** :
  - le lot dans un ConfigMap de `builds` ;
  - une sortie en 443 pour le pod `prefetch-deb` de noble. La politique en service, `prefetch-deb-sortie`, n'ouvre que le port 80.

## Lectures faites pour cette question

- **Le nom de la tâche est imposé.** La porte (`08-trust-plane/politique/porte/porte.rego`, `_forme`, lignes 185 à 188) exige `tekton.task_ref(q).name == "prefetch-deb"` pour une fermeture deb. Le pod de noble portera donc l'étiquette `tekton.dev/task: prefetch-deb`, comme ceux de trixie et de bookworm. **Une tâche au nom distinct, comme `prefetch-rpm` pour le rpm, est exclue.**
- **Pas de restriction par nom d'hôte.** `toFQDNs` exige le proxy L7, et `l7Proxy: false` est une décision du propriétaire (`08-trust-plane/cilium/valeurs.yaml`, ligne 31 ; brique 03, F2).
- **Étiquettes relevées sur des tâches lancées depuis des bundles** ([`d12-b-build.log`](d12-b-build.log), écrit par `d12-b.sh` lignes 425 et 433) :
  - `tekton.dev/task=prefetch-deb` a été lue **sur le pod** ;
  - `tekton.dev/pipelineTask=prefetch` ou `prefetch-chroot` a été lue **sur le TaskRun**. Sa présence sur le pod est une **prédiction**, forte puisque `tekton.dev/task` y est bien passée du TaskRun ; les témoins et B la tiendront.
  - Ce second nom est celui de la tâche **dans la pipeline**. Il est fixé par la pipeline. La porte ne le lit pas : elle lit `task_ref`, et `count(taches) == 2`.
- **T et P ont des pipelines propres à chaque cible** (bookworm : `builder-sbuild` et `prefetch-deb-sample-app` sous `debian12/pipelines/`, tâche `prefetch`). Les copies de noble sont à écrire de toute façon : leur tâche peut s'y nommer **`prefetch-noble`**.
- **Les politiques Cilium s'additionnent.** Un pod sélectionné par deux politiques reçoit l'union de leurs sorties.
  - `builds-sans-internet` exclut `prefetch-deb` de son refus par `NotIn`.
  - Les invariants de `08c-durcissement/sortie-builds.sh` (lignes 96 à 123) ne lisent que des `matchLabels`. L'un d'eux exige que la seule politique qui sélectionne un pod `{tekton.dev/task: prefetch-deb}` soit `prefetch-deb-sortie`.
  - L'évaluateur `08-trust-plane/selecteurs.jq` (`correspond`) exige que **toutes** les paires de `matchLabels` soient présentes, et il traite `NotIn` comme Kubernetes : un pod sans la clé est retenu. Une politique dont les `matchLabels` portent les deux étiquettes **ne retient donc pas** un pod `{tekton.dev/task: prefetch-deb}`. L'invariant existant tient tel quel, et `noble_sec` le rejouera sur les politiques du dépôt.
  - `builds-sans-internet` ne retient pas le pod à deux étiquettes (`NotIn` sur `prefetch-deb`). `SOUS_REFUS` reste vide.
  - Un invariant s'ajoute pour le pod à deux étiquettes : `prefetch-deb-noble-sortie` et `prefetch-deb-sortie`.
  - Cette addition des sorties est celle que suppose l'« invariant d'union » du README de la 08 (ligne 1179). La doc de Cilium n'est pas relue ici.
- **Précédents** :
  - pose par étapes `sec`, `appliquer`, `temoins` et `rejeu` dans `sortie-builds.sh`, avec des pods témoins sur l'image `outils-prefetch` ;
  - ConfigMap posé par `kubectl create configmap … --dry-run=client -o yaml | kubectl apply --server-side -f -` (`08-trust-plane/construction.sh`, ligne 119, pour `ca-poc`) ;
  - sortie 443 du rpm : `05-rpm-mock/politiques/prefetch-rpm-sortie.yaml`.
- **D'où vient le nom `prefetch-noble`** :
  - Les specs en ligne sont refusées : `disable-inline-spec` de Tekton (`08-trust-plane/politique.sh`, ligne 401), doublé par `politique/admission.yaml`. Le cas `pr-en-ligne` (`pipelineSpec` en ligne) est en échec attendu dans `cas-admission.py`, ligne 83.
  - La vérification des ressources est obligatoire (`no-match-policy: fail`).
  - Le nom de la tâche dans la pipeline vient donc d'une **pipeline signée**.
  - Un pod créé à la main dans `builds` peut porter n'importe quelle étiquette, comme aujourd'hui pour `tekton.dev/task`.

## Voies

| Voie (libellé) | Contenu | Prix |
|---|---|---|
| **« Sélecteur noble (Reco.) »** | **Nouvelle** politique `prefetch-deb-noble-sortie`, aux `matchLabels` `tekton.dev/task: prefetch-deb` et `tekton.dev/pipelineTask: prefetch-noble` : adresses publiques (hors privées) en 443 seulement. Le DNS et le port 80 restent ceux de `prefetch-deb-sortie`, **inchangée**. ConfigMap neuf `ca-snapshot-ubuntu` (clé `ca-certificates.crt`, environ 167 Ko). Les copies T et P de noble nomment leur tâche `prefetch-noble` | Deux objets neufs et une convention de nommage à tenir dans les deux pipelines de noble. Un invariant de plus. Trixie et bookworm **gardent** le port 80 seul. La politique entre dans l'étape `rejeu` de `sortie-builds.sh` |
| « 443 pour tous » | 443 ajouté à `prefetch-deb-sortie` en service. ConfigMap neuf comme ci-dessus | Un seul objet neuf, aucune convention de nommage. Mais **tous** les pods `prefetch-deb` (trixie, bookworm, noble) gagnent le 443 vers toute adresse publique, sans en avoir besoin |
| « Pas maintenant » | T reste à la sonde | La borne d'Ubuntu court depuis le 18/12 à 10:09:50Z. L'entrée du ConfigMap au rejeu reste ouverte, quelle que soit la voie |

## Recommandation

**« Sélecteur noble »**. Raisons :
1. Elle n'ouvre le 443 qu'au pod qui en a besoin, et laisse en l'état la sortie de trixie et de bookworm.
2. Elle s'ajoute sans modifier la politique en service, comme le rpm a eu sa politique propre.
3. Le nom du sélecteur vient d'une pipeline signée : les pipelines en ligne sont refusées. L'étiquette a été relevée sur les TaskRun de bookworm.

**Ce qu'elle coûte** :
- un nom de tâche imposé dans deux pipelines à écrire (`prefetch-noble`) ;
- un invariant de plus ;
- la confiance dans l'étiquette, au même niveau que l'actuelle.

## Ce que lance la réponse

La réponse ne vaut que la **préparation à sec** :
- le fichier de la politique choisie ;
- les étapes `noble_sec`, `noble_appliquer` et `noble_temoins` de `sortie-builds.sh`, et la ligne de `rejeu` ;
- l'étape du ConfigMap ;
- les prédictions, dont les invariants et les témoins.

Les témoins prévus sont trois pods `outils-prefetch`, et seule leur étiquette diffère : les deux étiquettes, `prefetch-deb` seule, aucune. Destinations : `snapshot.ubuntu.com` en 443 et en 80. Attendus :
- les deux étiquettes : 443 et 80 joints ;
- `prefetch-deb` seule : 80 joint (301), 443 refusé ;
- aucune : refus des deux.

Leurs requêtes externes depuis le cluster seront nommées dans la question de pose. La tâche de noble vérifiera le sha256 du fichier monté avant `apt-helper`. Le banc de T, qui lance ses pods hors de Tekton, y posera les deux étiquettes à la main.

Viendra ensuite **une question nommée** pour la pose (`--dry-run=server`, ConfigMap, politique) et les pods témoins. Rien n'est posé dans le cluster sur cette seule réponse.

**Écart au prix annoncé** : la voie choisie à 10:35:14Z disait le lot « à porter par les scripts de pose et de rejeu de zéro ». Ici, la politique entre au rejeu, mais **pas le ConfigMap**. Cause : rebâtir le lot demande de télécharger le `.deb` depuis `snapshot.ubuntu.com`, et le cache `16/u24-ca/` est perdu par un rejeu. Après un rejeu, la tâche `prefetch-deb` de noble échouerait donc faute de ConfigMap, tant que cette entrée n'est pas décidée (avec Q).

## Réponse

**« Sélecteur noble (Reco.) »** : question à 2026-12-18T14:01:36Z, réponse à 2026-12-18T14:39:01Z (journal de la session). Elle ne vaut que la préparation à sec. Viendront :
- le fichier `prefetch-deb-noble-sortie.yaml` ;
- les étapes `noble_*` de `sortie-builds.sh` et la ligne de `rejeu` ;
- l'étape du ConfigMap ;
- les prédictions ;
- puis une question nommée pour la pose et les témoins.

## Budget

Borne de la cible Ubuntu confirmée : 31 h (19/12 à 17:09:50Z) à 80 h (21/12 à 18:09:50Z) depuis le 18/12 à 10:09:50Z.

## Relectures

- Relue par le conseiller après `a915e713`. Corrigée ensuite, sans nouvelle relecture :
  - citation de `porte.rego` ;
  - `selecteurs.jq` lu ;
  - origine des étiquettes : TaskRun et pod ;
  - refus des pipelines en ligne ;
  - écart au rejeu ;
  - attendus des témoins en 80.
