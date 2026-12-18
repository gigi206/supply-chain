# Brique 16, Ubuntu 24.04, jalon T : ConfigMap du lot et sortie 443 de `prefetch-deb` (question, à sec)

Écrite le 18/12/2026 sur « Continue », après la [sonde 443](u24-t-sonde443.log) (13:50:49Z, 27 cas, 0 écart). Lectures locales du dépôt et des journaux archivés seulement : ni `kubectl`, ni réseau. L'état en service de la politique et des ConfigMap n'est **pas relu** depuis le 07/12 ([`d12-t-banc.log`](d12-t-banc.log), ligne 8).

## Ce qui est établi

- **La voie fonctionne sur l'hôte.** L'`apt-helper` de l'image télécharge en HTTPS avec le lot `b918b8b1…` passé par `Acquire::https::CaInfo`, et il refuse avec un lot étranger.
- **Il reste deux objets du cluster** :
  - le lot dans un ConfigMap de `builds` ;
  - une sortie en 443 pour le pod `prefetch-deb` de noble. La politique en service, `prefetch-deb-sortie`, n'ouvre que le port 80.

## Lectures faites pour cette question

- **Le nom de la tâche est imposé.** La porte (`08-trust-plane/politique/porte/porte.rego`, `_forme`, lignes 186 à 189) exige `tekton.dev/task_ref(q).name == "prefetch-deb"` pour une fermeture deb. Le pod de noble portera donc l'étiquette `tekton.dev/task: prefetch-deb`, comme ceux de trixie et de bookworm. **Une tâche au nom distinct, comme `prefetch-rpm` pour le rpm, est exclue.**
- **Pas de restriction par nom d'hôte.** `toFQDNs` exige le proxy L7, et `l7Proxy: false` est une décision du propriétaire (`08-trust-plane/cilium/valeurs.yaml`, ligne 31 ; brique 03, F2).
- **Étiquettes mesurées sur des pods lancés depuis des bundles** ([`d12-b-build.log`](d12-b-build.log)) : `tekton.dev/task=prefetch-deb` et `tekton.dev/pipelineTask=prefetch` ou `prefetch-chroot`. Le second est le nom de la tâche **dans la pipeline**. Il est choisi par la pipeline, et la porte ne le lit pas (elle lit `task_ref`, et `count(taches) == 2`).
- **T et P ont des pipelines propres à chaque cible** (bookworm : `builder-sbuild` et `prefetch-deb-sample-app` sous `debian12/pipelines/`, tâche `prefetch`). Les copies de noble sont à écrire de toute façon : leur tâche peut s'y nommer **`prefetch-noble`**.
- **Les politiques Cilium s'additionnent.** Un pod sélectionné par deux politiques reçoit l'union de leurs sorties.
  - `builds-sans-internet` exclut `prefetch-deb` de son refus par `NotIn`.
  - Les invariants de `08c-durcissement/sortie-builds.sh` (lignes 96 à 123) ne lisent que des `matchLabels`. L'un d'eux exige que la seule politique qui sélectionne un pod `{tekton.dev/task: prefetch-deb}` soit `prefetch-deb-sortie`.
  - Une politique dont les `matchLabels` portent **les deux** étiquettes ne sélectionne pas ce pod-là. L'invariant tient donc tel quel. Un nouvel invariant s'ajoute pour le pod à deux étiquettes.
- **Précédents** :
  - pose par étapes `sec`, `appliquer`, `temoins` et `rejeu` dans `sortie-builds.sh`, avec des pods témoins sur l'image `outils-prefetch` ;
  - ConfigMap posé par `kubectl create configmap … --dry-run=client -o yaml | kubectl apply --server-side -f -` (`08-trust-plane/construction.sh`, ligne 119, pour `ca-poc`) ;
  - sortie 443 du rpm : `05-rpm-mock/politiques/prefetch-rpm-sortie.yaml`.
- **Confiance dans les étiquettes** : elles sont posées par Tekton, à partir du contenu du PipelineRun. Celui qui peut créer un PipelineRun ou un pod dans `builds` choisit déjà `tekton.dev/task`. L'étiquette `pipelineTask` est **du même ordre de confiance**, ni pire ni meilleure. Les contrôles d'admission sur le contenu des PipelineRun ne sont pas relus ici.

## Voies

| Voie (libellé) | Contenu | Prix |
|---|---|---|
| **« Sélecteur noble (Reco.) »** | **Nouvelle** politique `prefetch-deb-noble-sortie`, aux `matchLabels` `tekton.dev/task: prefetch-deb` et `tekton.dev/pipelineTask: prefetch-noble` : adresses publiques (hors privées) en 443 seulement. Le DNS et le port 80 restent ceux de `prefetch-deb-sortie`, **inchangée**. ConfigMap neuf `ca-snapshot-ubuntu` (clé `ca-certificates.crt`, environ 167 Ko). Les copies T et P de noble nomment leur tâche `prefetch-noble` | Deux objets neufs et une convention de nommage à tenir dans les deux pipelines de noble. Un invariant de plus. Trixie et bookworm **gardent** le port 80 seul. La politique entre dans l'étape `rejeu` de `sortie-builds.sh` |
| « 443 pour tous » | 443 ajouté à `prefetch-deb-sortie` en service. ConfigMap neuf comme ci-dessus | Un seul objet neuf, aucune convention de nommage. Mais **tous** les pods `prefetch-deb` (trixie, bookworm, noble) gagnent le 443 vers toute adresse publique, sans en avoir besoin |
| « Pas maintenant » | T reste à la sonde | La borne d'Ubuntu court depuis le 18/12 à 10:09:50Z |

## Recommandation

**« Sélecteur noble »**. Raisons :
1. Elle n'ouvre le 443 qu'au pod qui en a besoin, et laisse en l'état la sortie de trixie et de bookworm.
2. Elle s'ajoute sans modifier la politique en service, comme le rpm a eu sa politique propre.
3. Le sélecteur repose sur une étiquette **mesurée** sur des pods de bundles, que la porte ne contraint pas.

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

Les témoins prévus sont trois pods `outils-prefetch`, et seule leur étiquette diffère : les deux étiquettes, `prefetch-deb` seule, aucune. Destinations : `snapshot.ubuntu.com` en 443 et en 80. Le premier pod doit joindre le 443, les deux autres non.

Viendra ensuite **une question nommée** pour la pose (`--dry-run=server`, ConfigMap, politique) et les pods témoins. Rien n'est posé dans le cluster sur cette seule réponse.

**Limite** : le ConfigMap n'entre pas dans le rejeu de zéro à ce stade. Le lot vient du cache `16/u24-ca/`, perdu par un rejeu ; son entrée au rejeu se décidera avec Q.

## Budget

Borne de la cible Ubuntu confirmée : 31 h (19/12 à 17:09:50Z) à 80 h (21/12 à 18:09:50Z) depuis le 18/12 à 10:09:50Z.

## Relectures

- Lectures et texte : relecture à faire après le commit, avant la question.
