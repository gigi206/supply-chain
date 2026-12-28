# closure : poser la liste revue dans le cluster, préparation à sec

Écrit le 2026-12-28T20:13:49Z, avant toute mesure. Suite de la décision 1 de [cadrage-mise-en-service.md](cadrage-mise-en-service.md) : la liste est dans le dépôt (`4d10f2b7`), pas dans le cluster.

**Rien ici n'est autorisé dans le cluster.** La pose change la politique de la porte et demande les VM : c'est un accord à part, à demander.

## Ce que la pose change

La porte du cluster accepterait une fermeture faite par closure. Hermeto reste en service : aucune pipeline ne change.

**Une autre pose peut arriver avant celle-ci** : le jalon Q d'Ubuntu 24.04 (brique 16) partira de la même liste et porterait donc closure. Dans ce cas, ce script s'arrête au témoin, sans rien écrire (l'ancienne liste n'est plus là).

## Comment

Script : [banc/pose_liste.sh](banc/pose_liste.sh), sur le modèle de la pose de Debian 12 (`16-matrice-complete/d12-q-pose.sh`). Trois artefacts jugés par le vrai Job de la porte, avant puis après :

| Artefact | Rôle |
|---|---|
| deb en service, `builds/sample-app-deb@17cc214b…` | non-régression |
| image en service, `builds/sample-app@f5e6bcb0…` | non-régression ; absente du modèle, ajoutée parce que sa fermeture passe par les deux mêmes dépôts de tâches |
| deb d'essai du 25/12, `builds/essai-closure-deb@17cc214b…` | seul construit avec closure : refusé avant, admis après |

- **Retour automatique** à l'ancienne liste si le deb ou l'image en service ne sont plus jugés comme avant, ou si la porte ne rend rien.
- **Jamais par-dessus une liste inconnue** : le patch, comme le retour, contient un test de la valeur attendue, vérifié par l'API au moment d'écrire.
- **Secret lu** : le mot de passe `auditeur` de Grafana, à l'étape `loki` seulement, jamais affiché.
- **Reste dans le cluster** : six Jobs `porte-closure-*` dans l'espace `porte`, comme les quatre de la pose de Debian 12.

## Prédictions dans le cluster (sous accord, non jouées)

| N° | Prédiction | Démentie par |
|---|---|---|
| **PL-1** | Liste du cluster `f09d666e844b98f6` ; `policy.yaml` et `porte.rego` égaux à la branche principale | une autre empreinte |
| **PL-2** | Avec l'ancienne liste, deb et image en service admis, sans violation | un refus |
| **PL-3** | Avec l'ancienne liste, deb de closure refusé sur `porte.fermeture_plateforme` **seul** | un autre code, ou admis |
| **PL-4** | Liste du cluster `1dbe9f5bb4c0e1c6`, 26 références, aucune perdue, autres clés inchangées | un écart |
| **PL-5** | Deb et image en service : même verdict, mêmes règles, même horodatage, même VSA, même scan | une différence |
| **PL-6** | Deb de closure admis par `ec`, `porte.fermeture_plateforme` parmi les succès. Sa fermeture `7959d4bb…` n'est prouvée que par le run 2 (`6a97118d…`) | encore refusé |
| **PL-7** | Le Job de ce deb reste **en échec** : ni VSA ni scan pour ce dépôt d'essai | une VSA ou un scan trouvés |
| **PL-8** | Jobs et patch retrouvés dans Loki | aucune trace |

## Prédictions de la répétition, sans cluster

[banc/pose_liste_banc.sh](banc/pose_liste_banc.sh) joue le vrai script avec un faux `kubectl`. Les verdicts rendus sont de vrais journaux de la porte (08/12 et 25/12) ; l'image reçoit ceux du deb, faute de journal gardé.

| N° | Cas | Attendu |
|---|---|---|
| R-1, R-2 | tout conforme, puis étape `retour` ; journal déjà présent | liste posée en un patch, puis reposée ; second lancement refusé |
| R-3 à R-6 | sans accord ; autre liste en place ; run ou Job en cours ; deb de closure déjà admis | arrêt, **aucun patch** |
| R-7 à R-9 | deb refusé, image refusée, ou aucun verdict après la pose | retour automatique, ancienne liste |
| R-10 | patch refusé par l'API | ancienne liste, rien à reposer |
| R-11 | liste changée par quelqu'un d'autre juste avant le patch | sa liste est gardée, l'écart est dit |
| R-12 | autre clé modifiée pendant la pose | ancienne liste reposée, clé signalée |
| R-13, R-14 | closure encore refusée ; VSA différente | écart consigné, liste laissée, décision au propriétaire |
| R-15 | témoins de plus de deux heures | arrêt, aucun patch |

**Ce que la répétition ne prouve pas** : les droits réels, le Job réel, Zot, la vérification des signatures, et le délai de prise en compte de la ConfigMap par un nouveau pod.

## Verdicts de la répétition (écrits le 2026-12-28T20:15:22Z)

Journal du dernier passage : [resultats/pose-liste-repetition.txt](resultats/pose-liste-repetition.txt). Au quatrième : 21 contrôles, 0 écart, de 2026-12-28T20:15:44Z à 20:16:07Z. **R-1 à R-15 tenues, au quatrième passage** (le troisième l'était déjà ; rejoué après le point 5). Rien joué dans le cluster : PL-1 à PL-8 restent à mesurer.

Les deux premiers passages ont montré quatre erreurs de la session, une relecture une cinquième, toutes corrigées après mesure :
1. **Script** : chemin faux du gabarit du Job. Le témoin s'arrêtait à chaque fois, sans rien écrire.
2. **Banc** : cinq cas d'arrêt sortaient « OK » à cause de cette erreur, et non du contrôle visé. Le banc vérifie maintenant le motif de chaque arrêt, pas seulement qu'il a lieu.
3. **Banc** : une variable de boucle écrasée donnait le même cas aux trois retours automatiques.
4. **Attendu de R-13** : deux écarts PL-6 sont consignés (le refus, et la règle absente des succès), un seul était attendu.
5. **Script** : il attendait, comme le modèle, un passage du job d'horodatage, y compris après le patch. Ce job lit un secret dans OpenBao, scellé à chaque allumage : l'attente pouvait dépasser son délai et provoquer un retour pour rien. **La répétition ne l'a pas vu**, le faux cluster répondait toujours. Attente retirée : les artefacts jugés sont déjà horodatés.

### Ajouts après relecture par le conseiller

- **Témoin périmé** : un témoin rejoué puis refusé laissait la marque du précédent, et la pose l'aurait acceptée. Marque effacée au début du témoin (R-16).
- **Images et constantes du Job** comparées à la branche principale, pas seulement son gabarit.
- **Patch essayé à blanc** par le témoin (`--dry-run=server`), puis avec un test faux que l'API doit refuser (R-17). Le modèle employait un autre type de patch : celui-ci n'a jamais rencontré la vraie API.
- **Étape `essai`** (R-18) : si la pose de la brique 16 passe d'abord, elle joue PL-6 et PL-7 seules, avec un Job et sans patch.
- **Image en service** : sa provenance cite bien la révision `6391fd43…` que le Job exigera (*mesuré* sur l'énoncé gardé).

Dernier passage, avec ces ajouts : 2026-12-28T20:20:12Z : 25 contrôles, 0 écart(s).

## Pour jouer, sous accord

**Secrets lus, jamais affichés** : la clé SSH des VM (relance d'Alloy) et `grafana-auditeur.password` (étape `loki`).


Rallumer les VM et relancer Alloy ([banc/allumer_vm.sh](banc/allumer_vm.sh)), attendre dix minutes après « Cilium prêt », puis `temoin`, `pose` et, quelques minutes après, `loki`. OpenBao peut rester scellé : le script ne signe rien et le Job de la porte ne l'appelle pas (*lu* : aucune mention dans `porte-job.yaml` ; non mesuré). À coordonner avec la session de la brique 16.

## Pose jouée le 28/12 (écrit le 2026-12-28T20:53:38Z)

**Accord du propriétaire** : « Oui, la poser après l'essai de l'autre session ». VM allumées à 2026-12-28T20:31:39Z, après l'extinction par l'autre session (20:31:26Z) ; éteintes de 20:51:23Z à 20:53:11Z. OpenBao resté scellé.
Journaux : [allumage](resultats/pose-liste-allumage.txt), [témoin](resultats/pose-liste-temoin.txt), [pose](resultats/pose-liste-pose.txt), [Loki](resultats/pose-liste-loki.txt).

**La liste du cluster est `1dbe9f5bb4c0e1c6`** depuis 2026-12-28T20:46:22Z. La porte accepte une fermeture faite par closure.

| N° | Mesuré | Verdict |
|---|---|---|
| PL-1 | Ancienne liste `f09d666e844b98f6`, règles égales à la principale ; patch à blanc accepté, test faux refusé (422) | **tenue** |
| PL-2 | Deb et image en service admis par `ec` | **tenue** |
| PL-3 | Deb de closure refusé sur `porte.fermeture_plateforme` seul | **tenue** |
| PL-4 | 26 références, aucune perdue, autres clés inchangées | **tenue** |
| PL-5 | Deb et image : tout est comme avant | **tenue** |
| PL-6 | Deb de closure admis, `porte.fermeture_plateforme` parmi les succès | **tenue** |
| PL-7 | Son Job reste en échec : ni VSA ni scan | **tenue** |
| PL-8 | Jobs retrouvés ; patch retrouvé dans l'audit de l'API, une fois, code 200 | **tenue au second passage** |

**PL-8, premier passage en écart, à cause du contrôle** ([journal](resultats/pose-liste-loki-passage1.txt)). Le filtre repris du modèle, `{job=~".+"}`, exclut l'audit de l'API, rangé sous `source="audit-k8s"` sans `job`. Il ne trouve que l'écho des requêtes elles-mêmes.
Le contrôle G-2 de la pose de Debian 12 (08/12) a le même filtre : ses 9 lignes, toutes sous `job=loki.source.journal.journal`, étaient sans doute cet écho (*déduit*, non relu). Son « OK » ne prouve rien ; la trace elle-même n'est pas en cause.

**Constat à part, antérieur à la pose** : le Job complet de la porte **refuse l'image en service** `f5e6bcb0…`, avant comme après, faute de scan (`scan.scan_present`, dépôt `builds/scan/sample-app` absent de Zot). `ec` et la VSA l'admettent. Les CronJobs de scan ont échoué chaque jour où ils ont tourné entre le 15 et le 25/12 ; la disparition des anciens scans n'est pas expliquée (la rétention de Zot est probable, non vérifiée). Aucun scan relancé.

**Précisions** : les Jobs de la porte s'effacent seuls une heure après leur fin (`ttlSecondsAfterFinished: 3600`), donc au prochain allumage ; ils ne « restent » pas, contrairement à ce qui est écrit plus haut. Le job d'horodatage a bien échoué tant qu'OpenBao était scellé : l'attente retirée aurait gêné.

**Retour** : étape `retour`, tant que la liste du cluster est `1dbe9f5b`. Sans conséquence tant que rien de service n'est construit avec closure.

**Pas fait** : la bascule. closure reste **hors service** ; Hermeto produit toujours les fermetures.
