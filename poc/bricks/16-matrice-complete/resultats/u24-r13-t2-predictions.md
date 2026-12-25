# Brique 16, Ubuntu 24.04, racine Debian 13 : signature et publication, prédictions

Écrit à 2026-12-25T21:01:56Z (`date -u`), à sec : aucune requête au cluster, à Zot ou à une VM, aucune signature. Suite du [banc tenu](u24-r13-t-predictions.md). Modèle : [l'envoi 2 de l'image noble](u24-t2-predictions.md), passé à 0 écart le 25/12.

## Ce que fait l'envoi

| Objet | Source | Étiquette neuve |
|---|---|---|
| tâche `construire-builder` | [`construire-builder.yaml`](../ubuntu2404/racine-debian13/taches/construire-builder.yaml) `64a4cbe5…`, celle du banc | `tekton/tasks/construire-builder:16-u24-r13` |
| pipeline `builder-sbuild` | [`builder-sbuild.yaml`](../ubuntu2404/racine-debian13/pipelines/builder-sbuild.yaml), 826 lignes, `9552a845…` | `tekton/pipelines/builder-sbuild:16-u24-r13` |

**Deux signatures et quatre poussées**, contre quatre et huit pour l'image noble : les quatre autres tâches sont déjà signées et publiées. Aucune étiquette existante n'est déplacée. Aucun PipelineRun : c'est B.

## Pipeline, écrite à sec

| Tâche | Bundle | Source |
|---|---|---|
| `prefetch` (trixie) | `prefetch-deb@0af5fd86…` | celle de Debian 12, en service |
| `prefetch-noble`, après `prefetch` | `prefetch-deb@18d7f11a…` | `16-u24` ; **nom imposé** par la politique du port 443 ; sous-chemin `noble` |
| `preparer` | `preparer-builder@a4ec4cde…` | `16-u24`, Go et Node |
| `construire` | **provisoire** : `3a3c57c4…`, remplacé à la signature | tâche fusionnée, 14 paramètres |
| `publier` | `publier-image@d21931f3…` | inchangée ; image `builds/builders/sbuild-ubuntu2404` |

[`u24-r13-pipeline.py`](../u24-r13-pipeline.py) la compare aux tâches et aux pods joués par le banc : paramètres à l'octet, sous-chemins, lecture seule, montages, volumes, image, contexte de sécurité, ressources. [53 contrôles, 0 écart](u24-r13-pipeline.log) ; trois copies altérées sont vues.

**Erreur trouvée par ce contrôle, corrigée** : la première écriture reprenait la liste noble de l'ancienne image (205 paquets, dont `sbuild` 0.85.7) au lieu des 132 du chroot. Les valeurs viennent désormais toutes du banc.

**Épingles reliées aux fichiers** : la comparaison ci-dessus prend des fichiers, pas des bundles. [`u24-r13-epingles.sh`](../u24-r13-epingles.sh) pousse donc les cinq fichiers signés dans un Zot jetable : ils redonnent les cinq épingles, provisoire comprise ([7 contrôles, 0 écart](u24-r13-epingles.log)). Les fichiers sont ceux que le banc a joués (`TPR`, `TPN`, `TPP`, `TCB` de son script).

**Si l'épingle provisoire restait**, B devrait échouer : la tâche `3a3c57c4…` ne déclare pas le workspace `chroot` (**déduit**, non essayé). Le script l'exclut avant de signer.

**L'image publiée ne remplace rien** : `publier-image` pousse par digest, sans étiquette (lu dans la tâche). L'image noble `4f4bc2bc…` reste dans le même dépôt.

**Gardé jusqu'à la fin de l'envoi** : `16/u24-r13-t-p1`, dont RP-1 dépend.

## Prédictions

| N° | Prédiction | Confiance |
|---|---|---|
| RP-1 | Tâche égale au sha256 lu dans le [journal du banc](u24-r13-t-passage1.log), pipeline au sha256 ci-dessus, suivies par git ; comparaison au banc refaite, 0 écart | haute |
| RP-2 | Zot jetable : les cinq tâches signées redonnent `0af5fd86…`, `18d7f11a…`, `a4ec4cde…`, `3a3c57c4…` et `d21931f3…`, la pipeline `16-u24` redonne `858edfad…` | haute |
| RP-3 | Deux `create --dry-run=server` admis ; aucun objet créé dans `builds` | haute |
| RP-4 | Avant : `16-u24-r13` absente des deux dépôts ; les quatre épingles non provisoires servies par Zot | haute (`publier-image` et les deux bundles `16-u24` résolus à B le 25/12 ; `0af5fd86…` non relu ce jour) |
| RP-5 | Deux signatures acceptées par la clé publique ; copies altérées refusées ; contenu signé égal à la source | haute |
| RP-6 | Une seule épingle change dans la pipeline, celle de `construire` | haute |
| RP-7 | Quatre poussées aux digests prédits par le Zot jetable ; arrêt fermé sinon | haute |
| RP-8 | Après : `16-u24-r13` en place ; `16-u24`, `16-d12`, `16` et `07d` inchangées ; catalogue sans dépôt nouveau ni disparu | haute |
| RP-9 | Poussées visibles dans l'audit de Zot par Grafana | haute |

Les digests des deux bundles neufs ne se prédisent pas ici : ils dépendent de la signature. Le script les calcule dans un Zot jetable **avant** la poussée.

## Arrêt et prix d'un défaut

- Toute mesure en écart arrête avant la poussée qui suit.
- Un arrêt entre les deux publications laisse un bundle que rien ne référence. Zot n'a pas de `delete` : il reste.
- Une signature faite est reprise, jamais refaite. Une poussée de plus est une nouvelle question.
- Un défaut vu à B coûterait une étiquette neuve, au plus deux signatures et quatre poussées.

## Jugé à B, pas ici

- La tâche sous Tekton : substitutions, montages, workspace `chroot` ; la provenance de Chains.
- Manifeste attendu : **`c04cb4aeb217d0b24e8ce8d6ad07679607f23be2ecec80f04fe0d2ee41a8be6a`**, vu une fois en pod.
- DNS : les tâches n'attendent pas et ne réessaient pas ; le banc avait sa propre attente.
- `prefetch` et `preparer` lancées **ensemble** ; le banc les jouait en série.
- Volume de 3 Gi et Kata pour `construire`, à poser dans le PipelineRun. Descellement d'OpenBao.

## Accord demandé

- **VM** : `sc-stockage` et `sc-confiance` par `virsh`, démarrées puis arrêtées. L'envoi ne commence **qu'après le message « VM éteintes » de l'autre session**, qui les utilise ce soir. Une VM trouvée allumée au départ arrête l'envoi : des poussées croisées fausseraient RP-8 et RP-9. Ni `sc-build`, ni ssh. Seuils : mémoire définie des deux VM plus 8 500 Mo, 15 Go sur `/home`.
- **Cluster** : lectures et deux `--dry-run=server`. Rien de créé.
- **Deux signatures** par la clé des tâches (`tkn task sign`, `tkn pipeline sign`).
- **Quatre poussées** dans Zot par `poc-ecriture`, étiquette `16-u24-r13` (nom proposé par la session), deux par dépôt. Lectures anonymes de Zot ; Grafana par le compte auditeur.
- Script écrit, commité et relu avant le lancement ; un commit local par étape. Aucune poussée git.
- **Reprises non comprises.**

## État laissé par l'autre session (son message, non vérifié ici)

- Les trois VM sont éteintes, relu par elle à 2026-12-25T21:32:24Z : la condition de départ de l'envoi est remplie, **sauf rallumage**.
- Zot a reçu deux dépôts et des étiquettes `closure`. Sans effet attendu ici : RP-8 compare l'avant et l'après de l'envoi.
- **Place de `sc-build` : 5 740 Mio libres** à 21:30Z, contre 6 335 avant le banc. Avec le besoin de 1 500 Mio compté au banc, il resterait 14,1 % sur 30 032 Mio, **sous le seuil de purge de 15 %** (calcul, non mesuré). L'envoi n'utilise pas cette VM ; **B, si**. Deux PipelineRuns et deux volumes de cette session y restent, leur retrait est demandé au propriétaire.
- OpenBao est de nouveau scellé au prochain démarrage. L'alerte `EvenementsMuets` est restée active de 21:00:37Z à 21:30Z au moins, cause non cherchée.

**Accord donné** : « Signer et publier », question à 2026-12-25T21:32:56Z, réponse « 1 » à 2026-12-25T21:40:51Z (journal de la session). Script [`u24-r13-t2.sh`](../u24-r13-t2.sh) écrit ensuite, dérivé de `u24-t2.sh`.

## Relectures

Texte et pipeline relus par le conseiller **après** `d5b79721`. Retouches faites ensuite, **non relues** : `u24-r13-epingles.sh`, RP-1, RP-2 et RP-4, règle sur les VM, « Jugé à B ».

Script relu par le conseiller **après** `aba29722`, avant toute VM : aucun défaut à corriger, script inchangé. Contrôle ajouté sur son conseil, à sec : le remplacement de l'épingle joué sur une copie avec un digest inventé, conforme. **Écart** : `sec` et `repetition`, locales et sans clé, ont tourné avant cette relecture.

## Résultat (25/12/2026) : signé et publié, 0 écart

Neuf étapes jouées une fois chacune, un commit par journal. RP-1 à RP-9 tenues. Aucune reprise.

| Étape | Fin (UTC) | Résultat |
|---|---|---|
| [`sec`](u24-r13-t2-sec.log), [`repetition`](u24-r13-t2-repetition.log) | 21:42:35Z, 21:42:55Z | RP-1, RP-2 |
| [`vm-demarrer`](u24-r13-t2-vm-demarrer.log) | 21:49:55Z | deux VM démarrées à 21:45:59Z, tout répond après 236 s |
| [`admission`](u24-r13-t2-admission.log) | 21:50:25Z | RP-3, RP-4 : deux dry-run admis, rien créé, quatre épingles servies |
| [`signer-taches`](u24-r13-t2-signer-taches.log), [`bundles-taches`](u24-r13-t2-bundles-taches.log) | 21:50:31Z, 21:50:40Z | RP-5, RP-7 |
| [`signer-pipeline`](u24-r13-t2-signer-pipeline.log), [`bundles-pipeline`](u24-r13-t2-bundles-pipeline.log) | 21:50:46Z, 21:51:01Z | RP-5 à RP-9 : une épingle changée, étiquettes et catalogue inchangés, audit en hausse |
| [`vm-arreter`](u24-r13-t2-vm-arreter.log) | 21:52:45Z | deux VM éteintes en 94 s, sans forcer |

**Publié sous `16-u24-r13`** :
- `tekton/tasks/construire-builder` → `sha256:6802c974d5822c3717e50080404b61b0255e3152c8bcf8a4e9704e4e3555b127` ;
- `tekton/pipelines/builder-sbuild` → `sha256:25756fe74e7054fdbc458f66843d849bdc72c323f3b887a0288fc89c85af8e13`.

**Ce que ce résultat ne dit pas**
- Tekton n'a encore exécuté ni cette tâche ni cette pipeline : c'est B. La porte ne les connaît pas.
- **Événements Kubernetes** : l'autre session a lu que leur collecte est muette dans Loki depuis le 12/12 à 07:27:10Z, l'observateur d'Alloy s'arrêtant quand l'API ne répond pas à son démarrage (non vérifié ici). Mes contrôles Grafana portent sur les journaux des pods et sur l'audit, pas sur les événements. Ceux des essais Ubuntu depuis cette date n'y sont donc sans doute pas.
